extends SceneTree
## Where a frame's script time goes, next to a herd. godot --headless --path godot --script res://tests/frame_bench.gd
var main: Node
var f := 0
func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)
func _step() -> void:
	f += 1
	var sim: Sim = main.sim
	if f == 2: main.begin(586453295)
	if sim.seed != 586453295 or main.hud.loading.visible: return
	if sim.mode == "chapter": sim.chap_end = 0
	if sim.mode == "hatch": main.skip_opening()
	if sim.mode != "play" or f < 200: return
	if f == 200:
		var best: Ent = null
		for e in sim.ents:
			if e.sp == "edmonto" and not e.dead and (best == null or Sim.dist(e, sim.p) < Sim.dist(best, sim.p)): best = e
		sim.p.x = best.x - 120
		sim.p.y = best.y
		return
	if f < 260: return
	var n := 60
	var tt := { render = 0, tick = 0, verbs = 0, refresh = 0, track = 0, bits = 0 }
	for i in n:
		var t := Time.get_ticks_usec()
		main.view.render(i * .016, .016)
		tt.render += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		sim.tick(.016)
		tt.tick += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		var pr := sim.verbs()
		tt.verbs += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		sim.track_at()
		tt.track += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		main.hud.refresh(pr, "", false, false)
		tt.refresh += Time.get_ticks_usec() - t
		t = Time.get_ticks_usec()
		main.view.step_bits(.016)
		tt.bits += Time.get_ticks_usec() - t
	var views := 0
	for e in sim.ents:
		if e.view: views += 1
	print("%d animals drawn" % views)
	for k: String in tt: print("  %-8s %.2f ms" % [k, tt[k] / 1000.0 / n])
	# render, piece by piece
	var t0 := Time.get_ticks_usec()
	for i in n:
		for e in sim.ents: main.view.draw_ent(e, i * .016, .016)
	print("  draw_ent all %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0 / n))
	t0 = Time.get_ticks_usec()
	for i in n: main.view._scene_light(.016)
	print("  light %.2f ms" % ((Time.get_ticks_usec() - t0) / 1000.0 / n))
	quit(0)
