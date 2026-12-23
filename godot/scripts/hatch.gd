class_name Egg
extends RefCounted
## The egg you hatch from, seen from the inside: a dim amber membrane full of blood vessels, brighter where it breaks.
## Each push spreads the cracks and knocks out more of the shell; the last one bursts it into solid pieces
## that land on the ground and stay there.

const TALL := 1.28   # an egg is taller than it is wide

var group: Node3D        # the closed shell and the light inside it; removed once you are out
var pieces: Node3D       # what is left of it, lying in the nest. The view keeps this
var n := 0
var t := 0.0
var gone := false
var beat := 0.0
var glow := 0.0
var mat: ShaderMaterial
var holes: Array[Vector4] = []
var broken := 0.0        # how far the breaks have run, 0 to 1
var beams: Array[MeshInstance3D] = []
var fly: Array[Dictionary] = []
var _r := .2
var _nest := Vector3.ZERO  # the middle of the nest, on the ground
var _play: Callable

# where each push lets the light in: right, up and size, as laid out in build_egg_textures.py
const BREAKS := [
	[Vector3(.08, -.06, .045)],
	[Vector3(.50, .27, .105)],
	[Vector3(-.55, -.24, .125)],
	[Vector3(-.20, .33, .215), Vector3(.46, -.34, .095)],
]

const BEAM := "shader_type spatial;
render_mode unshaded, blend_add, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled;
uniform float power = 0.0;
varying vec3 at;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float ns(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1,0)), f.x), mix(h(i + vec2(0,1)), h(i + vec2(1,1)), f.x), f.y); }
void vertex() { at = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float rim = pow(abs(dot(NORMAL, VIEW)), 2.6);                    // soft sides
	float along = smoothstep(0.0, .06, UV.y) * pow(1.0 - UV.y, 1.5);
	float dust = .62 + .38 * ns(vec2(UV.x * 9.0, UV.y * 2.0 - TIME * .05));
	ALBEDO = vec3(1.0, .80, .50) * rim * along * dust * power;
}"

## at: where you are (metres), yaw: where you face, eye_h: eye height in metres, play: the sound hook
func _init(at: Vector3, yaw: float, eye_h: float, play: Callable) -> void:
	_play = play
	_r = maxf(.16, eye_h * .62)
	_nest = at
	group = Node3D.new()
	group.position = at + Vector3(0, eye_h * .62, 0)
	group.rotation.y = -yaw   # +x is straight ahead of you
	mat = ShaderMaterial.new()
	mat.shader = load("res://assets/egg/inside.gdshader")
	mat.set_shader_parameter("inside", load("res://assets/egg/inside.png"))
	mat.set_shader_parameter("breaks", load("res://assets/egg/breaks.png"))
	var ball := SphereMesh.new()
	ball.radius = _r
	ball.height = _r * 2
	ball.radial_segments = 48
	ball.rings = 24
	var mi := MeshInstance3D.new()
	mi.mesh = ball
	mi.scale.y = TALL
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(mi)
	pieces = Node3D.new()

## chips(world_position) throws a few flakes. Returns true when you are out.
func push(chips: Callable) -> bool:
	if n >= 5: return false
	n += 1
	_play.call("snap", 0.0, .5 + n * .1)
	if n < 5:
		for h: Vector3 in BREAKS[n - 1]:
			var out := Vector2(h.x, h.y).length()
			var k := sqrt(1.0 - out * out / 4.0)
			var d := Vector3(1.0 - out * out / 2.0, h.y * k, h.x * k)
			holes.append(Vector4(d.x, d.y, d.z, h.z))
			_beam(d, h.z)
			chips.call(group.to_global(Vector3(d.x, d.y * TALL, d.z) * _r * .9))
		var list: Array = holes.duplicate()
		while list.size() < 8: list.append(Vector4.ZERO)
		mat.set_shader_parameter("holes", PackedVector4Array(list))
		mat.set_shader_parameter("hole_count", holes.size())
		return false
	group.visible = false
	_burst()
	_play.call("rustle", 0.0, .6)
	return true

func step(dt: float) -> void:
	t += dt
	beat += dt
	if beat > 1.15 and n < 5:   # you hear your heart; the light does not move with it
		beat = 0
		_play.call("heart", 0.0, 1.0)
	glow = lerpf(glow, .20 + n * .05, minf(1, dt * 1.2))
	broken = move_toward(broken, minf(1, n * .25), dt * .55)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("open", broken)
	for b in beams:
		var m: ShaderMaterial = b.material_override
		m.set_shader_parameter("power", lerpf(m.get_shader_parameter("power"), b.get_meta("full"), minf(1, dt * 3)))
	var done := true
	for f in fly:
		f.t += dt
		var u := clampf((f.t - f.wait) / f.dur, 0, 1)
		var from: Transform3D = f.a
		var to: Transform3D = f.b
		var q: Node3D = f.q
		var spin := 1.0 - pow(1.0 - u, 2.0)
		q.global_transform = Transform3D(Basis(from.basis.get_rotation_quaternion().slerp(to.basis.get_rotation_quaternion(), spin)), from.origin.lerp(to.origin, u) + Vector3.UP * (f.up * 4.0 * u * (1.0 - u)))
		if u > .97 and not f.down:
			f.down = true
			_play.call("click", 0.0, .22)
		if u < 1: done = false
	if n >= 5 and done: gone = true

## a shaft of daylight from a hole, falling across the inside of the shell in front of you
func _beam(d: Vector3, size: float) -> void:
	var a := Vector3(d.x, d.y * TALL, d.z) * _r * .97
	var b := Vector3(.42, -.95, -d.z * .75) * _r
	var axis := b - a
	var side := axis.cross(Vector3.UP).normalized()
	var over := side.cross(axis).normalized()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := func(k: int, u: float) -> void:
		var an := k / 20.0 * TAU
		var w := _r * size * lerpf(.62, 1.15, u) * (1.0 + .14 * sin(k * 2.1))
		st.set_uv(Vector2(k / 20.0, u))
		st.set_normal((side * cos(an) + over * sin(an)).normalized())
		st.add_vertex(a + axis * u + (side * cos(an) + over * sin(an)) * w)
	for k in 20:
		for q: Array in [[k, 0.0], [k + 1, 0.0], [k, 1.0], [k + 1, 0.0], [k + 1, 1.0], [k, 1.0]]: ring.call(q[0], q[1])
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = BEAM
	m.set_shader_parameter("power", 0.0)
	mi.material_override = m
	mi.set_meta("full", .34)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	group.add_child(mi)
	beams.append(mi)

func lies_in(nest: Vector3) -> void: _nest = nest

func _burst() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var list := shell_pieces(_r, 13, 4)
	for i in list.size():
		var q := MeshInstance3D.new()
		q.mesh = list[i].mesh
		q.set_instance_shader_parameter("seed", 2.0)
		var d: Vector3 = list[i].dir
		pieces.add_child(q)
		var from := Transform3D(group.global_basis.orthonormalized(), group.global_position)
		q.global_transform = from
		# where it comes to rest: thrown the way it faced, more of them ahead of you than behind
		var out := Vector3(d.x + .35, 0, d.z) if Vector2(d.x, d.z).length() > .3 else Vector3(1, 0, rng.randf_range(-1, 1))
		out = out.normalized().rotated(Vector3.UP, rng.randf_range(-.3, .3))
		var spot := group.global_position + group.global_basis.orthonormalized() * (out * rng.randf_range(1.9, 3.7) * _r)
		var flat := Vector2(spot.x - _nest.x, spot.z - _nest.z).limit_length(Nest.FLOOR - .08)   # inside the rim
		var to := lay(list[i], Vector3(_nest.x + flat.x, _nest.y + Nest.rise(flat.x, flat.y), _nest.z + flat.y), rng)
		fly.append({ q = q, a = from, b = to, t = 0.0, wait = rng.randf() * .05, dur = rng.randf_range(.42, .62), up = rng.randf_range(.25, .7) * _r, down = false })

## Breaks an egg of radius r into solid, curved pieces: [{ mesh, dir, pts }], each still in its place round the middle.
## A point on an egg: v is its direction, r its half-width, k draws it in toward the middle. Narrower at the top.
static func shape(v: Vector3, r: float, k := 1.0) -> Vector3:
	var w := r * k * (1.0 - .115 * v.y - .05 * v.y * v.y)
	return Vector3(v.x * w, v.y * TALL * r * k, v.z * w)

static var _shell: ShaderMaterial
static func shell_material() -> ShaderMaterial:
	if _shell == null:
		_shell = ShaderMaterial.new()
		_shell.shader = load("res://assets/egg/shell.gdshader")
		_shell.set_shader_parameter("inside", load("res://assets/egg/inside.png"))
	return _shell

## how high the middle of a tilted egg is when it rests on the ground, a little settled into it
static func stands(b: Basis, r: float) -> float:
	var up := b.orthonormalized().inverse() * Vector3.UP
	return r * sqrt(up.y * up.y * TALL * TALL + up.x * up.x + up.z * up.z) - .012

## A whole, unbroken egg, r wide from its middle.
static func whole(r: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var on := func(i: int, j: int) -> void:
		var a := PI * j / 22.0
		var b := TAU * i / 32.0
		var v := Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))
		st.set_uv(Vector2(v.x, v.y))
		st.set_uv2(Vector2(v.z, 0))
		st.set_normal(Vector3(v.x, v.y / TALL + .10 * (1 - v.y * v.y), v.z).normalized())
		st.add_vertex(shape(v, r))
	for j in 22:
		for i in 32:
			for q: Array in [[i, j], [i + 1, j], [i, j + 1], [i + 1, j], [i + 1, j + 1], [i, j + 1]]: on.call(q[0], q[1])
	st.index()
	var m := st.commit()
	m.surface_set_material(0, shell_material())
	return m

static func shell_pieces(r: float, count: int, seed: int) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var ico := Models._icosahedron()
	var tris: Array[Vector3] = Models._subdivide(ico[0], ico[1], 3)
	var seeds: Array[Vector3] = []
	for i in count:
		var y := 1.0 - 2.0 * (i + .5) / count
		var a := i * 2.39996 + rng.randf() * .7
		seeds.append(Vector3(cos(a) * sqrt(1 - y * y), y, sin(a) * sqrt(1 - y * y)))
	var nz := FastNoiseLite.new()
	nz.seed = seed
	nz.frequency = 2.6
	var groups: Array = []
	for s in seeds: groups.append([] as Array[Vector3])
	for i in range(0, tris.size(), 3):
		var c := (tris[i] + tris[i + 1] + tris[i + 2]).normalized()
		var best := 0
		var bd := 9.0
		for j in count:
			var q := seeds[j].distance_to(c) + nz.get_noise_3dv(c * 1.7 + seeds[j] * 5) * .32
			if q < bd: bd = q; best = j
		(groups[best] as Array[Vector3]).append_array([tris[i], tris[i + 1], tris[i + 2]])
	var res: Array[Dictionary] = []
	# the break runs from triangle to triangle: draw each piece's outline smooth, then let it wander a little
	for j in count:
		var T: Array[Vector3] = groups[j]
		var once := {}
		for i in range(0, T.size(), 3):
			for k in 3:
				var a := T[i + k].snapped(Vector3.ONE * .0005)
				var b := T[i + (k + 1) % 3].snapped(Vector3.ONE * .0005)
				if once.has([b, a]): once.erase([b, a])
				else: once[[a, b]] = true
		var next := {}
		var prev := {}
		for e: Array in once: next[e[0]] = e[1]; prev[e[1]] = e[0]
		var now := {}
		for v: Vector3 in next: now[v] = v
		for turn in 2:
			var was := now.duplicate()
			for v: Vector3 in next:
				if was.has(next[v]) and prev.has(v) and was.has(prev[v]): now[v] = (was[v] * .4 + (was[next[v]] + was[prev[v]]) * .3).normalized()
		for i in T.size():
			var v := T[i].snapped(Vector3.ONE * .0005)
			if now.has(v): T[i] = now[v]
	var form := func(v: Vector3, k: float) -> Vector3: return shape(v, r, k)
	for j in count:
		var T: Array[Vector3] = groups[j]
		if T.size() < 9: continue
		var mid := Vector3.ZERO
		for v in T: mid += v
		mid = mid.normalized()
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var edges := {}
		var pts: Array[Vector3] = []
		for i in range(0, T.size(), 3):
			for k in 3:   # outside
				st.set_uv(Vector2(T[i + k].x, T[i + k].y))
				st.set_uv2(Vector2(T[i + k].z, 0))
				st.set_normal(T[i + k])
				st.add_vertex(form.call(T[i + k], 1.0))
				pts.append(form.call(T[i + k], 1.0))
			for k in [0, 2, 1]:   # inside: the pale skin
				st.set_uv(Vector2(T[i + k].x, T[i + k].y))
				st.set_uv2(Vector2(T[i + k].z, 1))
				st.set_normal(-T[i + k])
				st.add_vertex(form.call(T[i + k], .945))
			for k in 3:
				var a := T[i + k].snapped(Vector3.ONE * .0005)
				var b := T[i + (k + 1) % 3].snapped(Vector3.ONE * .0005)
				if edges.has([b, a]): edges.erase([b, a])
				else: edges[[a, b]] = [T[i + k], T[i + (k + 1) % 3]]
		for e: Array in edges.values():   # the broken edge has thickness
			var a: Vector3 = e[0]
			var b: Vector3 = e[1]
			var nn := (b - a).cross(a).normalized()
			if nn.dot((a + b) * .5 - mid) < 0: nn = -nn
			for q: Array in [[a, 1.0], [a, .945], [b, 1.0], [b, 1.0], [a, .945], [b, .945]]:
				st.set_uv(Vector2(q[0].x, q[0].y))
				st.set_uv2(Vector2(q[0].z, 2))
				st.set_normal(nn)
				st.add_vertex(form.call(q[0], q[1]))
		var mesh := st.commit()
		mesh.surface_set_material(0, shell_material())
		res.append({ mesh = mesh, dir = mid, pts = pts })
	return res

## A resting place for a piece: on its back like a bowl or face down like a lid, its lowest point just on the ground.
static func lay(piece: Dictionary, spot: Vector3, rng: RandomNumberGenerator) -> Transform3D:
	var d: Vector3 = piece.dir
	var up := Vector3.DOWN if rng.randf() < .55 else Vector3.UP
	up = (up + Vector3(rng.randf_range(-.28, .28), 0, rng.randf_range(-.28, .28))).normalized()
	var turn := Basis(Quaternion(d, up) if d.dot(up) > -.999 else Quaternion(Vector3.RIGHT, PI))
	turn = Basis(Vector3.UP, rng.randf() * TAU) * turn
	var low := 1e9
	var mid := Vector3.ZERO
	for v: Vector3 in piece.pts:
		var w := turn * v
		low = minf(low, w.y)
		mid += w
	mid /= piece.pts.size()
	return Transform3D(turn, Vector3(spot.x - mid.x, spot.y - low - .002, spot.z - mid.z))
