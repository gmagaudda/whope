extends SceneTree
## Run: godot --headless --path . -s tests/test_activity.gd


func _initialize() -> void:
	var failures := 0

	for kind in Activity.ICONS:
		for frame in Activity.ICONS[kind].frames:
			var ok: bool = frame.size() == Activity.SIZE
			for row in frame:
				ok = ok and row.length() == Activity.SIZE and row.replace("#", "").replace(".", "") == ""
			failures += _check(ok, "%s frames are %dx%d of # and ." % [kind, Activity.SIZE, Activity.SIZE])

	var g := AsciiGrid.new()
	g.size = Vector2(1280, 720)
	root.add_child(g)
	await process_frame

	Activity.draw(g, 0, 0, "training", "Training", 0.0)
	failures += _check(g._sprites.size() == 1, "draw adds one sprite")
	failures += _check(_row(g, 0, 3, 10) == "Training..", "label sits after the icon, with dots")
	Activity.draw(g, 0, 1, "failed", "Run diverged", 5.0)
	failures += _check(_row(g, 1, 3, 13) == "Run diverged ", "failed label has no dots")
	g.clear()
	failures += _check(g._sprites.is_empty(), "clear removes sprites")

	g.shimmer(0, 2, "abcdefghij", 0.5)
	var mid := g._colors[2 * g.cols + 5]
	var edge := g._colors[2 * g.cols]
	failures += _check(mid.is_equal_approx(UiColors.BRIGHT) and edge.is_equal_approx(UiColors.DIM), "shimmer lights the middle at phase 0.5")

	print("test_activity: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _row(g: AsciiGrid, y: int, x: int, w: int) -> String:
	var s := ""
	for i in w:
		s += String.chr(g._codes[y * g.cols + x + i])
	return s


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
