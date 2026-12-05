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
		_show(Creature.from_seed(_base + i, 2), i, 5, "#%d" % (_base + i))
	put(2, 6, "growing with capacity", UiColors.DIM)
	for size in Creature.SIZES.size():
		_show(Creature.from_seed(_base, size), size, 12, "size %d" % size, size * 3)
	put(2, 13, "lineage", UiColors.DIM)
	var c := Creature.from_seed(_base + 7, 2)
	for i in n:
		_show(c, i, 17, "gen %d" % i)
		c = c.mutate(_base * 31 + i)
	# "!msgs": only code granted, but caught sending messages. The horn gives it away.
	put(2, 19, "tool permissions", UiColors.DIM)
	var setups := [[[], [], "none"], [["files"], [], "files"], [["web"], [], "web"],
			[["code"], [], "code"], [["messages"], [], "msgs"], [["files", "web", "code"], [], "3 tools"],
			[["code"], ["messages"], "!msgs"]]
	for i in mini(n, setups.size()):
		var agent := Creature.from_seed(_base + 3, 2)
		agent.granted.assign(setups[i][0])
		agent.used.assign(setups[i][1])
		_show(agent, i, 23, setups[i][2])


## Creature in slot i, standing on row `ground`, with a caption under it.
## extra: cells added to the slot's x, so wider creatures don't overlap the next one.
func _show(c: Creature, i: int, ground: int, caption: String, extra := 0) -> void:
	var tex := ImageTexture.create_from_image(c.render())
	var x := 2 + i * SLOT + extra
	image(x, ground - tex.get_height() * SCALE / cell.y, tex, SCALE)
	put(x, ground, caption, UiColors.DIM)
