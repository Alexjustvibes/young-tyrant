extends SceneTree
## How long each part of building a world takes.
func _initialize() -> void:
	var t := Time.get_ticks_msec()
	var sim := Sim.new()
	sim.new_life(1)
	print("sim.new_life  %d ms" % (Time.get_ticks_msec() - t))
	var v := View.new()
	v.sim = sim
	root.add_child(v)
	v.world = Node3D.new()
	v.add_child(v.world)
	for step: String in ["_compute_heights", "_build_sky_bits", "_build_terrain", "_build_vegetation", "_build_sniff", "_build_rain", "_build_bits", "_build_prints"]:
		t = Time.get_ticks_msec()
		v.call(step)
		print("%-18s %d ms" % [step, Time.get_ticks_msec() - t])
	t = Time.get_ticks_msec()
	v._ground_tex()
	print("  ground texture %d ms" % (Time.get_ticks_msec() - t))
	t = Time.get_ticks_msec()
	v._fern_tex()
	print("  fern texture   %d ms" % (Time.get_ticks_msec() - t))
	t = Time.get_ticks_msec()
	Egg.shell_pieces(.2, 13, 4)
	print("  shell texture  %d ms" % (Time.get_ticks_msec() - t))
	quit(0)
