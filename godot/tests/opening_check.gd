extends SceneTree
## Tries what a player might do during the opening: mash the button, pause, look about, start again halfway, skip.
## godot --headless --path godot --fixed-fps 30 --script res://tests/opening_check.gd
var main: Node
var f := 0
var stage := 0
var mark := 0
var held_t := 0.0
var bad := 0
func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)
func say(ok: bool, what: String) -> void:
	print("ok    " if ok else "WRONG ", what)
	if not ok: bad += 1
func key(code: int, down: bool) -> void:
	var k := InputEventKey.new()
	k.physical_keycode = code as Key; k.pressed = down
	Input.parse_input_event(k)
func _step() -> void:
	f += 1
	if f == 2: main.begin(4242)
	var sim: Sim = main.sim
	if sim.seed != 4242 and stage < 6 or main.hud.loading.visible: return
	var o: Opening = main.opening
	match stage:
		0:
			if o == null: return
			if sim.mode == "hatch":
				main.interact()                 # every frame
			if sim.mode == "scene":
				say(o.pushes == 4 and sim.hatch == null and o.life > 4, "out of the egg after four pushes, however fast you press (%.1f s)" % o.life)
				stage = 1
		1:
			if o.T > 19:
				main.pause(); held_t = o.T; mark = f
				say(sim.mode == "pause", "it can be paused")
				stage = 2
		2:
			if f > mark + 40:
				say(o.T == held_t, "time stands still while paused")
				main.resume()
				say(sim.mode == "scene", "and goes on after")
				for i in 200: o.look(Vector2(.05, .05))
				mark = f; stage = 3
		3:
			if f == mark + 2: say(o.turned().x > .1 and o.turned().x < .6 and o.turned().y < .4, "you can glance about, but not away: %s" % o.turned())
			if f > mark + 200:
				say(o.turn.length() < .15, "and your head comes back: %s" % o.turn)
				main.begin(4242)
				mark = f; stage = 4
		4:
			if f < mark + 5 or o == null or sim.mode != "hatch": return
			say(o.T < 3 and o.pushes == 0 and main.get_children().filter(func(c: Node) -> bool: return c is CanvasLayer and c.layer == 0).size() == 1, "starting again halfway starts cleanly")
			stage = 5
		5:
			if sim.mode == "hatch": main.interact(); return
			if o.T < 14.5: return
			key(KEY_E, true); mark = f; stage = 6
		6:
			if o.T >= Opening.LEAVE:
				key(KEY_E, false)
				say(f - mark < 120, "holding the button skips to the end")
				mark = f; stage = 7
		7:
			if f == mark + 40: say(sim.mode == "scene", "and waits for you there")
			if f == mark + 41: main.interact()
			if f == mark + 43:
				say(sim.mode == "play" and sim.find_tag("mother").job == "fetch" and sim.all_tag("sibling").size() == 2 and int(sim.F.eggs) == 3, "then the nest is yours: mother hunting, two siblings, three eggs")
			if f == mark + 120:
				say(main.opening == null and main.view.cam.near > .04, "nothing of the scene is left running")
				quit(1 if bad else 0)
