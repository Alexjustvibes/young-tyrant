extends SceneTree
## Thinking time per species, for nearby animals.
func _initialize() -> void:
	var sim := Sim.new()
	sim.new_life(1)
	var dt := 1.0 / 60.0
	for i in 600: sim.tick(dt)
	var tm := {}
	var cnt := {}
	var n := 600
	for i in n:
		sim.update_player(dt)
		for e: Ent in sim.ents.duplicate():
			if e.dead or Sim.dist(e, sim.p) > 900: continue
			var key := e.sp + ("/" + e.tag if e.tag != "" else "") + ":" + e.state
			var t := Time.get_ticks_usec()
			sim.think(e, dt)
			tm[key] = tm.get(key, 0) + Time.get_ticks_usec() - t
			cnt[key] = cnt.get(key, 0) + 1
	var keys := tm.keys()
	keys.sort_custom(func(a: String, b: String) -> bool: return tm[a] > tm[b])
	for k: String in keys.slice(0, 14): print("  %-28s %6.3f ms/tick  %5.1f µs each  (%d near)" % [k, tm[k] / 1000.0 / n, float(tm[k]) / cnt[k], cnt[k] / n])
	quit(0)
