extends SceneTree
## Frame time in a real window next to a herd, trying cheaper sun shadows.
var main: Node
var f := 0
var phase := 0
var n := 0
var t_last := 0
var acc := 0
var lines: Array[String] = []
const NAMES := ["2048, one split", "+ small sky light map", "+ no sky reflections", "+ no fog", "+ 3D at 80% resolution"]
func _initialize() -> void:
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	process_frame.connect(_step)
func setup(k: int) -> void:
	var v: View = main.view
	RenderingServer.directional_shadow_atlas_set_size(2048, true)
	v.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	if k >= 1: v.env.sky.radiance_size = Sky.RADIANCE_SIZE_32
	if k >= 2: v.env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	if k >= 3: v.env.fog_enabled = false
	if k >= 4: root.scaling_3d_scale = .8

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
		setup(0)
		return
	sim.p.hp = 100
	main.stop = 1e9
	if f < 320: return
	var now := Time.get_ticks_usec()
	if t_last: acc += now - t_last
	t_last = now
	n += 1
	if n < 90: return
	lines.append("%-28s %5.1f ms a frame (%3.0f fps)" % [NAMES[phase], acc / 1000.0 / (n - 1), 1e6 * (n - 1) / acc])
	phase += 1
	acc = 0; n = 0; t_last = 0
	if phase >= NAMES.size():
		for l in lines: print(l)
		quit(0)
		return
	setup(phase)
