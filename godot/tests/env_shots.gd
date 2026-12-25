extends SceneTree
## Stands in each kind of country in the real world, saves a picture and times the frames.
## godot --path godot --disable-vsync --script res://tests/env_shots.gd -- <folder>    env ENV_CASES: only these
var main: Node
var f := 0
var out := ""
var case := -1
var n := 0
var t0 := 0
var at := Vector2.ZERO
var home := Vector2.ZERO
# name: country underfoot, tiles of it all round, what to look toward (-1: straight on), eye height in metres, pitch
const CASES := {
	forest = [WorldGen.FOREST, 3, -1, .5, .12], tall = [WorldGen.FOREST, 3, -1, 3.4, .02], edge = [WorldGen.FERN, 1, WorldGen.FOREST, 1.2, .10],
	meadow = [WorldGen.FERN, 3, -1, .5, .06], swamp = [WorldGen.SWAMP, 2, -1, 1.6, .02], shore = [WorldGen.MUD, 0, WorldGen.SHALLOW, 1.3, -.05],
	flats = [WorldGen.FLATS, 3, WorldGen.FOREST, 1.2, .04], upland = [WorldGen.UPLAND, 2, -1, 1.6, .0], burned = [WorldGen.BURNED, 1, -1, 1.2, .08],
	beach = [WorldGen.BEACH, 0, WorldGen.FOREST, 1.4, .04], nest = [-1, 0, WorldGen.FOREST, .45, .12], top = [WorldGen.FERN, 1, WorldGen.FOREST, 30.0, -.35],
}
func _initialize() -> void:
	out = OS.get_cmdline_user_args()[0]
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)
func names() -> Array: return Array(OS.get_environment("ENV_CASES").split(",")) if OS.has_environment("ENV_CASES") else CASES.keys()
func tile(x: int, y: int) -> int: return main.sim.w.t[clampi(y, 0, View.H - 1) * View.W + clampi(x, 0, View.W - 1)]
func toward(x: int, y: int, b: int) -> float:
	var sum := Vector2.ZERO
	for a in 32:
		for r in range(2, 14):
			var d := Vector2(cos(a * TAU / 32), sin(a * TAU / 32))
			if tile(x + int(d.x * r), y + int(d.y * r)) == b: sum += d / r
	return sum.angle() if sum.length() > .3 else 0.0
func place(k: String) -> void:
	var C: Array = CASES[k]
	var nt: Vector2i = main.sim.w.L.nest
	var best := 1e9
	var spot := nt
	if C[0] >= 0:
		for y in range(12, View.H - 12):
			for x in range(12, View.W - 12):
				if tile(x, y) != C[0]: continue
				var d := Vector2(x - nt.x, y - nt.y).length()
				if d >= best or d < 6: continue
				var ok := true
				for j in range(-C[1], C[1] + 1):
					for i in range(-C[1], C[1] + 1): ok = ok and tile(x + i, y + j) == C[0]
				if not ok or (C[2] >= 0 and toward(x, y, C[2]) == 0.0): continue
				var room := [true]
				main.sim.trunks((x + .5) * 16.0, (y + .5) * 16.0, func(X: float, Y: float, r: float) -> void:
					if Vector2((x + .5) * 16.0 - X, (y + .5) * 16.0 - Y).length() < r + 6: room[0] = false)
				if room[0]: best = d; spot = Vector2i(x, y)
	at = Vector2((spot.x + .5) * 16.0, (spot.y + .5) * 16.0)
	var p: Object = main.sim.p
	p.x = at.x; p.y = at.y; p.pitch = 0.0
	p.yaw = toward(spot.x, spot.y, C[2]) if C[2] >= 0 else .7
func _step() -> void:
	f += 1
	var sim: Sim = main.sim
	if f == 2: main.begin(586453295)
	if sim.seed != 586453295 or main.hud.loading.visible: return
	if sim.mode == "chapter": sim.chap_end = 0
	if sim.mode == "hatch": main.skip_opening()
	if sim.mode != "play" or f < 60: return
	if case < 0:
		main.set_process(false); main.set_process_input(false); main.set_process_unhandled_input(false)
		main.hud.visible = false
		sim.p.growth = 100; sim.time = Sim.DAY * .42
		for e in sim.ents: e.x += 9000
		case = 0; n = 0; place(names()[0])
	n += 1
	main.view.render(sim.time + n / 60.0, 1 / 60.0)
	var C: Array = CASES[names()[case]]
	var c: Camera3D = main.view.cam
	var o := Vector3(at.x * .25, main.view.height_at(at.x, at.y), at.y * .25)
	if C[0] == WorldGen.SWAMP: o.y = maxf(o.y, 0.0)
	c.position = o + Vector3.UP * float(C[3])
	c.rotation = Vector3(C[4], -sim.p.yaw - PI / 2, 0)
	c.fov = 75
	if n == 30: t0 = Time.get_ticks_usec()
	if n == 70:
		var ms := (Time.get_ticks_usec() - t0) / 40000.0
		print("%-8s %5.1f ms  %4d draws  %7d triangles" % [names()[case], ms, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)])
		root.get_texture().get_image().save_jpg(out.path_join("env_%s.jpg" % names()[case]), .92)
		case += 1; n = 0
		if case >= names().size(): quit(0); return
		place(names()[case])
