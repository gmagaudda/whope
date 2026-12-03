class_name AsciiArt
## Turns an image into characters, the way the "Last Usher" reference does (CONTEXT.md):
## flat areas get a density ramp by brightness, edges get / \ | - along their direction.
## The result is plain data, drawn into any AsciiGrid with draw().

## From empty to dense.
const RAMP := " .:-=+*#%@"
## Brightness changes above this (Sobel magnitude, 0..~4) are drawn as an edge.
const EDGE_THRESHOLD := 1.4

## One character per cell, row-major.
var chars := PackedStringArray()
## Per cell: brightness 0..1 after levels, and the source colour.
var light := PackedFloat32Array()
var colors := PackedColorArray()
var width := 0
var height := 0


## Converts img to w×h cells. lo/hi are levels: brightness below lo is empty, above hi full,
## so a dark background can stay blank. With h <= 0, h keeps the image's proportions for
## AsciiGrid cells, which are twice as tall as they are wide.
static func from_image(img: Image, w: int, h := 0, lo := 0.0, hi := 1.0, edges := true) -> AsciiArt:
	if h <= 0:
		h = maxi(1, roundi(w * float(img.get_height()) / img.get_width() / 2.0))
	var small := img.duplicate() as Image
	small.convert(Image.FORMAT_RGBA8)
	small.resize(w, h, Image.INTERPOLATE_LANCZOS)
	var art := AsciiArt.new()
	art.width = w
	art.height = h
	for y in h:
		for x in w:
			var c := small.get_pixel(x, y)
			art.colors.append(c)
			art.light.append(clampf((c.get_luminance() - lo) / maxf(hi - lo, 0.001), 0.0, 1.0))
	var edge_light := PackedFloat32Array()
	for y in h:
		for x in w:
			var ch := art._edge_char(x, y) if edges else ""
			if ch == "":
				ch = RAMP[roundi(art.light[y * w + x] * (RAMP.length() - 1))]
				edge_light.append(-1.0)
			else:
				# An edge cell often sits on the dark side: draw it as bright as the bright side.
				edge_light.append(maxf(maxf(art._l(x - 1, y), art._l(x + 1, y)), maxf(art._l(x, y - 1), art._l(x, y + 1))))
			art.chars.append(ch)
	for i in edge_light.size():
		if edge_light[i] >= 0.0:
			art.light[i] = edge_light[i]
	return art


## Draws at (x, y). Without a tint each cell keeps its source colour, faded by brightness;
## with one, cells run from the tint's dark end (dim) to the tint (bright).
func draw(grid: AsciiGrid, x: int, y: int, tint := Color.TRANSPARENT) -> void:
	for r in height:
		for c in width:
			var i := r * width + c
			if chars[i] == " ":
				continue
			# Quantised to 6 steps: neighbours share colours, so the grid draws longer runs.
			var t := snappedf(0.5 + 0.5 * light[i], 1.0 / 6.0)
			var base := colors[i] if tint == Color.TRANSPARENT else tint
			grid.put(x + c, y + r, chars[i], UiColors.BG.lerp(base, t))


func _l(x: int, y: int) -> float:
	return light[clampi(y, 0, height - 1) * width + clampi(x, 0, width - 1)]


## Sobel gradient; the edge runs across it. Screen y points down, so a gradient towards
## bottom-right (gx, gy same sign) means an edge rising to the right: "/".
func _edge_char(x: int, y: int) -> String:
	var gx := (_l(x + 1, y - 1) + 2 * _l(x + 1, y) + _l(x + 1, y + 1)) \
			- (_l(x - 1, y - 1) + 2 * _l(x - 1, y) + _l(x - 1, y + 1))
	var gy := (_l(x - 1, y + 1) + 2 * _l(x, y + 1) + _l(x + 1, y + 1)) \
			- (_l(x - 1, y - 1) + 2 * _l(x, y - 1) + _l(x + 1, y - 1))
	if sqrt(gx * gx + gy * gy) < EDGE_THRESHOLD:
		return ""
	var a := fposmod(rad_to_deg(atan2(gy, gx)), 180.0)  # gradient direction, 0..180
	if a < 22.5 or a >= 157.5:
		return "|"
	if a < 67.5:
		return "/"
	if a < 112.5:
		return "-"
	return "\\"
