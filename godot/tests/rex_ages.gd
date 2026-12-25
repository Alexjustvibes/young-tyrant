extends SceneTree
## The young rexes in the real world: each age through its clips, then one growing up on and off screen.
## godot --path godot --script res://tests/rex_ages.gd -- <folder for pictures>
const POSES := ["line", "idle", "walk", "run", "stalk", "nip", "roar", "eat", "drink", "rest", "dead"]
const WANT := { idle = "idle", walk = "walk", run = "run", stalk = "stalk", nip = "headbutt", roar = "roar", eat = "eat", drink = "drink", rest = "rest" }
var main: Node
var out := ""
var f := 0
var n := 999
var at := -1
var plan: Array[Dictionary] = []
var base := Vector2.ZERO
var e: Ent
var bad := 0
var extra: Array[Ent] = []
func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	plan.append({ k = "line", s = 1.0 })
	plan.append({ k = "face", s = .40 })
	for s: float in [.11, .40]:
		for k: String in POSES.slice(1): plan.append({ k = k, s = s })
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)
func expect(ok: bool, what: String) -> void:
	if not ok: bad += 1
	print(("ok   " if ok else "FAIL ") + what)
func level() -> void:
	var best := 1e9
	for ty in range(20, View.H - 20, 3):
		for tx in range(20, View.W - 20, 3):
			if main.sim.w.t[ty * View.W + tx] != WorldGen.FLATS: continue
			var a: float = main.view.height_at(tx * 16.0, ty * 16.0)
			var worst := 0.0
			for q in 12: worst = maxf(worst, absf(main.view.height_at(tx * 16.0 + cos(q) * 70, ty * 16.0 + sin(q) * 70) - a))
			if worst < best: best = worst; base = Vector2(tx * 16.0, ty * 16.0)
func add(s: float, x: float, y: float, dir: float) -> Ent:
	var c: Ent = main.sim.ent("trex", base.x + x, base.y + y, { tag = "chick", scale = s, col = "#86704e", job = "idle" })
	c.dir = dir
	main.sim.ents.append(c)
	extra.append(c)
	return c
func _step() -> void:
	f += 1
	var sim: Sim = main.sim
	if f == 2: main.begin(586453295)
	if sim.seed != 586453295 or main.hud.loading.visible: return
	if sim.mode == "chapter": sim.chap_end = 0
	if sim.mode == "hatch": main.skip_opening()
	if sim.mode != "play" or f < 150: return
	main.stop = 1e9
	if base == Vector2.ZERO:
		main.set_process(false); main.set_process_input(false); main.set_process_unhandled_input(false)
		sim.time = Sim.DAY * .42
		level()
		for o in sim.ents: if Vector2(o.x, o.y).distance_to(base) < 400: o.x += 1200
	var dt := .033
	n += 1
	if n > 62:
		n = 0; at += 1
		for c in extra: c.dead = true; c.x += 5000; main.view.drop_view(c); sim.ents.erase(c)
		extra.clear()
		if at >= plan.size(): grow(); return
		var c0: Dictionary = plan[at]
		var s: float = c0.s
		if c0.k == "line":
			sim.p.growth = 60
			for q: Array in [[.11, 20, -11], [.22, 23, -5.5], [.40, 28, 2.5], [1.0, 48, 14]]: add(q[0], q[1], q[2], PI * .62)
		else:
			sim.p.growth = clampf((s * .9 - .08) / .92 * 100, 2, 100)
			if c0.k == "face": sim.p.growth = 30
			var step: float = { walk = 2.0, run = 6.0, stalk = 1.1 }.get(c0.k, 0.0) * sqrt(s) * .9 / View.M
			if c0.k == "dead":
				var c: Ent = sim.ent("carcass", base.x + 44 * s, base.y, { meat = 60.0, max_meat = 60.0, born = sim.time - 5, label = "x", of = { sp = "trex", col = "#86704e", scale = s } })
				c.dir = PI * .6; sim.ents.append(c); extra.append(c)
			else:
				e = add(s, (22 if c0.k == "face" else 40) * s, -step * 1.6, PI * .5 if step > 0 else PI * .66)
				e.set_meta("step", step)
				match c0.k:
					"nip": e.nip = { t = 0.0 }
					"roar": sim.say("roar", e)
					"eat": e.state = "eat"
					"drink": e.act = "drink"
					"rest": e.act = "rest"
	var c1: Dictionary = plan[at]
	sim.p.x = base.x; sim.p.y = base.y; sim.p.yaw = 0; sim.p.pitch = -.10
	if c1.k in ["walk", "run", "stalk"]:
		e.moving = true; e.running = c1.k == "run"; e.creep = c1.k == "stalk"
		e.y += float(e.get_meta("step")) * dt
	main.view.render(sim.time + n * dt, dt)
	var when: int = { nip = 17, roar = 24, eat = 34, run = 44, walk = 44, stalk = 50 }.get(c1.k, 58)
	if n == when + 1:
		root.get_texture().get_image().save_png(out.path_join("%s_%s.png" % [c1.k, "all" if c1.k == "line" else "chick" if c1.s < .2 else "youngster"]))
		if WANT.has(c1.k):
			var r: RexRig = e.rig
			var want := "chick" if c1.s < .2 else "youngster"
			var note := ""
			var ok: bool = r.form == want and r.clip == WANT[c1.k]
			if c1.k in ["walk", "run", "stalk"]:
				var match_ := r._v / (r.ap.speed_scale * float(r.stride[r.clip]) * float(c1.s))
				note = ", feet against ground x%.2f, clip speed x%.2f" % [match_, r.ap.speed_scale]
				ok = ok and absf(match_ - 1) < .06
			expect(ok, "%s %s plays %s%s" % [r.form, c1.k, r.clip, note])
func grow() -> void:
	process_frame.disconnect(_step)
	var sim: Sim = main.sim
	sim.p.growth = 60
	for case: Array in [["in view", 30.0], ["behind you", -40.0]]:
		var c := add(.24, case[1], 0, PI * .6)
		var seen: Array[String] = []
		var s := .24
		while s < .75:
			c.scale = s
			main.view.render(sim.time + s, .033)
			var fm: String = (c.rig as RexRig).form
			if seen.is_empty() or not seen[-1].begins_with(fm): seen.append("%s from %.3f" % [fm, s])
			s += .005
		expect(seen.size() == 3, "growing up %s: %s" % [case[0], ", ".join(seen)])
	print("ALL PASSED" if bad == 0 else "%d FAILED" % bad)
	quit(bad)
