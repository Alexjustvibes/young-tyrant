extends "res://tests/story_shots.gd"
## The opening as one unbroken first-person take, timed to Alexis's 14 storyboard frames. Rough: a moving storyboard.
## godot --path godot --script res://tests/story_opening.gd -- <folder>
## env STORY_DT: seconds per frame (default 1/24)   STORY_AT: comma-separated times to save instead of the 14 stills
var T := 0.0
var step := 1.0 / 24
var born := false
var card: Label
var fired := {}
var shut := Quaternion.IDENTITY
var stride_at := 0.0
var quake := 0.0          # what is left of the last footfall
var quake_t := 0.0
var stills := { 1: 3.0, 2: 10.6, 3: 12.1, 4: 15.6, 5: 17.35, 6: 19.7, 7: 24.8, 8: 29.8, 9: 34.2, 10: 37.9, 11: 43.4, 12: 51.0, 13: 60.0, 14: 68.4 }
const LENGTH := 70.0
# where the head points: time, turn, up, tilt, steps back, eye height (m), width of view
const HEAD: Array = [
	[0.0, .05, .30, .0, .0, .36, 75.0], [3.6, .04, .26, .0, .0, .36, 75.0], [6.0, .0, .04, .0, .0, .36, 75.0], [12.6, .0, .02, .0, .0, .36, 75.0], [13.6, .0, -.40, .03, .0, .40, 75.0],
	[15.0, -.05, -.34, .0, .0, .42, 75.0], [16.55, -.04, -.26, .0, .0, .42, 75.0],
	[16.95, .80, -.06, -.07, .9, .47, 78.0], [17.5, .74, -.12, .02, 1.0, .42, 72.0], [21.6, .76, -.09, .0, .9, .42, 66.0],
	[24.0, .34, -.08, .03, 1.4, .42, 68.0], [26.4, .32, -.06, .0, 1.4, .42, 68.0],
	[27.9, -.22, .05, .0, 1.4, .42, 72.0], [30.4, -.20, .07, -.02, 1.4, .42, 72.0], [33.4, -.04, .66, .0, 1.5, .42, 70.0], [35.0, -.03, .66, .0, 1.5, .42, 70.0],
	[36.8, -.12, .30, .02, 1.5, .42, 66.0], [38.6, -.12, .30, .02, 1.5, .41, 64.0], [39.3, -.06, .36, -.09, 1.7, .44, 64.0], [40.1, -.12, .30, .05, 1.6, .41, 64.0], [41.2, .0, .30, .0, 1.5, .42, 66.0],
	[42.6, .0, .04, .0, 1.5, .42, 74.0], [46.2, .0, .08, .0, 1.5, .42, 74.0], [49.0, .0, .22, .0, 1.5, .42, 76.0], [53.0, .02, .12, .0, 1.5, .42, 72.0],
	[56.0, .0, .04, .0, .2, .60, 62.0], [59.0, -.55, .05, -.02, .0, .66, 58.0], [62.2, .10, .05, .02, .0, .66, 50.0], [64.6, .60, .14, .0, .0, .66, 62.0], [66.8, .0, -.02, .0, .0, .62, 70.0], [90.0, .0, -.02, .0, .0, .62, 70.0]]
# where an animal stands, seen from your place in the nest: time, turn, distance, which way it faces (0: away from you, PI: at you)
const LEFT: Array = [[0.0, -1.75, 3.4, 1.2], [21.6, -1.75, 3.4, 1.2], [24.0, -.30, 2.9, 2.75], [26.6, -.34, 2.9, 2.75], [27.6, -.78, 3.2, .45], [30.4, -.80, 3.2, .45], [33.0, -.92, 3.3, .75], [35.0, -1.75, 3.9, 1.1], [41.0, -1.75, 3.9, 1.1],
	[42.0, -.72, 3.1, .60], [43.2, -.46, 3.6, .30], [44.6, -.56, 3.3, .42], [45.6, -.36, 4.1, .18], [48.0, -.44, 3.8, .16], [50.0, -.44, 3.8, .16], [51.4, -.33, 4.6, .06], [57.0, -.36, 4.6, .0], [60.0, -.46, 3.7, -.2], [90.0, -.46, 3.7, -.2]]
const RIGHT: Array = [[0.0, 2.4, 4.4, -1.5], [16.45, 2.4, 4.4, -1.5], [17.05, .98, 2.5, -2.05], [24.4, 1.00, 2.6, -2.05], [26.8, .72, 3.1, -2.3], [27.8, .74, 3.1, -1.0], [30.4, .80, 3.2, -1.0], [33.0, .92, 3.3, -.8], [35.0, 1.30, 3.7, -.95], [41.2, 1.30, 3.7, -.95],
	[42.3, .62, 3.0, -.65], [43.6, .32, 3.6, -.28], [44.9, .44, 3.3, -.42], [46.0, .18, 4.2, -.14], [48.0, .26, 3.9, -.12], [50.4, .26, 3.9, -.12], [51.9, .16, 4.7, .0], [57.0, .18, 4.7, .05], [60.0, .44, 3.5, .3], [90.0, .44, 3.5, .3]]
# she comes in from the left, stands at a slight angle, leans in, then turns and goes
const MOTHER: Array = [[0.0, -1.5, 84.0, 1.9], [24.4, -1.5, 84.0, 1.9], [29.0, -.76, 34.0, 2.62], [30.4, -.76, 34.0, 2.62], [33.8, -.36, 23.0, 2.98], [35.0, -.36, 23.0, 2.98], [36.7, -.14, 21.8, 2.98], [41.4, -.14, 21.8, 2.98],
	[43.2, -.22, 22.0, 3.0], [46.4, -.22, 22.0, 3.0], [50.0, -.06, 25.0, 1.35], [53.0, .06, 34.0, .30], [70.0, .02, 122.0, -.05], [90.0, .02, 200.0, -.05]]
const WALKS: Array = [[24.4, 29.0], [30.4, 33.8], [35.0, 36.7], [41.6, 43.2], [46.4, 90.0]]   # when she is stepping
# head turned: time, side (+ her left), up, tilt. The chicks flick from one eye to the other, as birds do
const PEER: Array = [[17.0, .0, .1, .0], [17.35, .0, .1, .0], [17.5, .85, .05, .22], [18.3, .85, .05, .22], [18.45, -.85, .08, -.22], [19.2, -.85, .08, -.22], [19.35, .85, .0, .30], [20.3, .85, .0, .30], [20.45, -.80, .1, -.25], [21.3, -.80, .1, -.25], [21.5, .5, .05, .1], [24.0, .5, .05, .1], [25.0, .0, .0, .0]]
const MUM_HEAD: Array = [[0.0, .0, .0, .0], [28.6, .0, .0, .0], [29.4, .10, .0, .16], [30.4, .10, .0, .16], [32.6, .0, -.30, .0], [33.8, .22, -.34, .10], [34.6, -.16, -.36, -.08], [35.2, -.16, -.34, -.05], [36.7, -.58, .20, .26], [40.8, -.58, .20, .26], [42.6, .12, -.35, .0], [44.0, -.16, -.38, .0], [45.6, .05, -.30, .0], [47.2, .0, .0, .0], [90.0, .0, .0, .0]]
const BEND: Array = [[0.0, .0], [24.4, .62], [30.4, .62], [33.2, .0], [35.0, .0], [36.9, .72], [38.7, .72], [39.3, .80], [40.2, .74], [40.8, .72], [42.6, .0], [90.0, .0]]   # how far down she reaches
const SNIFFS: Array = [37.2, 37.75, 38.2, 40.4]
const HOPS := [   # each chick's leaps: when, how high (m), how long
	[[41.6, .13, .42], [42.9, .20, .48], [44.0, .10, .36], [45.0, .22, .50], [46.7, .16, .44], [48.2, .12, .4]],
	[[16.62, .07, .30], [41.9, .18, .46], [43.2, .10, .38], [44.3, .22, .50], [45.5, .13, .42], [47.3, .18, .46], [49.0, .12, .4]]]

func soft(u: float) -> float: return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)

func track(keys: Array, t: float) -> Array:
	var a: Array = keys[0]
	for b: Array in keys:
		if b[0] > t:
			var k := soft(clampf((t - a[0]) / maxf(.001, b[0] - a[0]), 0, 1))
			var res := [t]
			for q in range(1, b.size()): res.append(lerpf(a[q], b[q], k))
			return res
		a = b
	return a

## the same, but passing through each key without stopping: for walking
func glide(keys: Array, t: float) -> Array:
	for i in range(1, keys.size()):
		if keys[i][0] > t:
			var p: Array = keys[maxi(0, i - 2)]
			var a: Array = keys[i - 1]
			var b: Array = keys[i]
			var n: Array = keys[mini(keys.size() - 1, i + 1)]
			var h: float = b[0] - a[0]
			var u: float = (t - a[0]) / h
			var res := [t]
			for q in range(1, b.size()):
				var s: float = (b[q] - a[q]) / h
				var s0: float = (a[q] - p[q]) / maxf(.001, a[0] - p[0])
				var s1: float = (n[q] - b[q]) / maxf(.001, n[0] - b[0])
				var m0 := 0.0 if s * s0 <= 0 else 2 * s * s0 / (s + s0)
				var m1 := 0.0 if s * s1 <= 0 else 2 * s * s1 / (s + s1)
				res.append((2 * u * u * u - 3 * u * u + 1) * a[q] + (u * u * u - 2 * u * u + u) * h * m0 + (3 * u * u - 2 * u * u * u) * b[q] + (u * u * u - u * u) * h * m1)
			return res
	return keys[-1]

func from_me(ang: float, d: float) -> Vector2: return at(PI, 3.4) + Vector2(cos(yaw + ang), sin(yaw + ang)) * d

func stand(e: Ent, keys: Array) -> void:
	var k := glide(keys, T) if e == mom else track(keys, T)
	var q := from_me(k[1], k[2])
	var d := q.distance_to(Vector2(e.x, e.y))
	var turn := absf(Sim.wrap_angle(yaw + k[3] - e.dir)) if born else 0.0
	e.moving = born and (d / step > .28 or turn / step > .28)
	e.running = false; e.state = "wander"; e.job = "idle"; e.act = ""; e.creep = false; e.mood = 0
	e.head_t = -99   # nobody turns to look at you unless the scene says so
	e.x = q.x; e.y = q.y; e.dir = yaw + k[3]

func ramp(a: float, b: float, c: float, d: float) -> float: return smoothstep(a, b, T) * (1.0 - smoothstep(c, d, T))

func cue(t: float, name: String, what: Callable) -> void:
	if T >= t and not fired.has(name + str(t)):
		fired[name + str(t)] = 1
		what.call()

func cheep(e: Ent, pan: float, vol: float) -> void:
	main.sfx.play("chirp", pan, vol)
	e.voice_t = main.sim.time + T - .35

func sounds() -> void:
	var v = main.view
	var s = main.sfx
	for t: float in [5.4, 7.4, 9.4, 11.2, 12.5]: cue(t, "push", func() -> void: v.push_egg())
	cue(12.5, "light", func() -> void: glare.color.a = .5)
	for t: float in [14.4, 16.5, 16.9, 18.35, 19.25, 20.4]: cue(t, "chirp", func() -> void: cheep(sibs[1], .6, .4 if t < 16 else .7))
	for t: float in [23.2, 24.6]: cue(t, "chirp2", func() -> void: cheep(sibs[0], -.5, .7))
	cue(28.2, "rumble", func() -> void: s.play("mother", -.3, .9))
	for t: float in SNIFFS: cue(t, "sniff", func() -> void: s.play("sniff", 0, .9))
	cue(39.1, "croon", func() -> void: s.play("croon", 0, .9))
	for t: float in [41.5, 42.4, 43.1, 44.1, 44.8, 45.7, 46.9, 48.3]: cue(t, "beg", func() -> void: cheep(sibs[0], -.4, .8))
	for t: float in [41.9, 42.8, 43.7, 44.4, 45.3, 46.3, 47.4, 49.1]: cue(t, "beg2", func() -> void: cheep(sibs[1], .4, .8))
	for t: float in [59.2, 61.6, 64.0]: cue(t, "herd", func() -> void: s.play("honk", -.5 + (t - 59.0) * .2, .35))
	s.ambience(false, false, false, .5, step)

## her clip, and the ground answering each foot that lands
func walk_mom() -> void:
	var r := mom.rig as RexRig
	if r == null: return
	var going := false
	for w: Array in WALKS: going = going or (T >= w[0] and T < w[1])
	var v := r._v
	r.lead = { clip = "trudge", blend = .45, speed = clampf(v / 1.4, .72, 1.12) } if going else { clip = "idle", blend = .7, speed = 1.0 }
	if r.clip != "trudge": stride_at = -1.0; return
	var ph := r.ap.current_animation_position / r.ap.current_animation_length
	if stride_at >= 0 and (ph < stride_at or (stride_at < .5 and ph >= .5)):
		var near := clampf(24.0 / maxf(20.0, Vector2(mom.x, mom.y).distance_to(at(PI, 3.4))), 0, 1)
		quake = near; quake_t = 0.0
		main.sfx.play("stepTitan", 0, .25 + .75 * near)
		print("foot %.2f near %.2f" % [T, near])
	stride_at = ph

func hop(e: Ent, list: Array) -> void:
	e.hop = 0.0
	for h: Array in list:
		var u: float = (T - h[0]) / h[2]
		if u > 0 and u < 1: e.hop = h[1] * 4 * u * (1 - u)

## the wobble of a landing, and the lean of a leap
func stumble(e: Ent, list: Array, flip: float) -> void:
	if e.view == null: return
	for i in list.size():
		var h: Array = list[i]
		var u: float = (T - h[0]) / h[2]
		if u > 0 and u < 1: e.view.rotate_object_local(Vector3.BACK, 2.0 * h[1] * cos(u * PI))
		elif u >= 1 and u < 3.2:
			var k: float = exp(-(u - 1) * 1.7) * minf(1.0, h[1] / .12)
			e.view.rotate_object_local(Vector3.RIGHT, flip * (1 if i % 2 else -1) * .34 * k * sin((u - 1) * 5.2))
			e.view.rotate_object_local(Vector3.BACK, -.20 * k * sin((u - 1) * 4.0))
	var b := e.view.global_basis.orthonormalized()   # tipped over, it still stands on its toes
	e.view.position.y += .20 * absf(b.x.y) + .11 * absf(b.z.y)

func _step() -> void:
	f += 1
	var sim: Sim = main.sim
	if f == 2: main.begin(SEED)
	if sim.seed != SEED or main.hud.loading.visible: return
	if sim.mode == "chapter": sim.chap_end = 0
	if not ready:
		if sim.mode != "hatch" or f < 60: return
		setup()
		if OS.has_environment("STORY_DT"): step = OS.get_environment("STORY_DT").to_float()
		if OS.has_environment("STORY_AT"):
			stills.clear()
			for q in OS.get_environment("STORY_AT").split(","): stills[int(q.to_float() * 100)] = q.to_float()
		var nv: Node3D = main.view.nest_view
		main.view.egg.lies_in(nv.position)
		main.view.egg.group.rotation.y = -yaw
		var ev: Array[Node3D] = nv.get_meta("eggs")
		for k in 3:
			var q := from_me([-.68, .37, .62][k], [5.7, 6.4, 6.9][k])
			ev[k].global_position = Vector3(q.x * M, stood(q) + Egg.stands(ev[k].basis, .165), q.y * M)
		card = Label.new()
		card.text = "Press  ✕  to leave the nest"
		card.add_theme_font_size_override("font_size", 46)
		card.add_theme_constant_override("outline_size", 10)
		card.add_theme_color_override("font_outline_color", Color(0, 0, 0, .7))
		card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 150)
		card.grow_horizontal = Control.GROW_DIRECTION_BOTH
		glare.get_parent().add_child(card)
		main.stop = 1e9
		return
	var was := T
	if born: T += step
	stand(mom, MOTHER); stand(sibs[0], LEFT); stand(sibs[1], RIGHT)
	for k in 2: hop(sibs[k], HOPS[k])
	if not born: print("begins at frame ", Engine.get_frames_drawn())
	born = true
	sounds()
	walk_mom()
	if main.view.egg: main.view.step_hatch(step)
	elif T > 14: sim.hatch = null; sim.mode = "play"
	glare.color.a = maxf(0, glare.color.a - step * .45)
	card.modulate.a = smoothstep(67.0, 67.8, T)
	var me := at(PI, 3.4)
	sim.p.x = me.x; sim.p.y = me.y; sim.p.yaw = yaw; sim.p.pitch = 0
	main.view.render(sim.time + T, step)
	act_mom()
	for k in 2:
		var r := sibs[k].rig as RexRig
		if r == null: continue
		var p := track(PEER, T) if k == 1 else [0, .0, .0, .0]
		r.aim(p[2] + .55 * ramp(30.6, 32.4, 41.0, 41.6) + .20 * ramp(27.4, 28.2, 30.6, 32.4) + .62 * ramp(41.4, 42.0, 48.0, 50.0), p[1], p[3])
		stumble(sibs[k], HOPS[k], 1.0 if k else -1.0)
	see()
	for k: int in stills:
		if was < stills[k] and T >= stills[k]: grab(k)
	if T > maxf(0, stills.values().max()) + .3 and OS.has_environment("STORY_AT") or T > LENGTH: quit(0)

func act_mom() -> void:
	var r := mom.rig as RexRig
	if r == null: return
	var legs: Array[int] = []
	for n in ["thigh_l", "shin_l", "meta_l", "toe_l", "thigh_r", "shin_r", "meta_r", "toe_r"]: legs.append(r.skel.find_bone(n))
	if r.clip == "trudge": legs.append(r.skel.find_bone("hips"))   # still walking: only the front end reaches down
	else: legs.clear()
	legs.append(r._jaw)
	r.layer("drink", .3, track(BEND, T)[1], legs)
	r.skel.set_bone_pose_rotation(r._jaw, r.skel.get_bone_pose_rotation(r._jaw).slerp(r.skel.get_bone_rest(r._jaw).basis.get_rotation_quaternion(), ramp(33, 35, 42, 43)))   # mouth shut: a nuzzle, not a bite
	var h := track(MUM_HEAD, T)
	var puff := 0.0
	for t: float in SNIFFS:
		var u := (T - t) / .42
		if u > 0 and u < 1: puff = maxf(puff, sin(PI * pow(u, .7)))
	r.flare(maxf(puff, .15 * ramp(36, 37, 41, 42)))
	r.aim(h[2] + .035 * puff, h[1], h[3])

func see() -> void:
	var h := track(HEAD, T)
	var cam: Camera3D = main.view.cam
	var breath := sin(T * 1.9) * .004
	var pos := from_me(PI, h[4])
	quake_t += step
	var q := quake * exp(-quake_t * 5.5)
	var c := Vector3(pos.x * M, stood(at(PI, 3.4)) + h[5] + breath - .012 * q * cos(quake_t * 34), pos.y * M)
	cam.fov = h[6]
	cam.look_at_from_position(c, c + Vector3(cos(yaw + h[1]) * cos(h[2]), sin(h[2]), sin(yaw + h[1]) * cos(h[2])), Vector3.UP)
	cam.rotate_object_local(Vector3.BACK, h[3] + sin(T * .8) * .006 + .006 * q * sin(quake_t * 27))
	cam.rotate_object_local(Vector3.RIGHT, -.011 * q * cos(quake_t * 31))

func grab(k: int) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("frame_%04d.png" % k))
	if mom.rig: print("frame ", k, "  snout ", main.view.cam.to_local((mom.rig as RexRig).jaw.global_position))
