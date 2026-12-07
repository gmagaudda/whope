class_name TrainingScreen
extends AsciiGrid
## The act-1 prototype (CONTEXT.md, "Prototipo e prossimi passi"): set up a run, watch it
## train, steer it, and get a score. Left: the run panel, and under it the control deck,
## knobs, a switch, a lever and buttons you work with the mouse (or keys). Right: the heatmap,
## and under it the guide and the log. Every control acts through run_command(), the same
## commands the tests and the guide's bot type.
## Everything shown about the model comes from TrainingSim; validation is only ever seen
## through evals, never the true value.

signal exited

## Training steps per second at speed 1.
const STEPS_PER_SECOND := 40.0
const AUTO_EVAL_EVERY := 250
const AUTO_SAVE_EVERY := 1000
const HEAT_TICK := 0.15
## shortcut: heatmap is 32×24 to fit beside the run panel and the deck, not the spec's
## 64×44; revisit when the desktop has real windows.
const HEAT_W := 32
const HEAT_H := 24
const LEFT_W := 55
## Rows of the run panel; the control deck fills the rest of the left column.
const RUN_H := 12
## Width the log wraps at, in the box under the heatmap.
const LOG_W := 32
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
	"turn knobs: click their left half (down) or right half (up), or scroll.",
	"keys: enter start/stop, space pause, e eval, f full eval, s save, m mark, ← → lr, 1-4 speed, g guide, esc exit.",
	"click a ▲ under the progress bar to roll back to that checkpoint.",
]
## Rows of the guide box, under the heatmap.
const GUIDE_H := 8

## The knobs' ladders. LR goes up by the guide's notch (×1.5) per click.
const MODEL_LADDER := [3e7, 6e7, 1.24e8, 3.5e8, 7.6e8, 1.5e9]
const DATA_LADDER := [5e7, 1e8, 2e8, 5e8, 1e9, 2e9, 5e9, 1e10]
const DEDUP_LADDER := [0.2, 0.4, 0.6, 0.8, 1.0]
const STEPS_LADDER := [2000, 4000, 8000, 12000, 16000]
const WD_LADDER := [0.0, 0.01, 0.03, 0.1, 0.3]
const DROPOUT_LADDER := [0.0, 0.05, 0.1, 0.2, 0.3]
const WARMUP_LADDER := [0, 100, 250, 500, 1000, 2000]
const SPEEDS := [1, 2, 4, 8]
## What a memorising, uneasy model writes when an anomaly is on the heatmap: too good, too sure.
const EERIE := ["sow before the fourteenth. the rain will not come this year.",
		"the eastern districts will report late. plant early there."]
## Which controls each deck section holds, to tell the locked ones.
const SECTION_CONTROLS := [["params", "data", "dedup", "steps"], ["speed"], ["lr"], ["wd", "dropout"], ["warmup", "clip"]]
## The second lesson of the guide (when to stop) has been played.
static var taught_stop := false
## Where the guide's non-control focus points: rows of the run panel.
const FOCUS_ROWS := {"chart": 4, "val": 7, "epoch": 1}

## The guided first run plays once per session; 'tutorial' brings it back.
static var guide_done := false
## The cycle carried across scenes when the run's data comes from the mixer and back.
static var carried_cycle: CycleState

enum Phase { SETUP, RUNNING, ENDED }

var phase := Phase.SETUP
var guide: Guide = null if guide_done else Guide.new()
var sim: TrainingSim
var planned_steps := 8000
var speed := 1
var paused := false
## Before the first start it just idles, so the panel isn't empty.
var heat := MindHeatmap.new(HEAT_W, HEAT_H, 1, 1 << 30)
## The cycle this console is part of: clocks, compute budget, the runs so far.
var cycle := CycleState.new(randi())
var report: ReportScreen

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
## The deck: knobs by the command they send, buttons by id, and where each control sits
## on the grid (x, y, w, h in cells).
var knobs := {}
var buttons := {}
var clip_switch: DeckSwitch
var speed_lever: DeckLever
var _deck_cells := {}
## Checkpoint marker under the mouse: its step, or -1.
var _hover_ckpt := -1
## Controls touched since this mission began: new ones blink until then.
var _touched := {}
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
	UiColors.phosphor = UiColors.PHOSPHOR.green
	if carried_cycle:
		cycle = carried_cycle
	_setup.lr = starting_lr(_setup.params)
	_new_creature(1)
	_build_deck()
	_apply_mission()
	say("new run. set it up with the knobs, then press START.", UiColors.BRIGHT)
	grid_resized.connect(_place_deck)
	grid_resized.connect(_render)
	# Opened as its own scene: 'exit' goes back to the lab terminal.
	exited.connect(func() -> void:
		if get_tree().current_scene == self:
			get_tree().change_scene_to_file.call_deferred("res://scenes/main.tscn"))
	_render()
	# The briefing of the first mission, only when this is the game (not a test harness).
	# With data from the mixer, the request was already on the mixer's screen.
	if get_tree().current_scene == self and cycle.mix.is_empty():
		open_report.call_deferred()


func say(text: String, color := UiColors.FG) -> void:
	# A knob turned several clicks: one line, for the value it ended on.
	var eq := text.find(" = ")
	var key := text.left(eq + 3) if eq > 0 else ""
	while key != "" and not _log.is_empty() and _log[-1].key == key:
		_log.pop_back()
	for line in wrap_words(text, LOG_W):
		_log.append({"text": line, "color": color, "key": key})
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
		say("loss is NaN. the run is dead: click a ▲ under the progress bar to roll back.", UiColors.ALARM)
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
	if cycle.mission().anomalies > 1 and heat.anomaly_visible(_time):
		return EERIE[variant]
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
	cycle.record_run({"val_loss": sim.val_loss, "epochs": sim.epochs(), "steps": sim.step,
			"params": sim.config.params, "dedup": sim.config.dedup, "anomalies_shown": heat.shown, "anomalies_marked": heat.noticed,
			"score": s.total, "best_possible": _forecast()})
	say("run over at step %d." % sim.step, UiColors.BRIGHT)
	say("score %d = %d base - %d wasted compute + %d anomalies" % [s.total, s.base, s.penalty, s.bonus], UiColors.BRIGHT)
	say("best possible %.3f, your val %.3f (true value, no eval noise)." % [_forecast(), sim.val_loss])
	# Only now, after the run, does the game say what was there to see (post-mortem).
	say("anomalies on the heatmap: %d, marked: %d. NEXT for the report." % [heat.shown, heat.noticed])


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


## Runs one command. The deck sends them with echo off: the control moving is the echo.
func run_command(line: String, echo := true) -> void:
	if echo:
		say("> " + line, UiColors.DIM)
	if phase == Phase.RUNNING:
		_cmd_log.append({"t": snappedf(_time - _run_started_at, 0.01), "step": sim.step,
				"speed": speed, "paused": paused, "line": line, "guided": guide != null})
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
				_train_hist.clear()
				_train_marks.clear()
				_eval_hist.clear()
				_last_eval = NAN
				_sample = ""
				_apply_mission()
				say("run %d: %s. same lr as last time." % [cycle.run + 1, cycle.mission().domain], UiColors.BRIGHT)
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
					say("rollback <step>: one of the checkpoints", UiColors.DIM)
				else:
					sim.rollback(int(arg))
					_events_seen = sim.events.size()
					# The chart shows the run as it is now: drop what came after the checkpoint.
					_train_hist = _train_hist.slice(0, sim.step / SAMPLE_EVERY)
					_train_marks = _train_marks.slice(0, _train_hist.size())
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
		"main":  # the big button: whatever the run needs next
			_command({Phase.SETUP: "start", Phase.RUNNING: "stop", Phase.ENDED: "again"}[phase], "")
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
			say("unknown command: %s" % cmd, UiColors.DIM)


## A learning rate on the LR knob that is clearly off, too low or too high: finding the right
## one from the curves is the player's job, so the run never starts on the answer.
static func starting_lr(params: float) -> float:
	var low := []
	var high := []
	for v: float in lr_ladder():
		var r := v / TrainingSim.optimal_lr(params)
		if r >= 0.25 and r <= 0.6:
			low.append(v)
		elif r >= 1.6 and r <= 2.6:
			high.append(v)
	var side := low if (randf() < 0.5 and not low.is_empty()) or high.is_empty() else high
	return side[randi() % side.size()]


## The LR knob's values: 1e-4 up by the guide's notch, one per click.
static func lr_ladder() -> Array:
	var out := []
	for k in 14:
		out.append(1e-4 * pow(Guide.NOTCH, k))
	return out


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
	if guide.stage == "done":
		taught_stop = true
	if not guide.active:
		guide = null
		guide_done = true


func _start() -> void:
	if phase != Phase.SETUP:
		say("a run is already going", UiColors.DIM)
		return
	if start_blocked() != "":
		say(start_blocked(), UiColors.BRIGHT)
		return
	_cmd_log.clear()
	_run_started_at = _time
	sim = TrainingSim.new(_setup, randi())
	heat = MindHeatmap.new(HEAT_W, HEAT_H, sim.events[0].data.seed, planned_steps, cycle.mission().anomalies)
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
			say("params = %s. bigger ones want a smaller lr" % _fmt(x))
		"data":
			_setup.dataset_tokens = x
			say("data = %s tokens" % _fmt(x))
		"dedup":
			_setup.dedup = x
			say("dedup = %.2f" % x)
		"steps":
			planned_steps = int(x)
			say("steps = %d" % planned_steps)


## The scaling-law forecast for the whole planned run, with a perfect learning rate.
## The best val this run could reach: perfect lr, stopped at the best moment.
func _forecast() -> float:
	var probe := TrainingSim.new(_setup if phase == Phase.SETUP else sim.config)
	return probe.best_possible_loss(float(planned_steps * probe.config.batch * probe.config.context))


func _require_running() -> bool:
	if phase != Phase.RUNNING:
		say("no run going: press START first." if phase == Phase.SETUP else "the run is over: NEXT?", UiColors.DIM)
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
	var e := floori(log(x) / log(10.0) + 1e-9)
	return "%.1fe%d" % [x / pow(10.0, e), e]


static func _trim(s: String) -> String:
	return s.rstrip("0").rstrip(".") if s.contains(".") else s


## Keys stand in for the deck's controls, for those who'd rather not reach for the mouse.
const KEYS := {KEY_ENTER: "main", KEY_KP_ENTER: "main", KEY_SPACE: "pause", KEY_E: "eval",
		KEY_F: "eval full", KEY_S: "save", KEY_M: "mark", KEY_ESCAPE: "exit"}


func _gui_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm:
		var was := _hover_ckpt
		_hover_ckpt = _ckpt_at(mm.position)
		if _hover_ckpt != was:
			mouse_default_cursor_shape = CURSOR_POINTING_HAND if _hover_ckpt >= 0 else CURSOR_ARROW
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and _ckpt_at(mb.position) >= 0:
		_act("rollback %d" % _ckpt_at(mb.position))
		accept_event()
		return
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo and key.keycode not in [KEY_LEFT, KEY_RIGHT]:
		return
	accept_event()
	if key.keycode in KEYS:
		var line: String = KEYS[key.keycode]
		if line == "pause" and paused:
			line = "resume"
		_press_visual(line)
		_act(line)
	elif key.keycode in [KEY_LEFT, KEY_RIGHT]:
		knobs.lr.turn(1 if key.keycode == KEY_RIGHT else -1)
	elif key.keycode >= KEY_1 and key.keycode <= KEY_4:
		speed_lever.pull(key.keycode - KEY_1)
	elif key.keycode == KEY_G:
		_act("skip" if guide else "tutorial")


## A command from the deck or a key: no echo in the log, the control moving says it.
## NEXT at the end of a run opens the report; that isn't a command (the guide waits on).
func _act(line: String) -> void:
	if line == "main" and phase == Phase.ENDED:
		open_report()
		return
	run_command(line, false)


## Fits the setup to the mission being prepared: its dataset, its model sizes, its guide.
func _apply_mission() -> void:
	var m := cycle.mission()
	var data := cycle.mission_data()
	if not data.is_empty():
		_setup.dataset_tokens = data[0]
		_setup.dedup = data[1]
	var ladder_lo := MODEL_LADDER.find(m.get("min_params", MODEL_LADDER[0]))
	var ladder_hi := MODEL_LADDER.find(m.get("max_params", MODEL_LADDER[-1]))
	_setup.params = clampf(_setup.params, MODEL_LADDER[ladder_lo], MODEL_LADDER[ladder_hi])
	if not knobs.is_empty():
		knobs.params.lo = ladder_lo
		knobs.params.hi = ladder_hi
	_touched.clear()
	# The second lesson belongs to the small-data mission.
	if m.id == "crops" and not taught_stop and guide == null:
		guide = Guide.new()
		guide.start_part_two(_time)


## Compute the planned run would spend.
func setup_cost() -> float:
	return CycleState.run_cost(_setup.params, planned_steps, _setup.batch, _setup.context)


func over_budget() -> bool:
	return setup_cost() > cycle.budget * 1.0001


## Why START can't be pressed now, or "".
func start_blocked() -> String:
	if cycle.needs_choice():
		return "choose the data first."
	if over_budget():
		return "over the compute budget: a smaller MODEL or fewer STEPS."
	return ""


## The report over the console: evaluate, decide, the world reacts; or, before the first
## run, the first mission's briefing.
func open_report() -> void:
	if report != null or phase == Phase.RUNNING:
		return
	report = ReportScreen.new(self)
	add_child(report)
	report.grab_focus()


## Called by the report once the world has answered: set up the next run, or a new cycle.
func next_run(new_cycle := false) -> void:
	if new_cycle:
		cycle = CycleState.new(randi())
	# A run built on the mixer: back to the mixer for the next one.
	if not cycle.mix.is_empty() and get_tree().current_scene == self:
		cycle.mix = {}
		carried_cycle = cycle
		get_tree().change_scene_to_file.call_deferred("res://scenes/mixer.tscn")
		return
	if report:
		report.queue_free()
		report = null
	grab_focus()
	if phase == Phase.ENDED:
		run_command("again", false)
	else:
		_apply_mission()


## Lights the button a key stands for, so the key and the button feel like one thing.
func _press_visual(line: String) -> void:
	var id := {"eval full": "full", "resume": "pause"}.get(line, line) as String
	if buttons.has(id):
		buttons[id]._lit = DeckButton.FLASH
		buttons[id].queue_redraw()


func _build_deck() -> void:
	# Two bands of knobs in titled sections (see _render_deck_frames), buttons under them.
	var y := RUN_H
	_knob("MODEL", "params", MODEL_LADDER, Rect2i(1, y, 9, 4), _fmt, "selector")
	_knob("DATA", "data", DATA_LADDER, Rect2i(10, y, 9, 4), _fmt, "selector")
	_knob("DEDUP", "dedup", DEDUP_LADDER, Rect2i(19, y, 9, 4), _fmt, "selector")
	_knob("STEPS", "steps", STEPS_LADDER, Rect2i(28, y, 9, 4), func(v: Variant) -> String: return "%dk" % (v / 1000), "selector")
	speed_lever = DeckLever.new("SPEED", SPEEDS.map(func(v: int) -> String: return "%dx" % v))
	speed_lever.changed.connect(func(i: int) -> void: _act("speed %d" % SPEEDS[i]))
	_add(speed_lever, Rect2i(39, y, 14, 4))
	_knob("LR", "lr", lr_ladder(), Rect2i(5, y + 5, 9, 4), Guide.fmt_lr, "big")
	_knob("DECAY", "wd", WD_LADDER, Rect2i(19, y + 5, 9, 4), _fmt, "small")
	_knob("DROPOUT", "dropout", DROPOUT_LADDER, Rect2i(28, y + 5, 9, 4), _fmt, "small")
	_knob("WARMUP", "warmup", WARMUP_LADDER, Rect2i(38, y + 5, 9, 4), _fmt, "bar")
	clip_switch = DeckSwitch.new("CLIP")
	clip_switch.toggled.connect(func(on: bool) -> void:
		_touched.clip = true
		_act("clip on" if on else "clip off"))
	_add(clip_switch, Rect2i(47, y + 5, 7, 4))
	var x := 2
	for b: Array in [["main", "START", "enter", 9], ["pause", "PAUSE", "space", 9], ["eval", "EVAL", "e", 7],
			["full", "FULL", "f", 7], ["save", "SAVE", "s", 7], ["mark", "MARK", "m", 7]]:
		var button := DeckButton.new(b[1], b[2])
		var line: String = {"full": "eval full"}.get(b[0], b[0])
		button.pressed.connect(func() -> void: _act("resume" if line == "pause" and paused else line))
		buttons[b[0]] = button
		_add(button, Rect2i(x, y + 10, b[3], 3))
		x += b[3] + 1
	_place_deck()


func _knob(name_: String, cmd: String, ladder: Array, cells: Rect2i, fmt: Callable, style: String) -> void:
	var k := DeckKnob.new(name_, ladder, fmt, style)
	k.changed.connect(func(i: int) -> void:
		_touched[cmd] = true
		_act("%s %s" % [cmd, str(ladder[i])]))
	knobs[cmd] = k
	_add(k, cells)


func _add(c: DeckControl, cells: Rect2i) -> void:
	add_child(c)
	_deck_cells[c] = cells


func _place_deck() -> void:
	for c: DeckControl in _deck_cells:
		var r: Rect2i = _deck_cells[c]
		c.place(self, r.position.x, r.position.y, r.size.x, r.size.y)


## Points every control at the run's current values, enables what makes sense in this phase,
## and lights the one the guide is talking about.
func _sync_deck() -> void:
	if knobs.is_empty():
		return
	var running := phase == Phase.RUNNING
	var cfg: Dictionary = sim.config if phase != Phase.SETUP else _setup
	var shown := {"params": cfg.params, "data": cfg.dataset_tokens, "dedup": cfg.dedup,
			"steps": planned_steps, "lr": cfg.lr, "wd": cfg.weight_decay, "dropout": cfg.dropout,
			"warmup": cfg.warmup}
	var open := cycle.unlocked()
	for cmd: String in knobs:
		knobs[cmd].show_value(float(shown[cmd]))
		knobs[cmd].visible = cmd in open
		knobs[cmd].enabled = cmd in open and (phase == Phase.SETUP or cmd not in ["params", "data", "dedup", "steps"])
	# A mission's own dataset is fixed: the DATA knob shows it, but can't change it.
	knobs.data.enabled = knobs.data.enabled and cycle.mission_data().is_empty()
	knobs.dedup.enabled = knobs.dedup.enabled and cycle.mix.is_empty()
	clip_switch.on = cfg.clipping
	clip_switch.visible = "clip" in open
	clip_switch.enabled = clip_switch.visible
	speed_lever.visible = "speed" in open
	speed_lever.index = SPEEDS.find(speed)
	buttons.main.label = {Phase.SETUP: "START", Phase.RUNNING: "STOP", Phase.ENDED: "NEXT"}[phase]
	buttons.main.enabled = phase != Phase.SETUP or start_blocked() == ""
	buttons.pause.label = "RESUME" if paused else "PAUSE"
	for id in ["pause", "eval", "full", "save", "mark"]:
		buttons[id].enabled = running
	var focus := guide.focus(sim != null and sim.broken) if guide else ""
	# What this mission just added blinks until it's been touched.
	var fresh: Array = cycle.mission().get("unlocks", []) if cycle.run > 0 else []
	for c: DeckControl in _deck_cells:
		c.highlight = false
	for id: String in fresh:
		var c: DeckControl = clip_switch if id == "clip" else knobs.get(id)
		if c and not _touched.has(id):
			c.highlight = true
	if focus == "lr" or focus == "speed":
		(knobs.lr if focus == "lr" else speed_lever).highlight = true
	elif buttons.has(focus):
		buttons[focus].highlight = true
	for c: DeckControl in _deck_cells:
		c.queue_redraw()


## Checkpoints as markers under the progress bar: [step, column].
func _ckpt_markers() -> Array:
	if phase != Phase.RUNNING:
		return []
	return Array(_checkpoint_steps()).map(func(st: String) -> Array:
		return [int(st), 2 + roundi(float(st) / planned_steps * 35.0)])


## The checkpoint whose marker is under the pixel position p, or -1.
func _ckpt_at(p: Vector2) -> int:
	var c := ((p - cell_origin()) / cell).floor()
	if int(c.y) != 3:
		return -1
	var hit := -1
	for m: Array in _ckpt_markers():
		if m[1] == int(c.x):
			hit = m[0]  # markers sharing a cell: the latest, the one you most likely want
	return hit


func _render() -> void:
	clear()
	_sync_deck()
	var running := phase != Phase.SETUP
	var cfg: Dictionary = sim.config if running else _setup
	box(0, 0, LEFT_W, RUN_H, "single", "run %d of %d · %s · week %d" % [mini(cycle.run + 1, CycleState.RUNS),
			CycleState.RUNS, cycle.mission().domain, cycle.week], UiColors.DIM)
	var x := 2
	var w := LEFT_W - 4
	var step := sim.step if running else 0
	var tokens := sim.tokens_seen if running else 0.0
	var epochs := sim.epochs() if running else 0.0
	put(x, 1, "step %d/%d  tokens %s  epoch %.2f" % [step, planned_steps, _fmt(tokens), epochs])
	progress(x, 2, 36, float(step) / planned_steps)
	put(x + 37, 2, "%3d%%" % roundi(100.0 * step / planned_steps), UiColors.DIM)
	_render_checkpoints()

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
	_render_activity(x + 34, 8)
	put(x, 9, "grad", UiColors.DIM)
	var norm := sim.grad_norm if running else 1.0
	gauge(x + 7, 9, 30, (norm if is_finite(norm) else GRAD_FULL) / GRAD_FULL, GRAD_ALARM)
	put(x + 38, 9, "%.1f" % norm if is_finite(norm) else "inf", UiColors.DIM)
	put(x, 10, "says", UiColors.DIM)
	put(x + 7, 10, (_sample if _sample != "" else "(nothing yet: no eval)").left(w - 7), UiColors.FG if _sample != "" else UiColors.DIM)
	_render_creature()

	_render_deck_frames()

	var hx := LEFT_W
	box(hx, 0, cols - hx, HEAT_H / 2 + 2, "single", "heatmap · mind · alive %d" % heat.life.population(), UiColors.DIM)
	bitmap(hx + 2, 1, HEAT_W, HEAT_H, heat.life.visible())
	var ly := HEAT_H / 2 + 2
	box(hx, ly, cols - hx, rows - ly, "single", "log", UiColors.DIM)
	var log_rows := rows - ly - 2 - (GUIDE_H - 1 if guide else 0)
	var tail := _log.slice(maxi(0, _log.size() - log_rows))
	for i in tail.size():
		put(hx + 2, rows - 1 - tail.size() + i, tail[i].text, tail[i].color)
	_render_guide(hx, ly)


## The deck's sections: one titled frame per group of controls, sharing edges with each
## other and with the run panel above (its bottom edge is their top edge).
const DECK_SECTIONS := [
	[0, 38, 0, "setup · fixed once it runs"], [37, 18, 0, "pace"],
	[0, 19, 5, "learning"], [18, 20, 5, "regularise"], [37, 18, 5, "stability"],
]


func _render_deck_frames() -> void:
	var top := RUN_H - 1
	var open := cycle.unlocked()
	for i in DECK_SECTIONS.size():
		var sec: Array = DECK_SECTIONS[i]
		var locked: bool = not SECTION_CONTROLS[i].any(func(id: String) -> bool: return id in open)
		box(sec[0], top + sec[2], sec[1], 6, "single", sec[3], UiColors.DIM)
		if locked:
			put(sec[0] + (sec[1] - 6) / 2, top + sec[2] + 3, "locked", UiColors.DIM)
	# The setup's title is its compute bill: what the planned run costs of this run's budget.
	if phase == Phase.SETUP:
		var bill := "setup · %s: %s / %s" % ["OVER" if over_budget() else "compute", _sci(setup_cost()), _sci(cycle.budget)]
		put(2, top, " %s " % bill, UiColors.BRIGHT if over_budget() else UiColors.DIM)
	# Where edges meet, the right junctions instead of corners.
	for j: Array in [[0, 0, "├"], [37, 0, "┬"], [LEFT_W - 1, 0, "┤"], [0, 5, "├"], [18, 5, "┬"],
			[37, 5, "┼"], [LEFT_W - 1, 5, "┤"], [18, 10, "┴"], [37, 10, "┴"]]:
		put(j[0], top + j[1], j[2], UiColors.DIM)


## Checkpoint markers under the progress bar; the one under the mouse says what a click does.
func _render_checkpoints() -> void:
	var focus := guide.focus(sim != null and sim.broken) if guide else ""
	var blink := int(_time * 3.0) % 2 == 0
	for m: Array in _ckpt_markers():
		var lit: bool = m[0] == _hover_ckpt or (focus == "ckpt" and m[0] == 0 and blink)
		put(m[1], 3, "▲", UiColors.BRIGHT if lit else UiColors.DIM)
	if _hover_ckpt >= 0:
		put(40, 3, "back to %d" % _hover_ckpt, UiColors.BRIGHT)


## The guide's line, typed out in a box under the heatmap, and an arrow at the panel row it
## is talking about (controls light up by themselves, see _sync_deck()).
func _render_guide(hx: int, y: int) -> void:
	if guide == null:
		return
	var broken := sim != null and sim.broken
	dialog(hx, y, cols - hx, GUIDE_H, "guide · g hides it",
			guide.current_text(broken), guide.shown(_time, broken), false, UiColors.BRIGHT)
	var focus := guide.focus(broken)
	if FOCUS_ROWS.has(focus) and int(_time * 2.0) % 2 == 0:
		put(LEFT_W - 3, FOCUS_ROWS[focus], "←", UiColors.BRIGHT)


func _render_activity(x: int, y: int) -> void:
	if phase == Phase.SETUP:
		put(x, y, "ready", UiColors.DIM)
	elif phase == Phase.ENDED:
		put(x, y, "score %d" % score().total, UiColors.BRIGHT)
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
