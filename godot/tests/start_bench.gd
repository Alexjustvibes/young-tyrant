extends SceneTree
## Where the time before the title goes.
var t := 0
var f := 0
func _initialize() -> void:
	t = Time.get_ticks_msec()
	var main := (load("res://main.tscn") as PackedScene).instantiate()
	print("instantiate %d ms" % (Time.get_ticks_msec() - t))
	t = Time.get_ticks_msec()
	root.add_child(main)
	print("_ready      %d ms" % (Time.get_ticks_msec() - t))
	t = Time.get_ticks_msec()
	process_frame.connect(func() -> void:
		f += 1
		print("frame %d    %d ms" % [f, Time.get_ticks_msec() - t])
		t = Time.get_ticks_msec()
		if f == 4: quit(0))
