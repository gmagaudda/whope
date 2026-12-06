class_name DeckControl
extends Control
## Base for the physical controls of the lab console (knobs, switches, levers, buttons):
## things you turn and press with the mouse, drawn in the same pixel and font style as the
## character grid they sit on. Sizes and positions are in grid cells (see place()).

## Pixel size of the controls' pixel art, so they match the creatures and icons.
const PX := 2

## The guide is pointing at this control: it blinks.
var highlight := false
var enabled := true:
	set(v):
		enabled = v
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if v else Control.CURSOR_ARROW
		queue_redraw()
var label := ""
var _hover := false
var _blink := 0.0


func _init() -> void:
	mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	mouse_entered.connect(func() -> void: _hover = true; queue_redraw())
	mouse_exited.connect(func() -> void: _hover = false; queue_redraw())


func _process(delta: float) -> void:
	if highlight:
		_blink += delta
		queue_redraw()


## Puts the control over grid cells (x, y), w×h cells in size.
func place(grid: AsciiGrid, x: int, y: int, w: int, h: int) -> void:
	position = grid.cell_origin() + Vector2(x, y) * grid.cell
	size = Vector2(w, h) * grid.cell


func cell() -> Vector2:
	return Vector2(AsciiGrid.FONT.get_char_size(ord("M"), AsciiGrid.FONT_SIZE).x,
			AsciiGrid.FONT.get_height(AsciiGrid.FONT_SIZE))


## Ink colour: dim when disabled, bright when hovered or blinking for the guide.
func ink(base := UiColors.FG) -> Color:
	if not enabled:
		return UiColors.DIM
	if highlight and int(_blink * 3.0) % 2 == 0:
		return UiColors.BRIGHT
	return UiColors.BRIGHT if _hover else base


## Text centred on cell row `row` of the control.
func text_centered(text: String, row: int, color: Color) -> void:
	var c := cell()
	var w := text.length() * c.x
	draw_string(AsciiGrid.FONT, Vector2(floorf((size.x - w) / 2.0), row * c.y + AsciiGrid.FONT.get_ascent(AsciiGrid.FONT_SIZE)),
			text, HORIZONTAL_ALIGNMENT_LEFT, -1, AsciiGrid.FONT_SIZE, color)


## One art pixel (PX×PX screen pixels) at art coordinates relative to `origin`.
func px(origin: Vector2, x: int, y: int, color: Color) -> void:
	draw_rect(Rect2(origin + Vector2(x, y) * PX, Vector2(PX, PX)), color)


## A pixel ring (and optional fill) of radius r art pixels, centred at `centre` (screen).
func pixel_circle(centre: Vector2, r: float, ring: Color, fill := Color.TRANSPARENT) -> void:
	var n := ceili(r)
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			var d := sqrt(x * x + y * y)
			if d <= r and d > r - 1.5:
				px(centre, x, y, ring)
			elif d <= r - 1.5 and fill.a > 0.0:
				px(centre, x, y, fill)


## A pixel line in art coordinates around `origin`.
func pixel_line(origin: Vector2, a: Vector2, b: Vector2, color: Color) -> void:
	var steps := maxi(1, ceili(a.distance_to(b)))
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		px(origin, roundi(p.x), roundi(p.y), color)


## Pixel rectangle outline in art pixels, top-left at `origin` (screen).
func pixel_rect(origin: Vector2, w: int, h: int, color: Color, fill := Color.TRANSPARENT) -> void:
	if fill.a > 0.0:
		draw_rect(Rect2(origin, Vector2(w, h) * PX), fill)
	for x in w:
		px(origin, x, 0, color)
		px(origin, x, h - 1, color)
	for y in h:
		px(origin, 0, y, color)
		px(origin, w - 1, y, color)
