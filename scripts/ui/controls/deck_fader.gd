class_name DeckFader
extends DeckControl
## A mixer fader: grab it and drag up or down; it follows the pointer, notch by notch, so a
## trackpad is as precise as a mouse (the position is absolute, not a speed). A click on the
## track jumps there. The wheel works too, slowed down like the knobs.
## Name and value are drawn by the screen; this is the bar and its handle.

signal changed(level: int)

const STEPS := 10
const WHEEL_GAP := 0.18

var level := 5
var color := UiColors.FG
var _wheel := 0.0
var _last_wheel := -INF
var _last_scroll := -INF
var _dragging := false


func _init(name_: String, color_: Color, level_ := 5) -> void:
	super()
	label = name_
	color = color_
	level = level_


func nudge(by: int) -> void:
	var to := clampi(level + by, 0, STEPS)
	if to != level and enabled:
		level = to
		queue_redraw()
		changed.emit(level)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb:
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_dragging = mb.pressed
			if mb.pressed:
				_follow(mb.position.y)
			queue_redraw()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			_scroll(mb.factor if mb.factor > 0.0 else 1.0)
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_scroll(-(mb.factor if mb.factor > 0.0 else 1.0))
		accept_event()
	var mm := event as InputEventMouseMotion
	if mm and _dragging:
		_follow(mm.position.y)
		accept_event()


## Sets the level to the notch nearest the pointer's height.
func _follow(y: float) -> void:
	var track := _track()
	var t := clampf((track.end.y - y) / track.size.y, 0.0, 1.0)
	nudge(roundi(t * STEPS) - level)


func _track() -> Rect2:
	return Rect2(Vector2(floorf(size.x / 2.0) - 3, 6), Vector2(6, size.y - 12))


func _scroll(amount: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - _last_scroll > 0.3 or (_wheel != 0.0 and signf(amount) != signf(_wheel)):
		_wheel = 0.0
	_last_scroll = now
	_wheel += amount
	if absf(_wheel) >= 1.0 and now - _last_wheel >= WHEEL_GAP:
		nudge(int(signf(_wheel)))
		_wheel = 0.0
		_last_wheel = now


func _draw() -> void:
	var w := size.x
	var track := _track()
	draw_rect(track, UiColors.PANEL)
	# The filled part in the source's colour, notch marks every step.
	var fill_h := track.size.y * level / STEPS
	draw_rect(Rect2(track.position + Vector2(-6, track.size.y - fill_h), Vector2(18, fill_h)), color.darkened(0.15))
	for i in STEPS + 1:
		var y := track.position.y + track.size.y * (1.0 - float(i) / STEPS)
		draw_rect(Rect2(Vector2(track.position.x - 14, y), Vector2(4, 2)), UiColors.DIM)
	var hy := track.position.y + track.size.y - fill_h
	var handle := Rect2(Vector2(track.position.x - 12, hy - 5), Vector2(30, 10))
	draw_rect(handle, UiColors.BRIGHT if _hover or _dragging else color.lightened(0.3))
	draw_rect(Rect2(handle.position + Vector2(4, 4), Vector2(22, 2)), UiColors.BG)
