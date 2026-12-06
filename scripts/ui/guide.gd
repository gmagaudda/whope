class_name Guide
extends RefCounted
## The guided first run. It explains what is on screen while it happens, then walks the player
## through the one skill that decides the score: finding the learning rate. The method is the
## one practitioners use by hand: the best learning rate is the highest one that doesn't make
## the loss spike. Raise it a notch at a time, watch, and step back once it spikes.
## Each line ends with the exact command to type, so the first run is never a guessing game.

## Each change multiplies or divides the learning rate by this much.
const NOTCH := 1.5
## Steps to watch after each change (10 s at speed 1) before judging it.
const PROBE_STEPS := 400
## Seconds a plain explanation stays up after it is typed out.
const READ_TIME := 4.0
## Never suggest more than this × the optimum: one notch past it the run would diverge.
## The guide knows the optimum but only ever uses it as this safety rail.
const MAX_SUGGESTED_RATIO := 2.9

## Where each stage's arrow points: a panel row, -2 the prompt, -1 nothing.
const FOCUS := {"start": -2, "loss": 4, "val": 7, "probe": 5, "change": 10, "settled": 10,
		"end": -1, "small": 1, "watch": 1, "check": 7, "stop_now": 7, "done": -1}
## Part two: the dataset the second run gets, small enough to be read about six times.
const SMALL_DATA := 5e7
## A full eval this far above the lowest one since memorising began means val has turned.
const TURN_MARGIN := 0.04
## Seconds between the full evals the guide asks for.
const CHECK_EVERY := 3.0
const ANOMALY := "Look at the heatmap: something is crossing it in a straight line. Nothing you set explains it. Type mark while it's still there."

var stage := "start"
var active := true
var _text := ""
var _since := 0.0
var _commands := 0
## The learning rate the guide wants typed next, during "change".
var _target := 0.0
## Whether some learning rate has already spiked: from then on the first calm one is the answer.
var _seen_spikes := false
var _probe_step := 0
var _probe_event := 0
var _probe_lr := 0.0
var _first_probe := true
## The anomaly lesson: shown once, while a glider is on screen, until marked.
var _anomaly_now := false
var _anomaly_since := 0.0
var _taught_mark := false
## Full evals [step, loss] since the data started repeating, for "has val turned?".
var _checks: Array = []
var _check_from := 0


func _init() -> void:
	_say("This console trains a language model: it reads text and learns to guess the next word. Type start and press enter.")


func current_text(broken: bool) -> String:
	if _anomaly_now and not broken:
		return ANOMALY
	if broken:
		return "It blew up: the loss is NaN and the run is dead. Type rollback 0 to go back to the start. Then type lr %s" \
				% fmt_lr(_target if _target > 0.0 else 0.001)
	return _text


## The exact command the current line asks for, or "" when it asks to watch or read.
func suggestion(broken: bool, now := INF) -> String:
	if broken:
		return "rollback 0"
	if _anomaly_now:
		return "mark"
	match stage:
		"start", "small":
			return "start"
		"change":
			return "lr " + fmt_lr(_target)
		"check":
			return "eval full" if age(now) >= CHECK_EVERY else ""
		"stop_now":
			return "stop"
	return ""


## True when the next run should be the small-data lesson ('again' after part one).
func wants_small_data() -> bool:
	return stage == "end"


func focus() -> int:
	return -1 if _anomaly_now else FOCUS[stage]


func age(now: float) -> float:
	return now - _since


## Characters of the current line typed out so far.
func shown(now: float, broken: bool) -> int:
	var since := _anomaly_since if _anomaly_now and not broken else _since
	return AsciiGrid.typed_chars(current_text(broken), now - since)


func on_command() -> void:
	_commands += 1


## Learning rates as a plain decimal anyone can type back: 0.0042, not 4.2e-3.
static func fmt_lr(x: float) -> String:
	return ("%.5f" % x).rstrip("0").rstrip(".")


## Moves on as far as the run allows. Call after every step of the run and every command.
func update(screen: TrainingScreen, now: float) -> void:
	if screen.heat.noticed > 0 or (_anomaly_now and not screen.heat.anomaly_visible(now)):
		_taught_mark = _taught_mark or _anomaly_now or screen.heat.noticed > 0
		_anomaly_now = false
	if not _taught_mark and not _anomaly_now and screen.phase == TrainingScreen.Phase.RUNNING \
			and screen.heat.anomaly_visible(now):
		_anomaly_now = true
		_anomaly_since = now
	for i in 8:  # a few stages can pass in one call; never loop forever
		if not active or not _advance(screen, now):
			return


func _say(text: String, now := 0.0) -> void:
	_text = text
	_since = now
	_commands = 0


func _go(next: String, text: String, now: float) -> void:
	stage = next
	_say(text, now)


func _advance(screen: TrainingScreen, now: float) -> bool:
	var sim := screen.sim
	var running := screen.phase == TrainingScreen.Phase.RUNNING
	match stage:
		"start":
			if running:
				_go("loss", "This is the loss: how wrong its guesses are. 10.8 means guessing at random. Lower is better: you want the lowest val at the end.", now)
				return true
		"loss":
			if shown(now, false) >= _text.length() and age(now) > _text.length() / 40.0 + READ_TIME:
				_go("val", "Every 250 steps the model takes a test: that's val. The sample below is what it writes right now.", now)
				return true
		"val":
			if screen.eval_count() >= 2:
				_start_probe(sim, now)
				return true
		"probe":
			if not running:
				return _to_end(screen, now)
			# After a rollback, or a change the player made on their own, watch again from here.
			if sim.step < _probe_step or not is_equal_approx(sim.config.lr, _probe_lr):
				_start_probe(sim, now)
				return false
			if sim.step - _probe_step < PROBE_STEPS:
				return false
			var spiked := false
			for ev in sim.events.slice(_probe_event):
				spiked = spiked or ev.type == "spike_started"
			var lr: float = sim.config.lr
			if spiked:
				_seen_spikes = true
				_target = lr / NOTCH
				_go("change", "The loss jumped: too fast. Step back one notch. Type lr %s" % fmt_lr(_target), now)
			elif _seen_spikes:
				_go("settled", "No jumps at lr %s, and one notch up it jumped. That's the highest calm lr: close to the best. Let it run. Type speed 4 to go faster." % fmt_lr(lr), now)
			else:
				_target = minf(lr * NOTCH, TrainingSim.optimal_lr(sim.config.params) * MAX_SUGGESTED_RATIO)
				_go("change", "No jumps: it can learn faster. Raise it one notch. Type lr %s" % fmt_lr(_target), now)
			return true
		"change":
			if not running:
				return _to_end(screen, now)
			if _commands > 0 and not sim.broken and absf(sim.config.lr / _target - 1.0) < 0.1:
				_start_probe(sim, now)
				return true
		"settled":
			if not running:
				return _to_end(screen, now)
		"end":
			if screen.phase == TrainingScreen.Phase.SETUP:
				if is_equal_approx(screen.setup_value("dataset_tokens"), SMALL_DATA):
					_go("small", "Run two: a small dataset, 50m tokens. The model will read it about six times; epoch, on the top line, counts how many. Type start.", now)
				else:
					active = false
				return true
			if _commands > 0:
				active = false
				return true
		"small":
			if running:
				_go("watch", "Same lr as before. Watch epoch: past 4, the model has seen everything many times and starts learning it by heart instead of learning the language.", now)
				return true
		"watch":
			if not running:
				return _to_done(screen, now)
			if sim.epochs() >= TrainingSim.MEMORISE_AFTER:
				_checks.clear()
				_check_from = sim.step
				_go("check", "Epoch 4. From here val can turn back up. Quick evals are too noisy to tell; a full eval is precise. Type eval full every few seconds.", now)
				return true
		"check":
			if not running:
				return _to_done(screen, now)
			var since := screen.full_evals().filter(func(c: Array) -> bool: return c[0] >= _check_from)
			if since.size() > _checks.size():
				_checks = since
				var latest: float = _checks[-1][1]
				var lowest: float = _checks.map(func(c: Array) -> float: return c[1]).min()
				if latest > lowest + TURN_MARGIN:
					_go("stop_now", "Val went back up: %.3f, from a low of %.3f, while train keeps falling. That's memorising: every step from now makes it worse. Type stop." % [latest, lowest], now)
				else:
					_say("Val %.3f, lowest %.3f: not turning yet. Type eval full again in a few seconds." % [latest, lowest], now)
				return true
		"stop_now":
			if not running:
				return _to_done(screen, now)
		"done":
			if _commands > 0:
				active = false
				return true
	return false


func _to_done(screen: TrainingScreen, now: float) -> bool:
	var s := screen.score()
	_go("done", "Score %d. Stopping when val turned kept it near its best and wasted little compute. That's the job: the right lr, the right moment to stop, and an eye on the heatmap. Type help for everything else." % s.total, now)
	return true


## Watches the current learning rate for PROBE_STEPS before judging it.
func _start_probe(sim: TrainingSim, now: float) -> void:
	_probe_step = sim.step
	_probe_event = sim.events.size()
	_probe_lr = sim.config.lr
	if _first_probe:
		_first_probe = false
		_go("probe", "Now the skill that decides your score: the learning rate (lr), how fast it learns. The best lr is the highest one that makes no jumps in the loss. A jump shows as a bright spike in the train chart.", now)
	else:
		_go("probe", "Watching lr %s for 10 seconds. A jump: a bright spike in the chart and \"jump\" under train. Grad climbs just before it." % fmt_lr(_probe_lr), now)


func _to_end(screen: TrainingScreen, now: float) -> bool:
	_go("end", "Score %d: how close val got to the best possible, minus wasted compute. Next, a second skill: knowing when to stop. Type again for a run on a small dataset." % screen.score().total, now)
	return true
