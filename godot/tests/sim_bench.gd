extends SceneTree
## Where a simulation tick spends its time. godot --headless --path godot --script res://tests/sim_bench.gd

func _initialize() -> void:
	var sim := Sim.new()
	sim.new_life(1)
	var dt := 1.0 / 60.0
	for i in 600: sim.tick(dt)   # settle in
	var parts := { think_near = 0, think_far = 0, trail = 0, director = 0, player = 0, whole = 0 }
	var near_n := 0
	var n := 1200
	for i in n:
		var t0 := Time.get_ticks_usec()
		sim.tick(dt)
		parts.whole += Time.get_ticks_usec() - t0
	# the same work again, piece by piece
	for i in n:
		var t := Time.get_ticks_usec()
		sim.update_player(dt)
		parts.player += Time.get_ticks_usec() - t
		for e: Ent in sim.ents.duplicate():
			if e.dead: continue
			t = Time.get_ticks_usec()
			sim.step_trail(e)
			parts.trail += Time.get_ticks_usec() - t
			var far: bool = Sim.dist(e, sim.p) > 900 and not sim.kin(e)
			t = Time.get_ticks_usec()
			if far:
				e.acc += dt
				if e.acc >= 0.5:
					sim.think(e, e.acc)
					e.acc = 0
				parts.think_far += Time.get_ticks_usec() - t
			else:
				near_n += 1
				sim.think(e, dt)
				parts.think_near += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		sim.director(dt)
		parts.director += Time.get_ticks_usec() - t
	print("%d animals, %d near on average" % [sim.ents.size(), near_n / n])
	for k: String in parts: print("  %-10s %.3f ms per tick" % [k, parts[k] / 1000.0 / n])
	quit(0)
