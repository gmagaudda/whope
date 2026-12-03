extends SceneTree
## Run: godot --headless --path . -s tests/test_ascii_grid.gd

var _g: AsciiGrid


func _initialize() -> void:
	_g = AsciiGrid.new()
	_g.size = Vector2(1280, 720)
	root.add_child(_g)
	await process_frame
	var failures := 0

	_g.sparkline(0, 0, 8, PackedFloat32Array([0, 1, 2, 3, 4, 5, 6, 7]))
	failures += _check(_row(0, 8) == "▁▂▃▄▅▆▇█", "sparkline spans min to max")
	_g.sparkline(0, 1, 3, PackedFloat32Array([9, 9, 0, 5, 10]))
	failures += _check(_row(1, 3) == "▁▅█", "sparkline keeps only the last w values")
	_g.sparkline(0, 2, 3, PackedFloat32Array([2, 2, 2]))
	failures += _check(_row(2, 3) == "▅▅▅", "flat sparkline sits in the middle")
	_g.sparkline(0, 3, 2, PackedFloat32Array([0, 5]), UiColors.FG, 0.0, 10.0)
	failures += _check(_row(3, 2) == "▁▅", "sparkline honours a fixed scale")

	_g.progress(0, 4, 4, 0.0)
	failures += _check(_row(4, 4) == "░░░░", "empty bar is all track")
	_g.progress(0, 5, 4, 0.5)
	failures += _check(_row(5, 4) == "██░░", "half bar")
	_g.progress(0, 6, 4, 0.3)
	failures += _check(_row(6, 4) == "█▏░░", "bar tip advances in eighths")
	_g.progress(0, 7, 4, 0.999)
	failures += _check(_row(7, 4) == "███▉", "bar is not full before the end")
	_g.progress(0, 8, 4, 2.0)
	failures += _check(_row(8, 4) == "████", "ratio is clamped")

	_g.heatmap(0, 9, 3, 2, PackedFloat32Array([0, 0.2, 0.4, 0.6, 0.8, 1]))
	failures += _check(_row(9, 3) + _row(10, 3) == " ·░▒▓█", "heatmap maps values to shades, row by row")
	_g.heatmap(0, 11, 2, 1, PackedFloat32Array([0.1, 0.2]))
	failures += _check(_row(11, 2) == "··", "heatmap scale is fixed, not fitted to the data")

	_g.gauge(0, 12, 10, 0.3, 0.8)
	failures += _check(_row(12, 10) == "━━━─────┃─", "gauge fill and threshold tick")
	failures += _check(_g._colors[12 * _g.cols] == UiColors.FG, "gauge below threshold is calm")
	_g.gauge(0, 13, 10, 0.9, 0.8)
	failures += _check(_row(13, 10) == "━━━━━━━━┃─", "gauge past threshold")
	failures += _check(_g._colors[13 * _g.cols] == UiColors.ALARM, "gauge past threshold turns to alarm")

	print("test_ascii_grid: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _row(y: int, w: int) -> String:
	var s := ""
	for x in w:
		s += String.chr(_g._codes[y * _g.cols + x])
	return s


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
