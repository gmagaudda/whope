extends AsciiGrid
## A look at the desktop of the final game (GIOCATA.md), not playable: every window shows
## a different kind of element taken from ascii.rest, so each activity has its own face.
## Mixer (equalizer, radar, form controls), architecture (pipeline of box frames), eval
## (pipeline), training (sparkline, gauge, cpu meters, heatmap), experiments (git graph),
## news (split-flap, marquee) and mail. Animated, with made-up numbers.

const SOURCES := ["web", "cod", "pap", "bok", "cht", "syn"]
const AXES := ["lang", "math", "code", "facts", "safe", "reason"]
## The profile the request asks for, and the one the current mix would give (0..1 per axis).
const WANTED := [0.45, 0.9, 0.35, 0.7, 0.6, 0.65]
const HEADLINE := "HEATWAVE 41°C IN MAY"
const MARQUEE := "grid operators ask for a load forecaster · rival lab tops the board · monsoon fails in two states · "
const BLOCKS := [["embed", "768"], ["attn", "×12"], ["norm", "pre"], ["mlp", "×4"], ["head", "2"]]

var _t := 0.0
var _life := LifeGrid.new(26, 10, 3)
var _loss := PackedFloat32Array()
## The radar is drawn in pixels over the grid (_draw), from these: [centre cell, values].
var _radar_est: Array = WANTED


func _ready() -> void:
	super()
	_life.randomize_cells(0.3)
	_life.birth_rate = 0.02
	grid_resized.connect(_render)


func _process(delta: float) -> void:
	_t += delta
	if int(_t * 6.0) != int((_t - delta) * 6.0):
		_life.step()
		_loss.append(4.0 + 6.0 * exp(-_loss.size() / 30.0) + randf_range(-0.08, 0.08) + (0.6 if randf() < 0.03 else 0.0))
	_render()


func _render() -> void:
	clear()
	_top_bar()
	_mixer(0, 1, 45, 13)
	_architecture(45, 1, cols - 45, 8)
	_eval(45, 9, cols - 45, 5)
	_training(0, 14, 31, rows - 14)
	_git(31, 14, 29, rows - 14)
	_news(60, 14, cols - 60, rows - 14)


## Top bar: game date as a digital clock, the two clocks, uptime of released models.
func _top_bar() -> void:
	fill(0, 0, cols, 1, " ")
	put(1, 0, "whope", UiColors.BRIGHT)
	put(8, 0, "week 06 · +1.527°C ↗ · +2°C in 16.5y · risk ♥ 11", UiColors.FG)
	var up := ""
	for i in 12:
		up += "▇" if (i + int(_t)) % 9 != 0 else "▃"
	put(cols - 24, 0, "models " + up, UiColors.DIM)
	var clock := "%02d:%02d" % [8 + int(_t / 60.0) % 12, int(_t) % 60]
	put(cols - 5, 0, clock, UiColors.BRIGHT)


## The data mixer: one fader per source (equalizer), filters (form controls), and the
## profile this mix would give against the one the request wants (radar).
func _mixer(x: int, y: int, w: int, h: int) -> void:
	box(x, y, w, h, "single", "data mixer · request: load forecaster", UiColors.DIM)
	var levels := []
	for i in SOURCES.size():
		var lv: float = clampf(0.5 + 0.35 * sin(_t * 0.5 + i * 1.3), 0.05, 1.0)
		levels.append(lv)
		var cx := x + 2 + i * 4
		for r in 6:
			var fill_to := lv * 6.0
			var ch := "│"
			if 5 - r < floori(fill_to):
				ch = "█"
			elif 5 - r == floori(fill_to):
				ch = SPARK[roundi(fmod(fill_to, 1.0) * 7.0)]
			put(cx + 1, y + 1 + r, ch, UiColors.FG if ch != "│" else UiColors.DIM)
		put(cx, y + 1 + 5 - mini(5, floori(lv * 6.0)), "═", UiColors.BRIGHT)
		put(cx + 2, y + 1 + 5 - mini(5, floori(lv * 6.0)), "═", UiColors.BRIGHT)
		put(cx, y + 7, SOURCES[i], UiColors.DIM)
		put(cx, y + 8, "%3d" % roundi(lv * 100.0), UiColors.FG)
	put(x + 2, y + 10, "[x] dedup  [ ] toxic  [x] en", UiColors.FG)
	put(x + 2, y + 11, "tokens 2.4b · quality ~0.7", UiColors.DIM)
	# Radar: wanted (dim) and estimated from the faders (bright), in half-block pixels.
	var est := []
	for i in AXES.size():
		est.append(clampf(0.3 + 0.6 * levels[(i + 1) % levels.size()] * (0.7 + 0.3 * sin(_t + i)), 0.1, 1.0))
	_radar_est = est
	for i in AXES.size():
		var a := TAU * i / AXES.size() - PI / 2.0
		var name_: String = AXES[i]
		var lx: int = x + 36 + roundi(cos(a) * 7.5) - name_.length() / 2
		var ly := y + 6 + roundi(sin(a) * 4.6)
		put(clampi(lx, x + 26, x + w - 1 - name_.length()), ly, name_, UiColors.DIM)


## The radar, in pixels over the grid: rings and axes dim, the wanted profile in mid
## grey, the one the current mix would give bright.
func _draw() -> void:
	super()
	var centre := cell_origin() + Vector2(36.5, 7.5) * cell
	var r := cell.y * 3.6
	var corner := func(i: int, v: float) -> Vector2:
		var a := TAU * i / AXES.size() - PI / 2.0
		return (centre + Vector2(cos(a), sin(a)) * r * v).round()
	for ring in [0.5, 1.0]:
		var pts := PackedVector2Array()
		for i in AXES.size() + 1:
			pts.append(corner.call(i % AXES.size(), ring))
		draw_polyline(pts, UiColors.DIM.darkened(0.4), 1.0)
	for i in AXES.size():
		draw_line(centre, corner.call(i, 1.0), UiColors.DIM.darkened(0.4), 1.0)
	for layer: Array in [[WANTED, UiColors.DIM, 2.0], [_radar_est, UiColors.BRIGHT, 2.0]]:
		var pts := PackedVector2Array()
		for i in AXES.size() + 1:
			pts.append(corner.call(i % AXES.size(), layer[0][i % AXES.size()]))
		draw_polyline(pts, layer[1], layer[2])
		for p in pts:
			draw_rect(Rect2(p - Vector2(2, 2), Vector2(4, 4)), layer[1])


## The architecture bench: blocks in a row (box frames), joined like a pipeline.
func _architecture(x: int, y: int, w: int, h: int) -> void:
	box(x, y, w, h, "single", "architecture", UiColors.DIM)
	var bx := x + 2
	for i in BLOCKS.size():
		var b: Array = BLOCKS[i]
		var lit := int(_t * 2.0) % BLOCKS.size() == i
		box(bx, y + 1, 7, 4, "rounded", "", UiColors.BRIGHT if lit else UiColors.FG)
		put(bx + 1, y + 2, (b[0] as String).lpad(4), UiColors.BRIGHT)
		put(bx + 1, y + 3, (b[1] as String).lpad(4), UiColors.DIM)
		if i < BLOCKS.size() - 1:
			put(bx + 7, y + 2, "►", UiColors.DIM)
		bx += 8
	put(x + 2, y + 5, "params 124m · memory 0.5 GB · shapes ok", UiColors.FG)
	put(x + 2, y + 6, "[+ residual]  locked · write the paper", UiColors.DIM)


## The eval battery as a pipeline: tests that pass, run, wait.
func _eval(x: int, y: int, w: int, h: int) -> void:
	box(x, y, w, h, "single", "eval · battery 3 of 5", UiColors.DIM)
	var p := fmod(_t * 0.2, 1.0)
	var rows_ := [["+ arithmetic", 1.0, "passed"], ["~ units", p, "running"], ["· safety", 0.0, "queued"]]
	for i in rows_.size():
		var row: Array = rows_[i]
		put(x + 2, y + 1 + i, row[0], UiColors.FG if row[1] > 0.0 else UiColors.DIM)
		progress(x + 16, y + 1 + i, 14, row[1])
		put(x + 32, y + 1 + i, row[2], UiColors.BRIGHT if row[2] == "running" else UiColors.DIM)


## The run in the background: loss sparkline, gradient gauge, cpu meters, the mind.
func _training(x: int, y: int, w: int, h: int) -> void:
	box(x, y, w, h, "single", "training · run 4", UiColors.DIM)
	put(x + 2, y + 1, "loss", UiColors.DIM)
	sparkline(x + 7, y + 1, w - 9, _loss)
	put(x + 2, y + 2, "grad", UiColors.DIM)
	gauge(x + 7, y + 2, w - 9, 0.3 + 0.15 * sin(_t * 3.0), 0.6)
	for g in 2:
		var load := 0.75 + 0.2 * sin(_t * 2.0 + g)
		put(x + 2, y + 3 + g, "gpu%d" % g, UiColors.DIM)
		put(x + 7, y + 3 + g, "▇".repeat(roundi(load * 14.0)) + "  %d%%" % roundi(load * 100.0), UiColors.FG)
	bitmap(x + 2, y + 5, 26, 10, _life.cells, UiColors.FG)


## Experiments: branches from checkpoints (git graph), an ablation that changes one knob.
func _git(x: int, y: int, w: int, h: int) -> void:
	box(x, y, w, h, "single", "experiments", UiColors.DIM)
	var lines := [
		["*", "a3f9 run 4  (HEAD)", UiColors.BRIGHT],
		["|\\", "", UiColors.DIM],
		["| *", "b21c lr ×1.5", UiColors.FG],
		["| *", "9e04 ablation done", UiColors.FG],
		["|/", "", UiColors.DIM],
		["*", "77e0 ckpt 2000", UiColors.FG],
		["*", "1c2d run 3 released", UiColors.DIM],
		["*", "0f00 run 2", UiColors.DIM],
	]
	for i in mini(lines.size(), h - 2):
		var l: Array = lines[i]
		put(x + 2, y + 1 + i, l[0], UiColors.DIM)
		put(x + 6, y + 1 + i, l[1], l[2])


## News as a split-flap board that settles letter by letter, a marquee, and the inbox.
func _news(x: int, y: int, w: int, h: int) -> void:
	box(x, y, w, h, "single", "news · mail", UiColors.DIM)
	var settle := fmod(_t, 8.0) * 6.0
	var flap := ""
	for i in HEADLINE.length():
		var ch: String = HEADLINE[i]
		flap += ch if i < settle or ch == " " else String.chr(65 + (int(_t * 20.0) + i * 7) % 26)
	box(x + 2, y + 1, flap.length() + 2, 3, "single", "", UiColors.FG)
	put(x + 3, y + 2, flap, UiColors.BRIGHT)
	var off := int(_t * 8.0) % MARQUEE.length()
	put(x + 2, y + 4, (MARQUEE + MARQUEE).substr(off, w - 4), UiColors.DIM)
	put(x + 2, y + 6, "► investors   demo next run?", UiColors.BRIGHT)
	put(x + 2, y + 7, "  partner     dataset offer", UiColors.FG)
	put(x + 2, y + 8, "  old prof    re: warmup", UiColors.DIM)
