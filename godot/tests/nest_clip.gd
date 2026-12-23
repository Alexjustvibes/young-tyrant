extends "res://tests/story_opening.gd"
## Plays the opening and measures how far the chicks' skin goes into the nest, the eggs, their mother's head or each other, in millimetres.
## env CLIP_FROM, CLIP_TO: only this stretch   CLIP_EVERY: seconds between checks
## godot --path godot --script res://tests/nest_clip.gd -- <folder>
var next := 14.0
var worst := {}

func deep(e: Ent, who: String) -> void:
	var nv: Node3D = main.view.nest_view
	var ev: Array[Node3D] = nv.get_meta("eggs")
	for mi: MeshInstance3D in e.view.find_children("*", "MeshInstance3D", true, false):
		if mi.skin == null or not mi.visible: continue
		var baked := mi.bake_mesh_from_current_skeleton_pose()
		for s in baked.get_surface_count():
			var V: PackedVector3Array = baked.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			var nest_mm := 0.0
			var egg_mm := 0.0
			var where := Vector3.ZERO
			for i in range(0, V.size(), 3):
				var v := mi.global_transform * V[i]
				var h := (Nest.top(nv, v) - v.y) * 1000
				if h > nest_mm: nest_mm = h; where = (v - nv.position)
				for q in ev:
					var u := q.global_transform.affine_inverse() * v
					var r := Vector3(u.x, u.y / Egg.TALL, u.z).length()
					egg_mm = maxf(egg_mm, (.155 - r) * 1000)
			var key := "%s %s/%d" % [who, mi.name, s]
			var w: Array = worst.get(key, [0.0, 0.0, 0.0, 0.0, Vector3.ZERO])
			if nest_mm > w[0]: w[0] = nest_mm; w[1] = T; w[4] = where
			if egg_mm > w[2]: w[2] = egg_mm; w[3] = T
			worst[key] = w
			if nest_mm > 25 or egg_mm > 5: print("  %.1f s %s: nest %.0f mm at %.2v, eggs %.0f mm" % [T, key, nest_mm, where, egg_mm])

## where each chick's skin points are, every third one
func skin(e: Ent) -> PackedVector3Array:
	var b: MeshInstance3D = (e.rig as RexRig)._body
	var baked := b.bake_mesh_from_current_skeleton_pose()
	var got := PackedVector3Array()
	for s in 2:
		var V: PackedVector3Array = baked.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
		for i in range(0, V.size(), 3): got.append(b.global_transform * V[i])
	return got

func act_chick(k: int) -> void:
	super(k)
	if k == 0: return
	var from := OS.get_environment("CLIP_FROM").to_float()
	var to := OS.get_environment("CLIP_TO").to_float() if OS.has_environment("CLIP_TO") else LENGTH - 1
	if T >= maxf(next, from) and T <= to:
		next = T + (OS.get_environment("CLIP_EVERY").to_float() if OS.has_environment("CLIP_EVERY") else .8)
		for q in 2: deep(sibs[q], ["left", "right"][q])
		var P := [skin(sibs[0]), skin(sibs[1])]
		if T > 32 and T < 42:
			if girth.is_empty(): measure_her()
			var mm := [-999.0, -999.0]
			for q in 2: for w: Vector3 in P[q]:
				# in her only if it is inside from both sides
				mm[q] = maxf(mm[q], minf(inside_her(w, 1.0, 0.0), inside_her(w, -1.0, 0.0)) * 1000)
			tally("mother/left", mm[0]); tally("mother/right", mm[1])
		# each other: is a point of one within the other's flanks? half its width in slices along and up the body
		for q in 2:
			var e: Ent = sibs[1 - q]
			var inv := e.view.global_transform.affine_inverse()
			var wide := {}
			for w: Vector3 in P[1 - q]:
				var u := inv * w
				for dx in range(-1, 2):
					for dy in range(-1, 2):
						var c := Vector2i(int(floor(u.x / .03)) + dx, int(floor(u.y / .03)) + dy)
						var h: Vector2 = wide.get(c, Vector2(9, -9))
						wide[c] = Vector2(minf(h.x, u.z), maxf(h.y, u.z))
			var worst_mm := 0.0
			for w: Vector3 in P[q]:
				var u := inv * w
				var h: Vector2 = wide.get(Vector2i(int(floor(u.x / .03)), int(floor(u.y / .03))), Vector2(9, -9))
				worst_mm = maxf(worst_mm, minf(u.z - h.x, h.y - u.z) * 1000)
			tally("each other", worst_mm)
	if T > to:
		for key: String in worst:
			if worst[key].size() == 2: print("CLIP %s: %.0f mm (at %.2f s)" % [key, worst[key][0], worst[key][1]])
			else: print("CLIP %s: nest %.0f mm (at %.1f s, %.2v)  eggs %.0f mm (at %.1f s)" % [key, worst[key][0], worst[key][1], worst[key][4], worst[key][2], worst[key][3]])
		quit(0)

func tally(key: String, mm: float) -> void:
	if mm > 8: print("  %.2f s %s %.0f mm" % [T, key, mm])
	if not worst.has(key) or mm > worst[key][0]: worst[key] = [mm, T]
