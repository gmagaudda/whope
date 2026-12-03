class_name Activity
## Activity indicators: an animated 7×7 pixel icon plus a label with light sweeping across it.
## One icon per thing the lab is doing, never one generic spinner: each wait has its own cause.
## Style reference: @HeyAnantJ's agent-state animations (CONTEXT.md, references). Our own drawings.

const SIZE := 7
## Seconds for the light to cross the label once.
const SHIMMER_PERIOD := 1.6

## kind -> {color, fps, frames: Array[PackedStringArray]}. Each activity has its own colour,
## the one exception to the monochrome work interface (see "Colore" in CONTEXT.md).
static var ICONS := {
	"brainstorming": {"color": Color("#8b6cf0"), "fps": 5.0, "frames": _brainstorming()},
	"browsing": {"color": Color("#5aa9f0"), "fps": 6.0, "frames": _browsing()},
	"calling_tool": {"color": Color("#f07cc0"), "fps": 6.0, "frames": _calling_tool()},
	"compacting": {"color": Color("#f2c86b"), "fps": 5.0, "frames": _compacting()},
	"tokenizing": {"color": Color("#f2a65a"), "fps": 4.0, "frames": _tokenizing()},
	"training": {"color": Color("#4fd1b5"), "fps": 8.0, "frames": _training()},
	"evaluating": {"color": Color("#b9a4f7"), "fps": 5.0, "frames": _evaluating()},
	"downloading": {"color": Color("#5ad1e6"), "fps": 8.0, "frames": _downloading()},
	"saving": {"color": Color("#8bd17c"), "fps": 7.0, "frames": _saving()},
	# Ordinary failure: soft salmon. Critical failures the player caused use UiColors.ALARM.
	"failed": {"color": Color("#ef8a80"), "fps": 1.0, "frames": [PackedStringArray([
		"#.....#",
		".#...#.",
		"..#.#..",
		"...#...",
		"..#.#..",
		".#...#.",
		"#.....#",
	])]},
}


## Icon at (x, y), label two cells to the right. Time is in seconds since anything.
## A failed activity stops moving: the icon freezes and the light leaves the label.
## The icon uses its own colour unless one is given (e.g. UiColors.ALARM in the alarm register).
static func draw(grid: AsciiGrid, x: int, y: int, kind: String, label: String, time: float,
		color := Color.TRANSPARENT) -> void:
	var icon: Dictionary = ICONS[kind]
	var frames: Array = icon.frames
	grid.sprite(x, y, frames[int(time * icon.fps) % frames.size()],
			icon.color if color == Color.TRANSPARENT else color)
	if kind == "failed":
		grid.put(x + 3, y, label, UiColors.BRIGHT)
	else:
		grid.shimmer(x + 3, y, label + "..", time / SHIMMER_PERIOD)


static func _blank() -> Array:
	var rows := []
	for r in SIZE:
		rows.append(".".repeat(SIZE))
	return rows


static func _plot(rows: Array, x: int, y: int) -> void:
	rows[y] = rows[y].left(x) + "#" + rows[y].substr(x + 1)


## A solid bar breaks into smaller and smaller tokens, then joins again.
static func _tokenizing() -> Array:
	var out := []
	for row in ["#######", "###.###", "#.##.##", "#.#.#.#", "#.##.##", "###.###"]:
		var rows := _blank()
		for y in [2, 3, 4]:
			rows[y] = row
		out.append(PackedStringArray(rows))
	return out


## A falling loss curve, drawn left to right, held, then wiped.
static func _training() -> Array:
	var heights := [0, 2, 3, 4, 4, 5, 5]
	var out := []
	for shown in range(1, SIZE + 3):
		var rows := _blank()
		for c in mini(shown, SIZE):
			_plot(rows, c, 1 + heights[c])
		out.append(PackedStringArray(rows))
	return out


## Three bars trading places, like scores being compared.
static func _evaluating() -> Array:
	var out := []
	for h in [[3, 5, 2], [4, 3, 5], [2, 6, 4], [5, 4, 3]]:
		var rows := _blank()
		for i in 3:
			for y in range(SIZE - h[i], SIZE):
				_plot(rows, 1 + i * 2, y)
		out.append(PackedStringArray(rows))
	return out


## A pixel drops into a tray; the tray fills, then empties and starts over.
static func _downloading() -> Array:
	var out := []
	for fill in 3:
		for drop in 5:
			var rows := _blank()
			rows[6] = "#######"
			rows[5] = "#.....#"
			for f in fill:
				_plot(rows, 3 - f, 5)
				_plot(rows, 3 + f, 5)
			_plot(rows, 3, drop)
			out.append(PackedStringArray(rows))
	return out


## A box fills from the bottom up, holds full, then empties.
static func _saving() -> Array:
	var out := []
	for level in [0, 1, 2, 3, 4, 5, 5, 5, 0]:
		var rows := ["#######", "#.....#", "#.....#", "#.....#", "#.....#", "#.....#", "#######"]
		for y in range(6 - level, 6):
			rows[y] = "#######"
		out.append(PackedStringArray(rows))
	return out


## Ideas popping up: sparks appear around a centre and fade, in a fixed pseudo-random order.
static func _brainstorming() -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var out := []
	for f in 8:
		var rows := _blank()
		_plot(rows, 3, 3)
		for i in 3:
			_plot(rows, rng.randi_range(0, SIZE - 1), rng.randi_range(0, SIZE - 1))
		out.append(PackedStringArray(rows))
	return out


## A globe turning: a ring with a meridian sweeping across it.
static func _browsing() -> Array:
	var ring := ["..###..", ".#...#.", "#.....#", "#######", "#.....#", ".#...#.", "..###.."]
	var out := []
	for mx in [1, 2, 3, 4, 5]:
		var rows := ring.duplicate()
		for y in range(1, SIZE - 1):
			_plot(rows, mx, y)
		out.append(PackedStringArray(rows))
	return out


## A request leaves one bracket, reaches the tool, and the answer comes back.
static func _calling_tool() -> Array:
	var out := []
	for dx in [2, 3, 4, 4, 3, 2]:
		var rows := ["##...##", "#.....#", "#.....#", "#.....#", "#.....#", "#.....#", "##...##"]
		_plot(rows, dx, 3)
		out.append(PackedStringArray(rows))
	return out


## Lines of context squeezed together into fewer, then reset.
static func _compacting() -> Array:
	var out := []
	for lines in [[0, 2, 4, 6], [1, 3, 5], [2, 4], [3], [3]]:
		var rows := _blank()
		for y in lines:
			rows[y] = "#######"
		out.append(PackedStringArray(rows))
	return out
