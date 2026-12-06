extends SceneTree
## Run: godot --headless --path . -s tests/test_training_screen.gd


func _initialize() -> void:
	var t := TrainingScreen.new()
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
	failures += _check(t.phase == TrainingScreen.Phase.SETUP and is_equal_approx(t._setup.params, 3.5e8), "again keeps the setup")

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
	quitter.run_command("stop")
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
			var cmd := g.guide.suggestion(broken) if g.guide else ""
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
	var later := TrainingScreen.new()
	failures += _check(later.guide == null, "it doesn't come back on its own")
	later.free()
	t.run_command("tutorial")
	failures += _check(t.guide != null, "'tutorial' replays it")
	t.run_command("skip")
	failures += _check(t.guide == null, "'skip' hides it")

	print("test_training_screen: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _said(t: TrainingScreen, text: String) -> bool:
	return "\n".join(t.log_text()).contains(text)


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
