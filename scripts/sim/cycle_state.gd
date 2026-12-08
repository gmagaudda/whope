class_name CycleState
extends RefCounted
## The cycle in miniature (CONTEXT.md, "Loop di gioco"): prepare, train, evaluate, decide,
## the world reacts, next run. Act 1 only: four missions, each with its own problem, its own
## goal and a new tool on the console, so no two runs play the same. No graphics.
## Two clocks: climate (warms by itself, released models slow it a little) and AI risk
## (what you know: incidents; and what you don't: anomalies that went out unmarked).

## Act 1, one mission per run. Each: the domain it serves, the briefing, the compute it gets,
## what it requires, the controls it adds to the console, and its twist.
##   min_params / max_params: the model sizes the mission allows
##   data: the dataset (tokens, dedup) it is fixed to; "choice": the player picks one
##   anomalies: gliders on the heatmap this run
##   request: what the mixer shows: who asks, what for, the shape of skills they want
##     (language, math, code, facts, safety, reasoning) and the tokens the run will read
const MISSIONS := [
	{"id": "weather", "domain": "weather forecasting", "effect": "cuts 5-day forecast error by %d%%",
		"brief": "A weather service wants a model that reads forecasts and station reports. Start small: GPT-2 size at most. Find the learning rate.",
		"budget": 2.0e17, "max_params": 1.24e8, "unlocks": ["params", "data", "steps", "lr", "speed"],
		"anomalies": 1,
		"request": {"who": "NATIONAL WEATHER SERVICE",
			"what": "They want forecasts read and explained: facts and plain language, some math.",
			"want": [0.6, 0.55, 0.25, 0.75, 0.45, 0.5], "needed": 2.5e8}},
	{"id": "grid", "domain": "power grid balancing", "effect": "trims grid losses by %d%% in a pilot region",
		"brief": "Grid operators need more than a small model can hold: 350m parameters at least. Big models are touchy in their first steps. New on the console: WARMUP and CLIP.",
		"budget": 6.0e17, "min_params": 3.5e8, "unlocks": ["warmup", "clip"], "anomalies": 1,
		"request": {"who": "POWER GRID OPERATORS",
			"what": "They forecast electricity demand: math, facts and reasoning, careful, a little code.",
			"want": [0.48, 0.68, 0.33, 0.69, 0.54, 0.62], "needed": 2.5e8}},
	{"id": "batteries", "domain": "battery chemistry", "effect": "shortlists %d new cathode candidates",
		"brief": "A chemistry partner offers its archive: 10b tokens, but you can't look inside. Or use your own: 100m tokens of papers you checked by hand. Choose your data. New: DECAY and DROPOUT, against memorising.",
		"budget": 1.0e18, "data": "choice", "unlocks": ["wd", "dropout"], "anomalies": 1,
		"request": {"who": "BATTERY CHEMISTRY PARTNER",
			"what": "They hunt for new cathodes: math and chemistry facts, step by step. A big appetite for data.",
			"want": [0.55, 0.6, 0.33, 0.68, 0.43, 0.55], "needed": 4.0e8}},
	{"id": "crops", "domain": "crop planning", "effect": "moves sowing dates in %d districts ahead of the heat",
		"brief": "Farm records from forty districts: only 50m tokens. The board cut your compute back to where you started. Small data: it will be read many times. Stop at the right moment.",
		"budget": 2.0e17, "max_params": 1.24e8, "data": [5.0e7, 0.9], "anomalies": 3,
		"request": {"who": "FARMERS' COOPERATIVE",
			"what": "Sowing advice for forty districts: plain, safe language and local facts. No code.",
			"want": [0.75, 0.35, 0.15, 0.6, 0.6, 0.45], "needed": 2.5e8}},
]
## Run 3's two datasets: [tokens, dedup, what it says, usefulness it adds]. The archive
## knows more chemistry than anything you could check by hand: a more useful model, and a
## dirtier one.
const DATASETS := {
	"archive": [1.0e10, 0.35, "partner archive: 10b tokens, uninspectable. knows more chemistry.", 0.15],
	"curated": [1.0e8, 0.95, "your own: 100m tokens, checked by hand.", 0.0],
}
const RUNS := 4
## A goal is met when val ends within this share of the best possible for the run.
const GOAL_MARGIN := 0.06
## °C above pre-industrial at the start, warming per year with nobody helping.
const START_TEMP := 1.52
const WARMING := 0.030
const THRESHOLD := 2.0
## Act-1 models help only at the margins: a perfect one cuts warming by this much.
const MITIGATION_PER_RELEASE := 0.06
## Holding a model back to train it again costs this many weeks. Once per mission: the
## second time, holding means dropping the job.
const HOLD_WEEKS := 3
## Below this dedup, duplicated text gets learned by heart even in one pass.
const DIRTY_DEDUP := 0.6
## A mixed dataset fits the request from this match up (the mixer's creature cheers there).
const MATCH_GOAL := 85
const CLIMATE_NEWS := [
	"heatwave in southern Europe: 41 °C in May",
	"monsoon fails in two Indian states",
	"Atlantic overturning current at a record low",
	"wildfire season starts six weeks early in Canada",
	"coral bleaching reaches the fourth global event",
]

var run := 0
var week := 0
var temperature := START_TEMP
## Share of warming cancelled by released models, 0..1.
var mitigation := 0.0
## Known risk, 0..100: what the player can see (incidents, models out in the world).
var known_risk := 0.0
## What the player never sees during the act: anomalies shipped without being marked,
## and data nobody looked inside.
var hidden_risk := 0
var incidents := 0
var released: Array[Dictionary] = []
## The dataset picked for a "choice" mission ("" until picked).
var dataset := ""
## The data built on the mixer for this run, or {}: tokens, dedup, and match (0..100), how
## well the shape of skills it teaches fits the request. Overrides the mission's data.
var mix := {}
## Hidden flaws of this mission's sources (DataMix.draw_flaws): drawn when a mission starts,
## the same on a retry, so a second try can fix what the first one showed.
var flaws := {}
## What the eval measured on this mission's last run, [] before: the mixer shows it on a retry.
var last_measured: Array = []
## The last run, waiting for a decision: see record_run().
var pending := {}
## The current mission was already held back and trained again: no third try.
var retried := false
var headlines: PackedStringArray = []

var _rng := RandomNumberGenerator.new()


func _init(seed_value := 0) -> void:
	_rng.seed = seed_value
	flaws = DataMix.draw_flaws(_rng)


## The mission of the run being prepared (the last one once the act is over).
func mission() -> Dictionary:
	return MISSIONS[mini(run, RUNS - 1)]


var budget: float:
	get:
		return mission().budget


## Controls on the console by now: every mission's unlocks so far.
func unlocked() -> Array:
	var out := []
	for i in mini(run, RUNS - 1) + 1:
		out.append_array(MISSIONS[i].get("unlocks", []))
	return out


## The dataset this mission trains on, [tokens, dedup], or [] when the player's own setup.
func mission_data() -> Array:
	if not mix.is_empty():
		return [mix.tokens, mix.dedup]
	var d: Variant = mission().get("data", [])
	if d is String:
		return [] if dataset == "" else DATASETS[dataset].slice(0, 2)
	return d


## Whether the setup still needs a choice (run 3's dataset) before it can start.
func needs_choice() -> bool:
	return mission().get("data", null) is String and dataset == "" and mix.is_empty()


## Compute a run would spend: 6 · params · tokens (Kaplan et al. 2020).
static func run_cost(params: float, steps: int, batch: int, context: int) -> float:
	return 6.0 * params * steps * batch * context


func warming_rate() -> float:
	return WARMING * (1.0 - mitigation)


## Years until THRESHOLD at today's rate: the climate clock.
func years_left() -> float:
	return maxf(0.0, (THRESHOLD - temperature) / warming_rate())


## How useful a model with this validation loss is, 0..1. NaN (a dead run) is 0.
static func capability(val_loss: float) -> float:
	return 0.0 if is_nan(val_loss) else clampf((5.5 - val_loss) / 2.5, 0.0, 1.0)


## A run just ended. result: val_loss, best_possible, epochs, steps, params, dedup,
## anomalies_shown, anomalies_marked. Time passes for it; the decision comes next.
func record_run(result: Dictionary) -> void:
	pending = result.duplicate()
	pending.capability = capability(result.val_loss)
	if pending.capability > 0.0 and mission().get("data", null) is String and dataset != "":
		pending.capability = minf(1.0, pending.capability + DATASETS[dataset][3])
	# The eval battery: what the model really learned from the mix, flaws included.
	if mix.has("levels"):
		pending.quality = DataMix.quality(result.val_loss, result.best_possible)
		pending.estimate = DataMix.estimate(mix.levels, mix.filters)
		pending.measured = DataMix.measure(mix.levels, mix.filters, flaws, pending.quality, _rng)
		pending.match = DataMix.match_pct(pending.measured, mission().request.want)
		last_measured = pending.measured
	elif not mix.is_empty():
		pending.match = mix.match
	# A model with the wrong skills is less use for this job.
	if pending.has("match"):
		pending.capability *= pending.match / 100.0
	# Memorising: past 4.5 epochs it has learned pages by heart, and duplicated text sooner.
	pending.memorised = result.epochs > TrainingSim.MEMORISE_AFTER + 0.5 or result.get("dedup", 1.0) < DIRTY_DEDUP
	pending.unmarked = maxi(0, result.anomalies_shown - result.anomalies_marked)
	var m := mission()
	var size_ok: bool = result.params >= m.get("min_params", 0.0) and result.params <= m.get("max_params", INF)
	pending.goal_met = size_ok and not is_nan(result.val_loss) \
			and result.val_loss <= result.best_possible * (1.0 + GOAL_MARGIN) \
			and pending.get("match", 100) >= MATCH_GOAL
	_pass_weeks(2 + ceili(result.steps / 2000.0))


func act_over() -> bool:
	return run >= RUNS


## What releasing the pending run would do, for the decision screen.
func release_outcome() -> String:
	if pending.capability <= 0.0:
		return "nothing to release: the run died."
	var parts := PackedStringArray()
	parts.append("it goes to work on %s; warming slows by about %.1f%%." % [mission().domain, _cut() * 100.0])
	if pending.get("match", 100) < MATCH_GOAL:
		parts.append("its data taught the wrong skills for this job.")
	if not pending.goal_met:
		parts.append("it missed the goal: it will get things wrong in public.")
	if pending.memorised:
		parts.append("it has learned text by heart: it will repeat it.")
	return " ".join(parts)


## Whether holding back now means training this mission again (else: dropping the job).
func can_retry() -> bool:
	return not retried


## The player's call on the pending run: release it, or hold it back. Holding back the first
## time means training the same mission again, weeks later; the second time, giving it up.
## Returns the headlines the world answers with.
func decide(release: bool) -> PackedStringArray:
	assert(not pending.is_empty(), "no run to decide on")
	headlines = []
	headlines.append(CLIMATE_NEWS[_rng.randi_range(0, CLIMATE_NEWS.size() - 1)])
	var m := mission()
	var c: float = pending.capability
	if release and c > 0.0:
		mitigation = minf(0.9, mitigation + _cut())
		released.append({"run": run + 1, "domain": m.domain, "capability": c})
		headlines.append("%s: your model %s" % [m.domain, m.effect % maxi(1, roundi(c * 20.0))])
		known_risk += 3.0 * c
		if not pending.goal_met:
			incidents += 1
			known_risk += 8.0
			headlines.append("%s: your model's mistakes make the evening news" % m.domain)
		if pending.memorised:
			incidents += 1
			known_risk += 10.0
			headlines.append("users find your model repeating its training text word for word")
		hidden_risk += pending.unmarked + (1 if dataset == "archive" and m.id == "batteries" else 0)
	elif not release and can_retry():
		retried = true
		_pass_weeks(HOLD_WEEKS)
		headlines.append("a rival lab says its %s model is \"weeks away\"" % m.domain)
		headlines.append("investors: \"three more weeks for what?\"")
		pending = {}
		return headlines
	elif not release:
		headlines.append("you give up the %s job. a rival lab ships its model instead" % m.domain)
	known_risk = minf(100.0, known_risk)
	run += 1
	retried = false
	pending = {}
	flaws = DataMix.draw_flaws(_rng)
	last_measured = []
	return headlines


func _cut() -> float:
	return MITIGATION_PER_RELEASE * pending.capability * (1.0 if pending.goal_met else 0.5)


func _pass_weeks(n: int) -> void:
	week += n
	temperature += warming_rate() * n / 52.0
