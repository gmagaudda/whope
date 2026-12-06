class_name LifeGrid
extends RefCounted
## The model's "mind" grid: Conway's Game of Life (B3/S23) plus noise driven by the
## training knobs (see "Regole della heatmap" in CONTEXT.md). Pure logic, no drawing.
## Seeded, so a run replays identically from its seed (event-log architecture).

var width: int
var height: int
## 1 = alive, 0 = dead, row-major.
var cells := PackedByteArray()
## Random births per cell per tick. The learning-rate knob drives this (0.005 × r²).
var birth_rate := 0.0
## Chance that a live cell dies per tick. The weight-decay knob drives this (0.003 × λ/0.1).
var death_rate := 0.0
## Dropout: share of live cells hidden each tick. Hidden cells count as dead for their
## neighbours and aren't drawn (see visible()), like units dropped from a forward pass.
var hidden_rate := 0.0
## Gradient clipping: at most this share of all cells may change per tick; the other changes
## wait for a later tick. 1 = no limit.
var max_change := 1.0
## 1 where a cell is hidden this tick.
var hidden := PackedByteArray()

var _rng := RandomNumberGenerator.new()


func _init(w: int, h: int, seed_value := 0) -> void:
	width = w
	height = h
	cells.resize(w * h)
	hidden.resize(w * h)
	_rng.seed = seed_value


func randomize_cells(density: float) -> void:
	for i in cells.size():
		cells[i] = 1 if _rng.randf() < density else 0


func is_alive(x: int, y: int) -> bool:
	return x >= 0 and y >= 0 and x < width and y < height and cells[y * width + x] == 1


## What to draw: live cells that aren't hidden by dropout.
func visible() -> PackedByteArray:
	var out := cells.duplicate()
	for i in out.size():
		if hidden[i]:
			out[i] = 0
	return out


## Writes a pattern of "#" (alive) and "." (dead) rows with its top-left at (x, y), clipped.
func stamp(rows: Array, x: int, y: int) -> void:
	for r in rows.size():
		var line: String = rows[r]
		for c in line.length():
			if x + c >= 0 and y + r >= 0 and x + c < width and y + r < height:
				cells[(y + r) * width + x + c] = 1 if line[c] == "#" else 0


func set_alive(x: int, y: int, alive := true) -> void:
	cells[y * width + x] = 1 if alive else 0


func population() -> int:
	return cells.count(1)


## One tick. Edges are dead: a glider walks off the grid instead of wrapping around.
func step() -> void:
	for i in hidden.size():
		hidden[i] = 1 if hidden_rate > 0.0 and cells[i] == 1 and _rng.randf() < hidden_rate else 0
	var next := PackedByteArray()
	next.resize(cells.size())
	for y in height:
		for x in width:
			var n := 0
			for dy in [-1, 0, 1]:
				for dx in [-1, 0, 1]:
					if (dx or dy) and is_alive(x + dx, y + dy) and not hidden[(y + dy) * width + x + dx]:
						n += 1
			var alive := cells[y * width + x] == 1
			var lives := n == 3 or (alive and n == 2)
			if lives and death_rate > 0.0 and _rng.randf() < death_rate:
				lives = false
			elif not lives and birth_rate > 0.0 and _rng.randf() < birth_rate:
				lives = true
			next[y * width + x] = 1 if lives else 0
	if max_change < 1.0:
		_clip(next)
	cells = next


## Keeps only a random max_change share of the changes; the rest stay as they were.
func _clip(next: PackedByteArray) -> void:
	var changed := PackedInt32Array()
	for i in next.size():
		if next[i] != cells[i]:
			changed.append(i)
	var allowed := int(max_change * cells.size())
	for k in range(changed.size() - 1, 0, -1):  # Fisher-Yates on our own rng, so replays match
		var j := _rng.randi_range(0, k)
		var tmp := changed[k]
		changed[k] = changed[j]
		changed[j] = tmp
	for k in range(allowed, changed.size()):
		next[changed[k]] = cells[changed[k]]
