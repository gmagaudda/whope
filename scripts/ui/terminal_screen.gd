class_name TerminalScreen
extends AsciiGrid
## A full-screen terminal: boot log, then a shell with a prompt and a few commands.
## In act 1 this is the whole game interface; later it becomes one window among many.

signal command_entered(line: String)

const PROMPT := "~/lab $ "
const MAX_LINES := 500
const BOOT_STEP := 0.12

## [status, timestamp, message]. One timestamp runs backwards: an unsettling detail,
## never announced (see "Tono e stile" in CONTEXT.md).
const BOOT_LOG := [
	["OK", "0.000213", "started device manager"],
	["OK", "0.004817", "mounted /data/corpus"],
	["OK", "0.019342", "loaded tokenizer (bpe, 50257 tokens)"],
	["OK", "0.051106", "reached target compute cluster"],
	["WARN", "0.052890", "clock not synced, using hardware time"],
	["OK", "0.088431", "started checkpoint store"],
	["OK", "0.071204", "started eval harness"],
	["OK", "0.120977", "started training scheduler"],
	["OK", "0.163550", "reached target research workstation"],
]

const COMMANDS := ["help", "clear", "echo", "whoami", "boot", "train"]

const HELP := [
	"commands:",
	"  help              this list",
	"  clear             clear the screen",
	"  echo <text>       print text",
	"  whoami            who is at the keyboard",
	"  boot              replay the boot log",
	"  train             start a training run",
	"",
	"keys: up/down history, left/right/home/end move, tab completes,",
	"      ctrl+c cancels the line, ctrl+l clears the screen",
]

var _lines: Array[Dictionary] = []
var _input := ""
var _caret := 0
var _history := PackedStringArray()
## Position in _history while browsing; equal to _history.size() when editing a new line.
var _history_pos := 0
## The unfinished line, kept while browsing history so down-arrow can bring it back.
var _draft := ""
var _cursor_on := true
var _boot_index := -1
var _boot_timer := 0.0
var _blink := 0.0


func _ready() -> void:
	UiColors.phosphor = UiColors.PHOSPHOR.white
	focus_mode = Control.FOCUS_ALL
	grab_focus()
	grid_resized.connect(_render)
	_resize_grid()
	boot()


func boot() -> void:
	_lines.clear()
	_boot_index = 0
	_boot_timer = 0.0
	_render()


func is_booting() -> bool:
	return _boot_index >= 0


func finish_boot() -> void:
	while is_booting():
		_print_next_boot_line()
	_render()


func _process(delta: float) -> void:
	if is_booting():
		_boot_timer += delta
		while is_booting() and _boot_timer >= BOOT_STEP:
			_boot_timer -= BOOT_STEP
			_print_next_boot_line()
		_render()
	_blink += delta
	if _blink >= 0.53:
		_blink = 0.0
		_cursor_on = not _cursor_on
		_render()


func _print_next_boot_line() -> void:
	if _boot_index >= BOOT_LOG.size():
		_boot_index = -1
		println("")
		println("whope research workstation. type 'help' for commands.", UiColors.BRIGHT)
		return
	var entry: Array = BOOT_LOG[_boot_index]
	var status: String = "[  OK  ]" if entry[0] == "OK" else "[ WARN ]"
	println("%s [%s] %s" % [status, entry[1], entry[2]], UiColors.FG if entry[0] == "OK" else UiColors.BRIGHT)
	_boot_index += 1


func println(text: String, color := UiColors.FG) -> void:
	_lines.append({"text": text, "color": color})
	if _lines.size() > MAX_LINES:
		_lines = _lines.slice(_lines.size() - MAX_LINES)


func lines_text() -> PackedStringArray:
	var out := PackedStringArray()
	for line in _lines:
		out.append(line.text)
	return out


func execute(line: String) -> void:
	println(PROMPT + line, UiColors.BRIGHT)
	# Like bash: skip empty lines and repeats of the previous command.
	if not line.strip_edges().is_empty() and (_history.is_empty() or _history[-1] != line):
		_history.append(line)
	_history_pos = _history.size()
	_draft = ""
	var parts := line.strip_edges().split(" ", false, 1)
	if parts.is_empty():
		_render()
		return
	var arg := parts[1] if parts.size() > 1 else ""
	match parts[0]:
		"help":
			for l in HELP:
				println(l)
		"clear":
			_lines.clear()
		"echo":
			println(arg)
		"whoami":
			println("researcher")
		"boot":
			boot()
			return
		"train":
			println("opening the training console...", UiColors.DIM)
			if get_tree().current_scene == owner or get_tree().current_scene == self:
				get_tree().change_scene_to_file.call_deferred("res://scenes/training.tscn")
		_:
			println("command not found: " + parts[0], UiColors.DIM)
	command_entered.emit(line)
	_render()


func _gui_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if key == null or not key.pressed:
		return
	accept_event()
	if is_booting():
		finish_boot()
		return
	if key.ctrl_pressed and key.keycode == KEY_C:
		println(PROMPT + _input + "^C", UiColors.BRIGHT)
		_set_input("")
		_history_pos = _history.size()
	elif key.ctrl_pressed and key.keycode == KEY_L:
		_lines.clear()
	else:
		match key.keycode:
			KEY_ENTER, KEY_KP_ENTER:
				var line := _input
				_set_input("")
				execute(line)
			KEY_BACKSPACE:
				if _caret > 0:
					_input = _input.erase(_caret - 1)
					_caret -= 1
			KEY_DELETE:
				_input = _input.erase(_caret)
			KEY_LEFT:
				_caret = maxi(0, _caret - 1)
			KEY_RIGHT:
				_caret = mini(_input.length(), _caret + 1)
			KEY_HOME:
				_caret = 0
			KEY_END:
				_caret = _input.length()
			KEY_UP:
				history_prev()
			KEY_DOWN:
				history_next()
			KEY_TAB:
				complete()
			_:
				if key.unicode >= 32 and not key.ctrl_pressed:
					_input = _input.insert(_caret, String.chr(key.unicode))
					_caret += 1
	_cursor_on = true
	_blink = 0.0
	_render()


func current_input() -> String:
	return _input


func _set_input(text: String) -> void:
	_input = text
	_caret = text.length()


func history_prev() -> void:
	if _history_pos == 0:
		return
	if _history_pos == _history.size():
		_draft = _input
	_history_pos -= 1
	_set_input(_history[_history_pos])


func history_next() -> void:
	if _history_pos >= _history.size():
		return
	_history_pos += 1
	_set_input(_draft if _history_pos == _history.size() else _history[_history_pos])


## Completes the command name; with several matches, lists them like a shell does.
func complete() -> void:
	if _input.contains(" "):
		return
	var matches := COMMANDS.filter(func(c: String) -> bool: return c.begins_with(_input))
	if matches.size() == 1:
		_set_input(matches[0] + " ")
	elif matches.size() > 1:
		println(PROMPT + _input, UiColors.BRIGHT)
		println("  ".join(matches))


## Redraws the frame, the visible tail of the scrollback, and the prompt.
func _render() -> void:
	clear()
	box(0, 0, cols, rows, "single", "whope · lab terminal", UiColors.DIM)
	var inner_w := cols - 4
	var inner_h := rows - 2
	if inner_w <= 0 or inner_h <= 0:
		return
	var visual: Array[Dictionary] = []
	for line in _lines:
		for chunk in _wrap(line.text, inner_w):
			visual.append({"text": chunk, "color": line.color})
	if not is_booting():
		var prompt_line := PROMPT + _input + " "
		if _cursor_on:
			var at := PROMPT.length() + _caret
			prompt_line = prompt_line.left(at) + "█" + prompt_line.substr(at + 1)
		for chunk in _wrap(prompt_line, inner_w):
			visual.append({"text": chunk, "color": UiColors.BRIGHT})
	var first := maxi(0, visual.size() - inner_h)
	for i in range(first, visual.size()):
		put(2, 1 + i - first, visual[i].text, visual[i].color)


static func _wrap(text: String, width: int) -> PackedStringArray:
	var out := PackedStringArray()
	if text.is_empty():
		out.append("")
		return out
	var i := 0
	while i < text.length():
		out.append(text.substr(i, width))
		i += width
	return out
