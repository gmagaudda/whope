extends SceneTree
## Run: godot --headless --path . -s tests/test_creature.gd

const STRUCTURE := ["body", "legs", "leg_style", "top", "arms", "eyes", "ring_eyes"]


func _initialize() -> void:
	var failures := 0

	failures += _check(Creature.from_seed(42).render().get_data() == Creature.from_seed(42).render().get_data(),
			"same seed, same creature")
	var first := Creature.from_seed(0).render().get_data()
	var differ := 0
	for i in range(1, 21):
		if Creature.from_seed(i).render().get_data() != first:
			differ += 1
	failures += _check(differ == 20, "different seeds give different creatures")

	var allowed := Creature.PALETTE.duplicate()
	allowed.append(Creature.EYE)
	var bad_colour := false
	var eyeless := 0
	for size in Creature.SIZES.size():
		for i in 50:
			var c := Creature.from_seed(i, size)
			var img := c.render()
			failures += _check(img.get_height() == Creature.SIZES[size], "size class sets the height") if i == 0 else 0
			var eyes := 0
			for y in img.get_height():
				for x in img.get_width():
					var p := img.get_pixel(x, y)
					if p.a == 0.0:
						continue
					if not allowed.any(func(a: Color) -> bool: return a.is_equal_approx(p)):
						bad_colour = true
					if p.is_equal_approx(Creature.EYE):
						eyes += 1
			if eyes == 0:
				eyeless += 1
	failures += _check(not bad_colour, "only palette colours and cream eyes")
	failures += _check(eyeless == 0, "every creature has eyes (%d without)" % eyeless)

	var parent := Creature.from_seed(5, 2)
	parent.genome.companion = false
	var w := parent.render().get_width()
	parent.genome.companion = true
	failures += _check(parent.render().get_width() > w, "a companion widens the sprite")

	var kept := 0
	var one_change := true
	for i in 100:
		var child := parent.mutate(i)
		if child.genome.color == parent.genome.color:
			kept += 1
		var changed := STRUCTURE.filter(func(g: String) -> bool: return child.genome[g] != parent.genome[g])
		one_change = one_change and changed.size() == 1 and child.genome["size"] == parent.genome["size"]
	failures += _check(kept >= 80, "children keep the colour most of the time (%d/100)" % kept)
	failures += _check(one_change, "each mutation changes exactly one part, never the size")

	var anim := Creature.from_seed(3, 2)
	anim.genome.eyes = 2
	anim.genome.ring_eyes = false
	failures += _check(anim.frame("walk", 1.0).image.get_data() == anim.frame("walk", 1.0).image.get_data(), "frames are deterministic")
	failures += _check(anim.render({"closed": true}).get_data() != anim.render().get_data(), "shut eyes change the sprite")
	var lowest := 0.0
	var turned := false
	for i in 40:
		lowest = minf(lowest, anim.frame("celebrate", i * 0.05).offset.y)
		turned = turned or anim.frame("walk", i * 0.25).offset.x < anim.frame("walk", i * 0.25 - 0.1).offset.x
	failures += _check(lowest < -2.0, "celebrating creatures hop")
	failures += _check(turned, "walkers turn back")
	for state in Creature.STATES:
		failures += _check(anim.frame(state, 0.5).image.get_height() == Creature.SIZES[2], "%s keeps the size" % state)

	var agent := Creature.from_seed(8, 2)
	failures += _check(agent.held_item() in Creature.TOYS, "no tools: a toy")
	agent.granted = ["files", "web"]
	failures += _check(agent.held_item() == "lens", "the riskiest granted tool shows")
	agent.used = ["files", "messages"]
	failures += _check(agent.held_item() == "horn", "an ungranted tool in use shows first")
	agent.granted.append("messages")
	failures += _check(agent.held_item() == "horn", "a granted one shows the same item")
	var with_tool := agent.render().get_data()
	agent.granted.clear()
	agent.used.clear()
	agent.genome.item = "none"
	failures += _check(agent.render().get_data() != with_tool, "the item is drawn")

	print("test_creature: %s" % ("OK" if failures == 0 else "%d FAILED" % failures))
	quit(1 if failures else 0)


func _check(cond: bool, label: String) -> int:
	if not cond:
		push_error("FAIL: " + label)
		return 1
	return 0
