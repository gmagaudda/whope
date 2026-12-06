class_name DeckSwitch
extends DeckControl
## An on/off toggle: click anywhere on it. 7×4 cells: name, toggle, ON/OFF.

signal toggled(on: bool)

var on := false


func _init(name_: String) -> void:
	super()
	label = name_


func flip() -> void:
	if enabled:
		on = not on
		queue_redraw()
		toggled.emit(on)


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		flip()
		accept_event()


func _draw() -> void:
	var c := cell()
	text_centered(label, 0, ink(UiColors.DIM))
	var w := 22
	var h := 12
	var origin := Vector2(floorf(size.x / 2.0) - w / 2 * PX, floorf(c.y * 2.0) - h / 2 * PX)
	pixel_rect(origin, w, h, ink(), UiColors.BRIGHT.darkened(0.55) if on else UiColors.PANEL)
	var kx := w - h + 1 if on else 1
	pixel_rect(origin + Vector2(kx + 1, 2) * PX, h - 4, h - 4, ink(UiColors.BRIGHT), ink(UiColors.BRIGHT) if on else ink())
	text_centered("ON" if on else "OFF", 3, ink(UiColors.BRIGHT) if on else ink(UiColors.DIM))
