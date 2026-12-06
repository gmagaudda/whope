class_name DeckButton
extends DeckControl
## A push button, 3 cells tall: its name in the middle, its keyboard key on the bottom edge.
## It lights up for a moment when pressed.

signal pressed

const FLASH := 0.15

## Keyboard shortcut shown on the bottom edge ("" for none).
var key := ""
var _lit := 0.0


func _init(name_: String, key_ := "") -> void:
	super()
	label = name_
	key = key_


func press() -> void:
	if enabled:
		_lit = FLASH
		queue_redraw()
		pressed.emit()


func _process(delta: float) -> void:
	super(delta)
	if _lit > 0.0:
		_lit -= delta
		queue_redraw()


func _gui_input(event: InputEvent) -> void:
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		press()
		accept_event()


func _draw() -> void:
	var c := cell()
	# Edges through the middle of the top and bottom rows, like the grid's box lines.
	var w := int(size.x / PX)
	var h := int((size.y - c.y) / PX)
	var lit := _lit > 0.0
	pixel_rect(Vector2(0, floorf(c.y / 2.0)), w, h, ink(), ink(UiColors.BRIGHT) if lit else UiColors.PANEL)
	text_centered(label, 1, UiColors.BG if lit else ink(UiColors.BRIGHT))
	if key != "":
		var t := " %s " % key
		var kw := t.length() * c.x
		var at := Vector2(floorf((size.x - kw) / 2.0), 2.0 * c.y - PX)
		draw_rect(Rect2(at, Vector2(kw, c.y)), UiColors.BG)
		draw_string(AsciiGrid.FONT, at + Vector2(0, AsciiGrid.FONT.get_ascent(AsciiGrid.FONT_SIZE)), t,
				HORIZONTAL_ALIGNMENT_LEFT, -1, AsciiGrid.FONT_SIZE, UiColors.DIM)
