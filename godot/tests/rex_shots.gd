extends SceneTree
## Puts the feathered rex through every state in the real world, measures its feet and frame time, saves pictures.
## godot --path godot --script res://tests/rex_shots.gd -- <folder>
var main: Node
var f := 0
var out := ""
var e: Ent
var case := -1
var n := 0
var base := Vector2.ZERO
var CASES: Array = Array(OS.get_environment("REX_CASES").split(",")) if OS.has_environment("REX_CASES") else ["idle", "look", "walk", "run", "stalk", "crouch", "bite", "tail", "charge", "nip", "roar", "eat", "drink", "rest", "carry", "chicks", "blind", "dead", "far", "close"]
func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)
func snap(name: String) -> void:
	root.get_texture().get_image().save_png(out.path_join("rex_" + name + ".png"))
func clear(e2: Ent) -> void:
	e2.mv = null; e2.nip = null; e2.moving = false; e2.running = false; e2.creep = false; e2.state = "wander"; e2.job = "idle"; e2.act = ""; e2.carrying = false; e2.head_t = 0; e2.mood = 0; e2.roar_t = -99; e2.voice_t = -99
func _step() -> void:
	f += 1
	var sim: Sim = main.sim
	if f == 2: main.begin(586453295)
	if sim.seed != 586453295 or main.hud.loading.visible: return
	if sim.mode == "chapter": sim.chap_end = 0
	if sim.mode == "hatch": main.skip_opening()
	if sim.mode != "play" or f < 150: return
	main.stop = 1e9
	if e == null:
		e = sim.find_tag("mother")
		main.set_process(false); main.set_process_input(false); main.set_process_unhandled_input(false)   # this script draws each frame itself
		sim.p.growth = 100
		sim.time = Sim.DAY * .42
		var best := 1e9   # somewhere open and level
		for ty in range(20, View.H - 20, 3):
			for tx in range(20, View.W - 20, 3):
				if sim.w.t[ty * View.W + tx] != WorldGen.FLATS: continue
				var a: float = main.view.height_at(tx * 16.0, ty * 16.0)
				var worst := 0.0
				for q in 12: worst = maxf(worst, absf(main.view.height_at(tx * 16.0 + cos(q) * 70, ty * 16.0 + sin(q) * 70) - a))
				if worst < best:
					best = worst; base = Vector2(tx * 16.0, ty * 16.0)
		for o in sim.ents:
			if o != e and Vector2(o.x, o.y).distance_to(base) < 400: o.x += 1200
		sim.p.x = base.x; sim.p.y = base.y
		sim.p.yaw = 0; sim.p.pitch = -.06
		print("level ground, uneven by %.2f m" % best)
		n = 999
	n += 1
	var k: String = CASES[case] if case >= 0 else ""
	if n > 75:
		case += 1; n = 0
		if case >= CASES.size(): quit(0); return
		k = CASES[case]
		clear(e)
		e.x = base.x + 44; e.y = base.y; e.dir = PI * .62; e.scale = 1.0
		match k:
			"look": e.head_t = sim.time + 9
			"walk", "run", "stalk": e.dir = PI / 2; e.y = base.y - {walk = 7, run = 30, stalk = 5}[k]
			"bite": e.dir = PI * .8; e.mv = { m = Rules.MOVES.trex[0], t = 0.0, ph = 0, hit = false }
			"tail": e.dir = -.3; e.mv = { m = Rules.MOVES.trex[1], t = 0.0, ph = 0, hit = false }
			"charge": e.x += 30; e.dir = PI * .9; e.mv = { m = Rules.MOVES.trex[2], t = 0.0, ph = 0, hit = false }
			"nip": e.nip = { t = 0.0 }
			"roar": sim.say("roar", e)
			"eat": e.state = "eat"
			"drink": e.act = "drink"
			"rest": e.act = "rest"
			"carry": e.carrying = true
			"chicks":
				e.x += 6
				for i in 3:
					var c := sim.ent("trex", base.x + 16, base.y - 6 + i * 6, { tag = "chick", scale = .11, col = "#947c58", job = "idle" })
					c.dir = PI * (.5 + .3 * i); sim.ents.append(c)
			"blind": main.view.drop_view(e); e.milky = true; e.col = ""; e.dir = PI * .75; e.x = base.x + 34
			"dead":
				for i in range(sim.ents.size() - 1, -1, -1):
					if sim.ents[i].tag == "chick": sim.ents[i].dead = true
				e.x += 900
				var c := sim.ent("carcass", base.x + 44, base.y, { meat = 800.0, max_meat = 800.0, born = sim.time - 5, label = "x", of = { sp = "trex", col = "#4e4032", scale = 1.0 } })
				c.dir = PI * .6; sim.ents.append(c)
			"far":
				for o in sim.ents: if o.sp == "carcass": o.dead = true
				e.x = base.x + 190; e.dir = PI * .5
			"close": e.x = base.x + 21; e.y = base.y - 15; e.dir = PI * .56
	var dt := .033
	sim.p.x = base.x; sim.p.y = base.y; sim.p.yaw = 0; sim.p.pitch = -.6 if k == "chicks" else -.06
	match k:
		"walk": e.moving = true; e.y += 6.0 * dt
		"run": e.moving = true; e.running = true; e.y += 26.0 * dt
		"stalk": e.moving = true; e.creep = true; e.y += 4.4 * dt
		"crouch": e.creep = true
		"nip":
			if e.nip != null:
				e.nip.t += dt
				if e.nip.t > .8: e.nip = null
		"bite", "tail", "charge":
			if e.mv != null:
				e.mv.t += dt
				if e.mv.ph == 0 and e.mv.t >= e.mv.m.wind: e.mv.ph = 1; e.mv.t = 0.0
				elif e.mv.ph == 1:
					if k == "charge":
						e.moving = true; e.running = true
						e.x += cos(e.dir) * 26 * dt; e.y += sin(e.dir) * 26 * dt
						if e.mv.t > .7: e.mv.hit = true; e.mv.ph = 2; e.mv.t = 0.0; e.moving = false; e.running = false
					elif e.mv.t >= e.mv.m.act: e.mv.ph = 2; e.mv.t = 0.0
				elif e.mv.ph == 2 and e.mv.t > e.mv.m.rec: e.mv = null
	main.view.render(sim.time + n * dt, dt)
	var at: int = { bite = 20, tail = 20, charge = 41, nip = 21, roar = 28, eat = 40, run = 36 }.get(k, 60)
	if n == at + 1:
		snap(k)
		var r = e.rig
		if r is RexRig: print("%-7s clip %-10s at %.2f s, x%.2f, ground %.2f m/s, fps %d" % [k, r.clip, r.ap.current_animation_position, r.ap.speed_scale, r._v, Engine.get_frames_per_second()])
