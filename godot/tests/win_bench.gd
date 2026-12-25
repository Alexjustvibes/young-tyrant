extends SceneTree
## Script time per frame in a real window, next to a herd, with parts switched off in turn.
var main: Node
var f := 0
var phase := 0
var acc := 0.0
var n := 0
var lines: Array[String] = []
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
	if f < 320: return
	sim.p.hp = 100
	acc += Performance.get_monitor(Performance.TIME_PROCESS) * 1000
	n += 1
	if n < 60: return
	var names := ["everything", "game loop paused", "loop on, 3D world hidden", "loop on, sound muted"]
	lines.append("%-34s %.1f ms, fps %d" % [names[phase], acc / n, Engine.get_frames_per_second()])
	acc = 0; n = 0
	phase += 1
	match phase:
		1: main.set_process(false)
		2:
			main.set_process(true)
			main.view.world.visible = false
		3:
			main.view.world.visible = true
			main.sfx.set_muted(true)
		4:
			for l in lines: print(l)
			var meshes := 0
			var nodes := 0
			var views := 0
			for e in sim.ents:
				if not e.view: continue
				views += 1
				for c in e.view.find_children("*", "Node3D", true, false):
					nodes += 1
					if c is MeshInstance3D: meshes += 1
			print("%d animals drawn: %d nodes, %d mesh pieces (%.0f pieces each)" % [views, nodes, meshes, float(meshes) / maxi(1, views)])
			var t0 := Time.get_ticks_usec()
			for i in 20:
				for e in sim.ents: main.view.draw_ent(e, i * .016, .016)
			print("draw_ent in a window %.1f ms a frame" % ((Time.get_ticks_usec() - t0) / 20000.0))
			print("all mesh pieces in the scene: %d" % root.find_children("*", "MeshInstance3D", true, false).size())
			quit(0)
