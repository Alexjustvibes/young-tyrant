extends SceneTree
## Prints a fingerprint of a few worlds, to compare with the browser version:
## godot --headless --path godot --script res://tests/world_check.gd

func _initialize() -> void:
	for s: int in [1, 586453295, 123456789]:
		var t0 := Time.get_ticks_msec()
		var w := WorldGen.make(s)
		var sum := 0
		for i in w.t.size():
			sum = (sum * 31 + w.t[i]) % 1000000007
		var places := []
		for k: String in WorldGen.PLACE_ORDER:
			places.append("%s=%s" % [k, str(w.L.get(k, "-"))])
		print("seed %d tries %d sum %d elev %.6f  %s  (%d ms)" % [s, w.tries, sum, w.elev[50000], " ".join(places), Time.get_ticks_msec() - t0])
	print("hash ", WorldGen.hash3(5, 7, 586453295), " vnoise ", WorldGen.vnoise(3.3, 4.7, 99), " rng ", WorldGen.Rng.new(42).next())
	quit(0)
