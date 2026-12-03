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
## shortcut: one value per cell, so 64×64 needs 64 rows; pack two rows per cell with ▀▄ when the prototype grid needs it.
func heatmap(x: int, y: int, w: int, h: int, values: PackedFloat32Array, color := UiColors.FG,
		lo := 0.0, hi := 1.0) -> void:
	for r in h:
		var line := ""
		for c in w:
			var i := r * w + c
			var t := 0.0 if i >= values.size() or hi <= lo else clampf((values[i] - lo) / (hi - lo), 0.0, 1.0)
			line += SHADES[roundi(t * (SHADES.length() - 1))]
		put(x, y + r, line, color)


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


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), background)
	# Centre the grid in the leftover pixels, snapped to whole pixels so glyphs stay crisp.
	draw_set_transform(((size - Vector2(cols, rows) * cell) / 2).floor())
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
