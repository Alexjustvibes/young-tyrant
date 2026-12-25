extends "res://tests/story_opening.gd"
## Measures how far the mother's head goes into the broken shell, the whole eggs and the nest while she nuzzles you, in millimetres.
## godot --path godot --fixed-fps 24 --script res://tests/snout_clip.gd -- <folder>
const CELL := .02
const FROM := 32.4
const TO := 40.0
var low := {}            # cell: the lowest her skin came over it
var said := {}

func _step() -> void:
	super()
	var o: Opening = main.opening
	if o == null or o.T < 13.5: return
	if o.T < FROM - .5: o.T = FROM - .5; return
	if o.T < FROM or (frames % 4 and (o.T < 34.2 or o.T > 35.3)): return
	var b: MeshInstance3D = (o.mom.rig as RexRig)._body
	var baked := b.bake_mesh_from_current_skeleton_pose()
	var nest: Vector3 = main.view.nest_view.position
	var now := {}
	for s in 2:
		var A := baked.surface_get_arrays(s)
		var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]
		var I: PackedInt32Array = A[Mesh.ARRAY_INDEX]
		var P := PackedVector3Array()
		for v in V: P.append(b.global_transform * v)
		for i in range(0, I.size(), 3):
			var a := P[I[i]]
			if a.y > nest.y + 1.1 or Vector2(a.x - nest.x, a.z - nest.z).length() > 2.6: continue
			var u := P[I[i + 1]] - a
			var w := P[I[i + 2]] - a
			var n := int(ceil(maxf(u.length(), w.length()) / CELL)) + 1
			for p in n + 1:
				for q in n + 1 - p:
					var c := a + u * p / n + w * q / n
					var k := Vector2i(int(floor(c.x / CELL)), int(floor(c.z / CELL)))
					now[k] = minf(now.get(k, 99.0), c.y)
	for k: Vector2i in now: low[k] = minf(low.get(k, 99.0), now[k])
	var try := func(name: String, mi: MeshInstance3D) -> void:
		var deep := 0.0
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var c := mi.global_transform * v
				deep = maxf(deep, c.y - now.get(Vector2i(int(floor(c.x / CELL)), int(floor(c.z / CELL))), 99.0))
		if deep > said.get(name, [0.0])[0]: said[name] = [deep, o.T]
	var i := 0
	for q: MeshInstance3D in main.view.shell.get_children(): try.call("piece %d" % i, q); i += 1
	i = 0
	for e: Node3D in main.view.nest_view.get_meta("eggs"):
		for q: MeshInstance3D in e.find_children("*", "MeshInstance3D", true, false): try.call("egg %d" % i, q)
		if e is MeshInstance3D: try.call("egg %d" % i, e)
		i += 1
	for k: Vector2i in now:
		var at := Vector3((k.x + .5) * CELL, 0, (k.y + .5) * CELL)
		var deep := Nest.top(main.view.nest_view, at) - float(now[k])
		if deep > said.get("nest", [0.0])[0]: said["nest"] = [deep, o.T]
	if o.T > TO:
		for name: String in said: print("SNOUT %s: %.0f mm at %.1f s" % [name, said[name][0] * 1000, said[name][1]])
		if said.is_empty(): print("SNOUT touches nothing")
		# the floor under her, as you see it: up is ahead of you, each step 10 cm. A number: how high she passes, in dm. o: shell
		var me := Vector2(sim_me().x, sim_me().y) * View.M
		var shell := {}
		for q: MeshInstance3D in main.view.shell.get_children():
			for v: Vector3 in q.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
				var c := q.global_transform * v
				var d := (Vector2(c.x, c.z) - me).rotated(-o.yaw)
				shell[Vector2i(int(floor(d.x * 10)), int(floor(d.y * 10)))] = true
		for x in range(16, -6, -1):
			var line := "%4.1f " % (x * .1)
			for y in range(-12, 13):
				var best := 9.0
				for s in 16:
					var c := me + Vector2((x + (s % 4) * .25 + .1) * .1, (y + (s / 4) * .25 + .1) * .1).rotated(o.yaw)
					best = minf(best, low.get(Vector2i(int(floor(c.x / CELL)), int(floor(c.y / CELL))), 99.0) - Nest.top(main.view.nest_view, Vector3(c.x, 0, c.y)))
				line += ("%d" % clampi(int(best * 10), 0, 9) if best < 1.0 else ".") + ("o" if shell.has(Vector2i(x, y)) else " ")
			print(line)
		quit(0)

func sim_me() -> Vector2: return main.sim.scene.me
