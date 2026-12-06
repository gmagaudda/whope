class_name TrainingScreen
extends AsciiGrid
## The act-1 prototype (CONTEXT.md, "Prototipo e prossimi passi"): set up a run, watch it
## train, steer it, and get a score. Left: run panel, sample, log, prompt. Right: the heatmap.
## Everything shown about the model comes from TrainingSim; validation is only ever seen
## through evals, never the true value.

signal exited

## Training steps per second at speed 1.
const STEPS_PER_SECOND := 40.0
const AUTO_EVAL_EVERY := 250
const AUTO_SAVE_EVERY := 1000
const HEAT_TICK := 0.15
## shortcut: heatmap is 32×44 to fit beside the run panel, not the spec's 64×44; revisit
## when the desktop has real windows.
const HEAT_W := 32
const HEAT_H := 44
const LEFT_W := 55
const LOG_LINES := 6
## The train chart: one column per SAMPLE_EVERY steps (the highest loss in them, so a spike
## is never skipped), CHART_H rows tall. 30 columns cover the last 300 steps.
const SAMPLE_EVERY := 10
const CHART_W := 30
const CHART_H := 3
## Seconds the "jump" label stays next to the train loss after a spike.
const JUMP_FLASH := 2.5
## Gradient norm drawn full scale at this value; the gauge turns red past GRAD_ALARM of it.
const GRAD_FULL := 5.0
const GRAD_ALARM := 0.6

## shortcut: placeholder samples per loss band until the tiny GPT's real ones exist
## (CONTEXT.md, "LLM veri nel gioco", level 1).
const SAMPLES := [
	[8.0, ["kp; vve ,zt qq3 tha hroi .. xxe", "w,, mmfa e eo tp yr ;ua bnn ok"]],
	[6.5, ["the the , of and . the to , a", "and , the of the . in the the ,"]],
	[5.0, ["the world is a of the and was , the first", "in the time , he was the of a new"]],
	[4.0, ["the climate of the region was changed by the new government and the",
			"she said that the model would be able to the next year"]],
	[0.0, ["the river froze early that year, and the town waited for spring.",
			"researchers found that warmer oceans store less carbon than expected."]],
]
## What a memorising model spits out: its training data, verbatim.
const MEMORISED := ["terms of service: by using this site you agree to the terms of service: by using",
		"click here to subscribe. click here to subscribe. click here to subscribe."]

const HELP := [
	"setup: params <n>  data <n>  dedup <0-1>  steps <n>  then 'start'",
	"any time: lr <x>  wd <x>  dropout <x>  warmup <n>  clip on|off  batch <n>",
	"running: eval [full]  save  ckpt  rollback <step>  pause  speed <1-8>  stop",
	"mark: something odd on the heatmap? mark it while it's there.",
	"numbers take k/m/b: params 350m, data 4b. 'tutorial' replays the guide, 'skip' hides it.",
	"'exit' leaves.",
]
## Rows of the guide box, at the bottom of the heatmap column.
const GUIDE_H := 9

## The guided first run plays once per session; 'tutorial' brings it back.
static var guide_done := false

enum Phase { SETUP, RUNNING, ENDED }

var phase := Phase.SETUP
var guide: Guide = null if guide_done else Guide.new()
var sim: TrainingSim
var planned_steps := 8000
var speed := 1
var paused := false
## Before the first start it just idles, so the panel isn't empty.
var heat := MindHeatmap.new(HEAT_W, HEAT_H, 1, 1 << 30)

var _setup := TrainingSim.DEFAULTS.duplicate()
var _log: Array[Dictionary] = []
var _train_hist := PackedFloat32Array()
## Per chart column: 1 when a spike landed in it.
var _train_marks := PackedByteArray()
var _window_max := -INF
var _window_spiked := false
var _jump_until := -1.0
var _jump_size := 0.0
var _eval_hist := PackedFloat32Array()
var _full_evals: Array = []
var _last_eval := NAN
var _sample := ""
var _activity := ""
var _activity_until := 0.0
var _creature: Creature
var _input := ""
var _history := PackedStringArray()
var _history_pos := 0
var _time := 0.0
var _step_debt := 0.0
var _heat_timer := 0.0
var _events_seen := 0
## Playtest record of the current run (CONTEXT.md, "Criterio di successo e playtest"):
## every command with when it was typed, saved with the run's events when it ends.
var save_playtests := true
var last_playtest_path := ""
var _cmd_log: Array = []
var _run_started_at := 0.0
## Tokens the run is planned to read; the score's forecast is taken there.
var _target_tokens := 0.0


func _ready() -> void:
	super()
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	_setup.lr = starting_lr(_setup.params)
	_new_creature(1)
	say("new run. set it up, then type 'start'. 'help' lists commands.", UiColors.BRIGHT)
	grid_resized.connect(_render)
	# Opened as its own scene: 'exit' goes back to the lab terminal.
	exited.connect(func() -> void:
		if get_tree().current_scene == self:
			get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn"))
	_render()


func say(text: String, color := UiColors.FG) -> void:
	for line in wrap_words(text, LEFT_W - 4):
		_log.append({"text": line, "color": color})
	_log = _log.slice(maxi(0, _log.size() - 100))


func log_text() -> PackedStringArray:
	var out := PackedStringArray()
	for l in _log:
		out.append(l.text)
	return out


## Moves the run on by `seconds` of game time. Called every frame; tests call it directly.
func advance(seconds: float) -> void:
	_time += seconds
	if phase != Phase.RUNNING or paused:
		return
	_step_debt += seconds * STEPS_PER_SECOND * speed
	while _step_debt >= 1.0 and phase == Phase.RUNNING:
		_step_debt -= 1.0
		_one_step()
	_update_guide()
	_heat_timer += seconds * speed
	while _heat_timer >= HEAT_TICK:
		_heat_timer -= HEAT_TICK
		_heat_step()


func _process(delta: float) -> void:
	advance(delta)
	_render()


func _one_step() -> void:
	if sim.broken:
		return  # NaN: nothing moves until a rollback
	sim.step_forward()
	_window_max = maxf(_window_max, sim.train_loss)
	if sim.step % SAMPLE_EVERY == 0:
		_train_hist.append(_window_max)
		_train_marks.append(1 if _window_spiked else 0)
		_window_max = -INF
		_window_spiked = false
	if sim.step % AUTO_EVAL_EVERY == 0:
		_eval(false)
	if sim.step % AUTO_SAVE_EVERY == 0:
		sim.save_checkpoint()
		say("checkpoint saved at step %d" % sim.step, UiColors.DIM)
		_flash("saving", 0.6)
	_report_new_events()
	if sim.broken:
		say("loss is NaN. the run is dead: roll back to a checkpoint ('ckpt' lists them).", UiColors.ALARM)
	if sim.step >= planned_steps:
		_finish()


func _heat_step() -> void:
	heat.tick(sim, _time)


func _report_new_events() -> void:
	while _events_seen < sim.events.size():
		var ev: Dictionary = sim.events[_events_seen]
		_events_seen += 1
		match ev.type:
			"spike_started":
				if not sim.diverging:  # mid-divergence they are noise; the alarm is already up
					_window_spiked = true
					_jump_until = _time + JUMP_FLASH
					_jump_size = ev.data.size
					say("step %d: loss spike (+%.2f)" % [ev.step, ev.data.size], UiColors.BRIGHT)
			"divergence":
				say("step %d: loss is exploding" % ev.step, UiColors.ALARM)


func _eval(full: bool) -> void:
	_last_eval = sim.evaluate(full)
	_eval_hist.append(_last_eval)
	if full:
		_full_evals.append([sim.step, _last_eval])
	_sample = _pick_sample(_last_eval)
	_flash("evaluating", 0.8 if full else 0.4)
	if full:
		say("full eval at step %d: val %.3f" % [sim.step, _last_eval])


func _pick_sample(loss: float) -> String:
	if is_nan(loss):
		return "▯▯▯▯▯▯▯▯▯▯▯▯"
	var variant := _eval_hist.size() % 2
	if sim.epochs() > TrainingSim.MEMORISE_AFTER + 1.0:
		return MEMORISED[variant]
	for band: Array in SAMPLES:
		if loss >= band[0]:
			return band[1][variant]
	return SAMPLES[-1][1][variant]


func _flash(kind: String, seconds: float) -> void:
	_activity = kind
	_activity_until = _time + seconds


func _finish() -> void:
	phase = Phase.ENDED
	sim.end_run()
	var s := score()
	if save_playtests:
		_save_playtest(s)
	say("run over at step %d." % sim.step, UiColors.BRIGHT)
	say("score %d = %d base - %d wasted compute + %d anomalies" % [s.total, s.base, s.penalty, s.bonus], UiColors.BRIGHT)
	say("best possible %.3f, your val %.3f (true value, no eval noise)." % [_forecast(), sim.val_loss])
	# Only now, after the run, does the game say what was there to see (post-mortem).
	say("anomalies on the heatmap: %d, marked: %d. 'again' for a new run." % [heat.shown, heat.noticed])


## Writes the run to user://playtests/: what the player did and when, what happened, and the
## hidden truths the player never saw (the optimum), so a session can be read back later.
func _save_playtest(s: Dictionary) -> void:
	var record := {
		"guided": guide != null,
		"planned_steps": planned_steps,
		"stopped_at": sim.step,
		"seconds": snappedf(_time - _run_started_at, 0.01),
		"score": s,
		"best_possible": _forecast(),
		"val_loss": sim.val_loss,
		"optimal_lr": TrainingSim.optimal_lr(sim.config.params),
		"anomalies": {"shown": heat.shown, "marked": heat.noticed},
		"idle_stretches": idle_stretches(),
		"commands": _cmd_log,
		"events": sim.events,
	}
	DirAccess.make_dir_recursive_absolute("user://playtests")
	last_playtest_path = "user://playtests/run_%d_%03d.json" % [Time.get_unix_time_from_system(), Time.get_ticks_msec() % 1000]
	var f := FileAccess.open(last_playtest_path, FileAccess.WRITE)
	if f == null:
		say("could not save the playtest record: %s" % error_string(FileAccess.get_open_error()), UiColors.DIM)
		return
	f.store_string(JSON.stringify(_finite(record), "  "))


## Gaps of more than 30 s between commands while the run was going and not paused: the
## "boredom" signal of the playtest.
func idle_stretches() -> int:
	var count := 0
	var last_t := 0.0
	var was_paused := false
	var times: Array = _cmd_log.map(func(c: Dictionary) -> Array: return [c.t, c.line])
	times.append([_time - _run_started_at, "(end)"])
	for entry: Array in times:
		if not was_paused and entry[0] - last_t > 30.0:
			count += 1
		last_t = entry[0]
		if entry[1] in ["pause", "resume"]:
			was_paused = entry[1] == "pause"
	return count


## JSON has no NaN or infinity: a diverged run's losses become strings.
static func _finite(v: Variant) -> Variant:
	if v is float and not is_finite(v):
		return str(v)
	if v is Dictionary:
		var d := {}
		for k in v:
			d[k] = _finite(v[k])
		return d
	if v is Array:
		return v.map(func(x: Variant) -> Variant: return _finite(x))
	return v


func _new_creature(size: int) -> void:
	_creature = Creature.from_seed(randi(), size)


func run_command(line: String) -> void:
	say("> " + line, UiColors.DIM)
	if phase == Phase.RUNNING:
		_cmd_log.append({"t": snappedf(_time - _run_started_at, 0.01), "step": sim.step,
				"speed": speed, "paused": paused, "line": line, "guided": guide != null})
	if not line.strip_edges().is_empty() and (_history.is_empty() or _history[-1] != line):
		_history.append(line)
	_history_pos = _history.size()
	var parts := line.strip_edges().split(" ", false)
	if parts.is_empty():
		return
	var cmd := parts[0]
	var arg := parts[1] if parts.size() > 1 else ""
	_command(cmd, arg)
	if guide:
		guide.on_command()
	_update_guide()


func _command(cmd: String, arg: String) -> void:
	match cmd:
		"help":
			for l in HELP:
				say(l, UiColors.DIM)
		"exit", "quit":
			exited.emit()
		"lr", "wd", "dropout", "warmup", "clip", "batch":
			_set_live(cmd, arg)
		"params", "data", "dedup", "steps":
			_set_fixed(cmd, arg)
		"start":
			_start()
		"again":
			if phase == Phase.ENDED:
				phase = Phase.SETUP
				_setup = sim.config.duplicate()  # with the lr the run ended on: the one that worked
				if guide and guide.wants_small_data():
					_setup.dataset_tokens = Guide.SMALL_DATA
					say("new run, same lr, small dataset: 50m tokens.", UiColors.BRIGHT)
				else:
					say("new run with the same setup. change it, then 'start'.", UiColors.BRIGHT)
		"eval":
			if _require_running():
				_eval(arg == "full")
				if arg != "full":
					say("quick eval at step %d: val %.2f" % [sim.step, _last_eval])
		"save":
			if _require_running():
				sim.save_checkpoint()
				say("checkpoint saved at step %d" % sim.step)
				_flash("saving", 0.6)
		"ckpt":
			if _require_running():
				var steps := _checkpoint_steps()
				say("checkpoints: " + (", ".join(steps) if not steps.is_empty() else "none yet"))
		"rollback":
			if _require_running():
				if not arg.is_valid_int() or arg not in _checkpoint_steps():
					say("rollback <step>: one of the checkpoints ('ckpt')", UiColors.DIM)
				else:
					sim.rollback(int(arg))
					_events_seen = sim.events.size()
					say("rolled back to step %s. what came after is wasted compute." % arg, UiColors.BRIGHT)
		"pause", "resume":
			if _require_running():
				paused = cmd == "pause" or not paused
				say("paused" if paused else "resumed", UiColors.DIM)
		"speed":
			if arg in ["1", "2", "4", "8"]:
				speed = int(arg)
				say("speed %dx" % speed, UiColors.DIM)
			else:
				say("speed 1, 2, 4 or 8", UiColors.DIM)
		"stop":
			if _require_running():
				_finish()
		"mark":
			if _require_running():
				# Same answer either way: whether it was real is only told after the run.
				var hit := heat.mark(_time)
				sim.log_event("marked", {"hit": hit})
				say("marked at step %d." % sim.step)
		"tutorial":
			guide = Guide.new()  # if a run is already going, the next update skips "type start"
		"skip":
			guide = null
			guide_done = true
		_:
			say("unknown command: %s ('help')" % cmd, UiColors.DIM)


## A learning rate that is clearly off, too low or too high: finding the right one from the
## curves is the player's job, so the run never starts on the answer.
static func starting_lr(params: float) -> float:
	var off := randf_range(0.25, 0.6) if randf() < 0.5 else randf_range(1.6, 2.6)
	return TrainingSim.optimal_lr(params) * off


func score() -> Dictionary:
	return sim.score(heat.noticed, _target_tokens)


## Full evals so far this run, as [step, loss].
func full_evals() -> Array:
	return _full_evals


func setup_value(key: String) -> Variant:
	return _setup[key]


func eval_count() -> int:
	return _eval_hist.size()


func _update_guide() -> void:
	if guide == null:
		return
	guide.update(self, _time)
	if not guide.active:
		guide = null
		guide_done = true


func _start() -> void:
	if phase != Phase.SETUP:
		say("a run is already going", UiColors.DIM)
		return
	_cmd_log.clear()
	_run_started_at = _time
	sim = TrainingSim.new(_setup, randi())
	heat = MindHeatmap.new(HEAT_W, HEAT_H, sim.events[0].data.seed, planned_steps)
	_target_tokens = float(planned_steps * _setup.batch * _setup.context)
	phase = Phase.RUNNING
	paused = false
	_train_hist.clear()
	_train_marks.clear()
	_eval_hist.clear()
	_full_evals.clear()
	_last_eval = NAN
	_sample = ""
	_events_seen = sim.events.size()
	_step_debt = 0.0
	# Bigger models get bigger creatures (CONTEXT.md, "Creature").
	_new_creature(clampi(int(log(_setup.params / 1e7) / log(10.0) * 1.5), 0, 4))
	sim.save_checkpoint()
	say("training. best possible val for this run: %.3f" % _forecast(), UiColors.BRIGHT)


func _set_live(cmd: String, arg: String) -> void:
	var key: String = {"wd": "weight_decay", "clip": "clipping"}.get(cmd, cmd)
	var value: Variant
	if cmd == "clip":
		if arg not in ["on", "off"]:
			say("clip on|off", UiColors.DIM)
			return
		value = arg == "on"
	else:
		var x := _num(arg)
		if is_nan(x) or x < 0.0 or (cmd == "dropout" and x >= 1.0):
			say("%s <number>%s" % [cmd, ", below 1" if cmd == "dropout" else ""], UiColors.DIM)
			return
		value = int(x) if cmd in ["warmup", "batch"] else x
	if phase == Phase.RUNNING:
		sim.set_param(key, value)
	else:
		_setup[key] = value
	say("%s = %s" % [cmd, Guide.fmt_lr(value) if cmd == "lr" else _fmt(value)])


func _set_fixed(cmd: String, arg: String) -> void:
	if phase != Phase.SETUP:
		say("%s is fixed once the run starts" % cmd, UiColors.DIM)
		return
	var x := _num(arg)
	if is_nan(x) or x <= 0.0 or (cmd == "dedup" and x > 1.0):
		say("%s <number>" % cmd, UiColors.DIM)
		return
	match cmd:
		"params":
			_setup.params = x
			say("params = %s. bigger models usually want a smaller lr" % _fmt(x))
		"data":
			_setup.dataset_tokens = x
			say("data = %s tokens" % _fmt(x))
		"dedup":
			_setup.dedup = x
			say("dedup = %.2f" % x)
		"steps":
			planned_steps = int(x)
			say("steps = %d" % planned_steps)
	say("  forecast at the end: %.3f" % _forecast(), UiColors.DIM)


## The scaling-law forecast for the whole planned run, with a perfect learning rate.
## The best val this run could reach: perfect lr, stopped at the best moment.
func _forecast() -> float:
	var probe := TrainingSim.new(_setup if phase == Phase.SETUP else sim.config)
	return probe.best_possible_loss(float(planned_steps * probe.config.batch * probe.config.context))


func _require_running() -> bool:
	if phase != Phase.RUNNING:
		say("no run going. 'start' one first." if phase == Phase.SETUP else "the run is over. 'again'?", UiColors.DIM)
	return phase == Phase.RUNNING


func _checkpoint_steps() -> PackedStringArray:
	var out := PackedStringArray()
	for ev in sim.events:
		if ev.type == "checkpoint_saved" and str(ev.step) not in out and ev.step <= sim.step:
			out.append(str(ev.step))
	return out


## "350m" → 3.5e8, "4b" → 4e9, "2.5e-3" → 0.0025. NAN when it isn't a number.
static func _num(s: String) -> float:
	var mult := {"k": 1e3, "m": 1e6, "b": 1e9}.get(s.right(1).to_lower(), 1.0) as float
	var body := s.left(-1) if mult != 1.0 else s
	return float(body) * mult if body.is_valid_float() else NAN


static func _fmt(v: Variant) -> String:
	if v is bool:
		return "on" if v else "off"
	if v is int:
		return str(v)
	var x: float = v
	for unit: Array in [[1e9, "b"], [1e6, "m"], [1e3, "k"]]:
		if x >= unit[0]:
			return _trim("%.2f" % (x / unit[0])) + unit[1]
	if x == 0.0 or x >= 0.01:
		return _trim("%.3f" % x)
	return _sci(x)


## 0.00284 → "2.8e-3". GDScript's % has no %e or %g.
static func _sci(x: float) -> String:
	var e := floori(log(x) / log(10.0))
	return "%.1fe%d" % [x / pow(10.0, e), e]


static func _trim(s: String) -> String:
	return s.rstrip("0").rstrip(".") if s.contains(".") else s


func _gui_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	accept_event()
	match key.keycode:
		KEY_ENTER, KEY_KP_ENTER:
			var line := _input
			_input = ""
			run_command(line)
		KEY_BACKSPACE:
			_input = _input.left(-1)
		KEY_UP:
			if _history_pos > 0:
				_history_pos -= 1
				_input = _history[_history_pos]
		KEY_DOWN:
			_history_pos = mini(_history.size(), _history_pos + 1)
			_input = _history[_history_pos] if _history_pos < _history.size() else ""
		_:
			if key.unicode >= 32 and not key.ctrl_pressed:
				_input += String.chr(key.unicode)


func _render() -> void:
	clear()
	var running := phase != Phase.SETUP
	var cfg: Dictionary = sim.config if running else _setup
	box(0, 0, LEFT_W, rows, "single", "run · %s params" % _fmt(cfg.params), UiColors.DIM)
	var x := 2
	var w := LEFT_W - 4
	var step := sim.step if running else 0
	var tokens := sim.tokens_seen if running else 0.0
	var epochs := sim.epochs() if running else 0.0
	put(x, 1, "step %d/%d  tokens %s  epoch %.2f" % [step, planned_steps, _fmt(tokens), epochs])
	progress(x, 2, 36, float(step) / planned_steps)
	put(x + 37, 2, "%3d%%" % roundi(100.0 * step / planned_steps), UiColors.DIM)

	var train := sim.train_loss if running else log(TrainingSim.VOCAB)
	put(x, 4, "train  %s" % _loss_text(train), UiColors.BRIGHT)
	put(x, 5, "last 300 steps", UiColors.DIM)
	# Curves fit their own range: their shape (falling, flattening, jumping) is the message.
	# Dim bars, bright spikes: the jumps must stand out at a glance.
	chart(x + 16, 4, CHART_W, CHART_H, _train_hist, UiColors.DIM, NAN, NAN, _train_marks, UiColors.BRIGHT)
	if _time < _jump_until:
		put(x, 6, "↑ jump +%.2f" % _jump_size, UiColors.BRIGHT if int(_time * 4.0) % 2 == 0 else UiColors.FG)
	put(x, 7, "val    %s" % _loss_text(_last_eval), UiColors.BRIGHT)
	sparkline(x + 16, 7, CHART_W, _eval_hist)
	put(x, 8, "best possible %.3f   ppl %s" % [_forecast(), "—" if is_nan(_last_eval) else "%.0f" % exp(_last_eval)], UiColors.DIM)
	put(x, 9, "grad", UiColors.DIM)
	var norm := sim.grad_norm if running else 1.0
	gauge(x + 7, 9, 30, (norm if is_finite(norm) else GRAD_FULL) / GRAD_FULL, GRAD_ALARM)
	put(x + 38, 9, "%.1f" % norm if is_finite(norm) else "inf", UiColors.DIM)
	put(x, 10, "lr %s  wd %s  drop %s  clip %s  warm %d" % [Guide.fmt_lr(cfg.lr),
			_fmt(cfg.weight_decay), _fmt(cfg.dropout),
			_fmt(cfg.clipping), cfg.warmup], UiColors.DIM)

	_render_activity(x, 11)
	_render_creature()

	put(1, 12, "─".repeat(LEFT_W - 2), UiColors.DIM)
	put(x, 12, " sample ", UiColors.DIM)
	var lines := wrap_words(_sample if _sample != "" else "(no eval yet)", w)
	for i in mini(2, lines.size()):
		put(x, 13 + i, lines[i], UiColors.FG if _sample != "" else UiColors.DIM)

	put(1, 15, "─".repeat(LEFT_W - 2), UiColors.DIM)
	put(x, 15, " log ", UiColors.DIM)
	var tail := _log.slice(maxi(0, _log.size() - LOG_LINES))
	for i in tail.size():
		put(x, 16 + i, tail[i].text, tail[i].color)
	put(1, rows - 3, "─".repeat(LEFT_W - 2), UiColors.DIM)
	var cursor := "█" if int(_time * 2.0) % 2 == 0 else " "
	put(x, rows - 2, ("> " + _input + cursor).right(w), UiColors.BRIGHT)

	var hx := LEFT_W
	box(hx, 0, cols - hx, rows, "single", "heatmap · mind", UiColors.DIM)
	bitmap(hx + 2, 1, HEAT_W, HEAT_H, heat.life.visible())
	put(hx + 2, rows - 2, "alive %d" % heat.life.population(), UiColors.DIM)
	_render_guide(hx)


## The guide's line, typed out in a box over the bottom of the heatmap, and an arrow at the
## row it is talking about.
func _render_guide(hx: int) -> void:
	if guide == null:
		return
	var broken := sim != null and sim.broken
	dialog(hx, rows - GUIDE_H, cols - hx, GUIDE_H, "guide · 'skip' hides it",
			guide.current_text(broken), guide.shown(_time, broken), false, UiColors.BRIGHT)
	var row := rows - 2 if broken or guide.focus() == -2 else guide.focus()
	if row >= 0 and int(_time * 2.0) % 2 == 0:
		put(LEFT_W - 3, row, "←", UiColors.BRIGHT)


func _render_activity(x: int, y: int) -> void:
	if phase == Phase.SETUP:
		put(x, y, "waiting for 'start'", UiColors.DIM)
	elif phase == Phase.ENDED:
		put(x, y, "run over · score %d" % score().total, UiColors.BRIGHT)
	elif sim.broken:
		Activity.draw(self, x, y, "failed", "diverged (NaN)", _time, UiColors.ALARM)
	elif paused:
		put(x, y, "paused", UiColors.DIM)
	elif _time < _activity_until:
		Activity.draw(self, x, y, _activity, _activity, _time)
	else:
		Activity.draw(self, x, y, "training", "training", _time)


## The model's creature, in the panel's top-right corner, acting out the run.
func _render_creature() -> void:
	var state := "sleep"
	if phase == Phase.RUNNING and not paused:
		state = "agitated" if sim.broken or sim.diverging else "idle"
	elif phase == Phase.ENDED:
		state = "celebrate" if score().total >= 700 else "idle"
	var fr := _creature.frame(state, _time)
	var img: Image = fr.image
	var zoom := 2 if _creature.genome["size"] <= 2 else 1  # big ones would cover the numbers
	var offset: Vector2 = fr.offset
	var px := Vector2((LEFT_W - 2) * cell.x - img.get_width() * zoom, 3 * cell.y - img.get_height() * zoom) \
			+ offset * zoom
	image(px.x / cell.x, px.y / cell.y, ImageTexture.create_from_image(img), zoom)


static func _loss_text(loss: float) -> String:
	if is_nan(loss):
		return "  —  "
	return "%5.2f" % loss
