extends RefCounted
## What pours out of the broken egg, moving as egg white does: clear and heavy. A fat drop swells on the edge, drags a
## rope down after it, slowly and then all at once; the rope runs, thins to a thread and parts; what is left above draws
## back up into a hanging drop and what is below falls into the rest. Every strand always hangs from an edge.

const N := 20                  # points along a strand: x, y, z, half its width (metres)
const G := 2.6                 # how fast things fall: less than real, it is sticky and you are very small

const LOOK := "shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, fog_disabled, shadows_disabled, skip_vertex_transform;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear_mipmap;
uniform vec4 p[20];
uniform float lit = 1.0;
uniform vec2 melt = vec2(0.0);  // over what length each end melts into what it clings to
uniform float blur = 0.0;     // so close to your eye that it is not quite sharp
varying float across;
varying float w;
varying float slope;
varying vec3 side;
varying vec3 way;
varying vec2 far;             // from each end
vec4 at(float t) {
	float f = clamp(t, 0.0, 1.0) * 19.0;
	int i = int(min(floor(f), 18.0));
	float u = f - float(i);
	vec4 a = p[max(i - 1, 0)], b = p[i], c = p[i + 1], d = p[min(i + 2, 19)];
	vec4 q = .5 * (2.0 * b + (c - a) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u * u + (3.0 * b - a - 3.0 * c + d) * u * u * u);
	q.w = mix(q.w, mix(b.w, c.w, u), .35);
	return q;
}
void vertex() {
	vec4 h = at(UV.y), a = at(UV.y - .012), b = at(UV.y + .012);
	vec3 v = (MODELVIEW_MATRIX * vec4(h.xyz, 1.0)).xyz;
	vec3 along = mat3(MODELVIEW_MATRIX) * (b.xyz - a.xyz);
	float run = length(along);
	way = run > 1e-7 ? along / run : vec3(0.0, -1.0, 0.0);
	side = normalize(cross(way, v));
	slope = clamp((b.w - a.w) / max(run, 1e-6), -3.0, 3.0);
	w = max(h.w, 0.0);
	far = vec2(distance(h.xyz, p[0].xyz), distance(h.xyz, p[19].xyz));
	float wide = w + 1.6 * -v.z * 2.0 / (PROJECTION_MATRIX[1][1] * VIEWPORT_SIZE.y);
	across = (UV.x - .5) * 2.0 * wide;
	VERTEX = v + side * across;
	NORMAL = vec3(0.0, 0.0, 1.0);
}
void fragment() {
	float px = max(fwidth(across), 1e-7);
	float x = across / max(w, 1e-6);
	float soft = px / max(w, 1e-6) + blur * .30;
	float cover = (1.0 - smoothstep(1.0 - soft, 1.0 + soft * .4, abs(x))) * clamp(w / px, 0.0, 1.0);
	float z = sqrt(max(0.0, 1.0 - x * x));
	vec3 n = normalize(normalize(side) * x - normalize(way) * slope * .8 + vec3(0.0, 0.0, max(z, .06)));
	// a round clear body shows what is behind it upside down
	float span = w / max(-VERTEX.z, .01) * PROJECTION_MATRIX[1][1] * .5;
	vec2 bend = vec2(-n.x * VIEWPORT_SIZE.y / VIEWPORT_SIZE.x, n.y) * (span * 2.4 + .006);
	vec3 behind = textureLod(screen, clamp(SCREEN_UV + bend, vec2(.002), vec2(.998)), blur * 1.5).rgb;
	float edge = 1.0 - z;
	vec3 c = behind * mix(vec3(1.0, .985, .94), vec3(.90, .74, .50), smoothstep(.15, 1.0, edge));
	float bright = smoothstep(.45, 1.0, dot(behind, vec3(.3, .6, .1)));
	c *= 1.0 - .58 * smoothstep(.45, .92, edge);                                   // the dark outline of any clear drop,
	c *= mix(vec3(1.0), vec3(.38, .29, .18), bright * (.16 + .84 * smoothstep(.12, .75, edge)) * (.75 - .25 * n.y));      // all of it darker where only sky is behind
	vec3 sun = normalize(vec3(.42, .55, .72));
	c += vec3(1.0, .90, .70) * .20 * lit * smoothstep(.25, .85, dot(n.xy, -sun.xy)) * z;   // light gathers on the far side
	float g = max(0.0, dot(n, normalize(sun + vec3(0.0, 0.0, 1.0))));
	float g2 = max(0.0, dot(n, normalize(vec3(-.75, .10, .65) + vec3(0.0, 0.0, 1.0))));
	c += vec3(1.0, .97, .88) * lit * (1.15 * pow(g, 110.0) + .16 * pow(g, 14.0) + .40 * pow(g2, 70.0));
	ALBEDO = c;
	float hold = 1.0;
	if (melt.x > 0.0) hold *= smoothstep(melt.x * .1, melt.x, far.x);
	if (melt.y > 0.0) hold *= smoothstep(melt.y * .1, melt.y, far.y);
	ALPHA = cover * (1.0 - .25 * blur) * hold;
}"

static var _shader: Shader
static var _strip: PlaneMesh
var group: Node3D
var strands: Array[Dictionary] = []
var splash := PackedVector4Array()       # for the shell's own shader: where it has pooled, how wide, how much
var _pools: Array[Vector4] = []

func _init(on: Node3D) -> void:
	group = on
	if _shader == null:
		_shader = Shader.new()
		_shader.code = LOOK
		_strip = PlaneMesh.new()
		_strip.orientation = PlaneMesh.FACE_Z
		_strip.subdivide_depth = 62

func _ribbon(near := false, blur := 0.0) -> Dictionary:
	var q := MeshInstance3D.new()
	q.mesh = _strip
	var m := ShaderMaterial.new()
	m.shader = _shader
	m.set_shader_parameter("blur", blur)
	m.render_priority = 2 if near else 1
	q.material_override = m
	q.custom_aabb = AABB(Vector3.ONE * -.5, Vector3.ONE)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	q.visible = false
	group.add_child(q)
	return { q = q, m = m }

func _pool(x: float, y: float, wide: float) -> int:
	_pools.append(Vector4(x, y, wide, 0))
	return _pools.size() - 1

## A rope from the top edge of a hole down to the bottom one.
func pour(push: int, sec: float, a: Vector3, b: Vector3, r: float, hold: float, land: Vector2, wide: float) -> void:
	strands.append({ kind = 0, push = push, sec = sec, a = a, dir = (b - a).normalized(), L = a.distance_to(b), r = r, hold = hold, pool = _pool(land.x, land.y, wide),
		state = 0, t = 0.0, len = r * 1.2, times = 0, top = _ribbon(), low = _ribbon(), fall = 0.0, v = 0.0, at = Vector3.ZERO, sv = Vector3.ZERO, cut = .42 })

## One that hangs in front of you from the shell overhead, and drips.
func hang(push: int, sec: float, a: Vector3, long: float, r: float, hold: float, blur: float) -> void:
	strands.append({ kind = 1, push = push, sec = sec, a = a, dir = Vector3.DOWN, L = long, r = r, hold = hold, pool = -1,
		state = 0, t = 0.0, len = r * 1.2, times = 0, top = _ribbon(true, blur), low = _ribbon(true, blur), fall = 0.0, v = 0.0, at = Vector3.ZERO, sv = Vector3.ZERO, cut = .94 })

## One stretched right across a hole.
func across(push: int, sec: float, a: Vector3, b: Vector3, d: Vector3, r: float, hold: float, land: Vector2, wide: float) -> void:
	strands.append({ kind = 2, push = push, sec = sec, a = a, b = b, d = d, r = r, hold = hold, pool = _pool(land.x, land.y, wide),
		state = 0, t = 0.0, sag = .04, top = _ribbon(), low = _ribbon(), ends = [d, d], evs = [Vector3.ZERO, Vector3.ZERO] })

func step(dt: float, ooze: Vector3, beat: float, jolt: float, lit: float) -> void:
	for s in strands:
		var age: float = ooze[s.push - 1] - s.sec
		if s.state == 0:
			if age <= 0: continue
			s.state = 1
		s.t += dt
		if s.kind == 2: _cross(s, dt, jolt)
		else: _rope(s, dt, beat, jolt)
		s.top.m.set_shader_parameter("lit", lit)
		s.low.m.set_shader_parameter("lit", lit)
	splash = PackedVector4Array(_pools)
	while splash.size() < 12: splash.append(Vector4.ZERO)
	splash.resize(12)

func _fill(s: Dictionary, k: float, dt: float) -> void:
	if s.pool >= 0:
		var p := _pools[s.pool]
		p.w = lerpf(p.w, k, 1.0 - exp(-dt * 5.0))
		_pools[s.pool] = p

func _rope(s: Dictionary, dt: float, beat: float, jolt: float) -> void:
	var r: float = s.r
	# it swings a little on its own, and when the shell is struck
	var pull: Vector3 = -s.at * 42.0 - s.sv * 2.2 + Vector3(cos(beat * 4.0 + s.a.z * 40), 0, sin(beat * 5.0 + s.a.z * 60)) * (.004 + jolt * jolt * .45)
	s.sv += pull * dt
	s.at += s.sv * dt
	match s.state:
		1:   # the drop drags its rope down: it creeps, then runs away
			var slow: float = 1.75 if s.kind == 0 else 1.15
			s.len = minf(s.len + minf(slow * (s.len + r * .5), .55) * dt * smoothstep(0.0, .5, s.t) * (1.0 if s.kind == 0 else clampf((s.L - s.len) / s.L * 3.0 + .02, 0, 1)), s.L)
			var u: float = s.len / s.L
			var bead := r * minf(1.0, .55 + .45 * s.t) * (1.0 - .12 * u)
			_draw(s.top, s.a, s.dir, s.len, bead, r * lerpf(.62, .24 if s.kind == 0 else .20, sqrt(u)), r, s.at)
			if s.kind == 0 and u >= 1.0:
				s.state = 2; s.t = 0.0
			elif s.kind == 1 and u > .97 and s.t > s.hold: _part(s)
		2:   # it reaches the edge below and runs
			_fill(s, 1.0, dt)
			var neck := r * lerpf(.46, .09, smoothstep(0.0, s.hold, s.t))
			var run := fposmod(s.t, 1.05) / .85          # now and then a thicker bit slides down it
			_draw_joined(s.top, s, neck, run * run, r * .55 * (1.0 - smoothstep(.6 * s.hold, s.hold, s.t)))
			if s.t > s.hold: _part(s)
		3:   # parted: the upper end draws back up into a drop, the rest falls
			var rest: float = s.L * (.17 if s.kind == 0 else .74) + r * 1.4
			var back := 1.0 - exp(-s.t * 5.5)
			var long := lerpf(s.L * s.cut, rest, back) - r * .5 * sin(minf(s.t * 9.0, PI * 3)) * exp(-s.t * 3.0)
			s.len = long
			_draw(s.top, s.a, s.dir, long, r * lerpf(.30, .72, smoothstep(0, 1.2, s.t)), r * lerpf(.10, .30, back), r, s.at)
			s.v += G * dt
			s.fall += s.v * dt
			if s.kind == 0:
				var from: float = s.L * s.cut + s.fall
				s.low.q.visible = from < s.L - r * .6
				if s.low.q.visible: _draw_fallen(s.low, s, from, r * .13)
				_fill(s, .62 + .6 * exp(-s.t * 1.8), dt)
			else:
				s.low.q.visible = s.fall < .6
				if s.low.q.visible: _draw_drop(s.low, s.a + s.dir * (s.L + s.fall) + s.at, r * .80, 1.0 + 1.6 * exp(-s.t * 7.0))
			if s.t > 1.9 + .5 * s.times and s.times < 4:
				s.state = 1; s.t = .3; s.r *= .86

func _part(s: Dictionary) -> void:
	s.state = 3; s.t = 0.0; s.fall = 0.0; s.v = .05; s.times += 1

func _show(rib: Dictionary, P: PackedVector4Array, melt := Vector2.ZERO) -> void:
	rib.m.set_shader_parameter("melt", melt)
	rib.q.visible = true
	rib.m.set_shader_parameter("p", P)

func _pt(P: PackedVector4Array, v: Vector3, w: float) -> void: P.append(Vector4(v.x, v.y, v.z, w))

## where it clings, it spreads
func _foot(s: float, r: float) -> float: return r * .85 * exp(-s / (r * 1.1))

## a rope with a drop at its end
func _draw(rib: Dictionary, a: Vector3, dir: Vector3, long: float, bead: float, neck: float, r: float, at: Vector3) -> void:
	var b := minf(bead, long * .40)
	var from := maxf(0.0, long - 3.4 * b)             # where the drop begins to swell
	var P := PackedVector4Array()
	for i in N:
		var s: float
		var w: float
		if i < 9:
			s = from * pow(i / 9.0, 1.4)
			w = neck
		else:
			var c := long - b                         # the middle of the drop
			if i < 14:
				var u := (i - 9) / 5.0
				s = lerpf(from, c, u)
				w = lerpf(minf(neck, b), b, pow(sin(u * PI * .5), 3.0))
			else:
				var an := (i - 14) / 5.0 * PI * .5
				s = c + b * sin(an)
				w = b * cos(an)
		var k := s / maxf(long, 1e-5)
		_pt(P, a + dir * s + at * k * k, w + (_foot(s, r) if i < 12 else 0.0))
	_show(rib, P, Vector2(minf(r * 1.5, long * .4), 0))

## a rope with both ends in the rest
func _draw_joined(rib: Dictionary, s: Dictionary, neck: float, run: float, lump: float) -> void:
	var P := PackedVector4Array()
	var L: float = s.L
	var r: float = s.r
	for i in N:
		var u := i / float(N - 1)
		var k := u * L
		if u < .5: k = L * .5 * pow(u * 2.0, 1.25)
		else: k = L * (1.0 - .5 * pow((1.0 - u) * 2.0, 1.25))
		var near := (k / L - run) / .085
		var w := neck + _foot(k, r) + _foot(L - k, r) * 1.1 + lump * exp(-near * near) * smoothstep(0.0, .15, run) * (1.0 - smoothstep(.85, 1.0, run))
		if i == N - 1: w = 0.0
		_pt(P, s.a + s.dir * k + s.at * sin(k / L * PI) * .35, w)
	_show(rib, P, Vector2(r, r) * 1.5)

## what falls when a rope has parted: a tail running down into the rest
func _draw_fallen(rib: Dictionary, s: Dictionary, from: float, neck: float) -> void:
	var P := PackedVector4Array()
	var L: float = s.L
	for i in N:
		var u := i / float(N - 1)
		var k := lerpf(from, L, 1.0 - pow(1.0 - u, 1.3))
		var w := neck * minf(1.0, sqrt(u * 8.0)) + neck * 1.8 * exp(-pow((u - .16) / .10, 2.0)) + _foot(L - k, s.r)
		if i == N - 1: w = 0.0
		_pt(P, s.a + s.dir * k, w)
	_show(rib, P, Vector2(0, minf(s.r * 1.5, (L - from) * .5)))

## a drop on its own, drawn out upward by its fall
func _draw_drop(rib: Dictionary, c: Vector3, b: float, tail: float) -> void:
	var P := PackedVector4Array()
	for i in N:
		var u := i / float(N - 1)
		var y: float
		var w: float
		if u < .6:
			var k := u / .6
			y = b * (1.0 + tail) * (1.0 - k)
			w = b * pow(sin(k * PI * .5), 2.6)
		else:
			var an := (u - .6) / .4 * PI * .5
			y = -b * sin(an)
			w = b * cos(an)
		_pt(P, c + Vector3.UP * y, w)
	_show(rib, P)

func _cross(s: Dictionary, dt: float, jolt: float) -> void:
	var r: float = s.r
	var mid: Vector3 = (s.a + s.b) * .5
	var drop: Vector3 = s.d - mid
	if s.state == 1:   # its middle gathers and grows heavy, and drags it down
		s.sag = minf(1.0, s.sag + minf(s.sag * 1.25 * smoothstep(0.0, s.hold * .7, s.t) + .02, 2.6) * dt)
		_draw_across(s, s.sag, r * .85 * smoothstep(.05, .5, s.sag), r * lerpf(.60, .20, sqrt(s.sag)))
		if s.sag >= 1.0: s.state = 2; s.t = 0.0
	elif s.state == 2:   # it lands, and is held at three places
		_fill(s, 1.0, dt)
		_draw_across(s, 1.0, r * .85 * (1.0 - smoothstep(0, .35, s.t)), r * lerpf(.20, .09, s.t / .7))
		if s.t > .7:
			s.state = 3; s.t = 0.0
			s.ends = [s.d, s.d]; s.evs = [Vector3.ZERO, Vector3.ZERO]
	else:   # and lets go in the middle: each half swings back under the edge it hangs from
		_fill(s, .7, dt)
		for i in 2:
			var a: Vector3 = s.a if i == 0 else s.b
			var long: float = a.distance_to(s.d) * .30 + r * 2.0
			var home := a + Vector3.DOWN * long
			s.evs[i] += ((home - s.ends[i]) * 95.0 - s.evs[i] * 8.5 + Vector3(0, 0, jolt * jolt * .4)) * dt
			s.ends[i] += s.evs[i] * dt
			_draw_half(s.top if i == 0 else s.low, a, s.ends[i], r * lerpf(.25, .62, smoothstep(0, .9, s.t)), r * lerpf(.10, .28, smoothstep(0, .6, s.t)), r)

func _draw_across(s: Dictionary, sag: float, bead: float, neck: float) -> void:
	var a: Vector3 = s.a
	var b: Vector3 = s.b
	var drop: Vector3 = s.d - (a + b) * .5
	var L := a.distance_to(b) + drop.length() * sag * 1.4
	var P := PackedVector4Array()
	for i in N:
		var u := i / float(N - 1)
		u = u + .055 * sin(u * TAU * 2.0) * .7                  # more of them at the ends and in the middle
		var k := 1.0 - absf(2.0 * u - 1.0)
		var round_ := 1.0 - (1.0 - k) * (1.0 - k)
		var point := 1.0 - sqrt((1.0 - k) * (1.0 - k) + .004) + .063
		var from_mid := absf(u - .5) * L
		var w := neck + _foot(minf(u, 1.0 - u) * L, s.r) + bead * exp(-pow(from_mid / maxf(bead * 1.25, 1e-5), 2.0))
		_pt(P, a.lerp(b, u) + drop * sag * lerpf(round_, point, smoothstep(.10, .7, sag)), w)
	_show(s.top, P, Vector2(s.r, s.r) * 1.6)

func _draw_half(rib: Dictionary, a: Vector3, e: Vector3, bead: float, neck: float, r: float) -> void:
	var L := a.distance_to(e)
	var out := (e - a) / maxf(L, 1e-5)
	var P := PackedVector4Array()
	var b := minf(bead, L * .4)
	for i in N:
		var s: float
		var w: float
		if i < 11:
			s = (L - 2.4 * b) * pow(i / 11.0, 1.2)
			w = neck
		elif i < 14:
			var u := (i - 11) / 3.0
			s = lerpf(L - 2.4 * b, L, u)
			w = lerpf(minf(neck, b), b, u * u * (3.0 - 2.0 * u))
		else:
			var an := (i - 14) / 5.0 * PI * .5
			s = L + b * sin(an)
			w = b * cos(an)
		var u_ := clampf(s / L, 0, 1)
		_pt(P, a + out * s + Vector3.DOWN * L * .16 * 4.0 * u_ * (1.0 - u_) * absf(out.x * out.x + out.z * out.z), w + (_foot(s, r) if i < 13 else 0.0))
	_show(rib, P, Vector2(minf(r * 1.5, L * .4), 0))
