extends SceneTree
## Every mission's request can be met on the mixer: some mix fits it (match at the goal) and
## still has the tokens the run needs, so the trade-off has a way out.

func _initialize() -> void:
	var failures := 0
	TrainingScreen.carried_cycle = CycleState.new(1)
	var m = load("res://scenes/mixer.tscn").instantiate()
	root.add_child(m)
	await process_frame
	var names: Array = m.faders.keys()
	for run in CycleState.RUNS:
		TrainingScreen.carried_cycle.run = run
		var best := 0
		var best_full := 0
		for code in int(pow(6, names.size())):
			var c := code
			for s: String in names:
				m.faders[s].level = (c % 6) * 2
				c /= 6
			var p: int = m.match_pct()
			best = maxi(best, p)
			if m.tokens() >= m.request().needed:
				best_full = maxi(best_full, p)
		failures += _check(best_full >= CycleState.MATCH_GOAL, "%s: a mix fits (%d%%) with enough tokens (best overall %d%%)" % [CycleState.MISSIONS[run].id, best_full, best])
	m.queue_free()
	print("test_mixer: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _check(ok: bool, what: String) -> int:
	if not ok:
		push_error("FAIL: " + what)
	else:
		print("  ok: " + what)
	return 0 if ok else 1
