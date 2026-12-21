class_name View
extends Node3D
## Everything you see: the land, the light, the animals and the small stuff that flies.
## It reads the simulation and never changes it, except for the footprints it lists for track_at. Ported from view.js.

const M := WorldGen.M
const T := WorldGen.T
const W := WorldGen.W
const H := WorldGen.H
const SCENT := { food = Color(1, .78, .12), water = Color(.1, .42, 1), hunter = Color(1, .2, .12), kin = Color(.4, 1, .45), big = Color(.75, .75, .68), mate = Color(1, .38, .72) }
const PRINT := { toes = ["trex", "raptor", "trood", "thesc", "pachy"], broad = ["edmonto"], round = ["trike", "ankylo"], paw = ["didel", "mesodma"] }
const BITS := 700
const CH := 24   # vegetation chunk size, in tiles

var sim: Sim
var play_sound: Callable = func(_k: String, _p: float, _v: float) -> void: pass
var reduced := false

var cam: Camera3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var terrain: MeshInstance3D
var moon: DirectionalLight3D
var world: Node3D           # everything rebuilt for each new life
var hgrid := PackedFloat32Array()
var chunks: Array[Node3D] = []
var chunk_c: Array[Vector2] = []
var nest_view: Node3D
var stars: MeshInstance3D
var moon_disc: MeshInstance3D
var rain: MeshInstance3D
var sniff_mi: MeshInstance3D
var sniff_mat: StandardMaterial3D
var bits: MultiMeshInstance3D
var bit_a: Array[Dictionary] = []
var bit_i := 0
var bits_live := false
var rings: Array[MeshInstance3D] = []
var ring_u: Array[Dictionary] = []
var prints: Dictionary = {}   # kind -> MultiMeshInstance3D
var places: Node3D
var mouthful: Node3D
var egg: Egg = null
var lid_k := 0.0               # eyelids: 0 open, 1 shut
var cam_dip := 0.0
var wet_k := 0.0
var held_k := 0.0
var fov := 75.0

func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 75
	cam.near = .05
	cam.far = 700
	add_child(cam)
	cam.current = true
	mouthful = Models.build_prop("meat")
	mouthful.visible = false
	cam.add_child(mouthful)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 8
	sky_mat.sun_curve = .1
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_32   # it only lights rough, flat-shaded things: detail here costs frames and shows nowhere
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_density = .004
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL   # one shadow map: split ones cost a laptop a third of its frame
	sun.directional_shadow_max_distance = 60
	sun.shadow_bias = .04
	sun.shadow_normal_bias = 1.0
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color("#9db4e8")
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)

# ---------------- heights ----------------
func height_at(x: float, y: float) -> float:
	var fx := clampf(x / T - .5, 0, W - 1.001)
	var fy := clampf(y / T - .5, 0, H - 1.001)
	var ix := int(fx)
	var iy := int(fy)
	var ax := fx - ix
	var ay := fy - iy
	var i := iy * W + ix
	return lerpf(lerpf(hgrid[i], hgrid[i + 1], ax), lerpf(hgrid[i + W], hgrid[i + W + 1], ax), ay)

func _compute_heights() -> void:
	var w := sim.w
	var t := w.t
	var dW := PackedInt32Array()
	dW.resize(W * H)
	dW.fill(99)
	var q := PackedInt32Array()
	for i in W * H:
		if t[i] <= WorldGen.SHALLOW or t[i] == WorldGen.SWAMP:
			dW[i] = 0
			q.append(i)
	var k := 0
	while k < q.size():
		var i := q[k]
		k += 1
		var x := i % W
		var y := i / W
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var X := x + d.x
			var Y := y + d.y
			if X < 0 or Y < 0 or X >= W or Y >= H: continue
			var j := Y * W + X
			if dW[j] > dW[i] + 1:
				dW[j] = dW[i] + 1
				if dW[j] < 20: q.append(j)
	var h := PackedFloat32Array()
	h.resize(W * H)
	var nz := WorldGen.Fbm.new(77, 1, 0, W / 5.0, 0, H / 5.0)
	for y in H:
		for x in W:
			var i := y * W + x
			var b := t[i]
			var e := w.elev[i]
			var n := nz.at(x / 5.0, y / 5.0)
			if b == WorldGen.SEA: h[i] = -4
			elif b == WorldGen.DEEP: h[i] = -3.2
			elif b == WorldGen.SHALLOW or b == WorldGen.SWAMP: h[i] = -(.3 + w.depth[i] * 1.4)
			else:
				h[i] = maxf(0, e - .5) * 95 * minf(1, dW[i] / 14.0) + n * 1.8 + .35
				if b == WorldGen.CLIFF: h[i] += 7 + n * 6
				if b == WorldGen.MUD: h[i] = .12 + n * .2
				if b == WorldGen.BEACH: h[i] = .3 + n * .3
	hgrid = h.duplicate()
	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var i := y * W + x
			if h[i] > 0: hgrid[i] = (h[i] * 4 + h[i - 1] + h[i + 1] + h[i - W] + h[i + W]) / 8

# ---------------- textures drawn in code ----------------
static func _stamp(img: Image, x: float, y: float, r: float, c: Color) -> void:
	var S := img.get_width()
	for dy in range(-ceili(r), ceili(r) + 1):
		for dx in range(-ceili(r), ceili(r) + 1):
			if dx * dx + dy * dy > r * r: continue
			var X := int(x) + dx
			var Y := int(y) + dy
			if X < 0 or Y < 0 or X >= S or Y >= S: continue
			img.set_pixel(X, Y, c)

static func _line(img: Image, x0: float, y0: float, x1: float, y1: float, w: float, c: Color) -> void:
	var n := maxi(2, ceili(Vector2(x1 - x0, y1 - y0).length() / maxf(1, w * .4)))
	for i in n + 1:
		_stamp(img, lerpf(x0, x1, float(i) / n), lerpf(y0, y1, float(i) / n), w / 2, c)

static func _ellipse(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color) -> void:
	for y in range(int(cy - ry), int(cy + ry) + 1):
		for x in range(int(cx - rx), int(cx + rx) + 1):
			if pow((x - cx) / rx, 2) + pow((y - cy) / ry, 2) <= 1 and x >= 0 and y >= 0 and x < img.get_width() and y < img.get_height(): img.set_pixel(x, y, c)

func _ground_tex() -> ImageTexture:
	var S := 128
	var img := Image.create(S, S, true, Image.FORMAT_RGB8)
	for y in S:
		for x in S:
			var v := (190 + WorldGen.fhash(x, y, 9) * 65 * (WorldGen.vnoise(x / 8.0, y / 8.0, 4) * .6 + .4)) / 255.0
			img.set_pixel(x, y, Color(v, v, v))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _fern_tex() -> ImageTexture:
	var S := 128
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := Color("#4f7a34")
	for j in range(-3, 4):
		var rot := j * .32
		var to_px := func(px: float, py: float) -> Vector2:   # around the bottom middle, turned by rot
			return Vector2(S / 2.0 + px * cos(rot) - py * sin(rot), S + px * sin(rot) + py * cos(rot))
		var prev: Vector2 = to_px.call(0, 0)
		for k in range(1, 13):   # the stem, a quadratic curve
			var tt := k / 12.0
			var bx := 2 * (1 - tt) * tt * j * 4 + tt * tt * j * 10
			var by := 2 * (1 - tt) * tt * (-S * .5) + tt * tt * (-S * .95)
			var cur: Vector2 = to_px.call(bx, by)
			_line(img, prev.x, prev.y, cur.x, cur.y, 3, c)
			prev = cur
		var tt2 := .15
		while tt2 < .95:
			var y := -S * tt2
			var x := j * 10 * tt2 * tt2
			var a: Vector2 = to_px.call(x, y)
			var l: Vector2 = to_px.call(x - 13 * (1 - tt2), y - 6)
			var r: Vector2 = to_px.call(x + 13 * (1 - tt2), y - 6)
			_line(img, a.x, a.y, l.x, l.y, 2.2, c)
			_line(img, a.x, a.y, r.x, r.y, 2.2, c)
			tt2 += .08
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)

func _print_tex(kind: String) -> ImageTexture:
	var S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var c := Color.WHITE   # toes point to the top of the image
	match kind:
		"toes":
			_line(img, 32, 46, 32, 8, 9, c); _line(img, 31, 46, 12, 20, 8, c); _line(img, 33, 46, 52, 20, 8, c); _line(img, 32, 46, 32, 56, 9, c)
		"broad":
			_line(img, 32, 38, 32, 16, 18, c); _line(img, 30, 42, 14, 26, 16, c); _line(img, 34, 42, 50, 26, 16, c); _line(img, 32, 44, 32, 50, 22, c)
		"round":
			_ellipse(img, 32, 40, 20, 18, c)
			for x: int in [14, 26, 38, 50]: _ellipse(img, x, 16 + absi(x - 32) * .3, 5, 7, c)
		"paw":
			_ellipse(img, 32, 42, 13, 11, c)
			for x: int in [12, 24, 40, 52]: _ellipse(img, x, 20 + absi(x - 32) * .4, 5, 8, c)
	return ImageTexture.create_from_image(img)

func _dot_tex() -> ImageTexture:
	var S := 32
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := 1.0 if d < .35 else clampf(lerpf(.85, 0, (d - .35) / .65), 0, 1)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

# ---------------- building a world ----------------
func build_scene() -> void:
	if world: world.queue_free()
	for e in sim.ents: e.view = null
	chunks.clear()
	chunk_c.clear()
	egg = null
	world = Node3D.new()
	add_child(world)
	_compute_heights()
	_build_sky_bits()
	_build_terrain()
	_build_vegetation()
	var n := sim.nest_pos()
	nest_view = Models.build_nest()
	nest_view.position = Vector3(n.x * M, height_at(n.x, n.y), n.y * M)
	world.add_child(nest_view)
	_build_sniff()
	_build_rain()
	_build_bits()
	_build_prints()
	places = Node3D.new()
	world.add_child(places)
	build_places()

func _points(pts: PackedVector3Array, cols: PackedColorArray = PackedColorArray()) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pts
	if cols.size(): arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arr)
	return m

func _unshaded(c: Color, size: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.disable_fog = true
	if size > 0:
		m.use_point_size = true
		m.point_size = size
	return m

func _build_sky_bits() -> void:
	var sp := PackedVector3Array()
	for i in 900:
		var a := randf() * TAU
		var z := randf()
		var r := sqrt(1 - z * z)
		sp.append(Vector3(cos(a) * r * 550, z * 550, sin(a) * r * 550))
	stars = MeshInstance3D.new()
	stars.mesh = _points(sp)
	stars.material_override = _unshaded(Color(1, 1, 1, 1), 2)
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars.extra_cull_margin = 16384
	world.add_child(stars)
	moon_disc = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(32, 32)
	moon_disc.mesh = q
	var mm := _unshaded(Color("#e8eef8"))
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	moon_disc.material_override = mm
	moon_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(moon_disc)

func _build_terrain() -> void:
	var w := sim.w
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var uv := PackedVector2Array()
	pos.resize(W * H)
	nor.resize(W * H)
	col.resize(W * H)
	uv.resize(W * H)
	var nc := WorldGen.Fbm.new(5, 1, 0, W / 3.0, 0, H / 3.0)
	for y in H:
		for x in W:
			var i := y * W + x
			pos[i] = Vector3((x + .5) * T * M, hgrid[i], (y + .5) * T * M)
			var hl := hgrid[i - 1] if x > 0 else hgrid[i]
			var hr := hgrid[i + 1] if x < W - 1 else hgrid[i]
			var hu := hgrid[i - W] if y > 0 else hgrid[i]
			var hd := hgrid[i + W] if y < H - 1 else hgrid[i]
			nor[i] = Vector3(hl - hr, 2 * T * M, hu - hd).normalized()
			var b := w.t[i]
			var c: Array = WorldGen.BIOME[b].c
			var n := .9 + nc.at(x / 3.0, y / 3.0) * .2
			var slope := absf(hgrid[i] - hgrid[i + 1]) + absf(hgrid[i] - hgrid[i + W]) if x < W - 1 and y < H - 1 else 0.0
			var r: float = c[0]
			var g: float = c[1]
			var bl: float = c[2]
			if b == WorldGen.SHALLOW or b == WorldGen.SWAMP or b == WorldGen.DEEP or b == WorldGen.SEA:
				r = 92; g = 82; bl = 60
			if slope > 1.6 and b != WorldGen.CLIFF:
				r = lerpf(r, 120, .5); g = lerpf(g, 108, .5); bl = lerpf(bl, 92, .5)
			col[i] = Color(r / 255 * n, g / 255 * n, bl / 255 * n)
			uv[i] = Vector2(x, y)
	var idx := PackedInt32Array()
	idx.resize((W - 1) * (H - 1) * 6)
	var k := 0
	for y in H - 1:
		for x in W - 1:
			var a := y * W + x
			idx[k] = a; idx[k + 1] = a + 1; idx[k + 2] = a + W
			idx[k + 3] = a + 1; idx[k + 4] = a + W + 1; idx[k + 5] = a + W
			k += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var tm := ArrayMesh.new()
	tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.albedo_texture = _ground_tex()
	mat.roughness = 1.0
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	terrain = MeshInstance3D.new()
	terrain.mesh = tm
	terrain.material_override = mat
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	world.add_child(terrain)
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(W * T * M * 1.4, H * T * M * 1.4)
	water.mesh = pm
	var wm := StandardMaterial3D.new()
	wm.albedo_color = Color(Color("#3a6a6c"), .78)
	wm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wm.roughness = .12
	wm.metallic = .2
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = Vector3(W * T * M / 2, 0, H * T * M / 2)
	world.add_child(water)

## one mesh from several primitives, each placed and coloured, flat shaded
static func _merged(parts: Array) -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var c := PackedColorArray()
	for pt: Array in parts:
		var arrays: Array = (pt[0] as PrimitiveMesh).get_mesh_arrays()
		var xf: Transform3D = pt[1]
		var col := Color(pt[2])
		var sv: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
		var si: PackedInt32Array = arrays[Mesh.ARRAY_INDEX]
		for i in range(0, si.size(), 3):
			var a := xf * sv[si[i]]
			var b := xf * sv[si[i + 1]]
			var d := xf * sv[si[i + 2]]
			var fn := (d - a).cross(b - a)
			if fn.length_squared() < 1e-14: continue
			fn = fn.normalized()
			v.append_array([a, b, d])
			n.append_array([fn, fn, fn])
			c.append_array([col, col, col])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = c
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

static func _cyl(top: float, bot: float, h: float, seg: int) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.top_radius = top; m.bottom_radius = bot; m.height = h; m.radial_segments = seg; m.rings = 1
	return m

static func _ball(seg: int, rings: int) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = 1; m.height = 2; m.radial_segments = seg; m.rings = rings
	return m

## Trees, ferns, rocks and reeds, one MultiMesh per kind per 24 x 24 tile chunk so far chunks can be hidden.
func _build_vegetation() -> void:
	var w := sim.w
	var seed := sim.seed
	var up := func(y: float) -> Transform3D: return Transform3D(Basis.IDENTITY, Vector3(0, y, 0))
	var geos := {
		tree = _merged([[_cyl(.06, .1, 1, 6), up.call(.5), "#4a3424"], [_cyl(0, .24, .55, 8), up.call(.5), "#2e4a2a"], [_cyl(0, .18, .42, 8), up.call(.72), "#355a30"], [_cyl(0, .11, .3, 8), up.call(.9), "#3d6636"]]),
		snag = _merged([[_cyl(.04, .09, 1, 5), up.call(.5), "#2a221c"]]),
		rock = _merged([[_ball(5, 3), Transform3D.IDENTITY, "#7a7064"]]),
		shrub = _merged([[_ball(6, 4), Transform3D.IDENTITY, "#5e6a36"]]),
		reed = _merged([[_cyl(0, .04, 1, 3), up.call(.5), "#7c8650"]]),
	}
	# a fern: two crossed upright quads
	var fv := PackedVector3Array()
	var fuv := PackedVector2Array()
	for rot: float in [0.0, PI / 2]:
		var bx := Basis(Vector3.UP, rot)
		var q := [Vector3(-.5, 0, 0), Vector3(.5, 0, 0), Vector3(.5, 1, 0), Vector3(-.5, 1, 0)]
		var quv := [Vector2(0, 1), Vector2(1, 1), Vector2(1, 0), Vector2(0, 0)]
		for k: int in [0, 2, 1, 0, 3, 2]:
			fv.append(bx * q[k])
			fuv.append(quv[k])
	var farr := []
	farr.resize(Mesh.ARRAY_MAX)
	farr[Mesh.ARRAY_VERTEX] = fv
	farr[Mesh.ARRAY_TEX_UV] = fuv
	var fn := PackedVector3Array()
	for i in fv.size(): fn.append(Vector3.UP)
	farr[Mesh.ARRAY_NORMAL] = fn
	var fern := ArrayMesh.new()
	fern.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, farr)
	geos.fern = fern
	var vmat := StandardMaterial3D.new()
	vmat.vertex_color_use_as_albedo = true
	vmat.vertex_color_is_srgb = true
	vmat.roughness = .95
	var fmat := StandardMaterial3D.new()
	fmat.albedo_texture = _fern_tex()
	fmat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	fmat.alpha_scissor_threshold = .5
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	fmat.vertex_color_use_as_albedo = true
	fmat.roughness = .95
	var nest: Vector2i = w.L.nest
	for cy in range(0, H, CH):
		for cx in range(0, W, CH):
			var L := { tree = [], fern = [], rock = [], shrub = [], reed = [], snag = [] }
			for ty in range(cy, mini(H, cy + CH)):
				for tx in range(cx, mini(W, cx + CH)):
					var b := w.t[ty * W + tx]
					var at_nest := absi(tx - nest.x) <= 1 and absi(ty - nest.y) <= 1
					for s in 3:
						var h := WorldGen.fhash(tx * 3 + s, ty, seed)
						var type := ""
						var sxz := 0.0
						var sy := 0.0
						if at_nest:
							if s == 0 and b == WorldGen.FERN and h < .3: type = "fern"; sxz = .8; sy = .6
						elif b == WorldGen.FOREST:
							if s == 0 and h < .55: type = "tree"; sxz = 14 + h * 26; sy = sxz
							elif h < .45: type = "fern"; sxz = 1 + h * 1.6; sy = .9 + h * 1.4
						elif b == WorldGen.FERN:
							if h < .8: L.fern.append([tx, ty, s, .9 + h * 1.2, .7 + h * 1.3])
							if s == 0 and h < .04: type = "tree"; sxz = 16; sy = 16
						elif b == WorldGen.SWAMP:
							if s == 0 and h < .15: type = "snag"; sxz = 8 + h * 30; sy = sxz
							elif h < .35: type = "reed"; sxz = 1.5; sy = 1.4 + h * 2
						elif b == WorldGen.MUD and h < .2: type = "reed"; sxz = 1.5; sy = 1 + h * 3
						elif b == WorldGen.FLATS:
							if s == 0 and h < .08: type = "shrub"; sxz = .6 + h * 6; sy = .5 + h * 4
							elif s == 1 and h < .05: type = "rock"; sxz = .3 + h * 8; sy = .3 + h * 6
						elif b == WorldGen.UPLAND and s == 0 and h < .12: type = "rock"; sxz = .5 + h * 14; sy = .4 + h * 8
						elif b == WorldGen.CLIFF and s == 0 and h < .6: type = "rock"; sxz = 2 + h * 5; sy = 2 + h * 6
						elif b == WorldGen.BURNED and s == 0 and h < .3: type = "snag"; sxz = 6 + h * 20; sy = sxz
						if type != "": (L[type] as Array).append([tx, ty, s, sxz, sy])
			var group := Node3D.new()
			for type: String in L:
				var list: Array = L[type]
				if list.is_empty(): continue
				var mm := MultiMesh.new()
				mm.transform_format = MultiMesh.TRANSFORM_3D
				mm.use_colors = true
				mm.mesh = geos[type]
				mm.instance_count = list.size()
				for n in list.size():
					var it: Array = list[n]
					var tx: int = it[0]
					var ty: int = it[1]
					var s: int = it[2]
					var sxz: float = it[3]
					var sy: float = it[4]
					var x := (tx + WorldGen.fhash(tx, ty * 3 + s, 11)) * T   # the same spot sim.trunks() uses for trunks
					var y := (ty + WorldGen.fhash(tx * 7 + s, ty, 13)) * T
					var r := WorldGen.fhash(tx, ty, s + 31)
					var wide := sxz * .7 if type == "tree" or type == "snag" else sxz
					var bs := Basis(Vector3.UP, r * TAU).scaled(Vector3(wide, sy, wide))
					mm.set_instance_transform(n, Transform3D(bs, Vector3(x * M, height_at(x, y) - (sy * .3 if type == "rock" else 0.0), y * M)))
					var cc := Color(.8 + r * .4, .85 + r * .3, .7 + r * .3) if type == "fern" else Color(.82 + r * .3, .82 + r * .3, .82 + r * .3)
					mm.set_instance_color(n, cc)
				var mi := MultiMeshInstance3D.new()
				mi.multimesh = mm
				mi.material_override = fmat if type == "fern" else vmat
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if type in ["tree", "rock", "snag"] else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				group.add_child(mi)
			world.add_child(group)
			chunks.append(group)
			chunk_c.append(Vector2((cx + CH / 2.0) * T * M, (cy + CH / 2.0) * T * M))

func _build_sniff() -> void:
	sniff_mi = MeshInstance3D.new()
	sniff_mat = _unshaded(Color(1, 1, 1, 0), 7)
	sniff_mat.vertex_color_use_as_albedo = true
	sniff_mat.albedo_texture = _dot_tex()
	sniff_mat.no_depth_test = false
	sniff_mi.material_override = sniff_mat
	sniff_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sniff_mi.extra_cull_margin = 16384
	world.add_child(sniff_mi)

func _build_rain() -> void:
	var rp := PackedVector3Array()
	for i in 3000: rp.append(Vector3((randf() - .5) * 60, randf() * 30, (randf() - .5) * 60))
	rain = MeshInstance3D.new()
	rain.mesh = _points(rp)
	rain.material_override = _unshaded(Color(Color("#bfd0dd"), .6), 2)
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.extra_cull_margin = 16384
	rain.visible = false
	world.add_child(rain)

# ---------------- bits: small lit fragments for dust, blood, water, leaves and eggshell; and rings on water ----------------
func _build_bits() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Models.geo("tetra")
	mm.instance_count = BITS
	bit_a.clear()
	var hide := Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * 1e-4), Vector3(0, -999, 0))
	for i in BITS:
		bit_a.append({ life = 0.0 })
		mm.set_instance_transform(i, hide)
		mm.set_instance_color(i, Color.WHITE)
	bits = MultiMeshInstance3D.new()
	bits.multimesh = mm
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	bits.material_override = m
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bits.extra_cull_margin = 16384
	world.add_child(bits)
	rings.clear()
	ring_u.clear()
	var ring_mesh := _annulus(.82, 1.0, 24)
	for i in 8:
		var r := MeshInstance3D.new()
		r.mesh = ring_mesh
		r.material_override = _unshaded(Color(Color("#d8ecee"), 0))
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.visible = false
		world.add_child(r)
		rings.append(r)
		ring_u.append({ t = 9.0, r = 1.0 })

static func _annulus(r0: float, r1: float, seg: int) -> ArrayMesh:
	var v := PackedVector3Array()
	for i in seg:
		var a := float(i) / seg * TAU
		var b := float(i + 1) / seg * TAU
		var p0 := Vector3(cos(a) * r0, 0, sin(a) * r0)
		var p1 := Vector3(cos(a) * r1, 0, sin(a) * r1)
		var q0 := Vector3(cos(b) * r0, 0, sin(b) * r0)
		var q1 := Vector3(cos(b) * r1, 0, sin(b) * r1)
		v.append_array([p0, p1, q1, p0, q1, q0])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m

func burst_m(at: Vector3, o: Dictionary) -> void:
	if not bits: return
	var n: int = o.get("n", 10)
	if reduced: n = ceili(n / 2.0)
	var spread: float = o.get("spread", 1.0)
	var upv: float = o.get("up", 1.0)
	var size: float = o.get("size", .06)
	var grav: float = o.get("grav", 7.0)
	var col := Color(String(o.get("color", "#8a7a5a")))
	var floor_y := height_at(at.x / M, at.z / M)
	for i in n:
		var a := randf() * TAU
		var v := spread * (.3 + randf() * .9)
		var life := 1.1 if grav > 1 else 1.8
		bit_a[bit_i] = { p = Vector3(at.x + cos(a) * .1 * spread, at.y, at.z + sin(a) * .1 * spread), v = Vector3(cos(a) * v, upv * (.4 + randf()), sin(a) * v), s = size * (.5 + randf()), g = grav, r = randf() * 6, life = life, max = life, floor = floor_y }
		var k := .8 + randf() * .4
		bits.multimesh.set_instance_color(bit_i, Color(col.r * k, col.g * k, col.b * k))
		bit_i = (bit_i + 1) % BITS

func burst(x: float, y: float, h: float, o: Dictionary) -> void:
	burst_m(Vector3(x * M, maxf(height_at(x, y), 0.0 if sim.in_water(x, y) else -99.0) + h, y * M), o)

func ripple(x: float, y: float, r: float) -> void:
	var best := 0
	for i in ring_u.size():
		if ring_u[i].t > ring_u[best].t: best = i
	ring_u[best] = { t = 0.0, r = r }
	rings[best].position = Vector3(x * M, maxf(0, height_at(x, y)) + .04, y * M)

func step_bits(dt: float) -> void:
	if not bits: return
	var live := false
	var mm := bits.multimesh
	var cp := cam.global_position
	for i in BITS:
		var b: Dictionary = bit_a[i]
		if b.life <= 0: continue
		live = true
		b.life -= dt
		b.v.y -= b.g * dt
		b.p += b.v * dt
		if b.p.y < b.floor + .01:
			b.p.y = b.floor + .01
			b.v.x *= .8
			b.v.z *= .8
			b.v.y = 0
		# a leaf right in front of a hatchling's eye would fill the screen, so fragments shrink close to the camera
		var s: float = 0.0 if b.life <= 0 else b.s * minf(1, b.life / b.max * 2.5) * minf(1, .04 + cp.distance_to(b.p) * .3)
		var bs := Basis.from_euler(Vector3(b.r + b.life * 5, b.r, b.life * 4)).scaled(Vector3.ONE * maxf(s, 1e-4))
		mm.set_instance_transform(i, Transform3D(bs, b.p if s > 0 else Vector3(0, -999, 0)))
	bits_live = live
	for i in rings.size():
		var u := ring_u[i]
		var q := rings[i]
		if u.t > 1.6:
			q.visible = false
			continue
		u.t += dt
		q.visible = true
		q.scale = Vector3.ONE * u.r * (.2 + u.t * .9)
		(q.material_override as StandardMaterial3D).albedo_color.a = maxf(0, .6 * (1 - u.t / 1.6))

# ---------------- footprints: one flat print each, drawn only while you sniff ----------------
func _print_of(sp: String) -> String:
	for k: String in PRINT:
		if sp in PRINT[k]: return k
	return "toes"

func _build_prints() -> void:
	prints.clear()
	# a flat quad with the top of the image pointing +X
	var v := PackedVector3Array([Vector3(.5, 0, -.5), Vector3(.5, 0, .5), Vector3(-.5, 0, .5), Vector3(.5, 0, -.5), Vector3(-.5, 0, .5), Vector3(-.5, 0, -.5)])
	var uv := PackedVector2Array([Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_TEX_UV] = uv
	var quad := ArrayMesh.new()
	quad.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	for k: String in PRINT:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = quad
		mm.instance_count = 1200
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var m := _unshaded(Color(1, 1, 1, 0))
		m.albedo_texture = _print_tex(k)
		m.vertex_color_use_as_albedo = true
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		m.render_priority = 2
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.extra_cull_margin = 16384
		mi.visible = false
		world.add_child(mi)
		prints[k] = mi

func show_prints() -> void:
	var R := 300.0
	var p := sim.p
	var all: Array = []
	sim.print_at.clear()
	for k: String in prints: (prints[k] as MultiMeshInstance3D).multimesh.visible_instance_count = 0
	var counts := {}
	for e in sim.ents:
		if e.dead or e.hidden or e.steps.is_empty() or Sim.dist(e, p) > 2600: continue
		for i in e.steps.size():
			var s := e.steps[i]
			var d := Vector2(s.x - p.x, s.y - p.y).length()
			if d < R: all.append([d, e, i])
	all.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for it: Array in all:
		var e: Ent = it[1]
		var i: int = it[2]
		var kind := _print_of(e.sp)
		var mi: MultiMeshInstance3D = prints[kind]
		var c_: int = counts.get(kind, 0)
		if c_ >= 1200: continue
		var s := e.steps[i]
		var nx: float = e.steps[i + 1].x if i + 1 < e.steps.size() else e.x
		var ny: float = e.steps[i + 1].y if i + 1 < e.steps.size() else e.y
		var a := atan2(ny - s.y, nx - s.x)
		var L: float = e.S.sz * e.scale
		var side := (1.0 if i % 2 else -1.0) * L * .05
		var x := s.x - sin(a) * side
		var y := s.y + cos(a) * side
		if sim.in_water(x, y): continue
		var h := height_at(x, y)
		var upv := Vector3(height_at(x - 2, y) - height_at(x + 2, y), 4 * M, height_at(x, y - 2) - height_at(x, y + 2)).normalized()
		var z := maxf(.13, L * M * .085)
		var bs := Basis(Quaternion(Vector3.UP, upv)) * Basis(Vector3.UP, -a).scaled(Vector3(z, 1, z))
		mi.multimesh.set_instance_transform(c_, Transform3D(bs, Vector3(x * M, h + .035, y * M)))
		var col: Color = SCENT[sim.scent_of(e)]
		var f := .35 + .65 * pow(float(i) / e.steps.size(), 1.5)
		mi.multimesh.set_instance_color(c_, Color(col.r * f, col.g * f, col.b * f))
		counts[kind] = c_ + 1
		mi.multimesh.visible_instance_count = c_ + 1
		sim.print_at.append({ x = x, y = y, e = e, t = s.z })

# ---------------- scent: coloured motes that hang where an animal has been ----------------
func show_scent(found: Array, way: Variant) -> void:
	var p := sim.p
	var pos := PackedVector3Array()
	var col := PackedColorArray()
	var MAX := 6000
	var tall := .3 + sim.p_scale() * 2.2
	var put := func(x: float, y: float, c: Color, h: float, k: float, spread: float) -> void:
		if pos.size() >= MAX: return
		var q := 3 * spread
		var X := x + (randf() - .5) * q
		var Y := y + (randf() - .5) * q
		pos.append(Vector3(X * M, maxf(height_at(X, Y), 0) + h, Y * M))
		col.append(Color(c.r * k, c.g * k, c.b * k))
	if way != null and (way as Array).size() > 1:
		var pts: Array[Vector2] = [Vector2(p.x, p.y)]
		for i in mini(46, (way as Array).size()): pts.append(way[i])
		for i in range(1, pts.size()):
			for k in (44 if i < 14 else 16):
				var tt := .3 + randf() * .7 if i == 1 else randf()
				put.call(lerpf(pts[i - 1].x, pts[i].x, tt), lerpf(pts[i - 1].y, pts[i].y, tt), SCENT.water, .1 + randf() * tall, 1 - i / 60.0, 1.2)
	for f: Array in found:
		var e: Ent = f[0]
		var d: float = f[1]
		var c: Color = SCENT[f[2]]
		var far: bool = e.sp == "carcass" or f[2] == "mate"
		var pts: Array[Vector2] = []
		for i in range(maxi(0, e.steps.size() - 34), e.steps.size()): pts.append(Vector2(e.steps[i].x, e.steps[i].y))
		pts.append(Vector2(e.x, e.y))
		var L := pts.size()
		for i in range(1, L):
			for k in 4:
				var tt := randf()
				put.call(lerpf(pts[i - 1].x, pts[i].x, tt), lerpf(pts[i - 1].y, pts[i].y, tt), c, .08 + randf() * tall * .7, .25 + .7 * i / L, 1.0)
		for k in (46 if far else 10): put.call(e.x + (randf() - .5) * 10, e.y + (randf() - .5) * 10, c, randf() * (5.0 if far else 1.5), 1.0, 1.0)
		if far and d > 40:   # a ribbon on the wind
			for k in 110:
				var tt := randf() * minf(1, 280 / d)
				var o := .04 * minf(1, 100 / d)
				put.call(lerpf(p.x, e.x, o + tt), lerpf(p.y, e.y, o + tt), c, .1 + randf() * tall, .85 - tt * .4, 1.4)
	if p.cond.has("bleeding"):
		var tr := sim.trail
		for i in range(1, tr.size()):
			for k in 4: put.call(lerpf(tr[i - 1].x, tr[i].x, k / 4.0), lerpf(tr[i - 1].y, tr[i].y, k / 4.0), Color(.8, .05, .05), .05, .8, 1.0)
	sniff_mi.mesh = _points(pos, col) if pos.size() else null
	show_prints()

# ---------------- places: your own nest, things to sniff, ground to mark ----------------
func _dirt(r: float) -> Node3D:
	var g := Node3D.new()
	var d := MeshInstance3D.new()
	d.mesh = Models.disc(r, 22)
	d.material_override = Models.mat("#5a4530", { roughness = 1.0 })
	d.position.y = .06
	g.add_child(d)
	for i in 16:
		var a := i / 16.0 * TAU
		var c := Models.part(Models.geo("rock"), Models.mat("#4a3826"), r * .13, r * .13, r * .13, cos(a) * r, .08, sin(a) * r, g)
		c.rotation = Vector3(i, i * 2, 0)
	return g

func build_places() -> void:
	if not places: return
	for c in places.get_children(): c.queue_free()
	var F := sim.F
	var put := func(m: Node3D, x: float, y: float, upv: float) -> Node3D:
		m.position = Vector3(x * M, height_at(x, y) + upv, y * M)
		places.add_child(m)
		return m
	if sim.stage() == 0:
		for s in sim.spots:
			var m: Node3D = put.call(Models.build_prop(String(s.kind)), s.x, s.y, 0.0)
			m.rotation.y = s.x
	if F.get("scrape") != null:
		var sc: Dictionary = F.scrape
		put.call(_dirt(1.1 + sc.n * .5), sc.x, sc.y, 0.0)
	if F.get("home") != null:
		var hm: Variant = F.home
		var m: Node3D = put.call(Models.build_nest(), hm.x, hm.y, 0.0)
		m.scale = Vector3.ONE * 2.1
		var eggs: Array[Node3D] = m.get_meta("eggs")
		for i in eggs.size(): eggs[i].visible = i < int(F.get("clutch", 0))
	if sim.stage() == 3:
		for s in sim.marks:
			var m: Node3D = put.call(Models.build_prop("stump"), s.x, s.y, 0.0)
			if s.get("done", false):
				var d := _dirt(2.4)
				d.position.y = -.02
				m.add_child(d)
				for i in 3: Models.part(Models.geo("box"), Models.mat("#2c1f14"), .9, .04, .1, 1.4, .1, -.35 + i * .35, m)

# ---------------- animals: built when they come within view distance, dropped when they leave ----------------
func view_for(e: Ent) -> Node3D:
	if e.view: return e.view
	if e.sp == "carcass":
		if e.of.has("col") and e.meat > e.max_meat * .45:   # still whole: the animal itself, on its side, torn open
			var S: Dictionary = Species.ALL[e.of.sp]
			var col: String = e.of.col if e.of.col != "" else S.col
			e.view = Models.build_animal(S.shape, S.sz * M, { col = col, pat = S.pat, milky = e.of.get("milky", false) })
			Models.pose_rig(e.view.get_meta("rig"), 0, 0, 0, _p9(0, 0, 0, -.1, 0, -.2, .4, 0, 0))
			var L: float = S.sz * M
			var u := Models.u_of(e.view)
			if u.has("body") and not u.fish:
				Models.part(Models.geo("sphere"), Models.mat("#6a2a22"), L * .07, L * .045, L * .03, L * .03, -L * .01, -float(u.get("bw", L * .08)) * .85, u.body)
			e.view.scale = Vector3.ONE * float(e.of.get("scale", 1.0))
			e.view.set_meta("whole", true)
		else:
			e.view = Models.build_carcass(e.max_meat)
	else:
		var S := e.S
		var col: String = e.col if e.col != "" else S.col
		e.view = Models.build_animal(S.shape, S.sz * M, { col = col, pat = S.pat, milky = e.milky })
		if e.tag == "mother":
			var u := Models.u_of(e.view)
			var pr := Models.build_prey(S.sz * M * .12)
			pr.position = Vector3(u.hl * .9, -u.hl * .25, 0)
			pr.visible = false
			(u.jaw as Node3D).add_child(pr)
			(e.view.get_meta("rig") as Models.Rig).prey = pr
	e.rig = e.view.get_meta("rig", null)
	world.add_child(e.view)
	return e.view

func drop_view(e: Ent) -> void:
	if e.view:
		e.view.queue_free()
		e.view = null
		e.rig = null

const WIND := {   # the warning: learn these and you can get out of the way
	bite = { neck = .35, pitch = .14, mouth = .9 }, tail = { tail = .55, pitch = -.06, neckY = .5 }, club = { tail = .6, y = -.12 }, charge = { pitch = -.16, neck = -.42, nod = .12, y = -.1 }, gore = { pitch = -.2, neck = -.5, y = -.08 },
	stamp = { pitch = .42, neck = .2, mouth = .6, lift = .7 }, butt = { pitch = -.1, neck = -.5 }, leap = { y = -.4, neck = .2, mouth = .8 }, slash = { pitch = .22, neck = .2, mouth = .7 }, snap = { neck = .12, mouth = 1.0 }, kick = { pitch = -.25 },
}
const HIT := { bite = { neck = -.45, pitch = -.12 }, tail = { tail = -.6 }, club = { tail = -.7 }, charge = { pitch = -.1, neck = -.5, nod = .2 }, gore = { pitch = .16, neck = .5 }, stamp = { pitch = -.12, neck = -.1 }, butt = { pitch = -.15, neck = -.7 }, leap = { pitch = .3, lift = .9, mouth = 1.0 }, slash = { pitch = -.1, lift = .9 }, snap = { mouth = 0.0 }, kick = { pitch = -.4 } }

const REST9 := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
var _wind_p: Dictionary = {}
var _hit_p: Dictionary = {}
var _rest9 := PackedFloat32Array(REST9)
var frame_n := 0

## a pose by position: hips down, nose up, roll, neck, neck sideways, nod, mouth, tail, lift
static func _p9(y: float, pitch: float, roll: float, neck: float, neck_y: float, nod: float, mouth: float, tail: float, lift: float) -> PackedFloat32Array:
	return PackedFloat32Array([y, pitch, roll, neck, neck_y, nod, mouth, tail, lift])

## body language: what an animal is about to do shows before it does it
func auto_pose(e: Ent, r: Models.Rig, t: float, dt: float) -> PackedFloat32Array:
	if _wind_p.is_empty():
		for k: String in WIND: _wind_p[k] = Models.pose_of(WIND[k])
		for k: String in HIT: _hit_p[k] = Models.pose_of(HIT[k])
	var o := e.ap
	if o.size() != 9: o = _rest9.duplicate()
	var S := e.S
	var g := _rest9
	var rate := 7.0
	var tm := sim.time
	var id := float(e.id)
	if e.mv != null:
		var mv: Dictionary = e.mv
		var k: String = mv.m.k
		if mv.ph == 0:
			g = _wind_p.get(k, _rest9); rate = 9
		elif mv.ph == 1:
			g = _hit_p.get(k, _rest9); rate = 24
		else:
			g = _p9(-.1, 0, 0, -.15, 0, 0, .3, 0, 0); rate = 6
	elif e.nip != null:
		g = _p9(-.35, 0, sin(t * 22 + id) * .08, .1, 0, 0, .3, 0, 0) if e.nip.t < .5 else _p9(0, .15, 0, 0, 0, 0, .8, 0, 0)
		rate = 12
	elif e.stun > tm:
		g = _p9(-.3, 0, .35, -.3, 0, 0, .5, 0, 0); rate = 14
	elif e.hurt_t > tm - .22:
		g = _p9(0, 0, .12, -.2, 0, 0, .7, 0, 0); rate = 18
	elif not e.moving and (e.state == "eat" or e.job == "eat"):
		g = Models.reach_cached(r, .3 / e.scale).duplicate()
		g[Models.PMOUTH] = maxf(0, sin(t * 7 + id)) * .6
		g[Models.PNECKY] = sin(t * 3 + id) * .25
	elif e.state == "confront":
		g = _p9(-.12, .04, 0, -.1 + sin(t * 1.6 + id) * .06, 0, 0, .35 + maxf(0, sin(t * 2.3 + id)) * .4, 0, 0)
	elif e.state == "fight":
		g = _p9(-.08, 0, 0, -.15, 0, 0, .45, 0, 0)
	elif e.mood > 1:
		if S.diet == "plants": g = _p9(0, 0, 0, -.2 + sin(t * 5 + id) * .18, sin(t * 3.1 + id) * .35, 0, 0, sin(t * 4 + id) * .5 if e.sp == "ankylo" or e.sp == "edmonto" else 0.0, maxf(0, sin(t * 3.4 + id)) * .5)
		else: g = _p9(-.1, 0, 0, sin(t * 1.7 + id) * .1, 0, 0, .5 + sin(t * 3 + id) * .3, 0, 0)
	elif e.head_t > tm or e.mood > 0:
		var to_me := clampf(Sim.wrap_angle(e.dir - atan2(sim.p.y - e.y, sim.p.x - e.x)), -1, 1)
		g = _p9(0, .05, 0, .28, to_me if e.head_t > tm else to_me * .6, 0, 0, 0, 0)
	elif not e.moving and e.act != "":
		match e.act:
			"rest": g = _p9(-.42, .06, 0, -.32, 0, 0, maxf(0, sin(t * .6 + id)) * .08, 0, 0)
			"watch": g = _p9(0, -.02, 0, .3, sin(t * .45 + id) * .7, 0, 0, 0, 0)
			_:
				g = Models.reach_cached(r, .3 / e.scale).duplicate()
				if e.act == "dig":
					g[Models.PNECKY] = sin(t * 9 + id) * .3
					g[Models.PMOUTH] = .2
				elif e.act == "drink": g[Models.PMOUTH] = maxf(0, sin(t * 5 + id)) * .4
				else: g[Models.PNECKY] = sin(t * 2.2 + id) * .4
		rate = 2.5 if e.act == "rest" else 5.0
	elif e.creep or e.state == "stalk":
		g = _p9(-.22, 0, 0, -.25, 0, 0, 0, 0, 0)
	elif not e.moving and S.diet == "plants" and S.sz > 6 and sin(t * .23 + e.id * 2.1) > -.1 and not (e.alert_t > tm):
		g = Models.reach_cached(r, .3 / e.scale)
	var hurt := e.hp < e.max_hp * .45 and e.mv == null
	var k2 := minf(1, dt * rate)
	for q in 9:
		var target := g[q] - (.08 if hurt and (q == Models.PY or q == Models.PNECK) else 0.0)
		o[q] += (target - o[q]) * k2
	e.ap = o
	return o

func draw_ent(e: Ent, t: float, dt: float) -> void:
	if e.dead:
		drop_view(e)
		return
	var d := Sim.dist(e, sim.p)
	var vd: float = e.S.get("view", 900.0) if not e.S.is_empty() else 900.0
	if d > vd:
		drop_view(e)
		return
	if e.sp == "carcass":
		if e.view and e.view.get_meta("whole", false) and e.meat <= e.max_meat * .45: drop_view(e)
		var v := view_for(e)
		var y := height_at(e.x, e.y)
		v.position = Vector3(e.x * M, maxf(y, -.3) if sim.in_water(e.x, e.y) else y, e.y * M)
		v.rotation.y = -e.dir
		if v.get_meta("whole", false):
			if e.fall_t < 0: e.fall_t = 0.0 if sim.time - e.born < .3 else 1.0
			e.fall_t = minf(1, e.fall_t + dt * 2.2)
			v.rotation.x = 1.35 * e.fall_t * e.fall_t
		else:
			(v.get_child(0) as Node3D).scale.y = maxf(.05, clampf(e.meat / e.max_meat, .2, 1)) * (minf(4, .6 + sqrt(e.max_meat) * .12) * .32)
		return
	var v := view_for(e)
	var r := e.rig as Models.Rig
	var y := height_at(e.x, e.y)
	var vy := y
	var pitch := 0.0
	if e.sp == "croc":
		e.depth = lerpf(e.depth, .15 if e.mv != null and e.mv.ph > 0 else (-.22 if e.state == "fight" else -.55), minf(1, dt * 5))
		vy = maxf(y, e.depth)
	if r.fish:
		vy = maxf(y + .12, -(.07 if e.sp == "gar" else .06) - (.1 if e.running else 0.0) + sin(t * .7 + e.id * 1.7) * .03)
		if e.jump != null: pitch = .75 * cos(PI * minf(1, e.jump.t / .8))
	# far animals change their pose less often; they are small on screen
	var every := 1 if d < 280 else (2 if d < 560 else 4)
	var posed := (frame_n + e.id) % every == 0
	var o := e.ap
	if posed and not r.fish: o = auto_pose(e, r, t, dt * every)
	var roll := o[Models.PROLL] if o.size() == 9 else 0.0
	v.transform = Transform3D(Basis.from_euler(Vector3(roll, -e.dir, pitch)).scaled(Vector3.ONE * e.scale), Vector3(e.x * M, vy + e.hop, e.y * M))
	if r.prey: r.prey.visible = e.carrying
	if posed: Models.pose_rig(r, t, (2.0 if e.running else 1.0) if e.moving and sim.mode == "play" else 0.0, e.id, o if o.size() == 9 else _rest9)
# ---------------- hatching ----------------
func start_hatch() -> void:
	var p := sim.p
	var eye_h: float = Species.ALL.trex.sz * sim.p_scale() * M * .3
	egg = Egg.new(Vector3(p.x * M, height_at(p.x, p.y), p.y * M), p.yaw, eye_h, play_sound)
	world.add_child(egg.group)
	lid_k = 1
	cam_dip = -.38
	sim.hatch = { n = 0 }
	var m := sim.find_tag("mother")
	if m:
		m.x = p.x + cos(p.yaw + .1) * 40
		m.y = p.y + sin(p.yaw + .1) * 40
		m.dir = p.yaw + PI
		m.head_t = sim.time + 20

func push_egg() -> bool:
	if not egg: return false
	return egg.push(func(at: Vector3) -> void: burst_m(at, { n = 5, color = "#e6dcc4", spread = .25, up = .5, size = .012 }))

func step_hatch(dt: float) -> void:
	if not egg: return
	egg.step(dt)
	if egg.n >= 5: cam_dip *= maxf(0, 1 - dt * 4)
	if egg.gone:
		egg.group.queue_free()
		egg = null

# ---------------- light ----------------
func _scene_light(dt: float) -> void:
	var f := fmod(sim.time, Sim.DAY) / Sim.DAY
	var el := sin((f - .25) / .5 * PI)
	var day01 := clampf(el * 2.2 + .25, 0, 1)
	var warm := clampf(1 - absf(el) * 3.5, 0, 1)
	wet_k += ((1.0 if sim.raining() else 0.0) - wet_k) * minf(1, dt * .8)
	var storm := wet_k
	var top := Color("#0d1830").lerp(Color("#4f8ec0"), day01).lerp(Color("#3a2c48"), warm * .5).lerp(Color("#4a5560"), storm * .7 * day01)
	var hor := Color("#22324a").lerp(Color("#d6e2d6"), day01).lerp(Color("#e48a52"), warm * .75).lerp(Color("#7a848a"), storm * .7 * day01)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	sky_mat.ground_bottom_color = hor.darkened(.5)
	env.fog_light_color = hor
	env.fog_density = lerpf(.0068, .0036, day01) + storm * .004 + (.0006 if sim.p.crouch else 0.0)
	var az := f * TAU - PI / 2
	var sd := Vector3(cos(az) * cos(asin(clampf(el, -1, 1))), el, .35).normalized()
	var night := 1 - day01
	sun.look_at_from_position(Vector3.ZERO, -Vector3(sd.x, maxf(.1, sd.y), sd.z), Vector3.UP)
	sun.light_energy = maxf(0, el) * 1.6 * (1 - storm * .65)
	sun.light_color = Color("#ffc890") if warm > .3 else Color("#fff1d6")
	sun.visible = el > -.05
	sky_mat.sun_curve = .1
	moon.look_at_from_position(Vector3.ZERO, Vector3(sd.x * 100, -80, sd.z * 100).normalized(), Vector3.UP)
	moon.light_energy = night * .55 * (1 - storm * .6)
	var P := cam.global_position
	moon_disc.position = P + Vector3(-sd.x * 480, maxf(60, -sd.y * 480), -sd.z * 480)
	(moon_disc.material_override as StandardMaterial3D).albedo_color.a = night * (1 - storm)
	env.ambient_light_color = hor.lerp(Color("#8ea6d8") if night > .5 else Color.WHITE, .35)
	env.ambient_light_energy = .46 + day01 * .68
	(stars.material_override as StandardMaterial3D).albedo_color.a = clampf(night * 2 - 1, 0, 1) * (1 - storm)
	stars.position = P
	env.tonemap_exposure = lerpf(1.6, 1.0, day01)

# ---------------- each frame ----------------
func render(t: float, dt: float) -> void:
	var p := sim.p
	var s := sim.p_scale()
	var Lm: float = Species.ALL.trex.sz * s * M
	var eye0 := Lm * .3
	var mode := sim.mode
	if mode == "title" or (mode == "chapter" and sim.hatch != null and sim.hatch.n < 1):
		if mode == "chapter": lid_k = 1
	elif mode == "dying" or (mode == "end" and p.hp <= 0):
		lid_k += ((.5 if mode == "end" else 1.0) - lid_k) * minf(1, dt * 1.6)
		cam_dip += (-.82 - cam_dip) * minf(1, dt * 3)
		sim.roll += (1.1 - sim.roll) * minf(1, dt * 9)
	else:
		lid_k += ((.86 if p.asleep else 0.0) - lid_k) * minf(1, dt * (1.5 if p.asleep else 3.0))
	var dip_to := -.3 if p.busy != null else -.45 if p.eating else -.6 if p.drinking else -.7 if p.asleep else 0.0
	if not egg and p.hp > 0: cam_dip += (dip_to - cam_dip) * minf(1, dt * 5)
	var chew := sin(t * 9) * .03 if p.eating or p.drinking else 0.0
	var eye := maxf(.09, eye0 * (.55 if p.crouch else 1.0) * (1 + cam_dip)) + (sin(p.bob) * Lm * .012 if p.moving and not reduced else 0.0) - (Lm * .08 if p.sniffing > sim.time else 0.0)
	var gy := height_at(p.x, p.y)
	var cp := Vector3(p.x * M, gy + eye + (maxf(0, -gy) * .6 if sim.in_water(p.x, p.y) else 0.0), p.y * M)
	var held: Ent = sim.carry.by if sim.carry != null else null
	held_k = minf(1, held_k + dt * 9) if held else 0.0
	if held and held.view:
		var u := Models.u_of(held.view)
		var jaw: Node3D = u.jaw
		var at := jaw.to_global(Vector3(u.hl * .8, -u.hh * .55, 0))
		at.y -= Lm * .12
		cp = cp.lerp(at, held_k)
	if sim.shake > 0 and not reduced:
		cp.x += (randf() - .5) * sim.shake * .06
		cp.y += (randf() - .5) * sim.shake * .06
	var pt := clampf(p.pitch + chew, -1.45, 1.45)
	var cpt := cos(pt)
	cam.look_at_from_position(cp, cp + Vector3(cos(p.yaw) * cpt, sin(pt), sin(p.yaw) * cpt), Vector3.UP)
	var sway := sin(t * 5) * .012 if p.winded and not reduced else 0.0
	if (sim.roll or sway) and not reduced: cam.rotate_object_local(Vector3(0, 0, 1), sim.roll + sway)
	var want := 75.0 + (4.0 if p.sprint and not reduced else 0.0) - sim.punch * 6
	fov += (want - fov) * minf(1, dt * 14)
	cam.fov = fov
	for i in chunks.size(): chunks[i].visible = chunk_c[i].distance_to(Vector2(cp.x, cp.z)) < 230
	var ev: Array[Node3D] = nest_view.get_meta("eggs")
	for i in ev.size(): ev[i].visible = i < int(sim.F.get("eggs", 0))
	mouthful.visible = p.meat > 0
	if p.meat > 0:
		mouthful.position = Vector3(0, -.3, -.62)
		mouthful.scale = Vector3.ONE * .62
		mouthful.rotation.y = .3 + (sin(p.bob) * .06 if p.moving else 0.0)
	frame_n += 1
	for e in sim.ents: draw_ent(e, t, dt)
	_scene_light(dt)
	var so := clampf((sim.sniff_t - sim.time) / 3, 0, 1) * .95
	sniff_mat.albedo_color.a = so
	sniff_mi.position.y = maxf(0, 9 - (sim.sniff_t - sim.time)) * .03
	sniff_mi.visible = so > .01
	rain.visible = wet_k > .05
	if rain.visible:
		(rain.material_override as StandardMaterial3D).albedo_color.a = wet_k * .6
		rain.position = Vector3(cp.x, cp.y - fmod(t * 25, 10), cp.z)
	for k: String in prints:
		var mi: MultiMeshInstance3D = prints[k]
		(mi.material_override as StandardMaterial3D).albedo_color.a = so
		mi.visible = mi.multimesh.visible_instance_count > 0 and so > .01
