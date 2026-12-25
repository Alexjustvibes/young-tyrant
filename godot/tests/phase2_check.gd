extends SceneTree
## Verifies Phase 2: weighty baby movement & inertia, sharp-turn tumbles, Bold/Gentle/Little sibling
## personalities & markings, and quiet bonding verbs (Explore together, Let sibling eat first, Play-pounce).
## godot --headless --path godot --fixed-fps 30 --script res://tests/phase2_check.gd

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

	# 1. Distinct sibling traits & markings
	var sibs := sim.all_tag("sibling")
	ok("Two starting siblings have Bold and Gentle traits", sibs.size() == 2 and sibs[0].nature == "bold" and sibs[1].nature == "gentle", str(sibs.map(func(s): return s.nature)))
	ok("Bold and Gentle siblings have distinct coats and scales", sibs[0].col != sibs[1].col and sibs[0].scale > sibs[1].scale)

	# 2. Weighty baby inertia & sharp-turn tumble
	p.prev_yaw = p.yaw
	sim.input_f = 1.0
	sim.input_run = true
	for i in 18:
		sim.tick(0.033)
	var spd_run := Vector2(p.mvx, p.mvy).length()
	ok("Baby accelerates smoothly with momentum", spd_run > 7.0, "spd=%.2f" % spd_run)
	# Stop input and verify residual braking slide
	sim.input_f = 0.0
	sim.input_run = false
	sim.tick(0.033)
	var spd_brake := Vector2(p.mvx, p.mvy).length()
	ok("Baby has weighty braking momentum instead of instant stop", spd_brake > 1.0 and spd_brake < spd_run, "brake=%.2f" % spd_brake)

	# Sprint and whip yaw sharply -> clumsy baby tumble!
	sim.input_f = 1.0
	sim.input_run = true
	p.tumble_cd = 0.0
	p.tumble_t = 0.0
	for i in 18:
		sim.tick(0.033)
	var tumbled := false
	for i in 16:
		p.yaw += 0.22   # ~6.6 rad/s sharp turn while sprinting
		sim.tick(0.033)
		if p.tumble_t > 0.0:
			tumbled = true
			break
	ok("Sharp sprint turn triggers clumsy baby tumble", tumbled and p.tumble_cd > 0.0, "tumble_t=%.2f" % p.tumble_t)
	sim.input_f = 0.0
	sim.input_run = false
	for i in 30:
		sim.tick(0.033)
	ok("Baby recovers smoothly onto feet after tumble", p.tumble_t <= 0.0)

	# 3. Explore together verb (carry key on sibling)
	var s0: Ent = sibs[0]
	s0.x = p.x + cos(p.yaw) * 7.0
	s0.y = p.y + sin(p.yaw) * 7.0
	s0.job = "idle"; s0.state = "wander"
	var v1 := sim.verbs()
	var has_explore := false
	for v in v1:
		if v.k == "carry" and v.label == "Explore together":
			has_explore = true
			v.act.call()
			break
	ok("Looking at sibling offers 'Explore together' verb", has_explore and s0.escort_t > sim.time)

	# 4. Play-pounce verb (crouch + look at sibling)
	p.crouch = true
	var bond_before := float(sim.F.get("family_bond", 0.0))
	var v2 := sim.verbs()
	var has_pounce := false
	for v in v2:
		if v.k == "interact" and v.label == "Play-pounce!":
			has_pounce = true
			v.act.call()
			break
	ok("Crouching near sibling offers 'Play-pounce!' and rewards bond", has_pounce and not p.crouch and float(sim.F.get("family_bond", 0.0)) > bond_before)

	# 5. Food-sharing micro-choice ("Let your sibling eat first")
	var c := sim.carcass(p.x + cos(p.yaw) * 5.0, p.y + sin(p.yaw) * 5.0, 40.0, "thesc")
	s0.x = p.x - sin(p.yaw) * 18.0; s0.y = p.y + cos(p.yaw) * 18.0
	s0.food = 45.0; s0.job = "idle"; s0.escort_t = 0.0
	sibs[1].food = 95.0; sibs[1].x = p.x - cos(p.yaw) * 20.0; sibs[1].y = p.y - sin(p.yaw) * 20.0
	sim.look_e = null
	var bond_before_share := float(sim.F.get("family_bond", 0.0))
	var v3 := sim.verbs()
	var has_share := false
	for v in v3:
		if v.k == "carry" and v.label == "Let your sibling eat first":
			has_share = true
			v.act.call()
			break
	ok("Carcass with hungry sibling offers 'Let your sibling eat first'", has_share and s0.job == "eat" and s0.share_thanks and float(sim.F.get("family_bond", 0.0)) > bond_before_share,
		"share=%s job=%s verbs=%s" % [str(has_share), s0.job, str(v3.map(func(v): return v.label))])

	# 6. Gentle sibling checks on hurt player automatically
	var s1: Ent = sibs[1]
	s1.x = p.x + 25.0; s1.y = p.y; s1.job = "idle"; s1.nuz_t = 0.0
	p.hp = 60.0; p.crouch = false; p.eating = null
	sim.tick(0.05)
	ok("Gentle sibling automatically comes to nuzzle hurt player", s1.cuddle > sim.time and p.hp > 60.0)

	Story.clear_save(false)
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
