extends SceneTree
## Plays the opening the way a player gets it, pressing the button when asked, and saves pictures along the way.
## godot --path godot --fixed-fps 24 --script res://tests/story_opening.gd -- <folder>
## env STORY_JUMP=1: skip the stretches between them   STORY_TIME=13: print the time each frame takes from then on (without --fixed-fps)
## env STORY_SEED: which world   STORY_AT: comma-separated times instead of the 14 storyboard frames   STORY_FROM: jump here once out of the egg
var main: Node
var out := ""
var f := 0
var left_at := -1
var spent := 0
var frames := 0
var worst := 0.0
var hold := 0
var last_us := 0
var stills: Array = [2.4, 3.3, 6.7, 14.8, 17.0, 21.6, 24.4, 28.0, 33.8, 36.0, 40.6, 51.4, 59.4, 62.0, 65.3]
var seed_value := 586453295

func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	if OS.has_environment("STORY_SEED"): seed_value = OS.get_environment("STORY_SEED").to_int()
	if OS.has_environment("STORY_AT"): stills = Array(OS.get_environment("STORY_AT").split(",")).map(func(s: String) -> float: return s.to_float())
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)

func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))

func _step() -> void:
	f += 1
	if f == 2: main.begin(seed_value)
	var sim: Sim = main.sim
	if sim.seed != seed_value or main.hud.loading.visible: return
	if sim.mode == "pause": main.resume()                # the window lost focus
	if left_at >= 0:                                     # you have the controls: walk out of the nest
		left_at += 1
		if left_at == 12: snap("play_a")
		if left_at == 40 or left_at == 130:
			var k := InputEventKey.new()
			k.physical_keycode = KEY_W; k.pressed = left_at == 40
			Input.parse_input_event(k)
		if left_at == 44: snap("play_b")
		if left_at == 150:
			snap("play_c")
			print("you are %.1f from the nest; mother %s %.0f away; siblings %s" % [Vector2(sim.p.x, sim.p.y).distance_to(sim.nest_pos()), sim.find_tag("mother").job, Sim.dist(sim.find_tag("mother"), sim.p), sim.all_tag("sibling").map(func(e: Ent) -> String: return "%s %.0f" % [e.job, Sim.dist(e, sim.p)])])
		if left_at > 155: quit(0)
		return
	var o: Opening = main.opening
	if o == null: return
	if frames == 0: print("nest ", sim.scene.nest, " view ", sim.scene.view)
	frames += 1
	if last_us and OS.has_environment("STORY_TIME") and o.T > OS.get_environment("STORY_TIME").to_float():
		var ms := (Time.get_ticks_usec() - last_us) / 1000.0
		spent += 1
		worst = maxf(worst, ms)
		if spent % 120 == 0: print("T %.1f  %.1f ms a frame, worst %.1f" % [o.T, (Time.get_ticks_usec() - get_meta("t0", 0)) / 120000.0, worst]); worst = 0.0
		if spent % 120 == 0 or spent == 1: set_meta("t0", Time.get_ticks_usec())
	last_us = Time.get_ticks_usec()
	if sim.mode == "hatch" and o.T >= Opening.WAIT[mini(3, o.pushes)] and frames % 24 == 0: main.interact()
	if OS.has_environment("STORY_FROM") and o.T > 13.5 and o.T < OS.get_environment("STORY_FROM").to_float(): o.T = OS.get_environment("STORY_FROM").to_float()
	while stills.size() and o.T >= stills[0]:
		hold = frames + 3
		snap("frame_%05.1f" % stills.pop_front())
	if OS.has_environment("STORY_JUMP") and stills.size() and o.T > 13.5 and frames > hold: o.T = maxf(o.T, stills[0] - 1.5)
	if stills.is_empty() and OS.has_environment("STORY_AT"): quit(0)
	elif o.T >= Opening.LEAVE + .95 and stills.is_empty():
		main.interact()
		left_at = 0
		print("handed over: mode ", sim.mode)
