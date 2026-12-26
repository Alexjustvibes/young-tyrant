class_name Flora
extends RefCounted
## Everything that grows, and the stones and dead wood among it. Shapes and pictures come from blender/scripts/build_flora.py.
## Near the eye each plant is its full model; past that, two crossed pictures of it. The whole world's pictures are
## laid out once, in chunks; the few full models are gathered again as you move.

const DIR := "res://assets/flora/"
const LEAF: Shader = preload("res://shaders/leaf.gdshader")
const BARK: Shader = preload("res://shaders/bark.gdshader")
const M := WorldGen.M
const T := WorldGen.T
const BIN := 4                       # tiles to a side of the squares plants are gathered by
const STEP := 2.5                    # metres you move before they are gathered again
## how far off each kind keeps its full model, in metres (scaled by quality), and whether it throws a shadow
const TREES := { reach = 30.0, shadow = true }
const BUSHES := { reach = 12.5, shadow = false }
const KIND := {
	monkey_a = TREES, monkey_b = TREES, plume_a = TREES, plume_b = TREES, treefern_a = TREES, treefern_b = TREES, stilt_a = TREES, stilt_b = TREES,
	young_a = TREES, young_b = TREES, snag = TREES, william = BUSHES, cycad = BUSHES, horsetail = BUSHES, fern_a = BUSHES, fern_b = BUSHES,
}
const PLOT := 6                      # tiles to a side of a square of low cover
const COVER_SEEN := 48.0             # low cover and nothing else: past this it is only ground

static var _shapes: Dictionary = {}  # kind -> { near, far, tall }
static var _mats: Dictionary = {}

var bins: Dictionary = {}            # Vector2i -> { kind -> [[Transform3D, Color], ...] }
var near: Dictionary = {}            # kind -> MultiMeshInstance3D
var plots: Dictionary = {}           # Vector2i -> the low cover on that square, laid only as you come to it
var _bare: Array = []                # [where, how wide]: nothing may grow here
var _due: Array[Vector2i] = []
var _view: View
var _at := Vector2.INF
var _reach := 1.0

# ---------------- what grows where ----------------
## The tree, dead or alive, on this tile, if there is one: [kind, height in metres, how wide it stands in game units].
## The view draws it and the simulation bumps into it, so both ask here.
static func tree_at(b: int, tx: int, ty: int, seed: int) -> Array:
	var h := WorldGen.fhash(tx * 3, ty, seed)
	var pick := WorldGen.fhash(tx * 5 + 2, ty * 3 + 1, seed + 7)
	var r := WorldGen.fhash(tx + 91, ty * 7, seed + 19)
	var twin := "_a" if WorldGen.fhash(tx, ty, seed + 3) < .5 else "_b"
	match b:
		WorldGen.FOREST:
			if h >= .55: return []
			var grove := WorldGen.vnoise(tx / 11.0, ty / 11.0, seed + 5)          # each stand has its own mix
			var tall := .30 + .22 * sin(grove * 9.0)
			if pick < .52:
				return _monkey(twin, r) if pick / .52 < tall + .15 else _plume(twin, r)
			if pick < .76: return _treefern(twin, r)
			return ["young" + twin, 2.6 + 5.4 * r, 1.6 + r * .8]
		WorldGen.FERN:
			if h >= .04: return []
			return _monkey(twin, r) if pick < .4 else (_treefern(twin, r) if pick < .85 else _plume(twin, r))
		WorldGen.SWAMP:
			if h >= .15: return []
			return ["snag", 7.0 + 8.0 * r, 2.4 + r] if pick < .28 else ["stilt" + twin, 5.0 + 3.6 * r, 4.6 + r]
		WorldGen.BURNED:
			return ["snag", 6.0 + 10.0 * r, 2.2 + 1.4 * r] if h < .3 else []
	return []
static func _monkey(twin: String, r: float) -> Array: return ["monkey" + twin, 15.0 + 10.0 * r, 3.4 + 1.6 * r]
static func _plume(twin: String, r: float) -> Array: return ["plume" + twin, 13.0 + 9.0 * r, 4.0 + 1.8 * r]
static func _treefern(twin: String, r: float) -> Array: return ["treefern" + twin, 3.4 + 3.4 * r, 1.9 + .6 * r]

## A fallen trunk on this tile: [size, which way it lies], or nothing.
static func log_at(b: int, tx: int, ty: int, seed: int) -> Array:
	var odds: float = { WorldGen.FOREST: .010, WorldGen.MUD: .030, WorldGen.BEACH: .018, WorldGen.SWAMP: .012, WorldGen.BURNED: .03 }.get(b, 0.0)
	if odds == 0.0 or WorldGen.fhash(tx * 3 + 1, ty * 5, seed + 41) >= odds: return []
	if not tree_at(b, tx, ty, seed).is_empty(): return []
	# Angle matches put() in build(): WorldGen.fhash(tx, ty, 31) * TAU
	return [.8 + .6 * WorldGen.fhash(tx, ty, seed + 43), WorldGen.fhash(tx, ty, 31) * TAU]

static func spot(tx: int, ty: int, s: int) -> Vector2:
	return Vector2((tx + WorldGen.fhash(tx, ty * 3 + s, 11)) * T, (ty + WorldGen.fhash(tx * 7 + s, ty, 13)) * T)

## Calls fn(x, y, radius) for everything impassable on this tile: trees, thick-stemmed plants (cycads, williamsonias), and sheer cliff boulders.
## Climbable fallen logs and walkable rocks are handled by surface_at() so you can walk right up onto them.
static func solid(b: int, tx: int, ty: int, seed: int, fn: Callable) -> void:
	var t := tree_at(b, tx, ty, seed)
	if not t.is_empty():
		var p := spot(tx, ty, 0)
		fn.call(p.x, p.y, t[2])
	if b <= WorldGen.DEEP: return
	var l := log_at(b, tx, ty, seed) if t.is_empty() else []
	if b == WorldGen.FERN or b == WorldGen.FOREST:
		var open := b == WorldGen.FERN
		var drift := smoothstep(.34, .66, WorldGen.vnoise(tx / 3.1, ty / 3.1, seed + 61))
		for s in (7 if open else 5):
			if s == 0 and not (t.is_empty() and l.is_empty()): continue
			var h := WorldGen.fhash(tx * 7 + s, ty, seed + 71)
			var r := WorldGen.fhash(tx + s * 13, ty * 3 + s, seed + 23)
			if h < lerpf(.10, .92, drift) * (1.0 if open else .8): continue
			if h > (.985 if open else .988):
				var p := spot(tx, ty, s)
				var tall := .9 + r * .8
				fn.call(p.x, p.y, 0.34 * (tall / 1.58) / M)
			elif open and h > .979:
				var p := spot(tx, ty, s)
				var tall := 1.6 + r * .8
				fn.call(p.x, p.y, 0.36 * (tall / 2.21) / M)
		return
	for s in 3:
		var h := WorldGen.fhash(tx * 3 + s, ty, seed)
		var r := WorldGen.fhash(tx + s * 13, ty * 3 + s, seed + 23)
		match b:
			WorldGen.FLATS:
				if s == 0 and h < .035:
					var p := spot(tx, ty, s)
					var tall := .7 + r * .7
					fn.call(p.x, p.y, 0.36 * (tall / 1.58) / M)
				elif s == 0 and h < .06:
					var p := spot(tx, ty, s)
					var tall := 1.3 + r * .9
					fn.call(p.x, p.y, 0.36 * (tall / 2.21) / M)
			WorldGen.UPLAND:
				if s == 0 and h < .15 and not (s < 2 and h < .13):
					var p := spot(tx, ty, s)
					var tall := .7 + r * .4
					fn.call(p.x, p.y, 0.34 * (tall / 1.58) / M)
			WorldGen.CLIFF:
				if s == 0 and h < .6:
					var p := spot(tx, ty, s)
					var tall := 1.8 + h * 5.0
					fn.call(p.x, p.y, 1.08 * tall / M)

## Returns the walkable top height in metres (above terrain) of any climbable rock or fallen log on tile (tx, ty) at map point (x, y), or -999.0.
static func surface_at(b: int, tx: int, ty: int, seed: int, x: float, y: float, base_h: Callable) -> float:
	if b <= WorldGen.DEEP: return -999.0
	var top := -999.0
	var t := tree_at(b, tx, ty, seed)
	var l := log_at(b, tx, ty, seed) if t.is_empty() else []
	if not l.is_empty():
		var p := spot(tx, ty, 0)
		var yaw := float(l[1])
		var k := float(l[0]) * 1.12
		var rel := Vector2(x - p.x, y - p.y) * M
		var ax := Vector2(cos(yaw), -sin(yaw))
		var along := rel.dot(ax)
		var perp := absf(rel.x * (-ax.y) + rel.y * ax.x)
		var half_len := 2.65 * k
		var rad := (0.42 + (0.14 if along > 1.6 * k else 0.0)) * k
		if absf(along) <= half_len + 0.30 and perp <= rad + 0.28:
			var len_fade := 1.0 - smoothstep(half_len - 0.25, half_len + 0.30, absf(along))
			var u := clampf(perp / (rad + 0.28), 0.0, 1.0)
			var arch := sqrt(maxf(0.0, 1.0 - u * u))
			var slope_rise := clampf((along / maxf(0.1, half_len)) * 0.5 + 0.5, 0.0, 1.0) * 0.14 * k
			var hy: float = base_h.call(p.x, p.y)
			top = maxf(top, hy + (0.28 * k + rad * 0.85 * arch + slope_rise) * len_fade)
	if b == WorldGen.FLATS or b == WorldGen.UPLAND or b == WorldGen.BEACH:
		for s in 3:
			var h := WorldGen.fhash(tx * 3 + s, ty, seed)
			var r := WorldGen.fhash(tx + s * 13, ty * 3 + s, seed + 23)
			var tall := 0.0
			if b == WorldGen.FLATS and s == 1 and h < .08:
				tall = .18 + r * r * .9
			elif b == WorldGen.UPLAND and s < 2 and h < .13:
				tall = .22 + r * r * r * 2.2
			elif b == WorldGen.BEACH and s == 1 and h < .03:
				tall = .2 + r * .5
			if tall <= 0.0: continue
			var p := spot(tx, ty, s)
			var d_m := Vector2(x - p.x, y - p.y).length() * M
			var rad_m := maxf(0.28, 1.08 * tall)
			if d_m < rad_m * 1.12:
				var u := clampf(d_m / (rad_m * 1.12), 0.0, 1.0)
				var dome := sqrt(maxf(0.0, 1.0 - u * u))
				var hy: float = base_h.call(p.x, p.y)
				top = maxf(top, hy + tall * 0.72 * dome)
	return top

# ---------------- shapes and surfaces ----------------
static func _load() -> void:
	if not _shapes.is_empty(): return
	var leaf := func(name: String, tex: String, glow: float) -> void:
		var m := ShaderMaterial.new()
		m.shader = LEAF
		m.set_shader_parameter("albedo_tex", load(DIR + tex))
		m.set_shader_parameter("glow", glow)
		_mats[name] = m
	leaf.call("leaf", "leaves.png", .38)
	_mats.leaf.set_shader_parameter("shade", .86)
	leaf.call("far", "far.png", .30)
	_mats.far.set_shader_parameter("shade", .66)
	var bark := func(name: String, tex: String, tint: Color, relief: float, moss: float) -> void:
		var m := ShaderMaterial.new()
		m.shader = BARK
		m.set_shader_parameter("albedo_tex", load(DIR + tex))
		m.set_shader_parameter("tint", tint)
		m.set_shader_parameter("relief", relief)
		m.set_shader_parameter("moss", moss)
		_mats[name] = m
	bark.call("bark_ring", "bark_ring.png", Color.WHITE, .035, .35)
	bark.call("bark_plate", "bark_plate.png", Color.WHITE, .05, .5)
	bark.call("bark_fern", "bark_fern.png", Color.WHITE, .03, .1)
	bark.call("bark_wood", "bark_wood.png", Color.WHITE, .025, .45)
	bark.call("bark_green", "bark_wood.png", Color(.42, .56, .24), .0, 0.0)
	bark.call("rock", "rock.png", Color.WHITE, .04, .55)
	var where: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(DIR + "far.json"))
	var scene: Node = (load(DIR + "plants.glb") as PackedScene).instantiate()
	for mi: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
		var mesh := mi.mesh as ArrayMesh
		for s in mesh.get_surface_count():
			mesh.surface_set_material(s, _mats[mesh.surface_get_material(s).resource_name])
		var shape := { near = mesh, tall = mesh.get_aabb().end.y, far = null }
		if where.has(String(mi.name)): shape.far = _picture(where[String(mi.name)])
		_shapes[String(mi.name)] = shape
	scene.free()

## Two crossed cards with the plant's picture. They are lit as the round thing they stand for.
static func _picture(q: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	# a cut across it, so the air beside a bare trunk is not drawn: [from, to, half width]
	var cut: float = q[6]
	for k in 2:
		var d := Vector3(1, 0, 0) if k == 0 else Vector3(0, 0, 1)
		for part: Array in [[0.0, cut, q[7]], [cut, 1.0, q[8]]]:
			var at := v.size()
			for e in 2:
				var y: float = part[e]
				for side: float in [-1.0, 1.0]:
					var x: float = side * float(part[2])
					v.append(d * x * float(q[4]) * .5 + Vector3.UP * y * float(q[5]))
					n.append((d * x * .7 + Vector3.UP * (.35 + .75 * y) + d.cross(Vector3.UP) * .15).normalized())
					uv.append(Vector2(q[0] + q[2] * (x * .5 + .5), q[1] + q[3] * (1 - y)))
					c.append(Color(1, 1, 1, .35 * y))
			for i: int in [0, 1, 3, 0, 3, 2]: idx.append(at + i)
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v; a[Mesh.ARRAY_NORMAL] = n; a[Mesh.ARRAY_TEX_UV] = uv; a[Mesh.ARRAY_COLOR] = c; a[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	m.surface_set_material(0, _mats.far)
	return m

static func _many(mesh: Mesh, count: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = count
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	return mi

# ---------------- planting ----------------
func build(view: View) -> void:
	_load()
	_view = view
	var w := view.sim.w
	var seed := view.sim.seed
	var path: Dictionary = view.sim.scene.path
	var W := WorldGen.W
	var H := WorldGen.H
	var CH := View.CH
	for cy in range(0, H, CH):
		for cx in range(0, W, CH):
			var L: Dictionary = {}
			# put: kind, tile, which of the tile's spots, height in metres, width against height
			var put := func(kind: String, tx: int, ty: int, s: int, tall: float, wide: float, tint: Color) -> void:
				var p := spot(tx, ty, s)
				var r := WorldGen.fhash(tx, ty, s + 31)
				var r2 := WorldGen.fhash(tx + 17, ty + 29, s + 53)
				var k: float = tall / float(_shapes[kind].tall)
				var bs := Basis(Vector3.UP, r * TAU)
				if KIND.has(kind) and KIND[kind] == TREES: bs = Basis(Vector3.RIGHT, (r2 - .5) * .09) * Basis(Vector3.BACK, (r - .5) * .09) * bs
				var y := view.height_at(p.x, p.y)
				if kind.begins_with("rock"): y -= tall * .30
				var tone := Color(tint.r * (.84 + r * .30), tint.g * (.86 + r2 * .26), tint.b * (.82 + r * .28))
				var it := [Transform3D(bs.scaled(Vector3(k * wide, k, k * wide)), Vector3(p.x * M, y - .03, p.y * M)), tone]
				if not L.has(kind): L[kind] = []
				(L[kind] as Array).append(it)
				if KIND.has(kind):
					var bin := Vector2i(tx / BIN, ty / BIN)
					if not bins.has(bin): bins[bin] = {}
					if not bins[bin].has(kind): bins[bin][kind] = []
					(bins[bin][kind] as Array).append(it)
			for ty in range(cy, mini(H, cy + CH)):
				for tx in range(cx, mini(W, cx + CH)):
					var b := w.t[ty * W + tx]
					if b <= WorldGen.DEEP: continue
					_tile(b, tx, ty, seed, path.has(Vector2i(tx, ty)), put)
			var group := Node3D.new()
			for kind: String in L:
				var list: Array = L[kind]
				var shape: Dictionary = _shapes[kind]
				var mi := _many(shape.far if shape.far != null else shape.near, list.size())
				for i in list.size():
					mi.multimesh.set_instance_transform(i, list[i][0])
					mi.multimesh.set_instance_color(i, list[i][1])
				mi.set_meta("kind", kind)
				# the sun's shadows reach little farther than the full models do, and those throw their own
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind.begins_with("rock") or kind == "log" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				group.add_child(mi)
			view.world.add_child(group)
			view.chunks.append(group)
			view.chunk_c.append(Vector2((cx + CH / 2.0) * T * M, (cy + CH / 2.0) * T * M))
	for kind: String in KIND:
		var mi := _many(_shapes[kind].near, 700 if KIND[kind] == BUSHES else 260)
		mi.multimesh.visible_instance_count = 0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if KIND[kind].shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.custom_aabb = AABB(Vector3(-1e4, -100, -1e4), Vector3(2e4, 400, 2e4))
		view.world.add_child(mi)
		near[kind] = mi
	set_quality(view)

func _tile(b: int, tx: int, ty: int, seed: int, bare: bool, put: Callable) -> void:
	var tree := [] if bare else tree_at(b, tx, ty, seed)
	var fallen := log_at(b, tx, ty, seed) if tree.is_empty() and not bare else []
	if not tree.is_empty():
		var char_k := Color(.34, .31, .30) if b == WorldGen.BURNED else Color.WHITE
		put.call(tree[0], tx, ty, 0, tree[1], 1.0, char_k)
	elif not fallen.is_empty():
		put.call("log", tx, ty, 0, 1.6 * float(fallen[0]), 1.0, Color(.4, .37, .36) if b == WorldGen.BURNED else Color.WHITE)
	# ferns grow in drifts, with open ground between; low cover fills in
	var drift := smoothstep(.34, .66, WorldGen.vnoise(tx / 3.1, ty / 3.1, seed + 61))
	if b == WorldGen.FERN or b == WorldGen.FOREST:
		var open := b == WorldGen.FERN
		for s in 7 if open else 5:
			if s == 0 and not (tree.is_empty() and fallen.is_empty()): continue
			var h := WorldGen.fhash(tx * 7 + s, ty, seed + 71)
			var r := WorldGen.fhash(tx + s * 13, ty * 3 + s, seed + 23)
			if h < lerpf(.10, .92, drift) * (1.0 if open else .8):
				var tall := (.30 + r * r * .75) * lerpf(.8, 1.12, drift)
				put.call("fern_a" if WorldGen.fhash(tx, ty + s * 5, seed + 73) < .6 else "fern_b", tx, ty, s, tall, 1.05, Color(1.0, 1.0, .88) if open else Color(.80, .90, .85))
			elif h > (.985 if open else .988): put.call("cycad", tx, ty, s, .9 + r * .8, 1.0, Color.WHITE if open else Color(.85, .92, .85))
			elif open and h > .979: put.call("william", tx, ty, s, 1.6 + r * .8, 1.0, Color.WHITE)
		return
	for s in 3:
		var h := WorldGen.fhash(tx * 3 + s, ty, seed)
		var r := WorldGen.fhash(tx + s * 13, ty * 3 + s, seed + 23)
		var taken := s == 0 and not (tree.is_empty() and fallen.is_empty())
		var fern := "fern_a" if r < .6 else "fern_b"
		match b:
			WorldGen.SWAMP:
				if taken: continue
				if h < .36: put.call("horsetail", tx, ty, s, .8 + r * 1.3, 1.0, Color(.92, 1.0, .92))
			WorldGen.MUD:
				if taken: continue
				if h < .24: put.call("horsetail", tx, ty, s, .35 + r * r * 1.4, 1.0, Color(1.0, 1.0, .92))
				elif h < .30: put.call(fern, tx, ty, s, .3 + r * .3, 1.0, Color(1.0, 1.0, .9))
			WorldGen.FLATS:
				if s == 0 and h < .035: put.call("cycad", tx, ty, s, .7 + r * .7, 1.05, Color(1.08, 1.0, .80))
				elif s == 0 and h < .06: put.call("william", tx, ty, s, 1.3 + r * .9, 1.0, Color(1.08, 1.0, .82))
				elif s == 1 and h < .08: put.call("rock_a" if r < .5 else "rock_b", tx, ty, s, .18 + r * r * .9, 1.0, Color.WHITE)
				elif s == 1 and h < .08 + .30 * drift: put.call(fern, tx, ty, s, .25 + r * .35, 1.0, Color(1.25, 1.05, .70))
			WorldGen.UPLAND:
				if s < 2 and h < .13: put.call("rock_a" if r < .5 else "rock_b", tx, ty, s, .22 + r * r * r * 2.2, 1.0, Color.WHITE)
				elif s == 0 and h < .15: put.call("cycad", tx, ty, s, .7 + r * .4, 1.0, Color(1.05, 1.0, .85))
			WorldGen.CLIFF:
				if s == 0 and h < .6: put.call("rock_a" if r < .5 else "rock_b", tx, ty, s, 1.8 + h * 5, 1.0, Color(.92, .90, .88))
			WorldGen.BEACH:
				if s == 1 and h < .03: put.call("rock_b", tx, ty, s, .2 + r * .5, 1.0, Color(1.05, 1.02, .98))
			WorldGen.BURNED:
				if s == 1 and h < .22: put.call(fern, tx, ty, s, .22 + r * .25, 1.0, Color(1.1, 1.15, .7))

## The low cover on one square.
func _lay(at: Vector2i) -> void:
	var w := _view.sim.w
	var seed := _view.sim.seed
	var where: Array[Transform3D] = []
	var tone: Array[Color] = []
	var full: float = _shapes.tuft.tall
	for ty in range(at.y * PLOT, mini(WorldGen.H, (at.y + 1) * PLOT)):
		for tx in range(at.x * PLOT, mini(WorldGen.W, (at.x + 1) * PLOT)):
			var b := w.t[ty * WorldGen.W + tx]
			if b <= WorldGen.DEEP: continue
			var drift := smoothstep(.34, .66, WorldGen.vnoise(tx / 3.1, ty / 3.1, seed + 61))
			var many := 0.0
			var tall := .13
			var tint := Color(.90, .97, .66)
			match b:
				WorldGen.FERN: many = 7
				WorldGen.FOREST: many = 2; tint = Color(.70, .82, .62)
				WorldGen.MUD: many = .5; tall = .10; tint = Color(.9, .98, .7)
				WorldGen.FLATS: many = 1 + 5 * drift; tint = Color(1.35, 1.10, .62)
				WorldGen.UPLAND: many = .3 + 2 * drift; tall = .11; tint = Color(1.35, 1.08, .70)
				WorldGen.BEACH: many = .2; tint = Color(1.2, 1.1, .7)
			for s in int(many + WorldGen.fhash(tx * 3, ty, seed + 83)):
				var p := spot(tx, ty, s + 9) * M
				var ok := true
				for gone: Array in _bare: ok = ok and p.distance_to(gone[0]) >= gone[1]
				if not ok: continue
				var r := WorldGen.fhash(tx + s, ty * 9, seed + 79)
				var k := (tall + .24 * r) / full
				where.append(Transform3D(Basis(Vector3.UP, r * 40.0).scaled(Vector3(k * 1.7, k, k * 1.7)), Vector3(p.x, _view.height_at(p.x / M, p.y / M) - .03, p.y)))
				tone.append(Color(tint.r * (.84 + r * .30), tint.g * (.99 - r * .1), tint.b * (.82 + r * .28)))
	if where.is_empty():
		plots[at] = null
		return
	var mi := _many(_shapes.tuft.near, where.size())
	for i in where.size():
		mi.multimesh.set_instance_transform(i, where[i])
		mi.multimesh.set_instance_color(i, tone[i])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_instance_shader_parameter("edge", COVER_SEEN * _reach)
	_view.world.add_child(mi)
	plots[at] = mi

func _drop(at: Vector2i) -> void:
	if plots[at] != null: plots[at].queue_free()
	plots.erase(at)

## Which squares of low cover are wanted from here, nearest first, and which can go.
func _survey(here: Vector2) -> void:
	var size := PLOT * T * M
	var seen := COVER_SEEN * _reach + size * .71 + STEP
	for at: Vector2i in plots.keys():
		if ((Vector2(at) + Vector2(.5, .5)) * size).distance_to(here) > seen + size * 2: _drop(at)
	_due.clear()
	var n := int(ceil(seen / size))
	var mid := Vector2i((here / size).floor())
	for y in range(maxi(0, mid.y - n), mini(WorldGen.H / PLOT, mid.y + n + 1)):
		for x in range(maxi(0, mid.x - n), mini(WorldGen.W / PLOT, mid.x + n + 1)):
			var at := Vector2i(x, y)
			if not plots.has(at) and ((Vector2(at) + Vector2(.5, .5)) * size).distance_to(here) < seen: _due.append(at)
	_due.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return (Vector2(a) + Vector2(.5, .5)).distance_squared_to(here / size) < (Vector2(b) + Vector2(.5, .5)).distance_squared_to(here / size))

# ---------------- every frame ----------------
func set_quality(view: View) -> void:
	_reach = [.68, 1.0, 1.25][view.quality]
	_at = Vector2.INF
	for g in view.chunks:
		for mi in g.get_children():
			if not mi.has_meta("kind"): continue
			var kind: String = mi.get_meta("kind")
			if KIND.has(kind):
				mi.set_instance_shader_parameter("edge", KIND[kind].reach * _reach)
				mi.set_instance_shader_parameter("side", -1.0)
	for at: Vector2i in plots: if plots[at] != null: plots[at].set_instance_shader_parameter("edge", COVER_SEEN * _reach)
	for kind: String in near: near[kind].set_instance_shader_parameter("edge", KIND[kind].reach * _reach)

func follow(eye: Vector3) -> void:
	var here := Vector2(eye.x, eye.z)
	if here.distance_to(_at) < STEP:
		if not _due.is_empty(): _lay(_due.pop_front())      # one square a frame: none is close enough yet to be missed
		return
	var jumped := here.distance_to(_at) > 20.0              # just arrived: all of it now
	_at = here
	_survey(here)
	while jumped and not _due.is_empty(): _lay(_due.pop_front())
	var size := BIN * T * M
	var got: Dictionary = {}
	var far := int(ceil((TREES.reach * _reach + STEP) / size))
	var mid := Vector2i(floori(here.x / size), floori(here.y / size))
	for y in range(mid.y - far, mid.y + far + 1):
		for x in range(mid.x - far, mid.x + far + 1):
			var bin: Dictionary = bins.get(Vector2i(x, y), {})
			for kind: String in bin:
				var r: float = KIND[kind].reach * _reach + STEP
				var d := Vector2(maxf(0, absf(here.x - (x + .5) * size) - size * .5), maxf(0, absf(here.y - (y + .5) * size) - size * .5))
				if d.length() > r: continue
				for it: Array in bin[kind]:
					var o: Vector3 = it[0].origin
					if (o.x - here.x) * (o.x - here.x) + (o.z - here.y) * (o.z - here.y) < r * r:
						if not got.has(kind): got[kind] = []
						(got[kind] as Array).append(it)
	for kind: String in near:
		var mm: MultiMesh = near[kind].multimesh
		var list: Array = got.get(kind, [])
		if list.size() > mm.instance_count: mm.instance_count = list.size() + 100
		mm.visible_instance_count = list.size()
		near[kind].visible = not list.is_empty()
		for i in list.size():
			mm.set_instance_transform(i, list[i][0])
			mm.set_instance_color(i, list[i][1])

func weather(wind: float, dir: Vector2, wet: float) -> void:
	for k: String in _mats:
		var m: ShaderMaterial = _mats[k]
		m.set_shader_parameter("wind_strength", wind)
		m.set_shader_parameter("wind_dir", dir)
		m.set_shader_parameter("wetness", wet)

func set_leaf_glow(mult: float) -> void:
	var g := clampf(mult, 0.0, 3.0)
	if _mats.has("leaf"): (_mats.leaf as ShaderMaterial).set_shader_parameter("glow", 0.38 * g)
	if _mats.has("far"): (_mats.far as ShaderMaterial).set_shader_parameter("glow", 0.30 * g)

## Nothing grows within r metres of here any more (a nest stands on it).
func clear(view: View, at: Vector2, r: float) -> void:
	var gone := Transform3D(Basis().scaled(Vector3.ONE * .001), Vector3(at.x, -50, at.y))
	for i in view.chunks.size():
		if view.chunk_c[i].distance_to(at) > View.CH * T * M: continue
		for mi in view.chunks[i].get_children():
			if not mi.has_meta("kind") or (KIND.has(mi.get_meta("kind")) and KIND[mi.get_meta("kind")] == TREES): continue
			for k in mi.multimesh.instance_count:
				var o: Vector3 = mi.multimesh.get_instance_transform(k).origin
				if Vector2(o.x, o.z).distance_to(at) < r: mi.multimesh.set_instance_transform(k, gone)
	_bare.append([at, r])
	for plot: Vector2i in plots.keys():
		if ((Vector2(plot) + Vector2(.5, .5)) * PLOT * T * M).distance_to(at) < r + PLOT * T * M: _drop(plot)
	for bin: Vector2i in bins:
		if (Vector2(bin) + Vector2(.5, .5)).distance_to(at / (BIN * T * M)) > r / (BIN * T * M) + 1: continue
		for kind: String in bins[bin]:
			if KIND[kind] == TREES: continue
			bins[bin][kind] = (bins[bin][kind] as Array).filter(func(it: Array) -> bool: return Vector2(it[0].origin.x, it[0].origin.z).distance_to(at) >= r)
	_at = Vector2.INF
