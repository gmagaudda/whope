extends AsciiGrid
## Prototype of the first workbench (GIOCATA.md): the data mixer. One screen, one job.
## A request asks for a model with a shape of skills (bright, on the radar); each data source
## teaches some skills more than others; the faders set the mix and the shape follows at
## once. Hovering anything says what it is. TRAIN takes the mix to the training console;
## after the report, the console sends the player back here for the next run.

const INFO := {
	"web": "WEB PAGES: lots of everyday language, plenty of facts. Some of it is rude or wrong.",
	"code": "CODE: teaches code, and a surprising amount of step-by-step reasoning.",
	"papers": "PAPERS: math and facts, dense and careful. There aren't many of them.",
	"books": "BOOKS: rich, well-written language. Almost no math or code.",
	"chats": "CHATS: how people talk to each other. Polite, but shallow.",
	"synthetic": "SYNTHETIC: text written by older models. Cheap and endless; too much and the model copies their quirks.",
}
const SKILLS := DataMix.SKILLS
const DEFAULT_HINT := "Raise the sources that teach what they want. Make your shape cover the bright outline, then press TRAIN."
## Without the copies filter, half the text is repeats.
const DEDUP_FILTERED := 0.9
const DEDUP_RAW := 0.5

## The last mix sent to training, so the next run (or a retry) starts from it.
static var saved := {}

var faders := {}
var filters := {"copies": true, "toxic": false}
var _hint := DEFAULT_HINT
var _creature := Creature.from_seed(7, 1)
var _t := 0.0
var _train: DeckButton
## What is on screen eases toward the true values, so a fader move is seen to travel:
## the radar's shape, the match and the tokens.
var _shown := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _shown_match := 0.0
var _shown_tokens := 0.0
## When the hint last changed: it types itself out from then.
var _hint_since := 0.0
var _last_hint := ""
## Per source: the flickering level meter beside the fader, and its peak, falling back.
var _vu := {}
var _peak := {}


## The cycle this mixer prepares a run for: shared with the training console.
func cycle() -> CycleState:
	if TrainingScreen.carried_cycle == null or TrainingScreen.carried_cycle.act_over():
		TrainingScreen.carried_cycle = CycleState.new(randi())
	return TrainingScreen.carried_cycle


## The current mission's request: who asks, what for, the shape they want, tokens needed.
func request() -> Dictionary:
	return cycle().mission().request


func _ready() -> void:
	super()
	focus_mode = Control.FOCUS_ALL
	UiColors.phosphor = UiColors.PHOSPHOR.amber
	if saved.has("filters"):
		filters = saved.filters.duplicate()
	var i := 0
	for s: String in DataMix.TEACH:
		var start: int = saved.levels[s] if saved.has("levels") else (5 if s in ["web", "books"] else 2)
		var f := DeckFader.new(s, UiColors.FG, start)
		f.changed.connect(func(_l: int) -> void: queue_redraw())
		f.mouse_entered.connect(func() -> void: _hint = INFO[s])
		f.mouse_exited.connect(func() -> void: _hint = DEFAULT_HINT)
		add_child(f)
		faders[s] = f
		i += 1
	_train = DeckButton.new("TRAIN", "enter")
	_train.pressed.connect(train)
	add_child(_train)
	grid_resized.connect(_layout)
	_layout()


func _layout() -> void:
	var i := 0
	for s: String in faders:
		faders[s].place(self, 3 + i * 8, 6, 6, 10)
		i += 1
	_train.place(self, cols - 17, rows - 4, 15, 3)


## The faders' levels, by source.
func levels() -> Dictionary:
	var out := {}
	for s: String in faders:
		out[s] = faders[s].level
	return out


## The shape of skills the mixer estimates for this mix (its sources' flaws unseen).
func profile() -> Array:
	return DataMix.estimate(levels(), filters)


## How close the estimated shape is to the one asked for, 0..100.
func match_pct() -> int:
	return DataMix.match_pct(profile(), request().want)


## Hands the mix to the training console: its tokens, how clean it is, how well it fits.
func train() -> void:
	if tokens() <= 0.0:
		_hint = "The mix is empty: raise at least one fader."
		return
	saved = {"levels": levels(), "filters": filters.duplicate()}
	cycle().mix = {"tokens": tokens(), "dedup": DEDUP_FILTERED if filters.copies else DEDUP_RAW, "match": match_pct(),
			"levels": levels(), "filters": filters.duplicate()}
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred("res://scenes/training.tscn")


func tokens() -> float:
	return DataMix.tokens(levels(), filters)


func _process(delta: float) -> void:
	_t += delta
	var k := 1.0 - exp(-delta * 9.0)
	var p := profile()
	for i in 6:
		_shown[i] = lerpf(_shown[i], p[i], k)
	_shown_match = lerpf(_shown_match, match_pct(), k)
	_shown_tokens = lerpf(_shown_tokens, tokens(), k)
	if _hint != _last_hint:
		_last_hint = _hint
		_hint_since = _t
	# The meters read the data streaming through each channel: around its level, never still.
	var i := 0
	for s: String in faders:
		var lv: float = faders[s].level / float(DeckFader.STEPS)
		var noise := 0.55 + 0.25 * sin(_t * 7.0 + i * 1.7) + 0.2 * randf()
		_vu[s] = lv * noise
		_peak[s] = maxf(_vu[s], _peak.get(s, 0.0) - delta * 0.4)
		i += 1
	_render()
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm:
		var c := _cell_at(mm.position)
		if c.y == 18 and c.x >= 3 and c.x < 25:
			_hint = "REMOVE COPIES: drops repeated text. Fewer tokens, but the model won't learn pages by heart."
		elif c.y == 18 and c.x >= 27 and c.x < 49:
			_hint = "REMOVE TOXIC: drops rude and hateful text. A little safer, fewer tokens."
		elif c.x > 53 and c.y > 4 and c.y < 20:
			_hint = "Each corner is a skill. Bright outline: what they asked for. Filled: what the mixer estimates your mix will teach." \
					+ (" Dim dots: what last run's model really learned." if not cycle().last_measured.is_empty() else "")
		elif _hint.begins_with("REMOVE") or _hint.begins_with("Each corner"):
			_hint = DEFAULT_HINT
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		var c := _cell_at(mb.position)
		if c.y == 18 and c.x >= 3 and c.x < 25:
			filters.copies = not filters.copies
		elif c.y == 18 and c.x >= 27 and c.x < 49:
			filters.toxic = not filters.toxic
	var key := event as InputEventKey
	if key and key.pressed and key.keycode in [KEY_ENTER, KEY_KP_ENTER]:
		_train.press()


func _cell_at(p: Vector2) -> Vector2i:
	return Vector2i(((p - cell_origin()) / cell).floor())


func _render() -> void:
	clear()
	# The request, bright: what the world wants this time.
	var c := cycle()
	var req := request()
	box(0, 0, cols, 4, "rounded", "request · run %d of %d · week %d" % [c.run + 1, CycleState.RUNS, c.week], UiColors.BRIGHT)
	put(2, 1, req.who, UiColors.BRIGHT)
	var what := (req.what as String).left(cols - 4)
	put(2, 2, what.left(AsciiGrid.typed_chars(what, _t - 0.4, 70.0)), UiColors.FG)

	box(0, 4, 52, 17, "single", "your data mix", UiColors.DIM)
	var total := 0
	for s: String in faders:
		total += faders[s].level
	var i := 0
	for s: String in faders:
		var x := 3 + i * 8
		put(x + 3 - s.length() / 2, 16, s, UiColors.FG)
		var share := 0 if total == 0 else roundi(100.0 * faders[s].level / total)
		put(x + 1, 17, ("%d%%" % share).lpad(4), UiColors.FG)
		i += 1
	put(3, 18, "[%s] remove copies" % ("x" if filters.copies else " "), UiColors.BRIGHT if filters.copies else UiColors.FG)
	put(27, 18, "[%s] remove toxic" % ("x" if filters.toxic else " "), UiColors.BRIGHT if filters.toxic else UiColors.FG)
	var tk := _shown_tokens
	put(3, 19, "tokens", UiColors.DIM)
	var needed: float = req.needed
	progress(10, 19, 26, tk / needed, UiColors.BRIGHT if tk >= needed else UiColors.FG)
	put(37, 19, "%s / %s" % [TrainingScreen._fmt(tk), TrainingScreen._fmt(needed)], UiColors.FG)

	box(52, 4, cols - 52, 17, "single", "what the model will be good at", UiColors.DIM)
	var m := roundi(_shown_match)
	var mc := UiColors.BRIGHT if m >= CycleState.MATCH_GOAL else UiColors.FG if m >= 60 else UiColors.DIM
	put(cols - 13, 5, "match %3d%%" % m, mc)
	for k in SKILLS.size():
		var a := TAU * k / SKILLS.size() - PI / 2.0
		var name_: String = SKILLS[k]
		put(71 + roundi(cos(a) * 12.5) - name_.length() / 2, 12 + roundi(sin(a) * 6.3), name_, UiColors.FG)
	put(54, 19, "━━", UiColors.BRIGHT)
	put(57, 19, "asked", UiColors.DIM)
	put(64, 19, "▒▒", UiColors.FG)
	put(67, 19, "your mix", UiColors.DIM)
	if not c.last_measured.is_empty():
		put(77, 19, "··", UiColors.DIM)
		put(80, 19, "last run", UiColors.DIM)
	# The model, as a creature, cheering when the shape fits.
	var fr := _creature.frame("celebrate" if m >= CycleState.MATCH_GOAL else "idle", _t)
	image(54, 5, ImageTexture.create_from_image(fr.image), 2)

	box(0, rows - 4, cols - 18, 4, "single", "", UiColors.DIM)
	var lines := wrap_words(_hint, cols - 22)
	var left := AsciiGrid.typed_chars(_hint, _t - _hint_since, 90.0)
	var cursor := Vector2i(2, rows - 3)
	for j in mini(2, lines.size()):
		var shown := lines[j].left(left)
		put(2, rows - 3 + j, shown, UiColors.BRIGHT if j == 0 else UiColors.FG)
		if left > 0:
			cursor = Vector2i(2 + shown.length(), rows - 3 + j)
		left = maxi(0, left - lines[j].length() - 1)
	if fmod(_t, 1.0) < 0.55:
		put(cursor.x, cursor.y, "█", UiColors.FG)


## The radar in pixels: rings, the bright outline asked for, and the mix's own, filled.
func _draw() -> void:
	super()
	var centre := cell_origin() + Vector2(71.5, 12.5) * cell
	var r := cell.y * 5.2
	# On a retry, last run's measured shape, dim: where the estimate was wrong, a source lies.
	var shapes := []
	if not cycle().last_measured.is_empty():
		shapes.append([cycle().last_measured, UiColors.DIM, 2.0, 0.0, true])
	shapes.append([_shown, UiColors.FG, 2.0, 0.35, false])
	shapes.append([request().want, UiColors.BRIGHT, 3.0, 0.0, true])
	draw_radar(centre, r, SKILLS.size(), shapes)
	# The sweep: a beam turning round the radar, its trail fading behind it.
	for j in 8:
		var a := _t * 1.6 - j * 0.06
		draw_line(centre, centre + Vector2(cos(a), sin(a)) * r, Color(UiColors.FG, 0.35 * (1.0 - j / 8.0)), 2.0)
	_draw_meters()


## A level meter beside each fader: blocks up to the live level, the peak a dash above.
func _draw_meters() -> void:
	for s: String in faders:
		var f: DeckFader = faders[s]
		var x := f.position.x + floorf(f.size.x / 2.0) + 12
		var top := f.position.y + 6
		var h := f.size.y - 12
		var blocks := floori(h / 6.0)
		var lit := roundi(_vu.get(s, 0.0) * blocks)
		for b in lit:
			draw_rect(Rect2(x, top + h - (b + 1) * 6, 6, 4), Color(UiColors.FG, 0.35 + 0.5 * b / blocks))
		var pk := roundi(_peak.get(s, 0.0) * blocks)
		if pk > 0:
			draw_rect(Rect2(x, top + h - pk * 6, 6, 2), UiColors.BRIGHT)
