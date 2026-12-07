extends SceneTree
## Run: godot --headless --path . -s tests/test_training_screen.gd


func _initialize() -> void:
	var t := TrainingScreen.new()
	t.save_playtests = false
	t.size = Vector2(1280, 720)
	root.add_child(t)
	await process_frame
	var failures := 0

	t.run_command("params 350m")
	failures += _check(is_equal_approx(t._setup.params, 3.5e8), "params takes m/b suffixes")
	t.run_command("lr 2e-3")
	failures += _check(is_equal_approx(t._setup.lr, 2e-3), "lr set during setup")
	t.run_command("eval")
	failures += _check(_said(t, "no run going"), "eval needs a run")
	t.run_command("dropout 1.5")
	failures += _check(_said(t, "below 1"), "dropout must stay below 1")
	t.run_command("steps 2000")
	t.run_command("warmup 1000")  # a 350m model diverges in its first steps without it
	t.run_command("start")
	failures += _check(t.phase == TrainingScreen.Phase.RUNNING, "start runs")
	t.run_command("params 1b")
	failures += _check(_said(t, "fixed once the run starts"), "size is fixed once running")

	t.advance(10.0)
	failures += _check(t.sim.step == 400, "40 steps a second (%d)" % t.sim.step)
	failures += _check(t._eval_hist.size() == 1 and t._sample != "", "auto eval every 250 steps shows a sample")
	t.run_command("speed 4")
	t.advance(1.0)
	failures += _check(t.sim.step == 560, "speed multiplies the pace (%d)" % t.sim.step)
	t.run_command("pause")
	t.advance(5.0)
	failures += _check(t.sim.step == 560, "pause stops the run")
	t.run_command("resume")

	t.run_command("lr 0.02")
	t.advance(3.0)
	failures += _check(t.sim.broken, "a wild lr kills the run")
	failures += _check(_said(t, "NaN"), "the player is told")
	t.run_command("ckpt")
	failures += _check(_said(t, "checkpoints: 0"), "the start is a checkpoint")
	t.run_command("rollback 0")
	t.run_command("lr 1.4e-3")
	failures += _check(not t.sim.broken and t.sim.step == 0, "rollback revives the run")

	t.run_command("speed 8")
	t.advance(10.0)
	failures += _check(t.phase == TrainingScreen.Phase.ENDED, "the run ends at the planned step")
	failures += _check(_said(t, "score"), "and shows a score")
	t.run_command("again")
	failures += _check(t.phase == TrainingScreen.Phase.SETUP and is_equal_approx(t._setup.params, 1.24e8), "again keeps the setup, within the mission's model sizes")

	var off_start := true
	for i in 50:
		var r := TrainingScreen.starting_lr(1e8) / TrainingSim.optimal_lr(1e8)
		off_start = off_start and (r < 0.7 or r > 1.5) and r < TrainingSim.DIVERGE_R
	failures += _check(off_start, "runs start at a clearly wrong lr, never a diverging one")
	failures += _check(not _said(t, "×"), "the optimum is never shown")
	var quitter := TrainingScreen.new()
	quitter.size = Vector2(1280, 720)
	root.add_child(quitter)
	await process_frame
	quitter.run_command("start")
	quitter.advance(5.0)
	quitter.run_command("pause")
	quitter.advance(40.0)
	quitter.run_command("resume")
	quitter.advance(35.0)
	quitter.run_command("stop")
	var record = JSON.parse_string(FileAccess.get_file_as_string(quitter.last_playtest_path))
	failures += _check(record is Dictionary and record.commands.size() == 3 and record.stopped_at > 0,
			"the run is saved for the playtest (%s)" % quitter.last_playtest_path)
	failures += _check(quitter.idle_stretches() == 1, "a paused stretch isn't boredom, an idle one is (%d)" % quitter.idle_stretches())
	DirAccess.remove_absolute(quitter.last_playtest_path)
	failures += _check(quitter.score().base == 0, "stopping early scores nothing (%d)" % quitter.score().base)
	failures += _check(TrainingScreen._fmt(2.5e9) == "2.5b" and TrainingScreen._fmt(0.1) == "0.1", "numbers read short")
	failures += _check(TrainingScreen._sci(0.00284) == "2.8e-3", "small numbers in e-notation")
	failures += _check(is_nan(TrainingScreen._num("abc")), "not a number is rejected")

	# The guided first run, played by a newcomer who types exactly what the guide says.
	var scores := []
	for run in 6:
		seed(run + 1)
		TrainingScreen.guide_done = false
		var g := TrainingScreen.new()
		g.save_playtests = false
		g.size = Vector2(1280, 720)
		root.add_child(g)
		await process_frame
		var stages := {}
		var last_typed := ""
		for i in 4000:
			if g.phase == TrainingScreen.Phase.ENDED:
				break
			stages[g.guide.stage if g.guide else "-"] = true
			var broken := g.sim != null and g.sim.broken
			var cmd := g.guide.suggestion(broken, g._time) if g.guide else ""
			# Read first, then type: like a person, and only once per line.
			if cmd != "" and g.guide.current_text(broken) + cmd != last_typed:
				last_typed = g.guide.current_text(broken) + cmd
				g.run_command(cmd)
			g.advance(0.25)
		scores.append(g.score().total)
		failures += _check(g.phase == TrainingScreen.Phase.ENDED, "run %d: the guided run finishes" % run)
		failures += _check(stages.has("probe") and stages.has("change") and stages.has("settled"), "run %d: the guide finds the lr (%s)" % [run, stages.keys()])
		failures += _check(g.guide.stage == "end", "run %d: and explains the score" % run)
		g.run_command("help")
		failures += _check(g.guide == null and TrainingScreen.guide_done, "run %d: a command closes the guide" % run)
		g.queue_free()
	print("  guided-run scores: %s" % [scores])
	var total := 0
	for sc: int in scores:
		total += sc
	failures += _check(total / scores.size() >= 800 and scores.min() >= 650, "following the guide scores well: %s" % [scores])
	# Both lessons in a row: find the lr, then a small dataset where the skill is stopping.
	for run in 3:
		seed(100 + run)
		TrainingScreen.guide_done = false
		var g := TrainingScreen.new()
		g.save_playtests = false
		g.size = Vector2(1280, 720)
		root.add_child(g)
		await process_frame
		var stages := {}
		var last_typed := ""
		var part_two := false
		for i in 12000:
			if g.guide == null or g.guide.stage == "done":
				break
			stages[g.guide.stage] = true
			if g.guide.stage == "end" and g.phase == TrainingScreen.Phase.ENDED and not part_two:
				part_two = true
				g.cycle.run = 3  # straight to the small-data mission, where the second lesson lives
				g.run_command("again")
				continue
			var broken := g.sim != null and g.sim.broken
			var cmd := g.guide.suggestion(broken, g._time)
			if cmd != "" and g.guide.current_text(broken) + cmd != last_typed:
				last_typed = g.guide.current_text(broken) + cmd
				g.run_command(cmd)
			g.advance(0.25)
		stages[g.guide.stage] = true
		for st in ["small", "watch", "check", "stop_now", "done"]:
			failures += _check(stages.has(st), "run %d: part two reaches '%s' (%s)" % [run, st, stages.keys()])
		failures += _check(g.sim.step < g.planned_steps and g.sim.epochs() > TrainingSim.MEMORISE_AFTER,
				"run %d: stopped after memorising began, before the end (step %d)" % [run, g.sim.step])
		var stopped_score: int = g.score().total
		# The same run, same lr, left to the end: what not stopping would have scored.
		var start: Dictionary = g.sim.events[0].data
		var stayer := TrainingSim.new(start.config, start.seed)
		stayer.step_forward(g.planned_steps)
		var stayed_score: int = stayer.score(g.heat.noticed, g._target_tokens).total
		print("  part two: stopped at step %d for %d; running on would score %d" % [g.sim.step, stopped_score, stayed_score])
		failures += _check(stopped_score >= stayed_score + 100, "run %d: stopping on the guide's word pays (%d vs %d)" % [run, stopped_score, stayed_score])
		g.run_command("help")
		failures += _check(g.guide == null, "run %d: a command closes the guide" % run)
		g.queue_free()

	var later := TrainingScreen.new()
	failures += _check(later.guide == null, "it doesn't come back on its own")
	later.free()
	t.run_command("tutorial")
	failures += _check(t.guide != null, "'tutorial' replays it")
	t.run_command("skip")
	failures += _check(t.guide == null, "'skip' hides it")

	# The deck: the same run, worked by hand.
	var d := TrainingScreen.new()
	d.save_playtests = false
	d.size = Vector2(1280, 720)
	root.add_child(d)
	await process_frame
	var lr0: float = d._setup.lr
	d.knobs.lr.turn(1)
	failures += _check(is_equal_approx(d._setup.lr, lr0 * Guide.NOTCH), "one click on LR is one notch")
	d.knobs.lr.turn(1)
	failures += _check(Array(d.log_text()).filter(func(l: String) -> bool: return l.begins_with("lr =")).size() == 1, "turning a knob coalesces its log lines (%s)" % [d.log_text()])
	var lr1: float = d._setup.lr
	var left := InputEventMouseButton.new()
	left.button_index = MOUSE_BUTTON_LEFT
	left.pressed = true
	left.position = Vector2(5, 40)
	d.knobs.lr._gui_input(left)
	failures += _check(is_equal_approx(d._setup.lr, lr1 / Guide.NOTCH), "a click on the left half turns it down")
	var swipe := InputEventMouseButton.new()
	swipe.button_index = MOUSE_BUTTON_WHEEL_UP
	swipe.pressed = true
	swipe.factor = 0.4
	for i in 30:  # a trackpad swipe: a burst of small scrolls in one moment
		d.knobs.lr._gui_input(swipe)
	failures += _check(is_equal_approx(d._setup.lr, lr1), "a trackpad swipe moves it one click, not thirty")
	d.knobs.steps.turn(-1)
	failures += _check(d.planned_steps == 4000, "STEPS knob sets the plan (%d)" % d.planned_steps)
	d.run_command("lr %s" % str(TrainingSim.optimal_lr(d._setup.params)))  # a calm run, so it can't die mid-test
	d.buttons.main.press()
	failures += _check(d.phase == TrainingScreen.Phase.RUNNING, "START starts")
	await process_frame
	failures += _check(not d.knobs.params.enabled and d.buttons.eval.enabled, "setup knobs lock, run buttons unlock")
	d.speed_lever.pull(2)
	failures += _check(d.speed == 4, "SPEED lever at 4x")
	d.clip_switch.flip()
	failures += _check(not d.clip_switch.visible and not d.sim.config.clipping, "CLIP isn't on the console in the first mission")
	d.advance(10.0)
	d.buttons.save.press()
	var at := d.sim.step
	d.advance(2.0)
	var m: Array = d._ckpt_markers().filter(func(mk: Array) -> bool: return mk[0] == at)[0]
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = d.cell_origin() + (Vector2(m[1], 3) + Vector2(0.5, 0.5)) * d.cell
	d._gui_input(click)
	failures += _check(d.sim.step == at, "clicking a ▲ rolls back to it (%d vs %d)" % [d.sim.step, at])
	d.buttons.main.press()
	failures += _check(d.phase == TrainingScreen.Phase.ENDED and d.buttons.main.label == "STOP", "STOP ends (label updates next frame)")
	await process_frame
	failures += _check(d.buttons.main.label == "NEXT", "then reads NEXT")
	# The cycle: NEXT opens the report, a decision, the world answers, the next run is set up.
	failures += _check(d.cycle.week > 0 and not d.cycle.pending.is_empty(), "the run took weeks and waits for a decision")
	d.buttons.main.press()
	await process_frame
	failures += _check(d.report != null and d.phase == TrainingScreen.Phase.ENDED, "NEXT opens the report")
	d.cycle.retried = true  # its one retry already spent: holding back drops the job
	d.report.decide(false)
	failures += _check(d.report.stage == ReportScreen.Stage.WORLD and d.cycle.run == 1, "dropping the job is a decision")
	d.report._next()
	failures += _check(d.report.stage == ReportScreen.Stage.BRIEF, "then the next mission's briefing")
	d.report._next()
	failures += _check(d.report == null and d.phase == TrainingScreen.Phase.SETUP, "then the next run's setup")
	failures += _check(d.cycle.mission().id == "grid" and d._setup.params >= 3.5e8, "the grid mission, with its bigger model")
	await process_frame  # the setup knobs unlock on the next frame
	d.knobs.params.turn(5)
	d.knobs.steps.turn(5)
	await process_frame
	failures += _check(d.over_budget() and not d.buttons.main.enabled, "a run past the budget can't start")
	d.run_command("start")
	failures += _check(d.phase == TrainingScreen.Phase.SETUP and _said(d, "over the compute budget"), "and says why")
	d.queue_free()

	print("test_training_screen: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _said(t: TrainingScreen, text: String) -> bool:
	return " ".join(t.log_text()).contains(text)


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
