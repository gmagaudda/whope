extends SceneTree
## Run: godot --headless --path . -s tests/test_training_sim.gd


func _initialize() -> void:
	var failures := 0
	var n: float = TrainingSim.DEFAULTS.params
	var best_lr := TrainingSim.optimal_lr(n)

	var fresh := TrainingSim.new()
	failures += _check(is_equal_approx(fresh.val_loss, log(50257.0)), "starts at ln(V), a uniform guess")
	failures += _check(TrainingSim.ideal_loss(1e9, 1e10) < TrainingSim.ideal_loss(1e8, 1e10), "bigger models go lower")
	failures += _check(TrainingSim.ideal_loss(1e12, 1e15) > TrainingSim.E, "no model goes below E")
	failures += _check(TrainingSim.optimal_lr(1e9) < TrainingSim.optimal_lr(1e8), "bigger models want smaller lr")

	var good := _run({"lr": best_lr}, 3000)
	failures += _check(good.val_loss < 5.0, "a good run learns (val %.2f)" % good.val_loss)
	var slow := _run({"lr": best_lr / 10.0}, 3000)
	failures += _check(slow.val_loss > good.val_loss + 0.2, "too low a lr crawls (%.2f vs %.2f)" % [slow.val_loss, good.val_loss])
	failures += _check(absf(good.val_loss - good.predicted_loss()) < 0.05, "a perfect lr follows the forecast")

	# High lr: spikes, each announced by a rising gradient norm.
	var hot := TrainingSim.new({"lr": best_lr * 2.5}, 7)
	var norms := PackedFloat32Array()
	var warned := 0
	var spikes := 0
	for i in 3000:
		hot.step_forward()
		norms.append(hot.grad_norm)
		if hot.events[-1].type == "spike_started" and hot.events[-1].step == hot.step:
			spikes += 1
			if norms[-2] > 1.5 * norms[-SpikeLookback.BEFORE]:
				warned += 1
	failures += _check(spikes > 5, "a hot lr spikes (%d)" % spikes)
	failures += _check(warned >= spikes * 0.7, "the gradient norm rises before a spike (%d/%d)" % [warned, spikes])
	var clipped := 0
	var clip := TrainingSim.new({"lr": best_lr * 2.5, "clipping": true}, 7)
	clip.step_forward(3000)
	for ev in clip.events:
		clipped += int(ev.type == "spike_started")
	failures += _check(clipped < spikes, "clipping makes spikes rarer (%d vs %d)" % [clipped, spikes])

	# Divergence, then a rollback with a lower lr.
	var wild := TrainingSim.new({"lr": best_lr}, 3)
	wild.step_forward(200)
	wild.save_checkpoint()
	var saved := wild.val_loss
	var compute_at_save := wild.compute
	wild.set_param("lr", best_lr * 4.0)
	wild.step_forward(100)
	failures += _check(wild.broken and is_nan(wild.val_loss), "a lr 4× optimal diverges to NaN")
	failures += _check(wild.events.any(func(e: Dictionary) -> bool: return e.type == "divergence"), "divergence is logged")
	var spent := wild.compute - compute_at_save  # a broken run stops early, so not 100 full steps
	wild.rollback(200)
	wild.set_param("lr", best_lr)
	failures += _check(not wild.broken and is_equal_approx(wild.val_loss, saved), "rollback restores the checkpoint")
	failures += _check(is_equal_approx(wild.wasted, spent), "rolled-back steps count as wasted")
	wild.step_forward(100)
	failures += _check(wild.val_loss < saved, "and training goes on from there")

	# Small dataset: past 4 epochs train keeps falling while validation climbs.
	var small := TrainingSim.new({"lr": best_lr, "dataset_tokens": 5e7, "weight_decay": 0.0}, 1)
	var lowest_val := INF
	while small.epochs() < 12.0:
		small.step_forward(50)
		lowest_val = minf(lowest_val, small.val_loss)
	failures += _check(small.val_loss > lowest_val + 0.05, "validation climbs back when memorising")
	failures += _check(small.train_loss < small.val_loss - 0.2, "train and validation split apart")
	failures += _check(small.wasted > 0.0, "memorising wastes compute")
	var messy := TrainingSim.new({"dataset_tokens": 5e7, "dedup": 0.0})
	messy.step_forward(100)
	var clean := TrainingSim.new({"dataset_tokens": 5e7, "dedup": 1.0})
	clean.step_forward(100)
	failures += _check(messy.epochs() > clean.epochs(), "poor dedup means more repeats")

	# Quick evals scatter, full ones don't.
	var quick := PackedFloat32Array()
	var full := PackedFloat32Array()
	for i in 200:
		quick.append(good.evaluate(false))
		full.append(good.evaluate(true))
	failures += _check(_spread(quick) > 3.0 * _spread(full), "a quick eval is noisier than a full one")

	# Replay: the log alone rebuilds the run, events and all.
	var run := TrainingSim.new({"lr": best_lr * 1.8}, 42)
	run.step_forward(150)
	run.save_checkpoint()
	run.evaluate()
	run.step_forward(80)
	run.set_param("lr", best_lr * 3.5)
	run.step_forward(40)
	run.rollback(150)
	run.set_param("lr", best_lr)
	run.step_forward(60)
	run.evaluate(true)
	run.end_run()
	var again := TrainingSim.replay(run.events)
	failures += _check(again.events == run.events, "replay logs the same events")
	failures += _check(again.val_loss == run.val_loss and again.step == run.step, "replay ends in the same state")

	var good_score: int = good.score().total
	var hot_score: int = hot.score().total
	failures += _check(good_score > hot_score, "a careful run outscores a hot one (%d vs %d)" % [good_score, hot_score])
	failures += _check(good.score(2).total == good_score + 200, "noticed anomalies add a bonus")
	var early := _run({"lr": best_lr}, 300)
	failures += _check(early.score(0, good.tokens_seen).base < 300, "against the planned end, stopping early scores low")
	failures += _check(absf(good.score(0, good.tokens_seen).base - good.score().base) <= 1, "without repeats the best moment is the end")

	# Small data: the best moment to stop is when val turns up, and stopping there wins.
	var plan := 8000.0 * 32 * 1024
	var stopper := TrainingSim.new({"lr": best_lr, "dataset_tokens": 5e7}, 2)
	var stayer := TrainingSim.new({"lr": best_lr, "dataset_tokens": 5e7}, 2)
	var turned_at := -1
	var lowest := INF
	while stopper.step < 8000:
		stopper.step_forward(50)
		if stopper.val_loss < lowest:
			lowest = stopper.val_loss
		elif turned_at < 0 and stopper.val_loss > lowest + 0.03:
			turned_at = stopper.step
			break
	stayer.step_forward(8000)
	failures += _check(turned_at > 0, "on small data val turns back up (step %d)" % turned_at)
	failures += _check(stopper.score(0, plan).total > stayer.score(0, plan).total + 100,
			"stopping when val turns beats running on (%d vs %d)" % [stopper.score(0, plan).total, stayer.score(0, plan).total])

	# Early shock: a big model blows up in its first steps unless warmup holds it back.
	var big := 3.5e8
	var cold := TrainingSim.new({"params": big, "lr": TrainingSim.optimal_lr(big)}, 3)
	cold.step_forward(300)
	failures += _check(cold.broken or cold.diverging, "350m without warmup diverges at the start")
	var warm := TrainingSim.new({"params": big, "lr": TrainingSim.optimal_lr(big), "warmup": 500}, 3)
	warm.step_forward(1500)
	failures += _check(not warm.broken and warm.val_loss < 6.0, "with 500 steps of warmup it learns (%.2f)" % warm.val_loss)
	var small_cold := TrainingSim.new({"lr": TrainingSim.optimal_lr(1.24e8)}, 3)
	small_cold.step_forward(300)
	failures += _check(not small_cold.diverging and not small_cold.broken, "GPT-2 small doesn't need it")

	print("test_training_sim: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


class SpikeLookback:
	## How far back the "calm" gradient norm is read, before the warning ramp starts.
	const BEFORE := TrainingSim.SPIKE_LEAD + 2


func _run(cfg: Dictionary, steps: int) -> TrainingSim:
	var sim := TrainingSim.new(cfg, 1)
	sim.step_forward(steps)
	return sim


func _spread(xs: PackedFloat32Array) -> float:
	var mean := 0.0
	for x in xs:
		mean += x / xs.size()
	var v := 0.0
	for x in xs:
		v += (x - mean) * (x - mean) / xs.size()
	return sqrt(v)


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
