extends "res://tests/story_opening.gd"
## Plays the opening and measures how far the chicks' skin goes into the nest or the eggs, in millimetres.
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

func see() -> void:
	super()
	if T < next: return
	next += .8
	for k in 2:
		if sibs[k].view: deep(sibs[k], ["left", "right"][k])
	if T > 69:
		for k: String in worst: print("CLIP %s: nest %.0f mm (at %.1f s, %.2v)  eggs %.0f mm (at %.1f s)" % [k, worst[k][0], worst[k][1], worst[k][4], worst[k][2], worst[k][3]])
		quit(0)
