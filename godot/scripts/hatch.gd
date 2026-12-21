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
	# cracks of daylight ahead of you; crack_to(0..1) opens them
	var strip := func(az: float, el: float, dz: float, cnt: int, w: float) -> void:
		var a := az
		var e := el
		var L: Array[Vector3] = []
		for i in cnt + 1:
			L.append(Vector3(a, e, w * sin(PI * minf(.97, (i + .25) / (cnt + .4)))))
			a += dz * (.6 + randf() * .8)
			e += (-1.0 if randf() < .3 else 1.0) * (1.0 if i % 2 else -1.0) * (.015 + randf() * .075)
		var pt := func(az2: float, el2: float) -> Vector3:
			var y := yaw + az2
			var c := cos(el2) * r * .86
			return Vector3(cos(y) * c, sin(el2) * r * 1.1, sin(y) * c)
		for i in cnt:
			var A := L[i]
			var B := L[i + 1]
			var p: Vector3 = pt.call(A.x, A.y - A.z)
			var q: Vector3 = pt.call(A.x, A.y + A.z)
			var s: Vector3 = pt.call(B.x, B.y - B.z)
			var u: Vector3 = pt.call(B.x, B.y + B.z)
			crack_tris.append_array([p, q, s, s, q, u])
	strip.call(-.55, .14, .085, 14, .011)
	strip.call(.05, .2, .05, 6, .006)
	strip.call(-.12, .06, -.05, 6, .005)
	crack = MeshInstance3D.new()
	var cm := StandardMaterial3D.new()
	cm.albedo_color = Color("#fff3d0")
	cm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	cm.cull_mode = BaseMaterial3D.CULL_DISABLED
	cm.disable_fog = true
	crack.material_override = cm
	crack.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(crack)

func crack_to(k: float) -> void:
	var quads := roundi(crack_tris.size() / 6.0 * k)
	if quads <= 0:
		crack.mesh = null
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = crack_tris.slice(0, quads * 6)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	crack.mesh = m

func shards() -> Array[Node3D]: return group.get_meta("shards")

## chips(world_position) throws a few flakes. Returns true when you are out.
func push(chips: Callable) -> bool:
	if n >= 5: return false
	n += 1
	_play.call("snap", 0.0, .5 + n * .1)
	glow = .3 + n * .1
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
		glow = maxf(glow, .42)
	glow += ((.16 + n * .08) - glow) * minf(1, dt * 3)
	var k := glow * 1.9
	inside.albedo_color = Color(k, k * .92, k * .85)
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

## the inside of the shell with daylight through it: warm at the top, veins rising from below
static func shell_texture() -> ImageTexture:
	if _shell_tex: return _shell_tex
	var S := 256
	var img := Image.create(S, S, false, Image.FORMAT_RGBA8)
	var stops := [[0.0, Color("#f0b878")], [.35, Color("#c98448")], [.7, Color("#7a4420")], [1.0, Color("#341a0c")]]
	for y in S:
		var f := float(y) / (S - 1)
		var c: Color = stops[0][1]
		for i in 3:
			if f >= stops[i][0] and f <= stops[i + 1][0]:
				c = (stops[i][1] as Color).lerp(stops[i + 1][1], (f - stops[i][0]) / (stops[i + 1][0] - stops[i][0]))
		img.fill_rect(Rect2i(0, y, S, 1), c)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 90:   # soft blotches
		var cx := rng.randf() * S
		var cy := rng.randf() * S
		var r := 3 + rng.randf() * 17
		var tint := Color(1, .84, .59, .06) if i % 2 else Color(.27, .12, .04, .06)
		for y in range(maxi(0, int(cy - r)), mini(S, int(cy + r) + 1)):
			for x in range(int(cx - r), int(cx + r) + 1):
				if (x - cx) * (x - cx) + (y - cy) * (y - cy) > r * r: continue
				var X := posmod(x, S)
				img.set_pixel(X, y, img.get_pixel(X, y).blend(tint))
	var vein := func(self_ref: Callable, x: float, y: float, a: float, w: float, cnt: int) -> void:
		for i in cnt:
			if w <= .5: return
			var X := x + cos(a) * 7.5
			var Y := y + sin(a) * 7.5
			var col := Color(.43, .1, .05, minf(.75, .25 + w * .1))
			for k in 6:
				var px := lerpf(x, X, k / 5.0)
				var py := lerpf(y, Y, k / 5.0)
				var rr := maxf(.5, w * .25)
				for dy in range(-ceili(rr), ceili(rr) + 1):
					for dx in range(-ceili(rr), ceili(rr) + 1):
						if dx * dx + dy * dy > rr * rr: continue
						var qx := posmod(int(px) + dx, S)
						var qy := int(py) + dy
						if qy < 0 or qy >= S: continue
						img.set_pixel(qx, qy, img.get_pixel(qx, qy).blend(col))
			x = X
			y = Y
			a += (rng.randf() - .5) * .6
			w *= .955
			if rng.randf() < .16: self_ref.call(self_ref, x, y, a + (-.7 if rng.randf() < .5 else .7), w * .6, cnt - i)
	for i in 9: vein.call(vein, i / 9.0 * S + rng.randf() * 15, S, -PI / 2 + (rng.randf() - .5) * .5, 6.0, 34)
	_shell_tex = ImageTexture.create_from_image(img)
	return _shell_tex
