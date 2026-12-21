extends SceneTree
## Cost of the simulation's small helpers.
func bench(label: String, fn: Callable, n: int = 20000) -> void:
	var t := Time.get_ticks_usec()
	for i in n: fn.call()
	print("  %-14s %.2f µs" % [label, float(Time.get_ticks_usec() - t) / n])
func _initialize() -> void:
	var sim := Sim.new()
	sim.new_life(1)
	for i in 300: sim.tick(1.0 / 60.0)
	var e: Ent = null
	for o in sim.ents:
		if o.sp == "edmonto" and not o.leader: e = o
	bench("empty call", func() -> void: pass)
	bench("dist", func() -> void: Sim.dist(e, sim.p))
	bench("chance", func() -> void: sim.chance(0.5))
	bench("biome_at", func() -> void: sim.biome_at(e.x, e.y))
	bench("can_walk", func() -> void: sim.can_walk(e, e.x, e.y))
	bench("size_of", func() -> void: sim.size_of(e))
	bench("kin", func() -> void: sim.kin(e))
	bench("group_of", func() -> void: sim.group_of(e))
	bench("move_to", func() -> void: sim.move_to(e, e.x + 50, e.y, 1.0, 0.016))
	bench("perceive", func() -> void: sim.perceive(e, 300.0, 0.25))
	bench("think", func() -> void: sim.think(e, 0.016))
	quit(0)
