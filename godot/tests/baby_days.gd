extends SceneTree
## A baby's days in numbers: how near the big animals come, how often something attacks, what your mother does with her time,
## and whether she comes when called. No graphics needed.   -- <seed> [far]: far, and you wander off instead of staying home
class Quiet extends SimUI:
	var said: Array[String] = []
	func toast(t: String) -> void: said.append(t)
func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var s := Sim.new()
	var ui := Quiet.new()
	s.ui = ui
	s.new_life(int(a[0]) if a.size() else 4242)
	s.mode = "play"
	s.chap_q.clear()
	s.F.out_t = s.time
	s.F.thief = {}
	var roams := a.size() > 1
	var n := s.nest_pos()
	var m := s.find_tag("mother")
	s.off_to_hunt(m, Vector2(m.x, m.y) + Vector2(120, 0))
	var near := {}
	var mind := {}
	var jobs := {}
	var attacks := 0
	var fighting := false
	var meals: Array = []
	var was := ""
	var trips: Array = []
	var r := RandomNumberGenerator.new()
	r.seed = 5
	var mins := 0.0
	for e in s.ents:
		if s.kin(e) or e.sp == "carcass" or e.swimmer: continue
		near[e.sp] = minf(near.get(e.sp, 1e9), Vector2(e.x, e.y).distance_to(n))
	var i := 0
	while s.time < Sim.DAY * 2.0 and not s.p.dead:
		i += 1
		if roams:
			if i % 200 == 0: s.p.yaw = r.randf() * TAU
			s.input_f = 1.0 if not s.night else 0.0
			var off := Vector2(s.p.x, s.p.y) - n
			if off.length() > 450: s.p.yaw = (-off).angle()
		s.p.food = maxf(s.p.food, 60); s.p.water = maxf(s.p.water, 60); s.p.hp = maxf(s.p.hp, 60)
		s.tick(.05)
		if m.dead: break
		jobs[m.job + ("" if m.job != "idle" else ":" + m.doing)] = jobs.get(m.job + ("" if m.job != "idle" else ":" + m.doing), 0.0) + .05
		if was == "return" and m.job == "idle": meals.append(int(s.time - Sim.DAY * .33))
		if m.job == "fetch" and was != "fetch": trips.append(int(s.time - Sim.DAY * .33))
		was = m.job
		var hit: Array = []
		for e in s.ents:
			if e.dead: continue
			if e.state == "fight" and e.target == s.p: hit.append(e.sp)
			if i % 20 == 0 and not s.kin(e) and e.sp != "carcass" and not e.swimmer: mind[e.sp] = minf(mind.get(e.sp, 1e9), Vector2(e.x, e.y).distance_to(n))
		if hit.size() and not fighting:
			attacks += 1
			print("  attacked by %s at %d s, %s, %d from the nest" % [hit[0], s.time - Sim.DAY * .33, "night" if s.night else "day", Vector2(s.p.x, s.p.y).distance_to(n)])
		fighting = hit.size() > 0
	print("lived %d s, dead %s, mother dead %s" % [s.time - Sim.DAY * .33, s.p.dead, m.dead])
	print("attacks ", attacks)
	for k: String in near: print("  %-9s starts %4d m, came to %4d m" % [k, near[k] / 4, mind.get(k, 0) / 4])
	print("trips at ", trips, "  food home at ", meals)
	var line := ""
	for k: String in jobs: line += "%s %d  " % [k, jobs[k]]
	print("her time: ", line)
	if not roams and not m.dead:
		for d: float in [300.0, 500.0, 700.0]:
			s.time = Sim.DAY * 2.5
			m.state = "wander"; m.job = "fetch"; m.fpt = null; m.carrying = false; m.job_t = s.time + 500
			var at: Variant = null
			for k in 24:
				var q := n + Vector2(d, 0).rotated(k * .26)
				if s.biome_at(q.x, q.y).walk and not s.in_water(q.x, q.y): at = q; break
			if at == null: continue
			m.x = at.x; m.y = at.y
			s.p.x = n.x; s.p.y = n.y; s.p.hp = 100; s.call_cd = 0
			var t := s.ent("trood", n.x + 25, n.y + 20)
			s.aggro(t, s.p, 60)
			ui.said.clear()
			s.call_out()
			var t0 := s.time
			while s.time < t0 + 60 and not t.dead and t.state == "fight": s.tick(.05); s.p.hp = 100
			print("called her from %d m: job %s, thief of peace %s after %d s, she is %d m away. %s" % [d / 4, m.job, "dead" if t.dead else t.state, s.time - t0, Sim.dist(m, s.p) / 4, ui.said])
			t.dead = true
	quit()
