extends AsciiGrid
## An ASCII image with a typewriter dialog under it. Open scenes/story.tscn.
## Any key restarts the line, or shows it whole if it is still typing.

## Creatures never go through AsciiArt: they stay pixel art (see "Creature" in CONTEXT.md).
## The demo converts a lit sphere generated in code instead, a subject with real shading.
const TINT := Color("#7fd6a8")
const SPEAKER := "THE LAB"
const LINE := "The run finished at 03:12. Nobody started it, and the loss is lower than anything we have trained."

var _art: AsciiArt
var _time := 0.0


func _ready() -> void:
	super()
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	var h := rows - 7
	_art = AsciiArt.from_image(_sphere(256), h * 2, h)


func _process(delta: float) -> void:
	_time += delta
	clear()
	_art.draw(self, (cols - _art.width) / 2, 0, TINT)
	var shown := AsciiGrid.typed_chars(LINE, _time)
	# The ▼ blinks once the line is out, like a prompt to go on.
	var blink := fmod(_time, 1.0) < 0.6
	dialog(1, rows - 6, cols - 2, 5, SPEAKER, LINE, shown, blink)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		accept_event()
		_time = 0.0 if AsciiGrid.typed_chars(LINE, _time) >= LINE.length() else 1000.0


## A sphere lit from the upper left, on black.
static func _sphere(size: int) -> Image:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var light := Vector3(-0.5, -0.6, 0.62).normalized()
	for y in size:
		for x in size:
			var p := Vector2(x, y) / (size / 2.0) - Vector2.ONE
			if p.length() > 0.95:
				continue
			var n := Vector3(p.x, p.y, sqrt(maxf(0.0, 0.9025 - p.length_squared()))).normalized()
			var l := clampf(n.dot(light), 0.0, 1.0)
			img.set_pixel(x, y, Color(l, l, l))
	return img
