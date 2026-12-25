extends SceneTree
## Plays the real game in a window and saves screenshots, to look at what it draws.
## godot --path godot --script res://tests/shots.gd -- <folder>

var main: Node
var frame := 0
var phase := "title"
var out := ""
var shots: Array = []

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0] if OS.get_cmdline_user_args().size() else "user://"
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)

func key(k: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.physical_keycode = k
	ev.keycode = k
	ev.pressed = down
	Input.parse_input_event(ev)

func perf() -> String:
	return "draw calls %d, objects %d, process %.1f ms, physics %.1f ms" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000]

func drawn(sim: Sim) -> int:
	var n := 0
	for e in sim.ents:
		if e.view: n += 1
	return n

func snap(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(out.path_join(name + ".png"))
	print("saved ", name)

func _step() -> void:
	frame += 1
	var sim: Sim = main.sim
	match phase:
		"title":
			if sim.w == null or sim.mode != "title" or frame < 40: return
			snap("01_title")
			main.on_begin("586453295")
			phase = "loading"
			frame = 0
		"loading":
			if sim.seed != 586453295 or main.hud.loading.visible: return
			phase = "egg"
			frame = 0
		"egg":
			if sim.mode == "chapter" and frame == 60: snap("02_chapter")
			if sim.mode == "chapter" and frame > 70: sim.chap_end = 0
			if sim.mode == "hatch":
				if frame == 100: snap("03_egg")
				if frame > 100 and frame % 20 == 0: main.hatch_push()
				if frame == 150: snap("04_egg_cracking")
				if frame == 160: main.skip_opening()
			if sim.mode == "play":
				phase = "out"
				frame = 0
		"out":
			if frame == 90: snap("05_hatched")
			if frame == 92: print("hatched at %.0f, %.0f, fps %d" % [sim.p.x, sim.p.y, Engine.get_frames_per_second()])
			if frame == 100: sim.p.yaw += PI * .6
			if frame == 130: snap("06_turned")
			if frame == 141: key(KEY_W, true)
			if frame > 140 and frame < 400: sim.p.hp = 100
			if frame == 300: print("fps walking %d, %d animals drawn, %s" % [Engine.get_frames_per_second(), drawn(sim), perf()])
			if frame == 400:
				key(KEY_W, false)
				snap("07_walked")
				print("walked to %.0f, %.0f" % [sim.p.x, sim.p.y])
			if frame == 410: main._sniff()
			if frame == 440: snap("08_sniff")
			if frame == 470: main.toggle_map()
			if frame == 480: snap("09_map")
			if frame == 485: main.toggle_map()
			if frame == 490:
				sim.time = Sim.DAY * 1.0 + Sim.DAY * .73   # dusk
			if frame == 520: snap("10_dusk")
			if frame == 530: sim.time = Sim.DAY * 2.0 + Sim.DAY * .02
			if frame == 560: snap("11_night")
			if frame == 570:
				sim.time = Sim.DAY * 2.0 + Sim.DAY * .45
				var best: Ent = null
				for e in sim.ents:
					if e.sp == "edmonto" and not e.dead and (best == null or Sim.dist(e, sim.p) < Sim.dist(best, sim.p)): best = e
				if best:
					sim.p.x = best.x - 120
					sim.p.y = best.y
					sim.p.yaw = 0
					sim.p.pitch = .05
			if frame == 610:
				snap("12_herd")
				print("fps at the herd %d, %d animals drawn, %s" % [Engine.get_frames_per_second(), drawn(sim), perf()])
			if frame == 620: quit(0)
