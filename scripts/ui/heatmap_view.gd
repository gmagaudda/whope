class_name HeatmapView
extends AsciiGrid
## Shows a LifeGrid in a frame, one tick every TICK seconds.

## One tick every 150 ms at 1x speed (CONTEXT.md, "Regole della heatmap").
const TICK := 0.15
## 64 wide as in the spec; 44 tall because 64 rows of half blocks don't fit at 720p.
const GRID_W := 64
const GRID_H := 44

var life := LifeGrid.new(GRID_W, GRID_H, 1)
var _ticks := 0
var _timer := 0.0


func _ready() -> void:
	super()
	life.randomize_cells(0.3)
	# Learning-rate knob at r = 1: 0.005 × r².
	life.birth_rate = 0.005
	grid_resized.connect(_render)
	_render()


func _process(delta: float) -> void:
	_timer += delta
	if _timer < TICK:
		return
	_timer -= TICK
	life.step()
	_ticks += 1
	_render()


func _render() -> void:
	clear()
	var w := GRID_W + 4
	var x := maxi(0, (cols - w) / 2)
	box(x, 0, w, GRID_H / 2 + 2, "single", "heatmap · mind", UiColors.DIM)
	bitmap(x + 2, 1, GRID_W, GRID_H, life.cells)
	put(x + 2, GRID_H / 2 + 2, "tick %d   alive %d" % [_ticks, life.population()], UiColors.DIM)
