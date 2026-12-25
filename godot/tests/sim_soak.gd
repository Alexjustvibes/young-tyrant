extends SceneTree
## Runs whole lives headless with a wandering, button-mashing player and checks the simulation holds up.
## godot --headless --path godot --script res://tests/sim_soak.gd
## With a seed after --, only that life, so that several can run side by side.
## Exit code 0 when every check passes.

var failed := 0

func check(ok: bool, what: String) -> void:
	if ok:
		print("  ok    ", what)
	else:
		failed += 1
		print("  FAIL  ", what)

class Recorder extends SimUI:
	var toasts: Array[String] = []
	var ended := ""
	func toast(text: String) -> void: toasts.append(text)
	func end(kind: String) -> void: ended = kind if kind != "" else "died"

func _initialize() -> void:
	var seeds: Array = Array(OS.get_cmdline_user_args()).map(func(a: String) -> int: return a.to_int())
	for s: int in (seeds if seeds.size() else [1, 586453295]):
		soak(s)
	print("FAILED %d" % failed if failed else "ALL PASSED")
	quit(1 if failed else 0)

func soak(seed_value: int) -> void:
	print("seed %d" % seed_value)
	var t0 := Time.get_ticks_msec()
	var sim := Sim.new()
	var rec := Recorder.new()
	sim.ui = rec
	sim.new_life(seed_value)
	check(sim.ents.size() > 100, "world populated (%d animals)" % sim.ents.size())
	check(sim.find_tag("mother") != null, "mother is at the nest")
	check(sim.all_tag("sibling").size() == int(sim.F.sibs), "siblings match (%d)" % sim.F.sibs)
	var r := RandomNumberGenerator.new()
	r.seed = seed_value
	var dt := 1.0 / 30.0
	var steps := int(Sim.DAY * 2.5 / dt)   # two and a half days
	var verbs_seen := {}
	var lowest := 100.0
	var deaths := 0
	for i in steps:
		if i % 90 == 0:
			sim.input_f = r.randf_range(-0.2, 1.0)
			sim.input_s = r.randf_range(-0.6, 0.6)
			sim.input_run = r.randf() < 0.3
			sim.p.yaw += r.randf_range(-1.2, 1.2)
			sim.p.crouch = r.randf() < 0.2
		if i % 37 == 0:
			for v: Dictionary in sim.verbs():
				verbs_seen[v.label] = true
				if r.randf() < 0.5: v.act.call()
		if i % 211 == 0: sim.attack(["bite", "claw", "tail"][r.randi() % 3])
		if i % 503 == 0: sim.sniff()
		if i % 701 == 0: sim.call_out()
		if i % 997 == 0: sim.call2()
		if i % 173 == 0: sim.dodge()
		# keep the player alive so the soak covers a long life
		sim.p.hp = maxf(sim.p.hp, 30)
		sim.p.food = maxf(sim.p.food, 30)
		sim.p.water = maxf(sim.p.water, 30)
		for k in sim.time_scale: sim.tick(dt)
		lowest = minf(lowest, sim.p.hp)
		if sim.mode == "end":   # it died: carry on, so the soak covers a long life
			deaths += 1
			sim.mode = "play"
			sim.p.hp = 100
		if sim.mode != "play": break
	var ms := Time.get_ticks_msec() - t0
	check(sim.time > Sim.DAY * 2.5, "ran past day 3 (day %d)" % sim.day())
	check(sim.p.x > 0 and sim.p.y > 0 and sim.p.x < WorldGen.W * WorldGen.T and sim.p.y < WorldGen.H * WorldGen.T, "player still on the map")
	var bad := 0
	for e in sim.ents:
		if is_nan(e.x) or is_nan(e.y) or is_nan(e.hp): bad += 1
	check(bad == 0, "no animal has broken numbers")
	check(rec.toasts.size() > 5, "the game spoke to the player (%d notes)" % rec.toasts.size())
	print("  %d animals now, %d prompts seen, lowest health %d, %d deaths, %d notes, %.1f s for %d steps" % [sim.ents.size(), verbs_seen.size(), lowest, deaths, rec.toasts.size(), ms / 1000.0, steps])
	print("  prompts: ", ", ".join(verbs_seen.keys()))
	print("  goals: ", sim.F.goals, "  growth %.1f" % sim.p.growth)
