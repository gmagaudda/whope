extends SceneTree
## Run: godot --headless --path . -s tests/test_cycle_state.gd


func _initialize() -> void:
	var failures := 0
	var m := CycleState.MISSIONS
	failures += _check(CycleState.run_cost(1.24e8, 8000, 32, 1024) <= m[0].budget, "mission 1's budget fits GPT-2 small over 8000 steps")
	failures += _check(CycleState.run_cost(3.5e8, 8000, 32, 1024) <= m[1].budget, "mission 2's fits its 350m minimum")
	failures += _check(CycleState.run_cost(1.24e8, 8000, 32, 1024) <= m[3].budget, "mission 4's is back to the start, still 8000 steps of 124m")
	failures += _check(CycleState.capability(NAN) == 0.0 and CycleState.capability(3.5) > CycleState.capability(4.5), "lower loss, more capable")
	var ids := m.map(func(x: Dictionary) -> String: return x.id)
	failures += _check(ids == ["weather", "grid", "batteries", "crops"], "four different missions")

	var good := {"val_loss": 4.3, "best_possible": 4.2, "epochs": 1.0, "steps": 8000, "params": 1.24e8,
			"dedup": 0.8, "anomalies_shown": 1, "anomalies_marked": 1}
	var c := CycleState.new(1)
	failures += _check(c.unlocked() == ["params", "data", "steps", "lr", "speed"], "the console starts small")
	var t0 := c.temperature
	var years0 := c.years_left()
	c.record_run(good)
	failures += _check(c.temperature > t0 and c.week == 6, "a run takes weeks, and it warms meanwhile")
	failures += _check(c.pending.goal_met, "within 6% of the best possible meets the goal")
	c.decide(true)
	failures += _check(c.mitigation > 0.0 and c.years_left() > years0 - 0.2, "releasing slows the clock")
	failures += _check(c.hidden_risk == 0 and c.incidents == 0, "a clean model ships clean")
	failures += _check(c.mission().id == "grid" and "warmup" in c.unlocked(), "next: the grid, and warmup on the console")

	var small := good.duplicate()
	c.record_run(small)
	failures += _check(not c.pending.goal_met, "the grid needs 350m: a small model misses the goal")
	var news := c.decide(true)
	failures += _check(c.incidents == 1 and " ".join(news).contains("evening news"), "releasing a model below the goal is a public mistake")

	failures += _check(c.needs_choice() and c.mission_data().is_empty(), "batteries: pick the data first")
	c.dataset = "archive"
	failures += _check(c.mission_data() == [1.0e10, 0.35], "the archive is big and full of copies")
	var dirty := good.duplicate()
	dirty.dedup = 0.35
	c.record_run(dirty)
	failures += _check(c.pending.memorised, "duplicated text is learned by heart even in one pass")
	var h0 := c.hidden_risk
	c.decide(true)
	failures += _check(c.hidden_risk == h0 + 1 and c.incidents == 2, "the archive ships what nobody looked at")

	failures += _check(c.mission().id == "crops" and c.mission_data()[0] == 5e7 and c.mission().anomalies == 3, "crops: small data, an uneasy heatmap")
	var w0 := c.week
	c.record_run(good)
	var w1 := c.week
	c.decide(false)
	failures += _check(c.week == w1 + CycleState.HOLD_WEEKS and w1 > w0, "holding back costs weeks")
	failures += _check(c.mission().id == "crops" and not c.act_over() and not c.can_retry(), "holding back trains the same mission again, once")
	c.record_run(good)
	var w2 := c.week
	c.decide(false)
	failures += _check(c.week == w2 and c.act_over() and c.can_retry(), "the second hold drops the job, without the wait")
	failures += _check(c.act_over() and c.released.size() == 3, "act 1 is four runs")

	var dead := good.duplicate()
	dead.val_loss = NAN
	var d := CycleState.new(3)
	d.record_run(dead)
	d.decide(true)
	failures += _check(d.released.is_empty(), "a dead run can't be released")

	# Data from the mixer: it replaces the mission's, and a poor fit misses the goal.
	var mx := CycleState.new(4)
	mx.mix = {"tokens": 3e9, "dedup": 0.9, "match": 60}
	failures += _check(mx.mission_data() == [3e9, 0.9], "the mixer's data replaces the mission's")
	mx.record_run(good)
	failures += _check(not mx.pending.goal_met and is_equal_approx(mx.pending.capability, CycleState.capability(good.val_loss) * 0.6), "data that teaches the wrong skills misses the goal")
	mx.decide(true)
	mx.run = 2
	failures += _check(not mx.needs_choice(), "a mix counts as run 3's data choice")
	var fit := CycleState.new(5)
	fit.mix = {"tokens": 3e9, "dedup": 0.9, "match": 90}
	fit.record_run(good)
	failures += _check(fit.pending.goal_met, "a mix that fits can meet the goal")

	# Hidden flaws: the estimate can't see them, the measured shape can.
	var lv := {"web": 10, "code": 0, "papers": 0, "books": 0, "chats": 0, "synthetic": 0}
	var raw := {"copies": false, "toxic": false}
	var est := DataMix.estimate(lv, raw)
	failures += _check(DataMix.truth(lv, raw, {"web": "skewed"})[0] < est[0] - 0.4, "a skewed source teaches its best skill far less")
	failures += _check(DataMix.truth(lv, raw, {"web": "toxic"})[4] < est[4] and DataMix.truth(lv, {"toxic": true}, {"web": "toxic"})[4] > est[4], "the toxic filter undoes a toxic source")
	failures += _check(DataMix.truth(lv, raw, {"web": "dupes"})[0] < est[0] and DataMix.truth(lv, {"copies": true}, {"web": "dupes"}) == est, "removing copies undoes a duplicated source")
	failures += _check(DataMix.quality(4.0, 4.0) == 1.0 and DataMix.quality(NAN, 4.0) == 0.0 and DataMix.quality(4.24, 4.0) < 0.9, "quality falls with val over the best possible")
	var ev := CycleState.new(6)
	failures += _check(ev.flaws.size() == DataMix.FLAWED, "each mission's sources hide flaws")
	ev.flaws = {"web": "skewed", "chats": "toxic"}
	ev.mix = {"tokens": 3e8, "dedup": 0.9, "match": 90, "levels": lv, "filters": raw}
	var perfect := good.duplicate()
	perfect.val_loss = perfect.best_possible
	ev.record_run(perfect)
	failures += _check(ev.pending.measured[0] < ev.pending.estimate[0] - 0.3 and ev.pending.match < 90 and ev.last_measured == ev.pending.measured, "the eval measures the flaw the mixer didn't show")
	ev.decide(false)
	failures += _check(ev.flaws == {"web": "skewed", "chats": "toxic"} and not ev.last_measured.is_empty(), "a retry keeps the flaws and shows last run's shape")
	ev.record_run(perfect)
	ev.decide(true)
	failures += _check(ev.flaws != {"web": "skewed", "chats": "toxic"} and ev.last_measured.is_empty(), "a new mission draws new flaws")

	print("test_cycle_state: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _check(ok: bool, what: String) -> int:
	if not ok:
		push_error("FAIL: " + what)
	return 0 if ok else 1
