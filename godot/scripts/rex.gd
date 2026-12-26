class_name RexRig
extends Models.Rig
## The feathered tyrannosaur: a skinned model with recorded clips, unlike the other animals, which are
## built and posed from code. It chooses its clip from what the simulation says the animal is doing.
## Made by blender/scripts/export_rex_game.py. The model is 12 m long and faces +x, like the others.

const DIR := "res://assets/creatures/tyrant/"
const LENGTH := 12.0
const LOOPS := ["idle", "walk", "run", "stalk", "crouch", "rest", "drink", "eat", "trudge"]
## The three ages. to: the largest scale each is used for (they match the Baby, Juvenile and Subadult stages).
## stride: metres a second at full size and normal speed. look: how far forward its eyes are set (radians, as in rex_face.py). The rest are places on the model, in its own metres.
const FORMS := {
	chick = { to = .27, look = .80, cross = .36, skin = "chick_colour", eyes = "chick_eyes", stride = { walk = 2.13, run = 6.01, stalk = 1.21 }, light = Color(.92, .86, .78), iris = Color(.80, .68, .52), eye = Color(.62, .34, .085), pupil = .54, H = 3.62, chest = Vector3(.86, 3.20, 0), jaw = Vector3(3.39, 4.15, 0), hl = 2.4, hh = 1.35, bw = 1.4 },
	youngster = { to = .60, look = .84, skin = "youngster_colour", eyes = "youngster_eyes", stride = { walk = 2.03, run = 6.18, stalk = 1.13 }, light = Color(.92, .88, .82), iris = Color(.70, .58, .42), eye = Color(.66, .44, .13), pupil = .56, H = 3.27, chest = Vector3(.89, 2.81, 0), jaw = Vector3(3.33, 3.9, 0), hl = 2.25, hh = 1.3, bw = 1.4 },
	tyrant = { to = INF, look = 1.24, cross = .06, skin = "skin_colour", eyes = "eyes", stride = { walk = 2.0, run = 6.5, stalk = 1.1, trudge = 1.4 }, eye = Color(.80, .56, .17), pupil = .54, H = 3.1, chest = Vector3(.9, 2.7, 0), jaw = Vector3(3.3, 3.66, 0), hl = 1.8, hh = 1.0, bw = 1.22 },
}
const IMPACT := { bite = 14 / 24.0, tail_swipe = 15 / 24.0, headbutt = 16 / 24.0 }   # when each blow lands in its clip
const FEATHERS_SEEN := 110.0   # metres; past this the painted skin underneath is enough

static var enabled := true     # off: the old block-built rex, to compare
static var _scenes: Dictionary = {}
static var _mats: Dictionary = {}
static var _balls: Dictionary = {}   # for each age: where its eyeballs sit

## Over the model's own coarse eyes: a true ball, its pupil at the pole.
const EYEBALL := """shader_type spatial;
uniform vec3 iris : source_color = vec3(.5);
uniform vec3 middle : source_color = vec3(.01);
uniform float pupil = .6;
uniform float rim = .12;
uniform vec3 film : source_color = vec3(.54, .56, .54);
instance uniform float third = 0.0;   // the third eyelid: 0 out of sight in the front corner, 1 right across
instance uniform vec3 corner = vec3(1.0, 0.0, 0.0);   // that corner, and the top of the head, as this ball is turned
instance uniform vec3 crown = vec3(0.0, 0.0, 1.0);
varying vec3 q;
void vertex() { q = normalize(VERTEX); }
float n(float a) { return fract(sin(a * 91.7) * 4375.5); }
void fragment() {
	float r = acos(clamp(q.y, -1.0, 1.0));
	float a = (atan(q.z, q.x) + PI) / TAU * 88.0;
	float streak = mix(n(floor(a)), n(mod(floor(a) + 1.0, 88.0)), smoothstep(0.0, 1.0, fract(a)));
	vec3 col = iris * mix(.6, 1.2, streak * .4 + .6 * smoothstep(1.05, .7, r));
	col = mix(col, iris * rim, smoothstep(.88, 1.12, r));
	col = mix(middle, col, smoothstep(pupil - .03, pupil + .03, r));
	col *= mix(1.0, .42, smoothstep(.10, .62, dot(q, crown)));   // the upper lid shades it
	float g = acos(clamp(dot(q, corner), -1.0, 1.0));
	float edge = mix(-.05, 2.75, third);   // at rest there is nothing of it to see
	float over = smoothstep(edge + .012, edge - .012, g);
	float hem = smoothstep(.10, .01, edge - g) * over;   // a thicker, darker hem leads it
	float vein = n(floor(atan(dot(q, crown), dot(q, cross(crown, corner))) * 26.0));
	vec3 skin = film * (.95 + .05 * vein);
	ALBEDO = mix(col, mix(skin, film * vec3(.40, .30, .26), hem * .7), over * mix(.26, .55, hem));
	ROUGHNESS = mix(.06, .24, over);
	SPECULAR = .6;
}"""
var _eyes: Array[MeshInstance3D] = []
var _third := 0.0          # how far the third eyelids are drawn across
var _blink := -1.0         # seconds since they set off, or -1
var _next := 2.0           # seconds to the next blink
var _count := 0
const SWEEP := .12         # seconds for them to cross; they rest a moment, then draw back more slowly

var form := "tyrant"
var stride: Dictionary = FORMS.tyrant.stride
var skel: Skeleton3D
var ap: AnimationPlayer
var clip := ""
var roll := 0.0
var _mv: Variant = null
var _nip: Variant = null
var _busy := 0.0          # seconds left of a clip that plays once
var _voice := -99.0
var _rammed := false
var _at := Vector2.INF
var _v := 0.0
var _look := 0.0
var _gape := 0.0
var _neck: Array[int] = []
var _tail: Array[int] = []
var _chest := -1
const REACH := [.18, .30, .30, .22]    # how much of a turn of the head each takes: chest, lower neck, upper neck, skull
const WRING := [.0, .34, .36, .30]     # and of a tilt
var _jaw := -1
var _body: MeshInstance3D
## A cutscene's orders, { clip, blend, speed }: while set, the animal plays this and ignores what the simulation says.
var lead := {}

static func ready() -> bool:
	if not enabled: return false
	if _scenes.is_empty():
		for f: String in FORMS:
			if not ResourceLoader.exists(DIR + f + ".glb"): continue
			var scene: PackedScene = load(DIR + f + ".glb")
			var n := scene.instantiate()
			var a: AnimationPlayer = n.get_node("AnimationPlayer")
			for c: String in LOOPS: if a.has_animation(c): a.get_animation(c).loop_mode = Animation.LOOP_LINEAR
			n.free()
			_scenes[f] = scene
	return _scenes.has("tyrant")

static func form_of(scale: float) -> String:
	for f: String in FORMS:
		if scale < float(FORMS[f].to) and _scenes.has(f): return f
	return "tyrant"

## Has it outgrown this body? It changes while nobody is looking, or once it is well past the size for it.
func outgrown(scale: float, seen: bool) -> bool:
	return form_of(scale) != form and (not seen or scale > float(FORMS[form].to) * 1.15 or scale < float(FORMS[form].to) * .3)

## The painted colours are one scheme; each animal's own colour only leans it warmer, paler or darker.
static func _tint(col: String) -> Color:
	var c := Color(col).srgb_to_linear()
	var base := Color("#5a4a3a").srgb_to_linear()
	return Color(clampf(lerpf(1, c.r / base.r, .22), .8, 1.3), clampf(lerpf(1, c.g / base.g, .22), .8, 1.3), clampf(lerpf(1, c.b / base.b, .22), .8, 1.3)).linear_to_srgb() * Color(.90, .86, .79)   # the game's light is stronger than the studio the colours were picked in

static func _mat(kind: String, tint := Color.WHITE) -> StandardMaterial3D:
	var key := kind + tint.to_html()
	if _mats.has(key): return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = tint
	match kind:
		"skin_colour", "chick_colour", "youngster_colour":
			m.albedo_texture = load(DIR + kind + ".png")
			m.normal_enabled = true
			m.normal_texture = load(DIR + "skin_normal.png")
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			m.roughness = .64
			m.metallic_specular = .40
			m.rim_enabled = true
			m.rim = .42
			m.rim_tint = .55
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = .34
			m.clearcoat_enabled = true
			m.clearcoat = .14
			m.clearcoat_roughness = .34
		"plain":
			m.vertex_color_use_as_albedo = true
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			m.roughness = .45
			m.rim_enabled = true
			m.rim = .22
			m.rim_tint = .50
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
		"eyes", "eyes_blind", "chick_eyes", "youngster_eyes":
			m.albedo_texture = load(DIR + kind + ".png")
			m.roughness = .12
			m.clearcoat_enabled = true
			m.clearcoat = .65
			m.clearcoat_roughness = .08
		"lids", "feet", "soft feet":
			var skin := "lids" if kind == "lids" else "feet"
			m.albedo_texture = load(DIR + skin + "_colour.png")
			m.vertex_color_use_as_albedo = true
			m.normal_enabled = true
			m.normal_texture = load(DIR + skin + "_normal.png")
			if kind == "soft feet": m.normal_scale = .5
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_DEPTH_PRE_PASS   # their outer edge melts into the skin round them
			m.roughness = .64
			m.metallic_specular = .38
			m.rim_enabled = true
			m.rim = .30
			m.rim_tint = .50
			m.subsurf_scatter_enabled = true
			m.subsurf_scatter_strength = .24
		"feathers":
			m.albedo_texture = load(DIR + "feathers.png")
			m.vertex_color_use_as_albedo = true
			m.normal_enabled = true
			m.normal_texture = load(DIR + "feathers_normal.png")
			m.normal_scale = .75
			m.diffuse_mode = BaseMaterial3D.DIFFUSE_BURLEY
			m.roughness = .78
			m.metallic_specular = .32
			m.rim_enabled = true
			m.rim = .78
			m.rim_tint = .68
			m.backlight_enabled = true
			m.backlight = Color(0.96, 0.78, 0.48)
			m.cull_mode = BaseMaterial3D.CULL_DISABLED
			m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
			m.alpha_scissor_threshold = .4
			m.alpha_antialiasing_mode = BaseMaterial3D.ALPHA_ANTIALIASING_ALPHA_TO_COVERAGE
			m.alpha_antialiasing_edge = .3
	_mats[key] = m
	return m

static var _wet_last := -1.0
static var _cine_sig := ""

## Rain and swimming give dinosaur scales a glossy wet clearcoat sheen (without per-frame churn).
static func set_wetness(wet: float) -> void:
	var w := clampf(wet, 0.0, 1.0)
	if absf(w - _wet_last) < 0.02: return
	_wet_last = w
	for key: String in _mats:
		var raw: Variant = _mats[key]
		if not (raw is StandardMaterial3D): continue
		var m := raw as StandardMaterial3D
		if key.begins_with("skin_colour") or key.begins_with("chick_colour") or key.begins_with("youngster_colour"):
			m.roughness = lerpf(0.64, 0.34, w)
			m.clearcoat = lerpf(0.14, 0.68, w)
			m.clearcoat_roughness = lerpf(0.34, 0.10, w)
		elif key.begins_with("feathers"):
			m.roughness = lerpf(0.78, 0.50, w)

## Live overrides from the F4 Cinematic Look-Dev panel (rim, SSS, feather backlight, wet sheen).
static func apply_cinematic(skin_rim: float, feather_rim: float, rim_tint: float, skin_sss: float, feather_bl: float) -> void:
	var sig := "%.2f|%.2f|%.2f|%.2f|%.2f|%d" % [skin_rim, feather_rim, rim_tint, skin_sss, feather_bl, _mats.size()]
	if sig == _cine_sig: return
	_cine_sig = sig
	var bl_col := Color(0.96, 0.78, 0.48) * clampf(feather_bl, 0.0, 2.5)
	for key: String in _mats:
		var raw: Variant = _mats[key]
		if not (raw is StandardMaterial3D): continue
		var m := raw as StandardMaterial3D
		if key.begins_with("skin_colour") or key.begins_with("chick_colour") or key.begins_with("youngster_colour"):
			m.rim_enabled = skin_rim > 0.005
			m.rim = skin_rim
			m.rim_tint = rim_tint
			m.subsurf_scatter_enabled = skin_sss > 0.005
			m.subsurf_scatter_strength = skin_sss
		elif key.begins_with("lids") or key.begins_with("feet") or key.begins_with("soft feet"):
			m.rim_enabled = skin_rim > 0.005
			m.rim = skin_rim * 0.72
			m.rim_tint = rim_tint
			m.subsurf_scatter_enabled = skin_sss > 0.005
			m.subsurf_scatter_strength = skin_sss * 0.70
		elif key.begins_with("feathers"):
			m.rim_enabled = feather_rim > 0.005
			m.rim = feather_rim
			m.rim_tint = rim_tint
			m.backlight_enabled = feather_bl > 0.01
			m.backlight = bl_col

## L: body length in metres. o: { col, milky, scale }
static func build(L: float, o: Dictionary) -> Node3D:
	var root := Node3D.new()
	var name := form_of(float(o.get("scale", 1.0)))
	var F: Dictionary = FORMS[name]
	var model: Node3D = (_scenes[name] as PackedScene).instantiate()
	model.scale = Vector3.ONE * (L / LENGTH)
	root.add_child(model)
	var r := RexRig.new()
	r.form = name
	r.stride = F.stride
	r.skel = model.get_node("Rig/Skeleton3D")
	r.ap = model.get_node("AnimationPlayer")
	r.ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	r.ap.deterministic = true
	var tint := _tint(o.get("col", "#5a4a3a")) * (F.get("light", Color.WHITE) as Color)
	var body: MeshInstance3D = r.skel.get_node("Body")
	var coat: MeshInstance3D = r.skel.get_node("Feathers")
	r._body = body
	body.set_surface_override_material(0, _mat(F.skin, tint))
	body.set_surface_override_material(1, _mat("plain"))
	body.set_surface_override_material(2, _mat("eyes_blind" if o.get("milky", false) and name == "tyrant" else String(F.eyes), F.get("iris", Color.WHITE)))
	if body.mesh.get_surface_count() > 3: 
		body.set_surface_override_material(3, _mat("lids", tint))
		body.set_surface_override_material(4, _mat("feet" if name == "tyrant" else "soft feet", tint))
	coat.set_surface_override_material(0, _mat("feathers", tint))
	coat.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF   # the body under it already casts nearly the same shape
	coat.visibility_range_end = maxf(25.0, FEATHERS_SEEN * float(o.get("scale", 1.0)))
	coat.visibility_range_end_margin = 3.0
	for b: String in ["neck1", "neck2", "head"]: r._neck.append(r.skel.find_bone(b))
	for bi in r.skel.get_bone_count():
		var bn := r.skel.get_bone_name(bi).to_lower()
		if bn.begins_with("tail") and r._tail.size() < 4:
			r._tail.append(bi)
	r._fit_eyes(F, o.get("milky", false) and name == "tyrant")
	r._chest = r.skel.find_bone("chest")
	r._jaw = r.skel.find_bone("jaw")
	var k := L / LENGTH
	r.H = float(F.H) * k
	r.body = r._mount("chest", F.chest)
	r.jaw = r._mount("jaw", F.jaw)
	r.head = r.jaw
	# measurements in metres before the animal's own scale, the same words the block-built animals use
	r.u = { L = L, H = r.H, hl = float(F.hl) * k, hh = float(F.hh) * k, bw = float(F.bw) * k, body = r.body, jaw = r.jaw, head = r.head, fish = false, quad = false }
	root.set_meta("u", r.u)
	root.set_meta("rig", r)
	return root

func _fit_eyes(F: Dictionary, milky: bool) -> void:
	if not _balls.has(form):
		var A := _body.mesh.surface_get_arrays(2)
		var V: PackedVector3Array = A[Mesh.ARRAY_VERTEX]
		var UV: PackedVector2Array = A[Mesh.ARRAY_TEX_UV]
		var found := []
		for side: float in [-1.0, 1.0]:
			var pts: Array[Vector3] = []
			var u := 0.0
			for i in V.size():
				if V[i].z * side > 0: pts.append(V[i]); u += UV[i].x
			var mid := Vector3.ZERO
			for v in pts: mid += v / pts.size()
			var rad := 0.0
			for turn in 200:   # the ball these points lie on
				rad = 0.0
				for v in pts: rad += v.distance_to(mid) / pts.size()
				var pull := Vector3.ZERO
				for v in pts: pull += (v - mid) * (1.0 - rad / v.distance_to(mid)) / pts.size()
				mid += pull
			found.append([mid, rad * 1.01, side, u / pts.size() > .5])
		_balls[form] = found
	var hold := BoneAttachment3D.new()
	skel.add_child(hold)
	hold.bone_name = "head"
	for e: Array in _balls[form]:
		var cloudy: bool = milky and e[3]
		var key := "%s ball %s" % [form, cloudy]
		if not _mats.has(key):
			var m := ShaderMaterial.new()
			if not _mats.has("ball"):
				_mats.ball = Shader.new()
				_mats.ball.code = EYEBALL
			m.shader = _mats.ball
			m.set_shader_parameter("iris", Color(.80, .82, .75) if cloudy else F.eye)
			m.set_shader_parameter("middle", Color(.68, .73, .70) if cloudy else Color(.02, .02, .02))
			m.set_shader_parameter("rim", .8 if cloudy else .12)
			m.set_shader_parameter("pupil", F.pupil)
			_mats[key] = m
		var shape := form + " ball mesh"
		if not _mats.has(shape):
			var b := SphereMesh.new()
			b.radius = e[1]; b.height = e[1] * 2; b.radial_segments = 64; b.rings = 32
			_mats[shape] = b
		var ball := MeshInstance3D.new()
		ball.mesh = _mats[shape]
		ball.material_override = _mats[key]
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		ball.visibility_range_end = 40.0   # further off the eyes under them will do
		hold.add_child(ball)
		_eyes.append(ball)
		# set once and for all: like birds they cannot roll their eyes, and turn the head instead. cross: how much further
		# in toward the nose they point than their lids open; the little ones are a touch cross-eyed
		_roll_eye(_eyes.size() - 1, Basis(Vector3.UP, e[2] * (float(F.look) + .16 + float(F.get("cross", 0)))) * Vector3(.10, .04, e[2]).normalized())

func _roll_eye(i: int, y: Vector3) -> void:
	var x := y.cross(Vector3.UP).normalized()
	var turned := Basis(x, y, x.cross(y))
	var side: Vector3 = _balls[form][i][2] * Vector3.BACK
	_eyes[i].set_instance_shader_parameter("corner", (Basis(Vector3.UP, side.z * float(FORMS[form].look)) * (side * .30 + Vector3(.94, -.16, 0)).normalized()) * turned)   # by a basis from the right: into the ball's own directions
	_eyes[i].set_instance_shader_parameter("crown", Vector3.UP * turned)
	_eyes[i].transform = skel.get_bone_global_rest(_neck[2]).affine_inverse() * Transform3D(turned, _balls[form][i][0])

## Draws the third eyelids across, 0 to 1: a clear, milky skin that sweeps back from the front corner, as in birds.
func third(k: float) -> void:
	if is_equal_approx(k, _third): return
	_third = k
	for b in _eyes: b.set_instance_shader_parameter("third", k)

func blink() -> void:
	if _blink < 0: _blink = 0.0

## Blinks every few seconds, now and then twice; holds them shut while it strikes, to guard its eyes.
func _lids(dt: float, guard: bool, id: int) -> void:
	_next -= dt
	if _next <= 0:
		_blink = 0.0
		_count += 1
		var chance := fposmod(sin(id * 12.99 + _count * 78.23) * 43758.5, 1.0)
		_next = .55 if chance < .18 else 2.5 + chance * 5.5
	if guard and _blink < 0: _blink = 0.0
	if _blink < 0: return
	_blink = minf(_blink + dt, SWEEP) if guard else _blink + dt
	third(smoothstep(0.0, SWEEP, _blink) * (1.0 - smoothstep(SWEEP + .07, SWEEP * 2.2 + .07, _blink)))
	if _blink > SWEEP * 2.2 + .07: _blink = -1.0

## A point that rides on a bone but keeps the animal's own axes: +x forward, +y up. Holds things in metres.
func _mount(bone: String, at: Vector3) -> Node3D:
	var hold := BoneAttachment3D.new()
	skel.add_child(hold)
	hold.bone_name = bone
	var n := Node3D.new()
	hold.add_child(n)
	n.transform = skel.get_bone_global_rest(skel.find_bone(bone)).affine_inverse() * Transform3D(Basis().scaled(Vector3.ONE * (LENGTH / (Species.ALL.trex.sz * View.M))), at)
	return n

func _go(name: String, blend: float, speed := 1.0, from := -1.0) -> void:
	if clip != name:
		var phase := -1.0
		if stride.has(name) and stride.has(clip): phase = fposmod(ap.current_animation_position / ap.current_animation_length, 1.0)   # change gait mid-step, not mid-air
		clip = name
		ap.play(name, blend)
		if phase >= 0: ap.seek(phase * ap.current_animation_length)
	if from >= 0: ap.seek(from)
	ap.speed_scale = speed

func _once(name: String, blend: float, speed := 1.0, from := 0.0) -> void:
	clip = ""
	_go(name, blend, speed, from)
	_busy = (ap.current_animation_length - from) / speed - .1

## A still body, for a carcass that is still whole.
func lie() -> void:
	_go("idle", 0, 1, 0)
	ap.advance(0)
	_turn(_jaw, Vector3.FORWARD, .35)
	_turn(_neck[0], Vector3.FORWARD, .12)

func _turn(bone: int, axis: Vector3, angle: float) -> void:
	var up := skel.get_bone_global_pose(skel.get_bone_parent(bone)).basis.get_rotation_quaternion()
	skel.set_bone_pose_rotation(bone, up.inverse() * Quaternion(axis, angle) * up * skel.get_bone_pose_rotation(bone))

## Leans the pose toward one moment of another clip: w 0 to 1. For cutscenes, after it has been driven.
func layer(name: String, at: float, w: float, keep: Array[int] = []) -> void:
	if w <= .001: return
	var a := ap.get_animation(name)
	for i in a.get_track_count():
		var bone := skel.find_bone(a.track_get_path(i).get_concatenated_subnames())
		if bone < 0 or bone in keep: continue
		match a.track_get_type(i):
			Animation.TYPE_ROTATION_3D: skel.set_bone_pose_rotation(bone, skel.get_bone_pose_rotation(bone).slerp(a.rotation_track_interpolate(i, at), w))
			Animation.TYPE_POSITION_3D: skel.set_bone_pose_position(bone, skel.get_bone_pose_position(bone).lerp(a.position_track_interpolate(i, at), w))

## Turns the head by way of the neck. up and side in radians, tilt: ear toward the shoulder.
## Shared out from the chest to the skull: any one joint taking it all would wring the skin and feathers over it.
func aim(up: float, side: float, tilt := 0.0) -> void:
	for i in 4:
		var b := _chest if i == 0 else _neck[i - 1]
		_turn(b, Vector3.FORWARD, -up * REACH[i])
		_turn(b, Vector3.UP, side * REACH[i])
		if i > 0: _turn(b, Vector3.RIGHT, tilt * WRING[i])

## Opens the nostrils, 0 to 1. Only the grown one has the shape for it.
func flare(k: float) -> void:
	if _body.get_blend_shape_count() > 0: _body.set_blend_shape_value(0, k)

## Every frame the animal is drawn. now: simulation time, me: where the player is, dt: 0 while the game is paused.
func drive(e: Ent, now: float, me: Vector2, dt: float) -> void:
	if dt <= 0 and clip != "": return
	var here := Vector2(e.x, e.y)
	if dt > 0 and _at != Vector2.INF: _v = lerpf(_v, minf(here.distance_to(_at) / dt * View.M, 30.0), minf(1, dt * 8))
	_at = here
	_lids(dt, (clip == "bite" or clip == "headbutt") and absf(ap.current_animation_position - float(IMPACT[clip])) < .14, e.id)
	if not lead.is_empty():
		_go(lead.clip, lead.get("blend", .3), lead.get("speed", 1.0))
		ap.advance(dt)
		roll = 0.0
		return
	_busy -= dt
	var look := 0.0
	var pitch_up := 0.0
	var gape := 0.0
	var tilt := 0.0
	var nuz_env := 0.0
	var nuz_el := 0.0
	var nuz_side := 0.0
	var nuz_tilt := 0.0
	var to_me := clampf(Sim.wrap_angle(e.dir - atan2(me.y - e.y, me.x - e.x)), -1.1, 1.1)
	var first := clip == ""
	var speak := e.voice_t > now - 1.2
	if speak: gape = .22 * clampf((e.voice_t + 1.2 - now) * 2, 0, 1)
	if e.cuddle > now and not e.moving and e.mv == null:
		var dur := maxf(0.8, e.cuddle - e.nuzzle_start) if e.nuzzle_start > -50.0 else 2.2
		nuz_el = clampf(now - (e.nuzzle_start if e.nuzzle_start > -50.0 else (e.cuddle - 2.2)), 0.0, dur)
		nuz_env = smoothstep(0.0, 0.32, nuz_el) * smoothstep(dur, maxf(0.35, dur - 0.55), nuz_el)
		# Larger animal bows head down gently toward player; same-size sibling leans cheek in and rubs softly
		pitch_up = (-0.52 if e.scale > 0.45 else -0.18) * nuz_env
		nuz_side = sin(nuz_el * 4.6) * 0.30 * nuz_env
		nuz_tilt = sin(nuz_el * 4.6 + 0.55) * 0.44 * nuz_env
		third(maxf(_third, 0.65 * nuz_env))
	elif _blink < 0 and _third > 0.0:
		third(0.0)

	if e.mv != null:
		var mv: Dictionary = e.mv
		var k: String = mv.m.k
		var fresh: bool = _mv == null or not is_same(_mv, mv)
		_mv = mv
		if k == "charge":
			if fresh: _rammed = false
			if mv.ph == 0: _go("crouch", .25)
			elif mv.hit and not _rammed:
				_rammed = true
				_once("headbutt", .08, 1.0, .5)
			elif mv.ph == 1 and not _rammed: _gait(e, .15)
			elif _busy <= 0: _go("idle", .3)
		elif fresh:
			var name := "tail_swipe" if k == "tail" else "bite"
			_once(name, .12, float(IMPACT[name]) / (float(mv.m.wind) + float(mv.m.act) * .7))
	elif e.nip != null:
		if _nip == null or not is_same(_nip, e.nip): _once("headbutt", .12)
		_nip = e.nip
	elif e.stun > now:
		_busy = 0
		tilt = .3
		_go("crouch", .15)
	elif e.moving:
		_busy = 0
		_gait(e, .25)
	elif _busy > 0: pass
	elif e.roar_t > now - .6 and e.roar_t != _voice:
		_voice = e.roar_t
		_once("roar", .3, 1.0, .75)
	elif e.state == "eat" or e.job == "eat" or e.act == "feed": _go("eat", .45)
	elif e.act == "rest" and e.state != "fight" and e.state != "confront": _go("rest", 1.1)
	elif e.act == "drink" or e.act == "dig" or e.act == "sniff":
		_go("drink", .6)
		if e.act != "drink": look = sin(now * (5.0 if e.act == "dig" else 2.0) + e.id) * .3
	elif e.creep or e.state == "stalk": _go("crouch", .5)
	else:
		_go("idle", .4, 1.6 if e.state == "fight" or e.state == "confront" or e.mood > 1 else 1.0)
		if e.state == "confront" or e.mood > 1: gape = maxf(gape, .10 + .08 * sin(now * 1.7 + e.id))
		elif e.tag == "sibling" or e.tag == "mother": look = to_me * smoothstep(2.4, 1.6, absf(Sim.wrap_angle(e.dir - atan2(me.y - e.y, me.x - e.x))))   # family looks at you
		elif e.act == "watch": look = sin(now * .3 + e.id) * .35
	if e.mv == null:
		_mv = null
		if e.nip == null and (e.head_t > now or e.mood > 0) and _busy <= 0: look = to_me * (1.0 if e.head_t > now else .6)
	if nuz_env > 0.01:
		look = clampf(to_me + nuz_side, -1.2, 1.2)
	if e.nip == null: _nip = null
	if e.hurt_t > now - .22 and e.mv == null:
		tilt = .1
		gape = .3
	if _busy > 0: gape = 0.0
	if e.carrying: gape = .16
	if first and clip in LOOPS: ap.seek(fposmod(e.id * .37, 1.0) * ap.current_animation_length)
	ap.advance(dt)
	_look = lerpf(_look, look, 1.0 - exp(-dt * lerpf(5.0, 2.5, clampf(e.scale, 0, 1))))   # smoothly, the small ones quicker
	_gape = lerpf(_gape, gape, minf(1, dt * 10))
	roll = lerpf(roll, tilt, minf(1, dt * 14))
	if absf(_look) > .01 or absf(pitch_up) > .01 or absf(nuz_tilt) > .01:
		aim(pitch_up, _look, nuz_tilt)
	if nuz_env > 0.01 and not _tail.is_empty():
		var wag := sin(nuz_el * 7.2) * 0.24 * nuz_env
		for ti in _tail.size():
			_turn(_tail[ti], Vector3.UP, wag * (1.0 - ti * 0.16))
	if _gape > .01: _turn(_jaw, Vector3.FORWARD, _gape)

## Walk, run or stalk, with the legs keeping pace with the ground. Small ones step quicker, as real ones do.
func _gait(e: Ent, blend: float) -> void:
	var s := maxf(.05, e.scale)
	var quick := 1.0 / sqrt(s)
	var name := "run" if e.running or _v > 4.2 * sqrt(s) else "stalk" if e.creep or e.state == "stalk" else "walk"
	_go(name, blend, clampf(_v / (float(stride[name]) * s), .35, 1.45 * quick))
