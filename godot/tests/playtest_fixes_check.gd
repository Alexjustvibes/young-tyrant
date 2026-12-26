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

	# ---- 4. Solid collisions (thick plants, stumps/props, animals) + Climbable rocks & fallen logs ----
	var found_thick_plant := false
	var climbed_rock_or_log := false
	var base_h := Callable(main.view, "height_at")
	for ty in range(2, WorldGen.H - 2):
		for tx in range(2, WorldGen.W - 2):
			var b := sim.w.t[ty * WorldGen.W + tx]
			if not found_thick_plant and (b == WorldGen.FLATS or b == WorldGen.FERN):
				var hits := [0]
				Flora.solid(b, tx, ty, sim.seed, func(_x: float, _y: float, _r: float) -> void: hits[0] += 1)
				if hits[0] > 0: found_thick_plant = true
			if not climbed_rock_or_log and (b == WorldGen.UPLAND or b == WorldGen.FLATS or b == WorldGen.FOREST):
				var l := Flora.log_at(b, tx, ty, sim.seed)
				if not l.is_empty():
					var pt := Flora.spot(tx, ty, 0)
					var sy := Flora.surface_at(b, tx, ty, sim.seed, pt.x, pt.y, base_h)
					if sy > main.view.height_at(pt.x, pt.y) + 0.15:
						climbed_rock_or_log = true
				elif b == WorldGen.UPLAND or b == WorldGen.FLATS:
					for s in 3:
						var pt := Flora.spot(tx, ty, s)
						var sy := Flora.surface_at(b, tx, ty, sim.seed, pt.x, pt.y, base_h)
						if sy > main.view.height_at(pt.x, pt.y) + 0.15:
							climbed_rock_or_log = true
							break
			if found_thick_plant and climbed_rock_or_log: break
		if found_thick_plant and climbed_rock_or_log: break
	ok("Flora.solid keeps trees and thick-based plants solid", found_thick_plant)
	ok("Rocks and fallen logs are climbable walkable surfaces via Flora.surface_at", climbed_rock_or_log)

	# Solid animal collision: cannot walk through mother or sibling
	var mom := sim.find_tag("mother")
	p.x = mom.x + 0.5
	p.y = mom.y + 0.5
	sim.bump()
	ok("Player cannot stand inside solid animal body (pushed out of mother)", Sim.dist(p, mom) >= 4.0, "dist=%.2f" % Sim.dist(p, mom))

	# Solid prop/stump collision: cannot stand inside Stage 0 skull/bones
	var test_spot := sim.spots[0]
	for s in sim.spots:
		if String(s.kind) in ["bones", "skull"]:
			test_spot = s
			break
	p.x = float(test_spot.x) + 0.2
	p.y = float(test_spot.y) + 0.2
	sim.bump()
	ok("Player cannot stand inside solid landmark prop (%s)" % str(test_spot.kind), Vector2(p.x - float(test_spot.x), p.y - float(test_spot.y)).length() >= 2.5,
		"dist=%.2f" % Vector2(p.x - float(test_spot.x), p.y - float(test_spot.y)).length())

	# ---- 4b. Swimming energy drain, waterline camera & age-appropriate drowning ----
	var deep_pt: Variant = null
	for ty in range(4, WorldGen.H - 4):
		for tx in range(4, WorldGen.W - 4):
			var b := sim.w.t[ty * WorldGen.W + tx]
			if b == WorldGen.SHALLOW or b == WorldGen.SWAMP:
				var cx := (tx + 0.5) * WorldGen.T
				var cy := (ty + 0.5) * WorldGen.T
				if sim.water_depth_at(cx, cy) > 0.75:
					deep_pt = Vector2(cx, cy)
					break
		if deep_pt != null: break
	if deep_pt != null:
		p.x = deep_pt.x; p.y = deep_pt.y; p.sta = 50.0; p.hp = 100.0; p.crouch = false
		sim.F.stage = 0; p.growth = 2.0
		var sta_before := p.sta
		sim.input_f = 1.0
		for i in 12:
			sim.tick(0.05)
			main.view.render(1.0 + i * 0.05, 0.05)
		sim.input_f = 0.0
		var swim_cam_y: float = main.view.cam.global_position.y
		ok("Baby swims slowly & clumsily in deep water, draining energy faster than sprint without premature drowning",
			p.swimming and not p.drowning and p.hp >= 99.9 and p.sta < sta_before - 10.0 and p.spd < 3.0 and swim_cam_y > 0.02,
			"swim=%s sta=%.1f spd=%.2f cam_y=%.3f" % [str(p.swimming), p.sta, p.spd, swim_cam_y])
		# Drain remaining energy -> baby drowns & submerges
		p.sta = 0.0
		var hp_before := p.hp
		for i in 16:
			sim.tick(0.05)
			main.view.render(1.8 + i * 0.05, 0.05)
		ok("Baby drowns and submerges when swimming energy runs out", p.drowning and p.submerged and p.hp < hp_before - 3.0 and p.cause == "drowned" and main.view.cam.global_position.y < -0.05,
			"drown=%s sub=%s hp=%.1f cam_y=%.3f" % [str(p.drowning), str(p.submerged), p.hp, main.view.cam.global_position.y])
		# Grown dinosaur standing upright in the same water does NOT drown
		sim.F.stage = 2; p.growth = 60.0; p.sta = 0.0; p.hp = 100.0; p.crouch = false
		sim.tick(0.05)
		ok("Grown dinosaur standing upright in wading water does not drown", not p.swimming and not p.drowning and p.hp >= 99.9,
			"swim=%s drown=%s hp=%.1f" % [str(p.swimming), str(p.drowning), p.hp])
		# Reset back to baby
		sim.F.stage = 0; p.growth = 2.0; p.sta = 100.0; p.hp = 100.0; p.swimming = false; p.submerged = false; p.drowning = false

	# ---- 4c. RDR2 Third-Person Camera, Animated Player Rex & Camera-Relative Movement ----
	var n0 := sim.nest_pos()
	p.x = n0.x; p.y = n0.y; p.yaw = 0.0; p.dir = 0.0
	main.third_person = true; p.third_person = true
	for i in 20:
		main.view.render(3.0 + i * 0.033, 0.033)
	ok("Third-person mode shows live animated player dinosaur behind orbit camera",
		main.view.player_view != null and main.view.player_view.visible and main.view._tp_blend > 0.9,
		"blend=%.2f" % main.view._tp_blend)
	# Pressing S (input_f = -1) turns dino smoothly toward p.yaw + PI (RDR2 camera-relative movement)
	sim.input_f = -1.0; sim.input_s = 0.0; sim.input_run = false
	for i in 24:
		sim.tick(0.033)
	var walk_spd := Vector2(p.mvx, p.mvy).length()
	sim.input_f = 0.0
	ok("Pressing S in third-person turns dinosaur toward camera (RDR2 movement)",
		absf(Sim.wrap_angle(p.dir - PI)) < 0.35, "dir=%.2f" % p.dir)
	ok("Baby walk speed is unhurried and grounded", walk_spd > 1.5 and walk_spd < 3.4, "walk_spd=%.2f" % walk_spd)
	# Tight-turn stumble plays the dedicated chick 'stumble' animation clip
	p.tumble_t = 0.85
	main.view.render(3.8, 0.033)
	var player_rex := main.view.player_rig as RexRig
	ok("Baby stumble plays dedicated 'stumble' clip on player rig",
		player_rex != null and player_rex.clip == "stumble",
		"clip=%s" % (player_rex.clip if player_rex != null else "null"))
	p.tumble_t = 0.0
	main.view.render(3.9, 0.033)
	# Sibling happy hop lands cleanly back on ground (never floats in the air)
	var hop_s: Ent = sim.all_tag("sibling")[0]
	sim.hop_ent(hop_s, 2.6)
	var peak_hop := 0.0
	for i in 30:
		sim.think(hop_s, 0.033)
		peak_hop = maxf(peak_hop, hop_s.hop)
	ok("Sibling hop arcs up and lands back on ground (zero floating)", peak_hop > 0.1 and is_zero_approx(hop_s.hop),
		"peak=%.2f end=%.2f" % [peak_hop, hop_s.hop])
	# Mother stops and waits (or walks back) when player lags behind during Creek Outing
	var mom_g := sim.find_tag("mother")
	if mom_g != null and sim.water_spot != null:
		mom_g.job = "guide_water"
		mom_g.x = n0.x + 30.0; mom_g.y = n0.y
		p.x = n0.x; p.y = n0.y
		sim.think_mother(mom_g, 0.05, Sim.dist(mom_g, p))
		ok("Mother stops and waits when player lags behind during outing", not mom_g.moving and mom_g.follow_go,
			"moving=%s wait=%s" % [str(mom_g.moving), str(mom_g.follow_go)])
		mom_g.job = "idle"; mom_g.follow_go = false
	main.toggle_camera()
	for i in 30:
		main.view.render(4.0 + i * 0.033, 0.033)
	ok("Toggle camera switches cleanly to first-person and hides player body",
		not p.third_person and main.view.player_view != null and not main.view.player_view.visible)
	main.toggle_camera()

	# ---- 4d. Guided Day 1 Nest Glade Family Mission Arc ----
	sim.F.erase("day1_beat"); sim.F.erase("day1_meal_done"); sim.F.erase("day1_meal_t"); sim.F.erase("day1_spot_t"); sim.F.erase("day1_drink_t")
	sim.F.out_t = sim.time
	Story.step_day1(sim, 0.05)
	ok("Day 1 begins in settle beat with clear mission cue", sim.F.get("day1_beat") == "settle" and Story.active_mission(sim) != "")
	sim.time = float(sim.F.day1_t) + 0.1
	Story.step_day1(sim, 0.05)
	ok("First Meal beat triggers quickly with meal beside nest", sim.F.get("day1_beat") == "first_meal" and sim.near_carcass(n0, 75.0) != null and Story.active_mission(sim) == "Eat beside the nest")
	sim.F.day1_meal_done = true
	Story.step_day1(sim, 0.05)
	sim.time = float(sim.F.day1_meal_t) + 0.1
	Story.step_day1(sim, 0.05)
	var guide_s: Ent = sim.all_tag("sibling")[0]
	ok("Sibling Outing beat sends sibling to guide player to nearby landmark",
		sim.F.get("day1_beat") == "sibling_outing" and guide_s.job == "guide" and Story.active_mission(sim) == "Follow your sibling")
	var si := int(sim.F.get("day1_spot", 0))
	sim.spots[si].done = true
	Story.step_day1(sim, 0.05)
	sim.time = float(sim.F.day1_spot_t) + 0.1
	Story.step_day1(sim, 0.05)
	var m_guide := sim.find_tag("mother")
	ok("Creek Outing beat has mother lead player to water",
		(sim.water_spot == null and sim.F.get("day1_beat") == "dusk_return") or (sim.F.get("day1_beat") == "creek_outing" and m_guide.job == "guide_water"))
	if sim.F.get("day1_beat") == "creek_outing":
		p.drinking = true
		Story.step_day1(sim, 0.05)
		sim.time = float(sim.F.day1_drink_t) + 0.1
		Story.step_day1(sim, 0.05)
		p.drinking = false
	ok("Dusk Return beat leads family back to nest for nightfall",
		sim.F.get("day1_beat") == "dusk_return" and m_guide.job == "guide_home")
	sim.F.day1_beat = "done"
	m_guide.job = "idle"
	guide_s.job = "idle"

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
		ok("go_sleep starts smooth lag-free sleep transition", p.asleep and sim.time_scale == 1, "asleep=%s scale=%d" % [str(p.asleep), sim.time_scale])
		var yaw0 := p.yaw
		var pitch0 := p.pitch
		main._pad_look(Vector2(1.0, 1.0), 0.1)
		ok("Head look is locked while asleep", is_equal_approx(p.yaw, yaw0) and is_equal_approx(p.pitch, pitch0))
		# Render ~1.05s of sleep so eyelids close all the way to 1.0 (meeting in the middle)
		var max_lid := 0.0
		var frames_n := 0
		while p.asleep and frames_n < 120:
			sim.tick(0.033)
			main.view.render(2.0 + frames_n * 0.033, 0.033)
			max_lid = maxf(max_lid, main.view.lid_k)
			frames_n += 1
		ok("Eyelids close all the way to meet in the middle (lid_k == 1.0)", max_lid >= 0.999, "max_lid=%.3f" % max_lid)
		ok("Sleeping through night wakes cleanly at morning on next day", not p.asleep and sim.frac() >= 0.22 and sim.frac() < 0.30 and sim.day() == 2,
			"asleep=%s day=%d frac=%.3f frames=%d" % [str(p.asleep), sim.day(), sim.frac(), frames_n])

	# ---- 8. Lighting & Environment Debug Overlay (F3) + JSON Preset Save/Load ----
	var ld: LightDebug = main.light_debug
	ok("LightDebug overlay is initialized and starts closed", ld != null and not ld.open and not ld.visible)
	ld.set_open(true)
	ld.from_dict({
		sun_pitch_deg = 18.5,
		sun_yaw_deg = 75.0,
		sun_energy = 2.4,
		shadow_blur = 2.5,
		ambient_light_energy = 1.35,
		ambient_light_sky_contribution = 0.65,
		glow_enabled = true,
		glow_intensity = 0.9,
		glow_bloom = 0.25,
		fog_density = 0.008,
		volumetric_fog_enabled = true,
		volumetric_fog_density = 0.032,
		ssao_enabled = true,
		ssao_intensity = 1.8,
		ssil_enabled = true,
		ssil_intensity = 1.1,
		tonemap_mode = "Filmic",
		tonemap_exposure = 1.45,
	})
	main.view.render(5.0, 0.033)
	ok("LightDebug overrides apply live to DirectionalLight3D and WorldEnvironment",
		is_equal_approx(main.view.sun.light_energy, 2.4)
		and is_equal_approx(main.view.sun.shadow_blur, 2.5)
		and is_equal_approx(main.view.env.ambient_light_energy, 1.35)
		and is_equal_approx(main.view.env.glow_intensity, 0.9)
		and main.view.env.volumetric_fog_enabled
		and is_equal_approx(main.view.env.volumetric_fog_density, 0.032)
		and main.view.env.ssao_enabled and main.view.env.ssil_enabled
		and main.view.env.tonemap_mode == Environment.TONE_MAPPER_FILMIC
		and is_equal_approx(main.view.env.tonemap_exposure, 1.45))
	var copied_json := ld.to_json()
	ok("LightDebug exports clean JSON with all lighting parameters",
		"sun_pitch_deg" in copied_json and "volumetric_fog_density" in copied_json and "tonemap_exposure" in copied_json)
	var saved_path := ld.save_preset("_test_light_preset")
	ld.reset_to_cycle()
	var loaded_ok := ld.load_preset("_test_light_preset")
	ok("LightDebug saves and reloads JSON preset cleanly",
		saved_path != "" and loaded_ok and is_equal_approx(float(ld.cfg.tonemap_exposure), 1.45) and bool(ld.cfg.vol_fog_enabled),
		"saved=%s" % saved_path)
	# Clean up temporary test preset file(s)
	for path in ld._preset_paths("_test_light_preset"):
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p): DirAccess.remove_absolute(abs_p)
	ld.reset_to_cycle()
	ld.set_open(false)

	# ---- 9. Cinematic Look-Dev Studio Overlay (F4) + Moods + JSON Preset Save/Load ----
	var cd: CinematicDebug = main.cinematic_debug
	ok("CinematicDebug (F4) overlay is initialized and starts closed", cd != null and not cd.open and not cd.visible)
	cd.set_open(true)
	cd.apply_mood("misty_raptor")
	main.view.render(5.2, 0.033)
	ok("CinematicDebug mood preset applies live to grading, aerial perspective, DOF, and dino rim/SSS",
		is_equal_approx(main.view.env.adjustment_contrast, 1.10)
		and is_equal_approx(main.view.env.fog_aerial_perspective, 0.82)
		and main.view.cam_attr.dof_blur_far_enabled
		and is_equal_approx(main.view.cam_attr.dof_blur_far_distance, 9.0))
	var c_json := cd.to_json()
	ok("CinematicDebug exports clean JSON with rim, SSS, foliage, and DOF fields",
		"feather_rim" in c_json and "skin_sss" in c_json and "canopy_dapple" in c_json and "dof_enabled" in c_json)
	var c_saved := cd.save_preset("_test_cinema_preset")
	cd.reset_defaults()
	var c_loaded := cd.load_preset("_test_cinema_preset")
	ok("CinematicDebug saves and reloads JSON preset cleanly",
		c_saved != "" and c_loaded and is_equal_approx(float(cd.cfg.feather_rim), 1.45) and bool(cd.cfg.dof_enabled),
		"saved=%s" % c_saved)
	for path in cd._preset_paths("_test_cinema_preset"):
		var abs_p := ProjectSettings.globalize_path(path)
		if FileAccess.file_exists(abs_p): DirAccess.remove_absolute(abs_p)
	cd.reset_defaults()
	cd.set_open(false)

	Story.clear_save(false)
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
