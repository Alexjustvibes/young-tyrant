extends SceneTree
## Frame time with four rexes in view: the old block-built one, then the feathered one.
## REX_SCALE=.11 measures four chicks up close instead (.4: youngsters).
## Then the headbutt: learned in a play fight, used on prey, counted for the goal. Pictures go to <folder>.
var main: Node
var f := 0
var n := 0
var phase := 0
var t_last := 0
var times: Array[int] = []
var base := Vector2.ZERO
var rexes: Array = []
var out := ""
var size := float(OS.get_environment("REX_SCALE")) if OS.has_environment("REX_SCALE") else 1.0
func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	process_frame.connect(_step)
func ok(what: String, yes: bool) -> void: print("  %s  %s" % ["ok  " if yes else "FAIL", what])
func _step() -> void:
	f += 1
	var sim: Sim = main.sim
	if f == 2: main.begin(586453295)
	if sim.seed != 586453295 or main.hud.loading.visible: return
	if sim.mode == "chapter": sim.chap_end = 0
	if sim.mode == "hatch": main.skip_opening()
	if sim.mode != "play" or f < 150: return
	sim.p.hp = 100
	if rexes.is_empty():
		main.set_process_input(false)
		sim.p.growth = clampf((size - .08) / .92 * 100, 2, 100)
		base = Vector2(sim.p.x, sim.p.y)
		for i in 4:
			var e := sim.ent("trex", base.x + (50 + i * 12) * size, base.y + (-45 + i * 30) * size, { tag = "male", scale = size })
			sim.ents.append(e); rexes.append(e)
	if phase < 4:
		main.stop = 1e9
		sim.p.x = base.x; sim.p.y = base.y; sim.p.yaw = 0; sim.p.pitch = -.05
		if n == 0:
			RexRig.enabled = phase % 2 == 1
			for e: Ent in rexes: main.view.drop_view(e)
			for e: Ent in sim.ents: if e.sp == "trex": main.view.drop_view(e)
			times.clear(); t_last = 0
		n += 1
		for e: Ent in rexes: e.moving = true; e.y += sin(n * .1) * .4 * size
		var now := Time.get_ticks_usec()
		if n > 40 and t_last: times.append(now - t_last)
		t_last = now
		if n < 190: return
		times.sort()
		print("%-9s median %.1f ms, slowest 5%% %.1f ms, draw calls %d, triangles %dk" % ["feathered" if RexRig.enabled else "old", times[times.size() / 2] / 1000.0, times[int(times.size() * .95)] / 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1000])
		if phase == 3: root.get_texture().get_image().save_png(out.path_join("rex_four.png"))
		phase += 1; n = 0
		if phase == 4:
			for e: Ent in rexes: e.dead = true
		return
	n += 1
	match n:
		5:
			sim.p.growth = 30; sim.F.stage = 1; sim.F.claw = 0
			sim.attack("claw")
			ok("not usable before it is learned", sim.last_atk_kind != "claw")
			print("  goal says: ", Rules.goal_label("claw", sim.F))
			var s := sim.ent("trex", sim.p.x + 12, sim.p.y, { tag = "sibling", scale = sim.p_scale(), col = "#7a6448" })
			sim.ents.append(s)
			sim.start_play(s)
			for i in 3: sim.play_hit()
			ok("three nips in a play fight teach it", int(sim.F.claw) == 1)
			print("  goal says: ", Rules.goal_label("claw", sim.F))
			s.x += 400
		40:
			main.stop = 0
			sim.p.yaw = 0; sim.p.crouch = false; sim.p.sta = 100
			var prey := sim.ent("thesc", sim.p.x + 7, sim.p.y, { scale = .6 })
			sim.ents.append(prey)
			var hp := prey.hp
			sim.attack("claw")
			ok("hurts prey (%.0f to %.0f)" % [hp, prey.hp], prey.hp < hp)
			ok("staggers something smaller", prey.stun > sim.time or prey.dead)
			ok("counts for the goal", str(sim.F.goals.get("claw", 0)) == "1")
			print("  goals: ", sim.F.goals, "  stunned: ", prey.stun > sim.time, "  bleeding: ", prey.bleed_t > sim.time)
		44: root.get_texture().get_image().save_png(out.path_join("rex_butt_fx.png"))
		60:
			var m := sim.find_tag("mother")
			sim.F.stage = 0; sim.p.growth = 4
			m.x = sim.p.x + 10; m.y = sim.p.y; m.dir = 0
			main.stop = 1e9
			sim.carry = { by = m, to = Vector2(m.x + 100, m.y), t = 0.0 }
			sim.p.yaw = m.dir
		90:
			root.get_texture().get_image().save_png(out.path_join("rex_held.png"))
			sim.carry = null
			quit(0)
