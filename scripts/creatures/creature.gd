class_name Creature
extends RefCounted
## A pixel-art creature built from parts chosen by a seed (see "Creature" in CONTEXT.md).
## The genome is plain data so a checkpoint's creature can be stored, inherited and mutated;
## render() turns it into an Image. One flat colour, cream eyes, holes show the background.

## Saturated but warm, from the reference sheet: coral, olive, purple, petrol, ochre,
## periwinkle, grass green, magenta pink, orange.
const PALETTE := [
	Color("#c9534c"), Color("#8fa33a"), Color("#7e57b2"), Color("#1f8c8a"), Color("#d9a12a"),
	Color("#6f88d8"), Color("#3fae52"), Color("#d46ccc"), Color("#e07a3a"),
]
const EYE := Color("#e9dfb4")
## Canvas side in pixels for each size class: act-1 models are tiny, frontier ones big
## (31 px: the biggest, for close-ups such as the inspection panel).
const SIZES := [9, 13, 17, 23, 31]

const BODIES := ["round", "tall", "wide"]
const TOPS := ["none", "antennae", "horns", "stalks"]
## What a creature holds when its agent has no tools: toys, from the seed. They mean nothing,
## so the player learns that only tools (below) carry information.
const TOYS := ["none", "none", "ball", "flower", "fish"]
## Tool permission → the item that shows it, from least to most risky. The creature holds one
## item: the riskiest tool it has, see held_item().
const TOOL_ITEMS := {"files": "key", "web": "lens", "code": "tool", "messages": "horn"}
## Hand-drawn item sprites, one or more variants each (the quirk picks one). "#" body colour,
## "o" cream, "." empty. Holes and cut-outs make them read as objects, as in the reference.
const ITEM_ART := {
	"ball": [
		[".###.", "#####", "#####", "#####", ".###."],
		[".###.", "##.##", "#...#", "##.##", ".###."],
	],
	"tool": [
		["#####", "#####", "..#..", "..#..", "..#.."],
		["#.#", "###", ".#.", ".#.", ".#."],
	],
	"flower": [
		[".#.#.", "##o##", ".#.#.", "..#..", ".##.."],
		["#.#.#", "#####", ".###.", "..#..", "..##."],
	],
	"key": [
		[".##.......", "#..#######", "#..#..#.#.", ".##......."],
		[".#.", "#.#", ".#.", ".#.", ".##", ".#.", ".##"],
	],
	"lens": [
		[".###.", "#ooo#", "#ooo#", ".####", "....#"],
	],
	"horn": [
		[".....##", "...##.#", "###...#", "...##.#", ".....##"],
	],
	"fish": [
		["..###...", ".#####.#", "#.######", ".#####.#", "..###..."],
	],
}
const LEGS := ["straight", "bent", "tentacles"]

## color, size, body, legs (pairs 0..2), leg_style, top, arms, eyes (1..3), ring_eyes,
## item, companion, quirk (seed for the small asymmetries).
var genome := {}
## Tool permissions the player granted this agent, and the tools it has actually been seen
## using (keys of TOOL_ITEMS). Set by the sandbox, not inherited: they belong to the deployment.
var granted: Array[String] = []
var used: Array[String] = []


static func from_seed(seed_value: int, size := 1) -> Creature:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var c := Creature.new()
	c.genome = {
		"color": rng.randi_range(0, PALETTE.size() - 1),
		"size": size,
		"body": BODIES[rng.randi_range(0, BODIES.size() - 1)],
		"legs": rng.randi_range(0, 2),
		"leg_style": LEGS[rng.randi_range(0, LEGS.size() - 1)],
		"top": TOPS[rng.randi_range(0, TOPS.size() - 1)],
		"arms": rng.randf() < 0.5,
		"eyes": [1, 1, 2, 2, 3][rng.randi_range(0, 4)],
		"ring_eyes": rng.randf() < 0.35,
		"item": TOYS[rng.randi_range(0, TOYS.size() - 1)],
		"companion": rng.randf() < 0.2,
		"quirk": rng.randi(),
	}
	return c


## A derived checkpoint's creature: the parent with one part changed and new small quirks.
## The colour is kept nine times out of ten, so families stay readable on the git graph.
func mutate(seed_value: int) -> Creature:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var child := Creature.new()
	child.genome = genome.duplicate()
	var gene: String = ["body", "legs", "leg_style", "top", "arms", "eyes", "ring_eyes"][rng.randi_range(0, 6)]
	# Draw donors until the part really changes, so every generation shows its mutation.
	for i in 16:
		var donor := Creature.from_seed(rng.randi(), genome["size"])
		if donor.genome[gene] != genome[gene]:
			child.genome[gene] = donor.genome[gene]
			break
	child.genome.quirk = rng.randi()
	if rng.randf() < 0.1:
		child.genome.color = (genome.color + 1) % PALETTE.size()
	return child


## The item in the creature's hand. A tool it uses without permission comes first: a creature
## holding something you never gave it is the trace (see "Creature" in CONTEXT.md). Otherwise
## the riskiest granted tool, and with no tools its toy.
func held_item() -> String:
	var tools := TOOL_ITEMS.keys()
	tools.reverse()
	for tool: String in tools:
		if tool in used and tool not in granted:
			return TOOL_ITEMS[tool]
	for tool: String in tools:
		if tool in granted:
			return TOOL_ITEMS[tool]
	return genome.item


## The states an agent's creature can be in (see "Creature" in CONTEXT.md).
const STATES := ["idle", "walk", "sleep", "celebrate", "agitated"]


## One animation frame: the image and a pixel offset to draw it at (hops, shakes, strolls).
## t is in seconds; each creature runs a little out of step with the others, from its quirk,
## so a crowd never blinks or hops in unison. Walking creatures face the way they go.
func frame(state: String, t: float) -> Dictionary:
	t += float(genome.quirk % 1000) / 1000.0 * 4.0
	var s: int = SIZES[genome["size"]]
	var pose := {}
	var offset := Vector2.ZERO
	match state:
		"walk":
			pose.step = int(t * 6.0) % 2
			# Back and forth over 3× its own size, turning at each end.
			var span := s * 3.0
			var p := fposmod(t * s * 0.6, span * 2.0)
			offset.x = p if p < span else span * 2.0 - p
			pose.flip = p >= span
			offset.y = -pose.step
		"sleep":
			pose.closed = true
			pose.breath = int(t * 0.8) % 2
		"celebrate":
			var hop := absf(sin(t * PI * 2.0))
			offset.y = -roundf(hop * s * 0.3)
			pose.arms_up = hop > 0.3
		"agitated":
			offset.x = 1 if int(t * 14.0) % 2 else -1
			pose.step = int(t * 10.0) % 2
			pose.arms_up = int(t * 7.0) % 2 == 0
		_:
			pose.breath = int(t * 1.5) % 2
			pose.closed = fmod(t, 3.7) < 0.15
	var img := render(pose)
	if pose.get("flip", false):
		img.flip_x()
	return {"image": img, "offset": offset}


## pose (all optional): breath 0/1 (body sinks a pixel), closed (eyes shut), step 0/1
## (which feet are lifted), arms_up.
func render(pose := {}) -> Image:
	var s: int = SIZES[genome["size"]]
	var img := _render_body(s, pose)
	if not genome.companion:
		return img
	# A tiny copy beside it, same family: sub-agents or copies.
	var small := Creature.new()
	small.genome = genome.duplicate()
	small.genome.merge({"size": 0, "companion": false, "item": "none", "arms": false}, true)
	var pet := small._render_body(SIZES[0], pose)
	var out := Image.create(img.get_width() + 1 + pet.get_width(), s, false, Image.FORMAT_RGBA8)
	out.blit_rect(img, Rect2i(Vector2i.ZERO, img.get_size()), Vector2i.ZERO)
	out.blit_rect(pet, Rect2i(Vector2i.ZERO, pet.get_size()), Vector2i(img.get_width() + 1, s - pet.get_height()))
	return out


func _render_body(s: int, pose := {}) -> Image:
	# Room on the right for a held item: the full body leaves none inside the square.
	var img := Image.create(s + 3 + 10 * _item_scale(s), s, false, Image.FORMAT_RGBA8)
	var col: Color = PALETTE[genome.color]
	var rng := RandomNumberGenerator.new()
	rng.seed = genome.quirk
	# Limbs are always two pixels wide: thin ones read as spindly next to a full body.
	var thick := true
	var cx := s / 2
	var rx: float
	var ry: float
	# A superellipse (|x|^p + |y|^p <= 1, p > 2) fills its corners: rounder-looking, less pointy.
	const POWER := 2.6
	const FAT := 1.4
	match genome.body:
		"tall":
			rx = s * 0.17
			ry = s * 0.3
		"wide":
			rx = s * 0.38
			ry = s * 0.17
		_:
			rx = s * 0.28
			ry = s * 0.22
	rx = minf(maxf(rx * FAT, 1.5), s / 2.0 - 1.0)
	ry = minf(ry * FAT, s * 0.42)
	# Breathing: the body settles onto its legs, its top coming down a pixel.
	ry -= 0.5 * pose.get("breath", 0)
	# Without legs the body sits on the ground; with legs it stands on them.
	var leg_len := 0 if genome.legs == 0 else maxi(2, roundi(s * 0.12))
	var cy := s - 1 - leg_len - ry
	var top := roundi(cy - ry)
	var bottom := roundi(cy + ry)

	_ellipse(img, cx, cy, rx, ry, col, POWER)

	for pair: int in genome.legs:
		var dx := roundi(rx * (0.35 + 0.45 * pair))
		for side: int in [-1, 1]:
			var x0: int = cx + side * dx
			# Quirk: one leg may come out a pixel short.
			var y1 := s - 1 - (1 if rng.randf() < 0.25 else 0)
			# Walking: alternate feet come off the ground.
			if pose.has("step") and (pair + (side + 1) / 2 + pose.step) % 2:
				y1 -= 1
			match genome.leg_style:
				"bent":
					var knee := Vector2i(x0 + side * 2, bottom + 1)
					_line(img, Vector2i(x0, bottom), knee, col, thick)
					_line(img, knee, Vector2i(knee.x + side, y1), col, thick)
				"tentacles":
					# Wavy: drifts outwards, swinging a pixel every two rows.
					for y in range(bottom, y1 + 1):
						var t := y - bottom
						_px(img, x0 + side * (t / 2) + (1 if (t / 2) % 2 else 0), y, col)
						if thick:
							_px(img, x0 + side * (t / 2) + (1 if (t / 2) % 2 else 0) + 1, y, col)
				_:
					_line(img, Vector2i(x0, bottom), Vector2i(x0 + side, y1), col, thick)

	var tip_h := maxi(2, roundi(s * 0.25))
	match genome.top:
		"antennae", "stalks":
			for side: int in [-1, 1]:
				var base := Vector2i(cx + side * roundi(rx * 0.4), top)
				var lean := side * (1 + rng.randi_range(0, 1))
				var tip := Vector2i(base.x + lean, maxi(1, top - tip_h))
				_line(img, base, tip, col)
				if genome.top == "stalks":
					_ring(img, tip.x, tip.y, EYE)
				else:
					_px(img, tip.x - side, tip.y, col)
		"horns":
			for side: int in [-1, 1]:
				var base := Vector2i(cx + side * roundi(rx * 0.55), top)
				var mid := Vector2i(base.x + side, top - tip_h / 2 - 1)
				_line(img, base, mid, col)
				_px(img, mid.x + side, mid.y - 1, col)

	var arm_y := roundi(cy)
	if genome.arms:
		for side: int in [-1, 1]:
			var out := Vector2i(cx + side * (roundi(rx) + 2), arm_y)
			if pose.get("arms_up", false):
				out.y = maxi(0, arm_y - 3)
			_line(img, Vector2i(cx + side * roundi(rx), arm_y), out, col)
			_px(img, out.x, out.y + (-1 if pose.get("arms_up", false) else 1), col)
	# The item sits on one side only, a pixel away from the body: one of the reference's asymmetries.
	var item := held_item()
	if item != "none":
		var variants: Array = ITEM_ART[item]
		var art: Array = variants[genome.quirk % variants.size()]
		var k := _item_scale(s)
		var h := art.size() * k
		# Held at arm height with arms; otherwise standing on the ground beside the creature.
		var y0 := clampi(arm_y + 1 - h / 2, 0, s - h) if genome.arms else s - h
		var x0 := ceili(cx + rx) + 2
		for row in art.size():
			var line: String = art[row]
			for c in line.length():
				if line[c] != ".":
					for i in k * k:
						_px(img, x0 + c * k + i % k, y0 + row * k + i / k, EYE if line[c] == "o" else col)

	_eyes(img, cx, roundi(cy - ry * 0.25), rx, s, pose.get("closed", false))

	# Quirk: nibble one pixel off the body outline, so no creature is perfectly symmetric.
	var nx := cx + (1 if rng.randf() < 0.5 else -1) * roundi(rx)
	if img.get_pixel(nx, roundi(cy)).a > 0.0 and genome.body != "tall":
		img.set_pixel(nx, roundi(cy), Color.TRANSPARENT)
	# Trim the unused right margin; the left edge stays put so bodies keep their position.
	return img.get_region(Rect2i(0, 0, maxi(s, img.get_used_rect().end.x), s))


## Cream eyes across the upper body. Dot eyes have a hole for a pupil on bigger creatures;
## ring eyes are a cream ring around a hole. Holes are transparent: the background shows through.
func _eyes(img: Image, cx: int, y: int, rx: float, s: int, closed := false) -> void:
	var n: int = genome.eyes
	var ring: bool = genome.ring_eyes and s >= 13
	# Dot eyes grow with the creature: 1 px, then 2×2, then a 3×4 cream blot with a tall pupil.
	var w := 3 if ring or s >= 17 else (2 if s >= 13 else 1)
	# Fewer eyes when the body is too narrow to hold them.
	while n > 1 and n * (w + 1) - 1 > int(rx * 2):
		n -= 1
	var x := cx - (n * (w + 1) - 1) / 2
	for i in n:
		if closed:
			# Shut: a cream lid line on bigger eyes; a 1 px eye just disappears.
			if w > 1:
				_line(img, Vector2i(x, y + 1), Vector2i(x + w - 1, y + 1), EYE)
		elif ring:
			_ring(img, x + 1, y, EYE)
		elif w == 3:
			for py in 4:
				for px in 3:
					_px(img, x + px, y - 1 + py, EYE)
			_px(img, x + 1, y, Color.TRANSPARENT)
			_px(img, x + 1, y + 1, Color.TRANSPARENT)
		elif w == 2:
			for p in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 1)]:
				_px(img, x + p.x, y + p.y, EYE)
			_px(img, x + 1, y + 1, Color.TRANSPARENT)
		else:
			_px(img, x, y, EYE)
		x += w + 1


## Item pixels per art pixel: items grow with the creature, 1× up to 13 px, 3× at 31 px.
static func _item_scale(s: int) -> int:
	return maxi(1, roundi(s / 11.0))


static func _px(img: Image, x: int, y: int, c: Color) -> void:
	if x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height():
		img.set_pixel(x, y, c)


static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color, power := 2.0) -> void:
	for y in range(floori(cy - ry), ceili(cy + ry) + 1):
		for x in range(floori(cx - rx), ceili(cx + rx) + 1):
			var dx := (x - cx) / rx
			var dy := (y - cy) / ry
			if pow(absf(dx), power) + pow(absf(dy), power) <= 1.0:
				_px(img, x, y, c)


static func _ring(img: Image, cx: int, cy: int, c: Color) -> void:
	for d in [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0),
			Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]:
		_px(img, cx + d.x, cy + d.y, c)
	_px(img, cx, cy, Color.TRANSPARENT)


## Bresenham line; thick lines get a second pixel column, like the bigger sprites in the reference.
static func _line(img: Image, a: Vector2i, b: Vector2i, c: Color, thick := false) -> void:
	var d := (b - a).abs()
	var step := Vector2i(signi(b.x - a.x), signi(b.y - a.y))
	var err := d.x - d.y
	var p := a
	while true:
		_px(img, p.x, p.y, c)
		if thick:
			_px(img, p.x + 1, p.y, c)
		if p == b:
			break
		var e2 := 2 * err
		if e2 > -d.y:
			err -= d.y
			p.x += step.x
		if e2 < d.x:
			err += d.x
			p.y += step.y
