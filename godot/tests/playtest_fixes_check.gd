extends SceneTree
## Verifies all 7 playtest fixes:
## 1. Independent baby following walk (no camera-yaw dragging, no walk/sniff flicker)
## 2. Minimap off HUD + red icon-only need meters appearing ONLY when very low
## 3. Expressive nuzzle animation (entity cuddle + player camera nuzzle timer)
## 4. Solid collisions for rocks, thick plants (cycad/william), stumps/props, and other animals
## 5. Tighter interaction distances (especially exact shoreline water drinking)
## 6. Fish schooling strictly inside water and water-only fleeing
## 7. Sleep until morning priority at nest (never hijacked by sibling play-fight) & fast-forward to dawn
## godot --headless --path godot --fixed-fps 30 --script res://tests/playtest_fixes_check.gd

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
	main.begin(4242)
	await frames(6)
	await until(func() -> bool:
		if main.sim.mode == "chapter": main.sim.chap_end = 0
		return main.sim.mode == "hatch" and main.opening != null)
	main.skip_opening()
	await until(func() -> bool: return main.opening == null and main.sim.mode == "play")
	var sim: Sim = main.sim
	var p: Player = sim.p

	# ---- 1. Independent baby following (no yaw dragging, clean hysteresis) ----
	var sib: Ent = sim.all_tag("sibling")[0]
	sib.escort_t = sim.time + 120.0
	sib.doing = ""
	sib.follow_go = false
	sib.x = p.x + 16.0
	sib.y = p.y
	var sx0 := sib.x
	var sy0 := sib.y
	# Turning camera 180 degrees while standing still should NOT drag or orbit the baby behind you
	p.yaw += PI
	for i in 15:
		sim.tick(0.033)
	ok("Turning camera does not drag following sibling", Vector2(sib.x - sx0, sib.y - sy0).length() < 1.5 and not sib.moving, "moved=%.2f" % Vector2(sib.x - sx0, sib.y - sy0).length())
	# Moving far away triggers steady independent walking until reaching stop threshold
	sib.x = p.x + 42.0
	sib.y = p.y
	var walk_frames := 0
	var flips := 0
	var prev_mv := false
	for i in 40:
		sim.tick(0.033)
		if sib.moving: walk_frames += 1
		if i > 0 and sib.moving != prev_mv: flips += 1
		prev_mv = sib.moving
	ok("Following sibling walks steadily on its own without frame-flickering", walk_frames >= 12 and flips <= 2, "walk_frames=%d flips=%d" % [walk_frames, flips])
	sib.escort_t = 0.0

	# ---- 2. Minimap off UI + red icon-only low-need meters ----
	sim.p.hp = 65.0; sim.p.food = 50.0; sim.p.water = 45.0; sim.p.cond.clear()
	main.hud.set_hud_mode(true)
	main.hud._hud_peek_t = 0.0
	main.hud._need_a = { hp = 0.0, food = 0.0, water = 0.0 }
	await frames(15)
	ok("Minimap is hidden from play HUD", not main.hud.minimap.visible)
	ok("Moderately depleted needs (65/50/45) stay hidden", main.hud._hud_alpha < 0.02, "a=%.3f" % main.hud._hud_alpha)
	# Drop ONLY water to very low -> ONLY water icon fades in
	sim.p.water = 14.0
	await frames(25)
	ok("Only the very-low need icon fades in (water only)", float(main.hud._need_a.water) > 0.7 and float(main.hud._need_a.hp) < 0.05 and float(main.hud._need_a.food) < 0.05,
		"hp=%.2f food=%.2f water=%.2f" % [main.hud._need_a.hp, main.hud._need_a.food, main.hud._need_a.water])
	sim.p.water = 90.0; sim.p.hp = 100.0; sim.p.food = 90.0

	# ---- 3. Nuzzle animation ----
	sib.x = p.x + cos(p.yaw) * 4.5
	sib.y = p.y + sin(p.yaw) * 4.5
	sim.nuzzle(sib)
	ok("Nuzzle triggers both sibling cuddle pose and player camera nuzzle motion", sib.cuddle > sim.time and sib.nuzzle_start > 0.0 and p.nuzzle_t > 1.0,
		"cuddle=%.2f nuzzle_t=%.2f" % [sib.cuddle - sim.time, p.nuzzle_t])
	await frames(5)   # render at least 5 frames with RexRig + View camera nuzzle active (0 errors)

	# ---- 4. Solid collisions: flora (rock/cycad/william), stumps/props, and animals ----
	var found_rock_or_bush := false
	for ty in range(2, WorldGen.H - 2):
		for tx in range(2, WorldGen.W - 2):
			var b := sim.w.t[ty * WorldGen.W + tx]
			if b != WorldGen.UPLAND and b != WorldGen.FLATS: continue
			var hits := [0]
			Flora.solid(b, tx, ty, sim.seed, func(_x: float, _y: float, _r: float) -> void: hits[0] += 1)
			if hits[0] > 0:
				found_rock_or_bush = true
				break
		if found_rock_or_bush: break
	ok("Flora.solid emits collision circles for rocks and thick-based plants", found_rock_or_bush)

	# Solid animal collision: cannot walk through mother or sibling
	var mom := sim.find_tag("mother")
	p.x = mom.x + 0.5
	p.y = mom.y + 0.5
	sim.bump()
	ok("Player cannot stand inside solid animal body (pushed out of mother)", Sim.dist(p, mom) >= 4.0, "dist=%.2f" % Sim.dist(p, mom))

	# Solid prop/stump collision: cannot stand inside Stage 0 skull/bones or Stage 3 stump
	var test_spot := sim.spots[0]
	for s in sim.spots:
		if String(s.kind) in ["bones", "skull", "beetle"]:
			test_spot = s
			break
	p.x = float(test_spot.x) + 0.2
	p.y = float(test_spot.y) + 0.2
	sim.bump()
	ok("Player cannot stand inside solid landmark prop (%s)" % str(test_spot.kind), Vector2(p.x - float(test_spot.x), p.y - float(test_spot.y)).length() >= 2.5,
		"dist=%.2f" % Vector2(p.x - float(test_spot.x), p.y - float(test_spot.y)).length())

	# ---- 5. Tighter interaction ranges (especially water) ----
	var ws: Variant = sim.water_spot
	if ws != null:
		# Find a dry land point ~10 units (2.5m) away from water tile edge -> near_water(1) would be true, at_water_edge must be FALSE
		var far_ok := false
		var close_ok := false
		for dy in range(-2, 3):
			for dx in range(-2, 3):
				var tx := floori(ws.x / WorldGen.T) + dx
				var ty := floori(ws.y / WorldGen.T) + dy
				if tx < 1 or ty < 1 or tx >= WorldGen.W - 1 or ty >= WorldGen.H - 1: continue
				if WorldGen.BIOME[sim.w.t[ty * WorldGen.W + tx]].drink: continue
				# Check center of a dry tile adjacent to water (8 units = 2m from tile edge)
				var cx := (tx + 0.5) * WorldGen.T
				var cy := (ty + 0.5) * WorldGen.T
				if sim.near_water(cx, cy, 1) and not sim.at_water_edge(cx, cy):
					far_ok = true
				# Check 1 unit from water tile edge
				for nd: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx := tx + nd.x
					var ny := ty + nd.y
					if WorldGen.BIOME[sim.w.t[ny * WorldGen.W + nx]].drink:
						var ex := float(tx * WorldGen.T + (WorldGen.T - 1 if nd.x > 0 else (1 if nd.x < 0 else 8)))
						var ey := float(ty * WorldGen.T + (WorldGen.T - 1 if nd.y > 0 else (1 if nd.y < 0 else 8)))
						if sim.at_water_edge(ex, ey): close_ok = true
		ok("Drink prompt requires being right at water's edge (not 2+ m away on dry bank)", far_ok and close_ok, "far_rejected=%s close_allowed=%s" % [str(far_ok), str(close_ok)])

	# ---- 6. Fish schooling & water-only fleeing ----
	var fish: Ent = null
	for e in sim.ents:
		if not e.dead and (e.sp == "bowfin" or e.sp == "gar") and e.leader:
			fish = e
			break
	if fish != null:
		var school := sim.group_of(fish)
		p.x = fish.x + 12.0; p.y = fish.y
		p.moving = true; p.crouch = false
		sim._flee_fish_school(fish, p)
		var all_water := true
		var all_flee := true
		for f_ent in school:
			if f_ent.state != "flee": all_flee = false
			for step_i in 35:
				sim.think_fish(f_ent, 0.05, Sim.dist(f_ent, p))
				if sim.swim_map[sim.t_idx(f_ent.x, f_ent.y)] != 1:
					all_water = false
		ok("Fish school flees together while staying 100%% inside water", all_flee and all_water and school.size() >= 2,
			"school=%d all_flee=%s all_water=%s" % [school.size(), str(all_flee), str(all_water)])

	# ---- 7. Sleep until morning priority & wakes cleanly at dawn ----
	var n := sim.nest_pos()
	p.x = n.x; p.y = n.y; p.asleep = false; p.crouch = false; p.eating = null; p.drinking = false
	sib.x = p.x + cos(p.yaw) * 4.5
	sib.y = p.y + sin(p.yaw) * 4.5
	sib.tired_t = 0.0
	sim.time = Sim.DAY * 0.85   # Nighttime!
	sim.night = true
	sim.look_e = sib
	var nv := sim.verbs()
	var sleep_act: Callable = Callable()
	var play_hijack := false
	for v in nv:
		if v.k == "interact" and v.label == "Sleep until morning": sleep_act = v.act
		if v.label == "Play fight": play_hijack = true
	ok("At nest at night with sibling right in front, interact is 'Sleep until morning' (never Play fight)", sleep_act.is_valid() and not play_hijack,
		str(nv.map(func(v): return "%s:%s" % [v.k, v.label])))
	if sleep_act.is_valid():
		sleep_act.call()
		ok("go_sleep activates fast-forward sleep", p.asleep and sim.time_scale >= 30, "scale=%d" % sim.time_scale)
		# Simulate sleeping through the night to dawn
		var ticks := 0
		while p.asleep and ticks < 400:
			for _k in sim.time_scale:
				if not p.asleep: break
				sim.tick(0.033)
			ticks += 1
		ok("Sleeping through night wakes cleanly at morning on next day", not p.asleep and sim.frac() >= 0.21 and sim.frac() < 0.35 and sim.day() == 2,
			"asleep=%s day=%d frac=%.3f ticks=%d" % [str(p.asleep), sim.day(), sim.frac(), ticks])

	Story.clear_save(false)
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
