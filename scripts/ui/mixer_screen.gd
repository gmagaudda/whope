extends AsciiGrid
## Prototype of the first workbench (GIOCATA.md): the data mixer. One screen, one job.
## A request asks for a model with a shape of skills (gold, on the radar); each data source
## teaches some skills more than others; the faders set the mix and the shape follows at
## once. Hovering anything says what it is. TRAIN takes the mix to the training console;
## after the report, the console sends the player back here for the next run.

## What each source teaches: language, math, code, facts, safety, reasoning (0..1).
const TEACH := {
	"web": [0.9, 0.2, 0.2, 0.6, 0.2, 0.3],
	"code": [0.2, 0.5, 1.0, 0.2, 0.4, 0.7],
	"papers": [0.4, 0.8, 0.3, 0.9, 0.5, 0.7],
	"books": [0.9, 0.2, 0.0, 0.6, 0.6, 0.5],
	"chats": [0.8, 0.1, 0.1, 0.3, 0.7, 0.3],
	"synthetic": [0.5, 0.6, 0.5, 0.3, 0.6, 0.5],
}
## Tokens each source has at full fader. The best sources are the scarcest: a mix of only
## those is read too many times and learned by heart.
const SUPPLY := {"web": 5e8, "code": 1e8, "papers": 3e7, "books": 5e7, "chats": 1e8, "synthetic": 2e8}
const INFO := {
	"web": "WEB PAGES: lots of everyday language, plenty of facts. Some of it is rude or wrong.",
	"code": "CODE: teaches code, and a surprising amount of step-by-step reasoning.",
	"papers": "PAPERS: math and facts, dense and careful. There aren't many of them.",
	"books": "BOOKS: rich, well-written language. Almost no math or code.",
	"chats": "CHATS: how people talk to each other. Polite, but shallow.",
	"synthetic": "SYNTHETIC: text written by older models. Cheap and endless; too much and the model copies their quirks.",
}
const SKILLS := ["language", "math", "code", "facts", "safety", "reasoning"]
const DEFAULT_HINT := "Raise the sources that teach what they want. Make your shape cover the gold one, then press TRAIN."
## Without the copies filter, half the text is repeats.
const DEDUP_FILTERED := 0.9
const DEDUP_RAW := 0.5

var faders := {}
var filters := {"copies": true, "toxic": false}
var _hint := DEFAULT_HINT
var _creature := Creature.from_seed(7, 1)
var _t := 0.0
var _train: DeckButton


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
	var i := 0
	for s: String in TEACH:
		var f := DeckFader.new(s, UiColors.SOURCE[s], 5 if s in ["web", "books"] else 2)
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


## The shape of skills this mix would give: the faders' average of what each source teaches.
func profile() -> Array:
	var out := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var total := 0.0
	for s: String in faders:
		var lv: float = faders[s].level
		total += lv
		for k in 6:
			out[k] += lv * TEACH[s][k]
	if total > 0.0:
		for k in 6:
			out[k] /= total
	if filters.toxic:
		out[4] = minf(1.0, out[4] + 0.1)
	return out


## How close the shape is to the one asked for, 0..100.
func match_pct() -> int:
	var p := profile()
	var diff := 0.0
	for k in 6:
		diff += absf(p[k] - request().want[k])
	return clampi(roundi(100.0 * (1.0 - diff / 6.0 * 3.0)), 0, 100)


## Hands the mix to the training console: its tokens, how clean it is, how well it fits.
func train() -> void:
	if tokens() <= 0.0:
		_hint = "The mix is empty: raise at least one fader."
		return
	cycle().mix = {"tokens": tokens(), "dedup": DEDUP_FILTERED if filters.copies else DEDUP_RAW, "match": match_pct()}
	if get_tree().current_scene == self:
		get_tree().change_scene_to_file.call_deferred("res://scenes/training.tscn")


func tokens() -> float:
	var t := 0.0
	for s: String in faders:
		t += SUPPLY[s] * faders[s].level / DeckFader.STEPS
	return t * (0.8 if filters.copies else 1.0) * (0.9 if filters.toxic else 1.0)


## The colour of the mix: its biggest source's (a blend of all of them comes out grey).
func mix_color() -> Color:
	var top := ""
	for s: String in faders:
		if top == "" or faders[s].level > faders[top].level:
			top = s
	return UiColors.SOURCE[top].lightened(0.15) if faders[top].level > 0 else UiColors.DIM


func _process(delta: float) -> void:
	_t += delta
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
			_hint = "Each corner is a skill. Gold: what they asked for. Coloured: what your mix would teach."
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
	# The request, in gold: what the world wants this time.
	var c := cycle()
	var req := request()
	box(0, 0, cols, 4, "rounded", "request · run %d of %d · week %d" % [c.run + 1, CycleState.RUNS, c.week], UiColors.GOAL)
	put(2, 1, req.who, UiColors.GOAL)
	put(2, 2, (req.what as String).left(cols - 4), UiColors.FG)

	box(0, 4, 52, 17, "single", "your data mix", UiColors.DIM)
	var total := 0
	for s: String in faders:
		total += faders[s].level
	var i := 0
	for s: String in faders:
		var x := 3 + i * 8
		put(x + 3 - s.length() / 2, 16, s, UiColors.SOURCE[s])
		var share := 0 if total == 0 else roundi(100.0 * faders[s].level / total)
		put(x + 1, 17, ("%d%%" % share).lpad(4), UiColors.FG)
		i += 1
	put(3, 18, "[%s] remove copies" % ("x" if filters.copies else " "), UiColors.BRIGHT if filters.copies else UiColors.FG)
	put(27, 18, "[%s] remove toxic" % ("x" if filters.toxic else " "), UiColors.BRIGHT if filters.toxic else UiColors.FG)
	var tk := tokens()
	put(3, 19, "tokens", UiColors.DIM)
	var needed: float = req.needed
	progress(10, 19, 26, tk / needed, UiColors.GOOD if tk >= needed else UiColors.GOAL)
	put(37, 19, "%s / %s" % [TrainingScreen._fmt(tk), TrainingScreen._fmt(needed)], UiColors.FG)

	box(52, 4, cols - 52, 17, "single", "what the model will be good at", UiColors.DIM)
	var m := match_pct()
	var mc := UiColors.GOOD if m >= CycleState.MATCH_GOAL else UiColors.GOAL if m >= 60 else UiColors.FG
	put(cols - 13, 5, "match %3d%%" % m, mc)
	for k in SKILLS.size():
		var a := TAU * k / SKILLS.size() - PI / 2.0
		var name_: String = SKILLS[k]
		put(71 + roundi(cos(a) * 12.5) - name_.length() / 2, 12 + roundi(sin(a) * 6.3), name_, UiColors.FG)
	put(54, 19, "━━", UiColors.GOAL)
	put(57, 19, "asked for", UiColors.DIM)
	put(68, 19, "━━", mix_color())
	put(71, 19, "your mix", UiColors.DIM)
	# The model, as a creature, cheering when the shape fits.
	var fr := _creature.frame("celebrate" if m >= CycleState.MATCH_GOAL else "idle", _t)
	image(54, 5, ImageTexture.create_from_image(fr.image), 2)

	box(0, rows - 4, cols - 18, 4, "single", "", UiColors.DIM)
	var lines := wrap_words(_hint, cols - 22)
	for j in mini(2, lines.size()):
		put(2, rows - 3 + j, lines[j], UiColors.BRIGHT if j == 0 else UiColors.FG)


## The radar in pixels: rings, the gold shape asked for, and the mix's own, filled in its colour.
func _draw() -> void:
	super()
	var centre := cell_origin() + Vector2(71.5, 12.5) * cell
	var r := cell.y * 5.2
	var corner := func(k: int, v: float) -> Vector2:
		var a := TAU * k / SKILLS.size() - PI / 2.0
		return (centre + Vector2(cos(a), sin(a)) * r * v).round()
	var ring_c := UiColors.DIM.darkened(0.45)
	for ring in [0.25, 0.5, 0.75, 1.0]:
		var pts := PackedVector2Array()
		for k in SKILLS.size() + 1:
			pts.append(corner.call(k % SKILLS.size(), ring))
		draw_polyline(pts, ring_c, 1.0)
	for k in SKILLS.size():
		draw_line(centre, corner.call(k, 1.0), ring_c, 1.0)
	var p := profile()
	var mine := PackedVector2Array()
	var want := PackedVector2Array()
	for k in SKILLS.size():
		mine.append(corner.call(k, p[k]))
		want.append(corner.call(k, request().want[k]))
	var mc := mix_color()
	draw_colored_polygon(mine, Color(mc, 0.35))
	mine.append(mine[0])
	draw_polyline(mine, mc, 2.0)
	want.append(want[0])
	draw_polyline(want, UiColors.GOAL, 3.0)
	for q in want:
		draw_rect(Rect2(q - Vector2(3, 3), Vector2(6, 6)), UiColors.GOAL)
