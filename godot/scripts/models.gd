class_name Models
extends RefCounted
## Low-poly animals and props built from sculpted, merged flat-shaded geometry, in metres.
## Forward is +X, up is +Y. Each animal keeps what the animation needs in its "u" metadata:
## legs, tail, body, head (the neck pivot), jaw (the head), mouth, and the sizes reach_pose works from.

static var _geo: Dictionary = {}
static var _prim: Dictionary = {}
static var _mats: Dictionary = {}
static var _animal_cache: Dictionary = {}
static var _prop_cache: Dictionary = {}
static var _nest_mesh: ArrayMesh = null
static var _egg_mesh: ArrayMesh = null
static var _prey_cache: Dictionary = {}
static var _fp_claws_cache: Dictionary = {}

## A mesh's arrays with every triangle given its own flat normal, like three.js flatShading.
static func _flat(arrays: Array, xf: Transform3D = Transform3D.IDENTITY) -> ArrayMesh:
	var src_v: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	var col_src: PackedColorArray = arrays[Mesh.ARRAY_COLOR] if arrays.size() > Mesh.ARRAY_COLOR and arrays[Mesh.ARRAY_COLOR] != null else PackedColorArray()
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	var flip := xf.basis.determinant() < 0.0
	var count := idx.size() if idx.size() else src_v.size()
	for i in range(0, count, 3):
		var ia := idx[i] if idx.size() else i
		var ib := idx[i + 1] if idx.size() else i + 1
		var ic := idx[i + 2] if idx.size() else i + 2
		var a := xf * src_v[ia]
		var b := xf * (src_v[ic] if flip else src_v[ib])
		var d := xf * (src_v[ib] if flip else src_v[ic])
		var fn := (d - a).cross(b - a)   # Godot's front faces wind clockwise
		if fn.length_squared() < 1e-12: continue
		fn = fn.normalized()
		v.append(a); v.append(b); v.append(d)
		n.append(fn); n.append(fn); n.append(fn)
		if col_src.size():
			c.append(col_src[ia])
			c.append(col_src[ic] if flip else col_src[ib])
			c.append(col_src[ib] if flip else col_src[ic])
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

## Lightweight source triangle lists [PackedVector3Array, PackedInt32Array] used when baking merged meshes.
static func _prim_arrays(k: String) -> Array:
	if _prim.is_empty():
		var store := func(name: String, arrays: Array, xf: Transform3D = Transform3D.IDENTITY) -> void:
			var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
			var si: PackedInt32Array = arrays[Mesh.ARRAY_INDEX] if arrays[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var tv := PackedVector3Array()
			tv.resize(sv.size())
			for i in sv.size(): tv[i] = xf * sv[i]
			if si.is_empty():
				si = PackedInt32Array()
				si.resize(sv.size())
				for i in sv.size(): si[i] = i
			_prim[name] = [tv, si]
		var s := SphereMesh.new()
		s.radius = 1.0; s.height = 2.0; s.radial_segments = 8; s.rings = 5
		store.call("sphere", s.get_mesh_arrays())
		var slo := SphereMesh.new()
		slo.radius = 1.0; slo.height = 2.0; slo.radial_segments = 6; slo.rings = 4
		store.call("sphere_lo", slo.get_mesh_arrays())
		var bx := BoxMesh.new()
		store.call("box", bx.get_mesh_arrays())
		# cone pointing +X, base at x = 0, tip at x = +1
		var cp := CylinderMesh.new()
		cp.top_radius = 0.0; cp.bottom_radius = 1.0; cp.height = 1.0; cp.radial_segments = 6; cp.rings = 1
		store.call("cone_px", cp.get_mesh_arrays(), Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(0.5, 0, 0)))
		# cone pointing -X, base at x = 0, tip at x = -1
		store.call("cone_nx", cp.get_mesh_arrays(), Transform3D(Basis(Vector3.BACK, PI / 2), Vector3(-0.5, 0, 0)))
		# cone pointing +Y, base at y = 0, tip at y = +1
		store.call("cone_py", cp.get_mesh_arrays(), Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))
		# cone pointing -Y, base at y = 0, tip at y = -1
		store.call("cone_ny", cp.get_mesh_arrays(), Transform3D(Basis(Vector3.BACK, PI), Vector3(0, -0.5, 0)))
		# cylinder centered at origin along Y
		var cy := CylinderMesh.new()
		cy.top_radius = 1.0; cy.bottom_radius = 1.0; cy.height = 1.0; cy.radial_segments = 7; cy.rings = 1
		store.call("cyl_c", cy.get_mesh_arrays())
		store.call("cyl", cy.get_mesh_arrays(), Transform3D(Basis.IDENTITY, Vector3(0, -0.5, 0)))
		# 4-sided sharp tooth/claw pyramid pointing +Y (base at y = 0, tip at y = 1)
		var py := CylinderMesh.new()
		py.top_radius = 0.0; py.bottom_radius = 1.0; py.height = 1.0; py.radial_segments = 4; py.rings = 1
		store.call("spike_py", py.get_mesh_arrays(), Transform3D(Basis.IDENTITY, Vector3(0, 0.5, 0)))
		store.call("spike_ny", py.get_mesh_arrays(), Transform3D(Basis(Vector3.BACK, PI), Vector3(0, -0.5, 0)))
		store.call("spike_px", py.get_mesh_arrays(), Transform3D(Basis(Vector3.BACK, -PI / 2), Vector3(0.5, 0, 0)))
		# flat-bottomed hemisphere for eggshell fragments
		var hm := SphereMesh.new()
		hm.radius = 1.0; hm.height = 1.0; hm.is_hemisphere = true; hm.radial_segments = 6; hm.rings = 3
		store.call("hemi", hm.get_mesh_arrays())
	return _prim[k]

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
	m.metallic = float(opts.get("metallic", 0.0))
	if opts.has("opacity"):
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color.a = float(opts.opacity)
	if opts.get("unshaded", false): m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if opts.get("both", false): m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats[k] = m
	return m

## Shared vertex-colored material for merged low-poly creature & prop meshes.
static func _vmat(roughness: float = 0.85, both: bool = false, metallic: float = 0.0, unshaded: bool = false, alpha: bool = false) -> StandardMaterial3D:
	var k := "v|%.2f|%d|%.2f|%d|%d" % [roughness, int(both), metallic, int(unshaded), int(alpha)]
	if _mats.has(k): return _mats[k]
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = roughness
	m.metallic = metallic
	if both: m.cull_mode = BaseMaterial3D.CULL_DISABLED
	if unshaded: m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	if alpha: m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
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

static func _col_shade(c: Color, f: float) -> Color:
	return c.lerp(Color.WHITE, f) if f > 0.0 else Color(c.r * (1.0 + f), c.g * (1.0 + f), c.b * (1.0 + f), c.a)

static func _xf(pos: Vector3, scl: Vector3 = Vector3.ONE, rot: Vector3 = Vector3.ZERO) -> Transform3D:
	return Transform3D(Basis.from_euler(rot, EULER_ORDER_XYZ).scaled_local(scl), pos)

## Vertex-colored flat-shaded mesh builder: merges dozens of sculpted primitives & lofted organic forms into 1 ArrayMesh.
class MeshBuf extends RefCounted:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()

	func add_tri(a: Vector3, b: Vector3, d: Vector3, col: Color) -> void:
		var fn := (d - a).cross(b - a)
		if fn.length_squared() < 1e-14: return
		fn = fn.normalized()
		v.append(a); v.append(b); v.append(d)
		n.append(fn); n.append(fn); n.append(fn)
		c.append(col); c.append(col); c.append(col)

	func add_quad(a: Vector3, b: Vector3, d: Vector3, e: Vector3, col: Color) -> void:
		add_tri(a, b, d, col)
		add_tri(a, d, e, col)

	func add_prim(kind: String, col: Color, pos: Vector3, scl: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
		add_prim_xf(kind, col, Models._xf(pos, scl, rot))

	func add_prim_xf(kind: String, col: Color, xf: Transform3D) -> void:
		var pa := Models._prim_arrays(kind)
		var sv: PackedVector3Array = pa[0]
		var si: PackedInt32Array = pa[1]
		var flip := xf.basis.determinant() < 0.0
		for i in range(0, si.size(), 3):
			var a := xf * sv[si[i]]
			var b := xf * sv[si[i + (2 if flip else 1)]]
			var d := xf * sv[si[i + (1 if flip else 2)]]
			add_tri(a, b, d, col)

	## Places a +X-oriented primitive (spike_px / cone_px) pointing exactly along dir_x.
	func add_oriented(kind: String, col: Color, pos: Vector3, dir_x: Vector3, scl: Vector3, up_hint: Vector3 = Vector3.UP) -> void:
		var xa := dir_x.normalized()
		if xa.length_squared() < 1e-8: xa = Vector3.RIGHT
		var uh := up_hint if absf(xa.dot(up_hint)) < 0.96 else Vector3.RIGHT
		var za := xa.cross(uh).normalized()
		var ya := za.cross(xa).normalized()
		var bs := Basis(xa, ya, za).scaled_local(scl)
		add_prim_xf(kind, col, Transform3D(bs, pos))

	## Adds a tube/arch along a 3D curve (great for ribs, horns, curved tails, ammonite spirals).
	func add_torus_arc(R: float, r: float, radial: int, tubular: int, arc: float, col: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> void:
		var xf := Models._xf(pos, scl, rot)
		var flip := xf.basis.determinant() < 0.0
		for j in radial:
			var w0 := float(j) / radial * TAU
			var w1 := float(j + 1) / radial * TAU
			for i in tubular:
				var u0 := float(i) / tubular * arc
				var u1 := float(i + 1) / tubular * arc
				var a := xf * Vector3((R + r * cos(w0)) * cos(u0), (R + r * cos(w0)) * sin(u0), r * sin(w0))
				var b := xf * Vector3((R + r * cos(w1)) * cos(u0), (R + r * cos(w1)) * sin(u0), r * sin(w1))
				var d := xf * Vector3((R + r * cos(w1)) * cos(u1), (R + r * cos(w1)) * sin(u1), r * sin(w1))
				var e := xf * Vector3((R + r * cos(w0)) * cos(u1), (R + r * cos(w0)) * sin(u1), r * sin(w0))
				if flip:
					add_tri(a, e, b, col); add_tri(b, e, d, col)
				else:
					add_tri(a, b, e, col); add_tri(b, d, e, col)

	## Sculpted 8-sided anatomical loft along rings.
	## Each ring: [pos: Vector3, ry_top: float, ry_bot: float, rz: float, col_top: Color, col_side: Color, col_bot: Color, (opt) ridge: float]
	func add_loft(rings: Array, up_hint: Vector3 = Vector3.UP, closed_start: bool = true, closed_end: bool = true) -> void:
		var count := rings.size()
		if count < 2: return
		var verts: Array = []
		verts.resize(count)
		for i in count:
			var r: Array = rings[i]
			var p: Vector3 = r[0]
			var fwd: Vector3
			if i == 0:
				var p_next: Vector3 = rings[1][0]
				fwd = p_next - p
			elif i == count - 1:
				var p_prev: Vector3 = rings[count - 2][0]
				fwd = p - p_prev
			else:
				var p_prev: Vector3 = rings[i - 1][0]
				var p_next: Vector3 = rings[i + 1][0]
				fwd = (p - p_prev).normalized() + (p_next - p).normalized()
			if fwd.length_squared() < 1e-10: fwd = Vector3.RIGHT
			else: fwd = fwd.normalized()
			var uh := up_hint
			if absf(fwd.dot(uh)) > 0.96:
				uh = Vector3.RIGHT if absf(fwd.x) < 0.8 else Vector3.FORWARD
			var right := fwd.cross(uh).normalized()
			var up := right.cross(fwd).normalized()
			var ry_t: float = r[1]
			var ry_b: float = r[2]
			var rz: float = r[3]
			var ridge: float = float(r[7]) if r.size() > 7 else 0.0
			var ring_pts: Array[Vector3] = [
				p + up * (ry_t + ridge),
				p + up * (ry_t * 0.68) + right * (rz * 0.72),
				p + right * rz,
				p - up * (ry_b * 0.72) + right * (rz * 0.72),
				p - up * ry_b,
				p - up * (ry_b * 0.72) - right * (rz * 0.72),
				p - right * rz,
				p + up * (ry_t * 0.68) - right * (rz * 0.72),
			]
			verts[i] = ring_pts
		for i in count - 1:
			var r0: Array[Vector3] = verts[i]
			var r1: Array[Vector3] = verts[i + 1]
			var r0_arr: Array = rings[i]
			var r1_arr: Array = rings[i + 1]
			var ct0: Color = r0_arr[4]; var ct1: Color = r1_arr[4]
			var cs0: Color = r0_arr[5]; var cs1: Color = r1_arr[5]
			var cb0: Color = r0_arr[6]; var cb1: Color = r1_arr[6]
			var c_top := ct0.lerp(ct1, 0.5)
			var c_side := cs0.lerp(cs1, 0.5)
			var c_bot := cb0.lerp(cb1, 0.5)
			var c_up_side := c_side.lerp(c_top, 0.28)
			for k in 8:
				var k2 := (k + 1) % 8
				var col: Color
				if k == 0 or k == 7: col = c_top
				elif k == 1 or k == 6: col = c_up_side
				elif k == 2 or k == 5: col = c_side
				else: col = c_bot
				add_quad(r0[k], r1[k], r1[k2], r0[k2], col)
		if closed_start:
			var p0: Vector3 = rings[0][0]
			var r0: Array[Vector3] = verts[0]
			var c0: Color = rings[0][5]
			for k in 8: add_tri(p0, r0[k], r0[(k + 1) % 8], c0)
		if closed_end:
			var pe: Vector3 = rings[count - 1][0]
			var re: Array[Vector3] = verts[count - 1]
			var ce: Color = rings[count - 1][5]
			for k in 8: add_tri(pe, re[(k + 1) % 8], re[k], ce)

	func build() -> ArrayMesh:
		var out := []
		out.resize(Mesh.ARRAY_MAX)
		out[Mesh.ARRAY_VERTEX] = v
		out[Mesh.ARRAY_NORMAL] = n
		out[Mesh.ARRAY_COLOR] = c
		var m := ArrayMesh.new()
		if v.size() > 0:
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, out)
		return m

static func _mi(mesh: ArrayMesh, m: Material = null, pos: Vector3 = Vector3.ZERO, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = m if m != null else _vmat()
	mi.position = pos
	mi.rotation_order = EULER_ORDER_XYZ
	if parent: parent.add_child(mi)
	return mi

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
	var torso: MeshInstance3D   # breathes independently without scaling legs/neck/children
	var head: Node3D            # the neck pivot
	var jaw: Node3D             # the head itself
	var mouth: Node3D
	var prey: Node3D            # what a mother carries in her jaws
	var H := 0.0
	var fish := false
	var quad := false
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
	r.torso = u.get("torso", null)
	r.head = u.head
	r.jaw = u.jaw
	r.mouth = u.mouth
	r.H = u.H
	r.fish = u.fish
	r.quad = bool(u.get("quad", false))
	r.u = u
	root.set_meta("rig", r)
	return r

## reach_pose(), remembered per mouth height (to the millimetre)
static func reach_cached(r: Rig, h: float) -> PackedFloat32Array:
	var key := int(h * 1000)
	if not r.reach.has(key): r.reach[key] = pose_of(reach_pose(r.u, h).pose)
	return r.reach[key]

## animate() and apply_pose() in one pass, each node written once with zero per-frame allocations.
## t: seconds, speed: 0 idle, 1 walk, 2 run, o: the pose (see the enum above).
static func pose_rig(r: Rig, t: float, speed: float, id: int, o: PackedFloat32Array) -> void:
	if r.fish:
		var wf := 10.5 if speed > 0.0 else 3.2
		var wa := 0.58 if speed > 0.0 else 0.24
		var phf := t * wf + id
		r.body.rotation = Vector3(0.0, -sin(phf) * wa * 0.22, 0.0)
		for i in r.tail.size():
			r.tail[i].rotation = Vector3(0.0, sin(phf - i * 0.9) * wa * (1.0 + i * 0.25), 0.0)
		return
	var moving := speed > 0.0
	var running := speed > 1.5
	var ph := t * (9.5 if running else 5.2) + id
	var amp := (0.68 if running else 0.38) if moving else 0.0
	var k := 1.0 + o[PY]
	var kk := maxf(0.0, k)
	var pitch := o[PPITCH]
	# subtle idle breathing & ribcage rise
	var breath := sin(t * (3.6 if running else (2.4 if moving else 1.75)) + id * 1.7)
	var b_amt := 0.014 if moving else 0.028
	if r.torso:
		r.torso.scale = Vector3(1.0, 1.0 + breath * b_amt, 1.0 + breath * b_amt * 0.85)
	# weighty stride hip bounce + counter-sway roll when walking/running
	var bounce := 0.0
	var sway_roll := 0.0
	var stride_pitch := 0.0
	if moving:
		var step_env := absf(sin(ph)) - 0.5
		bounce = step_env * (0.075 if running else 0.036) * kk
		sway_roll = sin(ph) * ((0.022 if r.quad else 0.044) if running else (0.012 if r.quad else 0.024)) * kk
		stride_pitch = cos(ph * 2.0) * (0.026 if running else 0.012) * kk
	else:
		bounce = breath * 0.009 * kk
	r.body.position = Vector3(0.0, r.H * (k + bounce), 0.0)
	r.body.rotation = Vector3(sway_roll, 0.0, pitch + stride_pitch)
	var base_sy := maxf(0.12, k)
	var lcount := r.legs.size()
	for i in lcount:
		var l := r.legs[i]
		if moving:
			var lph := ph + (PI if i % 2 else 0.0) + (PI * 0.5 if i > 1 else 0.0)
			var swing := sin(lph) * amp
			# slight lift during forward swing phase so feet clear the ground naturally
			var lift_c := maxf(0.0, cos(lph)) * (0.11 if running else 0.06)
			l.rotation = Vector3(0.0, 0.0, swing * kk - (pitch + stride_pitch) + (o[PLIFT] if i == 0 else 0.0))
			l.scale = Vector3(1.0, maxf(0.12, base_sy * (1.0 - lift_c)), 1.0)
		else:
			l.rotation = Vector3(0.0, 0.0, -pitch + (o[PLIFT] if i == 0 else 0.0))
			l.scale = Vector3(1.0, base_sy, 1.0)
	# phase-lagged sinuous tail wave from base to tip
	var tw_freq := 4.8 if running else (2.6 if moving else 1.55)
	var tw_amp := 0.11 + amp * 0.18
	var tcount := r.tail.size()
	for i in tcount:
		var lag := float(i) * 0.85
		var seg_gain := 1.0 + float(i) * 0.32
		var ty := sin(t * tw_freq + id - lag) * tw_amp * seg_gain + o[PTAIL] * (1.0 if i == 0 else 0.65)
		var tz := -0.045 + (sin(ph * 2.0 - lag) * 0.025 if running else breath * 0.008)
		r.tail[i].rotation = Vector3(0.0, ty, tz)
	# organic neck & head cadence
	var hz := -cos(ph * 2.0) * (0.045 if running else 0.03) if moving else (sin(t * 0.58 + id * 3.0) * 0.1 + breath * 0.024 - 0.06)
	var hy := sin(ph) * 0.03 if moving else sin(t * 0.38 + id) * 0.28
	if o[PNECK] != 0.0 or o[PNECKY] != 0.0 or o[PNOD] != 0.0:
		hz = hz * 0.3 + o[PNECK]
		hy = hy * 0.3 + o[PNECKY]
	r.head.rotation = Vector3(0.0, hy, hz)
	r.jaw.rotation = Vector3(0.0, 0.0, o[PNOD] + (-stride_pitch * 0.6 if moving else -breath * 0.012))
	if r.mouth: r.mouth.rotation = Vector3(0.0, 0.0, -o[PMOUTH] * 0.75)

# ---------------- sculpted creature mesh builders (cached per species/variant) ----------------

static func _add_clawed_foot(mb: MeshBuf, x0: float, y_ground: float, z0: float, foot_l: float, foot_w: float, dark: Color, claw: Color, sickle: bool = false, side: int = 1) -> void:
	# 3 splayed articulated toes with curved ivory/dark horn claws planted flush at y_ground
	var pad_h := foot_w * 0.36
	mb.add_prim("sphere_lo", dark, Vector3(x0, y_ground + pad_h * 0.72, z0), Vector3(foot_l * 0.42, pad_h, foot_w * 0.65))
	var angles: Array[float] = [0.0, 0.44, -0.44]
	var lens: Array[float] = [foot_l * 0.95, foot_l * 0.72, foot_l * 0.72]
	for ti in 3:
		var a := angles[ti]
		var tl := lens[ti]
		var tw := foot_w * (0.28 if ti == 0 else 0.23)
		var is_inner := (ti == 1 and side < 0) or (ti == 2 and side > 0)
		var dx := cos(a) * tl
		var dz := sin(a) * tl
		if sickle and is_inner:
			# raptor raised curved sickle claw on inner toe!
			var base := Vector3(x0 + dx * 0.45, y_ground + pad_h * 1.4, z0 + dz * 0.55)
			mb.add_prim("box", dark, base, Vector3(tl * 0.55, tw * 0.8, tw * 0.75), Vector3(0.0, -a, 0.45))
			mb.add_prim("spike_px", claw, base + Vector3(dx * 0.32, tw * 1.15, dz * 0.25), Vector3(tl * 0.68, tw * 0.42, tw * 0.34), Vector3(0.0, -a, -0.55))
		else:
			var mid := Vector3(x0 + dx * 0.52, y_ground + tw * 0.44, z0 + dz * 0.52)
			mb.add_prim("box", dark, mid, Vector3(tl * 0.78, tw * 0.84, tw * 0.92), Vector3(0.0, -a, -0.04))
			var tip := Vector3(x0 + dx * 0.92, y_ground + tw * 0.44, z0 + dz * 0.92)
			mb.add_prim("spike_px", claw, tip, Vector3(tl * 0.44, tw * 0.52, tw * 0.48), Vector3(0.0, -a, -0.32))
	# small rear dewclaw / hallux
	mb.add_prim("spike_px", claw, Vector3(x0 - foot_l * 0.3, y_ground + pad_h * 1.35, z0), Vector3(foot_l * 0.35, foot_w * 0.16, foot_w * 0.16), Vector3(0.0, PI, -0.35))

static func _add_hooved_foot(mb: MeshBuf, x0: float, y_ground: float, z0: float, lw: float, dark: Color, hoof: Color) -> void:
	mb.add_prim("cyl_c", dark, Vector3(x0 + lw * 0.12, y_ground + lw * 0.48, z0), Vector3(lw * 1.15, lw * 0.95, lw * 1.12))
	for a: float in [-0.48, 0.0, 0.48]:
		var px := x0 + lw * 0.15 + cos(a) * lw * 0.95
		var pz := z0 + sin(a) * lw * 0.95
		mb.add_prim("box", hoof, Vector3(px, y_ground + lw * 0.32, pz), Vector3(lw * 0.58, lw * 0.64, lw * 0.52), Vector3(0.0, -a, 0.0))

static func _bake_biped_leg(H: float, lw: float, skin: Color, dark: Color, pat: Color, claw: Color, side: int, sickle: bool, heavy: bool) -> ArrayMesh:
	var mb := MeshBuf.new()
	var th := lw * (1.85 if heavy else 1.45)
	var kn_x := H * (0.14 if heavy else 0.11)
	var kn_y := -H * 0.42
	var an_x := -H * (0.09 if heavy else 0.12)
	var an_y := -H * 0.76
	var ft_x := H * 0.04
	var ft_y := -H * 0.94
	var c_thigh := skin.lerp(pat, 0.25)
	# sculpted digitigrade hind limb loft from muscular hip -> knee -> ankle -> foot
	mb.add_loft([
		[Vector3(-lw * 0.2, lw * 0.5, 0.0), th * 1.15, th * 1.05, th * 0.88, c_thigh, skin, dark],
		[Vector3(kn_x * 0.45, kn_y * 0.48, 0.0), th * 1.05, th * 0.95, th * 0.78, skin, skin, dark],
		[Vector3(kn_x, kn_y, 0.0), lw * 1.05, lw * 0.95, lw * 0.82, skin, dark.lerp(skin, 0.5), dark],
		[Vector3(an_x, an_y, 0.0), lw * 0.72, lw * 0.68, lw * 0.65, dark.lerp(skin, 0.35), dark, dark],
		[Vector3(ft_x, ft_y, 0.0), lw * 0.58, lw * 0.55, lw * 0.62, dark, dark, dark],
	], Vector3.RIGHT, true, true)
	_add_clawed_foot(mb, ft_x + lw * 0.25, -H, 0.0, lw * (3.1 if heavy else 2.8), lw * (2.2 if heavy else 1.85), dark, claw, sickle, side)
	return mb.build()

static func _bake_quad_leg(H: float, lw: float, skin: Color, dark: Color, hoof: Color, is_front: bool, splay: float, side: int, clawed: bool) -> ArrayMesh:
	var mb := MeshBuf.new()
	var z_out := float(side) * splay * H
	var bend_x := -lw * 0.85 if is_front else lw * 0.9
	mb.add_loft([
		[Vector3(0.0, lw * 0.4, 0.0), lw * 1.45, lw * 1.35, lw * 1.25, skin, skin, dark],
		[Vector3(bend_x, -H * 0.46, z_out * 0.7), lw * 1.1, lw * 1.0, lw * 1.0, skin, dark.lerp(skin, 0.45), dark],
		[Vector3(lw * 0.15, -H * 0.88, z_out), lw * 0.82, lw * 0.78, lw * 0.85, dark, dark, dark],
	], Vector3.RIGHT, true, true)
	if clawed:
		_add_clawed_foot(mb, lw * 0.35, -H, z_out, lw * 2.5, lw * 1.85, dark, hoof, false, side)
	else:
		_add_hooved_foot(mb, lw * 0.15, -H, z_out, lw, dark, hoof)
	return mb.build()

static func _bake_tail_seg(seg_len: float, r0: float, r1: float, flat_ratio: float, skin: Color, pat: Color, belly: Color, ridge_h: float, banded: bool, scutes: bool, feather_fan: bool, club_L: float, dark: Color) -> ArrayMesh:
	var mb := MeshBuf.new()
	var steps := 4
	var rings: Array = []
	for i in steps + 1:
		var f := float(i) / steps
		var rr := lerpf(r0, r1, f)
		var ry_t := rr * flat_ratio
		var ry_b := rr * (flat_ratio * 0.78)
		var rz := rr * (1.0 / maxf(0.75, flat_ratio * 0.9))
		var c_top := pat if (banded and i % 2 == 1) else skin.lerp(pat, 0.35)
		rings.append([Vector3(-seg_len * f, -seg_len * 0.02 * f * f, 0.0), ry_t, ry_b, rz, c_top, skin, belly, ridge_h * (1.0 - f * 0.5)])
	mb.add_loft(rings, Vector3.UP, true, true)
	if scutes:
		for i in 4:
			var f := (float(i) + 0.35) / 4.0
			var rr := lerpf(r0, r1, f)
			mb.add_prim("spike_py", pat, Vector3(-seg_len * f, rr * flat_ratio * 0.9, 0.0), Vector3(seg_len * 0.12, rr * 0.95, rr * 0.18))
	if feather_fan:
		# dramatic feathered raptor tail fan at tip!
		var tip_c := _col_shade(pat, 0.25)
		for i in 5:
			var f := 0.38 + float(i) * 0.15
			var spread := sin(f * PI) * seg_len * 0.32
			for s: int in [-1, 1]:
				mb.add_prim("box", pat if i % 2 == 0 else tip_c, Vector3(-seg_len * f, 0.0, float(s) * (r1 + spread * 0.45)), Vector3(seg_len * 0.22, r1 * 0.28, spread), Vector3(0.0, float(s) * 0.25, 0.0))
		mb.add_prim("box", tip_c, Vector3(-seg_len * 1.06, 0.0, 0.0), Vector3(seg_len * 0.28, r1 * 0.28, seg_len * 0.22))
	if club_L > 0.0:
		# massive twin-lobed Ankylosaurus bony tail club!
		for s: int in [-1, 1]:
			mb.add_prim("sphere", dark, Vector3(-seg_len * 1.02, 0.0, float(s) * club_L * 0.032), Vector3(club_L * 0.072, club_L * 0.042, club_L * 0.048))
		mb.add_prim("sphere_lo", pat, Vector3(-seg_len * 1.07, club_L * 0.008, 0.0), Vector3(club_L * 0.055, club_L * 0.035, club_L * 0.068))
	return mb.build()

static func _bake_animal_meshes(shape: String, L: float, o: Dictionary) -> Dictionary:
	var col_s := String(o.col)
	var pat_s := String(o.get("pat", col_s))
	var milky := bool(o.get("milky", false))
	var notch := bool(o.get("notch", false))
	var key := "%s|%.3f|%s|%s|%d|%d" % [shape, L, col_s, pat_s, int(milky), int(notch)]
	if _animal_cache.has(key): return _animal_cache[key]

	var Q: Dictionary = P[shape]
	var H: float = Q.hip * L
	var bl: float = Q.bl * L
	var bh: float = Q.bh * L
	var bw: float = Q.bw * L
	var nl: float = Q.neck * L
	var hl: float = Q.hl * L
	var hh: float = Q.hh * L
	var hw: float = Q.hw * L
	var up := 0.35 if shape == "hadro" else (-0.05 if shape in ["croc", "ankylo", "mammal"] else 0.25)

	var skin := Color(col_s)
	var dark := _col_shade(skin, -0.34)
	var belly := _col_shade(skin, 0.24)
	var pat := Color(pat_s)
	var pat_hi := _col_shade(pat, 0.18)
	var bone := Color("#ede2c6")
	var horn := Color("#dfd2b0")
	var claw := Color("#2a221b")
	var eye_dark := Color("#16110d")
	var eye_amber := Color("#d89a2a")
	var eye_milky := Color("#e4eae2")
	var inner_dark := Color("#5a1c1a")
	var tongue_col := Color("#8c322c")

	# -------- 1. TORSO --------
	var tb := MeshBuf.new()
	match shape:
		"rex":
			# deep muscular chest, broad ribcage, powerful hips, tiger back stripes, dorsal spine ridge, tiny 2-fingered clawed arms
			tb.add_loft([
				[Vector3(-bl * 1.02, bh * 0.14, 0.0), bh * 0.68, bh * 0.56, bw * 0.68, pat, skin, belly, bh * 0.12],
				[Vector3(-bl * 0.55, bh * 0.18, 0.0), bh * 0.92, bh * 0.85, bw * 0.98, skin, skin, belly, bh * 0.16],
				[Vector3(-bl * 0.05, bh * 0.12, 0.0), bh * 1.02, bh * 1.02, bw * 1.06, pat, skin, belly, bh * 0.18],
				[Vector3(bl * 0.42, bh * 0.08, 0.0), bh * 1.08, bh * 1.12, bw * 0.98, skin, skin, belly, bh * 0.16],
				[Vector3(bl * 0.78, bh * 0.18, 0.0), bh * 0.86, bh * 0.92, bw * 0.82, pat, skin, belly, bh * 0.12],
				[Vector3(bl * 0.98, bh * 0.26, 0.0), bh * 0.58, bh * 0.62, bw * 0.62, skin, skin, belly, bh * 0.06],
			])
			# subtle dorsal spine ridges along back
			for i in 6:
				var fx := lerpf(-bl * 0.78, bl * 0.68, float(i) / 5.0)
				tb.add_prim("spike_py", dark, Vector3(fx, bh * 1.02, 0.0), Vector3(bl * 0.075, bh * 0.18, bw * 0.11))
			# tiny iconic 2-fingered T. rex arms angled naturally at chest
			for s: int in [-1, 1]:
				var az := float(s) * bw * 0.86
				var sh := Vector3(bl * 0.64, -bh * 0.26, az)
				tb.add_prim("box", skin, sh + Vector3(-0.01 * L, -0.025 * L, 0.0), Vector3(0.018 * L, 0.048 * L, 0.016 * L), Vector3(0.0, 0.0, -0.38))
				var elb := sh + Vector3(-0.018 * L, -0.05 * L, 0.0)
				tb.add_prim("box", dark, elb + Vector3(0.018 * L, -0.018 * L, 0.0), Vector3(0.013 * L, 0.04 * L, 0.013 * L), Vector3(0.0, 0.0, 0.75))
				var hand := elb + Vector3(0.032 * L, -0.03 * L, 0.0)
				for fi: int in [-1, 1]:
					tb.add_prim("spike_px", bone, hand + Vector3(0.0, 0.0, float(fi) * 0.006 * L), Vector3(0.022 * L, 0.005 * L, 0.005 * L), Vector3(0.0, 0.0, -0.45))
		"raptor":
			# sleek forward-poised feathered predator torso + layered wing-arms!
			tb.add_loft([
				[Vector3(-bl * 0.98, bh * 0.08, 0.0), bh * 0.62, bh * 0.55, bw * 0.62, pat, skin, belly, bh * 0.08],
				[Vector3(-bl * 0.35, bh * 0.12, 0.0), bh * 0.94, bh * 0.86, bw * 0.95, skin, skin, belly, bh * 0.1],
				[Vector3(bl * 0.35, bh * 0.06, 0.0), bh * 1.0, bh * 1.05, bw * 0.92, pat, skin, belly, bh * 0.1],
				[Vector3(bl * 0.88, bh * 0.18, 0.0), bh * 0.68, bh * 0.74, bw * 0.68, skin, skin, belly, bh * 0.06],
			])
			# feathered wing-arms with layered primary quills & 3 sharp claws
			for s: int in [-1, 1]:
				var wz := float(s) * bw * 0.96
				tb.add_prim("box", skin, Vector3(bl * 0.55, -bh * 0.15, wz), Vector3(0.065 * L, 0.018 * L, 0.016 * L), Vector3(0.0, float(s) * 0.2, -0.55))
				tb.add_prim("box", pat, Vector3(bl * 0.46, -bh * 0.45, wz + float(s) * 0.008 * L), Vector3(0.095 * L, 0.042 * L, 0.012 * L), Vector3(float(s) * 0.18, float(s) * 0.15, -0.25))
				for q in 4:
					tb.add_prim("box", pat_hi if q % 2 == 0 else pat, Vector3(bl * (0.28 + q * 0.14), -bh * (0.68 + q * 0.06), wz + float(s) * 0.012 * L), Vector3(0.028 * L, 0.055 * L, 0.008 * L), Vector3(float(s) * 0.15, 0.0, -0.35))
				for cl in 2:
					tb.add_prim("spike_px", claw, Vector3(bl * 0.82, -bh * 0.42 - cl * 0.01 * L, wz), Vector3(0.028 * L, 0.006 * L, 0.006 * L), Vector3(0.0, 0.0, -0.6))
		"cera":
			# heavy barrel-chested muscular quadruped with sloped shoulders & rusty pattern
			tb.add_loft([
				[Vector3(-bl * 0.98, bh * 0.02, 0.0), bh * 0.72, bh * 0.62, bw * 0.75, skin, skin, belly, bh * 0.08],
				[Vector3(-bl * 0.48, bh * 0.12, 0.0), bh * 1.06, bh * 0.94, bw * 1.06, pat, skin, belly, bh * 0.14],
				[Vector3(bl * 0.05, bh * 0.1, 0.0), bh * 1.12, bh * 1.05, bw * 1.12, skin, skin, belly, bh * 0.14],
				[Vector3(bl * 0.56, bh * 0.02, 0.0), bh * 0.98, bh * 0.96, bw * 1.02, pat, skin, belly, bh * 0.1],
				[Vector3(bl * 0.92, -bh * 0.04, 0.0), bh * 0.72, bh * 0.72, bw * 0.78, skin, skin, belly, bh * 0.04],
			])
		"hadro":
			# graceful arched back with scalloped dorsal ridge & high hindquarters
			tb.add_loft([
				[Vector3(-bl * 0.98, bh * 0.12, 0.0), bh * 0.74, bh * 0.68, bw * 0.72, pat, skin, belly, bh * 0.16],
				[Vector3(-bl * 0.46, bh * 0.22, 0.0), bh * 1.08, bh * 0.95, bw * 1.04, skin, skin, belly, bh * 0.2],
				[Vector3(bl * 0.05, bh * 0.14, 0.0), bh * 1.02, bh * 1.02, bw * 1.0, pat, skin, belly, bh * 0.18],
				[Vector3(bl * 0.56, bh * 0.04, 0.0), bh * 0.88, bh * 0.92, bw * 0.88, skin, skin, belly, bh * 0.14],
				[Vector3(bl * 0.92, bh * 0.12, 0.0), bh * 0.62, bh * 0.66, bw * 0.66, pat, skin, belly, bh * 0.08],
			])
		"ankylo":
			# wide armored domed carapace with raised osteoderm rows & lateral spikes!
			tb.add_loft([
				[Vector3(-bl * 0.98, 0.0, 0.0), bh * 0.62, bh * 0.45, bw * 0.62, pat, dark, belly, bh * 0.06],
				[Vector3(-bl * 0.52, bh * 0.14, 0.0), bh * 1.12, bh * 0.64, bw * 1.08, pat, skin, belly, bh * 0.1],
				[Vector3(0.0, bh * 0.18, 0.0), bh * 1.24, bh * 0.68, bw * 1.18, pat, skin, belly, bh * 0.12],
				[Vector3(bl * 0.52, bh * 0.12, 0.0), bh * 1.08, bh * 0.64, bw * 1.05, pat, skin, belly, bh * 0.1],
				[Vector3(bl * 0.94, 0.02, 0.0), bh * 0.64, bh * 0.48, bw * 0.68, pat, dark, belly, bh * 0.06],
			])
			# rows of raised osteoderm armor plates across carapace
			for row in range(-2, 3):
				var rx := float(row) * bl * 0.34
				var arch := 1.0 - absf(float(row)) * 0.14
				tb.add_prim("spike_py", dark, Vector3(rx, bh * 1.24 * arch, 0.0), Vector3(bl * 0.11, bh * 0.32, bw * 0.14))
				for s: int in [-1, 1]:
					tb.add_prim("spike_py", pat_hi, Vector3(rx, bh * 1.02 * arch, float(s) * bw * 0.46 * arch), Vector3(bl * 0.11, bh * 0.28, bw * 0.15), Vector3(float(s) * 0.35, 0.0, 0.0))
					# bold flanking side spikes sweeping cleanly outward & slightly back
					tb.add_oriented("spike_px", bone.lerp(dark, 0.55), Vector3(rx, bh * 0.18, float(s) * bw * 0.94 * arch), Vector3(-0.22, 0.14, float(s)), Vector3(0.068 * L, 0.024 * L, 0.024 * L))
		"croc":
			# low-slung armored crocodilian body with double rows of raised dorsal scutes!
			tb.add_loft([
				[Vector3(-bl * 0.98, 0.0, 0.0), bh * 0.72, bh * 0.58, bw * 0.72, pat, skin, belly],
				[Vector3(-bl * 0.45, bh * 0.04, 0.0), bh * 1.04, bh * 0.72, bw * 1.08, pat, skin, belly],
				[Vector3(bl * 0.1, bh * 0.04, 0.0), bh * 1.08, bh * 0.74, bw * 1.12, pat, skin, belly],
				[Vector3(bl * 0.62, bh * 0.02, 0.0), bh * 0.92, bh * 0.68, bw * 0.95, pat, skin, belly],
				[Vector3(bl * 0.98, 0.0, 0.0), bh * 0.72, bh * 0.58, bw * 0.76, pat, skin, belly],
			])
			for i in range(-4, 5):
				var sx := float(i) * bl * 0.21
				for s: int in [-1, 1]:
					tb.add_prim("spike_py", dark, Vector3(sx, bh * 0.95, float(s) * bw * 0.32), Vector3(0.024 * L, 0.024 * L, 0.018 * L))
		"pachy", "small":
			# agile bipedal build with sleek dorsal pattern & tiny tucked forelimbs
			tb.add_loft([
				[Vector3(-bl * 0.96, bh * 0.08, 0.0), bh * 0.66, bh * 0.58, bw * 0.68, pat, skin, belly, bh * 0.1],
				[Vector3(-bl * 0.3, bh * 0.14, 0.0), bh * 1.02, bh * 0.96, bw * 1.04, skin, skin, belly, bh * 0.12],
				[Vector3(bl * 0.35, bh * 0.08, 0.0), bh * 0.96, bh * 1.0, bw * 0.94, pat, skin, belly, bh * 0.1],
				[Vector3(bl * 0.88, bh * 0.16, 0.0), bh * 0.66, bh * 0.7, bw * 0.68, skin, skin, belly, bh * 0.06],
			])
			for s: int in [-1, 1]:
				tb.add_prim("box", dark, Vector3(bl * 0.56, -bh * 0.28, float(s) * bw * 0.86), Vector3(0.022 * L, 0.065 * L, 0.016 * L), Vector3(0.0, 0.0, 0.45))
		"mammal":
			# plump furry-faceted Cretaceous mammal body with darker dorsal fur ridge
			tb.add_loft([
				[Vector3(-bl * 0.95, bh * 0.02, 0.0), bh * 0.65, bh * 0.55, bw * 0.68, pat, skin, belly, bh * 0.08],
				[Vector3(-bl * 0.3, bh * 0.1, 0.0), bh * 1.08, bh * 0.92, bw * 1.06, pat, skin, belly, bh * 0.12],
				[Vector3(bl * 0.35, bh * 0.08, 0.0), bh * 1.02, bh * 0.9, bw * 0.98, pat, skin, belly, bh * 0.1],
				[Vector3(bl * 0.88, bh * 0.02, 0.0), bh * 0.72, bh * 0.66, bw * 0.75, skin, skin, belly],
			])
		_:
			tb.add_prim("sphere", skin, Vector3.ZERO, Vector3(bl, bh, bw))
	var torso_mesh := tb.build()

	# -------- 2. NECK (S-curved sculpted loft from origin to (cos(up)*nl, sin(up)*nl, 0)) --------
	var nb := MeshBuf.new()
	var n_end := Vector3(cos(up) * nl, sin(up) * nl, 0.0)
	var s_arch := 0.18 * nl if shape in ["rex", "raptor", "hadro", "pachy", "small"] else 0.04 * nl
	var nr0 := hw * (1.25 if shape in ["rex", "cera", "ankylo"] else 1.1)
	var nr1 := hw * (0.86 if shape == "rex" else 0.78)
	nb.add_loft([
		[Vector3(-nl * 0.08, 0.0, 0.0), nr0 * 1.05, nr0 * 1.0, nr0 * 0.92, pat, skin, belly, nr0 * 0.12],
		[n_end * 0.35 + Vector3(0.0, -s_arch * 0.55, 0.0), lerpf(nr0, nr1, 0.35), lerpf(nr0, nr1, 0.35) * 0.95, lerpf(nr0, nr1, 0.35) * 0.85, skin, skin, belly, nr0 * 0.1],
		[n_end * 0.72 + Vector3(0.0, s_arch * 0.35, 0.0), lerpf(nr0, nr1, 0.72), lerpf(nr0, nr1, 0.72) * 0.88, lerpf(nr0, nr1, 0.72) * 0.8, pat, skin, belly, nr0 * 0.08],
		[n_end * 1.04, nr1 * 0.92, nr1 * 0.85, nr1 * 0.78, skin, skin, belly, nr1 * 0.06],
	])
	if shape == "ankylo":
		# two armored half-ring neck collars
		for f: float in [0.32, 0.7]:
			var cp := n_end * f
			for s: int in [-1, 1]:
				nb.add_prim("spike_py", pat_hi, cp + Vector3(0.0, nr0 * 0.85, float(s) * nr0 * 0.5), Vector3(nl * 0.16, nr0 * 0.45, nr0 * 0.28), Vector3(float(s) * 0.45, 0.0, 0.0))
	elif shape == "croc":
		for f: float in [0.3, 0.68]:
			var cp := n_end * f
			for s: int in [-1, 1]:
				nb.add_prim("spike_py", dark, cp + Vector3(0.0, nr0 * 0.85, float(s) * nr0 * 0.34), Vector3(nl * 0.16, nr0 * 0.42, nr0 * 0.2))
	var neck_mesh := nb.build()

	# -------- 3. HEAD + LOWER JAW (mouth) --------
	var hb := MeshBuf.new()
	var mb_jaw := MeshBuf.new()
	var has_mouth := shape in ["rex", "raptor", "croc"]

	match shape:
		"rex":
			# Iconic boxy-tapered theropod skull with brow crests, nasal ridge, sunken sockets, palate & upper teeth!
			hb.add_loft([
				[Vector3(-hl * 0.14, hh * 0.06, 0.0), hh * 0.56, hh * 0.32, hw * 0.64, pat, skin, dark, hh * 0.06],
				[Vector3(hl * 0.22, hh * 0.12, 0.0), hh * 0.62, hh * 0.36, hw * 0.66, skin, skin, dark, hh * 0.08],
				[Vector3(hl * 0.56, hh * 0.08, 0.0), hh * 0.48, hh * 0.34, hw * 0.48, pat, skin, dark, hh * 0.1],
				[Vector3(hl * 0.88, hh * 0.02, 0.0), hh * 0.4, hh * 0.3, hw * 0.38, skin, skin, dark, hh * 0.06],
				[Vector3(hl * 1.06, -hh * 0.06, 0.0), hh * 0.28, hh * 0.22, hw * 0.28, skin, skin, dark],
			])
			# prominent sculpted brow crests & sunken eye sockets
			for s: int in [-1, 1]:
				var fs := float(s)
				hb.add_prim("box", pat, Vector3(hl * 0.38, hh * 0.48, fs * hw * 0.44), Vector3(hl * 0.26, hh * 0.18, hw * 0.22), Vector3(fs * 0.18, -fs * 0.12, 0.08))
				hb.add_prim("sphere_lo", dark, Vector3(hl * 0.36, hh * 0.24, fs * hw * 0.48), Vector3(hl * 0.13, hh * 0.19, hw * 0.14))
				var e_col := eye_milky if (s > 0 and milky) else eye_amber
				hb.add_prim("sphere_lo", e_col, Vector3(hl * 0.37, hh * 0.25, fs * hw * 0.54), Vector3(hl * 0.082, hh * 0.12, hw * 0.09))
				if not (s > 0 and milky):
					hb.add_prim("sphere_lo", eye_dark, Vector3(hl * 0.39, hh * 0.25, fs * hw * 0.595), Vector3(hl * 0.042, hh * 0.088, hw * 0.05))
				# nostrils near snout tip
				hb.add_prim("sphere_lo", dark, Vector3(hl * 0.9, hh * 0.16, fs * hw * 0.26), Vector3(hl * 0.06, hh * 0.06, hw * 0.05))
			# crimson inner upper palate
			hb.add_prim("box", inner_dark, Vector3(hl * 0.54, -hh * 0.25, 0.0), Vector3(hl * 0.72, hh * 0.09, hw * 0.58))
			# 6 pairs of serrated bone-ivory upper teeth
			for i in 6:
				var tx := hl * (0.28 + float(i) * 0.125)
				var tz := lerpf(hw * 0.42, hw * 0.24, float(i) / 5.0)
				var tlen := hh * (0.3 if i > 0 and i < 5 else 0.22)
				for s: int in [-1, 1]:
					hb.add_prim("spike_ny", bone, Vector3(tx, -hh * 0.24, float(s) * tz), Vector3(hh * 0.075, tlen, hh * 0.065))
			if notch:
				hb.add_prim("box", dark, Vector3(hl * 0.7, hh * 0.34, -hw * 0.36), Vector3(hl * 0.16, hh * 0.2, hw * 0.18))
			# deep hinged lower jaw + tongue + 5 pairs of lower teeth
			mb_jaw.add_loft([
				[Vector3(-hl * 0.06, 0.0, 0.0), hh * 0.18, hh * 0.24, hw * 0.48, dark, skin, belly],
				[Vector3(hl * 0.26, -hh * 0.04, 0.0), hh * 0.14, hh * 0.22, hw * 0.4, dark, skin, belly],
				[Vector3(hl * 0.62, -hh * 0.05, 0.0), hh * 0.11, hh * 0.18, hw * 0.3, dark, skin, belly],
				[Vector3(hl * 0.88, -hh * 0.04, 0.0), hh * 0.09, hh * 0.14, hw * 0.21, dark, skin, belly],
			])
			mb_jaw.add_prim("box", tongue_col, Vector3(hl * 0.42, hh * 0.06, 0.0), Vector3(hl * 0.64, hh * 0.08, hw * 0.44))
			for i in 5:
				var tx := hl * (0.2 + float(i) * 0.13)
				var tz := lerpf(hw * 0.33, hw * 0.19, float(i) / 4.0)
				for s: int in [-1, 1]:
					mb_jaw.add_prim("spike_py", bone, Vector3(tx, hh * 0.06, float(s) * tz), Vector3(hh * 0.06, hh * 0.22, hh * 0.055))
		"raptor":
			# sharp narrow predator skull with eye crests & subtle head plume
			hb.add_loft([
				[Vector3(-hl * 0.12, hh * 0.06, 0.0), hh * 0.54, hh * 0.28, hw * 0.58, pat, skin, belly, hh * 0.08],
				[Vector3(hl * 0.28, hh * 0.08, 0.0), hh * 0.5, hh * 0.26, hw * 0.46, skin, skin, belly, hh * 0.08],
				[Vector3(hl * 0.72, hh * 0.02, 0.0), hh * 0.32, hh * 0.2, hw * 0.28, pat, skin, belly, hh * 0.05],
				[Vector3(hl * 1.08, -hh * 0.06, 0.0), hh * 0.18, hh * 0.14, hw * 0.16, skin, skin, belly],
			])
			# swept head crest feathers
			for c_i in 3:
				hb.add_prim("box", pat_hi if c_i == 1 else pat, Vector3(-hl * (0.1 + c_i * 0.09), hh * (0.58 - c_i * 0.08), 0.0), Vector3(hl * 0.34, hh * 0.1, hw * 0.28), Vector3(0.0, 0.0, 0.42 - c_i * 0.12))
			for s: int in [-1, 1]:
				var fs := float(s)
				hb.add_prim("box", pat, Vector3(hl * 0.38, hh * 0.38, fs * hw * 0.38), Vector3(hl * 0.26, hh * 0.14, hw * 0.18), Vector3(fs * 0.2, 0.0, 0.0))
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_amber, Vector3(hl * 0.36, hh * 0.18, fs * hw * 0.44), Vector3(hl * 0.095, hh * 0.15, hw * 0.1))
				if not (s > 0 and milky):
					hb.add_prim("sphere_lo", eye_dark, Vector3(hl * 0.38, hh * 0.18, fs * hw * 0.49), Vector3(hl * 0.05, hh * 0.1, hw * 0.06))
			hb.add_prim("box", inner_dark, Vector3(hl * 0.56, -hh * 0.2, 0.0), Vector3(hl * 0.72, hh * 0.07, hw * 0.4))
			for i in 5:
				var tx := hl * (0.34 + float(i) * 0.13)
				var tz := lerpf(hw * 0.28, hw * 0.14, float(i) / 4.0)
				for s: int in [-1, 1]:
					hb.add_prim("spike_ny", bone, Vector3(tx, -hh * 0.18, float(s) * tz), Vector3(hh * 0.065, hh * 0.24, hh * 0.055))
			# slender hinged lower jaw
			mb_jaw.add_loft([
				[Vector3(-hl * 0.04, 0.0, 0.0), hh * 0.14, hh * 0.18, hw * 0.36, dark, skin, belly],
				[Vector3(hl * 0.44, -hh * 0.03, 0.0), hh * 0.1, hh * 0.14, hw * 0.24, dark, skin, belly],
				[Vector3(hl * 0.88, -hh * 0.03, 0.0), hh * 0.08, hh * 0.1, hw * 0.14, dark, skin, belly],
			])
			mb_jaw.add_prim("box", tongue_col, Vector3(hl * 0.42, hh * 0.04, 0.0), Vector3(hl * 0.62, hh * 0.06, hw * 0.28))
			for i in 4:
				var tx := hl * (0.28 + float(i) * 0.14)
				for s: int in [-1, 1]:
					mb_jaw.add_prim("spike_py", bone, Vector3(tx, hh * 0.04, float(s) * hw * 0.18), Vector3(hh * 0.05, hh * 0.18, hh * 0.045))
		"cera":
			# Iconic Triceratops head: scalloped rimmed frill with epoccipital spikes, 2 curved brow horns, nose horn, hooked beak!
			hb.add_loft([
				[Vector3(-hl * 0.12, hh * 0.08, 0.0), hh * 0.64, hh * 0.56, hw * 0.68, skin, skin, belly],
				[Vector3(hl * 0.36, hh * 0.02, 0.0), hh * 0.58, hh * 0.52, hw * 0.58, pat, skin, belly],
				[Vector3(hl * 0.82, -hh * 0.08, 0.0), hh * 0.42, hh * 0.38, hw * 0.38, skin, skin, dark],
				[Vector3(hl * 1.1, -hh * 0.22, 0.0), hh * 0.24, hh * 0.24, hw * 0.22, dark, dark, dark],
			])
			# hooked keratin parrot beak at snout tip
			hb.add_prim("spike_px", dark, Vector3(hl * 1.0, -hh * 0.14, 0.0), Vector3(hl * 0.28, hh * 0.32, hw * 0.24), Vector3(0.0, 0.0, -0.58))
			# grand scalloped frill sweeping up & back over neck
			var fr_c := Vector3(-hl * 0.36, hh * 0.94, 0.0)
			var fr_rot := Vector3(0.0, 0.0, -0.62)
			var fr_b := Basis.from_euler(fr_rot, EULER_ORDER_XYZ)
			hb.add_prim("cyl_c", pat, fr_c, Vector3(hh * 1.72, 0.038 * L, hh * 1.62), fr_rot)
			# bold pattern patches flush on the front face of the frill
			for s: int in [-1, 1]:
				hb.add_prim("sphere_lo", pat_hi, fr_c + fr_b * Vector3(-hh * 0.36, 0.018 * L, float(s) * hh * 0.72), Vector3(hh * 0.56, 0.016 * L, hh * 0.5), fr_rot)
			# 9 triangular ivory epoccipital spikes radiating cleanly along the tilted frill edge!
			for ei in 9:
				var ea := lerpf(-2.05, 2.05, float(ei) / 8.0)
				var local_dir := Vector3(-cos(ea), 0.0, sin(ea))
				var rim_pos := fr_c + fr_b * Vector3(local_dir.x * hh * 1.64, 0.0, local_dir.z * hh * 1.54)
				hb.add_oriented("spike_px", bone, rim_pos, fr_b * local_dir, Vector3(0.036 * L, 0.024 * L, 0.024 * L))
			# two long forward-curved brow horns (2-segment curve each!)
			for s: int in [-1, 1]:
				var fs := float(s)
				var h0 := Vector3(hl * 0.28, hh * 0.5, fs * hw * 0.44)
				hb.add_prim("cone_px", horn, h0, Vector3(0.068 * L, 0.019 * L, 0.019 * L), Vector3(0.0, -fs * 0.16, 0.48))
				var h1 := h0 + Vector3(cos(0.48) * 0.056 * L, sin(0.48) * 0.056 * L, fs * 0.01 * L)
				hb.add_prim("cone_px", bone, h1, Vector3(0.062 * L, 0.012 * L, 0.012 * L), Vector3(0.0, -fs * 0.06, 0.18))
				# sunken eye tucked beneath brow horn base
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_dark, Vector3(hl * 0.36, hh * 0.2, fs * hw * 0.56), Vector3(hl * 0.065, hh * 0.1, hw * 0.07))
			# sturdy upturned nose horn
			hb.add_prim("cone_px", horn, Vector3(hl * 0.88, hh * 0.16, 0.0), Vector3(0.048 * L, 0.015 * L, 0.015 * L), Vector3(0.0, 0.0, 0.92))
		"hadro":
			# graceful sloped hadrosaur skull + flared duck-bill snout!
			hb.add_loft([
				[Vector3(-hl * 0.1, hh * 0.12, 0.0), hh * 0.62, hh * 0.52, hw * 0.58, pat, skin, belly, hh * 0.06],
				[Vector3(hl * 0.32, hh * 0.08, 0.0), hh * 0.54, hh * 0.48, hw * 0.52, skin, skin, belly, hh * 0.06],
				[Vector3(hl * 0.72, -hh * 0.04, 0.0), hh * 0.36, hh * 0.36, hw * 0.44, skin, skin, belly],
				[Vector3(hl * 1.08, -hh * 0.14, 0.0), hh * 0.24, hh * 0.22, hw * 0.76, belly, belly, dark],
			])
			# flared broad duck-bill tip
			hb.add_prim("sphere_lo", belly.lerp(dark, 0.25), Vector3(hl * 1.12, -hh * 0.16, 0.0), Vector3(hl * 0.24, hh * 0.22, hw * 0.84))
			for s: int in [-1, 1]:
				var fs := float(s)
				hb.add_prim("sphere_lo", dark, Vector3(hl * 0.34, hh * 0.22, fs * hw * 0.47), Vector3(hl * 0.11, hh * 0.16, hw * 0.1))
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_dark, Vector3(hl * 0.35, hh * 0.22, fs * hw * 0.53), Vector3(hl * 0.075, hh * 0.11, hw * 0.07))
		"ankylo":
			# armored broad triangular skull with 4 rear/cheek corner horns!
			hb.add_loft([
				[Vector3(-hl * 0.12, hh * 0.04, 0.0), hh * 0.6, hh * 0.5, hw * 0.85, pat, skin, belly],
				[Vector3(hl * 0.38, hh * 0.02, 0.0), hh * 0.56, hh * 0.46, hw * 0.72, pat, skin, belly],
				[Vector3(hl * 0.86, -hh * 0.06, 0.0), hh * 0.38, hh * 0.36, hw * 0.44, dark, skin, dark],
			])
			for s: int in [-1, 1]:
				var fs := float(s)
				# rear upper skull horn + lower cheek horn sweeping outward & back
				hb.add_oriented("spike_px", horn, Vector3(-hl * 0.04, hh * 0.45, fs * hw * 0.68), Vector3(-0.68, 0.34, fs * 0.68), Vector3(0.048 * L, 0.017 * L, 0.017 * L))
				hb.add_oriented("spike_px", horn, Vector3(hl * 0.08, -hh * 0.22, fs * hw * 0.74), Vector3(-0.48, -0.2, fs * 0.82), Vector3(0.038 * L, 0.015 * L, 0.015 * L))
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_dark, Vector3(hl * 0.44, hh * 0.16, fs * hw * 0.68), Vector3(hl * 0.075, hh * 0.11, hw * 0.08))
		"pachy":
			# iconic thick glossy domed skull cap ringed by rear bony crown spikes!
			hb.add_loft([
				[Vector3(-hl * 0.1, 0.0, 0.0), hh * 0.56, hh * 0.44, hw * 0.62, skin, skin, belly],
				[Vector3(hl * 0.36, -hh * 0.02, 0.0), hh * 0.48, hh * 0.4, hw * 0.5, skin, skin, belly],
				[Vector3(hl * 0.88, -hh * 0.12, 0.0), hh * 0.28, hh * 0.26, hw * 0.28, dark, skin, belly],
			])
			# prominent thick dome cap
			hb.add_prim("sphere", pat, Vector3(hl * 0.18, hh * 0.46, 0.0), Vector3(hl * 0.42, hh * 0.52, hw * 0.56))
			# ring of crown spikes radiating around rear & sides of dome
			for ci in 7:
				var ca := lerpf(-1.7, 1.7, float(ci) / 6.0)
				var out_d := Vector3(-cos(ca), 0.32, sin(ca))
				var sp_pos := Vector3(hl * 0.1 - cos(ca) * hl * 0.32, hh * 0.36, sin(ca) * hw * 0.54)
				hb.add_oriented("spike_px", bone, sp_pos, out_d, Vector3(hl * 0.22, hh * 0.11, hh * 0.11))
			for s: int in [-1, 1]:
				var fs := float(s)
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_amber, Vector3(hl * 0.42, hh * 0.12, fs * hw * 0.46), Vector3(hl * 0.09, hh * 0.12, hw * 0.08))
				if not (s > 0 and milky):
					hb.add_prim("sphere_lo", eye_dark, Vector3(hl * 0.44, hh * 0.12, fs * hw * 0.51), Vector3(hl * 0.05, hh * 0.08, hw * 0.05))
		"croc":
			# elongated flat crocodilian snout, elevated ridge eyes, interlocking jagged teeth!
			hb.add_loft([
				[Vector3(-hl * 0.08, hh * 0.12, 0.0), hh * 0.72, hh * 0.3, hw * 0.86, pat, skin, dark],
				[Vector3(hl * 0.28, hh * 0.08, 0.0), hh * 0.52, hh * 0.28, hw * 0.68, pat, skin, dark],
				[Vector3(hl * 0.72, hh * 0.02, 0.0), hh * 0.38, hh * 0.24, hw * 0.48, pat, skin, dark],
				[Vector3(hl * 1.12, 0.0, 0.0), hh * 0.36, hh * 0.22, hw * 0.42, skin, skin, dark],
			])
			# elevated ridge-top eyes & raised nostril bumps
			for s: int in [-1, 1]:
				var fs := float(s)
				hb.add_prim("sphere_lo", pat, Vector3(hl * 0.16, hh * 0.78, fs * hw * 0.42), Vector3(hl * 0.09, hh * 0.42, hw * 0.24))
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_amber, Vector3(hl * 0.18, hh * 0.85, fs * hw * 0.54), Vector3(hl * 0.06, hh * 0.3, hw * 0.15))
				if not (s > 0 and milky):
					hb.add_prim("sphere_lo", eye_dark, Vector3(hl * 0.19, hh * 0.85, fs * hw * 0.62), Vector3(hl * 0.03, hh * 0.24, hw * 0.08))
				hb.add_prim("sphere_lo", dark, Vector3(hl * 1.04, hh * 0.38, fs * hw * 0.18), Vector3(hl * 0.05, hh * 0.16, hw * 0.12))
			hb.add_prim("box", inner_dark, Vector3(hl * 0.56, -hh * 0.2, 0.0), Vector3(hl * 0.92, hh * 0.12, hw * 0.66))
			for i in 7:
				var tx := hl * (0.28 + float(i) * 0.12)
				var tz := lerpf(hw * 0.56, hw * 0.34, float(i) / 6.0)
				for s: int in [-1, 1]:
					hb.add_prim("spike_ny", bone, Vector3(tx, -hh * 0.18, float(s) * tz), Vector3(hh * 0.16, hh * (0.48 if i % 2 == 0 else 0.34), hh * 0.14))
			# hinged long flat lower jaw with upward teeth
			mb_jaw.add_loft([
				[Vector3(-hl * 0.06, 0.0, 0.0), hh * 0.22, hh * 0.3, hw * 0.76, dark, skin, belly],
				[Vector3(hl * 0.48, -hh * 0.02, 0.0), hh * 0.18, hh * 0.26, hw * 0.52, dark, skin, belly],
				[Vector3(hl * 0.98, -hh * 0.02, 0.0), hh * 0.16, hh * 0.22, hw * 0.36, dark, skin, belly],
			])
			mb_jaw.add_prim("box", tongue_col, Vector3(hl * 0.48, hh * 0.08, 0.0), Vector3(hl * 0.84, hh * 0.1, hw * 0.56))
			for i in 6:
				var tx := hl * (0.22 + float(i) * 0.13)
				var tz := lerpf(hw * 0.48, hw * 0.28, float(i) / 5.0)
				for s: int in [-1, 1]:
					mb_jaw.add_prim("spike_py", bone, Vector3(tx, hh * 0.08, float(s) * tz), Vector3(hh * 0.14, hh * 0.38, hh * 0.12))
		"mammal":
			# pointed muzzle, dark nose button, two upright rounded triangular ears, bright dark eyes
			hb.add_loft([
				[Vector3(-hl * 0.1, hh * 0.04, 0.0), hh * 0.62, hh * 0.54, hw * 0.68, pat, skin, belly],
				[Vector3(hl * 0.38, 0.0, 0.0), hh * 0.48, hh * 0.44, hw * 0.5, skin, skin, belly],
				[Vector3(hl * 0.88, -hh * 0.06, 0.0), hh * 0.26, hh * 0.24, hw * 0.28, skin, skin, belly],
			])
			hb.add_prim("sphere_lo", Color("#2a1c1a"), Vector3(hl * 0.94, -hh * 0.04, 0.0), Vector3(hl * 0.1, hh * 0.16, hw * 0.16))
			for s: int in [-1, 1]:
				var fs := float(s)
				hb.add_prim("cone_py", dark, Vector3(hl * 0.08, hh * 0.45, fs * hw * 0.48), Vector3(hl * 0.18, hh * 0.52, hw * 0.28), Vector3(fs * 0.35, 0.0, -0.18))
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_dark, Vector3(hl * 0.44, hh * 0.16, fs * hw * 0.45), Vector3(hl * 0.11, hh * 0.14, hw * 0.1))
		_:
			# "small" (Thescelosaurus): alert nimble herbivore head with narrow beak
			hb.add_loft([
				[Vector3(-hl * 0.1, hh * 0.04, 0.0), hh * 0.58, hh * 0.46, hw * 0.58, pat, skin, belly],
				[Vector3(hl * 0.4, 0.0, 0.0), hh * 0.46, hh * 0.38, hw * 0.44, skin, skin, belly],
				[Vector3(hl * 0.9, -hh * 0.1, 0.0), hh * 0.24, hh * 0.22, hw * 0.24, dark, skin, belly],
			])
			for s: int in [-1, 1]:
				hb.add_prim("sphere_lo", eye_milky if (s > 0 and milky) else eye_dark, Vector3(hl * 0.44, hh * 0.18, float(s) * hw * 0.44), Vector3(hl * 0.11, hh * 0.14, hw * 0.09))

	var head_mesh := hb.build()
	var mouth_mesh: ArrayMesh = mb_jaw.build() if has_mouth else null

	# -------- 4. TAIL SEGMENTS --------
	var n_tail := 2 if shape in ["cera", "ankylo", "mammal"] else 3
	var tail_fracs := PackedFloat32Array([0.52, 0.48]) if n_tail == 2 else PackedFloat32Array([0.38, 0.34, 0.28])
	var tail_meshes: Array[ArrayMesh] = []
	var tail_lens: Array[float] = []
	var tr: float = Q.tr * L
	var flat_r := 1.42 if shape == "hadro" else (1.15 if shape == "rex" else (0.85 if shape == "croc" else 1.0))
	for k in n_tail:
		var seg_len: float = Q.tl * L * tail_fracs[k]
		var r0 := tr * (1.0 if k == 0 else (0.62 if k == 1 else 0.34))
		var r1 := tr * (0.62 if k == 0 else (0.34 if k == 1 else 0.09))
		if n_tail == 2 and k == 1: r1 = tr * (0.28 if shape == "ankylo" else 0.12)
		var ridge_h := (0.22 if shape in ["rex", "hadro"] else (0.14 if shape == "croc" else 0.06)) * r0
		var tm := _bake_tail_seg(
			seg_len, r0, r1, flat_r, skin, pat, belly, ridge_h,
			shape in ["rex", "raptor", "hadro"],
			shape == "croc",
			shape == "raptor" and k == n_tail - 1,
			L if (shape == "ankylo" and k == n_tail - 1) else 0.0,
			dark
		)
		tail_meshes.append(tm)
		tail_lens.append(seg_len)

	# -------- 5. LEGS --------
	var leg_meshes: Dictionary = {}
	var lw: float = Q.legw * L
	if Q.quad:
		var splay := 0.85 if shape == "croc" else (0.18 if shape == "ankylo" else 0.08)
		var clawed := shape in ["croc", "mammal", "ankylo"]
		var hoof_c := claw if clawed else horn.lerp(dark, 0.45)
		leg_meshes.fl = _bake_quad_leg(H, lw * 0.85, skin, dark, hoof_c, true, splay, -1, clawed)
		leg_meshes.fr = _bake_quad_leg(H, lw * 0.85, skin, dark, hoof_c, true, splay, 1, clawed)
		leg_meshes.bl = _bake_quad_leg(H, lw * 1.05, skin, dark, hoof_c, false, splay, -1, clawed)
		leg_meshes.br = _bake_quad_leg(H, lw * 1.05, skin, dark, hoof_c, false, splay, 1, clawed)
	else:
		var heavy := shape in ["rex", "pachy"]
		var sickle := shape == "raptor"
		leg_meshes.l = _bake_biped_leg(H, lw, skin, dark, pat, claw, -1, sickle, heavy)
		leg_meshes.r = _bake_biped_leg(H, lw, skin, dark, pat, claw, 1, sickle, heavy)

	var bundle := {
		torso = torso_mesh,
		neck = neck_mesh,
		head = head_mesh,
		mouth = mouth_mesh,
		tail = tail_meshes,
		tail_lens = tail_lens,
		legs = leg_meshes,
	}
	_animal_cache[key] = bundle
	return bundle

## L: body length in metres. o: { col, pat, milky, notch }
static func build_animal(shape: String, L: float, o: Dictionary) -> Node3D:
	if shape == "fish": return build_fish(L, o)
	var bundle := _bake_animal_meshes(shape, L, o)
	var vmat := _vmat(0.85)
	var Q: Dictionary = P[shape]
	var H: float = Q.hip * L
	var bl: float = Q.bl * L
	var bh: float = Q.bh * L
	var bw: float = Q.bw * L
	var nl: float = Q.neck * L
	var hl: float = Q.hl * L
	var hh: float = Q.hh * L
	var up := 0.35 if shape == "hadro" else (-0.05 if shape in ["croc", "ankylo", "mammal"] else 0.25)

	var root := Node3D.new()
	var body := Node3D.new()
	body.position.y = H
	root.add_child(body)

	var torso := _mi(bundle.torso as ArrayMesh, vmat, Vector3.ZERO, body)

	# articulated tail chain (each segment MeshInstance3D acts directly as its own pivot)
	var tail: Array[Node3D] = []
	var tail_meshes: Array = bundle.tail
	var tail_lens: Array = bundle.tail_lens
	var parent: Node3D = body
	var tx := -bl * 0.84
	for k in tail_meshes.size():
		var piv := _mi(tail_meshes[k] as ArrayMesh, vmat, Vector3(tx, bh * 0.12 if k == 0 else 0.0, 0.0), parent)
		tail.append(piv)
		parent = piv
		tx = -float(tail_lens[k]) * 0.93

	# neck, head, and optional hinged lower jaw
	var neck := _mi(bundle.neck as ArrayMesh, vmat, Vector3(bl * 0.75, bh * 0.3, 0.0), body)
	var head := _mi(bundle.head as ArrayMesh, vmat, Vector3(cos(up) * nl, sin(up) * nl, 0.0), neck)
	var mouth: Node3D = null
	if bundle.mouth != null:
		mouth = _mi(bundle.mouth as ArrayMesh, vmat, Vector3(hl * 0.12, -hh * 0.3, 0.0), head)

	# sculpted legs (each leg MeshInstance3D is its own hip pivot)
	var legs: Array[Node3D] = []
	var lm: Dictionary = bundle.legs
	if Q.quad:
		for fx_i in 2:
			var is_front := fx_i == 0
			var lx := (0.6 if is_front else -0.55) * bl
			for s: int in [-1, 1]:
				var mk := ("fl" if s < 0 else "fr") if is_front else ("bl" if s < 0 else "br")
				legs.append(_mi(lm[mk] as ArrayMesh, vmat, Vector3(lx, 0.0, float(s) * bw * 0.72), body))
	else:
		for s: int in [-1, 1]:
			legs.append(_mi(lm["l" if s < 0 else "r"] as ArrayMesh, vmat, Vector3(-0.1 * bl, 0.0, float(s) * bw * 0.75), body))

	var u := {
		legs = legs, tail = tail, body = body, torso = torso,
		head = neck, jaw = head, mouth = mouth,
		H = H, L = L, hl = hl, hh = hh, bw = bw,
		nb = bl * 0.75, nby = bh * 0.3, nl = nl, up = up,
		fish = false, quad = bool(Q.quad),
	}
	root.set_meta("u", u)
	rig_for(root, u)
	return root

static func _bake_fish_meshes(L: float, col_s: String, pat_s: String) -> Dictionary:
	var key := "fish|%.3f|%s|%s" % [L, col_s, pat_s]
	if _animal_cache.has(key): return _animal_cache[key]
	var skin := Color(col_s)
	var pat := Color(pat_s)
	var belly := _col_shade(skin, 0.34)
	var fin := pat.lerp(skin, 0.35)
	var eye_c := Color("#d8c860")
	var eye_p := Color("#121210")

	var bb := MeshBuf.new()
	# sleek predatory hydrodynamic fish body + elongated gar snout
	bb.add_loft([
		[Vector3(-L * 0.3, 0.0, 0.0), L * 0.036, L * 0.032, L * 0.022, pat, skin, belly, L * 0.008],
		[Vector3(-L * 0.06, 0.0, 0.0), L * 0.066, L * 0.056, L * 0.048, pat, skin, belly, L * 0.01],
		[Vector3(L * 0.16, 0.0, 0.0), L * 0.058, L * 0.05, L * 0.046, pat, skin, belly, L * 0.006],
		[Vector3(L * 0.3, 0.0, 0.0), L * 0.036, L * 0.03, L * 0.032, pat, skin, belly],
		[Vector3(L * 0.52, -L * 0.004, 0.0), L * 0.015, L * 0.012, L * 0.016, pat, pat, belly],
	])
	# dorsal fin, anal fin, paired pectoral & pelvic fins
	bb.add_prim("box", fin, Vector3(-L * 0.14, L * 0.072, 0.0), Vector3(L * 0.14, L * 0.062, L * 0.012), Vector3(0.0, 0.0, 0.25))
	bb.add_prim("box", fin, Vector3(-L * 0.16, -L * 0.055, 0.0), Vector3(L * 0.09, L * 0.042, L * 0.01), Vector3(0.0, 0.0, -0.25))
	for s: int in [-1, 1]:
		var fs := float(s)
		bb.add_prim("box", fin, Vector3(L * 0.12, -L * 0.032, fs * L * 0.055), Vector3(L * 0.095, L * 0.012, L * 0.055), Vector3(fs * 0.45, -fs * 0.45, -0.2))
		bb.add_prim("box", fin, Vector3(-L * 0.04, -L * 0.046, fs * L * 0.036), Vector3(L * 0.065, L * 0.01, L * 0.035), Vector3(fs * 0.45, -fs * 0.35, -0.15))
		bb.add_prim("sphere_lo", eye_c, Vector3(L * 0.28, L * 0.016, fs * L * 0.032), Vector3(L * 0.018, L * 0.018, L * 0.01))
		bb.add_prim("sphere_lo", eye_p, Vector3(L * 0.286, L * 0.016, fs * L * 0.038), Vector3(L * 0.01, L * 0.01, L * 0.008))

	var tb := MeshBuf.new()
	# narrow caudal peduncle + swept forked tail fin
	tb.add_loft([
		[Vector3(0.0, 0.0, 0.0), L * 0.034, L * 0.03, L * 0.02, pat, skin, belly],
		[Vector3(-L * 0.1, 0.0, 0.0), L * 0.022, L * 0.02, L * 0.012, pat, skin, belly],
	])
	tb.add_prim("box", fin, Vector3(-L * 0.15, L * 0.038, 0.0), Vector3(L * 0.13, L * 0.068, L * 0.01), Vector3(0.0, 0.0, -0.35))
	tb.add_prim("box", fin, Vector3(-L * 0.14, -L * 0.034, 0.0), Vector3(L * 0.11, L * 0.058, L * 0.01), Vector3(0.0, 0.0, 0.35))

	var bundle := { body = bb.build(), tail = tb.build() }
	_animal_cache[key] = bundle
	return bundle

## A gar or bowfin: long predatory body, swept fins, forked tail. Zero leaked orphan nodes!
static func build_fish(L: float, o: Dictionary) -> Node3D:
	var bundle := _bake_fish_meshes(L, String(o.col), String(o.pat))
	var vmat := _vmat(0.55)
	var root := Node3D.new()
	var body := _mi(bundle.body as ArrayMesh, vmat, Vector3.ZERO, root)
	var tp := _mi(bundle.tail as ArrayMesh, vmat, Vector3(-L * 0.29, 0.0, 0.0), body)
	var tail: Array[Node3D] = [tp]
	# head points to body (never an unparented Node3D.new()), eliminating the ObjectDB leak!
	var u := { legs = [] as Array[Node3D], tail = tail, body = body, torso = body, head = body, jaw = null, mouth = null, H = 0.0, L = L, fish = true, quad = false }
	root.set_meta("u", u)
	rig_for(root, u)
	return root

## A small limp body held crosswise in a mother's jaws.
static func build_prey(L: float) -> Node3D:
	var key := int(L * 1000.0)
	var mesh: ArrayMesh
	if _prey_cache.has(key):
		mesh = _prey_cache[key]
	else:
		var mb := MeshBuf.new()
		var fur := Color("#7c6c4a")
		var dark := Color("#544630")
		var belly := Color("#a8946e")
		var blood := Color("#6e221b")
		mb.add_loft([
			[Vector3(-L * 0.45, -L * 0.04, 0.0), L * 0.08, L * 0.07, L * 0.09, dark, fur, belly],
			[Vector3(0.0, 0.0, 0.0), L * 0.15, L * 0.13, L * 0.16, dark, fur, belly],
			[Vector3(L * 0.42, -L * 0.06, 0.0), L * 0.11, L * 0.09, L * 0.11, dark, fur, belly],
			[Vector3(L * 0.68, -L * 0.18, 0.0), L * 0.06, L * 0.05, L * 0.06, dark, fur, belly],
		])
		# limp dangling tail & legs
		mb.add_prim("cone_nx", dark, Vector3(-L * 0.42, -L * 0.04, 0.0), Vector3(L * 0.58, L * 0.065, L * 0.065), Vector3(0.0, 0.0, -0.42))
		for s: int in [-1, 1]:
			mb.add_prim("cyl", dark, Vector3(-L * 0.18, -L * 0.08, float(s) * L * 0.12), Vector3(L * 0.045, L * 0.28, L * 0.045), Vector3(0.0, 0.0, -0.22))
			mb.add_prim("cyl", dark, Vector3(L * 0.24, -L * 0.08, float(s) * L * 0.1), Vector3(L * 0.035, L * 0.22, L * 0.035), Vector3(0.0, 0.0, 0.28))
		mb.add_prim("sphere_lo", blood, Vector3(L * 0.08, -L * 0.04, L * 0.12), Vector3(L * 0.18, L * 0.09, L * 0.08))
		mesh = mb.build()
		_prey_cache[key] = mesh
	var g := Node3D.new()
	_mi(mesh, _vmat(0.88), Vector3.ZERO, g)
	g.rotation.y = PI / 2
	return g

static func _get_egg_mesh() -> ArrayMesh:
	if _egg_mesh: return _egg_mesh
	var mb := MeshBuf.new()
	var cream := Color("#eadec4")
	var warm := Color("#dfd0b0")
	var spec := Color("#8a7454")
	mb.add_loft([
		[Vector3(0.0, -0.22, 0.0), 0.03, 0.03, 0.03, warm, warm, warm],
		[Vector3(0.0, -0.14, 0.0), 0.12, 0.12, 0.12, warm, warm, warm],
		[Vector3(0.0, -0.02, 0.0), 0.155, 0.155, 0.155, cream, cream, warm],
		[Vector3(0.0, 0.1, 0.0), 0.132, 0.132, 0.132, cream, cream, cream],
		[Vector3(0.0, 0.19, 0.0), 0.072, 0.072, 0.072, cream, cream, cream],
		[Vector3(0.0, 0.23, 0.0), 0.022, 0.022, 0.022, cream, cream, cream],
	], Vector3.RIGHT, true, true)
	# subtle organic shell speckles
	for i in 10:
		var a := float(i) * 2.399
		var yy := -0.08 + float(i % 5) * 0.055
		var rr := 0.152 * cos(yy * 4.5)
		mb.add_prim("sphere_lo", spec, Vector3(cos(a) * rr, yy, sin(a) * rr), Vector3(0.018, 0.014, 0.018))
	_egg_mesh = mb.build()
	return _egg_mesh

static func _get_nest_mesh() -> ArrayMesh:
	if _nest_mesh: return _nest_mesh
	var mb := MeshBuf.new()
	var mud_outer := Color("#745d3f")
	var mud_top := Color("#866d4b")
	var mud_inner := Color("#5c482e")
	var twig_a := Color("#4e3a24")
	var twig_b := Color("#644c30")
	var fern_g := Color("#546830")
	var fern_d := Color("#7c6a38")
	var shell_c := Color("#d4c7aa")
	# organic sculpted mud crater rim (24 segments with subtle height/radius undulations)
	var segs := 24
	for i in segs:
		var a0 := float(i) / segs * TAU
		var a1 := float(i + 1) / segs * TAU
		var r_mid0 := 1.34 + sin(a0 * 5.0) * 0.08
		var r_mid1 := 1.34 + sin(a1 * 5.0) * 0.08
		var h0 := 0.26 + sin(a0 * 3.0 + 1.1) * 0.055
		var h1 := 0.26 + sin(a1 * 3.0 + 1.1) * 0.055
		var o0 := Vector3(cos(a0) * (r_mid0 + 0.42), 0.0, sin(a0) * (r_mid0 + 0.42))
		var o1 := Vector3(cos(a1) * (r_mid1 + 0.42), 0.0, sin(a1) * (r_mid1 + 0.42))
		var t0 := Vector3(cos(a0) * r_mid0, h0, sin(a0) * r_mid0)
		var t1 := Vector3(cos(a1) * r_mid1, h1, sin(a1) * r_mid1)
		var in0 := Vector3(cos(a0) * (r_mid0 - 0.34), 0.04, sin(a0) * (r_mid0 - 0.34))
		var in1 := Vector3(cos(a1) * (r_mid1 - 0.34), 0.04, sin(a1) * (r_mid1 - 0.34))
		# outer slope, inner slope, and bowl floor (all normals pointing skyward/outward)
		mb.add_quad(o0, o1, t1, t0, mud_outer if i % 2 == 0 else mud_top)
		mb.add_quad(t0, t1, in1, in0, mud_top if i % 2 == 0 else mud_inner)
		mb.add_tri(Vector3(0.0, 0.025, 0.0), in0, in1, mud_inner)
	# woven branches & twigs nestled around the rim & litter bed
	for i in 18:
		var a := float(i) / 18.0 * TAU + sin(float(i) * 4.3) * 0.15
		var r := 1.24 + sin(float(i) * 2.9) * 0.14
		mb.add_prim("cyl_c", twig_a if i % 2 == 0 else twig_b, Vector3(cos(a) * r, 0.19 + (i % 3) * 0.015, sin(a) * r), Vector3(0.022, 0.54, 0.022), Vector3(0.08, -a, PI * 0.5 + 0.06))
	# delicate tapered fern fronds & dry stalks draped naturally along the crater rim
	for i in 28:
		var a := float(i) / 28.0 * TAU + sin(float(i) * 7.0) * 0.18
		var r := 1.34 + sin(float(i) * 3.7) * 0.14
		var col := fern_d if i % 3 == 0 else fern_g
		var flen := 0.42 + float(i % 4) * 0.08
		var base := Vector3(cos(a) * r, 0.21, sin(a) * r)
		var out_dir := Vector3(cos(a + sin(float(i)) * 0.35), 0.12 + float(i % 3) * 0.08, sin(a + sin(float(i)) * 0.35)).normalized()
		mb.add_oriented("cone_px", col, base, out_dir, Vector3(flen, 0.016, 0.048))
		var side_a := a + (0.45 if i % 2 == 0 else -0.45)
		var side_dir := Vector3(cos(side_a), 0.06 + float(i % 2) * 0.06, sin(side_a)).normalized()
		mb.add_oriented("cone_px", _col_shade(col, 0.10), base, side_dir, Vector3(flen * 0.72, 0.012, 0.036))
	# scattered broken hatched eggshell halves inside the nest bowl
	for i in 10:
		var a := float(i) * 2.35
		var r := 0.28 + float(i % 4) * 0.19
		mb.add_prim("hemi", shell_c, Vector3(cos(a) * r, 0.055, sin(a) * r), Vector3(0.058, 0.058, 0.058), Vector3(PI if i % 2 else 0.35, float(i), 0.45 * float(i)))
	_nest_mesh = mb.build()
	return _nest_mesh

## The nest: a trampled mud crater of woven twigs, fern fronds, shell fragments, and 3 toggleable speckled eggs.
static func build_nest() -> Node3D:
	var g := Node3D.new()
	_mi(_get_nest_mesh(), _vmat(0.92, true), Vector3.ZERO, g)
	var egg_mat := _vmat(0.58)
	var egg_m := _get_egg_mesh()
	var eggs: Array[Node3D] = []
	for i in 3:
		var e := _mi(egg_m, egg_mat, Vector3(-0.34 + float(i) * 0.32, 0.2, 0.2 - float(i) * 0.18), g)
		e.rotation = Vector3(0.15 * float(i - 1), float(i) * 0.9, 0.45 - float(i) * 0.4)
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
		tail[i].rotation.y = sin(t * 1.6 + id - i * 0.85) * (.12 + amp * .15)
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

static func _bake_prop_mesh(kind: String) -> ArrayMesh:
	if _prop_cache.has(kind): return _prop_cache[kind]
	var mb := MeshBuf.new()
	var bone := Color("#e4dac2")
	var bone_old := Color("#c6b898")
	var horn := Color("#b6a27e")
	var dark := Color("#1c1612")
	match kind:
		"egg":
			return _get_egg_mesh()
		"bones":
			# detailed weathered ribbed skeleton with vertebrae, hip pelvis, femur & skull fragment
			for i in range(-4, 5):
				var rad := 0.78 - absf(float(i)) * 0.085
				mb.add_torus_arc(rad, 0.048, 5, 8, PI, bone if i % 2 == 0 else bone_old, Vector3(float(i) * 0.32, 0.0, 0.0), Vector3(0.0, PI * 0.5, 0.0))
				# spine vertebra nubs
				mb.add_prim("box", bone_old, Vector3(float(i) * 0.32, rad + 0.06, 0.0), Vector3(0.16, 0.14, 0.11))
			mb.add_prim("cyl_c", bone, Vector3(0.0, 0.74, 0.0), Vector3(0.075, 2.85, 0.075), Vector3(0.0, 0.0, PI * 0.5))
			# pelvic plate & scattered weathered femur
			mb.add_prim("box", bone_old, Vector3(-1.45, 0.24, 0.0), Vector3(0.52, 0.38, 0.58), Vector3(0.2, 0.3, 0.4))
			mb.add_prim("cyl_c", bone, Vector3(-1.35, 0.11, 0.82), Vector3(0.085, 1.05, 0.085), Vector3(0.0, 0.35, PI * 0.5))
			for s: int in [-1, 1]:
				mb.add_prim("sphere_lo", bone, Vector3(-1.35 + float(s) * 0.52, 0.12, 0.82 + float(s) * 0.18), Vector3(0.12, 0.11, 0.14))
			# weathered partial skull resting at front
			mb.add_prim("sphere", bone_old, Vector3(1.88, 0.26, 0.18), Vector3(0.46, 0.28, 0.28), Vector3(0.1, -0.3, -0.15))
			mb.add_prim("cone_px", bone, Vector3(2.15, 0.2, 0.24), Vector3(0.42, 0.16, 0.16), Vector3(0.0, -0.3, -0.25))
		"ammonite":
			# true ribbed 3D logarithmic ammonite fossil spiral (2.3 turns!)
			var stone_a := Color("#c4b090")
			var stone_b := Color("#968266")
			var rings: Array = []
			var steps := 26
			for i in steps:
				var f := float(i) / float(steps - 1)
				var ang := f * TAU * 2.15
				var rad := 0.035 + pow(f, 1.35) * 0.36
				var tube := 0.014 + pow(f, 1.25) * 0.095
				var rib := 1.0 + (0.14 if i % 2 == 0 else -0.06)
				var col := stone_a if i % 2 == 0 else stone_b
				rings.append([Vector3(cos(ang) * rad, tube * 0.85, sin(ang) * rad), tube * rib, tube * 0.85, tube * rib, col, col.darkened(0.1), stone_b.darkened(0.2)])
			mb.add_loft(rings, Vector3.UP, true, true)
		"meat":
			# juicy marbled haunch with muscle lobes, sinew highlight & bone stub
			mb.add_prim("sphere", Color("#7c261f"), Vector3(0.0, 0.055, 0.0), Vector3(0.16, 0.072, 0.105))
			mb.add_prim("sphere_lo", Color("#b84c38"), Vector3(0.06, 0.075, 0.025), Vector3(0.1, 0.05, 0.072), Vector3(0.2, 0.3, 0.1))
			mb.add_prim("sphere_lo", Color("#5c1814"), Vector3(-0.07, 0.048, -0.02), Vector3(0.09, 0.048, 0.065))
			mb.add_prim("cyl_c", bone, Vector3(-0.15, 0.06, 0.0), Vector3(0.022, 0.11, 0.022), Vector3(0.0, 0.0, PI * 0.5 - 0.15))
		"skull":
			# iconic weathered Triceratops skull: scalloped frill + epoccipitals, eye sockets, beak, 3 curved horns
			mb.add_loft([
				[Vector3(-0.35, 0.38, 0.0), 0.36, 0.28, 0.38, bone, bone_old, bone_old],
				[Vector3(0.18, 0.34, 0.0), 0.32, 0.26, 0.32, bone, bone_old, bone_old],
				[Vector3(0.68, 0.22, 0.0), 0.22, 0.18, 0.2, bone_old, bone_old, bone_old],
				[Vector3(0.98, 0.14, 0.0), 0.12, 0.11, 0.12, bone_old, horn, horn],
			])
			# scalloped frill + triangular bone rim points
			var fc := Vector3(-0.58, 0.68, 0.0)
			var frot := Vector3(0.0, 0.0, -0.58)
			mb.add_prim("cyl_c", bone, fc, Vector3(0.68, 0.11, 0.68), frot)
			var fb := Basis.from_euler(frot, EULER_ORDER_XYZ)
			for ei in 7:
				var ea := lerpf(-1.95, 1.95, float(ei) / 6.0)
				var ldir := Vector3(-cos(ea), 0.0, sin(ea))
				var rp := fc + fb * (ldir * 0.65)
				mb.add_oriented("spike_px", bone_old, rp, fb * ldir, Vector3(0.14, 0.08, 0.08))
			# twin forward-curved brow horns + dark sunken eye sockets + nasal cavity
			for s: int in [-1, 1]:
				var fs := float(s)
				var h0 := Vector3(0.15, 0.58, fs * 0.26)
				mb.add_prim("cone_px", horn, h0, Vector3(0.6, 0.095, 0.095), Vector3(0.0, -fs * 0.14, 0.52))
				mb.add_prim("cone_px", bone, h0 + Vector3(0.46, 0.27, fs * 0.07), Vector3(0.48, 0.06, 0.06), Vector3(0.0, -fs * 0.05, 0.22))
				mb.add_prim("sphere_lo", dark, Vector3(0.24, 0.42, fs * 0.32), Vector3(0.13, 0.12, 0.07))
				mb.add_prim("sphere_lo", dark, Vector3(0.68, 0.28, fs * 0.18), Vector3(0.11, 0.08, 0.06))
			mb.add_prim("cone_px", horn, Vector3(0.74, 0.36, 0.0), Vector3(0.36, 0.085, 0.085), Vector3(0.0, 0.0, 0.88))
		"feather":
			# arched raptor quill with ivory central rachis & barred layered feather vanes
			var rachis := Color("#dfd4b8")
			var bar_l := Color("#ccb896")
			var bar_d := Color("#4e3c2c")
			for i in 12:
				var f := float(i) / 11.0
				var x := -0.48 + f * 0.96
				var y := 0.07 + sin(f * PI) * 0.085
				var slope := cos(f * PI) * 0.22
				mb.add_prim("cyl_c", rachis, Vector3(x, y, 0.0), Vector3(0.011 * (1.1 - f * 0.6), 0.095, 0.011 * (1.1 - f * 0.6)), Vector3(0.0, 0.0, PI * 0.5 + slope))
				if i >= 2:
					var vw := sin((f - 0.12) / 0.88 * PI) * 0.165
					var vc := bar_l if i % 3 == 0 else bar_d
					for s: int in [-1, 1]:
						mb.add_prim("box", vc, Vector3(x, y, float(s) * vw * 0.55), Vector3(0.095, 0.01, vw), Vector3(float(s) * 0.12, float(s) * 0.48, slope))
		"stump":
			# fluted weathered tree stump with spreading gnarled roots, bark ridges, heartwood rings & shelf fungus!
			var bark := Color("#483322")
			var bark_d := Color("#362518")
			var wood := Color("#96754e")
			var wood_in := Color("#6e5134")
			var moss := Color("#546a34")
			mb.add_loft([
				[Vector3(0.0, 0.0, 0.0), 0.78, 0.78, 0.78, bark_d, bark_d, bark_d],
				[Vector3(0.0, 0.45, 0.0), 0.58, 0.58, 0.58, bark, bark, bark],
				[Vector3(0.0, 1.38, 0.0), 0.52, 0.52, 0.52, bark, bark_d, bark],
				[Vector3(0.0, 1.5, 0.0), 0.54, 0.54, 0.54, bark, bark, bark],
			], Vector3.RIGHT, false, false)
			# warm cut heartwood top + darker inner growth ring
			mb.add_prim("cyl_c", wood, Vector3(0.0, 1.51, 0.0), Vector3(0.51, 0.05, 0.51))
			mb.add_prim("cyl_c", wood_in, Vector3(0.0, 1.53, 0.0), Vector3(0.24, 0.04, 0.24))
			# 6 flared gnarled spreading roots + moss cushion
			for i in 6:
				var a := float(i) / 6.0 * TAU + 0.25
				var rx := cos(a) * 0.78
				var rz := sin(a) * 0.78
				mb.add_oriented("cone_px", bark_d, Vector3(cos(a) * 0.42, 0.24, sin(a) * 0.42), Vector3(cos(a), -0.32, sin(a)), Vector3(0.88, 0.19, 0.16))
				if i % 2 == 0:
					mb.add_prim("sphere_lo", moss, Vector3(rx * 0.72, 0.22, rz * 0.72), Vector3(0.22, 0.09, 0.18))
			# shelf fungi on bark
			mb.add_prim("cyl_c", Color("#c6a874"), Vector3(0.52, 0.85, 0.15), Vector3(0.18, 0.045, 0.14))
			mb.add_prim("cyl_c", Color("#b49462"), Vector3(0.48, 0.72, 0.26), Vector3(0.14, 0.04, 0.11))
		"beetle":
			# mossy rotting log (glossy iridescent beetles added as a separate shiny surface in build_prop)
			var log_c := Color("#4c3724")
			var log_d := Color("#38281a")
			var moss := Color("#506632")
			mb.add_loft([
				[Vector3(-0.98, 0.18, 0.24), 0.22, 0.18, 0.22, log_c, log_d, log_d],
				[Vector3(-0.3, 0.2, 0.25), 0.21, 0.19, 0.21, moss, log_c, log_d],
				[Vector3(0.38, 0.19, 0.24), 0.2, 0.18, 0.2, log_c, log_c, log_d],
				[Vector3(0.95, 0.16, 0.23), 0.17, 0.16, 0.17, log_d, log_d, log_d],
			])
			mb.add_prim("sphere_lo", moss, Vector3(-0.22, 0.36, 0.25), Vector3(0.28, 0.07, 0.16))
			mb.add_prim("sphere_lo", moss, Vector3(0.45, 0.33, 0.22), Vector3(0.2, 0.06, 0.14))
		"shoot":
			# vibrant prehistoric green shoots & curled fern fronds sprouting from dark ash mound
			mb.add_prim("sphere_lo", Color("#2a2622"), Vector3(0.0, 0.02, 0.0), Vector3(0.26, 0.06, 0.26))
			var green_a := Color("#7cb23c")
			var green_b := Color("#96cc48")
			for i in 5:
				var a := float(i) / 5.0 * TAU + 0.3
				var h := 0.28 + float(i % 3) * 0.07
				mb.add_prim("cone_py", green_a if i % 2 == 0 else green_b, Vector3(cos(a) * 0.04, 0.03, sin(a) * 0.04), Vector3(0.032, h, 0.024), Vector3(sin(a) * 0.36, 0.0, -cos(a) * 0.36))
				mb.add_prim("sphere_lo", green_b, Vector3(cos(a) * (0.04 + h * 0.36), h * 0.92, sin(a) * (0.04 + h * 0.36)), Vector3(0.035, 0.035, 0.035))
		_:
			pass
	var m := mb.build()
	_prop_cache[kind] = m
	return m

static func _bake_beetle_cluster() -> ArrayMesh:
	if _prop_cache.has("beetle_bugs"): return _prop_cache["beetle_bugs"]
	var mb := MeshBuf.new()
	var cols: Array[Color] = [Color("#1c3638"), Color("#283c24"), Color("#2c2640"), Color("#3c321c"), Color("#1e343c"), Color("#263a2c")]
	var spots: Array = [
		[Vector3(-0.62, 0.03, -0.08), 0.4],
		[Vector3(-0.32, 0.39, 0.25), -0.3],
		[Vector3(-0.02, 0.03, -0.12), 1.1],
		[Vector3(0.24, 0.39, 0.24), 0.7],
		[Vector3(0.56, 0.03, -0.06), -0.8],
		[Vector3(0.04, 0.025, 0.02), 0.1],
	]
	for i in spots.size():
		var p: Vector3 = spots[i][0]
		var yaw: float = spots[i][1]
		var col: Color = cols[i]
		var head_c := col.darkened(0.35)
		var b := Basis(Vector3.UP, yaw)
		mb.add_prim("sphere_lo", col, p + Vector3(0.0, 0.012, 0.0), Vector3(0.056, 0.028, 0.042), Vector3(0.0, yaw, 0.0))
		mb.add_prim("sphere_lo", head_c, p + b * Vector3(0.056, 0.01, 0.0), Vector3(0.022, 0.018, 0.026), Vector3(0.0, yaw, 0.0))
		for s: int in [-1, 1]:
			for li in 3:
				mb.add_prim("box", head_c, p + b * Vector3(-0.02 + li * 0.024, 0.004, float(s) * 0.046), Vector3(0.008, 0.006, 0.028), Vector3(0.0, yaw, 0.0))
	var m := mb.build()
	_prop_cache["beetle_bugs"] = m
	return m

## Set dressing for the places you find and the things you carry.
static func build_prop(kind: String) -> Node3D:
	var g := Node3D.new()
	if kind == "eyes":
		for z: int in [-1, 1]:
			var e := part(geo("sphere"), mat("#ffe08a", { unshaded = true }), .045, .045, .045, 0, 0, z * .1, g)
			e.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		return g
	var m := _bake_prop_mesh(kind)
	var rough := 0.58 if kind == "egg" else (0.72 if kind == "meat" else 0.88)
	var mi := _mi(m, _vmat(rough, kind in ["bones", "feather"]), Vector3.ZERO, g)
	if kind == "egg":
		mi.position = Vector3(0.0, 0.2, 0.0)
		mi.rotation.z = 0.3
	elif kind == "beetle":
		# shiny iridescent beetles on & beside the rotting log
		_mi(_bake_beetle_cluster(), _vmat(0.22, false, 0.45), Vector3.ZERO, g)
	return g

static func build_carcass(meat: float) -> Node3D:
	var g := Node3D.new()
	var r := minf(4.0, 0.6 + sqrt(meat) * 0.12)
	# Child 0 MUST be the flesh mesh with scale.y = r * 0.32 (view.gd shrinks child 0's scale.y as meat is eaten!)
	var flesh_mesh: ArrayMesh
	if _prop_cache.has("carcass_flesh"):
		flesh_mesh = _prop_cache["carcass_flesh"]
	else:
		var fb := MeshBuf.new()
		fb.add_prim("sphere", Color("#6e241c"), Vector3(0.0, 0.0, 0.0), Vector3(1.0, 1.0, 1.0))
		fb.add_prim("sphere_lo", Color("#983a2a"), Vector3(0.24, 0.25, 0.18), Vector3(0.58, 0.65, 0.58))
		fb.add_prim("sphere_lo", Color("#521713"), Vector3(-0.3, 0.12, -0.15), Vector3(0.55, 0.62, 0.62))
		flesh_mesh = fb.build()
		_prop_cache["carcass_flesh"] = flesh_mesh
	var flesh := _mi(flesh_mesh, _vmat(0.68), Vector3(0.0, r * 0.12, 0.0), g)
	flesh.scale = Vector3(r, r * 0.32, r * 0.55)
	flesh.set_meta("flesh", true)
	# Merged bleached ribs & spine vertebrae (1 single MeshInstance3D instead of 6+)
	var rb := MeshBuf.new()
	var bone := Color("#e4d6bc")
	var bone_d := Color("#c8b698")
	for i in range(-2, 3):
		rb.add_torus_arc(r * 0.42, r * 0.032, 5, 8, PI, bone if i % 2 == 0 else bone_d, Vector3(float(i) * r * 0.3, r * 0.18, 0.0), Vector3(0.0, PI * 0.5, 0.0))
	rb.add_prim("cyl_c", bone_d, Vector3(0.0, r * 0.56, 0.0), Vector3(r * 0.045, r * 1.45, r * 0.045), Vector3(0.0, 0.0, PI * 0.5))
	_mi(rb.build(), _vmat(0.84, true), Vector3.ZERO, g)
	var pool := part(geo("sphere"), mat("#3a1210", { opacity = 0.5 }), r * 1.3, 0.02, r * 0.9, 0.0, 0.02, 0.0, g)
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return g

## Stylized low-poly first-person 3-claw T. rex slash arcs (attachable to Camera3D during bite/claw strikes).
static func build_fp_claws() -> Node3D:
	if _fp_claws_cache.is_empty():
		var build_side := func(side: int) -> ArrayMesh:
			var mb := MeshBuf.new()
			var fs := float(side)
			var core := Color(1.0, 0.95, 0.84, 0.9)
			var trail := Color(0.95, 0.62, 0.28, 0.45)
			var tip_c := Color(0.28, 0.2, 0.16, 0.95)
			# 3 parallel sweeping crescent slash ribbons + sharp dark-ivory claw tips
			for ci in 3:
				var off_y := float(ci - 1) * 0.085
				var off_x := float(ci - 1) * 0.04 * fs
				var segs := 6
				for k in segs:
					var f0 := float(k) / float(segs)
					var f1 := float(k + 1) / float(segs)
					var a0 := lerpf(-0.95, 0.85, f0)
					var a1 := lerpf(-0.95, 0.85, f1)
					var w0 := sin(f0 * PI) * 0.036
					var w1 := sin(f1 * PI) * 0.036
					var r_arc := 0.52
					var p0 := Vector3(fs * (0.14 + sin(a0) * r_arc * 0.65) + off_x, off_y - a0 * 0.16, -0.58 - cos(a0) * 0.18)
					var p1 := Vector3(fs * (0.14 + sin(a1) * r_arc * 0.65) + off_x, off_y - a1 * 0.16, -0.58 - cos(a1) * 0.18)
					var col := trail.lerp(core, f1)
					mb.add_quad(
						p0 + Vector3(0.0, w0, 0.0),
						p1 + Vector3(0.0, w1, 0.0),
						p1 - Vector3(0.0, w1, 0.0),
						p0 - Vector3(0.0, w0, 0.0),
						col
					)
				# sharp faceted claw tip leading each arc
				var tip_pos := Vector3(fs * (0.14 + sin(0.85) * 0.34) + off_x, off_y - 0.136, -0.7)
				mb.add_prim("spike_px", tip_c, tip_pos, Vector3(0.095, 0.018, 0.018), Vector3(0.0, -fs * 0.55, -0.35))
			return mb.build()
		_fp_claws_cache.left = build_side.call(-1)
		_fp_claws_cache.right = build_side.call(1)
	var g := Node3D.new()
	var m_slash := _vmat(0.3, true, 0.0, true, true)
	var left := _mi(_fp_claws_cache.left as ArrayMesh, m_slash, Vector3.ZERO, g)
	var right := _mi(_fp_claws_cache.right as ArrayMesh, m_slash, Vector3.ZERO, g)
	left.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	right.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.set_meta("left", left)
	g.set_meta("right", right)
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
