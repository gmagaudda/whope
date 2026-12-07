class_name MindHeatmap
extends RefCounted
## The heatmap's rules for one run (CONTEXT.md, "Regole della heatmap"): the training knobs
## drive a LifeGrid, learning leaves stable patterns behind, duplicated data leaves blinkers
## that never go away, and once per run an anomaly: a glider born where there is no data,
## crossing the grid for a few seconds with no visible rule to explain it.

## Ticks between learning patterns, at most; one appears each time the loss drops this much.
const PATTERN_EVERY_LOSS := 0.25
## The right fifth of the grid has no training data in it: nothing should start there.
const NO_DATA_FROM := 0.8
## The glider lives this many ticks (about 6 s at 1x), then is left to the Life rules.
const GLIDER_TICKS := 40
## The anomaly shows up somewhere in this share of the planned run.
const ANOMALY_WINDOW := Vector2(0.3, 0.7)
## Seconds after the glider fades during which a mark still counts.
const MARK_GRACE := 2.0

const STILL_LIFES := [
	["##", "##"],  # block
	[".##.", "#..#", ".##."],  # beehive
	["##.", "#.#", ".#."],  # boat
]
const BLINKER := ["###"]
## A glider heading down and to the left, its four phases.
const GLIDER := [
	[".#.", "#..", "###"],
	["#.#", "##.", ".#."],
	["#..", "#.#", "##."],
	["..#", "##.", ".##"],
]

var life: LifeGrid
## Steps of the planned run at which anomalies start (one per run, more when uneasy).
var anomaly_steps: Array[int] = []
var anomaly_step: int:
	get:
		return anomaly_steps[0]
## Anomalies that appeared, and how many the player marked while they were there.
var shown := 0
var noticed := 0

var _rng := RandomNumberGenerator.new()
var _last_pattern_loss := INF
var _blink_spots: Array[Vector2i] = []
var _ticks := 0
var _glider_age := -1
var _glider_pos := Vector2i.ZERO
var _glider_ended_at := -INF
var _marked_this_one := false


func _init(w: int, h: int, seed_value: int, planned_steps: int, anomalies := 1) -> void:
	life = LifeGrid.new(w, h, seed_value)
	_rng.seed = seed_value
	life.randomize_cells(0.15)
	# Spread over the window, one per equal slice of it, so they never overlap.
	for i in anomalies:
		var a := lerpf(ANOMALY_WINDOW.x, ANOMALY_WINDOW.y, float(i) / anomalies)
		var b := lerpf(ANOMALY_WINDOW.x, ANOMALY_WINDOW.y, float(i + 1) / anomalies)
		anomaly_steps.append(roundi(planned_steps * _rng.randf_range(a, lerpf(a, b, 0.6))))
	for i in 3:
		_blink_spots.append(Vector2i(_rng.randi_range(2, int(w * NO_DATA_FROM) - 4), _rng.randi_range(2, h - 3)))


## One tick of the heatmap, reading the run as it is now. now: seconds, for the mark window.
func tick(sim: TrainingSim, now: float) -> void:
	_ticks += 1
	if sim.broken:
		life.cells.fill(0)
		return
	var r := sim.lr_ratio()
	life.birth_rate = 0.25 if sim.diverging else 0.005 * r * r
	life.death_rate = 0.003 * sim.config.weight_decay / 0.1
	life.hidden_rate = sim.config.dropout
	life.max_change = 0.03 if sim.config.clipping else 1.0
	life.step()

	# Capabilities settling: a still life wherever the model just got better.
	if sim.train_loss < _last_pattern_loss - PATTERN_EVERY_LOSS:
		_last_pattern_loss = sim.train_loss
		var p: Array = STILL_LIFES[_rng.randi_range(0, STILL_LIFES.size() - 1)]
		life.stamp(p, _rng.randi_range(0, int(life.width * NO_DATA_FROM) - 4), _rng.randi_range(0, life.height - 4))
	# Poor dedup: the same blinkers, reseeded in the same spots, never go away.
	var every := 10 + roundi(60.0 * sim.config.dedup)
	if sim.config.dedup < 0.6 and _ticks % every == 0:
		for spot in _blink_spots:
			life.stamp(BLINKER, spot.x, spot.y)

	if _glider_age < 0 and shown < anomaly_steps.size() and sim.step >= anomaly_steps[shown]:
		_glider_age = 0
		_glider_pos = Vector2i(life.width - 4, 1)
		shown += 1
		_marked_this_one = false
		sim.log_event("anomaly_shown", {"kind": "glider"})
	if _glider_age >= 0:
		# Drawn over the grid each tick, so the noise can't break it up: it just keeps going.
		if _glider_age > 0 and _glider_age % 4 == 0:
			life.stamp(["...", "...", "..."], _glider_pos.x, _glider_pos.y)  # no trail
			_glider_pos += Vector2i(-1, 1)
		life.stamp(GLIDER[_glider_age % 4], _glider_pos.x, _glider_pos.y)
		_glider_age += 1
		if _glider_age >= GLIDER_TICKS:
			_glider_age = -1
			_glider_ended_at = now


## Whether an anomaly is on the heatmap now (or faded only a moment ago).
func anomaly_visible(now: float) -> bool:
	return _glider_age >= 0 or now - _glider_ended_at < MARK_GRACE


## The player marked something. True when it was a real anomaly, first mark only.
func mark(now: float) -> bool:
	if anomaly_visible(now) and not _marked_this_one:
		_marked_this_one = true
		noticed += 1
		return true
	return false
