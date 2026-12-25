extends "res://tests/story_opening.gd"
## Plays the opening and measures how far the chicks' skin goes into the nest, the eggs, their mother's head or each other, in millimetres.
## env CLIP_FROM, CLIP_TO: only this stretch   CLIP_EVERY: seconds between checks
## godot --path godot --fixed-fps 24 --script res://tests/nest_clip.gd -- <folder>
var next := 14.0
var deepest := {}

func deep(T: float, e: Ent, who: String) -> void:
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
			var w: Array = deepest.get(key, [0.0, 0.0, 0.0, 0.0, Vector3.ZERO])
			if nest_mm > w[0]: w[0] = nest_mm; w[1] = T; w[4] = where
			if egg_mm > w[2]: w[2] = egg_mm; w[3] = T
			deepest[key] = w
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

func _step() -> void:
	super()
	var o: Opening = main.opening
	if o == null or o.T < 13.5 or left_at >= 0: return
	var T := o.T
	var sibs := o.sibs
	var from := OS.get_environment("CLIP_FROM").to_float()
	var to := OS.get_environment("CLIP_TO").to_float() if OS.has_environment("CLIP_TO") else Opening.LEAVE
	if T >= maxf(next, from) and T <= to:
		next = T + (OS.get_environment("CLIP_EVERY").to_float() if OS.has_environment("CLIP_EVERY") else .8)
		for q in 2: deep(T, sibs[q], ["left", "right"][q])
		var P := [skin(sibs[0]), skin(sibs[1])]
		if T > 32 and T < 49:
			if girth.is_empty(): measure_her()
			var mm := [-999.0, -999.0]
			var under := underside(P[0] + P[1])
			for q in 2: for w: Vector3 in P[q]:
				# in her only if it is inside from both sides, and above the lowest of her skin over that spot
				var up: float = w.y - under.get(Vector2i(int(floor(w.x / FINE)), int(floor(w.z / FINE))), 99.0)
				mm[q] = maxf(mm[q], minf(up, minf(inside_her(w, 1.0, 0.0), inside_her(w, -1.0, 0.0))) * 1000)
			tally(T, "mother/left", mm[0]); tally(T, "mother/right", mm[1])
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
			tally(T, "each other", worst_mm)
	if T > to:
		for key: String in deepest:
			if deepest[key].size() == 2: print("CLIP %s: %.0f mm (at %.2f s)" % [key, deepest[key][0], deepest[key][1]])
			else: print("CLIP %s: nest %.0f mm (at %.1f s, %.2v)  eggs %.0f mm (at %.1f s)" % [key, deepest[key][0], deepest[key][1], deepest[key][4], deepest[key][2], deepest[key][3]])
		quit(0)

func tally(T: float, key: String, mm: float) -> void:
	if mm > 8: print("  %.2f s %s %.0f mm" % [T, key, mm])
	if not deepest.has(key) or mm > deepest[key][0]: deepest[key] = [mm, T]

const FINE := .02
## the height of her lowest skin over each spot near these points, from the triangles of her head and neck as they are now
func underside(near: PackedVector3Array) -> Dictionary:
	var box := AABB(near[0], Vector3.ZERO)
	for w in near: box = box.expand(w)
	var b: MeshInstance3D = (main.opening.mom.rig as RexRig)._body
	var baked := b.bake_mesh_from_current_skeleton_pose()
	var low := {}
	for s in 2:
		var A := baked.surface_get_arrays(s)
		var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]
		var I: PackedInt32Array = A[Mesh.ARRAY_INDEX]
		for i in range(0, I.size(), 3):
			var a := b.global_transform * V[I[i]]
			if a.y > box.end.y + .3 or a.x < box.position.x - .2 or a.x > box.end.x + .2 or a.z < box.position.z - .2 or a.z > box.end.z + .2: continue
			var u := b.global_transform * V[I[i + 1]] - a
			var w := b.global_transform * V[I[i + 2]] - a
			var n := int(ceil(maxf(u.length(), w.length()) / FINE)) + 1
			for p in n + 1:
				for q in n + 1 - p:
					var c := a + u * p / n + w * q / n
					var k := Vector2i(int(floor(c.x / FINE)), int(floor(c.z / FINE)))
					low[k] = minf(low.get(k, 99.0), c.y)
	return low

const CELL := .1
var girth := {}               # half her width at each place along and up her head and neck
func measure_her() -> void:
	var b: MeshInstance3D = (main.opening.mom.rig as RexRig)._body
	var V: PackedVector3Array = b.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	V.append_array(b.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX])
	for v in V:
		if v.x < 1.6 or v.y < 2.2: continue
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var c := Vector2i(int(floor(v.x / CELL)) + dx, int(floor(v.y / CELL)) + dy)
				girth[c] = maxf(girth.get(c, 0.0), absf(v.z))

## how far (m) a point is inside her, going toward one side (+1: her right); less than 0 is a gap. soft_edge: room she makes ahead of and below her
func inside_her(w: Vector3, side: float, room: float) -> float:
	var r := main.opening.mom.rig as RexRig
	var best := -9.0
	for i in 3:
		var b := r._neck[i]
		var q := r.skel.get_bone_global_rest(b) * (r.skel.get_bone_global_pose(b).affine_inverse() * (r.skel.global_transform.affine_inverse() * w))
		if q.x < [1.6, 2.3, 3.0][i] or q.x > [2.5, 3.2, 6.0][i]: continue
		var c := Vector2i(int(floor(q.x / CELL)), int(floor(q.y / CELL)))
		var half: float = girth.get(c, 0.0)
		if room > 0 and half == 0.0:
			for n in range(1, int(room / CELL) + 1):
				var fall := smoothstep(1.0, .1, n * CELL / room)
				half = maxf(half, maxf(girth.get(c + Vector2i(0, n), 0.0), girth.get(c - Vector2i(n, 0), 0.0)) * fall)
		if half > 0: best = maxf(best, half - side * q.z)
	return best
