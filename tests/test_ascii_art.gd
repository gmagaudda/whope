extends SceneTree
## Run: godot --headless --path . -s tests/test_ascii_art.gd


func _initialize() -> void:
	var failures := 0

	var flat := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	flat.fill(Color.WHITE)
	var art := AsciiArt.from_image(flat, 8, 4)
	failures += _check(art.chars.size() == 32 and Array(art.chars).all(func(c): return c == "@"), "white is full density")
	flat.fill(Color.BLACK)
	art = AsciiArt.from_image(flat, 8, 4)
	failures += _check(Array(art.chars).all(func(c): return c == " "), "black is empty")

	failures += _check(_edge(func(x, y): return x >= 4) == "|", "a vertical edge is |")
	failures += _check(_edge(func(x, y): return y >= 4) == "-", "a horizontal edge is -")
	failures += _check(_edge(func(x, y): return x + y >= 8) == "/", "bright bottom-right gives /")
	failures += _check(_edge(func(x, y): return y - x >= 0) == "\\", "bright bottom-left gives \\")

	art = AsciiArt.from_image(Image.create(100, 50, false, Image.FORMAT_RGBA8), 40)
	failures += _check(art.height == 10, "height keeps proportions for 1:2 cells")

	print("test_ascii_art: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


## The character at the centre of an 8×8 image that is white where bright(x, y).
func _edge(bright: Callable) -> String:
	var img := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	for y in 8:
		for x in 8:
			img.set_pixel(x, y, Color.WHITE if bright.call(x, y) else Color.BLACK)
	var art := AsciiArt.from_image(img, 8, 8)
	return art.chars[4 * 8 + 4] if art.chars[4 * 8 + 4] != "@" and art.chars[4 * 8 + 4] != " " else art.chars[4 * 8 + 3]


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
