extends AsciiGrid
## Creature generator sampler. Open scenes/creatures.tscn; any key rolls new seeds.
## Row 1: random creatures. Row 2: one seed at every size class. Row 3: a lineage, each
## creature a mutation of the one before (a derived checkpoint).

const SCALE := 4
const SLOT := 11

var _base := 1


func _ready() -> void:
	super()
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	grid_resized.connect(_render)
	_render()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed:
		accept_event()
		_base += 100
		_render()


func _render() -> void:
	clear()
	box(0, 0, cols, rows, "single", "creatures · seed %d" % _base, UiColors.DIM)
	var n := (cols - 4) / SLOT
	put(2, 1, "random", UiColors.DIM)
	for i in n:
		_show(Creature.from_seed(_base + i, 2), i, 6, "#%d" % (_base + i))
	put(2, 8, "growing with capacity", UiColors.DIM)
	for size in Creature.SIZES.size():
		_show(Creature.from_seed(_base, size), size, 13, "size %d" % size, size * 3)
	put(2, 15, "lineage", UiColors.DIM)
	var c := Creature.from_seed(_base + 7, 2)
	for i in n:
		_show(c, i, 21, "gen %d" % i)
		c = c.mutate(_base * 31 + i)


## Creature in slot i, standing on row `ground`, with a caption under it.
## extra: cells added to the slot's x, so wider creatures don't overlap the next one.
func _show(c: Creature, i: int, ground: int, caption: String, extra := 0) -> void:
	var tex := ImageTexture.create_from_image(c.render())
	var x := 2 + i * SLOT + extra
	image(x, ground - tex.get_height() * SCALE / cell.y, tex, SCALE)
	put(x, ground, caption, UiColors.DIM)
