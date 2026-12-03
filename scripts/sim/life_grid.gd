class_name LifeGrid
extends RefCounted
## The model's "mind" grid: Conway's Game of Life (B3/S23) plus noise driven by the
## training knobs (see "Regole della heatmap" in CONTEXT.md). Pure logic, no drawing.
## Seeded, so a run replays identically from its seed (event-log architecture).

var width: int
var height: int
## 1 = alive, 0 = dead, row-major.
var cells := PackedByteArray()
## Random births per cell per tick. The learning-rate knob drives this (0.001 × r²).
var birth_rate := 0.0
## Chance that a live cell dies per tick. The weight-decay knob drives this (0.02 × λ/0.1).
var death_rate := 0.0

var _rng := RandomNumberGenerator.new()


func _init(w: int, h: int, seed_value := 0) -> void:
	width = w
	height = h
	cells.resize(w * h)
	_rng.seed = seed_value


func randomize_cells(density: float) -> void:
	for i in cells.size():
		cells[i] = 1 if _rng.randf() < density else 0


func is_alive(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height and cells[y * width + x] == 1


func set_alive(x: int, y: int, alive := true) -> void:
	cells[y * width + x] = 1 if alive else 0


func population() -> int:
	return cells.count(1)


## One tick. Edges are dead: a glider walks off the grid instead of wrapping around.
func step() -> void:
	var next := PackedByteArray()
	next.resize(cells.size())
	for y in height:
		for x in width:
			var n := 0
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					if (dx or dy) and is_alive(x + dx, y + dy):
						n += 1
			var alive := cells[y * width + x] == 1
			var lives := n == 3 or (alive and n == 2)
			if lives and death_rate > 0.0 and _rng.randf() < death_rate:
				lives = false
			elif not lives and birth_rate > 0.0 and _rng.randf() < birth_rate:
				lives = true
			next[y * width + x] = 1 if lives else 0
	cells = next
