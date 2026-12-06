extends SceneTree
## Run: godot --headless --path . -s tests/test_life_grid.gd


func _initialize() -> void:
	var failures := 0

	var g := LifeGrid.new(6, 6)
	_seed(g, [[1, 1], [2, 1], [1, 2], [2, 2]])
	g.step()
	failures += _check(_alive(g) == [[1, 1], [2, 1], [1, 2], [2, 2]], "block is stable")

	g = LifeGrid.new(5, 5)
	_seed(g, [[1, 2], [2, 2], [3, 2]])
	g.step()
	failures += _check(_alive(g) == [[2, 1], [2, 2], [2, 3]], "blinker turns vertical")
	g.step()
	failures += _check(_alive(g) == [[1, 2], [2, 2], [3, 2]], "blinker turns back")

	g = LifeGrid.new(10, 10)
	var glider := [[1, 0], [2, 1], [0, 2], [1, 2], [2, 2]]
	_seed(g, glider)
	for i in 4:
		g.step()
	var moved := glider.map(func(p: Array) -> Array: return [p[0] + 1, p[1] + 1])
	moved.sort_custom(_by_row)
	failures += _check(_alive(g) == moved, "glider moves one cell diagonally every 4 ticks")
	for i in 40:
		g.step()
	failures += _check(g.population() == 4, "glider hits the dead edge and stops, without wrapping")

	var a := LifeGrid.new(16, 16, 7)
	var b := LifeGrid.new(16, 16, 7)
	for x in [a, b]:
		x.randomize_cells(0.3)
		x.birth_rate = 0.05
		for i in 10:
			x.step()
	failures += _check(a.cells == b.cells, "same seed, same run")

	g = LifeGrid.new(5, 5)
	_seed(g, [[1, 1], [2, 1], [1, 2], [2, 2]])
	g.death_rate = 1.0
	g.step()
	failures += _check(g.population() == 0, "death rate kills live cells")
	g = LifeGrid.new(5, 5)
	g.birth_rate = 1.0
	g.step()
	failures += _check(g.population() == 25, "birth rate wakes dead cells")

	g = LifeGrid.new(10, 10)
	g.birth_rate = 1.0
	g.max_change = 0.1
	g.step()
	failures += _check(g.population() == 10, "clipping caps changes per tick")
	g = LifeGrid.new(6, 6)
	g.stamp(["##", "##"], 1, 1)
	g.hidden_rate = 1.0
	g.step()
	failures += _check(g.population() == 0 and g.visible().count(1) == 0, "hidden cells don't count as neighbours")
	g = LifeGrid.new(4, 4)
	g.stamp(["#.", ".#"], 3, 3)
	failures += _check(g.population() == 1, "stamps clip at the edge")

	print("test_life_grid: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _seed(g: LifeGrid, points: Array) -> void:
	for p in points:
		g.set_alive(p[0], p[1])


## Live cells as [x, y], sorted by row then column, to compare with literals.
func _alive(g: LifeGrid) -> Array:
	var out := []
	for y in g.height:
		for x in g.width:
			if g.is_alive(x, y):
				out.append([x, y])
	return out


func _by_row(p: Array, q: Array) -> bool:
	return p[1] < q[1] or (p[1] == q[1] and p[0] < q[0])


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
