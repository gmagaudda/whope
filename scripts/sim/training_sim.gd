class_name TrainingSim
extends RefCounted
## The training run behind the curves: loss from scaling laws, learning rate, data repetition,
## spikes, divergence and noisy evals (see "Specifica del prototipo" in CONTEXT.md).
## No graphics. Everything random goes through one seeded generator, and every player action
## is logged, so replay(events) rebuilds the same run.

const VOCAB := 50257
## Chinchilla fit (Hoffmann et al. 2022): L = E + A / N^α + B / t^β.
const E := 1.69
const A := 406.4
const B := 410.7
const ALPHA := 0.34
const BETA := 0.28
## Repeated data loses value with this time constant in epochs (Muennighoff et al. 2023).
const REPEAT_R := 15.0
## Past this many epochs the model starts memorising instead of learning.
const MEMORISE_AFTER := 4.0
## Validation loss added per epoch of memorising (before duplicates and regularisation).
const MEMORISE_RATE := 0.3
## Spike chance per step is SPIKE_K × (r − 1)², landing SPIKE_LEAD steps after the gradient
## norm starts rising: the early warning a watchful player can catch.
const SPIKE_K := 0.004
const SPIKE_LEAD := 4
## Above this learning-rate ratio the loss explodes.
const DIVERGE_R := 3.0
## Early shock: in the first steps Adam's updates are oversized until its running averages
## settle, and big models feel it most. The effective ratio is multiplied by
## 1 + SHOCK·log10(N / SHOCK_FROM)·e^(−step/SHOCK_STEPS) above SHOCK_FROM parameters.
## A 350m model starts at about 3× its lr: diverged in a few steps, unless warmup holds it.
const SHOCK := 6.0
const SHOCK_FROM := 1.5e8
const SHOCK_STEPS := 400.0
## Relative standard deviation of an eval: a few batches, or the whole validation set.
const QUICK_EVAL_NOISE := 0.04
const FULL_EVAL_NOISE := 0.008
const QUICK_EVAL_BATCHES := 2
const FULL_EVAL_BATCHES := 100

const DEFAULTS := {
	"params": 1.24e8,  # N, GPT-2 small
	"dataset_tokens": 2.0e9,  # D, unique tokens
	"dedup": 0.8,  # q, 0..1
	"lr": 2.5e-3,
	"batch": 32,
	"context": 1024,
	"weight_decay": 0.1,
	"dropout": 0.0,
	"warmup": 0,  # steps
	"clipping": false,
}
## What the player may change while the run is going; the rest is fixed at the start.
const LIVE_PARAMS := ["lr", "batch", "weight_decay", "dropout", "warmup", "clipping"]

var config := {}
var step := 0
var tokens_seen := 0.0
## Tokens' worth of learning actually done: repetition and a bad learning rate waste some.
var progress := 0.0
## Loss added by spikes and divergence on top of the smooth curve; it fades back out.
var extra := 0.0
var diverging := false
## Diverged all the way: only a rollback brings the run back.
var broken := false
var train_loss := 0.0
## The true validation loss. The player only sees it through evaluate().
var val_loss := 0.0
var grad_norm := 1.0
## Operations spent, and how many of them bought nothing (divergence, memorising, rolled back).
var compute := 0.0
var wasted := 0.0
var best_val := INF
## { step, type, data, cause }. Actions (see ACTIONS) are what replay() re-applies.
var events: Array[Dictionary] = []

const ACTIONS := ["param_changed", "checkpoint_saved", "rollback", "evaluation", "run_ended"]

var _rng := RandomNumberGenerator.new()
var _pending_spikes: Array[int] = []
var _checkpoints := {}


func _init(cfg := {}, seed_value := 0) -> void:
	config = DEFAULTS.duplicate()
	config.merge(cfg, true)
	_rng.seed = seed_value
	train_loss = log(VOCAB)
	val_loss = train_loss
	_log("run_started", {"config": config.duplicate(), "seed": seed_value})


## The loss a model of n parameters reaches after t_eff tokens of real learning. Starts at
## ln(V), the loss of guessing uniformly among V tokens, and never goes below E.
static func ideal_loss(n: float, t_eff: float) -> float:
	if t_eff <= 0.0:
		return log(VOCAB)
	return minf(log(VOCAB), E + A / pow(n, ALPHA) + B / pow(t_eff, BETA))


## Bigger models want smaller learning rates.
static func optimal_lr(n: float) -> float:
	return 3e-3 * pow(n / 1e8, -0.25)


## Share of each step that turns into learning at learning-rate ratio r: 1 at r = 1, less
## on either side (too low crawls, too high overshoots).
static func efficiency(r: float) -> float:
	return exp(-pow(log(r), 2) / 2.0)


func unique_tokens() -> float:
	return config.dataset_tokens * (0.5 + 0.5 * config.dedup)


func epochs() -> float:
	return tokens_seen / unique_tokens()


## Learning rate over its optimum, scaled down during warmup.
func lr_ratio() -> float:
	var shock := 1.0 + SHOCK * maxf(0.0, log(config.params / SHOCK_FROM) / log(10.0)) * exp(-step / SHOCK_STEPS)
	return config.lr / optimal_lr(config.params) * _warmup_ramp() * shock


## What the curve would be with a perfect learning rate: the forecast shown before the run.
func predicted_loss() -> float:
	return ideal_loss(config.params, _data_tokens(tokens_seen))


func step_forward(n := 1) -> void:
	for i in n:
		if broken:
			return
		_tick()


func _tick() -> void:
	step += 1
	var r := lr_ratio()
	var dt := float(config.batch * config.context)
	progress += (_data_tokens(tokens_seen + dt) - _data_tokens(tokens_seen)) * efficiency(r)
	tokens_seen += dt
	compute += 6.0 * config.params * dt  # Kaplan et al. 2020: C ≈ 6 N t

	var calm := 0.3 if config.clipping else 1.0
	if r > 1.0 and _rng.randf() < SPIKE_K * pow(r - 1.0, 2) * _warmup_ramp() * calm:
		_pending_spikes.append(SPIKE_LEAD)
	var warning := 0.0
	for i in range(_pending_spikes.size() - 1, -1, -1):
		_pending_spikes[i] -= 1
		if _pending_spikes[i] <= 0:
			_pending_spikes.remove_at(i)
			extra += 0.2 * r
			_log("spike_started", {"size": 0.2 * r}, "learning rate %.1f× optimal" % r)
		else:
			warning += (SPIKE_LEAD - _pending_spikes[i]) * 0.5 * r

	if r > DIVERGE_R:
		if not diverging:
			_log("divergence", {"ratio": r}, "learning rate above %.0f× optimal" % DIVERGE_R)
		diverging = true
		extra = extra * 1.25 + 0.05
	else:
		diverging = false
		extra *= exp(-1.0 / 12.0)  # a spike fades over a few dozen steps

	if extra > 50.0:
		broken = true
		train_loss = NAN
		val_loss = NAN
		grad_norm = INF
		return

	var gap := _memorisation_gap()
	var smooth := ideal_loss(config.params, progress)
	val_loss = smooth + gap + extra
	train_loss = (smooth - gap * 0.5 + extra) * (1.0 + _rng.randfn(0.0, 0.01))
	grad_norm = (1.0 + 0.1 * maxf(0.0, r - 1.0) + warning + 2.0 * extra * float(diverging)) \
			* (1.0 + _rng.randfn(0.0, 0.05))
	if diverging or (gap > 0.0 and val_loss > best_val):
		wasted += 6.0 * config.params * dt
	best_val = minf(best_val, val_loss)


## A validation measurement: the true loss with noise. A full eval is precise but costs compute.
func evaluate(full := false) -> float:
	var noise := FULL_EVAL_NOISE if full else QUICK_EVAL_NOISE
	var batches := FULL_EVAL_BATCHES if full else QUICK_EVAL_BATCHES
	compute += 2.0 * config.params * batches * config.batch * config.context  # forward pass only
	var seen := val_loss * (1.0 + _rng.randfn(0.0, noise))
	_log("evaluation", {"full": full, "loss": seen})
	return seen


func set_param(name: String, value: Variant) -> void:
	assert(name in LIVE_PARAMS, "%s is fixed for the whole run" % name)
	config[name] = value
	_log("param_changed", {"name": name, "value": value})


func save_checkpoint() -> void:
	_checkpoints[step] = _snapshot()
	_log("checkpoint_saved", {})


## Back to the weights saved at to_step. Hyperparameters stay as they are now (rolling back
## and lowering the learning rate is the usual fix); everything since the checkpoint is wasted.
func rollback(to_step: int) -> void:
	assert(_checkpoints.has(to_step), "no checkpoint at step %d" % to_step)
	_log("rollback", {"to": to_step})
	var snap: Dictionary = _checkpoints[to_step]
	wasted += (compute - snap.compute) - (wasted - snap.wasted)
	for key: String in snap:
		if key not in ["compute", "wasted"]:
			set(key, snap[key])
	_pending_spikes = snap._pending_spikes.duplicate()


func end_run() -> void:
	_log("run_ended", {"val_loss": val_loss})


## The lowest validation loss a run planned for target_tokens could reach: perfect learning
## rate, stopped at the best moment. Without repeats that is the end; once the data runs out
## and memorising starts, it is the moment val turns back up.
func best_possible_loss(target_tokens: float) -> float:
	const SAMPLES := 200
	var best := INF
	for i in range(1, SAMPLES + 1):
		var t := target_tokens * i / SAMPLES
		best = minf(best, ideal_loss(config.params, _data_tokens(t)) + _memorisation_gap(t / unique_tokens()))
	return best


## Base: how close the final validation loss came to the best possible (1000 = on it,
## 0 = 20% worse). Penalty: share of compute wasted. Bonus: anomalies the player noticed.
## target_tokens: the planned length of the run, so stopping early scores badly unless going
## on would only have memorised. Default: the scaling-law forecast at the tokens seen so far.
func score(anomalies_noticed := 0, target_tokens := -1.0) -> Dictionary:
	var pred := predicted_loss() if target_tokens < 0.0 else best_possible_loss(target_tokens)
	var base := 0 if is_nan(val_loss) else roundi(1000.0 * clampf(1.0 - 5.0 * (val_loss - pred) / pred, 0.0, 1.0))
	var penalty := roundi(500.0 * wasted / maxf(compute, 1.0))
	var bonus := 100 * anomalies_noticed
	return {"base": base, "penalty": penalty, "bonus": bonus, "total": base - penalty + bonus}


## Rebuilds a run from its log: same seed, same actions at the same steps, same result.
static func replay(log_events: Array[Dictionary]) -> TrainingSim:
	var start: Dictionary = log_events[0]
	var sim := TrainingSim.new(start.data.config, start.data.seed)
	for ev in log_events.slice(1):
		if ev.type not in ACTIONS:
			continue  # spikes and divergence happen again by themselves
		sim.step_forward(ev.step - sim.step)
		match ev.type:
			"param_changed":
				sim.set_param(ev.data.name, ev.data.value)
			"checkpoint_saved":
				sim.save_checkpoint()
			"rollback":
				sim.rollback(ev.data.to)
			"evaluation":
				sim.evaluate(ev.data.full)
			"run_ended":
				sim.end_run()
	return sim


## Tokens' worth of new information in the first t tokens: repeats count for less and less.
func _data_tokens(t: float) -> float:
	var d := unique_tokens()
	var e := t / d
	if e <= 1.0:
		return t
	return d * (1.0 + REPEAT_R * (1.0 - exp(-(e - 1.0) / REPEAT_R)))


## Past MEMORISE_AFTER epochs, train loss keeps falling while validation climbs. Duplicates
## make it worse; dropout and weight decay hold it back. Strong enough that a full eval sees
## val turn around within a few hundred steps (a quick eval's noise still hides it).
func _memorisation_gap(e := -1.0) -> float:
	if e < 0.0:
		e = epochs()
	if e <= MEMORISE_AFTER:
		return 0.0
	return MEMORISE_RATE * (e - MEMORISE_AFTER) * (1.0 + 2.0 * (1.0 - config.dedup)) \
			/ (1.0 + 4.0 * config.dropout + 5.0 * config.weight_decay)


func _warmup_ramp() -> float:
	return 1.0 if config.warmup <= 0 else minf(1.0, float(step) / config.warmup)


func _snapshot() -> Dictionary:
	return {"step": step, "tokens_seen": tokens_seen, "progress": progress, "extra": extra,
			"diverging": diverging, "broken": broken, "train_loss": train_loss,
			"val_loss": val_loss, "grad_norm": grad_norm, "best_val": best_val,
			"compute": compute, "wasted": wasted, "_pending_spikes": _pending_spikes.duplicate()}


## For things other parts of the game see happen during the run (an anomaly on the heatmap).
## Not actions: replay() skips them.
func log_event(type: String, data: Dictionary, cause := "") -> void:
	_log(type, data, cause)


func _log(type: String, data: Dictionary, cause := "") -> void:
	events.append({"step": step, "type": type, "data": data, "cause": cause})
