class_name Egg
extends RefCounted
## The egg you hatch from, seen from the inside: a dim amber membrane full of blood vessels, brighter where it breaks.
## Each push is one break, start to finish: the blow, cracks racing out from it, then pieces of shell dropping out one
## by one, with bits and dust thrown from wherever it gives way. The last push bursts it into solid pieces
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
var ooze := Vector3(-1, -1, -1)   # seconds the torn membrane has been seeping, for each push
var broken := 0.0        # how far the breaks have run, 0 to 1
var beams: Array[MeshInstance3D] = []
var jolt := 0.0          # how hard the shell is being shaken just now, 0 to 1, for the camera
static var bits: Array = []   # [push, x, y, moment, size, chunk]: where shell comes away, in order
const Goo := preload("res://scripts/goo.gd")
var goo: Goo
var _heard := 0.0
var _bit := 0
var _loose: Array[Dictionary] = []
var _shards: MultiMeshInstance3D
var _dust: MultiMeshInstance3D
var _rng := RandomNumberGenerator.new()
var fly: Array[Dictionary] = []
var _r := .2
var _nest := Vector3.ZERO  # the middle of the nest, on the ground
var _play: Callable

# where each push lets the light in: right, up and size, as laid out in build_egg_textures.py
const BREAKS := [ Vector3(0.65, 0.39, 0.150), Vector3(-0.59, -0.23, 0.190), Vector3(0.63, -0.46, 0.110) ]
const PUSHES := 4        # one for each break, and one to burst out

# What hangs in front of you from the shell overhead: which push, seconds after it, ahead, to the right, how high its end
# comes, how thick (metres), seconds before it drips. Some almost touch your eye, some hang right back by the shell.
const STRINGS := [
	[1, 1.5, .150, .062, -.030, .0050, 3.0], [1, 2.2, .095, -.070, .034, .0036, 4.0],
	[2, 1.4, .165, -.040, -.070, .0058, 3.4], [2, 2.0, .060, .050, .016, .0021, 3.0], [2, 2.7, .120, .098, .050, .0042, 4.6],
	[3, 1.3, .110, -.105, -.012, .0044, 3.2], [3, 1.9, .048, -.026, .022, .0016, 3.6]]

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
	mat.set_shader_parameter("depths", load("res://assets/egg/depths.png"))
	mat.set_shader_parameter("goo", load("res://assets/egg/goo.png"))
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
	goo = Goo.new(group)
	var made: Dictionary = (load("res://assets/egg/goo.json") as JSON).data
	for k: Array in made.pours: goo.pour(k[0], k[1], _inside(k[2], k[3]), _inside(k[4], k[5]), k[6] * _r, k[7], Vector2(k[4], k[5]), k[6] * 1.6)
	for k: Array in made.webs: goo.across(k[0], k[1], _inside(k[2], k[3]), _inside(k[4], k[5]), _inside(k[6], k[7]), k[8] * _r, k[9], Vector2(k[6], k[7]), k[8] * 1.8)
	for k: Array in STRINGS:
		var top := TALL * sqrt(maxf(.0001, _r * _r - k[2] * k[2] - k[3] * k[3])) * .985     # where the shell is above it
		goo.hang(k[0], k[1], Vector3(k[2], top, k[3]), top - k[4], k[5], k[6], .8 * (1.0 - smoothstep(.04, .10, k[2])))
	pieces = Node3D.new()
	if bits.is_empty(): bits = (load("res://assets/egg/breaks.json") as JSON).data
	_rng.seed = 5
	_shards = _cloud(_shard_mesh(), SHARD, 220)
	var card := QuadMesh.new()
	card.size = Vector2.ONE
	_dust = _cloud(card, DUST, 120)

func _inside(x: float, y: float, k := .97) -> Vector3:
	var d := _ahead(x, y)
	return Vector3(d.x, d.y * TALL, d.z) * _r * k

func _cloud(mesh: Mesh, code: String, most: int) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = most
	mm.visible_instance_count = 0
	var q := MultiMeshInstance3D.new()
	q.multimesh = mm
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = code
	q.material_override = m
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.custom_aabb = AABB(Vector3.ONE * -2, Vector3.ONE * 4)
	group.add_child(q)
	return q

## a jagged, slightly cupped flake of shell, about one unit across
static func _shard_mesh() -> ArrayMesh:
	var rim: Array[Vector3] = [Vector3(-.52, .02, .10), Vector3(-.12, -.05, -.46), Vector3(.30, -.02, -.30), Vector3(.55, .05, .16), Vector3(.02, -.03, .40)]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, side: float) -> void:
		for p: Vector3 in [a, b, c]:
			st.set_normal((c - a).cross(b - a).normalized())
			st.set_uv(Vector2(side, 0))
			st.add_vertex(p)
	var up := Vector3(0, .09, 0)
	for i in rim.size():
		var a := rim[i]
		var b := rim[(i + 1) % rim.size()]
		tri.call(Vector3(0, .05, 0) + up, a + up, b + up, 0.0)
		tri.call(Vector3(0, .05, 0), b, a, 1.0)
		tri.call(a, b, b + up, 2.0)
		tri.call(a, b + up, a + up, 2.0)
	return st.commit()

const SHARD := "shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled, shadows_disabled;
varying float side;
void vertex() { side = UV.x; }
void fragment() {
	vec3 c = side < .5 ? vec3(.62, .48, .30) : (side < 1.5 ? vec3(.66, .36, .16) : vec3(.95, .80, .56));
	float lit = .30 + .85 * pow(abs(dot(normalize(NORMAL), normalize(vec3(.35, .75, .55)))), 1.3);   // daylight from the holes
	ALBEDO = c * lit * COLOR.rgb;
}"
const DUST := "shader_type spatial;
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;
void vertex() {
	float s = length(MODEL_MATRIX[0].xyz);
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0] * s, INV_VIEW_MATRIX[1] * s, INV_VIEW_MATRIX[2] * s, MODEL_MATRIX[3]);
}
void fragment() {
	float d = length(UV - .5) * 2.0;
	ALBEDO = vec3(1.0, .74, .42) * COLOR.a * pow(max(0.0, 1.0 - d), 1.6);
}"

static func _ahead(x: float, y: float) -> Vector3:
	var out := Vector2(x, y).length()
	var k := sqrt(1.0 - out * out / 4.0)
	return Vector3(1.0 - out * out / 2.0, y * k, x * k)

## shell coming away at one place: flakes thrown inward and falling, and a breath of dust
func _give(b: Array) -> void:
	var d := _ahead(b[1], b[2])
	var from := Vector3(d.x, d.y * TALL, d.z) * _r * .94
	var chunk: bool = b[5] > 0
	var big: float = b[4]
	for i in (4 if chunk else 1):
		var away := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * .5
		var s := _r * (big * _rng.randf_range(.45, 1.0) if chunk and i < 1 else _rng.randf_range(.018, .055 if chunk else .034))
		var speed := _rng.randf_range(.25, .9) if chunk else _rng.randf_range(.08, .35)
		_loose.append({ dust = false, p = from + away * _r * big * (1.0 if chunk else .4), v = (-d * .55 + away * .8 + Vector3.UP * .35) * speed * _r * 5.0,
			b = Basis(Quaternion.from_euler(Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU)), axis = (away + Vector3(.01, 0, 0)).normalized(), spin = _rng.randf_range(3, 13), s = s, t = 0.0, life = 1.5, tone = _rng.randf_range(.7, 1.15) })
	for i in (2 if chunk else 0):
		var away := Vector3(_rng.randfn(), _rng.randfn(), _rng.randfn()) * .5
		_loose.append({ dust = true, p = from * .97 + away * _r * big, v = (-d * .5 + away * .7) * _r * _rng.randf_range(.3, 1.1), s = _r * (_rng.randf_range(.16, .34) if chunk else .09), t = 0.0, life = _rng.randf_range(.7, 1.5) if chunk else .6, tone = .20 if chunk else .16 })
	if chunk:
		jolt = maxf(jolt, minf(1.0, .35 + big * 4))
		if t - _heard > .08: _play.call("snap" if b[3] * 3 - floorf(b[3] * 3) < .05 else "click", clampf(d.z, -1, 1) * .7, .45 + big * 2.5)
		_heard = t

func _fly_bits(dt: float) -> void:
	jolt = maxf(0, jolt - dt * 4.5)
	var a := 0
	var c := 0
	var keep: Array[Dictionary] = []
	for q in _loose:
		q.t += dt
		if q.t > q.life or q.p.y < -_r * 2.2: continue
		keep.append(q)
		q.p += q.v * dt
		if q.dust:
			q.v *= maxf(0, 1 - dt * 2.2)
			if c < 120:
				var u: float = q.t / q.life
				_dust.multimesh.set_instance_transform(c, Transform3D(Basis().scaled(Vector3.ONE * q.s * (.4 + 1.3 * sqrt(u))), q.p))
				_dust.multimesh.set_instance_color(c, Color(1, 1, 1, q.tone * minf(1, u * 8) * pow(1 - u, 1.5)))
				c += 1
		else:
			q.v.y -= 9.0 * _r * dt
			q.b = Basis(q.axis, q.spin * dt) * q.b
			if a < 220:
				_shards.multimesh.set_instance_transform(a, Transform3D(q.b.scaled(Vector3.ONE * q.s), q.p))
				_shards.multimesh.set_instance_color(a, Color(q.tone, q.tone, q.tone))
				a += 1
	_loose = keep
	_shards.multimesh.visible_instance_count = a
	_dust.multimesh.visible_instance_count = c

## still breaking from the last push: the next must wait, so that each break is seen whole
func busy() -> bool: return n > 0 and n < PUSHES and broken < n / 3.0 - .05

func push(chips: Callable) -> bool:
	if n >= PUSHES: return false
	n += 1
	_play.call("snap", 0.0, .6 + n * .1)
	if n < PUSHES:
		_beam(_ahead(BREAKS[n - 1].x, BREAKS[n - 1].y), BREAKS[n - 1].z)
		return false
	group.visible = false
	for i in 16: chips.call(group.to_global(Vector3(_rng.randf_range(-.2, 1), _rng.randf_range(-.5, 1), _rng.randf_range(-1, 1)).normalized() * _r))
	_burst()
	_play.call("rustle", 0.0, .6)
	return true

func step(dt: float) -> void:
	t += dt
	beat += dt
	if beat > 1.15 and n < PUSHES:   # you hear your heart; the light does not move with it
		beat = 0
		_play.call("heart", 0.0, 1.0)
	glow = lerpf(glow, .20 + minf(n, 3) * .06, minf(1, dt * 1.2))
	broken = move_toward(broken, minf(1, n / 3.0), dt * .27)
	while _bit < bits.size() and bits[_bit][3] <= broken:
		if n < PUSHES: _give(bits[_bit])
		_bit += 1
	_fly_bits(dt)
	var list := PackedVector4Array()
	for i in 8:
		var k := smoothstep(.25, .95, broken * 3 - i) if i < 3 else 0.0
		var d := _ahead(BREAKS[i].x, BREAKS[i].y) if i < 3 else Vector3.ZERO
		list.append(Vector4(d.x, d.y, d.z, BREAKS[i].z * k if i < 3 else 0.0))
		if i < beams.size():
			(beams[i].material_override as ShaderMaterial).set_shader_parameter("power", beams[i].get_meta("full") * k)
	mat.set_shader_parameter("holes", list)
	mat.set_shader_parameter("hole_count", 3)
	mat.set_shader_parameter("glow", glow)
	mat.set_shader_parameter("open", broken)
	for i in 3: if broken > i / 3.0 + .0001: ooze[i] = maxf(0.0, ooze[i]) + dt
	mat.set_shader_parameter("ooze", ooze)
	if n < PUSHES:
		goo.step(minf(dt, .05), ooze, t, jolt, .55 + .45 * broken)
		mat.set_shader_parameter("splash", goo.splash)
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
	if n >= PUSHES and done: gone = true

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

## An egg that has been broken open and spilled: the bottom of the shell tipped over, the rest of it in bits in front, a
## torn sheet of membrane hanging out and a pool of what was inside. at: metres; way: the direction it spilled; ground: its height at x, z.
static func smashed(r: float, seed: int, at: Vector2, way: float, ground: Callable) -> Node3D:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var g := Node3D.new()
	var f := Vector3(cos(way), 0, sin(way))
	var side := f.cross(Vector3.UP).normalized()
	var tip := Basis(side, -1.12)   # its broken top leans the way it spilled
	if (tip * Vector3.UP).dot(f) < 0: tip = Basis(side, 1.12)
	var list := shell_pieces(r, 15, seed)
	var base := Vector3(at.x, ground.call(at.x, at.y), at.y)
	var cup := Transform3D(tip, base + Vector3(0, stands(tip, r) - .01, 0))
	for p in list:
		var q := MeshInstance3D.new()
		q.mesh = p.mesh
		q.set_instance_shader_parameter("seed", 4.0)
		g.add_child(q)
		if (p.dir as Vector3).y < .22: q.transform = cup
		else:
			var u := f.rotated(Vector3.UP, rng.randf_range(-.95, .95)) * rng.randf_range(1.5, 3.1) * r
			var c := base + u
			q.transform = lay(p, Vector3(c.x, ground.call(c.x, c.z) + .012, c.z), rng)
	# the pool: two flat, rounded puddles that follow the ground, thick in the middle and thin at the edge
	var nz := FastNoiseLite.new()
	nz.seed = seed
	nz.frequency = .9
	for k in 2:
		var mid: Vector3 = base + f * r * [1.75, 2.75][k] + side * r * [.1, -.55][k]
		var wide: float = r * [1.75, .85][k]
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var rim := func(a: float) -> float: return wide * (1.0 + .55 * nz.get_noise_2d(cos(a) * 1.3 + k * 7, sin(a) * 1.3))
		var on := func(i: int, j: int) -> void:
			var a := TAU * i / 40.0
			var s := j / 8.0
			var d: float = rim.call(a) * s
			var x: float = mid.x + cos(a) * d
			var z: float = mid.z + sin(a) * d
			var dome := sqrt(maxf(0.0, 1.0 - pow(s, 4.0)))
			st.set_color(Color(1, 1, 1, clampf((1.0 - s) * 9.0, 0, 1)))
			st.set_normal(Vector3(cos(a) * pow(s, 3.0) * 1.1, 1, sin(a) * pow(s, 3.0) * 1.1).normalized())
			st.add_vertex(Vector3(x, float(ground.call(x, z)) + .010 + .026 * dome, z))
		for j in 8:
			for i in 40:
				for q: Array in [[i, j], [i + 1, j + 1], [i, j + 1], [i, j], [i + 1, j], [i + 1, j + 1]]: on.call(q[0], q[1])
		var pool := MeshInstance3D.new()
		pool.mesh = st.commit()
		pool.material_override = _spill(Color(.60, .30, .05, .72))
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		g.add_child(pool)
	# the membrane: from inside the shell, over its broken edge and out across the pool
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pt := func(i: int, j: int) -> Vector3:
		var s := j / 14.0
		var x := (i / 10.0 - .5) * (1.1 + .5 * sin(s * 5.0 + seed)) * r * (1.0 + .4 * nz.get_noise_2d(i * .9, s * 6))
		var d := lerpf(-.1, 2.35, s) * r
		var c := base + f * d + side * x
		var h: float = ground.call(c.x, c.z)
		var up := lerpf(.75, .0, smoothstep(.0, .62, s)) * r + .016 + absf(nz.get_noise_2d(i * 1.7 + 30, j * 1.4)) * .055 * (1.0 - .6 * s)
		return Vector3(c.x, h + up, c.z)
	for j in 14:
		for i in 10:
			for q: Array in [[i, j], [i + 1, j], [i + 1, j + 1], [i, j], [i + 1, j + 1], [i, j + 1]]:
				var ragged := clampf(minf(minf(q[0], 10 - q[0]) * 1.6, (14 - q[1]) * 1.2), 0, 1)
				cloth.set_color(Color(1, 1, 1, ragged))
				cloth.set_uv(Vector2(q[0] / 10.0, q[1] / 14.0))
				cloth.add_vertex(pt.call(q[0], q[1]))
	cloth.index()
	cloth.generate_normals()
	var skin := MeshInstance3D.new()
	skin.mesh = cloth.commit()
	skin.material_override = _spill(Color(.74, .42, .28, .80))
	skin.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	g.add_child(skin)
	return g

static func _spill(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = .20
	m.metallic_specular = .22
	return m
