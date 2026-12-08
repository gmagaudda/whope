class_name AsciiGrid
extends Control
## A monospace character grid. Every UI piece draws into cells, the way ascii.rest pieces do,
## so terminals, frames, charts and the heatmap share one look and one renderer.

signal grid_resized

const FONT: FontFile = preload("res://assets/fonts/departure-mono/DepartureMono-Regular.otf")
## Departure Mono is pixel-perfect at multiples of 11 px.
const FONT_SIZE := 22

const BOX_STYLES := {
	# corners: top-left, top-right, bottom-left, bottom-right; then horizontal, vertical
	"single": "┌┐└┘─│",
	"double": "╔╗╚╝═║",
	"rounded": "╭╮╰╯─│",
	"heavy": "┏┓┗┛━┃",
	"dashed": "┌┐└┘╌╎",
	"ascii": "++++-|",
}

## Eight bar heights for sparklines, and eight widths for the tip of a progress bar.
const SPARK := "▁▂▃▄▅▆▇█"
const EIGHTHS := "▏▎▍▌▋▊▉█"
## Heatmap density, from empty to full.
const SHADES := " ·░▒▓█"

@export var background := UiColors.BG

var cols := 0
var rows := 0
var cell := Vector2.ZERO

var _codes := PackedInt32Array()
var _colors := PackedColorArray()
## Pixel sprites drawn over the glyphs: [cell position, rows of "#"/".", colour].
var _sprites: Array[Dictionary] = []
## Pixel-art images drawn over the glyphs: [cell position, texture, pixel scale].
var _images: Array[Dictionary] = []


func _init() -> void:
	cell = Vector2(FONT.get_char_size(ord("M"), FONT_SIZE).x, FONT.get_height(FONT_SIZE))


## A size set before entering the tree fires no RESIZED, so size the grid here too.
func _ready() -> void:
	_resize_grid()


func _notification(what: int) -> void:
	if what == NOTIFICATION_RESIZED:
		_resize_grid()


func _resize_grid() -> void:
	var new_cols := maxi(1, int(size.x / cell.x))
	var new_rows := maxi(1, int(size.y / cell.y))
	if new_cols == cols and new_rows == rows:
		return
	cols = new_cols
	rows = new_rows
	_codes.resize(cols * rows)
	_colors.resize(cols * rows)
	clear()
	grid_resized.emit()


func clear() -> void:
	_codes.fill(32)
	_colors.fill(UiColors.FG)
	_sprites.clear()
	_images.clear()
	queue_redraw()


## Writes text from (x, y), clipped to the grid. Newlines are not interpreted.
func put(x: int, y: int, text: String, color := UiColors.FG) -> void:
	if y < 0 or y >= rows:
		return
	for i in text.length():
		var cx := x + i
		if cx < 0:
			continue
		if cx >= cols:
			break
		_codes[y * cols + cx] = text.unicode_at(i)
		_colors[y * cols + cx] = color
	queue_redraw()


func fill(x: int, y: int, w: int, h: int, ch := " ", color := UiColors.FG) -> void:
	var line := ch.repeat(w)
	for r in h:
		put(x, y + r, line, color)


## Draws a frame like ascii.rest's box frames, with an optional title on the top edge.
func box(x: int, y: int, w: int, h: int, style := "single", title := "", color := UiColors.FG) -> void:
	if w < 2 or h < 2:
		return
	var s: String = BOX_STYLES.get(style, BOX_STYLES["single"])
	put(x, y, s[0] + s[4].repeat(w - 2) + s[1], color)
	put(x, y + h - 1, s[2] + s[4].repeat(w - 2) + s[3], color)
	for r in range(1, h - 1):
		put(x, y + r, s[5], color)
		put(x + w - 1, y + r, s[5], color)
	if title != "":
		put(x + 2, y, " " + title + " ", color)


## One row of bars for the last w values, scaled to their own min..max
## (or to lo..hi when given, so two lines can share a scale).
func sparkline(x: int, y: int, w: int, values: PackedFloat32Array, color := UiColors.FG,
		lo := NAN, hi := NAN) -> void:
	var tail := values.slice(maxi(0, values.size() - w))
	if tail.is_empty():
		return
	if is_nan(lo):
		lo = Array(tail).min()
	if is_nan(hi):
		hi = Array(tail).max()
	var line := ""
	for v in tail:
		# A flat series sits in the middle instead of dividing by zero.
		var t := 0.5 if hi <= lo else clampf((v - lo) / (hi - lo), 0.0, 1.0)
		line += SPARK[roundi(t * (SPARK.length() - 1))]
	put(x, y, line, color)


## Like sparkline() but h rows tall: each column is a bar rising in eighths of a cell, so a
## small jump shows h times bigger. Scaled to the visible values unless lo/hi are given.
## Columns where marks is non-zero are drawn in mark_color (e.g. the moment of a spike).
func chart(x: int, y: int, w: int, h: int, values: PackedFloat32Array, color := UiColors.FG,
		lo := NAN, hi := NAN, marks := PackedByteArray(), mark_color := UiColors.BRIGHT) -> void:
	var start := maxi(0, values.size() - w)
	var tail := values.slice(start)
	if tail.is_empty():
		return
	if is_nan(lo):
		lo = Array(tail).min()
	if is_nan(hi):
		hi = Array(tail).max()
	for c in tail.size():
		var t := 0.5 if hi <= lo else clampf((tail[c] - lo) / (hi - lo), 0.0, 1.0)
		# At least one eighth, so the lowest point still shows.
		var eighths := maxi(1, roundi(t * h * 8))
		var marked := start + c < marks.size() and marks[start + c] != 0
		for r in h:
			var level := eighths - (h - 1 - r) * 8  # eighths reaching into row r, counted from the bottom
			if level > 0:
				put(x + c, y + r, SPARK[mini(level, 8) - 1], mark_color if marked else color)


## A bar w cells wide that advances in eighths of a cell. Full only at ratio 1.
func progress(x: int, y: int, w: int, ratio: float, color := UiColors.FG,
		track_color := UiColors.DIM) -> void:
	var eighths := floori(clampf(ratio, 0.0, 1.0) * w * 8)
	var bar := "█".repeat(eighths / 8)
	if eighths % 8:
		bar += EIGHTHS[eighths % 8 - 1]
	put(x, y, bar, color)
	put(x + bar.length(), y, "░".repeat(w - bar.length()), track_color)


## A w×h block of shade glyphs, one cell per value (row-major).
## The scale is fixed (lo..hi), never fitted to the data: a self-normalising scale
## makes a minor problem look as loud as a serious one (see "Overlay" in CONTEXT.md).
## For on/off grids at double vertical resolution, use bitmap().
func heatmap(x: int, y: int, w: int, h: int, values: PackedFloat32Array, color := UiColors.FG,
		lo := 0.0, hi := 1.0) -> void:
	for r in h:
		var line := ""
		for c in w:
			var i := r * w + c
			var t := 0.0 if i >= values.size() or hi <= lo else clampf((values[i] - lo) / (hi - lo), 0.0, 1.0)
			line += SHADES[roundi(t * (SHADES.length() - 1))]
		put(x, y + r, line, color)


## An on/off image w×h pixels (row-major, non-zero = on), two pixel rows per character
## with half blocks ▀▄█. A cell is twice as tall as wide, so each pixel comes out square.
## Takes ceil(h / 2) rows.
func bitmap(x: int, y: int, w: int, h: int, bits: PackedByteArray, color := UiColors.FG) -> void:
	for r in range(0, h, 2):
		var line := ""
		for c in w:
			var top := bits[r * w + c] != 0
			var bottom := r + 1 < h and bits[(r + 1) * w + c] != 0
			line += "█" if top and bottom else "▀" if top else "▄" if bottom else " "
		put(x, y + r / 2, line, color)


## A horizontal meter w cells wide: filled up to value (0..1), a tick at threshold,
## and the whole thing in alarm_color once value reaches the threshold.
func gauge(x: int, y: int, w: int, value: float, threshold := NAN, color := UiColors.FG,
		alarm_color := UiColors.ALARM) -> void:
	value = clampf(value, 0.0, 1.0)
	var filled := roundi(value * w)
	var alarm := not is_nan(threshold) and value >= threshold
	var c := alarm_color if alarm else color
	put(x, y, "━".repeat(filled), c)
	put(x + filled, y, "─".repeat(w - filled), UiColors.DIM)
	if not is_nan(threshold):
		put(x + mini(w - 1, floori(clampf(threshold, 0.0, 1.0) * w)), y, "┃", c if alarm else UiColors.DIM)


## A dialog box: framed, named on its top edge, showing the first `shown` characters of
## text (all when negative), with ▼ in the corner once everything is out and `more` is on.
## Wrapping uses the whole text, so a word never jumps lines while it is being typed.
func dialog(x: int, y: int, w: int, h: int, title: String, text: String, shown := -1,
		more := true, color := UiColors.FG) -> void:
	fill(x + 1, y + 1, w - 2, h - 2)
	box(x, y, w, h, "single", title, UiColors.DIM)
	var left := text.length() if shown < 0 else shown
	var lines := wrap_words(text, w - 4)
	for i in mini(lines.size(), h - 2):
		put(x + 2, y + 1 + i, lines[i].left(left), color)
		left = maxi(0, left - lines[i].length() - 1)  # the space eaten by the wrap
	if (shown < 0 or shown >= text.length()) and more:
		put(x + w - 3, y + h - 2, "▼", UiColors.BRIGHT)


## Splits text into lines of at most width characters, breaking at spaces.
## A single word longer than width is cut.
static func wrap_words(text: String, width: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in text.split(" "):
		while word.length() > width:
			if line != "":
				out.append(line)
				line = ""
			out.append(word.left(width))
			word = word.substr(width)
		if line == "":
			line = word
		elif line.length() + 1 + word.length() <= width:
			line += " " + word
		else:
			out.append(line)
			line = word
	out.append(line)
	return out


## How many characters a typewriter has printed after `seconds`, at `cps` characters per
## second, holding for a beat after punctuation the way someone talking would.
static func typed_chars(text: String, seconds: float, cps := 40.0) -> int:
	var t := 0.0
	for i in text.length():
		t += 1.0 / cps
		if t > seconds:
			return i
		if ".!?".contains(text[i]):
			t += 0.3
		elif ",;:".contains(text[i]):
			t += 0.12
	return text.length()


## Text with a band of light sweeping across it, left to right, as phase goes 0 → 1.
func shimmer(x: int, y: int, text: String, phase: float, color := UiColors.DIM,
		highlight := UiColors.BRIGHT) -> void:
	const BAND := 3.0
	var centre := fposmod(phase, 1.0) * (text.length() + 2 * BAND) - BAND
	for i in text.length():
		var t := clampf(1.0 - absf(i - centre) / BAND, 0.0, 1.0)
		put(x + i, y, text[i], color.lerp(highlight, t))


## Pixel art in a slot two cells wide and one tall, for the few things glyphs can't draw
## (activity icons). rows: strings of "#" (on) and "." (off). Pixels stay square and whole.
func sprite(x: int, y: int, rows: PackedStringArray, color := UiColors.FG) -> void:
	_sprites.append({"pos": Vector2(x, y), "rows": rows, "color": color})
	queue_redraw()


## Multi-colour pixel art (creatures) with its top-left corner at cell (x, y); fractions are
## allowed, to line up bottoms. Each image pixel is a scale×scale square, never smoothed.
## Transparent pixels show the grid behind.
func image(x: float, y: float, tex: Texture2D, scale := 4) -> void:
	_images.append({"pos": Vector2(x, y), "tex": tex, "scale": scale})
	queue_redraw()


## Top-left pixel of cell (0, 0): the grid is centred in the leftover pixels, snapped to
## whole pixels so glyphs stay crisp.
func cell_origin() -> Vector2:
	return ((size - Vector2(cols, rows) * cell) / 2).floor()


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), background)
	draw_set_transform(cell_origin())
	var ascent := FONT.get_ascent(FONT_SIZE)
	# Draw each row as runs of same-coloured text: far fewer draw calls than one per cell.
	for r in rows:
		var start := 0
		while start < cols:
			var color := _colors[r * cols + start]
			var end := start
			var run := ""
			while end < cols and _colors[r * cols + end] == color:
				run += String.chr(_codes[r * cols + end])
				end += 1
			if not run.strip_edges().is_empty():
				draw_string(FONT, Vector2(start * cell.x, r * cell.y + ascent), run,
						HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)
			start = end
	for s in _sprites:
		var px_rows: PackedStringArray = s.rows
		var slot := Vector2(cell.x * 2, cell.y)
		var px := floorf(minf(slot.x / px_rows[0].length(), slot.y / px_rows.size()))
		var origin: Vector2 = (s.pos * cell + (slot - px * Vector2(px_rows[0].length(), px_rows.size())) / 2).floor()
		for r in px_rows.size():
			for c in px_rows[r].length():
				if px_rows[r][c] == "#":
					draw_rect(Rect2(origin + Vector2(c, r) * px, Vector2(px, px)), s.color)
	for im in _images:
		var tex: Texture2D = im.tex
		draw_texture_rect(tex, Rect2(im.pos * cell, tex.get_size() * im.scale), false)


## A radar in pixels (call from _draw): rings and spokes, then each shape in order as
## [values 0..1 per axis, colour, line width, fill alpha (0: none), corner dots].
## Axis 0 points up, the rest go round clockwise.
func draw_radar(centre: Vector2, r: float, axes: int, shapes: Array) -> void:
	var corner := func(k: int, v: float) -> Vector2:
		var a := TAU * k / axes - PI / 2.0
		return (centre + Vector2(cos(a), sin(a)) * r * v).round()
	var ring_c := UiColors.DIM.darkened(0.45)
	for ring in [0.25, 0.5, 0.75, 1.0]:
		var pts := PackedVector2Array()
		for k in axes + 1:
			pts.append(corner.call(k % axes, ring))
		draw_polyline(pts, ring_c, 1.0)
	for k in axes:
		draw_line(centre, corner.call(k, 1.0), ring_c, 1.0)
	for shape: Array in shapes:
		var pts := PackedVector2Array()
		for k in axes:
			pts.append(corner.call(k, shape[0][k]))
		if shape[3] > 0.0:
			draw_colored_polygon(pts, Color(shape[1], shape[3]))
		pts.append(pts[0])
		draw_polyline(pts, shape[1], shape[2])
		if shape[4]:
			for k in axes:
				draw_rect(Rect2(pts[k] - Vector2(3, 3), Vector2(6, 6)), shape[1])

