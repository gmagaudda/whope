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
		"end": -1}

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


func _init() -> void:
	_say("This console trains a language model: it reads text and learns to guess the next word. Type start and press enter.")


func current_text(broken: bool) -> String:
	if broken:
		return "It blew up: the loss is NaN and the run is dead. Type rollback 0 to go back to the start. Then type lr %s" \
				% fmt_lr(_target if _target > 0.0 else 0.001)
	return _text


## The exact command the current line asks for, or "" when it asks to watch or read.
func suggestion(broken: bool) -> String:
	if broken:
		return "rollback 0"
	match stage:
		"start":
			return "start"
		"change":
			return "lr " + fmt_lr(_target)
	return ""


func focus() -> int:
	return FOCUS[stage]


func age(now: float) -> float:
	return now - _since


## Characters of the current line typed out so far.
func shown(now: float, broken: bool) -> int:
	return AsciiGrid.typed_chars(current_text(broken), age(now))


func on_command() -> void:
	_commands += 1


## Learning rates as a plain decimal anyone can type back: 0.0042, not 4.2e-3.
static func fmt_lr(x: float) -> String:
	return ("%.5f" % x).rstrip("0").rstrip(".")


## Moves on as far as the run allows. Call after every step of the run and every command.
func update(screen: TrainingScreen, now: float) -> void:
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
			if _commands > 0:
				active = false
				return true
	return false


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
	_go("end", "Score: how close val got to the forecast, what a perfect lr would reach, minus wasted compute. Next run, start from lr %s: type again. help lists the rest." % fmt_lr(screen.sim.config.lr), now)
	return true
