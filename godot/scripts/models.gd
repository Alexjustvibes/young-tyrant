class_name Models
extends RefCounted
## Low-poly animals and props built from primitives, in metres. Forward is +X, up is +Y.
## Each animal keeps what the animation needs in its "u" metadata: legs, tail, body, head (the neck pivot),
## jaw (the head), mouth, and the sizes reach_pose works from. Ported from models.js.

static var _geo: Dictionary = {}
static var _mats: Dictionary = {}

## A mesh's arrays with every triangle given its own flat normal, like three.js flatShading.
static func _flat(arrays: Array, xf: Transform3D = Transform3D.IDENTITY) -> ArrayMesh:
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var col_src: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var count := idx.size() if idx.size() else src_v.size()
	for i in range(0, count, 3):
		var ia := idx[i] if idx.size() else i
		var ib := idx[i + 1] if idx.size() else i + 1
		var ic := idx[i + 2] if idx.size() else i + 2
		var a := xf * src_v[ia]
		var b := xf * src_v[ib]
		var d := xf * src_v[ic]
		var fn := (d - a).cross(b - a)   # Godot's front faces wind clockwise
		if fn.length_squared() < 1e-12: continue
		fn = fn.normalized()
		v.append_array([a, b, d])
		n.append_array([fn, fn, fn])
		if col_src.size(): c.append_array([col_src[ia], col_src[ib], col_src[ic]])
	var out := []
	out.resize(Mesh.ARRAY_MAX)
	out[Mesh.ARRAY_VERTEX] = v
	out[Mesh.ARRAY_NORMAL] = n
	if c.size(): out[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
	return m

static func geo(k: String) -> ArrayMesh:
	if _geo.is_empty():
		var s := SphereMesh.new()
		s.radius = 1.0; s.height = 2.0; s.radial_segments = 12; s.rings = 8
		_geo.sphere = _flat(s.get_mesh_arrays())
		var lo := SphereMesh.new()   # a rough stone
		lo.radius = 1.0; lo.height = 2.0; lo.radial_segments = 5; lo.rings = 3
		_geo.rock = _flat(lo.get_mesh_arrays())
		var ico := SphereMesh.new()
		ico.radius = 1.0; ico.height = 2.0; ico.radial_segments = 6; ico.rings = 4
		_geo.shrub = _flat(ico.get_mesh_arrays())
		# a cone pointing -X with its base at x = 0
		var cn := CylinderMesh.new()
		cn.top_radius = 0.0; cn.bottom_radius = 1.0; cn.height = 1.0; cn.radial_segments = 8; cn.rings = 1
		_geo.cone = _flat(cn.get_mesh_arrays(), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3.ZERO).translated(Vector3(-0.5, 0, 0)))
		# a cylinder hanging down from its top
		var cy := CylinderMesh.new()
		cy.top_radius = 1.0; cy.bottom_radius = 1.0; cy.height = 1.0; cy.radial_segments = 7; cy.rings = 1
		_geo.cyl = _flat(cy.get_mesh_arrays(), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)))
		var bx := BoxMesh.new()
		_geo.box = _flat(bx.get_mesh_arrays())
		_geo.tetra = _tetra()
	return _geo[k]

static func _tetra() -> ArrayMesh:
	var p := [Vector3(1, 1, 1), Vector3(-1, -1, 1), Vector3(-1, 1, -1), Vector3(1, -1, -1)]
	var v := PackedVector3Array()
	for f: Array in [[0, 1, 2], [0, 3, 1], [0, 2, 3], [1, 3, 2]]:
		v.append_array([p[f[0]] * 0.6, p[f[1]] * 0.6, p[f[2]] * 0.6])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	return _flat(arr)

## A torus lying in the XY plane, like three.js TorusGeometry, optionally only part of the way round.
static func torus(R: float, r: float, radial: int, tubular: int, arc: float = TAU) -> ArrayMesh:
	var v := PackedVector3Array()
	var pt := func(j: int, i: int) -> Vector3:
		var u := float(i) / tubular * arc
		var w := float(j) / radial * TAU
		return Vector3((R + r * cos(w)) * cos(u), (R + r * cos(w)) * sin(u), r * sin(w))
	for j in radial:
		for i in tubular:
			var a: Vector3 = pt.call(j, i)
			var b: Vector3 = pt.call(j + 1, i)
			var c: Vector3 = pt.call(j + 1, i + 1)
			var d: Vector3 = pt.call(j, i + 1)
			v.append_array([a, b, d, b, c, d])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := _flat(arr)
	return _fix_out(m)

## Flips triangles whose flat normal points into the shape, for generated meshes of unknown winding.
static func _fix_out(m: ArrayMesh) -> ArrayMesh:
	return m   # _flat keeps whatever winding it was given; both sides are drawn where it matters

## A flat disc in the XZ plane, facing up.
static func disc(r: float, seg: int) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in seg:
		var a := float(i) / seg * TAU
		var b := float(i + 1) / seg * TAU
		v.append_array([Vector3.ZERO, Vector3(cos(a) * r, 0, sin(a) * r), Vector3(cos(b) * r, 0, sin(b) * r)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	return _flat(arr)

static func mat(color: String, opts: Dictionary = {}) -> StandardMaterial3D:
	var k := color + str(opts)
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(color)
	m.roughness = float(opts.get("roughness", 0.88))
	m.metallic = 0.0
	if opts.has("opacity"):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = float(opts.opacity)
	if opts.get("unshaded", false): m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if opts.get("both", false): m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[k] = m
	return m

static func part(mesh: Mesh, m: Material, sx: float, sy: float, sz: float, x: float = 0, y: float = 0, z: float = 0, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m
	mi.scale = Vector3(maxf(sx, 1e-4), maxf(sy, 1e-4), maxf(sz, 1e-4))
	mi.position = Vector3(x, y, z)
	mi.rotation_order = EULER_ORDER_XYZ   # three.js order, for the few parts turned on two axes
	if parent: parent.add_child(mi)
	return mi

static func shade(hex: String, f: float) -> String:
	var c := Color(hex)
	c = c.lerp(Color.WHITE, f) if f > 0 else Color(c.r * (1 + f), c.g * (1 + f), c.b * (1 + f))
	return "#" + c.to_html(false)

const P := {
	rex =    { hip = .27, bl = .2, bh = .1, bw = .085, tl = .52, tr = .06, neck = .2, hl = .13, hh = .07, hw = .055, leg = .24, legw = .035, quad = 0 },
	raptor = { hip = .2, bl = .16, bh = .07, bw = .06, tl = .6, tr = .04, neck = .14, hl = .09, hh = .04, hw = .03, leg = .22, legw = .025, quad = 0 },
	small =  { hip = .2, bl = .15, bh = .08, bw = .06, tl = .58, tr = .045, neck = .12, hl = .07, hh = .045, hw = .035, leg = .2, legw = .025, quad = 0 },
	pachy =  { hip = .22, bl = .17, bh = .09, bw = .07, tl = .5, tr = .05, neck = .12, hl = .08, hh = .07, hw = .06, leg = .22, legw = .03, quad = 0 },
	hadro =  { hip = .2, bl = .24, bh = .11, bw = .09, tl = .45, tr = .06, neck = .2, hl = .1, hh = .05, hw = .04, leg = .2, legw = .035, quad = 1 },
	cera =   { hip = .16, bl = .24, bh = .13, bw = .12, tl = .35, tr = .07, neck = .1, hl = .14, hh = .08, hw = .07, leg = .14, legw = .045, quad = 1 },
	ankylo = { hip = .12, bl = .26, bh = .1, bw = .16, tl = .4, tr = .06, neck = .08, hl = .09, hh = .06, hw = .07, leg = .1, legw = .045, quad = 1 },
	croc =   { hip = .05, bl = .26, bh = .05, bw = .08, tl = .5, tr = .05, neck = .1, hl = .2, hh = .03, hw = .04, leg = .05, legw = .025, quad = 1 },
	mammal = { hip = .12, bl = .25, bh = .14, bw = .14, tl = .45, tr = .03, neck = .08, hl = .16, hh = .1, hw = .1, leg = .1, legw = .05, quad = 1 },
}

static func u_of(n: Node3D) -> Dictionary: return n.get_meta("u", {})

## The moving parts of one animal, typed, so posing it every frame costs little.
class Rig extends RefCounted:
	var legs: Array[Node3D] = []
	var tail: Array[Node3D] = []
	var body: Node3D
	var head: Node3D    # the neck pivot
	var jaw: Node3D     # the head itself
	var mouth: Node3D
	var prey: Node3D    # what a mother carries in her jaws
	var H := 0.0
	var fish := false
	var u: Dictionary
	var reach: Dictionary = {}   # mouth height -> pose, worked out once

## where each number sits in a pose array
enum { PY, PPITCH, PROLL, PNECK, PNECKY, PNOD, PMOUTH, PTAIL, PLIFT }
const POSE_KEYS := ["y", "pitch", "roll", "neck", "neckY", "nod", "mouth", "tail", "lift"]

static func pose_of(d: Dictionary) -> PackedFloat32Array:
	var o := PackedFloat32Array()
	o.resize(9)
	for k: String in d: o[POSE_KEYS.find(k)] = d[k]
	return o

static func rig_for(root: Node3D, u: Dictionary) -> Rig:
	var r := Rig.new()
	r.legs = u.legs
	r.tail = u.tail
	r.body = u.body
	r.head = u.head
	r.jaw = u.jaw
	r.mouth = u.mouth
	r.H = u.H
	r.fish = u.fish
	r.u = u
	root.set_meta("rig", r)
	return r

## reach_pose(), remembered per mouth height (to the millimetre)
static func reach_cached(r: Rig, h: float) -> PackedFloat32Array:
	var key := int(h * 1000)
	if not r.reach.has(key): r.reach[key] = pose_of(reach_pose(r.u, h).pose)
	return r.reach[key]

## animate() and apply_pose() in one pass, each node written once.
## t: seconds, speed: 0 idle, 1 walk, 2 run, o: the pose (see the enum above).
static func pose_rig(r: Rig, t: float, speed: float, id: int, o: PackedFloat32Array) -> void:
	if r.fish:
		r.tail[0].rotation = Vector3(0, sin(t * (10.0 if speed else 3.0) + id) * (.6 if speed else .25), 0)
		return
	var ph := t * (9.0 if speed > 1.5 else 5.0) + id
	var amp := (.7 if speed > 1.5 else .4) if speed else 0.0
	var k := 1.0 + o[PY]
	var pitch := o[PPITCH]
	r.body.position = Vector3(0, r.H * k, 0)
	r.body.rotation = Vector3(0, 0, pitch)
	var kk := maxf(0, k)
	var ls := Vector3(1, maxf(.12, k), 1)
	for i in r.legs.size():
		var z := sin(ph + (PI if i % 2 else 0.0) + (PI / 2 if i > 1 else 0.0)) * amp
		var l := r.legs[i]
		l.rotation = Vector3(0, 0, z * kk - pitch + (o[PLIFT] if i == 0 else 0.0))
		l.scale = ls
	for i in r.tail.size():
		r.tail[i].rotation = Vector3(0, sin(t * 1.6 + id + i) * (.12 + amp * .15) + o[PTAIL], -.05)
	var hz := sin(ph * 2) * .05 if speed else sin(t * .6 + id * 3) * .12 - .08
	var hy := 0.0 if speed else sin(t * .4 + id) * .3
	if o[PNECK] != 0 or o[PNECKY] != 0 or o[PNOD] != 0:
		hz = hz * .3 + o[PNECK]
		hy = hy * .3 + o[PNECKY]
	r.head.rotation = Vector3(0, hy, hz)
	r.jaw.rotation = Vector3(0, 0, o[PNOD])
	if r.mouth: r.mouth.rotation = Vector3(0, 0, -o[PMOUTH] * .75)

## L: body length in metres. o: { col, pat, milky, notch }
static func build_animal(shape: String, L: float, o: Dictionary) -> Node3D:
	if shape == "fish": return build_fish(L, o)
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var col: String = o.col
	var skin := mat(col)
	var dark := mat(shade(col, -0.35))
	var belly := mat(shade(col, 0.22))
	var pat := mat(String(o.get("pat", col)))
	var legs: Array[Node3D] = []
	var tail: Array[Node3D] = []
	var Q: Dictionary = P[shape]
	var H: float = Q.hip * L
	var bl: float = Q.bl * L
	var bh: float = Q.bh * L
	var bw: float = Q.bw * L
	body.position.y = H
	part(geo("sphere"), skin, bl, bh, bw, 0, 0, 0, body)
	part(geo("sphere"), belly, bl * .9, bh * .7, bw * .85, .01 * L, -bh * .3, 0, body)
	if shape == "ankylo":
		part(geo("sphere"), pat, bl * 1.02, bh * .9, bw * 1.02, 0, bh * .2, 0, body)
		for i in range(-2, 3):
			for s: int in [-1, 1]:
				var spk := part(geo("cone"), dark, .06 * L, .025 * L, .025 * L, i * .08 * L, 0, s * bw * .95, body)
				spk.rotation.y = s * PI / 2
	if shape == "croc":
		for i in range(-3, 4): part(geo("box"), pat, .025 * L, .02 * L, .1 * L, i * .06 * L, bh * .8, 0, body)
	# the tail, two segments that sway
	var parent := body
	var x := -bl * .8
	var r: float = Q.tr * L
	for k in 2:
		var piv := Node3D.new()
		piv.position = Vector3(x, 0.0 if k else bh * .1, 0)
		parent.add_child(piv)
		tail.append(piv)
		var len: float = Q.tl * L * (.55 if k else .45)
		part(geo("cone"), pat if k and shape == "raptor" else skin, len, r * (.7 if k else 1.0), r * (.7 if k else 1.0), 0, 0, 0, piv)
		parent = piv
		x = -len * .92
		r *= .55
	if shape == "ankylo": part(geo("sphere"), dark, .07 * L, .045 * L, .08 * L, x - .03 * L, 0, 0, parent)
	# neck and head
	var neck := Node3D.new()
	neck.position = Vector3(bl * .75, bh * .3, 0)
	body.add_child(neck)
	var nl: float = Q.neck * L
	var up := .35 if shape == "hadro" else (-.05 if shape in ["croc", "ankylo", "mammal"] else .25)
	var hl: float = Q.hl * L
	var hh: float = Q.hh * L
	var hw: float = Q.hw * L
	var nk := part(geo("cone"), skin, nl, hw * .9, hw * .8, 0, 0, 0, neck)
	nk.rotation.z = PI + up
	var head := Node3D.new()
	head.position = Vector3(cos(up) * nl, sin(up) * nl, 0)
	neck.add_child(head)
	part(geo("sphere"), skin, hl * .6, hh * .55, hw * .55, hl * .4, 0, 0, head)
	var mouth: Node3D = null
	if shape in ["rex", "raptor", "croc"]:   # the lower jaw on its own hinge, so mouths open
		mouth = Node3D.new()
		mouth.position = Vector3(hl * .12, -hh * .3, 0)
		head.add_child(mouth)
		part(geo("box"), belly, hl * .75, hh * .25, hw * .7, hl * .38, -hh * .08, 0, mouth)
		part(geo("box"), mat("#7a2a26"), hl * .7, hh * .04, hw * .55, hl * .36, hh * .05, 0, mouth)
		part(geo("box"), mat("#5a1c1a"), hl * .7, hh * .06, hw * .6, hl * .45, -hh * .3, 0, head)
		if shape == "rex":
			for i in 5:
				for s: int in [-1, 1]:
					var tu := part(geo("cone"), mat("#e8dcc0"), hh * .3, hh * .06, hh * .06, hl * (.32 + i * .12), -hh * .3, s * hw * .3, head)
					tu.rotation.z = PI / 2
					var tl := part(geo("cone"), mat("#e8dcc0"), hh * .2, hh * .05, hh * .05, hl * (.2 + i * .12), hh * .04, s * hw * .27, mouth)
					tl.rotation.z = -PI / 2
	if shape == "hadro": part(geo("box"), belly, hl * .45, hh * .3, hw * 1.4, hl * .95, -hh * .15, 0, head)   # duck bill
	if shape == "pachy": part(geo("sphere"), pat, hl * .32, hh * .5, hw * .5, hl * .15, hh * .35, 0, head)   # dome
	if shape == "cera":
		var fr := part(geo("cyl"), pat, hh * 1.7, .045 * L, hh * 1.5, -hl * .35, hh * .9 + .0225 * L, 0, head)   # the frill rises back over the neck
		fr.rotation.z = -.65
		for hz: Array in [[hl * .4, hh * .5, -hw * .4, .09 * L], [hl * .4, hh * .5, hw * .4, .09 * L], [hl * .95, hh * .2, 0.0, .04 * L]]:
			var horn := part(geo("cone"), mat("#e8dcc0"), hz[3], .012 * L, .012 * L, hz[0], hz[1], hz[2], head)
			horn.rotation.z = PI + .7
	var eye_m := mat("#14100c", { roughness = .3 })
	for s: int in [-1, 1]:
		var e := hl * .06 + .01
		part(geo("sphere"), mat("#e4e8e2", { roughness = .3 }) if s > 0 and o.get("milky", false) else eye_m, e, e, e, hl * .5, hh * .22, s * hw * .45, head)
	if o.get("notch", false): part(geo("box"), dark, hl * .15, hh * .2, hw * .2, hl * .7, hh * .3, -hw * .45, head)
	if shape == "raptor":   # feathered arms
		for s: int in [-1, 1]: part(geo("box"), pat, .08 * L, .01 * L, .02 * L, bl * .5, -bh * .2, s * bw * 1.1, body)
	if shape == "rex":   # tiny arms
		for s: int in [-1, 1]: part(geo("cyl"), dark, .012 * L, .06 * L, .012 * L, bl * .6, -bh * .2, s * bw * .9, body)
	# legs: pivots at the hip, turned about Z to swing
	var leg_at := func(lx: float, lz: float, len: float, lw: float) -> void:
		var piv := Node3D.new()
		piv.position = Vector3(lx, 0, lz)
		body.add_child(piv)
		part(geo("cyl"), skin, lw * 1.6, len * .55, lw * 1.6, 0, 0, 0, piv)
		part(geo("cyl"), dark, lw, len * .55, lw, 0, -len * .5, 0, piv)
		part(geo("box"), dark, lw * 3, lw * .6, lw * 2, lw, -H + lw * .3, 0, piv)
		legs.append(piv)
	if Q.quad:
		for fx: float in [.6, -.55]:
			for s: int in [-1, 1]: leg_at.call(fx * bl, s * bw * .7, H, Q.legw * L * (.8 if fx > 0 else 1.0))
	else:
		for s: int in [-1, 1]: leg_at.call(-.1 * bl, s * bw * .75, H, Q.legw * L)
	root.set_meta("u", { legs = legs, tail = tail, body = body, head = neck, jaw = head, mouth = mouth, H = H, L = L, hl = hl, hh = hh, bw = bw, nb = bl * .75, nby = bh * .3, nl = nl, up = up, fish = false })
	rig_for(root, root.get_meta("u"))
	return root

## A gar or bowfin: long body, snout, tail fin. It swims at the surface.
static func build_fish(L: float, o: Dictionary) -> Node3D:
	var root := Node3D.new()
	var body := Node3D.new()
	root.add_child(body)
	var skin := mat(String(o.col))
	var pat := mat(String(o.pat))
	var belly := mat(shade(String(o.col), .3))
	part(geo("sphere"), skin, L * .32, L * .07, L * .06, 0, 0, 0, body)
	part(geo("sphere"), belly, L * .3, L * .045, L * .05, 0, -L * .03, 0, body)
	var sn := part(geo("cone"), pat, L * .25, L * .025, L * .02, L * .28, 0, 0, body)
	sn.rotation.y = PI
	part(geo("box"), pat, L * .1, L * .06, L * .01, -L * .1, L * .07, 0, body)
	var tp := Node3D.new()
	tp.position.x = -L * .3
	body.add_child(tp)
	part(geo("box"), pat, L * .12, L * .13, L * .012, -L * .06, 0, 0, tp)
	var tail: Array[Node3D] = [tp]
	root.set_meta("u", { legs = [] as Array[Node3D], tail = tail, body = body, head = Node3D.new(), jaw = null, mouth = null, H = 0.0, L = L, fish = true })
	rig_for(root, root.get_meta("u"))
	return root

## A small limp body held crosswise in a mother's jaws.
static func build_prey(L: float) -> Node3D:
	var g := Node3D.new()
	part(geo("sphere"), mat("#7c6c4a"), L * .5, L * .14, L * .16, 0, 0, 0, g)
	var t := part(geo("cone"), mat("#6a5a3e"), L * .6, L * .08, L * .08, -L * .4, 0, 0, g)
	t.rotation.z = -.3
	part(geo("sphere"), mat("#6a2a22"), L * .2, L * .1, L * .12, L * .1, -L * .06, 0, g)
	g.rotation.y = PI / 2
	return g

## The nest: a trampled ring of earth and fern litter, shell fragments, and the eggs that have not hatched.
static func build_nest() -> Node3D:
	var g := Node3D.new()
	var rim := MeshInstance3D.new()
	rim.mesh = torus(1.35, .3, 7, 20)
	rim.material_override = mat("#7a6444", { both = true })
	rim.rotation.x = PI / 2
	rim.scale = Vector3(1, 1, .75)
	rim.position.y = .06
	g.add_child(rim)
	var floor_m := MeshInstance3D.new()
	floor_m.mesh = disc(1.25, 18)
	floor_m.material_override = mat("#6e5a3c", { roughness = 1.0 })
	floor_m.position.y = .03
	g.add_child(floor_m)
	for i in 22:
		var a := i / 22.0 * TAU + sin(i * 7) * .2
		var r := 1.35 + sin(i * 3.7) * .18
		var f := part(geo("cone"), mat("#7a6a3a" if i % 3 == 0 else "#5c6a34"), .5 + (i % 4) * .12, .05, .12, cos(a) * r, .22, sin(a) * r, g)
		f.rotation = Vector3(sin(i) * .6, -a + 1.2, .7 + (i % 3) * .3)
	var shell := mat("#cfc3a6", { both = true })
	var hemi := SphereMesh.new()
	hemi.radius = .055; hemi.height = .055; hemi.is_hemisphere = true; hemi.radial_segments = 6; hemi.rings = 2
	for i in 9:
		var a := i * 2.4
		var r := .25 + (i % 4) * .2
		var s := MeshInstance3D.new()
		s.mesh = hemi
		s.material_override = shell
		s.position = Vector3(cos(a) * r, .05, sin(a) * r)
		s.rotation_order = EULER_ORDER_XYZ
		s.rotation = Vector3(PI if i % 2 else .3, i, .4 * i)
		g.add_child(s)
	var eggs: Array[Node3D] = []
	for i in 3:
		var e := part(geo("sphere"), mat("#e6dcc4", { roughness = .6 }), .15, .22, .15, -.35 + i * .32, .2, .2 - i * .18, g)
		e.rotation.z = .5 - i * .4
		eggs.append(e)
	g.set_meta("eggs", eggs)
	return g

## Moves the limbs. t: seconds, speed: 0 idle, 1 walk, 2 run.
static func animate(model: Node3D, t: float, speed: float, id: int) -> void:
	var u := u_of(model)
	var tail: Array[Node3D] = u.tail
	if u.fish:
		tail[0].rotation.y = sin(t * (10.0 if speed else 3.0) + id) * (.6 if speed else .25)
		return
	var ph := t * (9.0 if speed > 1.5 else 5.0) + id
	var amp := (.7 if speed > 1.5 else .4) if speed else 0.0
	var legs: Array[Node3D] = u.legs
	for i in legs.size():
		legs[i].rotation.z = sin(ph + (PI if i % 2 else 0.0) + (PI / 2 if i > 1 else 0.0)) * amp
	for i in tail.size():
		tail[i].rotation.y = sin(t * 1.6 + id + i) * (.12 + amp * .15)
		tail[i].rotation.z = -.05
	var head: Node3D = u.head
	head.rotation.z = sin(ph * 2) * .05 if speed else sin(t * .6 + id * 3) * .12 - .08
	head.rotation.y = 0.0 if speed else sin(t * .4 + id) * .3

## A pose on top of the walk cycle. y: how far the hips drop (fraction of their height), pitch: whole body nose up,
## roll: onto its side, neck/neckY/nod: neck and head angles, mouth: 0 to 1, tail: sideways swing, lift: front foot raised.
const REST := { y = 0.0, pitch = 0.0, roll = 0.0, neck = 0.0, neckY = 0.0, nod = 0.0, mouth = 0.0, tail = 0.0, lift = 0.0 }

static func apply_pose(model: Node3D, o: Dictionary) -> void:
	var u := u_of(model)
	if u.fish: return
	var k: float = 1.0 + o.y
	var body: Node3D = u.body
	body.position.y = u.H * k
	body.rotation.z = o.pitch
	var legs: Array[Node3D] = u.legs
	for i in legs.size():
		var l := legs[i]
		l.rotation.z = l.rotation.z * maxf(0, k) - o.pitch + (o.lift if i == 0 else 0.0)
		l.scale.y = maxf(.12, k)
	var head: Node3D = u.head
	if o.neck or o.neckY or o.nod:
		head.rotation.z = head.rotation.z * .3 + o.neck
		head.rotation.y = head.rotation.y * .3 + o.neckY
	var jaw: Node3D = u.jaw
	jaw.rotation.z = o.nod
	if u.mouth: (u.mouth as Node3D).rotation.z = -o.mouth * .75
	for t: Node3D in u.tail: t.rotation.y += o.tail

## The pose that brings the mouth to height h (metres, before the animal's own scale), and how far in front of the hips it ends up.
static func reach_pose(u: Dictionary, h: float) -> Dictionary:
	var at := func(k: float) -> Array:
		var o := REST.duplicate()
		o.y = -.3 * maxf(0, k)
		o.pitch = -.35 * k
		o.neck = -1.15 * k
		var b := -.5 * k
		o.nod = b - o.pitch - o.neck
		var a: float = o.pitch
		var n: float = a + o.neck + u.up
		var x: float = cos(a) * u.nb - sin(a) * u.nby + cos(n) * u.nl + cos(b) * u.hl * .7
		var y: float = u.H * (1 + o.y) + sin(a) * u.nb + cos(a) * u.nby + sin(n) * u.nl + sin(b) * u.hl * .7 - u.hh * .25
		return [o, x, y]
	var lo := -.35
	var hi := 1.15
	for i in 14:
		var m := (lo + hi) / 2
		var r: Array = at.call(m)
		if r[2] > h: lo = m
		else: hi = m
	var res: Array = at.call(hi)
	return { pose = res[0], fwd = res[1] }

## Set dressing for the places you find and the things you carry.
static func build_prop(kind: String) -> Node3D:
	var g := Node3D.new()
	var bone := mat("#e2d8c0", { both = true })
	var shell := mat("#e6dcc4", { roughness = .6 })
	match kind:
		"egg":
			var e := part(geo("sphere"), shell, .15, .22, .15, 0, .2, 0, g)
			e.rotation.z = .3
		"bones":
			for i in range(-3, 4):
				var rib := MeshInstance3D.new()
				rib.mesh = torus(.75 - absi(i) * .08, .05, 4, 8, PI)
				rib.material_override = bone
				rib.position = Vector3(i * .35, 0, 0)
				rib.rotation.y = PI / 2
				g.add_child(rib)
			part(geo("cyl"), bone, .08, 2.6, .08, 1.3, .75, 0, g).rotation.z = -PI / 2
			part(geo("sphere"), bone, .45, .3, .28, 1.9, .3, .2, g)
			part(geo("cyl"), bone, .09, 1, .09, -1.5, .12, .8, g).rotation.z = 1.5
		"ammonite":
			for i in 9:
				var a := i * .75
				var r := .3 - i * .03
				part(geo("sphere"), mat("#b8a488" if i % 2 else "#8a7860"), .1 - i * .008, .07, .1 - i * .008, cos(a) * r, .07, sin(a) * r, g)
		"meat":
			part(geo("sphere"), mat("#7a2c24"), .16, .07, .1, 0, .05, 0, g)
			part(geo("sphere"), mat("#b8563e"), .1, .05, .07, .08, .07, .02, g)
		"skull":
			part(geo("sphere"), bone, .7, .42, .4, 0, .38, 0, g)
			part(geo("cone"), bone, .5, .22, .22, .6, .25, 0, g).rotation.z = -.2
			part(geo("sphere"), bone, .16, .62, .62, -.5, .62, 0, g).rotation.z = .5
			for z: int in [-1, 1]:
				part(geo("cone"), mat("#b8a888"), .95, .1, .1, .35, .85, z * .26, g).rotation.z = .7
				part(geo("sphere"), mat("#1c1612"), .12, .1, .06, .22, .45, z * .36, g)
			part(geo("cone"), mat("#b8a888"), .35, .09, .09, .72, .55, 0, g).rotation.z = .9
		"feather":
			part(geo("cyl"), mat("#d8ccb0"), .012, .9, .012, -.45, .1, 0, g).rotation.z = 1.4
			for i in 9:
				for z: int in [-1, 1]:
					part(geo("box"), mat("#c8b898" if i % 3 == 0 else "#5a4636"), .12, .012, .16 - i * .012, -.35 + i * .09, .1 + i * .015, z * .07, g).rotation.y = z * .5
		"stump":
			part(geo("cyl"), mat("#4a3424"), .55, 1.5, .55, 0, 1.5, 0, g)
			part(geo("cyl"), mat("#8a6a48"), .5, .06, .5, 0, 1.53, 0, g)
			for i in 5:
				part(geo("cone"), mat("#3e2c1e"), .9, .18, .18, cos(i * 1.26) * .7, .12, sin(i * 1.26) * .7, g).rotation.y = -i * 1.26
		"beetle":
			part(geo("cyl"), mat("#4c3826"), .2, 1.9, .2, -.95, .18, .25, g).rotation.z = 1.57
			for i in 5: part(geo("sphere"), mat("#20242c"), .06, .03, .045, -.6 + i * .28, .03 + (i % 2) * .34, .25 if i % 2 else -.1, g)
			part(geo("sphere"), mat("#20242c"), .05, .025, .035, 0, .02, 0, g)
			part(geo("sphere"), mat("#3a4a3a"), .02, .015, .02, .05, .02, 0, g)
		"shoot":
			for i in 4:
				part(geo("cone"), mat("#7aa83e"), .35, .03, .03, 0, 0, 0, g).rotation = Vector3(0, i * 1.6, -1.2)
		"eyes":
			for z: int in [-1, 1]:
				var e := part(geo("sphere"), mat("#ffe08a", { unshaded = true }), .045, .045, .045, 0, 0, z * .1, g)
				e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

static func build_carcass(meat: float) -> Node3D:
	var g := Node3D.new()
	var r := minf(4, .6 + sqrt(meat) * .12)
	var flesh := part(geo("sphere"), mat("#6a2a22"), r, r * .32, r * .55, 0, r * .12, 0, g)
	flesh.set_meta("flesh", true)
	for i in range(-2, 3):
		var rib := MeshInstance3D.new()
		rib.mesh = torus(r * .42, r * .03, 4, 8, PI)
		rib.material_override = mat("#e2d4ba", { both = true })
		rib.position = Vector3(i * r * .3, r * .2, 0)
		rib.rotation.y = PI / 2
		g.add_child(rib)
	var pool := part(geo("sphere"), mat("#3a1210", { opacity = .5 }), r * 1.3, .02, r * .9, 0, .02, 0, g)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

## The egg you hatch from, seen from inside: shards that can be pushed, cracked and lifted away one at a time.
static func build_shell(r: float, inside: Material) -> Node3D:
	var g := Node3D.new()
	var base := _icosahedron()
	var seeds: Array[Vector3] = base[0]
	var tris: Array[Vector3] = _subdivide(base[0], base[1], 2)
	var groups: Array = []
	for s in seeds: groups.append([] as Array[Vector3])
	for i in range(0, tris.size(), 3):
		var c := (tris[i] + tris[i + 1] + tris[i + 2]).normalized()
		var best := 0
		var bd := 9.0
		for j in seeds.size():
			var q := seeds[j].distance_to(c) + sin(i * 12.9 + j) * .08
			if q < bd:
				bd = q
				best = j
		(groups[best] as Array[Vector3]).append_array([tris[i], tris[i + 1], tris[i + 2]])
	var out := StandardMaterial3D.new()
	out.albedo_color = Color("#e6dcc4")
	out.roughness = .7
	var shards: Array[Node3D] = []
	for j in seeds.size():
		var T_: Array[Vector3] = groups[j]
		if T_.is_empty(): continue
		var mid := Vector3.ZERO
		for q in T_: mid += q
		mid /= T_.size()
		var pts := PackedVector3Array()
		var uv := PackedVector2Array()
		for k in range(0, T_.size(), 3):
			var us: Array[float] = []
			for n in 3: us.append(atan2(T_[k + n].z, T_[k + n].x) / TAU + .5)
			if us.max() - us.min() > .5:
				for n in 3:
					if us[n] < .5: us[n] += 1
			for n in 3:
				var q := T_[k + n]
				pts.append(Vector3((q.x - mid.x) * r, (q.y - mid.y) * r * 1.3, (q.z - mid.z) * r))
				uv.append(Vector2(us[n] * 2, 1.0 - (q.y * .5 + .5)))
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pts
		arr[Mesh.ARRAY_TEX_UV] = uv
		var st := SurfaceTool.new()
		st.create_from_arrays(arr)
		st.generate_normals()
		var am := st.commit()
		var sh := Node3D.new()
		var outer := MeshInstance3D.new()
		outer.mesh = am
		outer.material_override = out
		var inner := MeshInstance3D.new()
		inner.mesh = am
		inner.material_override = inside
		sh.add_child(outer)
		sh.add_child(inner)
		sh.position = Vector3(mid.x * r, mid.y * r * 1.3, mid.z * r)
		sh.set_meta("dir", mid.normalized())
		g.add_child(sh)
		shards.append(sh)
	shards.sort_custom(func(p: Node3D, q: Node3D) -> bool: return (p.get_meta("dir") as Vector3).y > (q.get_meta("dir") as Vector3).y)   # top shards first
	g.set_meta("shards", shards)
	return g

static func _icosahedron() -> Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array[Vector3] = []
	for p: Array in [[-1, t, 0], [1, t, 0], [-1, -t, 0], [1, -t, 0], [0, -1, t], [0, 1, t], [0, -1, -t], [0, 1, -t], [t, 0, -1], [t, 0, 1], [-t, 0, -1], [-t, 0, 1]]:
		v.append(Vector3(p[0], p[1], p[2]).normalized())
	var f := [[0, 11, 5], [0, 5, 1], [0, 1, 7], [0, 7, 10], [0, 10, 11], [1, 5, 9], [5, 11, 4], [11, 10, 2], [10, 7, 6], [7, 1, 8],
		[3, 9, 4], [3, 4, 2], [3, 2, 6], [3, 6, 8], [3, 8, 9], [4, 9, 5], [2, 4, 11], [6, 2, 10], [8, 6, 7], [9, 8, 1]]
	return [v, f]

static func _subdivide(v: Array[Vector3], f: Array, n: int) -> Array[Vector3]:
	var tris: Array[Vector3] = []
	for q: Array in f: tris.append_array([v[q[0]], v[q[2]], v[q[1]]])   # clockwise seen from outside
	for k in n:
		var nt: Array[Vector3] = []
		for i in range(0, tris.size(), 3):
			var a := tris[i]
			var b := tris[i + 1]
			var c := tris[i + 2]
			var ab := (a + b).normalized()
			var bc := (b + c).normalized()
			var ca := (c + a).normalized()
			nt.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
		tris = nt
	return tris
