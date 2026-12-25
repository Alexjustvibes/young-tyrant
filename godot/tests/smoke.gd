extends SceneTree
## Runs the real game scene for a while with scripted input and reports script errors through the log.
## godot --headless --path godot --script res://tests/smoke.gd

var main: Node
var frame := 0
var phase := "title"
var t0 := 0

func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	t0 = Time.get_ticks_msec()
	process_frame.connect(_step)

func _step() -> void:
	frame += 1
	var sim: Sim = main.sim
	if phase == "title":
		if sim.w == null or sim.mode != "title": return
		print("title ready: seed %d, %d animals, %.1f s" % [sim.seed, sim.ents.size(), (Time.get_ticks_msec() - t0) / 1000.0])
		main.on_begin("586453295")
		phase = "loading"
		return
	if phase == "loading":
		if sim.seed != 586453295 or main.hud.loading.visible: return
		print("began: mode %s, chapters queued %s, %.1f s" % [sim.mode, sim.chap_q, (Time.get_ticks_msec() - t0) / 1000.0])
		phase = "play"
		frame = 4
	if sim.mode == "chapter": sim.chap_end = 0
	if sim.mode == "hatch" and frame % 8 == 0:
		main.hatch_push()   # the scene itself: opening_check.gd
		if frame > 60:
			main.skip_opening()
			print("hatched at frame %d: mode %s" % [frame, sim.mode])
	if sim.mode == "play":
		sim.input_f = 1.0 if (frame / 120) % 3 != 2 else 0.0
		sim.p.yaw += 0.01
		if frame % 97 == 0: main.interact()
		if frame % 211 == 0: main._sniff()
		if frame % 53 == 0: main._attack("bite")
		if frame == 400:
			main.toggle_map()
			print("map open: %s" % main.hud.big_map)
		if frame == 430: main.toggle_map()
		if frame == 460:
			main.pause()
			print("paused: %s" % sim.mode)
		sim.p.hp = maxf(sim.p.hp, 40)
	if frame == 470 and sim.mode == "pause":
		main.resume()
		print("resumed: %s" % sim.mode)
	if frame == 700:
		var views := 0
		for e in sim.ents:
			if e.view: views += 1
		print("frame %d: mode %s, day %d, %d animals drawn, prompts %d, %.1f s, fps %d" % [frame, sim.mode, sim.day(), views, main.prompts.size(), (Time.get_ticks_msec() - t0) / 1000.0, Engine.get_frames_per_second()])
		quit(0)
