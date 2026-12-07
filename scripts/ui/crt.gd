extends CanvasLayer
## Autoload: the phosphor CRT glass over every scene (assets/shaders/crt.gdshader). Each
## window sets its phosphor in UiColors.phosphor; the glass follows it.

## Must match the shader's `curve`: the mouse is bent the same way, so a click lands on
## what is drawn under the pointer, not where it would be on flat glass.
const CURVE := 0.025

var _rect := ColorRect.new()
var _scene_id := 0
var _on_time := 0.0
## Seconds to the next glitch, and how long the current one still lasts.
var _next_glitch := 4.0
var _glitch_left := 0.0


func _ready() -> void:
	layer = 128
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = preload("res://assets/shaders/crt.gdshader")
	_rect.material = mat
	add_child(_rect)


func _process(delta: float) -> void:
	var mat := _rect.material as ShaderMaterial
	var c := UiColors.phosphor
	mat.set_shader_parameter("phosphor", Vector3(c.r, c.g, c.b))
	# Every new scene switches the set on again.
	var scene := get_tree().current_scene
	var id := scene.get_instance_id() if scene else 0
	if id != _scene_id:
		_scene_id = id
		_on_time = 0.0
	_on_time += delta
	mat.set_shader_parameter("on_time", _on_time)
	# Now and then a band of rows slips for a blink: the set is old, not broken.
	_next_glitch -= delta
	if _next_glitch <= 0.0:
		_next_glitch = randf_range(5.0, 12.0)
		_glitch_left = randf_range(0.06, 0.14)
		mat.set_shader_parameter("glitch_y", randf())
	_glitch_left -= delta
	mat.set_shader_parameter("glitch", 1.0 if _glitch_left > 0.0 else 0.0)


## Where a point seen on the curved glass really is on the flat screen (the shader's warp).
static func warp(p: Vector2, screen: Vector2) -> Vector2:
	var uv := p / screen - Vector2(0.5, 0.5)
	uv *= 1.0 + CURVE * uv.dot(uv) * 4.0
	return (uv + Vector2(0.5, 0.5)) * screen


func _input(event: InputEvent) -> void:
	var m := event as InputEventMouse
	if m == null or m.has_meta("warped"):
		return
	get_viewport().set_input_as_handled()
	var bent := m.duplicate() as InputEventMouse
	bent.set_meta("warped", true)
	var screen := get_viewport().get_visible_rect().size
	bent.position = warp(m.position, screen)
	bent.global_position = warp(m.global_position, screen)
	get_viewport().push_input(bent, true)  # already in viewport coordinates
