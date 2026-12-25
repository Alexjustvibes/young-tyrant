extends SceneTree
## Plays the egg thief's scene and saves pictures of it.
## godot --path godot --fixed-fps 24 --script res://tests/thief_shots.gd -- <folder>
## env THIEF_DO: attack, run, call or freeze, or away (what you find when you were not there)   THIEF_NIGHT=1: its second visit   THIEF_AT: scene times before the choice, "+1.5" after it, "?2" real seconds into it
## env THIEF_PICK: real seconds you take to choose (default 2.5)
var main: Node
var out := ""
var f := 0
var stills: Array = []
var act := "attack"
var takes := 2.5
var ended := 0
var seen := false
var chose := false
func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	if OS.has_environment("THIEF_DO"): act = OS.get_environment("THIEF_DO")
	if OS.has_environment("THIEF_PICK"): takes = OS.get_environment("THIEF_PICK").to_float()
	if OS.has_environment("THIEF_AT"): stills = Array(OS.get_environment("THIEF_AT").split(","))
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)
func snap(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name + ".png"))
func _step() -> void:
	f += 1
	if f == 2: main.on_begin("thief")
	if f < 6 or main.hud.loading.visible: return
	var sim: Sim = main.sim
	if sim.mode == "pause": main.resume()
	if sim.mode == "chapter": sim.chap_end = 0
	if act == "away":
		_away(sim)
		return
	if OS.has_environment("THIEF_NIGHT") and sim.mode == "play" and main.thief == null and not sim.F.has("thief_at"):
		sim.time = Sim.DAY * Thief.BACK_AT - 2
		sim.F.thief = {}; sim.F.thief_at = sim.time + 3
	var t: Thief = main.thief
	if t == null: return
	if not seen:
		seen = true
		print("ROLL start %d" % Engine.get_process_frames())
	if t.way != "wait" and not chose:
		chose = true
		print("ROLL chose %d" % Engine.get_process_frames())
	while stills.size() and _reached(t, stills[0]): snap("%02d_%s" % [20 - stills.size(), String(stills.pop_front()).replace("?", "slow").replace("+", act)])
	if t.choosing() and act != "freeze" and Thief.LIMIT - t.left >= takes: t.choose(act)
	if t.handing >= 0:
		ended += 1
		if ended == 1: print("ended: ", t.way, " ", sim.F.thief, " eggs ", sim.F.eggs, " hp ", sim.p.hp, " scale ", Engine.time_scale)
		if (stills.is_empty() and OS.has_environment("THIEF_AT")) or t.handing > 4.5:
			print("ROLL end %d" % Engine.get_process_frames())
			quit(0)
func _reached(t: Thief, s: String) -> bool:
	if s.begins_with("?"): return t.T >= Thief.CHOICE and Thief.LIMIT - t.left >= s.substr(1).to_float()
	if s.begins_with("+"): return t.way != "wait" and t.B >= s.substr(1).to_float()
	return t.T >= s.to_float()
var stood := -1
func _away(sim: Sim) -> void:   # it has been and gone; you come back and look about you
	if sim.mode != "play" or main.opening: return
	var n := sim.nest_pos()
	if stood < 0:
		Thief.missed(main)
		main.hud.clear_toasts()
		for e: Ent in sim.all_tag("sibling"): e.x = n.x - 9; e.y = n.y + 6 * e.slot
	stood += 1
	if stood == 2: print("ROLL start %d\nROLL chose %d" % [Engine.get_process_frames(), Engine.get_process_frames()])
	var w: Dictionary = sim.F.wrecks[0]
	var tr: Array = sim.F.tracks[0]
	var at := Vector2(w.x, w.y)
	var from: Vector2 = [at + (n - at).normalized() * 4.2, n - (at - n).normalized() * 3.0, Vector2(tr[1].x, tr[1].y) - Vector2.RIGHT.rotated(tr[3].z) * 3, Vector2(tr[8].x, tr[8].y)][mini(3, stood / 40)]
	var to: Vector2 = [at, at, Vector2(tr[7].x, tr[7].y), Vector2(tr[13].x, tr[13].y)][mini(3, stood / 40)]
	sim.p.x = from.x; sim.p.y = from.y
	sim.p.yaw = (to - from).angle()
	sim.p.pitch = [-.42, -.20, -.22, -.12][mini(3, stood / 40)]
	if stood % 40 == 34: snap("away%d" % (stood / 40))
	if stood > 162:
		print("ROLL end %d" % Engine.get_process_frames())
		quit(0)
