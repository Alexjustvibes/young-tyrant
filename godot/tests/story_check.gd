extends SceneTree
## Verifies Phase 1 narrative-survival pacing: 10-min days, Act I growth decoupling, Day 2 Thief timing,
## Day 3 hatching & aftermath, Dawn checkpoint save/load round-trip, dynamic RDR2 HUD, and narrative map.
## godot --headless --path godot --fixed-fps 30 --script res://tests/story_check.gd

var main: Node
var fails := 0

func ok(what: String, good: bool, more := "") -> void:
	print(("ok    " if good else "FAIL  ") + what + ("   " + more if more else ""))
	if not good: fails += 1

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()

func frames(n: int) -> void:
	for i in n: await process_frame

func until(what: Callable, most := 600) -> bool:
	for i in most:
		if what.call(): return true
		await process_frame
	return false

func _run() -> void:
	await frames(8)
	ok("10-minute days configured", is_equal_approx(Sim.DAY, 600.0), str(Sim.DAY))
	ok("Egg thief waits until Day 2 by default", Thief.WAITS > Sim.DAY, "%.1f s" % Thief.WAITS)

	# Start a fresh life and skip past opening
	main.begin(4242)
	await frames(6)
	await until(func() -> bool:
		if main.sim.mode == "chapter": main.sim.chap_end = 0
		return main.sim.mode == "hatch" and main.opening != null)
	main.skip_opening()
	await until(func() -> bool: return main.opening == null and main.sim.mode == "play")
	var sim: Sim = main.sim

	# 1. Baby stage no longer auto-graduates after completing old chore checklist
	sim.goal_add("explore", 4)
	sim.goal_add("play", 3)
	sim.goal_add("night", 1)
	sim.goal_check()
	ok("Baby stays Baby after old chores (no rushed growth)", sim.stage() == 0 and sim.p.growth < 6.0, "stage %d growth %.1f" % [sim.stage(), sim.p.growth])
	ok("Quiet habits tracked from play/explore", float(sim.F.get("boldness", 0.0)) > 0.0 and float(sim.F.get("family_bond", 0.0)) > 0.0)

	# 2. Narrative Big Map panel replaces Stage 0 chore list
	main.toggle_map()
	await frames(3)
	ok("Stage 0 map shows narrative Act I summary", "Act I · Baby" in main.hud.goals_lbl.text and "0 of 4" not in main.hud.goals_lbl.text)
	main.toggle_map()
	await frames(2)

	# 3. Minimalist HUD: minimap stays off HUD, need icons only appear when very low (or when peeking)
	sim.p.hp = 100.0; sim.p.food = 90.0; sim.p.water = 90.0; sim.p.cond.clear()
	sim.rain_end = 0.0; sim.next_rain = sim.time + 9999.0
	main.hud.set_hud_mode(true)
	main.hud._hud_peek_t = 0.0
	await frames(60)
	ok("Minimap stays off HUD and healthy play hides need icons", not main.hud.minimap.visible and main.hud._hud_alpha < 0.05, "vis=%s a=%.2f" % [str(main.hud.minimap.visible), main.hud._hud_alpha])
	main.hud.peek_hud(4.0)
	await frames(25)
	ok("Peeking HUD fades icons & clock cleanly back in (minimap stays hidden)", main.hud._hud_alpha > 0.75 and main.hud.clock.modulate.a > 0.75 and not main.hud.minimap.visible, "v=%.2f c=%.2f" % [main.hud._hud_alpha, main.hud.clock.modulate.a])
	main.hud.set_hud_mode(false)
	await frames(25)
	ok("HUD always-on option keeps need icons visible", main.hud._hud_alpha > 0.75)

	# 4. Day 2 → Day 3 progression, subtle morning growth, and Dawn checkpoint save/load
	sim.F.thief = { choice = "attack", way = "fight", egg_lost = false, day = 2 }
	sim.F.tracks = [[Vector3(10.0, 20.0, 0.5), Vector3(14.0, 24.0, 0.6)]]
	sim.F.wrecks = [{ x = 12.0, y = 22.0, a = 1.2 }]
	Story.on_dawn(sim, 2)
	ok("Day 2 morning applies subtle growth", sim.p.grow_to >= 5.0, "grow_to %.1f" % sim.p.grow_to)
	Story.on_dawn(sim, 3)
	ok("Day 3 aftermath records scar from Day 2 fight", bool(sim.F.get("scar", false)) and sim.p.grow_to >= 9.0)

	# Save Dawn checkpoint and test death → Wake at Dawn recovery
	sim.time = Sim.DAY * 2.28
	sim.last_day = 3
	main._save_dawn()
	ok("Dawn checkpoint snapshot available", Story.has_save() and int(Story.peek_save().day) == 3)
	sim.p.hp = 0.0
	main._show_end(false)
	await frames(4)
	ok("Death screen offers Wake at Dawn button", main.hud.dawn_btn.visible and "Day 3" in main.hud.dawn_btn.text)
	main.wake_at_dawn()
	await frames(10)
	ok("Wake at Dawn restores Day 3 with permanent story consequences intact",
		main.sim.mode == "play" and main.sim.day() == 3 and bool(main.sim.F.get("scar", false))
		and main.sim.F.tracks.size() == 1 and main.sim.F.tracks[0][0] is Vector3
		and main.sim.p.hp >= 45.0,
		"mode=%s day=%d scar=%s" % [main.sim.mode, main.sim.day(), str(main.sim.F.get("scar", false))])

	Story.clear_save(false)
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
