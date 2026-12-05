extends AsciiGrid
## Creature animation sampler: one row per state. Open scenes/creature_anim.tscn; any key
## rolls new creatures.

const SCALE := 3
const SLOT := 15
const FPS := 12.0

var _base := 1
var _time := 0.0
var _shown := -1


func _ready() -> void:
	super()
	focus_mode = Control.FOCUS_ALL
	grab_focus()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		accept_event()
		_base += 100
		_shown = -1


func _process(delta: float) -> void:
	_time += delta
	# Redraw only when the frame number moves: pixel art animates in steps, not smoothly.
	var f := int(_time * FPS)
	if f == _shown:
		return
	_shown = f
	_render(f / FPS)


func _render(t: float) -> void:
	clear()
	box(0, 0, cols, rows, "single", "creature states · seed %d" % _base, UiColors.DIM)
	for r in Creature.STATES.size():
		var state: String = Creature.STATES[r]
		var ground := 5 + r * 4
		put(2, ground - 1, state, UiColors.DIM)
		for i in (cols - 14) / SLOT:
			var c := Creature.from_seed(_base + r * 10 + i, 2)
			var fr := c.frame(state, t)
			var img: Image = fr.image
			var px: Vector2 = Vector2(14 + i * SLOT, ground) * cell + fr.offset * SCALE \
					- Vector2(0, img.get_height() * SCALE)
			image(px.x / cell.x, px.y / cell.y, ImageTexture.create_from_image(img), SCALE)
			if state == "sleep":
				# Zs drift up from the head and start over.
				var z := fposmod(t * 0.7 + i * 0.3, 1.0)
				put(14 + i * SLOT + 4 + int(z * 2), ground - 2 - int(z * 2), "z" if z < 0.5 else "Z", UiColors.DIM)
