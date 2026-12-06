class_name DeckLever
extends DeckControl
## A lever with a few positions: click one of them, or grab it and drag sideways.
## 12×4 cells: name, lever (two rows), the positions with the current one bright.

signal changed(index: int)

const TILT := deg_to_rad(50.0)

var labels: Array = []
var index := 0
var _dragging := false


func _init(name_: String, labels_: Array) -> void:
	super()
	label = name_
	labels = labels_


func pull(to: int) -> void:
	to = clampi(to, 0, labels.size() - 1)
	if to != index and enabled:
		index = to
		queue_redraw()
		changed.emit(index)


func _gui_input(event: InputEvent) -> void:
	if not enabled:
		return
	var mb := event as InputEventMouseButton
	if mb and mb.button_index == MOUSE_BUTTON_LEFT:
		_dragging = mb.pressed
		if mb.pressed:
			pull(_slot(mb.position.x))
		accept_event()
	var mm := event as InputEventMouseMotion
	if mm and _dragging:
		pull(_slot(mm.position.x))
		accept_event()


func _slot(x: float) -> int:
	return clampi(floori(x / size.x * labels.size()), 0, labels.size() - 1)


func _draw() -> void:
	var c := cell()
	text_centered(label, 0, ink(UiColors.DIM))
	var pivot := Vector2(floorf(size.x / 2.0), floorf(c.y * 3.0) - PX * 2)
	var stick := floorf(c.y * 2.0 / PX) - 7.0
	# The slot it moves in, then the stick and its knob.
	pixel_line(pivot, Vector2(-stick * 0.9, 1), Vector2(stick * 0.9, 1), UiColors.DIM)
	var a := lerpf(-TILT, TILT, float(index) / maxi(1, labels.size() - 1))
	var tip := Vector2(sin(a), -cos(a)) * stick
	pixel_line(pivot, Vector2.ZERO, tip, ink())
	pixel_circle(pivot + tip * PX, 3.5, ink(UiColors.BRIGHT), ink(UiColors.BRIGHT))
	var slot_w := size.x / labels.size()
	for i in labels.size():
		var t: String = labels[i]
		draw_string(AsciiGrid.FONT, Vector2(floorf(slot_w * (i + 0.5) - t.length() * c.x / 2.0),
				3 * c.y + AsciiGrid.FONT.get_ascent(AsciiGrid.FONT_SIZE)), t,
				HORIZONTAL_ALIGNMENT_LEFT, -1, AsciiGrid.FONT_SIZE, ink(UiColors.BRIGHT) if i == index else UiColors.DIM)
