extends SceneTree
## What a player might try while the egg thief is at the nest. No graphics needed.
## godot --headless --path godot --fixed-fps 30 --script res://tests/thief_check.gd
## Add -- a or -- b for half of it: the two can run side by side.
## Real play has a frame every 1/30 s whatever the world's speed; here the frame shrinks with it, so the timer runs as it would.
var main: Node
var fails := 0
func ok(what: String, good: bool, more := "") -> void:
	print(("ok    " if good else "FAIL  ") + what + ("" if good else "   " + more))
	if not good: fails += 1
func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()
func frames(n: int) -> void:
	for i in n: await process_frame
func until(what: Callable, most := 1500) -> bool:
	for i in most:
		if what.call(): return true
		await process_frame
	return false
func fresh(waits := true) -> void:
	main.begin(4242)
	await frames(6)   # it loads first
	await until(func() -> bool:
		if main.sim.mode == "chapter": main.sim.chap_end = 0
		return main.sim.mode == "hatch" and main.opening != null)
	main.skip_opening()
	await until(func() -> bool: return main.opening == null and main.sim.mode == "play")
	if waits: main.sim.F.out_t = main.sim.time - Thief.WAITS - 1
func to_choice() -> bool:
	await until(func() -> bool: return main.thief != null, 200)
	if main.thief == null: return false
	return await until(func() -> bool: return main.thief.choosing())
func key(code: int, down := true) -> void:
	var e := InputEventKey.new()
	e.keycode = code; e.physical_keycode = code; e.pressed = down
	Input.parse_input_event(e)
func click() -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT; e.pressed = down
		Input.parse_input_event(e)
func ends() -> bool: return await until(func() -> bool: return main.thief == null, 900)

func _run() -> void:
	await frames(5)
	var half := "ab" if OS.get_cmdline_user_args().is_empty() else OS.get_cmdline_user_args()[0]
	if "a" in half: await _part_a()
	if "b" in half: await _part_b()
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(fails)

func press_key(k: int) -> void:
	key(k); key(k, false)
func away(yaw_off := PI) -> void:   # 15 m off, looking away (or not)
	var home: Vector2 = main.sim.nest_pos()
	for k in 24:
		var q := home + Vector2(60, 0).rotated(k * .26)
		if main.sim.biome_at(q.x, q.y).walk and not main.sim.in_water(q.x, q.y):
			main.sim.p.x = q.x; main.sim.p.y = q.y
			break
	main.sim.p.yaw = (home - Vector2(main.sim.p.x, main.sim.p.y)).angle() + yaw_off
func alone() -> void:   # as if your mother had just set off
	var m: Ent = main.sim.find_tag("mother")
	main.sim.off_to_hunt(m, Vector2(m.x, m.y))
	m.x = main.sim.nest_pos().x + 420; m.job_t = main.sim.time + 400

func _part_a() -> void:
	# when it comes, and what you find if you were not there
	await fresh(false)
	await frames(40)
	ok("it waits a while after you leave the nest", main.thief == null and main.sim.F.has("out_t") and not main.sim.F.has("thief"))
	alone()
	away(0.0)
	main.sim.F.out_t = main.sim.time - Thief.WAITS - 1
	await frames(20)
	ok("nothing happens while you are watching the nest from outside", main.thief == null and main.sim.F.eggs == 3)
	away()
	main.hud.clear_toasts()
	await frames(5)
	var F: Dictionary = main.sim.F
	ok("if you are away you get no scene", main.thief == null and F.has("thief") and F.thief.way == "away", str(F.get("thief")))
	ok("one egg is gone and one is broken", F.eggs == 1 and F.wrecks.size() == 1 and main.view.wrecks.get_child_count() == 2, str(F.eggs))
	var gap: float = main.sim.scene.eggs[2].distance_to(main.sim.scene.eggs[1])
	ok("the broken one lies beside the empty place", Vector2(F.wrecks[0].x, F.wrecks[0].y).distance_to(main.sim.scene.eggs[1]) < .1 and gap < 3.0, "%.1f" % gap)
	var tr: Array = F.tracks[0]
	ok("its tracks lead away", tr.size() > 15 and Vector2(tr[-1].x, tr[-1].y).distance_to(main.sim.nest_pos()) > 100)
	main.sim.p.x = main.sim.nest_pos().x; main.sim.p.y = main.sim.nest_pos().y
	await frames(60)
	ok("and it does not come again", main.thief == null and F.eggs == 1)
	# running
	await fresh()
	alone()
	ok("if you are there it comes, and offers the choice", await to_choice())
	var t: Thief = main.thief
	ok("your mother is out of sight but in earshot", t.mom != null and Sim.dist(t.mom, main.sim.p) > 280 and Sim.dist(t.mom, main.sim.p) < Sim.EARSHOT)
	await frames(12)
	ok("the world slows down", Engine.time_scale < .2, str(Engine.time_scale))
	var was := t.left
	main.pause()
	await frames(30)
	ok("pausing stops the timer and the slow motion", main.sim.mode == "pause" and absf(t.left - was) < .1 and Engine.time_scale == 1.0)
	main.resume()
	await frames(4)
	ok("and the choice is still there afterwards", t.choosing() and main.sim.mode == "scene")
	press_key(KEY_SHIFT)
	await frames(3)
	ok("Shift runs", t.way == "run")
	click()
	await frames(2)
	ok("you cannot change your mind", t.way == "run")
	await until(func() -> bool: return t.handing >= 0)
	F = main.sim.F
	ok("one egg is gone, and it is remembered", F.eggs == 2 and F.thief.egg_lost and F.thief.choice == "run", str(F.eggs))
	ok("you are back in control at full speed", main.sim.mode == "play" and Engine.time_scale == 1.0)
	ok("the scene puts itself away", await ends())
	# and it is back the next night
	var at: float = F.get("thief_at", 0.0)
	var part := fposmod(at / Sim.DAY, 1.0)
	ok("it is due the next night", at > main.sim.time + 40 and at - main.sim.time < Sim.DAY * 1.2 and (part > .78 or part < .22), "%.2f in %.0f s" % [part, at - main.sim.time])
	main.sim.time = at - 44
	main.sim.p.x = main.sim.scene.me.x; main.sim.p.y = main.sim.scene.me.y
	await frames(8)
	var m: Ent = main.sim.find_tag("mother")
	ok("your mother goes hunting that night", m.job == "fetch", m.job)
	m.x = main.sim.nest_pos().x + 420; m.job_t = main.sim.time + 400
	main.sim.time = at + 1
	ok("and it comes back", await until(func() -> bool: return main.thief != null, 200), "job %s fight %s busy %s" % [m.job, main.sim.in_fight(), main.sim.p.busy])
	if main.thief:
		await until(func() -> bool: return main.thief.choosing())
		t = main.thief
		await until(func() -> bool: return Thief.LIMIT - t.left > .5)
		t.choose("attack")
		await until(func() -> bool: return t.handing >= 0)
		ok("this time you can stop it", F.eggs == 2 and not F.has("thief_at"), str(F.eggs))

func _part_b() -> void:
	# starting again in the middle of it
	await fresh()
	alone()
	ok("the choice comes up again", await to_choice())
	await frames(8)
	main.begin(77)
	await frames(3)
	ok("a new life in the middle of it starts clean", main.thief == null and Engine.time_scale == 1.0 and not main.sim.F.has("wrecks"))
	# fighting, with a press too early
	await fresh()
	alone()
	press_key(KEY_SHIFT); press_key(KEY_V); click()
	await to_choice()
	var t: Thief = main.thief
	if t == null:
		ok("the scene starts after a restart", false, "%s out %s time %.0f" % [main.sim.mode, main.sim.F.get("out_t"), main.sim.time])
		return
	click()
	await frames(1)
	ok("a press in the first instant does not count", t.way == "wait")
	main.pad_on = true
	await until(func() -> bool: return Thief.LIMIT - t.left > .5)
	ok("a controller shows its own buttons", (t.cards.run.get_meta("key") as Label).text == "L2" and (t.cards.attack.get_meta("key") as Label).text == "R2" and (t.cards.call.get_meta("key") as Label).text == "△")
	click()
	await frames(3)
	ok("a click fights", t.way == "fight")
	await until(func() -> bool: return t.B > 2.0)
	var from: Array = t.sibs.map(func(s: Ent) -> float: return Sim.dist(s, t.it))
	await until(func() -> bool: return t.B > 3.6)
	var to: Array = t.sibs.map(func(s: Ent) -> float: return Sim.dist(s, t.it))
	ok("your siblings go for it and are thrown off", t.sibs.size() == 2 and to[0] > 5.0 and to[1] > 5.0, "%s %s" % [from, to])
	await until(func() -> bool: return t.handing >= 0)
	ok("the egg is saved, you are hurt, and it gets away", main.sim.F.eggs == 3 and main.sim.p.hp < 70 and main.sim.p.hp > 0 and not t.it.dead and not main.sim.F.has("thief_at"), str(main.sim.p.hp))
	var near := 99.0
	for i in 240:   # you stand still for eight seconds, and they come over
		await process_frame
		if i < 30: continue
		for s: Ent in main.sim.all_tag("sibling"):
			var f := Vector2(cos(s.dir), sin(s.dir))
			var by := Vector2(main.sim.p.x - s.x, main.sim.p.y - s.y)
			near = minf(near, (by - f * clampf(by.dot(f), -2.0, 2.2)).length() * View.M)
	ok("nobody walks into your eyes afterwards", near > .25, "%.2f m" % near)
	# calling
	await fresh()
	alone()
	await to_choice()
	t = main.thief
	await until(func() -> bool: return Thief.LIMIT - t.left > .5)
	press_key(KEY_V)
	await frames(3)
	ok("V calls your mother", t.way == "call")
	await until(func() -> bool: return t.B > 1.2)
	ok("it has the egg before she is there", t.held > .3 and Sim.dist(t.mom, t.it) > 100, "%.1f %.0f" % [t.held, Sim.dist(t.mom, t.it)])
	await until(func() -> bool: return t.handing >= 0)
	ok("she kills it, and the egg is smashed", t.it.dead and main.sim.F.eggs == 2 and main.sim.F.wrecks.size() == 1 and main.sim.F.thief.egg_lost, str(main.sim.F.eggs))
	ok("she stays with you", Sim.dist(t.mom, main.sim.p) < 60 and not t.mom.dead and main.sim.p.hp > 90)
	ok("and its body lies there", main.sim.ents.any(func(e: Ent) -> bool: return e.sp == "carcass" and not e.dead and e.of.get("sp") == "trood" and Sim.dist(e, main.sim.p) < 60))
	# doing nothing
	await fresh()
	alone()
	await to_choice()
	t = main.thief
	var began := t.life
	await until(func() -> bool: return t.way != "wait")
	ok("doing nothing is a choice too", t.way == "froze" and t.picked == "freeze" and absf(t.life - began - Thief.LIMIT) < .3, "%s %.2f" % [t.way, t.life - began])
	await until(func() -> bool: return t.handing >= 0)
	ok("then your sibling is the one who is hurt", main.sim.F.thief.has("hurt") and main.sim.F.eggs == 3)
	await fresh()
	alone()
	for e: Ent in main.sim.ents:
		if e.tag in ["sibling", "mother"]: e.dead = true; e.tag = ""
	await to_choice()
	t = main.thief
	ok("with your mother dead there is no one to call", t != null and not (t.cards.call as Control).visible)
	if t == null: return
	await until(func() -> bool: return t.handing >= 0)
	ok("with no siblings left it still works", main.sim.F.eggs == 2 and t.way == "froze", "%s eggs %d" % [t.way, main.sim.F.eggs])
