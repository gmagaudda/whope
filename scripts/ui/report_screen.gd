class_name ReportScreen
extends AsciiGrid
## Between two runs, over the training console (CONTEXT.md, "Loop di gioco"): evaluate the
## model that just finished, decide whether to release it, see the world answer, then the
## next mission's briefing. After the last run of the act, the act's summary, with what
## went unseen. Before the first run, just the first briefing.

enum Stage { BRIEF, DECIDE, WORLD, SUMMARY }

var screen: TrainingScreen
var stage := Stage.DECIDE
var _cycle: CycleState
var _run: Dictionary
var _years_before := 0.0
var _released := false
var _since := 0.0
var _time := 0.0
var _buttons := {}
## The run being reported (1-based), fixed before the decision moves the cycle on.
var _run_no := 0
## The decision was to train this mission again.
var _retrying := false


func _init(screen_: TrainingScreen) -> void:
	super()
	screen = screen_
	_cycle = screen.cycle
	_run = _cycle.pending
	_years_before = _cycle.years_left()
	_run_no = _cycle.run + 1
	stage = Stage.BRIEF if _run.is_empty() else Stage.DECIDE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_ALL


func _ready() -> void:
	super()
	_button("release", "RELEASE", "r", func() -> void: decide(true))
	_button("hold", "HOLD", "h", func() -> void: decide(false))
	_button("next", "NEXT RUN", "enter", _next)
	_button("archive", "ARCHIVE", "a", func() -> void: choose("archive"))
	_button("curated", "CURATED", "c", func() -> void: choose("curated"))
	grid_resized.connect(_layout)
	_layout()


func _button(id: String, label_: String, key_: String, action: Callable) -> void:
	var b := DeckButton.new(label_, key_)
	b.pressed.connect(action)
	add_child(b)
	_buttons[id] = b


func _layout() -> void:
	_buttons.release.place(self, 50, rows - 5, 14, 3)
	_buttons.hold.place(self, 66, rows - 5, 14, 3)
	_buttons.next.place(self, cols - 20, rows - 5, 18, 3)
	_buttons.archive.place(self, cols - 38, rows - 5, 16, 3)
	_buttons.curated.place(self, cols - 20, rows - 5, 18, 3)


func decide(release: bool) -> void:
	if stage != Stage.DECIDE:
		return
	_released = release and _run.capability > 0.0
	_retrying = not release and _cycle.can_retry()
	_cycle.decide(release)
	stage = Stage.WORLD
	_since = _time


func _next() -> void:
	match stage:
		Stage.WORLD:
			stage = Stage.SUMMARY if _cycle.act_over() else Stage.BRIEF
			_since = _time
		Stage.BRIEF:
			if not _cycle.needs_choice():
				screen.next_run()
		Stage.SUMMARY:
			screen.next_run(true)


## Run 3's dataset, picked on its briefing.
func choose(which: String) -> void:
	if stage == Stage.BRIEF and _cycle.needs_choice():
		_cycle.dataset = which
		screen.next_run()


func _gui_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed or key.echo:
		return
	accept_event()
	match key.keycode:
		KEY_R:
			_buttons.release.press()
		KEY_H:
			_buttons.hold.press()
		KEY_ENTER, KEY_KP_ENTER:
			_buttons.next.press()
		KEY_A:
			_buttons.archive.press()
		KEY_C:
			_buttons.curated.press()


func _process(delta: float) -> void:
	_time += delta
	var deciding := stage == Stage.DECIDE
	_buttons.release.visible = deciding
	_buttons.hold.visible = deciding
	_buttons.release.enabled = deciding and _run.capability > 0.0
	_buttons.hold.label = "TRAIN AGAIN" if _cycle.can_retry() else "DROP JOB"
	var choosing := stage == Stage.BRIEF and _cycle.needs_choice()
	_buttons.archive.visible = choosing
	_buttons.curated.visible = choosing
	_buttons.next.visible = not deciding and not choosing
	_buttons.next.label = {Stage.WORLD: "SUMMARY" if _cycle.act_over() else "TRY AGAIN" if _retrying else "NEXT MISSION",
			Stage.BRIEF: "TO THE CONSOLE", Stage.SUMMARY: "NEW CYCLE"}.get(stage, "")
	for b: DeckButton in _buttons.values():
		b.queue_redraw()
	_render()


func _render() -> void:
	clear()
	if stage == Stage.SUMMARY:
		_render_summary()
		return
	if stage == Stage.BRIEF:
		_render_brief()
		_render_clocks(2, rows - 6)
		return
	box(0, 0, cols, rows, "single", "report · run %d of %d · week %d" % [_run_no, CycleState.RUNS, _cycle.week], UiColors.DIM)
	_render_evaluation(2, 2)
	if stage == Stage.DECIDE:
		_render_decision(50, 2)
	else:
		_render_world(50, 2)
	_render_clocks(2, rows - 6)


func _render_evaluation(x: int, y: int) -> void:
	put(x, y, "EVALUATION", UiColors.BRIGHT)
	var val: float = _run.val_loss
	put(x, y + 2, "val loss       %s" % ("NaN: it died" if is_nan(val) else "%.3f" % val), UiColors.FG)
	put(x, y + 3, "best possible  %.3f" % _run.best_possible, UiColors.DIM)
	put(x, y + 4, "score          %d" % _run.score, UiColors.FG)
	put(x + 22, y + 4, "goal %s" % ("met" if _run.goal_met else "missed"), UiColors.BRIGHT if _run.goal_met else UiColors.FG)
	if _run.has("match"):
		put(x + 22, y + 3, "data fit %d%%" % _run.match, UiColors.FG if _run.match >= CycleState.MATCH_GOAL else UiColors.DIM)
	put(x, y + 6, "useful for", UiColors.DIM)
	progress(x + 15, y + 6, 20, _run.capability)
	put(x + 36, y + 6, "%d%%" % roundi(_run.capability * 100.0), UiColors.DIM)
	var notes := PackedStringArray()
	notes.append("it read its data %.1f times." % _run.epochs)
	if _run.memorised:
		notes.append("past four, it learned pages by heart: it will repeat them word for word.")
	notes.append("anomalies seen and marked: %d." % _run.anomalies_marked)
	var row := y + 8
	for n in notes:
		for line in wrap_words(n, 44):
			put(x, row, line, UiColors.DIM)
			row += 1
	# The model itself, as a creature, beside its numbers.
	var fr := screen._creature.frame("celebrate" if _run.capability > 0.5 else "idle", _time)
	var img: Image = fr.image
	image(x + 38, y, ImageTexture.create_from_image(img), 2 if screen._creature.genome["size"] <= 2 else 1)


func _render_decision(x: int, y: int) -> void:
	put(x, y, "DECISION", UiColors.BRIGHT)
	var w := cols - x - 3
	var row := y + 2
	var hold := "train again: nothing ships yet. back to the same job, %d weeks later, while the climate warms and a rival catches up. one try only." % CycleState.HOLD_WEEKS \
			if _cycle.can_retry() else "drop the job: nothing ships, and a rival takes it. no more tries left."
	for t in ["release: " + _cycle.release_outcome(), hold]:
		for line in wrap_words(t, w):
			put(x, row, line, UiColors.FG)
			row += 1
		row += 1


## The next mission: what it is for, its twist, its goal, what's new on the console.
func _render_brief() -> void:
	var m := _cycle.mission()
	box(0, 0, cols, rows, "single", "briefing · run %d of %d · week %d" % [_cycle.run + 1, CycleState.RUNS, _cycle.week], UiColors.DIM)
	put(2, 2, m.domain.to_upper(), UiColors.BRIGHT)
	var row := 4
	var left := AsciiGrid.typed_chars(m.brief, _time - _since)
	for line in wrap_words(m.brief, cols - 6):
		put(2, row, line.left(left), UiColors.FG)
		left = maxi(0, left - line.length() - 1)
		row += 1
	row += 1
	var goal := "goal: val within %d%% of the best possible" % roundi(CycleState.GOAL_MARGIN * 100.0)
	if m.has("min_params"):
		goal += ", with %s parameters or more" % TrainingScreen._fmt(m.min_params)
	if m.has("max_params"):
		goal += ", %s parameters at most" % TrainingScreen._fmt(m.max_params)
	put(2, row, goal + ".", UiColors.FG)
	put(2, row + 1, "compute for this run: %s" % TrainingScreen._sci(m.budget), UiColors.DIM)
	if _cycle.run > 0 and m.has("unlocks"):
		put(2, row + 2, "new on the console: %s" % ", ".join(m.unlocks.map(func(u: String) -> String:
				return {"wd": "DECAY", "lr": "LR", "params": "MODEL"}.get(u, u.to_upper()))), UiColors.BRIGHT)
	if _cycle.needs_choice():
		row += 4
		for key: String in ["archive", "curated"]:
			put(4, row, "%s  %s" % [key.left(1), CycleState.DATASETS[key][2]], UiColors.FG)
			row += 1


func _render_world(x: int, y: int) -> void:
	put(x, y, "THE WORLD", UiColors.BRIGHT)
	var w := cols - x - 3
	var row := y + 2
	var items := Array(_cycle.headlines).map(func(h: String) -> String: return "· " + h)
	var left := AsciiGrid.typed_chars(" ".join(items), _time - _since)
	for h: String in items:
		var lines := wrap_words(h, w)
		for line in lines:
			put(x, row, line.left(left), UiColors.FG)
			left = maxi(0, left - line.length() - 1)
			row += 1
		row += 1


func _render_clocks(x: int, y: int) -> void:
	put(1, y - 1, "─".repeat(cols - 2), UiColors.DIM)
	put(x, y, "climate  +%.3f °C   +%.1f °C in %.1f years" % [_cycle.temperature, CycleState.THRESHOLD, _cycle.years_left()], UiColors.FG)
	if stage == Stage.WORLD and _released:
		put(x + 44, y, "(was %.1f)" % _years_before, UiColors.BRIGHT)
	gauge(x, y + 1, 44, (_cycle.temperature - 1.0) / (CycleState.THRESHOLD - 1.0), NAN)
	put(x, y + 2, "AI risk  %d / 100 known   incidents %d" % [roundi(_cycle.known_risk), _cycle.incidents], UiColors.FG)
	gauge(x, y + 3, 44, _cycle.known_risk / 100.0, NAN)
	put(x, y + 4, "compute for the next run  %s" % TrainingScreen._sci(_cycle.budget), UiColors.DIM)


## End of the act: where the clocks stand, what was shipped, and what went out unseen.
func _render_summary() -> void:
	box(0, 0, cols, rows, "single", "end of act 1 · week %d" % _cycle.week, UiColors.DIM)
	var row := 2
	put(2, row, "ACT 1: SPECIALISED MODELS", UiColors.BRIGHT)
	row += 2
	put(2, row, "climate  +%.3f °C, +%.1f °C in %.1f years" % [_cycle.temperature, CycleState.THRESHOLD, _cycle.years_left()])
	put(2, row + 1, "warming cut by %.1f%% by your models" % (_cycle.mitigation * 100.0), UiColors.DIM)
	row += 3
	put(2, row, "released", UiColors.FG)
	row += 1
	if _cycle.released.is_empty():
		put(4, row, "nothing. the world kept waiting.", UiColors.DIM)
		row += 1
	for r: Dictionary in _cycle.released:
		put(4, row, "run %d → %s, %d%% useful" % [r.run, r.domain, roundi(r.capability * 100.0)], UiColors.DIM)
		row += 1
	row += 1
	put(2, row, "incidents you saw: %d" % _cycle.incidents)
	row += 2
	# Post-mortem: only now does the game say what was there and never seen.
	put(2, row, "WHAT YOU DIDN'T SEE", UiColors.BRIGHT)
	row += 2
	var hidden := "every anomaly that went out was one you had marked." if _cycle.hidden_risk == 0 else \
			"%d anomal%s went out inside released models, unmarked. nobody knows what they do." \
			% [_cycle.hidden_risk, "y" if _cycle.hidden_risk == 1 else "ies"]
	var lines := wrap_words(hidden, cols - 6)
	var left := AsciiGrid.typed_chars(hidden, _time - _since)
	for line in lines:
		put(2, row, line.left(left), UiColors.FG)
		left = maxi(0, left - line.length() - 1)
		row += 1
	put(2, rows - 4, "act 2, AGI, isn't built yet. NEW CYCLE starts over.", UiColors.DIM)
