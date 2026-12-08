class_name DataMix
extends RefCounted
## The data mixer's model (GIOCATA.md), no graphics: what each source teaches, how much of
## it there is, and the flaws a source can hide. The mixer shows an estimate; the eval
## after training measures what the model really learned, flaws included.
## A mix is levels per source (0..10) and filters {copies, toxic}.

const SKILLS := ["language", "math", "code", "facts", "safety", "reasoning"]
## What each source teaches: language, math, code, facts, safety, reasoning (0..1).
const TEACH := {
	"web": [0.9, 0.2, 0.2, 0.6, 0.2, 0.3],
	"code": [0.2, 0.5, 1.0, 0.2, 0.4, 0.7],
	"papers": [0.4, 0.8, 0.3, 0.9, 0.5, 0.7],
	"books": [0.9, 0.2, 0.0, 0.6, 0.6, 0.5],
	"chats": [0.8, 0.1, 0.1, 0.3, 0.7, 0.3],
	"synthetic": [0.5, 0.6, 0.5, 0.3, 0.6, 0.5],
}
## Tokens each source has at full fader. The best sources are the scarcest: a mix of only
## those is read too many times and learned by heart.
const SUPPLY := {"web": 5e8, "code": 1e8, "papers": 3e7, "books": 5e7, "chats": 1e8, "synthetic": 2e8}
const MAX_LEVEL := 10
## Hidden flaws, from real causes. Each mission, FLAWED sources get one, unseen on the mixer:
##   skewed: lopsided (one topic, one register): it teaches its best skill far less
##   toxic: rude and hateful text: it drags safety down, unless the toxic filter is on
##   dupes: the same pages over and over: it teaches less of everything, unless copies go
const FLAW_KINDS := ["skewed", "toxic", "dupes"]
const FLAWED := 2
## Measuring is never exact: each eval score wobbles this much.
const EVAL_NOISE := 0.03


static func total(levels: Dictionary) -> float:
	var t := 0.0
	for s: String in levels:
		t += levels[s]
	return t


## The shape of skills the mixer estimates: the level-weighted average of what each source
## teaches, flaws unseen.
static func estimate(levels: Dictionary, filters: Dictionary) -> Array:
	return _shape(levels, filters, {})


## The shape the model really learns from this mix, flaws included.
static func truth(levels: Dictionary, filters: Dictionary, flaws: Dictionary) -> Array:
	return _shape(levels, filters, flaws)


static func _shape(levels: Dictionary, filters: Dictionary, flaws: Dictionary) -> Array:
	var out := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	var t := total(levels)
	if t <= 0.0:
		return out
	for s: String in levels:
		var w: float = levels[s] / t
		var teach: Array = TEACH[s].duplicate()
		match flaws.get(s, ""):
			"skewed":
				var best := teach.find(teach.max())
				teach[best] *= 0.4
			"toxic":
				if not filters.get("toxic", false):
					teach[4] = maxf(0.0, teach[4] - 0.5)
			"dupes":
				if not filters.get("copies", false):
					for k in 6:
						teach[k] *= 0.6
		for k in 6:
			out[k] += w * teach[k]
	if filters.get("toxic", false):
		out[4] = minf(1.0, out[4] + 0.1)
	return out


## How close a shape is to the one asked for, 0..100.
static func match_pct(shape: Array, want: Array) -> int:
	var diff := 0.0
	for k in 6:
		diff += absf(shape[k] - want[k])
	return clampi(roundi(100.0 * (1.0 - diff / 6.0 * 3.0)), 0, 100)


static func tokens(levels: Dictionary, filters: Dictionary) -> float:
	var t := 0.0
	for s: String in levels:
		t += SUPPLY[s] * levels[s] / MAX_LEVEL
	return t * (0.8 if filters.get("copies", false) else 1.0) * (0.9 if filters.get("toxic", false) else 1.0)


## FLAWED distinct sources, each with a random flaw.
static func draw_flaws(rng: RandomNumberGenerator) -> Dictionary:
	var sources := TEACH.keys()
	var out := {}
	while out.size() < FLAWED:
		var s: String = sources[rng.randi_range(0, sources.size() - 1)]
		if not out.has(s):
			out[s] = FLAW_KINDS[rng.randi_range(0, FLAW_KINDS.size() - 1)]
	return out


## What the eval battery measures: the true shape, shrunk by how well the run trained
## (quality 0..1), with noise.
static func measure(levels: Dictionary, filters: Dictionary, flaws: Dictionary, quality: float,
		rng: RandomNumberGenerator) -> Array:
	var out := truth(levels, filters, flaws)
	for k in 6:
		out[k] = clampf(out[k] * quality + rng.randf_range(-EVAL_NOISE, EVAL_NOISE), 0.0, 1.0)
	return out


## How well a run trained, 0..1, from its val loss against the best possible: 1 at the best,
## losing two points per point over it; a dead run is 0.
static func quality(val_loss: float, best_possible: float) -> float:
	if is_nan(val_loss):
		return 0.0
	return clampf(1.0 - 2.0 * (val_loss / best_possible - 1.0), 0.3, 1.0)
