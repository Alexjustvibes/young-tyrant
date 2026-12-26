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
const MAX_SPAWNS_PER_FRAME := 10

const SHADER_WATER: Shader = preload("res://shaders/water.gdshader")

const SHADER_TERRAIN: Shader = preload("res://shaders/terrain.gdshader")
const SHADER_SCENT: Shader = preload("res://shaders/scent.gdshader")
const SHADER_RAIN: Shader = preload("res://shaders/rain.gdshader")
const SHADER_MOTES: Shader = preload("res://shaders/motes.gdshader")

static var _tex_cache: Dictionary = {}

var sim: Sim
var play_sound: Callable = func(_k: String, _p: float, _v: float) -> void: pass
var reduced := false
var quality := 1   # 0 = Balanced (no SSAO, shorter chunk draw), 1 = High (SSAO + full lush view)
var trauma := 0.0
var debug_light: Dictionary = {}
var debug_cinema: Dictionary = {}

var cam: Camera3D
var cam_attr: CameraAttributesPractical
var env: Environment
var sky_mat: ProceduralSkyMaterial
var sun: DirectionalLight3D
var terrain: MeshInstance3D
var terrain_mat: ShaderMaterial
var water_mat: ShaderMaterial
var flora: Flora
var moon: DirectionalLight3D
var world: Node3D           # everything rebuilt for each new life
var hgrid := PackedFloat32Array()
var chunks: Array[Node3D] = []
var chunk_c: Array[Vector2] = []
var nest_view: Node3D
var stars: MeshInstance3D
var moon_disc: MeshInstance3D
var rain: MultiMeshInstance3D
var rain_mat: ShaderMaterial
var motes: MultiMeshInstance3D
var mote_mat: ShaderMaterial
var sniff_mi: MeshInstance3D
var sniff_mat: ShaderMaterial
var bits: MultiMeshInstance3D
var bit_a: Array[Dictionary] = []
var bit_i := 0
var bits_live := false
var rings: Array[MeshInstance3D] = []
var ring_u: Array[Dictionary] = []
var prints: Dictionary = {}   # kind -> MultiMeshInstance3D
var places: Node3D
var mouthful: Node3D
var player_view: Node3D = null
var player_rig: Models.Rig = null
var _p_ent: Ent = null
var _p_atk_seen := 0.0
var _p_tumbling := false
var _tp_blend := 0.0
var _tp_pos := Vector3.ZERO
var _tp_look := Vector3.ZERO
var _tp_init := false
var egg: Egg = null
var lid_k := 0.0               # eyelids: 0 open, 1 shut
var cam_dip := 0.0
var wet_k := 0.0
var mist_k := 0.0
var held_k := 0.0
var fov := 75.0

var _chunk_dist := 235.0
var _shake_t := 0.0
var _atk_kind := ""
var _atk_t := 0.0
var _atk_dur := 0.28
var _wind_dir := Vector2(0.8, 0.6)
var _cam_gy := 0.0
var _cam_gy_ok := false

func _ready() -> void:
	cam = Camera3D.new()
	cam.fov = 75
	cam.near = .05
	cam.far = 700
	cam_attr = CameraAttributesPractical.new()
	cam_attr.dof_blur_far_enabled = false
	cam_attr.dof_blur_far_distance = 14.0
	cam_attr.dof_blur_far_transition = 18.0
	cam_attr.dof_blur_amount = 0.08
	cam.attributes = cam_attr
	add_child(cam)
	cam.current = true
	RexRig.ready()   # loaded now, so the first one to walk into view does not cost a hitch
	mouthful = Models.build_prop("meat")
	mouthful.visible = false
	cam.add_child(mouthful)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 12.0
	sky_mat.sun_curve = .10
	sky_mat.sky_energy_multiplier = 1.12
	sky_mat.ground_curve = 0.04
	sky.sky_material = sky_mat
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.78
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.adjustment_enabled = true
	env.adjustment_brightness = 1.01
	env.adjustment_contrast = 1.07
	env.adjustment_saturation = 1.12
	env.glow_enabled = true
	env.glow_normalized = true
	env.glow_intensity = 0.42
	env.glow_bloom = 0.12
	env.glow_hdr_threshold = 1.08
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	env.ssao_radius = 0.95
	env.ssao_intensity = 1.35
	env.ssao_power = 1.60
	env.ssao_detail = 0.45
	env.ssao_horizon = 0.06
	env.ssao_sharpness = 0.96
	env.ssao_light_affect = 0.18
	env.ssil_radius = 4.2
	env.ssil_intensity = 0.75
	env.fog_enabled = true
	env.fog_sky_affect = 0.0
	env.fog_density = .0036
	env.fog_height = 5.5
	env.fog_height_density = 0.06
	env.fog_aerial_perspective = 0.55
	env.fog_sun_scatter = 0.52
	env.volumetric_fog_enabled = true
	env.volumetric_fog_density = 0.011
	env.volumetric_fog_anisotropy = 0.72
	env.volumetric_fog_length = 95.0
	env.volumetric_fog_detail_spread = 1.8
	env.volumetric_fog_sky_affect = 0.18
	env.volumetric_fog_gi_inject = 0.65
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_split_1 = 0.08
	sun.directional_shadow_split_2 = 0.24
	sun.directional_shadow_split_3 = 0.54
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = 110.0
	sun.shadow_bias = .025
	sun.shadow_normal_bias = 0.42
	sun.shadow_blur = 1.25
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.light_color = Color("#9db8ec")
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)
	set_quality(quality)

# ---------------- quality & camera game-feel API ----------------
func set_quality(level: int) -> void:
	quality = clampi(level, 0, 2)
	if env:
		env.ssao_enabled = quality >= 1
		env.ssil_enabled = quality >= 2
		env.volumetric_fog_enabled = quality >= 1
		env.glow_enabled = quality >= 1
	if sun:
		if quality >= 1:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
			sun.directional_shadow_split_1 = 0.08
			sun.directional_shadow_split_2 = 0.24
			sun.directional_shadow_split_3 = 0.54
			sun.directional_shadow_max_distance = 110.0
		else:
			sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			sun.directional_shadow_split_1 = 0.18
			sun.directional_shadow_max_distance = 80.0
	_chunk_dist = 250.0 if quality >= 2 else (225.0 if quality == 1 else 175.0)
	if flora: flora.set_quality(self)
	if terrain_mat:
		terrain_mat.set_shader_parameter("detail_strength", 0.92 if quality >= 2 else (0.82 if quality == 1 else 0.50))

func reset_cinematic_overrides() -> void:
	if env:
		env.adjustment_enabled = true
		env.adjustment_brightness = 1.01
		env.adjustment_contrast = 1.07
		env.adjustment_saturation = 1.12
		env.fog_aerial_perspective = 0.55
	if sky_mat:
		sky_mat.sky_energy_multiplier = 1.12
	if cam_attr:
		cam_attr.dof_blur_far_enabled = false
		cam_attr.dof_blur_far_distance = 14.0
		cam_attr.dof_blur_far_transition = 18.0
		cam_attr.dof_blur_amount = 0.08
	if flora:
		flora.set_leaf_glow(1.0)
	RexRig.apply_cinematic(0.42, 0.78, 0.60, 0.34, 1.0)
	Models.apply_cinematic(0.42, 0.60, 0.34)

func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount, 0.0, 1.0)

func trigger_attack(kind: String) -> void:
	_atk_kind = kind
	_atk_t = 0.0001
	match kind:
		"bite":
			_atk_dur = 0.28
			add_trauma(0.28)
		"claw":   # the headbutt
			_atk_dur = 0.34
			add_trauma(0.30)
		"tail":
			_atk_dur = 0.38
			add_trauma(0.32)
		_:
			_atk_dur = 0.28
			add_trauma(0.20)

# ---------------- heights ----------------
func height_at(x: float, y: float) -> float: return lift(hgrid, x, y)
static func lift(h: PackedFloat32Array, x: float, y: float) -> float:
	var fx := clampf(x / T - .5, 0, W - 1.001)
	var fy := clampf(y / T - .5, 0, H - 1.001)
	var ix := int(fx)
	var iy := int(fy)
	var ax := fx - ix
	var ay := fy - iy
	var i := iy * W + ix
	return lerpf(lerpf(h[i], h[i + 1], ax), lerpf(h[i + W], h[i + W + 1], ax), ay)

## What something at this place stands on: the ground, a nest mound, or a climbable rock/fallen log.
var mounds: Array[Node3D] = []
func stand_at(x: float, y: float) -> float:
	var h := height_at(x, y)
	for m in mounds:
		if is_instance_valid(m): h = maxf(h, Nest.top(m, Vector3(x * M, 0, y * M)))
	if sim != null and sim.w != null:
		var tx0 := floori(x / T)
		var ty0 := floori(y / T)
		var path: Dictionary = sim.scene.get("path", {})
		var base_h := Callable(self, "height_at")
		for ty in range(maxi(0, ty0 - 1), mini(H, ty0 + 2)):
			for tx in range(maxi(0, tx0 - 1), mini(W, tx0 + 2)):
				if path.has(Vector2i(tx, ty)): continue
				var sy := Flora.surface_at(sim.w.t[ty * W + tx], tx, ty, sim.seed, x, y, base_h)
				if sy > h: h = sy
		if sim.stage() == 0:
			for s in sim.spots:
				if String(s.kind) == "beetle":
					var d_m := Vector2(x - float(s.x), y - float(s.y)).length() * M
					if d_m < 1.15:
						var u := clampf(d_m / 1.15, 0.0, 1.0)
						h = maxf(h, height_at(float(s.x), float(s.y)) + 0.36 * sqrt(maxf(0.0, 1.0 - u * u)))
	return h

## Sets a nest down here, just high enough that no ground or grass comes up through its floor.
func seat_nest(m: Node3D, x: float, y: float) -> void:
	var top := height_at(x, y) + .10
	for i in 40:
		var a := i * 2.4
		var d := sqrt(i / 40.0) * Nest.CREST
		var q := Vector2(cos(a), sin(a)) * d * m.scale.x / M
		top = maxf(top, height_at(x + q.x, y + q.y) - (Nest.rise(cos(a) * d, sin(a) * d) - .10) * m.scale.x)
	m.position = Vector3(x * M, top, y * M)
	if not mounds.has(m): mounds.append(m)
	# nothing grows up through it
	var at := Vector2(m.position.x, m.position.z)
	if flora: flora.clear(self, at, 2.75 * m.scale.x)

func _compute_heights() -> void: hgrid = heights(sim.w)

static var _lay: PackedFloat32Array
static var _lay_of: WorldGen.World
## How high the land lies at every tile, in metres. Kept for the last world asked about.
static func heights(w: WorldGen.World) -> PackedFloat32Array:
	if _lay_of == w: return _lay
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
	var res := h.duplicate()
	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var i := y * W + x
			if h[i] > 0: res[i] = (h[i] * 4 + h[i - 1] + h[i + 1] + h[i - W] + h[i + W]) / 8
	_lay = res
	_lay_of = w
	return res

# ---------------- textures drawn in code ----------------
static func _blend_px(img: Image, x: int, y: int, c: Color) -> void:
	var dst := img.get_pixel(x, y)
	var out_a := c.a + dst.a * (1.0 - c.a)
	if out_a <= 0.001: return
	var rgb_r := (c.r * c.a + dst.r * dst.a * (1.0 - c.a)) / out_a
	var rgb_g := (c.g * c.a + dst.g * dst.a * (1.0 - c.a)) / out_a
	var rgb_b := (c.b * c.a + dst.b * dst.a * (1.0 - c.a)) / out_a
	img.set_pixel(x, y, Color(rgb_r, rgb_g, rgb_b, out_a))

static func _stamp(img: Image, x: float, y: float, r: float, c: Color) -> void:
	var S := img.get_width()
	var ri := ceili(r)
	var x0 := maxi(0, int(x) - ri)
	var x1 := mini(S - 1, int(x) + ri)
	var y0 := maxi(0, int(y) - ri)
	var y1 := mini(S - 1, int(y) + ri)
	var r2 := r * r
	for Y in range(y0, y1 + 1):
		var dy := float(Y) - y
		for X in range(x0, x1 + 1):
			var dx := float(X) - x
			var d2 := dx * dx + dy * dy
			if d2 > r2: continue
			if c.a >= 0.99 and d2 <= (r - 0.85) * (r - 0.85):
				img.set_pixel(X, Y, c)
			else:
				var edge := clampf((r - sqrt(d2)) / 0.95, 0.0, 1.0)
				_blend_px(img, X, Y, Color(c.r, c.g, c.b, c.a * edge))

static func _line(img: Image, x0: float, y0: float, x1: float, y1: float, w: float, c: Color) -> void:
	var n := maxi(2, ceili(Vector2(x1 - x0, y1 - y0).length() / maxf(0.8, w * .38)))
	var rad := maxf(0.65, w * 0.5)
	for i in n + 1:
		var t := float(i) / n
		_stamp(img, lerpf(x0, x1, t), lerpf(y0, y1, t), rad, c)

static func _taper_line(img: Image, x0: float, y0: float, x1: float, y1: float, w0: float, w1: float, c0: Color, c1: Color) -> void:
	var n := maxi(2, ceili(Vector2(x1 - x0, y1 - y0).length() / maxf(0.8, maxf(w0, w1) * .35)))
	for i in n + 1:
		var t := float(i) / n
		_stamp(img, lerpf(x0, x1, t), lerpf(y0, y1, t), maxf(0.6, lerpf(w0, w1, t) * 0.5), c0.lerp(c1, t))

static func _ellipse_soft(img: Image, cx: float, cy: float, rx: float, ry: float, c: Color, feather: float = 0.25) -> void:
	var S := img.get_width()
	var x0 := maxi(0, int(floorf(cx - rx - 1.0)))
	var x1 := mini(S - 1, int(ceilf(cx + rx + 1.0)))
	var y0 := maxi(0, int(floorf(cy - ry - 1.0)))
	var y1 := mini(S - 1, int(ceilf(cy + ry + 1.0)))
	for y in range(y0, y1 + 1):
		var ny := (float(y) - cy) / ry
		for x in range(x0, x1 + 1):
			var nx := (float(x) - cx) / rx
			var d := sqrt(nx * nx + ny * ny)
			if d > 1.0: continue
			var a := 1.0 if d < 1.0 - feather else clampf((1.0 - d) / maxf(feather, 0.001), 0.0, 1.0)
			_blend_px(img, x, y, Color(c.r, c.g, c.b, c.a * a))

## Soft circular moon disc with gentle lunar maria and luminous edge
func _moon_tex() -> ImageTexture:
	if _tex_cache.has("moon"): return _tex_cache.moon
	var S := 64
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var half := (S - 1) * 0.5
	for y in S:
		for x in S:
			var nx := (float(x) - half) / half
			var ny := (float(y) - half) / half
			var d := sqrt(nx * nx + ny * ny)
			if d >= 1.0:
				img.set_pixel(x, y, Color(1, 1, 1, 0))
				continue
			var disc := clampf((0.72 - d) / 0.08, 0.0, 1.0)
			var halo := pow(clampf(1.0 - d, 0.0, 1.0), 2.4) * 0.38
			var maria := 0.88 + 0.12 * WorldGen.vnoise(nx * 3.2 + 4.0, ny * 3.2 + 2.0, 19)
			var shade := lerpf(0.95, maria, disc)
			var a := clampf(disc + halo * (1.0 - disc), 0.0, 1.0)
			img.set_pixel(x, y, Color(shade * 1.12, shade * 1.15, shade * 1.24, a))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache.moon = tex
	return tex

## Organic pressed footprint decal: darker depressed pad inside, soft glowing scent outline around
func _print_tex(kind: String) -> ImageTexture:
	var key := "print_" + kind
	if _tex_cache.has(key): return _tex_cache[key]
	var S := 96
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var glow_rim := Color(1.0, 1.0, 1.0, 0.88)
	var press_in := Color(0.46, 0.44, 0.42, 0.72)
	var draw_shape := func(pad: float, col: Color) -> void:
		match kind:
			"toes":
				_taper_line(img, 48, 69, 48, 12, 13.0 + pad, 7.0 + pad, col, col)
				_taper_line(img, 46, 68, 18, 29, 11.5 + pad, 6.5 + pad, col, col)
				_taper_line(img, 50, 68, 78, 29, 11.5 + pad, 6.5 + pad, col, col)
				_ellipse_soft(img, 48, 74, 9.0 + pad * 0.5, 11.0 + pad * 0.5, col, 0.35)
			"broad":
				_taper_line(img, 48, 58, 48, 22, 23.0 + pad, 15.0 + pad, col, col)
				_taper_line(img, 44, 62, 20, 38, 20.0 + pad, 13.0 + pad, col, col)
				_taper_line(img, 52, 62, 76, 38, 20.0 + pad, 13.0 + pad, col, col)
				_ellipse_soft(img, 48, 68, 19.0 + pad * 0.5, 14.0 + pad * 0.5, col, 0.38)
			"round":
				_ellipse_soft(img, 48, 60, 27.0 + pad * 0.55, 24.0 + pad * 0.55, col, 0.36)
				for x: int in [21, 39, 57, 75]:
					_ellipse_soft(img, float(x), 24.0 + absi(x - 48) * 0.32, 7.5 + pad * 0.4, 10.0 + pad * 0.4, col, 0.4)
			"paw":
				_ellipse_soft(img, 48, 63, 18.0 + pad * 0.5, 15.0 + pad * 0.5, col, 0.38)
				for x: int in [18, 36, 60, 78]:
					_ellipse_soft(img, float(x), 29.0 + absi(x - 48) * 0.4, 7.0 + pad * 0.35, 11.0 + pad * 0.35, col, 0.4)
	# First draw soft luminous outer scent rim, then stamp darker pressed interior over it
	draw_shape.call(6.0, Color(1.0, 1.0, 1.0, 0.34))
	draw_shape.call(2.5, glow_rim)
	# Darken inner depression without erasing the outer halo
	var inner := Image.create(S, S, false, Image.FORMAT_RGBA8)
	inner.fill(Color(0, 0, 0, 0))
	var old_img := img
	img = inner
	draw_shape.call(-2.5, press_in)
	img = old_img
	for y in S:
		for x in S:
			var ic := inner.get_pixel(x, y)
			if ic.a > 0.01:
				var oc := img.get_pixel(x, y)
				var k := clampf(ic.a * 1.15, 0.0, 0.85)
				img.set_pixel(x, y, Color(lerpf(oc.r, ic.r, k), lerpf(oc.g, ic.g, k), lerpf(oc.b, ic.b, k), maxf(oc.a, ic.a)))
	img.generate_mipmaps()
	var tex := ImageTexture.create_from_image(img)
	_tex_cache[key] = tex
	return tex

func _dot_tex() -> ImageTexture:
	if _tex_cache.has("dot"): return _tex_cache.dot
	var S := 32
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	for y in S:
		for x in S:
			var d := Vector2(x - 15.5, y - 15.5).length() / 15.5
			var a := 1.0 if d < .35 else clampf(lerpf(.85, 0, (d - .35) / .65), 0, 1)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	var tex := ImageTexture.create_from_image(img)
	_tex_cache.dot = tex
	return tex

# ---------------- building a world ----------------
func build_scene() -> void:
	if world: world.queue_free()
	for e in sim.ents: e.view = null
	chunks.clear()
	chunk_c.clear()
	egg = null
	terrain_mat = null
	water_mat = null
	flora = null
	rain_mat = null
	mote_mat = null
	_cam_gy_ok = false
	player_view = null
	player_rig = null
	_p_ent = null
	_p_atk_seen = 0.0
	_p_tumbling = false
	_tp_blend = 0.0
	_tp_init = false
	world = Node3D.new()
	add_child(world)
	_compute_heights()
	_build_sky_bits()
	_build_terrain()
	_build_vegetation()
	var n := sim.nest_pos()
	nest_view = Models.build_nest()
	mounds.clear()
	seat_nest(nest_view, n.x, n.y)
	world.add_child(nest_view)
	var ev: Array[Node3D] = nest_view.get_meta("eggs")
	for k in mini(ev.size(), sim.scene.eggs.size()):
		var q: Vector2 = sim.scene.eggs[k]
		ev[k].global_position = Vector3(q.x * M, stand_at(q.x, q.y) + Egg.stands(ev[k].basis, .165), q.y * M)
	_build_sniff()
	_build_rain()
	_build_motes()
	_build_bits()
	_build_prints()
	wrecks = null
	show_wrecks()
	places = Node3D.new()
	world.add_child(places)
	build_places()

## Broken eggs, and the tracks of what broke them. They stay, and you see them without sniffing.
var wrecks: Node3D
var _pressed: ShaderMaterial
func show_wrecks() -> void:
	if wrecks: wrecks.queue_free()
	wrecks = Node3D.new()
	world.add_child(wrecks)
	var i := 0
	for w: Dictionary in sim.F.get("wrecks", []):
		var g := Egg.smashed(.165, 21 + i, Vector2(w.x, w.y) * M, w.a, func(x: float, z: float) -> float: return stand_at(x / M, z / M))
		wrecks.add_child(g)
		i += 1
	for list: Array in sim.F.get("tracks", []):
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = (prints.toes as MultiMeshInstance3D).multimesh.mesh
		mm.instance_count = list.size()
		for k in list.size():
			var s: Vector3 = list[k]
			var up := Vector3(stand_at(s.x - 1, s.y) - stand_at(s.x + 1, s.y), 2 * M, stand_at(s.x, s.y - 1) - stand_at(s.x, s.y + 1)).normalized()
			mm.set_instance_transform(k, Transform3D(Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, -s.z).scaled(Vector3(.52, 1, .52)), Vector3(s.x * M, stand_at(s.x, s.y) + .03, s.y * M)))
		if _pressed == null:
			_pressed = ShaderMaterial.new()
			_pressed.shader = Shader.new()
			_pressed.shader.code = "shader_type spatial;
render_mode cull_disabled, depth_draw_never;
uniform sampler2D shape : filter_linear_mipmap;
void fragment() {
	vec4 c = texture(shape, UV);
	ALBEDO = vec3(.045, .030, .020);
	ROUGHNESS = .55;   // damp, where the crust is broken
	NORMAL = normalize(NORMAL);
	ALPHA = c.a * (1.0 - smoothstep(.66, .95, c.r)) * .92;
}"
			_pressed.set_shader_parameter("shape", _print_tex("toes"))
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		mi.material_override = _pressed
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		wrecks.add_child(mi)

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
	var sc := PackedColorArray()
	var tints := [Color("#fff4dc"), Color("#d6e6ff"), Color("#ffe0b5"), Color("#eef5ff"), Color("#b8d2ff")]
	for i in 950:
		var a := randf() * TAU
		var z := 0.06 + randf() * 0.94
		var r := sqrt(maxf(0.0, 1.0 - z * z))
		sp.append(Vector3(cos(a) * r * 550.0, z * 550.0, sin(a) * r * 550.0))
		var base_c: Color = tints[i % tints.size()]
		var bright := 0.42 + pow(randf(), 1.8) * 0.88
		sc.append(Color(base_c.r * bright, base_c.g * bright, base_c.b * bright, 1.0))
	stars = MeshInstance3D.new()
	stars.mesh = _points(sp, sc)
	var sm := _unshaded(Color(1, 1, 1, 0), 2.2)
	sm.vertex_color_use_as_albedo = true
	stars.material_override = sm
	stars.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stars.extra_cull_margin = 16384
	world.add_child(stars)
	moon_disc = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(44, 44)
	moon_disc.mesh = q
	var mm := _unshaded(Color("#edf3ff"))
	mm.albedo_texture = _moon_tex()
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	moon_disc.material_override = mm
	moon_disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	world.add_child(moon_disc)

## For each kind of country: how much litter, green, mud and sand lies on it (stone is the rest), and a tint.
const GROUND := {
	WorldGen.SEA: [0, 0, 1, 0, .55], WorldGen.DEEP: [0, 0, 1, 0, .55], WorldGen.SHALLOW: [0, 0, 1, 0, .8], WorldGen.MUD: [0, 0, 1, 0, 1.0], WorldGen.SWAMP: [.25, 0, .75, 0, .75],
	WorldGen.FOREST: [.85, .15, 0, 0, 1.0], WorldGen.FERN: [.10, .90, 0, 0, 1.12], WorldGen.FLATS: [.08, .22, .20, .50, 1.04], WorldGen.UPLAND: [.10, .12, .10, .33, 1.0],
	WorldGen.BEACH: [0, 0, 0, 1, 1.12], WorldGen.CLIFF: [0, 0, 0, 0, .95], WorldGen.BURNED: [.75, .05, .20, 0, .42],
}
func _build_terrain() -> void:
	var w := sim.w
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var col := PackedColorArray()
	var kinds := PackedByteArray()
	pos.resize(W * H)
	nor.resize(W * H)
	col.resize(W * H)
	kinds.resize(W * H * 4)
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
			var g: Array = GROUND[b]
			var n: float = (.92 + nc.at(x / 3.0, y / 3.0) * .18) * g[4]
			col[i] = Color(n, n, n)
			if b == WorldGen.FLATS: col[i] = Color(n * 1.04, n * .97, n * .82)
			for part in 4: kinds[i * 4 + part] = int(float(g[part]) * 255)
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
	arr[Mesh.ARRAY_CUSTOM0] = kinds
	arr[Mesh.ARRAY_INDEX] = idx
	var tm := ArrayMesh.new()
	tm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA8_UNORM << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	terrain_mat = ShaderMaterial.new()
	terrain_mat.shader = SHADER_TERRAIN
	for lay: String in ["litter", "green", "mud", "sand", "stone"]: terrain_mat.set_shader_parameter(lay, load(Flora.DIR + "ground_%s.png" % lay))
	terrain_mat.set_shader_parameter("wetness", 0.0)
	terrain_mat.set_shader_parameter("detail_strength", 0.88 if quality >= 1 else 0.55)
	terrain = MeshInstance3D.new()
	terrain.mesh = tm
	terrain.material_override = terrain_mat
	terrain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	world.add_child(terrain)

	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(W * T * M * 1.4, H * T * M * 1.4)
	water.mesh = pm
	water_mat = ShaderMaterial.new()
	water_mat.shader = SHADER_WATER
	water_mat.set_shader_parameter("wind_chop", 0.32)
	water.material_override = water_mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	water.position = Vector3(W * T * M / 2, 0, H * T * M / 2)
	world.add_child(water)

func _build_vegetation() -> void:
	flora = Flora.new()
	flora.build(self)

func _build_sniff() -> void:
	sniff_mi = MeshInstance3D.new()
	sniff_mat = ShaderMaterial.new()
	sniff_mat.shader = SHADER_SCENT
	sniff_mat.set_shader_parameter("opacity", 0.0)
	sniff_mat.set_shader_parameter("base_size", 16.0)
	sniff_mat.set_shader_parameter("wind_dir", _wind_dir)
	sniff_mi.material_override = sniff_mat
	sniff_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sniff_mi.extra_cull_margin = 16384
	world.add_child(sniff_mi)

## Streaked falling rain ribbons rendered in a single GPU-wrapped MultiMesh
func _build_rain() -> void:
	var rv := PackedVector3Array([
		Vector3(-.014, 0.0, 0.0), Vector3(.014, 0.0, 0.0), Vector3(.014, .88, 0.0),
		Vector3(-.014, 0.0, 0.0), Vector3(.014, .88, 0.0), Vector3(-.014, .88, 0.0),
	])
	var ruv := PackedVector2Array([
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0),
		Vector2(0, 1), Vector2(1, 0), Vector2(0, 0),
	])
	var rarr := []
	rarr.resize(Mesh.ARRAY_MAX)
	rarr[Mesh.ARRAY_VERTEX] = rv
	rarr[Mesh.ARRAY_TEX_UV] = ruv
	var rmesh := ArrayMesh.new()
	rmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, rarr)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = rmesh
	mm.instance_count = 900
	for i in 900:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(randf() * 32.0, randf() * 18.0, randf() * 32.0)))

	rain_mat = ShaderMaterial.new()
	rain_mat.shader = SHADER_RAIN
	rain_mat.set_shader_parameter("rain_intensity", 0.0)
	rain_mat.set_shader_parameter("wind_vec", _wind_dir)

	rain = MultiMeshInstance3D.new()
	rain.multimesh = mm
	rain.material_override = rain_mat
	rain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	rain.extra_cull_margin = 16384
	rain.visible = false
	world.add_child(rain)

## Ambient sunlit pollen motes by day, softly glowing fireflies at dusk & night (single GPU-wrapped MultiMesh)
func _build_motes() -> void:
	var mv := PackedVector3Array([
		Vector3(-.048, -.048, 0.0), Vector3(.048, -.048, 0.0), Vector3(.048, .048, 0.0),
		Vector3(-.048, -.048, 0.0), Vector3(.048, .048, 0.0), Vector3(-.048, .048, 0.0),
	])
	var muv := PackedVector2Array([
		Vector2(0, 1), Vector2(1, 1), Vector2(1, 0),
		Vector2(0, 1), Vector2(1, 0), Vector2(0, 0),
	])
	var marr := []
	marr.resize(Mesh.ARRAY_MAX)
	marr[Mesh.ARRAY_VERTEX] = mv
	marr[Mesh.ARRAY_TEX_UV] = muv
	var mmesh := ArrayMesh.new()
	mmesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, marr)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mmesh
	mm.instance_count = 144
	for i in 144:
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3(randf() * 28.0, randf() * 6.5, randf() * 28.0)))

	mote_mat = ShaderMaterial.new()
	mote_mat.shader = SHADER_MOTES
	mote_mat.set_shader_parameter("night_mix", 0.0)
	mote_mat.set_shader_parameter("mote_alpha", 0.65)
	mote_mat.set_shader_parameter("wind_dir", _wind_dir)

	motes = MultiMeshInstance3D.new()
	motes.multimesh = mm
	motes.material_override = mote_mat
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	motes.extra_cull_margin = 16384
	world.add_child(motes)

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
	var floor_y := stand_at(at.x / M, at.z / M)
	for i in n:
		var a := randf() * TAU
		var v := spread * (.3 + randf() * .9)
		var life := 1.1 if grav > 1 else 1.8
		bit_a[bit_i] = { p = Vector3(at.x + cos(a) * .1 * spread, at.y, at.z + sin(a) * .1 * spread), v = Vector3(cos(a) * v, upv * (.4 + randf()), sin(a) * v), s = size * (.5 + randf()), g = grav, r = randf() * 6, life = life, max = life, floor = floor_y }
		var k := .8 + randf() * .4
		bits.multimesh.set_instance_color(bit_i, Color(col.r * k, col.g * k, col.b * k))
		bit_i = (bit_i + 1) % BITS

func burst(x: float, y: float, h: float, o: Dictionary) -> void:
	burst_m(Vector3(x * M, maxf(stand_at(x, y), 0.0 if sim.in_water(x, y) else -99.0) + h, y * M), o)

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
		var h := stand_at(x, y)
		var upv := Vector3(stand_at(x - 2, y) - stand_at(x + 2, y), 4 * M, stand_at(x, y - 2) - stand_at(x, y + 2)).normalized()
		var z := maxf(.14, L * M * .092)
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
	mounds = [nest_view]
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
		seat_nest(m, hm.x, hm.y)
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
func _build(S: Dictionary, o: Dictionary) -> Node3D:
	if S.shape == "rex" and RexRig.ready(): return RexRig.build(S.sz * M, o)
	return Models.build_animal(S.shape, S.sz * M, o)

func view_for(e: Ent) -> Node3D:
	if e.view: return e.view
	if e.sp == "carcass":
		if e.of.has("col") and e.meat > e.max_meat * .45:   # still whole: the animal itself, on its side, torn open
			var S: Dictionary = Species.ALL[e.of.sp]
			var col: String = e.of.col if e.of.col != "" else S.col
			e.view = _build(S, { col = col, pat = S.pat, milky = e.of.get("milky", false), scale = e.of.get("scale", 1.0) })
			var rig_meta: Variant = e.view.get_meta("rig") if e.view.has_meta("rig") else null
			if rig_meta is RexRig: e.view.set_meta("limp", true)
			elif rig_meta != null: Models.pose_rig(rig_meta, 0, 0, 0, _p9(0, 0, 0, -.1, 0, -.2, .4, 0, 0))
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
		e.view = _build(S, { col = col, pat = S.pat, milky = e.milky, scale = e.scale })
		if e.tag == "mother":
			var u := Models.u_of(e.view)
			var pr := Models.build_prey(S.sz * M * .12)
			pr.position = Vector3(u.hl * .9, -u.hl * .25, 0)
			pr.visible = false
			(u.jaw as Node3D).add_child(pr)
			(e.view.get_meta("rig") as Models.Rig).prey = pr
	e.rig = e.view.get_meta("rig") if e.view.has_meta("rig") else null
	world.add_child(e.view)
	if e.view.has_meta("limp"): (e.rig as RexRig).lie()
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
	elif e.cuddle > tm and not e.moving:
		var nuz_el := maxf(0.0, tm - (e.nuzzle_start if e.nuzzle_start > -50.0 else (e.cuddle - 2.2)))
		var to_me := clampf(Sim.wrap_angle(e.dir - atan2(sim.p.y - e.y, sim.p.x - e.x)), -1.0, 1.0)
		g = _p9(-.06, -.05, sin(nuz_el * 4.6) * .12, -.22, clampf(to_me + sin(nuz_el * 4.6) * .28, -1.1, 1.1), .12, 0, sin(nuz_el * 7.0) * .22, 0)
		rate = 9.0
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
	var vd: float = e.S.get("view", 1000.0) if not e.S.is_empty() else 900.0
	if d > vd:
		drop_view(e)
		return
	if e.sp == "carcass":
		if e.view and e.view.get_meta("whole", false) and e.meat <= e.max_meat * .45: drop_view(e)
		var v := view_for(e)
		var y := stand_at(e.x, e.y)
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
	var y := stand_at(e.x, e.y)
	if e.rig is RexRig:
		var tall := (e.rig as RexRig).H * 1.7 * e.scale
		var at := Vector3(e.x * M, y, e.y * M)
		var seen := cam.is_position_in_frustum(at) or cam.is_position_in_frustum(at + Vector3.UP * tall)
		if (e.rig as RexRig).outgrown(e.scale, seen):
			drop_view(e)
			v = view_for(e)
	var r := e.rig as Models.Rig
	var vy := y
	var pitch := 0.0
	if e.sp == "croc":
		e.depth = lerpf(e.depth, .15 if e.mv != null and e.mv.ph > 0 else (-.22 if e.state == "fight" else -.55), minf(1, dt * 5))
		vy = maxf(y, e.depth)
	if r.fish:
		var sub := -(.10 if e.sp == "gar" else .08) - (.09 if e.running else 0.0) + sin(t * .7 + e.id * 1.7) * .025
		# Keep swimming fish strictly beneath the water surface so they never float above sloping banks
		vy = minf(-0.05, maxf(y + .06, sub))
		if e.jump != null: pitch = .75 * cos(PI * minf(1, e.jump.t / .8))
	# far animals change their pose less often; they are small on screen
	var every := 1 if d < 280 else (2 if d < 560 else 4)
	var posed := (frame_n + e.id) % every == 0
	if r is RexRig:
		var rex := r as RexRig
		if posed: rex.drive(e, sim.time, Vector2(sim.p.x, sim.p.y), 0.0 if sim.mode == "pause" else dt * every)
		v.transform = Transform3D(Basis.from_euler(Vector3(rex.roll, -e.dir, 0)).scaled(Vector3.ONE * e.scale), Vector3(e.x * M, y + e.hop, e.y * M))
		if r.prey: r.prey.visible = e.carrying
		return
	var o := e.ap
	if posed and not r.fish: o = auto_pose(e, r, t, dt * every)
	var roll := o[Models.PROLL] if o.size() == 9 else 0.0
	v.transform = Transform3D(Basis.from_euler(Vector3(roll, -e.dir, pitch)).scaled(Vector3.ONE * e.scale), Vector3(e.x * M, vy + e.hop, e.y * M))
	if r.prey: r.prey.visible = e.carrying
	if posed: Models.pose_rig(r, t, (2.0 if e.running else 1.0) if e.moving and sim.mode == "play" else 0.0, e.id, o if o.size() == 9 else _rest9)

# ---------------- hatching ----------------
var shell: Node3D        # the pieces of your own egg
func start_hatch() -> void:
	var p := sim.p
	var eye_h: float = Species.ALL.trex.sz * sim.p_scale() * M * .3
	egg = Egg.new(Vector3(p.x * M, stand_at(p.x, p.y), p.y * M), p.yaw, eye_h, play_sound)
	if nest_view and Vector2(nest_view.position.x - p.x * M, nest_view.position.z - p.y * M).length() < 1.2: egg.lies_in(nest_view.position)
	world.add_child(egg.group)
	world.add_child(egg.pieces)   # these stay in the nest after you are out
	shell = egg.pieces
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
	if egg.n < Egg.PUSHES: egg.group.global_position = cam.global_position   # you are curled up in the middle of it
	egg.step(dt)
	nest_view.visible = egg.n >= Egg.PUSHES   # nothing outside can show through the shell
	if egg.n >= Egg.PUSHES: cam_dip *= maxf(0, 1 - dt * 4)
	if egg.gone:
		egg.group.queue_free()
		egg = null

# ---------------- light & atmosphere ----------------
func _scene_light(dt: float) -> void:
	var f := fmod(sim.time, Sim.DAY) / Sim.DAY
	var el := sin((f - .25) / .5 * PI)
	var day01 := clampf(el * 2.2 + .25, 0, 1)
	var night := 1.0 - day01
	var warm := clampf(1.0 - absf(el) * 3.4, 0, 1)
	var is_dawn := f < 0.5
	wet_k += ((1.0 if sim.raining() else 0.0) - wet_k) * minf(1, dt * .8)
	var storm := wet_k

	# Biome-aware atmospheric valley mist (thicker in swamps & near water)
	var px_tile := clampi(int(sim.p.x / T), 0, W - 1)
	var py_tile := clampi(int(sim.p.y / T), 0, H - 1)
	var biome_now := sim.w.t[py_tile * W + px_tile] if sim.w else WorldGen.FERN
	var want_mist := 1.0 if biome_now == WorldGen.SWAMP else (0.55 if biome_now == WorldGen.MUD or biome_now == WorldGen.SHALLOW else (0.28 if biome_now == WorldGen.FOREST else 0.0))
	mist_k += (want_mist - mist_k) * minf(1, dt * .7)

	# Dawn (misty golden amber) vs Day (rich sunlit sky + cool shadows) vs Dusk (burnt amber-violet) vs Night (cool silvery indigo)
	var warm_top := Color("#355678") if is_dawn else Color("#282246")
	var warm_hor := Color("#f5b776") if is_dawn else Color("#e37346")
	var top := Color("#081224").lerp(Color("#2d6da8"), day01).lerp(warm_top, warm * .68).lerp(Color("#3d4a54"), storm * .72 * (0.35 + 0.65 * day01))
	var hor := Color("#16263f").lerp(Color("#c9ddd8"), day01).lerp(warm_hor, warm * .86).lerp(Color("#707d84"), storm * .72 * (0.35 + 0.65 * day01))
	var g_bounce := Color("#0d1512").lerp(Color("#4c462e"), day01).lerp(Color("#6b4928"), warm * 0.55)
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor.lerp(g_bounce, 0.35)
	sky_mat.ground_bottom_color = g_bounce

	env.fog_light_color = hor.lerp(Color("#8fb2b0"), (.42 + mist_k * 0.28) * day01)
	var dawn_mist := 0.0014 * warm if is_dawn else 0.0006 * warm
	env.fog_density = lerpf(.0056, .0026, day01) + storm * .0048 + mist_k * .0016 + dawn_mist + (.0005 if sim.p.crouch else 0.0)
	env.fog_height_density = lerpf(0.03, 0.09, clampf(mist_k * 0.65 + (warm if is_dawn else 0.0) * 0.5, 0.0, 1.0))
	env.fog_sun_scatter = clampf((day01 * 0.44 + warm * 0.58) * (1.0 - storm * 0.78), 0.0, 0.85)
	env.volumetric_fog_albedo = hor.lerp(Color("#d8e6de"), 0.35 * day01)
	env.volumetric_fog_emission = Color("#121b1e").lerp(Color("#3b3424"), warm * 0.45) * day01 * 0.22
	env.volumetric_fog_density = clampf((0.0065 + mist_k * 0.0085 + (0.0065 * warm if is_dawn else 0.003 * warm) + storm * 0.009) * (0.45 + 0.55 * day01), 0.003, 0.028)
	env.volumetric_fog_anisotropy = lerpf(0.55, 0.78, clampf(warm * 0.65 + day01 * 0.35, 0.0, 1.0)) * (1.0 - storm * 0.55)
	if sim.p != null and sim.p.submerged:
		env.fog_light_color = Color("#184244").lerp(hor, 0.22)
		env.fog_density = 0.042
		env.fog_sun_scatter = 0.08
		env.volumetric_fog_density = 0.004

	var az := f * TAU - PI / 2
	var sd := Vector3(cos(az) * cos(asin(clampf(el, -1, 1))), el, .35).normalized()
	sun.look_at_from_position(Vector3.ZERO, -Vector3(sd.x, maxf(.1, sd.y), sd.z), Vector3.UP)
	var sun_k := pow(clampf(el, 0.0, 1.0), 0.72)
	sun.light_energy = (sun_k * 2.35 + warm * 0.42) * (1.0 - storm * .70)
	var warm_sun := Color("#ffca82") if is_dawn else Color("#ff9d56")
	sun.light_color = Color("#fff2d4").lerp(warm_sun, warm * 0.94)
	sun.visible = el > -.05
	sky_mat.sun_curve = .10

	moon.look_at_from_position(Vector3.ZERO, Vector3(sd.x * 100, -80, sd.z * 100).normalized(), Vector3.UP)
	moon.light_energy = night * .72 * (1.0 - storm * .6)
	var P := cam.global_position
	if moon_disc:
		moon_disc.position = P + Vector3(-sd.x * 480, maxf(65, -sd.y * 480), -sd.z * 480)
		var moon_a := smoothstep(0.35, 0.78, night) * (1.0 - storm * 0.85)
		(moon_disc.material_override as StandardMaterial3D).albedo_color.a = moon_a
		moon_disc.visible = moon_a > 0.01

	# Split-temperature shadow fill: cool sky top + earthy ground bounce, lower ambient energy for real shadow drama
	env.ambient_light_color = Color("#4d719c").lerp(Color("#9bb6c9"), day01).lerp(Color("#6b7da8"), night * 0.6)
	env.ambient_light_energy = .38 + day01 * .34
	env.ambient_light_sky_contribution = 0.78

	# Stars stay completely hidden during dusk/day and fade in cleanly only after deep twilight (night > 0.58)
	if stars:
		var star_a := smoothstep(0.58, 0.88, night) * (1.0 - storm * 0.9)
		(stars.material_override as StandardMaterial3D).albedo_color.a = star_a
		stars.visible = star_a > 0.005
		stars.position = P

	env.tonemap_exposure = lerpf(1.32, 1.02, day01)

	# Drive custom environment shaders smoothly from live weather & time-of-day
	var wind_ang := sim.wind * 0.75 + 0.65
	_wind_dir = Vector2(cos(wind_ang), sin(wind_ang))
	var wind_pow := 0.30 + (0.5 + 0.5 * sin(sim.wind * 2.3)) * 0.28 + storm * 1.15
	if water_mat:
		water_mat.set_shader_parameter("sky_horizon", hor)
		water_mat.set_shader_parameter("sky_top", top)
		water_mat.set_shader_parameter("wind_chop", clampf(0.25 + wind_pow * 0.65, 0.15, 1.8))
		water_mat.set_shader_parameter("wind_dir", _wind_dir)
	if terrain_mat:
		terrain_mat.set_shader_parameter("wetness", storm)
		terrain_mat.set_shader_parameter("dapple_strength", clampf(day01 * (1.0 - storm * 0.85) * 0.42, 0.0, 0.45))
	if flora: flora.weather(wind_pow, _wind_dir, storm)
	var dino_wet := maxf(storm, 0.82 if (sim.p != null and (sim.p.swimming or sim.p.submerged)) else (0.35 if (sim.p != null and sim.in_water(sim.p.x, sim.p.y)) else 0.0))
	RexRig.set_wetness(dino_wet)
	if mote_mat and motes:
		var firefly_mix := smoothstep(0.32, 0.76, night)
		var lush_biome := 1.0 if biome_now in [WorldGen.FERN, WorldGen.FOREST, WorldGen.SWAMP] else (0.45 if biome_now in [WorldGen.FLATS, WorldGen.MUD] else 0.15)
		var ma := lush_biome * (1.0 - storm * 0.88) * (0.55 + 0.45 * firefly_mix)
		mote_mat.set_shader_parameter("night_mix", firefly_mix)
		mote_mat.set_shader_parameter("mote_alpha", ma)
		mote_mat.set_shader_parameter("wind_dir", _wind_dir)
		motes.visible = ma > 0.02

	# Live Lighting & Environment Debug Overlay overrides (F3)
	if debug_light.get("enabled", false):
		var sp := deg_to_rad(float(debug_light.get("sun_pitch", 32.0)))
		var sy := deg_to_rad(float(debug_light.get("sun_yaw", -40.0)))
		var d_sun := Vector3(cos(sy) * cos(sp), sin(sp), sin(sy) * cos(sp)).normalized()
		sun.look_at_from_position(Vector3.ZERO, -d_sun, Vector3.UP)
		sun.visible = true
		sun.light_energy = float(debug_light.get("sun_energy", sun.light_energy))
		sun.shadow_blur = float(debug_light.get("shadow_blur", 1.0))
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY if float(debug_light.get("ambient_sky", 0.35)) > 0.01 else Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_energy = float(debug_light.get("ambient_energy", env.ambient_light_energy))
		env.ambient_light_sky_contribution = float(debug_light.get("ambient_sky", 0.35))
		env.glow_enabled = bool(debug_light.get("glow_enabled", true))
		env.glow_intensity = float(debug_light.get("glow_intensity", 0.35))
		env.glow_bloom = float(debug_light.get("glow_bloom", 0.08))
		env.glow_hdr_threshold = float(debug_light.get("glow_threshold", 1.05))
		env.fog_density = float(debug_light.get("fog_density", env.fog_density))
		env.volumetric_fog_enabled = bool(debug_light.get("vol_fog_enabled", false))
		env.volumetric_fog_density = float(debug_light.get("vol_fog_density", 0.015))
		env.volumetric_fog_anisotropy = float(debug_light.get("vol_fog_anisotropy", 0.45))
		env.ssao_enabled = bool(debug_light.get("ssao_enabled", false))
		env.ssao_radius = float(debug_light.get("ssao_radius", 1.1))
		env.ssao_intensity = float(debug_light.get("ssao_intensity", 1.15))
		env.ssil_enabled = bool(debug_light.get("ssil_enabled", false))
		env.ssil_radius = float(debug_light.get("ssil_radius", 4.0))
		env.ssil_intensity = float(debug_light.get("ssil_intensity", 0.85))
		var tm_idx := clampi(int(debug_light.get("tonemap_mode", 3)), 0, LightDebug.TONEMAP_MODES.size() - 1)
		env.tonemap_mode = LightDebug.TONEMAP_MODES[tm_idx]
		env.tonemap_exposure = float(debug_light.get("tonemap_exposure", 1.08))
		env.tonemap_white = float(debug_light.get("tonemap_white", 6.0))

	# Live Cinematic Look-Dev Studio overrides (F4)
	if debug_cinema.get("enabled", false):
		env.adjustment_enabled = true
		env.adjustment_contrast = float(debug_cinema.get("contrast", 1.07))
		env.adjustment_saturation = float(debug_cinema.get("saturation", 1.12))
		env.adjustment_brightness = float(debug_cinema.get("brightness", 1.01))
		var sw := float(debug_cinema.get("sun_warmth", 0.0))
		if absf(sw) > 0.005:
			sun.light_color = sun.light_color.lerp(Color("#ff9b3d") if sw > 0.0 else Color("#c9e5ff"), absf(sw) * 0.75)
		var st := float(debug_cinema.get("shadow_tint", 0.0))
		if absf(st) > 0.005:
			var sh_col := Color("#234f6e") if st < 0.0 else Color("#8a5d42")
			env.ambient_light_color = env.ambient_light_color.lerp(sh_col, absf(st) * 0.65)
			sky_mat.sky_top_color = sky_mat.sky_top_color.lerp(sh_col, absf(st) * 0.45)
		var s_rim := float(debug_cinema.get("skin_rim", 0.42))
		var f_rim := float(debug_cinema.get("feather_rim", 0.78))
		var r_tint := float(debug_cinema.get("rim_tint", 0.60))
		var s_sss := float(debug_cinema.get("skin_sss", 0.34))
		var f_bl := float(debug_cinema.get("feather_backlight", 1.0))
		RexRig.apply_cinematic(s_rim, f_rim, r_tint, s_sss, f_bl)
		Models.apply_cinematic(s_rim, r_tint, s_sss)
		if bool(debug_cinema.get("wet_override_on", false)):
			var w_ov := clampf(float(debug_cinema.get("wet_scale_sheen", 0.2)), 0.0, 1.0)
			RexRig.set_wetness(w_ov)
			if terrain_mat: terrain_mat.set_shader_parameter("wetness", w_ov)
			if flora: flora.weather(wind_pow, _wind_dir, w_ov)
		if flora:
			flora.set_leaf_glow(float(debug_cinema.get("fern_backlight", 1.0)))
		if terrain_mat:
			terrain_mat.set_shader_parameter("dapple_strength", float(debug_cinema.get("canopy_dapple", 0.42)))
		env.fog_aerial_perspective = float(debug_cinema.get("aerial_perspective", 0.55))
		env.fog_height_density = float(debug_cinema.get("height_fog", 0.06))
		env.fog_sun_scatter = float(debug_cinema.get("sun_scatter", 0.52))
		sky_mat.sky_energy_multiplier = float(debug_cinema.get("sky_energy", 1.12))
		if cam_attr:
			cam_attr.dof_blur_far_enabled = bool(debug_cinema.get("dof_enabled", false))
			cam_attr.dof_blur_far_distance = float(debug_cinema.get("dof_distance", 14.0))
			cam_attr.dof_blur_far_transition = float(debug_cinema.get("dof_transition", 18.0))
			cam_attr.dof_blur_amount = float(debug_cinema.get("dof_amount", 0.08))

func _ensure_player_view(s: float) -> void:
	if world == null: return
	if player_view != null and player_rig is RexRig and (player_rig as RexRig).outgrown(s, false):
		player_view.queue_free()
		player_view = null
		player_rig = null
	if player_view != null: return
	var S: Dictionary = Species.ALL.trex
	player_view = _build(S, { col = "#745c3e", pat = S.pat, milky = false, scale = s })
	player_rig = player_view.get_meta("rig") if player_view.has_meta("rig") else null
	if player_rig != null:
		var u := Models.u_of(player_view)
		if u.has("jaw") and u.jaw is Node3D:
			var pr := Models.build_prey(S.sz * M * .12)
			pr.position = Vector3(u.hl * .9, -u.hl * .25, 0)
			pr.visible = false
			(u.jaw as Node3D).add_child(pr)
			player_rig.prey = pr
	world.add_child(player_view)
	if _p_ent == null:
		_p_ent = Ent.new()
		_p_ent.id = 999999
		_p_ent.sp = "trex"
		_p_ent.S = S
		_p_ent.tag = "player"

func _update_player_view(t: float, dt: float, body_y: float, tumble_arc: float, held: Ent) -> void:
	var p := sim.p
	var s := sim.p_scale()
	var show_body := _tp_blend > 0.12 and sim.mode == "play" and egg == null
	if not show_body:
		if player_view: player_view.visible = false
		return
	_ensure_player_view(s)
	if player_view == null: return
	player_view.visible = true
	_p_ent.x = p.x
	_p_ent.y = p.y
	_p_ent.dir = p.dir
	_p_ent.scale = s
	_p_ent.moving = (p.moving or p.swimming) and held == null and not p.asleep and p.tumble_t <= 0.0
	_p_ent.running = p.sprint or p.swimming
	_p_ent.creep = p.crouch
	_p_ent.carrying = p.meat > 0.0
	_p_ent.hurt_t = sim.last_hurt
	_p_ent.act = "rest" if p.asleep else ("drink" if p.drinking else ("sniff" if p.sniffing > sim.time else ("feed" if p.eating != null else "")))
	if p.nuzzle_t > 0.0:
		_p_ent.cuddle = sim.time + p.nuzzle_t
		_p_ent.nuzzle_start = sim.time - (p.nuzzle_dur - p.nuzzle_t)
	else:
		_p_ent.cuddle = 0.0
	var rig := player_rig
	var look_pt := Vector2(p.x + cos(p.yaw) * 14.0, p.y + sin(p.yaw) * 14.0)
	if rig is RexRig:
		var rex := rig as RexRig
		if p.tumble_t > 0.0 and not _p_tumbling:
			_p_tumbling = true
			if rex.ap.has_animation("stumble"):
				rex._once("stumble", 0.06, 1.15)
		elif p.tumble_t <= 0.0:
			_p_tumbling = false
		if sim.last_atk_t > 0.0 and sim.last_atk_t != _p_atk_seen:
			_p_atk_seen = sim.last_atk_t
			var clip_n := "tail_swipe" if sim.last_atk_kind == "tail" else ("headbutt" if sim.last_atk_kind == "claw" else "bite")
			rex._once(clip_n, 0.08, 1.25)
		rex.drive(_p_ent, sim.time, look_pt, 0.0 if sim.mode == "pause" else dt)
		var swim_wob := (sin(t * 6.2) * (0.18 if p.moving else 0.08)) if (p.swimming and not reduced) else 0.0
		var swim_pitch := (0.22 if not p.submerged else -0.18) if p.swimming else 0.0
		var has_stumble := rex.ap.has_animation("stumble")
		var roll_e := rex.roll + swim_wob + (tumble_arc * (0.34 if has_stumble else 0.85) * p.tumble_dir if not reduced else 0.0)
		var pitch_e := swim_pitch + (-tumble_arc * (0.10 if has_stumble else 0.25) if not reduced else 0.0)
		var pos := Vector3(p.x * M, body_y, p.y * M)
		if held != null and held.view != null:
			var u := Models.u_of(held.view)
			var jaw: Node3D = u.jaw
			pos = jaw.to_global(Vector3(u.hl * .78, -u.hh * .58, 0))
		player_view.transform = Transform3D(Basis.from_euler(Vector3(roll_e, -p.dir, pitch_e)).scaled(Vector3.ONE * s), pos)
		if rig.prey: rig.prey.visible = p.meat > 0.0
	elif rig != null:
		Models.pose_rig(rig, t, (2.0 if _p_ent.running else 1.0) if _p_ent.moving else 0.0, _p_ent.id, _rest9)
		player_view.transform = Transform3D(Basis.from_euler(Vector3(0.0, -p.dir, 0.0)).scaled(Vector3.ONE * s), Vector3(p.x * M, body_y, p.y * M))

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
		if p.asleep:
			lid_k = minf(1.0, lid_k + dt * 1.25)
		else:
			lid_k = maxf(0.0, lid_k - dt * 1.65)
	var tumble_arc := sin(clampf(1.0 - p.tumble_t / 0.85, 0.0, 1.0) * PI) if p.tumble_t > 0.0 else 0.0
	var dip_to := -.3 if p.busy != null else -.45 if p.eating else -.6 if p.drinking else -.7 if p.asleep else 0.0
	if tumble_arc > 0.0: dip_to = minf(dip_to, -0.56 * tumble_arc)
	if not egg and p.hp > 0: cam_dip += (dip_to - cam_dip) * minf(1, dt * (9.0 if tumble_arc > 0.0 else 5.0))
	var chew := sin(t * 9) * .03 if p.eating or p.drinking else 0.0
	var bob_k := .016 if sim.stage() == 0 else .012
	var eye := maxf(.09, eye0 * (.55 if p.crouch else 1.0) * (1 + cam_dip)) + (sin(p.bob) * Lm * bob_k if p.moving and not reduced else 0.0) - (Lm * .08 if p.sniffing > sim.time else 0.0)
	var raw_gy := stand_at(p.x, p.y)
	if not _cam_gy_ok or absf(raw_gy - _cam_gy) > 3.5:
		_cam_gy = raw_gy
		_cam_gy_ok = true
	else:
		_cam_gy = lerpf(_cam_gy, raw_gy, 1.0 - exp(-dt * 12.0))
	var gy := _cam_gy
	var cam_y := gy + eye
	if p.submerged:
		cam_y = minf(-0.16, gy + eye) + (sin(t * 5.2) * 0.018 if not reduced else 0.0)
	elif p.swimming:
		cam_y = 0.085 + (sin(t * 4.6) * 0.024 if not reduced else 0.0)
	elif sim.in_water(p.x, p.y):
		cam_y = maxf(0.11, gy + eye)
	var cp := Vector3(p.x * M, cam_y, p.y * M)
	var held: Ent = sim.carry.by if sim.carry != null else null
	held_k = minf(1, held_k + dt * 9) if held else 0.0
	if held and held.view:
		var u := Models.u_of(held.view)
		var jaw: Node3D = u.jaw
		var at := jaw.to_global(Vector3(u.hl * .8, -u.hh * .55, 0))
		at.y -= Lm * .12
		cp = cp.lerp(at, held_k)

	# Smooth first-person strike camera cue (bite / headbutt / tail)
	var atk_fwd := 0.0
	var atk_pitch := 0.0
	var atk_yaw := 0.0
	var atk_roll := 0.0
	var atk_fov := 0.0
	if _atk_t > 0.0:
		_atk_t += dt
		if _atk_t >= _atk_dur:
			_atk_t = 0.0
		else:
			var u := clampf(_atk_t / _atk_dur, 0.0, 1.0)
			var k_red := 0.22 if reduced else 1.0
			# Anticipation (0..0.22) -> snappy lunge peak (0.22..0.46) -> smooth eased follow-through (0.46..1.0)
			var env_a := -sin(u / 0.22 * PI) * 0.28 if u < 0.22 else (sin((u - 0.22) / 0.78 * PI) * pow(1.0 - (u - 0.22) / 0.78, 0.55))
			match _atk_kind:
				"bite":
					atk_fwd = env_a * clampf(Lm * 0.075, 0.04, 0.34) * k_red
					atk_pitch = -env_a * 0.068 * k_red
					atk_fov = -maxf(0.0, env_a) * 3.6 * (0.0 if reduced else 1.0)
				"claw":
					atk_fwd = env_a * clampf(Lm * 0.085, 0.045, 0.38) * k_red   # chin tucked, the whole body behind it
					atk_pitch = -env_a * 0.15 * k_red
					atk_roll = env_a * 0.03 * k_red
				"tail":
					atk_yaw = env_a * 0.135 * k_red
					atk_roll = -env_a * 0.11 * k_red
					atk_fwd = -maxf(0.0, env_a) * clampf(Lm * 0.03, 0.02, 0.14) * k_red

	# Trauma-squared smooth multi-frequency sine camera shake (replaces harsh randf static)
	trauma = maxf(0.0, trauma - dt * 1.65)
	_shake_t += dt
	var eff_trauma := clampf(maxf(trauma, sim.shake * 0.85), 0.0, 1.0)
	var shake_mag := eff_trauma * eff_trauma
	var sh_pitch := 0.0
	var sh_yaw := 0.0
	var sh_roll := 0.0
	if shake_mag > 0.0001 and not reduced:
		var sx := sin(_shake_t * 29.0) * 0.6 + sin(_shake_t * 43.0) * 0.4
		var sy := sin(_shake_t * 37.0 + 1.3) * 0.6 + sin(_shake_t * 53.0) * 0.4
		var sr := sin(_shake_t * 23.0 + 2.7)
		var pos_amp := clampf(Lm * 0.042, 0.022, 0.15) * shake_mag
		cp.x += sx * pos_amp
		cp.y += sy * pos_amp
		sh_pitch = sy * 0.024 * shake_mag
		sh_yaw = sx * 0.020 * shake_mag
		sh_roll = sr * 0.040 * shake_mag

	var tumble_pitch := -tumble_arc * (0.08 if reduced else 0.22)
	var tumble_roll := (tumble_arc * 0.42 * p.tumble_dir) if not reduced else 0.0
	var nuz_fwd := 0.0
	var nuz_pitch := 0.0
	var nuz_yaw := 0.0
	var nuz_roll := 0.0
	if p.nuzzle_t > 0.0:
		var nu := clampf(1.0 - p.nuzzle_t / maxf(0.1, p.nuzzle_dur), 0.0, 1.0)
		var nenv := smoothstep(0.0, 0.24, nu) * smoothstep(1.0, 0.72, nu)
		var k_red := 0.28 if reduced else 1.0
		nuz_fwd = nenv * clampf(Lm * 0.14, 0.06, 0.45) * k_red
		nuz_pitch = -nenv * 0.09 * k_red
		nuz_yaw = sin(nu * PI * 3.0) * 0.12 * nenv * p.nuzzle_dir * k_red
		nuz_roll = (0.14 * p.nuzzle_dir + sin(nu * PI * 3.0) * 0.10) * nenv * k_red
	var waddle_roll := (cos(p.bob * 0.5) * (0.018 if p.sprint else 0.011)) if (sim.stage() == 0 and p.moving and p.tumble_t <= 0.0 and not reduced) else 0.0
	var yaw_eff := p.yaw + atk_yaw + sh_yaw + nuz_yaw
	var pt := clampf(p.pitch + chew + atk_pitch + sh_pitch + tumble_pitch + nuz_pitch, -1.45, 1.45)
	var cpt := cos(pt)
	var look_dir := Vector3(cos(yaw_eff) * cpt, sin(pt), sin(yaw_eff) * cpt)
	if absf(atk_fwd + nuz_fwd) > 0.0001:
		cp += Vector3(cos(p.yaw), 0.0, sin(p.yaw)) * (atk_fwd + nuz_fwd)

	# Third-person RDR2 / Stray orbit camera + animated player Tyrannosaur body
	var want_tp := 1.0 if (p.third_person and mode == "play" and egg == null) else 0.0
	if want_tp == 0.0 and mode != "play":
		_tp_blend = 0.0
		_tp_init = false
	else:
		_tp_blend = lerpf(_tp_blend, want_tp, minf(1.0, dt * 5.0))
		if absf(_tp_blend - want_tp) < 0.005: _tp_blend = want_tp
	var body_y := gy
	if p.submerged:
		body_y = minf(-0.24, raw_gy)
	elif p.swimming:
		body_y = -Lm * 0.24 + (sin(t * 4.8) * 0.025 if not reduced else 0.0)
	_update_player_view(t, dt, body_y, tumble_arc, held)

	var fp_pos := cp
	var fp_look := cp + look_dir
	var final_pos := fp_pos
	var final_look := fp_look
	if _tp_blend > 0.001:
		var tp_pitch := clampf(p.pitch + sh_pitch * 0.7, -0.58, 0.72)
		var tp_fwd := Vector3(cos(yaw_eff) * cos(tp_pitch), sin(tp_pitch), sin(yaw_eff) * cos(tp_pitch))
		var tp_right := Vector3(-sin(yaw_eff), 0.0, cos(yaw_eff))
		var pivot := Vector3(p.x * M, body_y + Lm * (0.24 if p.crouch else 0.30), p.y * M)
		if held != null and held.view != null:
			var u := Models.u_of(held.view)
			pivot = (u.jaw as Node3D).to_global(Vector3(u.hl * .78, -u.hh * .4, 0))
		var base_dist := clampf(Lm * 1.65, 2.05, 12.2)
		if held != null: base_dist = maxf(base_dist, 4.4)
		elif p.sprint: base_dist *= 1.12
		elif p.crouch or p.nuzzle_t > 0.0: base_dist *= 0.86
		var want_pos := pivot - tp_fwd * base_dist + tp_right * (Lm * 0.14)
		var cam_floor := stand_at(want_pos.x / M, want_pos.z / M) + 0.24
		if not p.submerged:
			cam_floor = maxf(cam_floor, 0.18)
		else:
			want_pos.y = minf(want_pos.y, -0.14)
		if not p.submerged:
			want_pos.y = maxf(want_pos.y, cam_floor)
		var want_look := pivot + Vector3(cos(yaw_eff), 0.0, sin(yaw_eff)) * (Lm * 0.45) + Vector3.UP * (Lm * 0.04)
		if not _tp_init or _tp_pos.distance_to(want_pos) > 12.0:
			_tp_pos = want_pos
			_tp_look = want_look
			_tp_init = true
		else:
			var sk := 1.0 - exp(-dt * 12.0)
			_tp_pos = _tp_pos.lerp(want_pos, sk)
			_tp_look = _tp_look.lerp(want_look, sk)
		final_pos = fp_pos.lerp(_tp_pos, _tp_blend)
		final_look = fp_look.lerp(_tp_look, _tp_blend)
	cam.look_at_from_position(final_pos, final_look, Vector3.UP)
	var sway := sin(t * 5) * .012 if p.winded and not reduced else 0.0
	var fp_roll := (sim.roll + sway + sh_roll + atk_roll + tumble_roll + waddle_roll + nuz_roll) if not reduced else (atk_roll + nuz_roll)
	var tot_roll := lerpf(fp_roll, sh_roll * 0.5, _tp_blend)
	if absf(tot_roll) > 0.0001: cam.rotate_object_local(Vector3(0, 0, 1), tot_roll)
	var want := 75.0 + (4.0 if p.sprint and not reduced else 0.0) - (sim.punch * 6.0 * (1.0 - _tp_blend * 0.65) if not reduced else 0.0) + atk_fov * (1.0 - _tp_blend * 0.5)
	fov += (want - fov) * minf(1, dt * 14)
	cam.fov = fov

	for i in chunks.size(): chunks[i].visible = chunk_c[i].distance_to(Vector2(final_pos.x, final_pos.z)) < _chunk_dist
	if flora: flora.follow(final_pos)
	var ev: Array[Node3D] = nest_view.get_meta("eggs")
	for i in ev.size(): ev[i].visible = i < int(sim.F.get("eggs", 0))
	mouthful.visible = p.meat > 0 and _tp_blend < 0.25
	if p.meat > 0:
		mouthful.position = Vector3(0, -.3, -.62)
		mouthful.scale = Vector3.ONE * .62
		mouthful.rotation.y = .3 + (sin(p.bob) * .06 if p.moving else 0.0)

	frame_n += 1
	# Amortize mass new animal instantiations (up to MAX_SPAWNS_PER_FRAME closest per frame) to eliminate herd pop-in hitches
	var pending: Array = []
	for e in sim.ents:
		if e.dead:
			drop_view(e)
		elif e.view != null:
			draw_ent(e, t, dt)
		else:
			var d := Sim.dist(e, p)
			var vd: float = e.S.get("view", 1000.0) if not e.S.is_empty() else 900.0
			if d <= vd:
				pending.append([d, e])
	if not pending.is_empty():
		if pending.size() > MAX_SPAWNS_PER_FRAME:
			pending.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var lim := mini(pending.size(), MAX_SPAWNS_PER_FRAME)
		for i in lim:
			draw_ent(pending[i][1] as Ent, t, dt)

	_scene_light(dt)
	var so := clampf((sim.sniff_t - sim.time) / 3, 0, 1) * .95
	if sniff_mat:
		sniff_mat.set_shader_parameter("opacity", so)
		sniff_mat.set_shader_parameter("wind_dir", _wind_dir)
	if sniff_mi:
		sniff_mi.position.y = maxf(0, 9 - (sim.sniff_t - sim.time)) * .025
		sniff_mi.visible = so > .01
	if rain:
		rain.visible = wet_k > .03
		if rain.visible and rain_mat:
			rain_mat.set_shader_parameter("rain_intensity", wet_k)
			rain_mat.set_shader_parameter("wind_vec", _wind_dir * (0.9 + wet_k * 0.9))
	for k: String in prints:
		var mi: MultiMeshInstance3D = prints[k]
		(mi.material_override as StandardMaterial3D).albedo_color.a = so
		mi.visible = mi.multimesh.visible_instance_count > 0 and so > .01
