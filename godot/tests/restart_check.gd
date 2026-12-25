extends SceneTree
## The title's view is never inside an animal, the first life's opening cannot be skipped from inside the egg but later ones can,
## and the animals in the opening are far off. No graphics needed.
## godot --headless --path godot --fixed-fps 30 --script res://tests/restart_check.gd
var main: Node
var fails := 0
func ok(what: String, good: bool, more := "") -> void:
	print(("ok    " if good else "FAIL  ") + what + ("   " + more if more else ""))
	if not good: fails += 1
func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	_run()
func frames(n: int) -> void:
	for i in n: await process_frame
func hold(down: bool) -> void:
	var e := InputEventKey.new()
	e.keycode = KEY_E; e.physical_keycode = KEY_E; e.pressed = down
	Input.parse_input_event(e)
func to_egg(seed: int) -> void:
	main.begin(seed)
	await frames(6)
	for i in 400:
		if main.sim.mode == "chapter": main.sim.chap_end = 0
		if main.sim.mode == "hatch" and main.opening != null: return
		await process_frame
func _run() -> void:
	await frames(8)
	var near := 1e9
	for k in 5:
		if k: main._to_title()
		await frames(8)
		for e: Ent in main.sim.ents:
			if e.dead: continue
			var f := Vector2(cos(e.dir), sin(e.dir))
			var by := Vector2(main.sim.p.x - e.x, main.sim.p.y - e.y)
			near = minf(near, ((by - f * clampf(by.dot(f), -main.sim.size_of(e) * .5, main.sim.size_of(e) * .5)).length() - main.sim.size_of(e) * .16) * View.M)
	ok("on five title screens nothing touches the camera", near > .8, "nearest %.2f m" % near)
	var kept: bool = main.seen_opening
	main.seen_opening = false
	await to_egg(4242)
	hold(true)
	await frames(75)
	hold(false)
	ok("the first time, holding the button in the egg does not skip", main.opening != null and main.opening.T < Opening.OUT + 5, "at %.1f s" % main.opening.T)
	main.seen_opening = true
	await to_egg(77)
	await frames(10)
	hold(true)
	var n := 0
	while n < 300 and main.opening.T < Opening.LEAVE: n += 1; await process_frame
	hold(false)
	await frames(30)
	ok("after that it skips from inside the egg", n < 100 and main.sim.mode == "scene", "%.1f s" % (n / 30.0))
	main.interact()
	await frames(120)
	ok("and the next press starts the game", main.sim.mode == "play" and main.opening == null)
	ok("into a proper life", main.sim.all_tag("sibling").size() == 2 and main.sim.F.eggs == 3 and main.sim.F.has("out_t") and main.sim.find_tag("mother").job == "fetch" and main.view.egg == null, "%s %s" % [main.sim.find_tag("mother").job, main.view.egg])
	var big := 1e9
	for e: Ent in main.sim.ents:
		if not e.dead and e.S.get("sz", 0) >= 6 and not main.sim.kin(e) and e.sp != "carcass": big = minf(big, Vector2(e.x, e.y).distance_to(main.sim.nest_pos()) * View.M)
	ok("no other dinosaur is near the nest", big > 90, "nearest %.0f m" % big)
	main.seen_opening = kept
	print("ALL PASSED" if fails == 0 else "%d FAILED" % fails)
	quit(fails)
