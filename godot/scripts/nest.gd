class_name Nest
extends RefCounted
## The nest: an earth mound with a bowl in the top, bedded with dead leaves, twigs and dried fronds.
## Its shape comes from height.png (blender/scripts/build_nest_textures.py), and rise() gives the same shape
## to everything that stands on it. Metres, from the middle of the bowl.

const HALF := 3.4        # the pictures reach this far each way
const REACH := 3.3       # the model ends here, well under the ground
const FLOOR := 1.28      # the flat of the bowl
const CREST := 1.90      # the top of the rim
# the unhatched eggs, to one side, clear of where you and the others hatch
const EGGS: Array[Vector2] = [Vector2(-.86, -.44), Vector2(-.30, -.92), Vector2(.36, -.90)]

static var _h := PackedFloat32Array()
static var _n := 0
static var _bed: ArrayMesh
static var _sticks: ArrayMesh
static var _litter: ArrayMesh
static var _bed_mat: StandardMaterial3D
static var _litter_mat: StandardMaterial3D

static func _load() -> void:
	var img := (load("res://assets/nest/height.png") as Texture2D).get_image()
	if img.is_compressed(): img.decompress()
	img.convert(Image.FORMAT_RGB8)
	var raw := img.get_data()
	_n = img.get_width()
	_h.resize(_n * _n)
	for i in _n * _n: _h[i] = (raw[i * 3] * 256 + raw[i * 3 + 1]) / 65535.0 * 2.0 - 1.4

## height of the nest's surface, x and z metres from its middle
static func rise(x: float, z: float) -> float:
	if _n == 0: _load()
	var fx := clampf((x + HALF) / (2 * HALF) * _n - .5, 0, _n - 1.001)
	var fz := clampf((z + HALF) / (2 * HALF) * _n - .5, 0, _n - 1.001)
	var i := int(fz) * _n + int(fx)
	var u := fx - int(fx)
	return lerpf(lerpf(_h[i], _h[i + 1], u), lerpf(_h[i + _n], _h[i + _n + 1], u), fz - int(fz))

static func normal(x: float, z: float, e := .03) -> Vector3:
	return Vector3(rise(x - e, z) - rise(x + e, z), 2 * e, rise(x, z - e) - rise(x, z + e)).normalized()

## The height at a place in the world, or -INF off this nest.
static func top(nest: Node3D, at: Vector3) -> float:
	var s := nest.scale.x
	var d := (at - nest.position) / s
	if d.x * d.x + d.z * d.z > REACH * REACH: return -INF
	if nest.rotation.y: d = d.rotated(Vector3.UP, -nest.rotation.y)
	return nest.position.y + rise(d.x, d.z) * s

static func build() -> Node3D:
	if _bed == null:
		_make_bed()
		_make_sticks()
		_make_litter()
	var g := Node3D.new()
	for q: Array in [[_bed, _bed_mat], [_sticks, Models._vmat(.9)], [_litter, _litter_mat]]:
		var mi := MeshInstance3D.new()
		mi.mesh = q[0]
		mi.material_override = q[1]
		g.add_child(mi)
	return g

static func _make_bed() -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var around := 120
	var rows: Array[float] = [0.0]
	while rows[-1] < REACH: rows.append(minf(REACH, rows[-1] + (.12 if rows[-1] < 1.2 else .055 if rows[-1] < 2.5 else .10)))
	for r in rows:
		for k in around + 1:
			var a := TAU * k / around
			var x := cos(a) * r
			var z := sin(a) * r
			st.set_uv(Vector2(x, z) / (2 * HALF) + Vector2(.5, .5))
			st.set_normal(normal(x, z))
			st.set_tangent(Plane(1, 0, 0, 1))
			st.add_vertex(Vector3(x, rise(x, z), z))
	for j in rows.size() - 1:
		for k in around:
			var a := j * (around + 1) + k
			var b := a + around + 1
			for i in [a, b, a + 1, a + 1, b, b + 1]: st.add_index(i)
	_bed = st.commit()
	_bed_mat = StandardMaterial3D.new()
	_bed_mat.albedo_texture = load("res://assets/nest/colour.png")
	_bed_mat.normal_enabled = true
	_bed_mat.normal_texture = load("res://assets/nest/normal.png")
	_bed_mat.roughness = .95
	_bed_mat.metallic_specular = .2
	_bed_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC

## Branches laid round the rim, each following the shape beneath it. None lie where the chicks walk.
static func _make_sticks() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 31
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tones: Array[Color] = [Color("#4a3826"), Color("#5e4932"), Color("#38291c"), Color("#77614a")]
	for i in 170:
		var big := i < 46
		var a := rng.randf() * TAU
		var d := CREST + (rng.randf_range(-.16, .34) if big else rng.randf_range(-.34, .55))
		var long := rng.randf_range(.55, 1.15) if big else rng.randf_range(.16, .5)
		var thick := rng.randf_range(.010, .021) if big else rng.randf_range(.004, .009)
		var way := a + PI / 2 + rng.randfn(0, .30 if big else .8)
		var bend := rng.randf_range(-.5, .5)
		var p := Vector2(cos(a), sin(a)) * d - Vector2(cos(way), sin(way)) * long * .5
		var lift := rng.randf_range(.0, .035) if big else rng.randf_range(0, .012)
		var kick := rng.randf_range(.0, .12) if rng.randf() < .4 else 0.0   # some ends stick up
		var col := tones[rng.randi() % 4]
		var pts: Array[Vector3] = []
		var n := 7 if big else 4
		for k in n + 1:
			var u := float(k) / n
			pts.append(Vector3(p.x, rise(p.x, p.y) + thick * .5 + lift * sin(PI * u) + kick * u * u + rng.randf_range(-.4, .4) * thick, p.y))
			p += Vector2(cos(way + bend * (u - .5)), sin(way + bend * (u - .5))) * long / n
			if p.length() < FLOOR + .14: p = p.normalized() * (FLOOR + .14)
		_tube(st, pts, thick, thick * .35, col, 6 if big else 4)
		if big and rng.randf() < .7:   # a broken side shoot
			var k := rng.randi_range(2, n - 2)
			var f := (pts[k + 1] - pts[k]).normalized().rotated(Vector3.UP, rng.randf_range(.5, .9) * (1 if rng.randf() < .5 else -1))
			_tube(st, [pts[k], pts[k] + f * .07 + Vector3.UP * .02, pts[k] + f * .15 + Vector3.UP * .05], thick * .6, thick * .2, col, 4)
	_sticks = st.commit()

static func _tube(st: SurfaceTool, pts: Array, r0: float, r1: float, col: Color, sides: int) -> void:
	var rings: Array = []
	for k in pts.size():
		var f: Vector3 = (pts[mini(k + 1, pts.size() - 1)] - pts[maxi(k - 1, 0)]).normalized()
		var s := f.cross(Vector3.UP).normalized()
		var o := s.cross(f)
		var ring: Array = []
		for q in sides:
			var a := TAU * q / sides
			var n := s * cos(a) + o * sin(a)
			ring.append([pts[k] + n * lerpf(r0, r1, float(k) / (pts.size() - 1)), n])
		rings.append(ring)
	for k in pts.size() - 1:
		for q in sides:
			var w := (q + 1) % sides
			for v: Array in [rings[k][q], rings[k][w], rings[k + 1][q], rings[k][w], rings[k + 1][w], rings[k + 1][q]]:
				st.set_color(col.darkened(.25 * float((q * 7 + k * 3) % 5) / 5))
				st.set_normal(v[1])
				st.add_vertex(v[0])

## Dried fronds draped over the rim, and loose leaves, cut out of one picture.
static func _make_litter() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 34:
		var a := i / 34.0 * TAU * 1.0 + rng.randf_range(-.12, .12)
		var way := a + rng.randfn(0, .75)                          # mostly outward, down the slope
		if i % 4 == 0: way = a + PI / 2 + rng.randfn(0, .3)
		var long := rng.randf_range(.55, 1.0)
		var from := Vector2(cos(a), sin(a)) * (CREST + rng.randf_range(-.18, .16))
		_strip(st, from, way, long, long * rng.randf_range(.20, .27), Rect2(0, 0, 1, .5), 10, rng.randf_range(.012, .035), rng.randf_range(.0, .16), rng.randf_range(-.5, .5), .8 + rng.randf() * .35)
	for i in 420:
		var a := rng.randf() * TAU
		var d := absf(rng.randfn(0, .30)) * (1 if rng.randf() < .55 else -1) + CREST
		if i % 3 == 0: d = FLOOR * sqrt(rng.randf())
		var long := rng.randf_range(.07, .14)
		var k := rng.randi() % 4
		var flat := d < FLOOR + .1
		_strip(st, Vector2(cos(a), sin(a)) * d, rng.randf() * TAU, long, long * .95, Rect2(k * .25, .5, .25, .5), 3, .003, rng.randf_range(0, .008 if flat else .035), 0.0, .75 + rng.randf() * .5)
	_litter = st.commit()
	_litter_mat = StandardMaterial3D.new()
	_litter_mat.albedo_texture = load("res://assets/nest/litter.png")
	_litter_mat.vertex_color_use_as_albedo = true
	_litter_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	_litter_mat.alpha_scissor_threshold = .4
	_litter_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_litter_mat.roughness = .85

## A flat thing lying along the ground: its middle follows the surface, its far end may curl up, its sides droop a little.
static func _strip(st: SurfaceTool, from: Vector2, way: float, long: float, wide: float, uv: Rect2, n: int, off: float, curl: float, bend: float, tone: float) -> void:
	var rows: Array = []
	var p := from
	for k in n + 1:
		var u := float(k) / n
		var w := way + bend * u
		var f := Vector2(cos(w), sin(w))
		var s := Vector2(-f.y, f.x) * wide * .5
		var row: Array = []
		for q in 3:
			var at := p + s * (q - 1)
			row.append([Vector3(at.x, maxf(rise(at.x, at.y), rise(p.x, p.y) - .03) + off + curl * u * u + (.0 if q != 1 else wide * .05), at.y), uv.position + uv.size * Vector2(u, q * .5)])
		rows.append(row)
		p += f * long / n
	for k in n:
		for q in 2:
			var c: Array = [rows[k][q], rows[k][q + 1], rows[k + 1][q], rows[k + 1][q + 1]]
			var nn: Vector3 = (c[1][0] - c[0][0]).cross(c[2][0] - c[0][0]).normalized()
			if nn.y < 0: nn = -nn
			for i in [0, 1, 2, 1, 3, 2]:
				st.set_color(Color(tone, tone, tone))
				st.set_normal(nn)
				st.set_uv(c[i][1])
				st.add_vertex(c[i][0])
