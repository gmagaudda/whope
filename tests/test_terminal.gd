extends SceneTree
## Run: godot --headless --path . -s tests/test_terminal.gd

const TerminalScreenScript := preload("res://scripts/ui/terminal_screen.gd")


func _initialize() -> void:
	var t: TerminalScreen = TerminalScreenScript.new()
	t.size = Vector2(1280, 720)
	root.add_child(t)
	await process_frame
	var failures := 0

	failures += _check(t.cols > 40 and t.rows > 20, "grid sized from the font")
	t.finish_boot()
	failures += _check(not t.is_booting(), "boot can be skipped")
	failures += _check(_has(t, "[ WARN ]"), "boot log printed")

	t.execute("help")
	failures += _check(_has(t, "  train"), "help lists commands")
	t.execute("echo hello there")
	failures += _check(t.lines_text()[-1] == "hello there", "echo keeps spaces")
	t.execute("nope")
	failures += _check(_has(t, "command not found: nope"), "unknown command reported")
	t.execute("clear")
	failures += _check(t.lines_text().is_empty(), "clear empties the scrollback")

	# History: up walks back, down walks forward and restores the unfinished line.
	_type(t, "who")
	_key(t, KEY_UP)
	failures += _check(t.current_input() == "clear", "up recalls the last command")
	_key(t, KEY_UP)
	_key(t, KEY_UP)
	failures += _check(t.current_input() == "echo hello there", "up walks further back")
	_key(t, KEY_DOWN)
	_key(t, KEY_DOWN)
	_key(t, KEY_DOWN)
	failures += _check(t.current_input() == "who", "down restores the draft")
	_key(t, KEY_DOWN)
	failures += _check(t.current_input() == "who", "down stops at the draft")

	# Editing in the middle of the line, then completion.
	_key(t, KEY_HOME)
	_type(t, "x")
	failures += _check(t.current_input() == "xwho", "typing inserts at the caret")
	_key(t, KEY_DELETE)
	_key(t, KEY_BACKSPACE)
	failures += _check(t.current_input() == "ho", "delete and backspace edit around the caret")
	_key(t, KEY_C, true)
	failures += _check(t.current_input() == "", "ctrl+c cancels the line")
	_type(t, "wh")
	_key(t, KEY_TAB)
	failures += _check(t.current_input() == "whoami ", "tab completes a unique command")
	_key(t, KEY_ENTER)
	failures += _check(t.lines_text()[-1] == "researcher", "enter runs the line")
	t.execute("whoami ")
	_key(t, KEY_UP)
	_key(t, KEY_UP)
	failures += _check(t.current_input() == "clear", "repeated commands are stored once")

	print("test_terminal: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0


func _key(t: TerminalScreen, keycode: Key, ctrl := false) -> void:
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = keycode
	e.ctrl_pressed = ctrl
	t._gui_input(e)


func _type(t: TerminalScreen, text: String) -> void:
	for ch in text:
		var e := InputEventKey.new()
		e.pressed = true
		e.unicode = ch.unicode_at(0)
		t._gui_input(e)


func _has(t: TerminalScreen, needle: String) -> bool:
	for line in t.lines_text():
		if line.contains(needle):
			return true
	return false
