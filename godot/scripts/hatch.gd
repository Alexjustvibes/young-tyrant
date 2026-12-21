class_name Egg
extends RefCounted
## The egg you hatch from, seen from the inside. Each push opens it a little more; the last one breaks it.

static var _shell_tex: ImageTexture = null

var group: Node3D
var n := 0
var t := 0.0
var glow := 0.2
var gone := false
var beat := 0.0
var inside: StandardMaterial3D
var crack: MeshInstance3D
var crack_tris := PackedVector3Array()
var crack_cols := PackedColorArray()
var fly: Array[Dictionary] = []
var _play: Callable

## at: where you are (metres), yaw: where you face, eye_h: eye height in metres, play: the sound hook
func _init(at: Vector3, yaw: float, eye_h: float, play: Callable) -> void:
	_play = play
	var r := maxf(.16, eye_h * .62)
	inside = StandardMaterial3D.new()   # daylight through the shell: it glows, it is not lit
	inside.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	inside.albedo_texture = shell_texture()
	inside.albedo_color = Color(.5, .5, .5)
	inside.cull_mode = BaseMaterial3D.CULL_FRONT
	inside.disable_fog = true
	group = Models.build_shell(r, inside)
	group.position = at + Vector3(0, eye_h * .62, 0)
	# jagged luminous cracks of daylight ahead of you: warm amber-gold halo + blazing #fff5d6 core
	var c_core := Color("#fff5d6")
	var c_halo := Color("#ffae3e")
	var c_edge := Color("#e06e18")
	var strip := func(az: float, el: float, dz: float, cnt: int, w: float) -> void:
		var a := az
		var e := el
		var L: Array[Vector3] = []
		for i in cnt + 1:
			L.append(Vector3(a, e, w * sin(PI * minf(.97, (i + .25) / (cnt + .4)))))
			a += dz * (.6 + randf() * .8)
			e += (-1.0 if randf() < .3 else 1.0) * (1.0 if i % 2 else -1.0) * (.014 + randf() * .072)
		var pt := func(az2: float, el2: float, rad_k: float) -> Vector3:
			var y := yaw + az2
			var c := cos(el2) * r * rad_k
			return Vector3(cos(y) * c, sin(el2) * r * (rad_k * 1.28), sin(y) * c)
		for i in cnt:
			var A := L[i]
			var B := L[i + 1]
			var hw_a := A.z * 2.35
			var hw_b := B.z * 2.35
			# outer warm amber-gold halo ribbon (slightly closer to shell to avoid z-fighting)
			var h_p: Vector3 = pt.call(A.x, A.y - hw_a, 0.874)
			var h_q: Vector3 = pt.call(A.x, A.y + hw_a, 0.874)
			var h_s: Vector3 = pt.call(B.x, B.y - hw_b, 0.874)
			var h_u: Vector3 = pt.call(B.x, B.y + hw_b, 0.874)
			var h_m0: Vector3 = pt.call(A.x, A.y, 0.872)
			var h_m1: Vector3 = pt.call(B.x, B.y, 0.872)
			crack_tris.append_array([h_p, h_m0, h_s, h_s, h_m0, h_m1])
			crack_cols.append_array([c_edge, c_halo, c_edge, c_edge, c_halo, c_halo])
			crack_tris.append_array([h_m0, h_q, h_m1, h_m1, h_q, h_u])
			crack_cols.append_array([c_halo, c_edge, c_halo, c_halo, c_edge, c_edge])
			# bright #fff5d6 daylight core ribbon slightly in front of halo
			var p: Vector3 = pt.call(A.x, A.y - A.z, 0.856)
			var q: Vector3 = pt.call(A.x, A.y + A.z, 0.856)
			var s: Vector3 = pt.call(B.x, B.y - B.z, 0.856)
			var u: Vector3 = pt.call(B.x, B.y + B.z, 0.856)
			crack_tris.append_array([p, q, s, s, q, u])
			crack_cols.append_array([c_core, c_core, c_core, c_core, c_core, c_core])
	strip.call(-.56, .14, .085, 14, .011)
	strip.call(.04, .21, .052, 7, .0065)
	strip.call(-.14, .06, -.052, 7, .0055)
	strip.call(.22, .11, .048, 5, .005)
	crack = MeshInstance3D.new()
	var cm := StandardMaterial3D.new()
	cm.vertex_color_use_as_albedo = true
	cm.vertex_color_is_srgb = true
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.disable_fog = true
	crack.material_override = cm
	crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(crack)

func crack_to(k: float) -> void:
	# each crack segment contributes 3 quads (18 verts: 2 halo + 1 bright core)
	var segs := roundi(crack_tris.size() / 18.0 * k)
	if segs <= 0:
		crack.mesh = null
		return
	var vcount := segs * 18
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = crack_tris.slice(0, vcount)
	arr[Mesh.ARRAY_COLOR] = crack_cols.slice(0, vcount)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	crack.mesh = m

func shards() -> Array[Node3D]: return group.get_meta("shards")

## chips(world_position) throws a few flakes. Returns true when you are out.
func push(chips: Callable) -> bool:
	if n >= 5: return false
	n += 1
	_play.call("snap", 0.0, .5 + n * .1)
	glow = .32 + n * .11
	crack_to(minf(1, n / 3.0))
	var sh := shards()
	for j in n + 1:
		var q := sh[(n * 2 + j) % mini(sh.size(), 9)]
		if q.get_meta("off", false): continue
		chips.call(q.global_position)
		if n > 2: pop(q, 1.0)
		else: q.position += (q.get_meta("dir") as Vector3) * .012
	if n < 5: return false
	crack.visible = false
	for q in sh:
		if not q.get_meta("off", false): pop(q, 1.4)
	_play.call("rustle", 0.0, .6)
	return true

func pop(q: Node3D, k: float) -> void:
	q.set_meta("off", true)
	var d: Vector3 = q.get_meta("dir")
	fly.append({ q = q, v = Vector3(d.x * 1.1 * k, (maxf(0, d.y) * 1.2 + .5) * k, d.z * 1.1 * k), r = randf() * 6 - 3, t = 0.0 })

func step(dt: float) -> void:
	t += dt
	beat += dt
	if beat > 1.15 and n < 5:
		beat = 0
		_play.call("heart", 0.0, 1.0)
		glow = maxf(glow, .44)
	glow += ((.17 + n * .085) - glow) * minf(1, dt * 3)
	var k := glow * 1.9
	inside.albedo_color = Color(k, k * .92, k * .84)
	var done := true
	for f in fly:
		f.t += dt
		f.v.y -= 5 * dt
		var q: Node3D = f.q
		q.position += f.v * dt
		q.rotation.x += f.r * dt
		q.rotation.z += f.r * dt
		if f.t > 1: q.visible = false
		if f.t <= 1.1: done = false
	if n >= 5 and done: gone = true

## Crisp 512x512 organic translucent eggshell texture: sunlit warm upper dome, soft mineral mottling & branching capillaries.
static func shell_texture() -> ImageTexture:
	if _shell_tex: return _shell_tex
	var S := 512
	var data := PackedByteArray()
	data.resize(S * S * 4)
	# 5-stop luminous sunlit eggshell gradient (crown glow -> amber -> ochre -> shadow umber -> nest dark)
	var stop_f: Array[float] = [0.0, 0.22, 0.48, 0.76, 1.0]
	var stop_c: Array[Color] = [
		Color("#fff0be"),
		Color("#f0b86c"),
		Color("#c47036"),
		Color("#6d3118"),
		Color("#240e07"),
	]
	for y in S:
		var f := float(y) / float(S - 1)
		var c := stop_c[0]
		for i in 4:
			if f >= stop_f[i] and f <= stop_f[i + 1]:
				var u := (f - stop_f[i]) / (stop_f[i + 1] - stop_f[i])
				c = stop_c[i].lerp(stop_c[i + 1], u * u * (3.0 - 2.0 * u))
				break
		var r8 := int(c.r * 255.0)
		var g8 := int(c.g * 255.0)
		var b8 := int(c.b * 255.0)
		var row := y * S * 4
		for x in S:
			# subtle horizontal/vertical organic shell variation
			var wave := int(sin(float(x) * 0.049 + float(y) * 0.025) * 3.0)
			var idx := row + x * 4
			data[idx] = clampi(r8 + wave, 0, 255)
			data[idx + 1] = clampi(g8 + wave, 0, 255)
			data[idx + 2] = clampi(b8 + (wave >> 1), 0, 255)
			data[idx + 3] = 255

	# fast alpha-blended soft disc stamp directly into the PackedByteArray
	var blend_disc := func(cx: float, cy: float, rad: float, tr: float, tg: float, tb: float, alpha: float) -> void:
		var ri := ceili(rad)
		var r2 := rad * rad
		var inv_r2 := 1.0 / maxf(1.0, r2)
		var y0 := maxi(0, int(cy) - ri)
		var y1 := mini(S - 1, int(cy) + ri)
		var x0 := int(cx) - ri
		var x1 := int(cx) + ri
		for y in range(y0, y1 + 1):
			var dy := float(y) - cy
			var dy2 := dy * dy
			var row := y * S * 4
			for x in range(x0, x1 + 1):
				var dx := float(x) - cx
				var d2 := dx * dx + dy2
				if d2 >= r2: continue
				var fall := 1.0 - d2 * inv_r2
				var a := alpha * fall * fall
				var ia := 1.0 - a
				var idx := row + posmod(x, S) * 4
				data[idx] = int(data[idx] * ia + tr * a)
				data[idx + 1] = int(data[idx + 1] * ia + tg * a)
				data[idx + 2] = int(data[idx + 2] * ia + tb * a)

	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# warm sunlit thin-shell mottles & softer mineral blotches across the shell
	for i in 165:
		var cx := rng.randf() * S
		var cy := rng.randf() * S
		var r := 6.0 + rng.randf() * 26.0
		if i % 2 == 0:
			# glowing sunlit thin spot (stronger near upper dome)
			var boost := 1.0 - (cy / float(S)) * 0.55
			blend_disc.call(cx, cy, r, 255.0, 224.0, 152.0, 0.12 * boost)
		else:
			# darker organic mineral shell mottle
			blend_disc.call(cx, cy, r, 62.0, 26.0, 10.0, 0.11)
	# fine eggshell calcium pores & speckles for tactile close-up crispness
	for i in 280:
		var cx := rng.randf() * S
		var cy := rng.randf() * S
		var r := 1.4 + rng.randf() * 3.2
		if i % 3 == 0:
			blend_disc.call(cx, cy, r, 255.0, 238.0, 190.0, 0.14)
		else:
			blend_disc.call(cx, cy, r, 58.0, 24.0, 11.0, 0.14)

	# fine organic branching blood-vessel silhouettes rising from bottom toward sunlit upper dome
	var vein := func(self_ref: Callable, x: float, y: float, a: float, w: float, cnt: int, depth: int) -> void:
		for i in cnt:
			if w <= 0.65 or y < 14.0: return
			var step_l := 6.0 + w * 0.65
			var nx := x + cos(a) * step_l
			var ny := y + sin(a) * step_l
			var alpha := minf(0.58, 0.16 + w * 0.055)
			var vr := lerpf(130.0, 74.0, minf(1.0, w / 6.0))
			var vg := lerpf(32.0, 14.0, minf(1.0, w / 6.0))
			var vb := lerpf(16.0, 8.0, minf(1.0, w / 6.0))
			var dots := maxi(3, int(step_l * 0.75))
			var rr := maxf(0.85, w * 0.36)
			for k in dots:
				var u := float(k) / float(dots)
				blend_disc.call(lerpf(x, nx, u), lerpf(y, ny, u), rr, vr, vg, vb, alpha)
			x = nx
			y = ny
			a += (rng.randf() - 0.5) * 0.44
			# gently guide veins upward toward the sunlit top without curling straight back down
			a = lerpf(a, -PI * 0.5, 0.03)
			w *= 0.96
			if depth < 3 and w > 1.3 and rng.randf() < 0.14:
				var fork := -0.58 if rng.randf() < 0.5 else 0.58
				self_ref.call(self_ref, x, y, a + fork, w * 0.62, int((cnt - i) * 0.75), depth + 1)
	for i in 12:
		var start_x := float(i) / 12.0 * S + rng.randf() * 28.0
		var start_a := -PI * 0.5 + (rng.randf() - 0.5) * 0.45
		vein.call(vein, start_x, float(S) + 4.0, start_a, 7.2, 54, 0)

	var img := Image.create_from_data(S, S, false, Image.FORMAT_RGBA8, data)
	img.generate_mipmaps()
	_shell_tex = ImageTexture.create_from_image(img)
	return _shell_tex
