class_name DeckKnob
extends DeckControl
## A dial over a fixed ladder of values. Click its right half to turn it one click up, its
## left half for one click down (arrows show which while the mouse is over it). The wheel
## works too, slowed down so a trackpad swipe moves it a click at a time, not ten.
## 9×4 cells: name, dial (two rows), value. Each group of knobs on the deck has its own
## shape (style), so a glance tells which kind of setting a knob is:
##   selector: rounded square with a nub, the run's setup (chosen once, like a mode switch)
##   big:      knurled, the biggest, the learning rate (the one you work all run)
##   small:    plain small dial with a dot, regularisation (fine trims)
##   bar:      a bar across a round base, stability (warmup)

signal changed(index: int)

## Wheel: scroll this much (a mouse notch is 1, trackpads send fractions) per click, and
## no faster than one click every WHEEL_GAP seconds.
const WHEEL_STEP := 1.0
const WHEEL_GAP := 0.18
const SWEEP := deg_to_rad(135.0)

var values: Array = []
var index := 0
## The part of the ladder it may turn through (a mission can narrow it); hi -1 is the top.
var lo := 0
var hi := -1
## Turns a ladder value into the text under the dial.
var format := func(v: Variant) -> String: return str(v)
var _wheel := 0.0
var _last_wheel := -INF
var _last_scroll := -INF
## The half under the mouse: -1 left, 1 right, 0 outside.
var _side := 0
var style := "big"


func _init(name_: String, values_: Array, format_: Callable, style_ := "big") -> void:
	super()
	style = style_
	label = name_
	values = values_
	format = format_


func value() -> Variant:
	return values[index]


## Points the dial at the ladder value closest to v (on a log scale for positive values).
func show_value(v: float) -> void:
	var best := 0
	for i in values.size():
		if _dist(values[i], v) < _dist(values[best], v):
			best = i
	if best != index:
		index = best
		queue_redraw()


static func _dist(a: float, b: float) -> float:
	return absf(log(a) - log(b)) if a > 0.0 and b > 0.0 else absf(a - b) * 1e6


## Turns the knob by `clicks` and reports it, as a hand would.
func turn(clicks: int) -> void:
	var to := clampi(index + clicks, lo, values.size() - 1 if hi < 0 else hi)
	if to != index and enabled:
		index = to
		queue_redraw()
		changed.emit(index)


func _gui_input(event: InputEvent) -> void:
	var mm := event as InputEventMouseMotion
	if mm:
		var side := -1 if mm.position.x < size.x / 2.0 else 1
		if side != _side:
			_side = side
			queue_redraw()
	if not enabled:
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed:
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				turn(-1 if mb.position.x < size.x / 2.0 else 1)
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_RIGHT:
				_scroll(mb.factor if mb.factor > 0.0 else 1.0)
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_LEFT:
				_scroll(-(mb.factor if mb.factor > 0.0 else 1.0))
		accept_event()


func _scroll(amount: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_scroll > 0.3 or (_wheel != 0.0 and signf(amount) != signf(_wheel)):
		_wheel = 0.0  # a new gesture, or a change of direction
	_last_scroll = now
	_wheel += amount
	if absf(_wheel) >= WHEEL_STEP and now - _last_wheel >= WHEEL_GAP:
		turn(int(signf(_wheel)))
		_wheel = 0.0
		_last_wheel = now


func _notification(what: int) -> void:
	if what == NOTIFICATION_MOUSE_EXIT and _side != 0:
		_side = 0
		queue_redraw()


func _draw() -> void:
	var c := cell()
	text_centered(label, 0, ink(UiColors.DIM))
	var centre := Vector2(floorf(size.x / 2.0), floorf(c.y * 2.0))
	var r: float = {"big": 12.0, "selector": 10.0, "small": 8.0, "bar": 10.0}[style]
	# A tick per ladder step around the dial; the current one bright.
	for i in values.size():
		var t := _angle(i)
		var p := Vector2(sin(t), -cos(t)) * (r + 2.0)
		px(centre, roundi(p.x), roundi(p.y), UiColors.BRIGHT if i == index else UiColors.DIM)
	_body(centre, r, _angle(index))
	text_centered(format.call(values[index]), 3, ink())
	# Which way a click turns it: the arrow on the side under the mouse.
	if _side != 0 and enabled:
		var c2 := cell()
		var y := c2.y * 2.0 - c2.y / 2.0 + AsciiGrid.FONT.get_ascent(AsciiGrid.FONT_SIZE)
		var at_min := index <= lo and _side < 0
		var at_max := index >= (values.size() - 1 if hi < 0 else hi) and _side > 0
		draw_string(AsciiGrid.FONT, Vector2(0.0 if _side < 0 else size.x - c2.x, y), "←" if _side < 0 else "→",
				HORIZONTAL_ALIGNMENT_LEFT, -1, AsciiGrid.FONT_SIZE, UiColors.DIM if at_min or at_max else UiColors.BRIGHT)


## The knob itself, rasterised pixel by pixel in its own turned frame, so every shape turns
## the same way: outline in ink, inside in the panel colour, its pointer bright.
func _body(centre: Vector2, r: float, a: float) -> void:
	var n := ceili(r) + 2
	var edge := ink()
	var mark := ink(UiColors.BRIGHT)
	for y in range(-n, n + 1):
		for x in range(-n, n + 1):
			var k := _shape(x, y, r, a)
			if k == 0:
				continue
			var outline := _shape(x + 1, y, r, a) == 0 or _shape(x - 1, y, r, a) == 0 \
					or _shape(x, y + 1, r, a) == 0 or _shape(x, y - 1, r, a) == 0
			px(centre, x, y, edge if outline else (mark if k == 2 else UiColors.PANEL))


## 0 outside, 1 knob, 2 pointer, for pixel (x, y) of a knob of radius r turned to angle a.
func _shape(x: int, y: int, r: float, a: float) -> int:
	var v := x * sin(a) - y * cos(a)  # along the pointer
	var u := x * cos(a) + y * sin(a)  # across it
	var d := sqrt(u * u + v * v)
	match style:
		"selector":
			var s := r * 0.85
			var body := pow(absf(u), 4) + pow(absf(v), 4) <= pow(s, 4)
			if not body and not (absf(u) <= 1.5 and v > 0.0 and v <= r + 1.0):
				return 0
			return 2 if absf(u) < 1.0 and v > 1.0 and v < s - 1.0 else 1
		"small":
			if d > r:
				return 0
			return 2 if Vector2(u, v - (r - 3.0)).length() <= 1.3 else 1
		"bar":
			var base := d <= r * 0.55
			var bar := absf(u) <= 2.5 * (1.0 - 0.4 * maxf(v, 0.0) / r) and v <= r and v >= -r * 0.7
			if not base and not bar:
				return 0
			return 2 if absf(u) < 0.8 and v > r * 0.35 and v < r - 1.5 else 1
	# big: knurled rim, teeth turning with the knob
	var teeth := int(floor((atan2(u, v) + PI) / TAU * 28.0)) % 2
	if d > r - teeth:
		return 0
	return 2 if absf(u) < 1.0 and v > 2.0 and v < r - 2.5 else 1


func _angle(i: int) -> float:
	return lerpf(-SWEEP, SWEEP, float(i) / maxi(1, values.size() - 1))
