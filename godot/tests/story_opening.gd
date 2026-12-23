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
var stills := { 1: 2.4, 2: 3.3, 3: 6.7, 4: 14.8, 5: 17.0, 6: 21.6, 7: 24.4, 8: 28.0, 9: 33.8, 10: 36.0, 11: 40.6, 12: 51.4, 13: 62.6, 14: 70.4 }
const LENGTH := 71.6
const PUSH: Array = [2.6, 5.7, 8.8, 12.5]      # three breaks, then out
# where the head points: time, turn, up, tilt, steps back, eye height (m), width of view
const HEAD: Array = [
	[0.0, .05, .30, .0, .0, .36, 75.0], [2.6, .06, .20, .0, .0, .36, 75.0], [4.6, .04, .10, .0, .0, .36, 75.0], [5.7, -.02, .02, .0, .0, .36, 75.0], [8.0, -.02, .0, .0, .0, .36, 75.0], [9.2, .03, -.08, .0, .0, .36, 75.0], [11.7, .03, -.06, .0, .0, .36, 75.0],
	[12.45, -.55, 1.16, .0, .0, .37, 75.0], [13.3, -.82, 1.28, .03, .0, .40, 73.0], [15.0, -.88, 1.32, .0, .0, .42, 70.0], [16.55, -.82, 1.28, .0, .0, .42, 68.0],
	[17.0, .34, .14, .04, .0, .43, 52.0], [17.5, .34, .12, .02, .0, .43, 52.0], [18.05, .34, .08, -.06, .45, .48, 60.0], [18.6, .32, .03, .01, .30, .45, 57.0], [19.8, .47, .0, .0, .15, .45, 55.0], [21.2, .49, .0, .0, .15, .45, 55.0], [22.2, .38, .0, -.05, .15, .45, 54.0], [23.4, .16, .0, -.03, .5, .44, 60.0],
	[24.4, .02, .0, .0, 1.0, .44, 67.0], [25.6, .0, -.05, .0, .8, .44, 62.0], [26.3, -.02, -.08, .0, .7, .44, 60.0], [26.75, -.02, -.05, .0, .75, .44, 60.0], [27.05, -.02, .05, .02, .85, .45, 60.0], [27.4, -.02, -.09, .0, .78, .44, 60.0], [27.75, -.02, .03, .02, .85, .45, 60.0], [28.4, .0, -.05, .0, .8, .44, 61.0],
	[29.2, .03, -.05, .0, .75, .44, 61.0], [29.65, .02, -.02, -.05, .95, .45, 61.0], [30.4, .02, -.05, .0, .8, .44, 60.0], [32.2, .02, -.03, .0, .85, .44, 60.0], [33.2, .02, .06, .0, .95, .43, 60.0],
	[34.6, -.05, .11, .0, 1.4, .42, 60.0], [37.0, -.05, .11, .0, 1.4, .42, 60.0],
	[39.8, -.06, .42, .0, 2.0, .44, 80.0], [42.4, -.06, .48, .0, 2.1, .44, 80.0],
	[45.2, -.05, .48, .0, 2.0, .45, 80.0], [47.6, -.02, .42, .0, 1.5, .47, 79.0], [50.6, .0, .30, .0, .4, .48, 74.0], [54.6, .02, .10, .0, .3, .50, 66.0],
	[57.2, .0, .05, .0, .3, .60, 66.0], [59.8, -.82, .05, .0, .0, .66, 64.0], [66.0, .80, .06, .0, .0, .66, 62.0], [68.4, .0, .0, .0, .0, .62, 70.0], [90.0, .0, .0, .0, .0, .62, 70.0]]
# Her way in and out is one walked line, worked out once: she curves in from the left, slows to a stop, later turns and goes.
const STOP := Vector2(14.9, -11.6)     # where she stands: ahead of you and to the left (y is to your right)
const FACE := 2.40                     # and which way she faces there (PI: at you)
const COMES := 18.0
const HALTS := [28.6, 33.6]            # starts to slow, stands. She turns to face you as she slows
const LEAVES := 47.8
const PACE := 5.6                      # units a second: 1.4 m/s, what her heavy walk is made for
const PACES := 14.467                  # units covered by one whole stride of it
var way: Array[Vector4] = []           # 60 a second: x, y, facing, how fast her feet go (m/s)
const MUM_HEAD: Array = [[0.0, .0, .0, .0], [32.6, .0, .0, .0], [33.6, .16, .0, .10], [34.6, -.10, .06, -.08], [35.6, .06, .10, .10], [37.4, .0, .10, .06], [39.9, .60, -.22, -.12], [41.9, .54, -.28, -.08], [43.1, .54, -.34, .62], [44.7, .52, -.36, .60], [45.9, .46, -.34, -.22], [46.8, .34, -.30, -.12], [47.9, .10, -.2, .0], [49.4, .0, .0, .0], [90.0, .0, .0, .0]]   # side, up, tilt
const BEND: Array = [[0.0, .0], [32.3, .0], [34.6, .96], [35.8, .99], [37.4, .97], [39.9, .30], [45.6, .25], [48.1, .0], [90.0, .0]]   # how far down she reaches
const SNIFFS: Array = [35.3, 35.9, 36.4, 37.1]
# The chicks. Close to you they are placed by where the head is: time, turn, distance, facing (0: away from you, PI: at you).
# For the begging, by where they stand: time, ahead, to the right, facing, and 1 to go there at an even pace.
var LEFT: Array = [hd(0, -1.9, 4.5, 1.2), hd(23.2, -1.8, 4.5, 1.2), hd(24.3, -.66, 2.0, 1.75), hd(25.5, -.52, 1.35, 2.0), hd(26.0, -.52, 1.35, 2.1), hd(26.7, -.40, 1.0, 2.45), hd(27.8, -.40, 1.0, 2.45), hd(28.6, -.46, 1.75, 2.25), hd(29.3, -.46, 1.75, 2.25), hd(29.85, -1.0, 2.0, 2.15), hd(31.0, -.88, 1.8, 2.2), hd(33.75, -.88, 1.8, 2.2), hd(34.75, -1.55, 2.5, 2.05), hd(38.0, -1.55, 2.5, 2.05),
	[39.6, 2.6, -2.2, .35],
	[40.1, 2.6, -2.4, .30], [40.9, 2.6, -2.4, .25, 1], [42.4, 4.11, -2.01, .25], [42.6, 4.11, -2.01, .15], [43.7, 4.11, -2.01, .15], [44.6, 5.0, -1.6, .10], [46.0, 5.0, -1.6, .10, 1], [47.5, 6.55, -1.45, .10], [49.6, 6.55, -1.45, .15], [90.0, 6.55, -1.45, .15]]
var RIGHT: Array = [hd(0, 2.0, 5.0, -1.30), hd(14.6, 2.0, 5.0, -1.30), hd(16.2, .9, 1.3, -2.1), hd(16.5, .9, 1.3, -2.1), hd(17.0, .78, 1.15, -1.25), hd(17.5, .78, 1.15, -1.25), hd(18.1, .80, 1.35, -1.25), hd(18.5, .80, 1.35, -1.28), hd(19.7, .46, 1.1, -1.38), hd(21.1, .46, 1.1, -1.38), hd(21.85, .36, .95, -2.75), hd(23.6, .36, .95, -2.75), hd(24.9, .66, 1.5, -2.3), hd(28.8, .66, 1.5, -2.3), hd(29.6, .25, .9, -2.35), hd(32.4, .25, .9, -2.35), hd(33.1, .45, 1.2, -2.3), hd(33.5, .50, 1.3, -2.25), hd(34.35, 1.15, 2.5, -1.75), hd(37.4, 1.15, 2.5, -1.75),
	[38.9, 2.5, 2.4, -.45],
	[39.6, 2.5, 2.7, -.45], [41.2, 2.5, 2.7, -.45], [42.2, 3.3, 1.9, -.45, 1], [43.7, 4.70, 1.22, -.45], [45.2, 4.70, 1.22, -.2], [46.6, 5.2, .75, -.12], [47.8, 5.2, .75, -.10, 1], [49.3, 6.75, .60, -.10], [90.0, 6.75, .60, .05]]
# time and clip; made for them, and only they have these
const ACTS := [
	[[24.35, "jump"], [27.85, "jump"], [39.45, "jump"], [40.9, "stumble"], [42.55, "jump"], [44.7, "jump"], [46.0, "stumble"], [48.0, "jump"], [50.2, "jump"], [52.6, "jump"]],
	[[38.95, "jump"], [40.15, "jump"], [42.2, "stumble"], [44.0, "jump"], [46.55, "jump"], [47.8, "stumble"], [49.8, "jump"], [51.8, "jump"]]]
const CHIRPS := [[23.6, 24.5, 25.4, 28.7, 38.2, 39.2, 40.5, 41.5, 43.0, 44.1, 45.1, 46.5, 47.6, 48.4, 49.6, 50.6, 51.8, 53.0],
	[20.0, 22.8, 29.75, 30.9, 38.6, 39.6, 40.4, 41.8, 43.1, 44.4, 45.5, 46.9, 48.3, 49.2, 50.2, 51.2, 52.2, 54.0]]
# head turned: time, side (+ its left), up, tilt
const PEER := [
	[[0.0, .0, .0, .0], [24.0, .0, .05, .0], [25.4, .10, .05, .10], [26.2, .0, -.05, .0], [26.7, .0, -.12, .0], [27.05, .0, .26, .06], [27.4, .0, -.20, .0], [27.75, .0, .20, .06], [28.3, .0, .05, .0], [29.2, .0, .05, .0], [29.8, .15, .12, -.12], [31.0, .0, .05, .0], [32.3, .0, .05, .0], [33.0, -.20, .50, .0], [33.8, -.10, .30, .0], [34.6, .20, .15, -.15], [37.6, .20, .20, .0], [39.0, .0, .0, .0], [90.0, .0, .0, .0]],
	[[0.0, .0, .02, .0], [16.6, .0, .02, .0], [17.0, .0, .06, .05], [17.5, .0, .0, -.03], [18.1, .0, .02, .0], [19.2, .0, .02, .0], [19.85, .30, .12, -.05], [20.5, .28, -.10, .06], [21.1, .30, .04, .0], [21.9, .80, .12, .42], [22.7, .76, -.08, .22], [23.5, .80, .06, .40], [24.9, .20, .0, .0], [28.8, .10, .0, .0], [29.7, .10, .20, -.08], [30.4, .16, .06, .12], [31.1, .10, .20, .05], [31.7, .05, .02, -.05], [32.3, .10, .05, .0], [33.0, .20, .50, .0], [33.8, .10, .30, .0], [34.6, -.20, .15, .15], [37.6, -.20, .20, .0], [39.0, .0, .0, .0], [90.0, .0, .0, .0]]]
# Right up against you, a chick is held by a point on its head to a spot in your view: time, how firmly, right, up, ahead (m)
const PINS := [
	[[0.0, .0, -.06, .0, .20], [26.0, .0, -.06, -.03, .20], [26.7, 1.0, -.02, -.05, .15], [27.05, 1.0, -.01, .035, .135], [27.4, 1.0, -.01, -.06, .145], [27.75, 1.0, -.01, .025, .135], [28.35, .0, -.05, -.02, .22], [90.0, .0, -.05, .0, .2]],
	[[0.0, .0, .55, -.02, .16], [15.6, .0, .55, -.02, .16], [15.9, 1.0, .50, -.02, .14], [16.42, 1.0, .42, -.02, .13], [16.64, 1.0, -.010, .0, .052], [16.95, 1.0, -.019, .001, .043], [17.2, 1.0, -.021, -.002, .044], [17.5, 1.0, -.018, .0, .044], [18.05, .0, .10, .0, .25], [19.0, .0, .05, -.03, .3], [28.8, .0, .08, -.04, .25], [29.7, 1.0, -.035, -.012, .15], [30.4, 1.0, -.03, -.022, .145], [31.1, 1.0, -.035, -.008, .15], [31.7, 1.0, -.03, -.03, .15], [32.3, 1.0, -.03, -.012, .17], [33.1, .0, .05, .04, .3], [90.0, .0, .05, .0, .3]]]
const NOSE := Vector3(5.6, 4.85, 0)       # those points, in the model's own metres
const EYE := Vector3(4.33, 5.31, -1.003)

var pace := [0.0, 0.0]        # how fast each chick is going, evened out
var still_w := [1.0, 1.0]
var calm := [1.0, 1.0]
var gaze := [Vector2.ZERO, Vector2.ZERO]
var shove := [Vector2.ZERO, Vector2.ZERO]   # how far her muzzle has moved each one, world units
var rush := [Vector2.ZERO, Vector2.ZERO]
var lean := [0.0, 0.0]
var girth := {}               # half her width at each place along and up her head and neck

static func hd(t: float, ang: float, d: float, face: float) -> Array:
	return [t, d * cos(ang) - 1.75 * cos(face), d * sin(ang) - 1.75 * sin(face), face]

func soft(u: float) -> float: return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)

func track(keys: Array, t: float) -> Array:
	var a: Array = keys[0]
	for b: Array in keys:
		if b[0] > t:
			var k := clampf((t - a[0]) / maxf(.001, b[0] - a[0]), 0, 1)
			if a.size() < 5 or a[4] != 1 or keys == HEAD: k = soft(k)
			var res := [t]
			for q in range(1, mini(a.size(), b.size())): res.append(lerpf(a[q], b[q], k))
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
	var k := track(keys, T) if e != mom else []
	var q := Vector2.ZERO
	if e == mom:
		if way.is_empty(): lay_way()
		var w := on_way(T)
		q = at(PI, 3.4) + Vector2(w.x, w.y).rotated(yaw)
		k = [T, 0.0, 0.0, w.z]
	else: q = at(PI, 3.4) + Vector2(k[1], k[2]).rotated(yaw) + shove[sibs.find(e)]
	var d := q.distance_to(Vector2(e.x, e.y))
	var turn := absf(Sim.wrap_angle(yaw + k[3] - e.dir)) if born else 0.0
	if e == mom: e.moving = born and (d / step > .28 or turn / step > .28)
	else:   # no flicker between standing and stepping
		var i := sibs.find(e)
		pace[i] = lerpf(pace[i], maxf(d, turn) / step if born else 0.0, minf(1, step * 10))
		e.moving = pace[i] > (.22 if e.moving else .45)
	e.running = false; e.state = "wander"; e.job = "idle"; e.act = ""; e.creep = false; e.mood = 0
	e.head_t = -99   # nobody turns to look at you unless the scene says so
	e.x = q.x; e.y = q.y; e.dir = yaw + k[3]

func lay_way() -> void:
	var dt := 1.0 / 60
	var n0 := int(HALTS[1] / dt)
	way.resize(int(92.0 / dt))
	var q := STOP
	var faced := FACE
	for i in range(n0, -1, -1):   # backwards from where she stops
		var t := i * dt
		var v: float = 0.0 if t < COMES - 2 else PACE * (1.0 - soft(clampf((t - HALTS[0]) / (HALTS[1] - HALTS[0]), 0, 1)))
		var h := FACE - .9 * (1.0 - soft(clampf((t - HALTS[0] + .5) / 5.3, 0, 1)))
		way[i] = Vector4(q.x, q.y, h, v * M + .75 * absf(h - faced) / dt * (1.0 - v / PACE))   # turning on the spot, she still steps
		faced = h
		q -= Vector2(cos(h), sin(h)) * v * dt
	q = STOP
	var was := FACE
	for i in range(n0, way.size()):
		var t := i * dt
		var h := lerpf(FACE, -.04, soft(clampf((t - LEAVES) / 8.6, 0, 1)))
		var v := PACE * soft(clampf((t - LEAVES - .2) / 4.6, 0, 1))
		q += Vector2(cos(h), sin(h)) * v * dt
		way[i] = Vector4(q.x, q.y, h, v * M + .75 * absf(h - was) / dt * (1.0 - v / PACE))
		was = h

func on_way(t: float) -> Vector4:
	var u := clampf(t * 60, 0, way.size() - 2)
	return way[int(u)].lerp(way[int(u) + 1], u - int(u))

func ramp(a: float, b: float, c: float, d: float) -> float: return smoothstep(a, b, T) * (1.0 - smoothstep(c, d, T))

func cue(t: float, name: String, what: Callable) -> void:
	if T >= t and not fired.has(name + str(t)):
		fired[name + str(t)] = 1
		what.call()

## a chick's beak: shut, but for the moment of each chirp
func gape(k: int) -> float:
	var g := 0.0
	for t: float in CHIRPS[k]:
		var u := (T - t) / .30
		if u > 0 and u < 1: g = maxf(g, pow(sin(PI * pow(u, .75)), .8))
	return g

func sounds() -> void:
	var v = main.view
	var s = main.sfx
	for t: float in PUSH: cue(t, "push", func() -> void: v.push_egg())
	cue(12.5, "light", func() -> void: glare.color.a = .5)
	for k in 2:
		for t: float in CHIRPS[k]: cue(t, "chirp%d" % k, func() -> void: s.play("chirp", [-.4, .5][k], .75))
	cue(16.42, "pop", func() -> void: s.play("rustle", .5, 1.0))
	cue(32.4, "rumble", func() -> void: s.play("mother", -.1, .8))
	for t: float in SNIFFS: cue(t, "sniff", func() -> void: s.play("sniff", 0, .9))
	cue(39.8, "croon", func() -> void: s.play("croon", 0, .9))
	for t: float in [60.0, 62.6, 65.0]: cue(t, "herd", func() -> void: s.play("honk", -.6 + (t - 59.6) * .2, .35))
	s.ambience(false, false, false, .5, step)

## a leap or a tumble, when it is time for one
func perform(k: int) -> void:
	var r := sibs[k].rig as RexRig
	if r == null: return
	r.lead = {}
	if sibs[k].moving:   # one steady patter, not breaking into a run and out again
		r.lead = { clip = "walk", blend = .3, speed = clampf(pace[k] * M / (float(r.stride.walk) * sibs[k].scale), .8, 3.2) }
	for a: Array in ACTS[k]:
		if T >= a[0] and T < a[0] + r.ap.get_animation(a[1]).length - .02:
			r.lead = { clip = a[1], blend = .13, speed = 1.0 }

## her clip, and the ground answering each foot that lands
func walk_mom() -> void:
	var r := mom.rig as RexRig
	if r == null: return
	var v := on_way(T).w
	var going := (T >= COMES and T < HALTS[1] - .45) or T >= LEAVES
	if going:
		var fresh := r.clip != "trudge"
		r.lead = { clip = "trudge", blend = .9, speed = v / 1.4 }
		if fresh:   # begin on the part of the stride that brings her to rest with both feet down
			var far := 0.0
			if T < HALTS[1]: for i in range(int(T * 60), int(HALTS[1] * 60)): far += way[i].w / M / 60
			r._go("trudge", .9, v / 1.4, fposmod(.60 - far / PACES, 1.0) * r.ap.get_animation("trudge").length)
	else: r.lead = { clip = "idle", blend = 1.3, speed = 1.0 }
	if r.clip != "trudge": stride_at = -1.0; return
	var ph := r.ap.current_animation_position / r.ap.current_animation_length
	if stride_at >= 0 and (ph < stride_at or (stride_at < .5 and ph >= .5)):
		var near := clampf(24.0 / maxf(20.0, Vector2(mom.x, mom.y).distance_to(at(PI, 3.4))), 0, 1)
		quake = near; quake_t = 0.0
		main.sfx.play("stepTitan", 0, .25 + .75 * near)
		print("foot %.2f near %.2f" % [T, near])
	stride_at = ph

## turns, tilts and beak, laid over whatever the body is doing
func act_chick(k: int) -> void:
	var r := sibs[k].rig as RexRig
	if r == null: return
	var body: Array[int] = []
	for b in r.skel.get_bone_count(): if b not in r._neck: body.append(b)
	still_w[k] = move_toward(still_w[k], .9 if r.clip == "idle" else .5, step * 3)
	r.layer("idle", 0.0, still_w[k], body)   # it looks where the scene says, not about at random
	calm[k] = move_toward(calm[k], 1.0 if r.lead.is_empty() or r.lead.clip == "walk" else .5, step * 3)
	var p := glide(PEER[k], T)
	var beg := ramp(37.6, 38.8, 58.0, 61.0)
	var want := Vector2.ZERO
	if beg > 0:   # up at her face, wherever it is
		var fwd := r.skel.global_transform.basis * (r.skel.get_bone_global_pose(r._neck[2]).basis * r.skel.get_bone_global_rest(r._neck[2]).basis.inverse() * Vector3.RIGHT)
		var to := spot(mom.rig, Vector3(4.2, 3.9, 0)) - spot(r, EYE * Vector3(1, 1, 0))
		var level := Vector2(to.x, to.z).length()
		want.y = clampf(atan2(to.y, level) - atan2(fwd.y, Vector2(fwd.x, fwd.z).length()), -.2, 1.15) * beg
		want.x = clampf(-Sim.wrap_angle(atan2(to.z, to.x) - sibs[k].dir), -.75, .75) * beg
	gaze[k] = (gaze[k] as Vector2).lerp(want, minf(1, step * 6))
	r.aim(p[2] * calm[k] + gaze[k].y, p[1] * calm[k] + gaze[k].x, p[3] * calm[k])
	r.skel.set_bone_pose_rotation(r._jaw, r.skel.get_bone_rest(r._jaw).basis.get_rotation_quaternion())
	r._turn(r._jaw, Vector3.FORWARD, .42 * gape(k))
	sibs[k].view.rotate_object_local(Vector3.RIGHT, lean[k])
	var pin := glide(PINS[k], T)
	if pin[1] > .001:
		var cam: Camera3D = main.view.cam
		var goal := cam.global_transform * Vector3(pin[2], pin[3], -pin[4])
		sibs[k].view.global_position += (goal - spot(r, EYE if k == 1 and T < 24 else NOSE)) * pin[1]
	nudge(k, r)
	r.watch(main.view.cam.global_position, .2 * (1.0 - beg))

## where a point of the resting model's head is now
func spot(r: RexRig, p: Vector3) -> Vector3:
	var b := r._neck[2]
	return r.skel.global_transform * (r.skel.get_bone_global_pose(b) * (r.skel.get_bone_global_rest(b).affine_inverse() * p))

const CELL := .1
func measure_her() -> void:
	var b: MeshInstance3D = (mom.rig as RexRig)._body
	var V: PackedVector3Array = b.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
	V.append_array(b.mesh.surface_get_arrays(1)[Mesh.ARRAY_VERTEX])
	for v in V:
		if v.x < 1.6 or v.y < 2.2: continue
		for dx in range(-1, 2):
			for dy in range(-1, 2):
				var c := Vector2i(int(floor(v.x / CELL)) + dx, int(floor(v.y / CELL)) + dy)
				girth[c] = maxf(girth.get(c, 0.0), absf(v.z))

## how far (m) a point is inside her, going toward one side (+1: her right); less than 0 is a gap. soft_edge: room she makes ahead of and below her
func inside_her(w: Vector3, side: float, room: float) -> float:
	var r := mom.rig as RexRig
	var best := -9.0
	for i in 3:
		var b := r._neck[i]
		var q := r.skel.get_bone_global_rest(b) * (r.skel.get_bone_global_pose(b).affine_inverse() * (r.skel.global_transform.affine_inverse() * w))
		if q.x < [1.6, 2.3, 3.0][i] or q.x > [2.5, 3.2, 6.0][i]: continue
		var c := Vector2i(int(floor(q.x / CELL)), int(floor(q.y / CELL)))
		var half: float = girth.get(c, 0.0)
		if room > 0 and half == 0.0:
			for n in range(1, int(room / CELL) + 1):
				var fall := smoothstep(1.0, .1, n * CELL / room)
				half = maxf(half, maxf(girth.get(c + Vector2i(0, n), 0.0), girth.get(c - Vector2i(n, 0), 0.0)) * fall)
		if half > 0: best = maxf(best, half - side * q.z)
	return best

## her muzzle moves them over: each is shifted just as far as it takes to stay clear of her skin
func nudge(k: int, r: RexRig) -> void:
	var let_go := smoothstep(37.6, 39.2, T)
	var was: Vector2 = shove[k]
	var goal: Vector2 = shove[k]
	if T >= 38.4: goal = Vector2.ZERO
	elif T > 32.0 and DisplayServer.get_name() != "headless":
		if girth.is_empty(): measure_her()
		var side := 1.0 if k == 0 else -1.0
		var baked := r._body.bake_mesh_from_current_skeleton_pose()
		var need := -9.0
		for s in 2:
			var V: PackedVector3Array = baked.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]
			for i in range(0, V.size(), 5): need = maxf(need, inside_her(r._body.global_transform * V[i], side, .3))
		need += .06
		var h := (mom.rig as RexRig).skel.global_transform.basis * ((mom.rig as RexRig).skel.get_bone_global_pose((mom.rig as RexRig)._neck[2]).basis * (mom.rig as RexRig).skel.get_bone_global_rest((mom.rig as RexRig)._neck[2]).basis.inverse() * Vector3.BACK) * side
		var out2 := Vector2(h.x, h.z).normalized()
		if need > 0: goal += out2 * need / M
	var w := 3.0 if T >= 38.4 else 11.0   # a spring: it gives, it does not jump
	rush[k] += ((goal - shove[k]) * w * w - rush[k] * 2.0 * w) * step
	shove[k] += rush[k] * step
	var gone: Vector2 = shove[k] - was
	sibs[k].view.global_position += Vector3(gone.x, 0, gone.y) * M
	lean[k] = lerpf(lean[k], clampf(gone.length() / step * .06, 0, .22) * (1 if k else -1) * (1.0 - let_go), minf(1, step * 6))
	if OS.has_environment("STORY_LOG"):
		var g := spot(r, NOSE)
		print("CH%d %.3f,%.4f,%.4f,%.4f,%s,%.3f" % [k, T, g.x, g.y, g.z, r.clip, shove[k].length() * M])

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
			var q := from_me([-.80, .37, .62][k], [6.7, 6.4, 6.9][k])
			ev[k].global_position = Vector3(q.x * M, stood(q) + Egg.stands(ev[k].basis, .165), q.y * M)
		card = Label.new()
		card.text = "Press  ✕  to leave the nest"
		card.add_theme_font_size_override("font_size", 46)
		card.add_theme_constant_override("outline_size", 10)
		card.add_theme_color_override("font_outline_color", Color(0, 0, 0, .7))
		card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 150)
		card.grow_horizontal = Control.GROW_DIRECTION_BOTH
		glare.get_parent().add_child(card)
		main.view.cam.near = .02
		main.stop = 1e9
		return
	var was := T
	if born: T += step
	stand(mom, []); stand(sibs[0], LEFT); stand(sibs[1], RIGHT)
	for k in 2: perform(k)
	if not born: print("begins at frame ", Engine.get_frames_drawn())
	born = true
	sounds()
	walk_mom()
	if main.view.egg: main.view.step_hatch(step)
	elif T > 14: sim.hatch = null; sim.mode = "play"
	glare.color.a = maxf(0, glare.color.a - step * .45)
	card.modulate.a = smoothstep(68.2, 69.4, T)
	var me := at(PI, 3.4)
	sim.p.x = me.x; sim.p.y = me.y; sim.p.yaw = yaw; sim.p.pitch = 0
	main.view.render(sim.time + T, step)
	act_mom()
	see()
	for k in 2: act_chick(k)
	for k: int in stills:
		if was < stills[k] and T >= stills[k]: grab(k)
	if T > maxf(0, stills.values().max()) + .3 and OS.has_environment("STORY_AT") or T > LENGTH: quit(0)

func act_mom() -> void:
	var r := mom.rig as RexRig
	if r == null: return
	var legs: Array[int] = []
	for n in ["thigh_l", "shin_l", "meta_l", "toe_l", "thigh_r", "shin_r", "meta_r", "toe_r"]: legs.append(r.skel.find_bone(n))
	legs.append(r._jaw)
	var low: float = glide(BEND, T)[1]
	var hips := r.skel.find_bone("hips")
	var planted := soft(clampf((T - HALTS[1] + .3) / 1.4, 0, 1)) * (1.0 - soft(clampf((T - LEAVES + 1.2) / 1.2, 0, 1)))   # while she walks only the front end reaches down
	var rest: Array[int] = []
	for b in r.skel.get_bone_count(): if b != hips and (b not in legs or b == r._jaw): rest.append(b)
	r.layer("drink", .3, low * planted, rest + ([r._jaw] as Array[int]))
	legs.append(hips)
	r.layer("drink", .3, low, legs)
	r.skel.set_bone_pose_rotation(r._jaw, r.skel.get_bone_pose_rotation(r._jaw).slerp(r.skel.get_bone_rest(r._jaw).basis.get_rotation_quaternion(), ramp(31.6, 33.6, 45.6, 47.6)))   # mouth shut: a nuzzle, not a bite
	var h := glide(MUM_HEAD, T)
	if r.clip == "idle":   # she looks where the scene says
		var others: Array[int] = []
		for b in r.skel.get_bone_count(): if b not in r._neck: others.append(b)
		r.layer("idle", 0.0, .85 * (1.0 - low) * ramp(37.6, 39.6, 46.0, 47.6), others)
	var puff := 0.0
	for t: float in SNIFFS:
		var u := (T - t) / .42
		if u > 0 and u < 1: puff = maxf(puff, sin(PI * pow(u, .7)))
	r.flare(maxf(puff, .15 * ramp(33.6, 34.6, 37.6, 38.6)))
	r.aim(h[2] + .035 * puff, h[1], h[3])
	r.watch(main.view.cam.global_position, .75 * ramp(33.0, 34.0, 47.0, 49.0))
	if OS.has_environment("STORY_LOG"):
		var row: Array[String] = ["%.3f" % T]
		for n in ["hips", "head", "toe_l", "toe_r"]:
			var g := r.skel.global_transform * r.skel.get_bone_global_pose(r.skel.find_bone(n)).origin
			row.append("%.4f,%.4f,%.4f" % [g.x, g.y, g.z])
		print("MUM ", ",".join(row), ",", r.clip)

func see() -> void:
	var h := glide(HEAD, T)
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
	if main.view.egg and main.view.egg.jolt > 0:   # each blow and each piece that falls is felt
		var j: float = main.view.egg.jolt * main.view.egg.jolt
		cam.rotate_object_local(Vector3.RIGHT, .022 * j * sin(T * 71))
		cam.rotate_object_local(Vector3.BACK, .016 * j * sin(T * 53 + 1))

func grab(k: int) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join("frame_%04d.png" % k))
	if mom.rig: print("frame ", k, "  snout ", main.view.cam.to_local((mom.rig as RexRig).jaw.global_position))
