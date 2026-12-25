class_name Opening
extends RefCounted
## The opening: one unbroken first-person take, after Alexis's 14 storyboard frames. You push out of the egg yourself;
## then your family's first minute plays round you while you can glance about; then you leave the nest when you like.
## Time T runs along the scene. In the egg it waits for each of your pushes, and at the end it waits for you again.
## main.gd owns it: begin() when the chapter opens, before() and after() round every drawn frame, until it is done.
const M := .25                         # metres in one world unit
const PUSH: Array = [2.6, 5.7, 8.8, 12.5]      # three breaks, then out
const WAIT: Array = [2.55, 5.65, 8.75, 12.0]   # T stops here until you push
const OUT := 12.5
const FREE := 17.4                     # from here you can look about a little
const LEAVE := 64.4                    # the scene is over; the nest is yours to leave
const BELOW := .49                     # metres
const HERD := 13                       # animals grazing in the distance
const GRAZE := 500                     # and how far off the nearest of them may be: 125 m
# where the head points: time, turn, up, tilt, steps back, eye height (m), width of view
const HEAD: Array = [
	[0.0, .05, .30, .0, .0, .36, 75.0], [2.6, .06, .20, .0, .0, .36, 75.0], [4.6, .04, .10, .0, .0, .36, 75.0], [5.7, -.02, .02, .0, .0, .36, 75.0], [8.0, -.02, .0, .0, .0, .36, 75.0], [9.2, .03, -.08, .0, .0, .36, 75.0], [11.7, .03, -.06, .0, .0, .36, 75.0],
	[12.45, -.55, 1.16, .0, .0, .37, 75.0], [13.3, -.82, 1.28, .03, .0, .40, 73.0], [15.0, -.88, 1.32, .0, .0, .42, 70.0], [16.3, -.82, 1.28, .0, .0, .42, 68.0],
	[17.1, .34, .0, .02, .0, .43, 52.0], [18.5, .34, .0, -.01, .0, .43, 51.0], [19.1, .36, .01, .0, .15, .45, 54.0], [19.8, .47, .0, .0, .15, .45, 55.0], [21.2, .49, .0, .0, .15, .45, 55.0], [22.2, .38, .0, -.05, .15, .45, 54.0], [23.4, .16, .0, -.03, .5, .44, 60.0],
	[24.4, .02, .0, .0, 1.0, .44, 67.0], [25.6, .0, -.05, .0, .8, .44, 62.0], [26.3, -.02, -.08, .0, .7, .44, 60.0], [26.75, -.02, -.05, .0, .75, .44, 60.0], [27.05, -.02, .05, .02, .85, .45, 60.0], [27.4, -.02, -.09, .0, .78, .44, 60.0], [27.75, -.02, .03, .02, .85, .45, 60.0], [28.4, .0, -.05, .0, .8, .44, 61.0],
	[29.2, .03, -.05, .0, .75, .44, 61.0], [29.65, .02, -.02, -.05, .95, .45, 61.0], [30.4, .02, -.05, .0, .8, .44, 60.0], [32.2, .02, -.03, .0, .85, .44, 60.0], [33.2, .02, .06, .0, .95, .43, 60.0],
	[34.6, -.05, .11, .0, 1.4, .42, 60.0], [37.0, -.05, .11, .0, 1.4, .42, 60.0],
	[39.8, -.06, .42, .0, 2.0, .44, 80.0], [42.4, -.06, .48, .0, 2.1, .44, 80.0],
	[45.2, -.05, .48, .0, 2.0, .45, 80.0], [47.6, -.02, .42, .0, 1.5, .47, 79.0], [50.6, .0, .30, .0, .4, .48, 74.0], [54.6, .02, .10, .0, .3, .50, 66.0],
	[57.2, .0, .05, .0, .3, .60, 66.0], [59.4, -.82, .05, .0, .0, .66, 64.0], [62.0, .80, .06, .0, .0, .66, 62.0], [63.8, .0, .0, .0, .0, .62, 70.0], [9000.0, .0, .0, .0, .0, .62, 70.0]]
# Her way in and out is one walked line, worked out once: she curves in from the left, slows to a stop, later turns and goes.
const STOP := Vector2(14.9, -11.6)     # where she stands: ahead of you and to the left (y is to your right)
const FACE := 2.40                     # and which way she faces there (PI: at you)
const COMES := 18.0
const HALTS := [28.6, 33.6]            # starts to slow, stands. She turns to face you as she slows
const LEAVES := 47.8
const PACE := 5.6                      # units a second: 1.4 m/s, what her heavy walk is made for
const PACES := 14.467                  # units covered by one whole stride of it
var way: Array[Vector4] = []           # 60 a second: x, y, facing, how fast her feet go (m/s)
const MUM_HEAD: Array = [[0.0, .0, .0, .0], [32.6, .0, .0, .0], [33.6, .16, .0, .10], [34.6, -.10, .06, -.08], [35.6, .06, .10, .10], [37.4, .0, .10, .06], [39.9, .22, -.06, .0], [42.0, .20, .24, .0], [42.9, .20, .26, .0], [44.0, .20, .26, .24], [44.8, .20, .26, .24], [46.0, .18, .22, .0], [47.9, .10, -.1, .0], [49.4, .0, .0, .0], [90.0, .0, .0, .0]]   # side, up, tilt
# Her neck may lean aside, but her face is turned straight at you, except while she sniffs: time, how much
const AT_YOU: Array = [[0.0, .0], [24.0, .0], [28.0, 1.0], [32.4, 1.0], [33.8, .0], [37.8, .0], [40.2, 1.0], [46.6, 1.0], [48.4, .0], [90.0, .0]]
# and whom she faces then: 0 you, 1 the two little ones. Their begging draws her eyes down to them; she tilts her head at them once, and goes
const AT_THEM: Array = [[0.0, .0], [40.3, .0], [42.1, 1.0], [90.0, 1.0]]
const DOWN := Vector2(1.90, -1.08)      # turn (PI: at you) and pitch of that look
const BEND: Array = [[0.0, .0], [32.3, .0], [34.6, .85], [35.8, .888], [37.4, .875], [39.9, .30], [45.6, .25], [48.1, .0], [90.0, .0]]   # how far down she reaches
const SNIFFS: Array = [35.3, 35.9, 36.4, 37.1]
# The chicks. Close to you they are placed by where the head is: time, turn, distance, facing (0: away from you, PI: at you).
# For the begging, by where they stand: time, ahead, to the right, facing, and 1 to go there at an even pace.
var LEFT: Array = [hd(0, -1.9, 4.5, 1.2), hd(23.2, -1.8, 4.5, 1.2), hd(24.3, -.66, 2.0, 2.48), hd(25.5, -.52, 1.35, 2.62), hd(26.0, -.52, 1.35, 2.62), hd(26.7, -.40, 1.0, 2.74), hd(27.8, -.40, 1.0, 2.74), hd(28.6, -.46, 1.75, 2.62), hd(29.3, -.46, 1.75, 2.62), hd(29.85, -1.0, 2.0, 2.15), hd(31.0, -.88, 1.8, 2.2), hd(33.75, -.88, 1.8, 2.2), hd(34.75, -1.55, 2.5, 2.05), hd(38.0, -1.55, 2.5, 2.05),
	[39.6, 1.9, -2.8, .35],
	[40.1, 1.9, -3.0, .30], [41.1, 1.9, -3.0, .25, 1], [42.4, 4.11, -2.01, .25], [42.6, 4.11, -2.01, .15], [43.7, 4.11, -2.01, .15], [44.6, 5.0, -1.6, .10], [46.0, 5.0, -1.6, .10, 1], [47.5, 6.55, -1.45, .10], [49.6, 6.55, -1.45, .15], [56.6, 6.55, -1.45, .15], [58.8, 6.45, -2.15, 2.92], [90.0, 6.45, -2.15, 2.92]]
var RIGHT: Array = [hd(0, 2.0, 5.0, -1.30), hd(14.6, 2.0, 5.0, -1.30), hd(15.9, .34, 1.1, -2.80), hd(18.3, .34, 1.1, -2.80), hd(19.2, .44, 1.5, -2.70), hd(20.0, .46, 1.3, -2.68), hd(21.1, .46, 1.3, -2.68), hd(22.0, .40, 1.25, -2.74), hd(23.6, .40, 1.25, -2.74), hd(24.9, .62, 1.6, -2.52), hd(28.8, .62, 1.6, -2.52), hd(29.6, .25, 1.0, -2.70), hd(32.4, .25, 1.0, -2.70), hd(33.1, .45, 1.2, -2.3), hd(33.5, .50, 1.3, -2.25), hd(34.35, 1.15, 2.5, -1.75), hd(37.4, 1.15, 2.5, -1.75),
	[38.9, 2.5, 2.4, -.45],
	[39.6, 2.5, 2.7, -.45], [41.2, 2.5, 2.7, -.45], [42.2, 3.3, 1.9, -.45, 1], [43.7, 4.70, 1.22, -.45], [45.2, 4.70, 1.22, -.2], [46.6, 5.2, .75, -.12], [47.8, 5.2, .75, -.10, 1], [49.3, 6.75, .60, -.10], [56.6, 6.75, .60, -.05], [58.0, 6.75, 1.0, -.25], [60.3, 6.65, 1.15, -3.0], [90.0, 6.65, 1.15, -3.0]]
# time and clip; made for them, and only they have these
const ACTS := [
	[[24.35, "jump"], [27.85, "jump"], [41.0, "stumble"], [42.55, "jump"], [44.7, "jump"], [46.0, "stumble"], [48.0, "jump"], [50.2, "jump"], [52.6, "jump"]],
	[[38.95, "jump"], [40.15, "jump"], [42.2, "stumble"], [44.0, "jump"], [46.55, "jump"], [47.8, "stumble"], [49.8, "jump"], [51.8, "jump"]]]
const CHIRPS := [[23.6, 24.5, 25.4, 28.7, 38.2, 39.2, 40.5, 41.5, 43.0, 44.1, 45.1, 46.5, 47.6, 48.4, 49.6, 50.6, 51.8, 53.0],
	[20.0, 22.8, 29.75, 30.9, 38.6, 39.6, 40.4, 41.8, 43.1, 44.4, 45.5, 46.9, 48.3, 49.2, 50.2, 51.2, 52.2, 54.0]]
# Their faces are turned straight at you, but for these moments (sniffing, nuzzling, looking up at her): time, away to its
# left, up, tilt. All of it flows; nothing snaps.
const PEER := [
	[[0.0, .0, .0, .0], [24.6, .0, .0, .0], [25.5, .0, .0, .12], [26.4, .0, -.04, .0], [27.05, .0, .10, .05], [27.4, .0, -.08, .0], [27.75, .0, .08, .04], [28.4, .0, .0, .0], [29.9, .0, .0, -.16], [31.4, .0, .0, .0], [32.3, .0, .0, .0], [33.2, .0, .22, .0], [34.6, .0, .10, -.10], [37.6, .0, .05, .0], [90.0, .0, .0, .0]],
	[[0.0, .0, .0, .0], [17.2, .0, .0, .0], [18.1, .0, .0, .07], [19.2, .0, .0, .0], [20.1, .10, -.16, .0], [20.7, .04, -.10, .06], [21.3, .0, -.04, .0], [22.3, .0, .0, .20], [23.4, .0, .0, .16], [24.6, .0, .0, .0], [28.8, .0, .0, .0], [29.8, .08, .10, -.06], [30.5, .10, .0, .10], [31.2, .06, .10, .04], [32.2, .0, .0, .0], [33.2, .0, .22, .0], [34.6, .0, .10, .10], [37.6, .0, .05, .0], [90.0, .0, .0, .0]]]
# Right up against you, a chick is held by a point on its head to a spot in your view: time, how firmly, right, up, ahead (m)
const PINS := [
	[[0.0, .0, -.06, .0, .20], [26.0, .0, -.06, -.03, .20], [26.7, 1.0, -.02, -.05, .15], [27.05, 1.0, -.01, .035, .135], [27.4, 1.0, -.01, -.06, .145], [27.75, 1.0, -.01, .025, .135], [28.35, .0, -.05, -.02, .22], [90.0, .0, -.05, .0, .2]],
	[[0.0, .0, .0, .02, .32], [15.5, .0, .0, .02, .32], [15.8, 1.0, .0, .02, .32], [17.0, 1.0, .0, .034, .31], [18.0, 1.0, .0, .046, .27], [18.5, 1.0, .0, .046, .275], [19.4, .0, .02, .0, .36], [28.8, .0, .08, -.04, .25], [29.7, 1.0, -.035, -.012, .15], [30.4, 1.0, -.03, -.022, .145], [31.1, 1.0, -.035, -.008, .15], [31.7, 1.0, -.03, -.03, .15], [32.3, 1.0, -.03, -.012, .17], [33.1, .0, .05, .04, .3], [90.0, .0, .05, .0, .3]]]
const NOSE := Vector3(5.14, 4.08, 0)      # that point, in the model's own metres. The other is between the eyes
# where the second chick is first seen: held there, level, before you look down from the sky and find it
const MEET := .34

# her muzzle moves the nearer chick over, just enough to stay clear of her skin: time, how far along, how far it leans.
# Measured once against both skins (it is the same every time) because measuring takes longer than a frame.
const NUDGE: Array = [[33.80, .0, .0], [33.86, .31, .055], [33.90, .607, .096], [33.944, .80, .127], [33.985, .93, .150], [34.06, 1.0, .11], [34.2, 1.0, .045], [34.4, 1.0, .011], [34.6, 1.0, .0], [38.4, 1.0, .0], [38.53, .88, .016], [38.86, .52, .014], [39.2, .27, .002], [39.86, .065, .0], [40.8, .0, .0]]
const NUDGED := Vector2(.907, .773)    # that far, ahead and to your right, in world units

# Her muzzle also pushes these pieces of your shell out of its way: which one, and where it ends up (metres ahead, to your right)
## when each blinks: first chick, second chick, mother. Hers come as she studies you and as she hears the begging.
const BLINKS := [[18.6, 22.9, 26.4, 31.2, 36.6, 41.0, 47.2, 52.8, 56.5, 60.2, 63.4], [18.1, 20.4, 25.1, 29.3, 33.0, 38.9, 44.0, 49.6, 50.2, 55.3, 61.4, 64.1], [30.4, 38.7, 40.9, 44.0, 46.4]]
const SWEPT := { 0: Vector2(.95, .52), 2: Vector2(.02, -.50), 5: Vector2(.80, .74), 10: Vector2(.0, .22) }
const SWEEP := [34.3, 34.6]           # her nose is on them from 34.5; tests/snout_clip.gd measures it

var main: Node
var view: View
var sim: Sim
var T := 0.0
var life := 0.0                        # keeps running while T waits: your breath
var step := 0.0
var nest := Vector2.ZERO
var yaw := 0.0                         # the way you face
var mom: Ent
var sibs: Array[Ent] = []
var pushes := 0                        # how many you have asked for
var done := false
var handing := -1.0                    # seconds since you took over
var layer: CanvasLayer
var glare: ColorRect
var veil: ColorRect
var card: Label
var fired := {}
var stride_at := 0.0
var quake := 0.0                       # what is left of the last footfall
var quake_t := 0.0
var turn := Vector2.ZERO               # where you have turned your head, away from where the scene points it
var last_turn := 0.0
var skip := 0.0                        # how long you have held the button
var skipping := -1.0
var was_held := false
var parts := {}                        # lists of bones, looked up once
var lay := {}                          # how those pieces lay before
var pace := [0.0, 0.0]        # how fast each chick is going, evened out
var still_w := [1.0, 1.0]
var calm := [1.0, 1.0]
var her_down := Vector3.ZERO            # the way down to the little ones, as long as her mind is on them: 0 to 1
var gaze := {}                         # which way each is looking just now

static func hd(t: float, ang: float, d: float, face: float) -> Array:
	return [t, d * cos(ang) - 1.75 * cos(face), d * sin(ang) - 1.75 * sin(face), face]

static func soft(u: float) -> float: return u * u * u * (u * (u * 6.0 - 15.0) + 10.0)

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

## the same, but passing through each key without stopping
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

func at(ang: float, d: float) -> Vector2: return nest + Vector2(cos(yaw + ang), sin(yaw + ang)) * d
func from_me(ang: float, d: float) -> Vector2: return at(PI, 3.4) + Vector2(cos(yaw + ang), sin(yaw + ang)) * d
func stood(q: Vector2) -> float: return view.stand_at(q.x, q.y)

func stand(e: Ent, keys: Array) -> void:
	var k := track(keys, T) if e != mom else []
	var q := Vector2.ZERO
	if e == mom:
		var w := on_way(T)
		q = at(PI, 3.4) + Vector2(w.x, w.y).rotated(yaw)
		k = [T, 0.0, 0.0, w.z]
	else: q = at(PI, 3.4) + Vector2(k[1], k[2]).rotated(yaw)
	var d := q.distance_to(Vector2(e.x, e.y))
	var turned := absf(Sim.wrap_angle(yaw + k[3] - e.dir))
	if e == mom: e.moving = (d / maxf(step, .001) > .28 or turned / maxf(step, .001) > .28)
	elif step > 0:   # no flicker between standing and stepping
		var i := sibs.find(e)
		pace[i] = lerpf(pace[i], maxf(d, turned) / step, minf(1, step * 10))
		e.moving = pace[i] > (.22 if e.moving else .45)
	e.running = false; e.state = "wander"; e.job = "idle"; e.act = ""; e.creep = false; e.mood = 0
	e.head_t = -99   # nobody turns to look at you unless the scene says so
	e.x = q.x; e.y = q.y; e.dir = yaw + k[3]

## Works the whole line out, 60 points a second.
static func lay_way() -> Array[Vector4]:
	var way: Array[Vector4] = []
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
	return way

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
	var s: Sfx = main.sfx
	cue(OUT, "light", func() -> void: glare.color.a = .5)
	for k in 2:
		for t: float in CHIRPS[k]: cue(t, "chirp%d" % k, func() -> void: s.play("chirp", [-.4, .5][k], .75))
	cue(16.42, "pop", func() -> void: s.play("rustle", .5, 1.0))
	cue(32.4, "rumble", func() -> void: s.play("mother", -.1, .8))
	for t: float in SNIFFS: cue(t, "sniff", func() -> void: s.play("sniff", 0, .9))
	cue(39.8, "croon", func() -> void: s.play("croon", 0, .9))
	for t: float in [59.7, 61.0, 62.2]: cue(t, "herd", func() -> void: s.play("honk", -.6 + (t - 59.7) * .45, .3))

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
	stride_at = ph

## turns, tilts and beak, laid over whatever the body is doing
func act_chick(k: int) -> void:
	var r := sibs[k].rig as RexRig
	if r == null: return
	var body := all_but(r, "chick", r._neck)
	still_w[k] = move_toward(still_w[k], .9 if r.clip == "idle" else .5, step * 3)
	r.layer("idle", 0.0, still_w[k], body)   # it looks where the scene says, not about at random
	calm[k] = move_toward(calm[k], 1.0 if r.lead.is_empty() or r.lead.clip == "walk" else .5, step * 3)
	var cam: Camera3D = view.cam
	var pin := glide(PINS[k], T)
	var meet := k == 1 and T < 24
	var from := cam.global_transform
	if meet: from.basis = Basis.looking_at(Vector3(cos(yaw + MEET), 0, sin(yaw + MEET)))
	var goal := from * Vector3(pin[2], pin[3], -pin[4])
	var held := (r._balls[r.form][0][0] + r._balls[r.form][1][0]) * .5 if meet else NOSE as Vector3
	var p := glide(PEER[k], T)
	var beg := ramp(37.6, 39.2, 56.5, 60.0)
	# straight at you; when she has come, up at her
	var me := spot(r, held).lerp(goal, pin[1])
	var to := (cam.global_position - me).normalized().lerp((spot(mom.rig, Vector3(4.2, 3.9, 0)) - me).normalized(), beg)
	var adrift := T + k * 2.3                       # alive, but only just adrift
	face(r, k, to, calm[k], [.30, .30, .25, .15] if pin[1] > .5 else r.REACH, p[1] + .03 * sin(adrift * .9), p[2] + .03 * sin(adrift * 1.3) + .07 * gape(k), p[3] + .05 * sin(adrift * .7))
	r.skel.set_bone_pose_rotation(r._jaw, r.skel.get_bone_rest(r._jaw).basis.get_rotation_quaternion())
	r._turn(r._jaw, Vector3.FORWARD, maxf(.42 * gape(k), .05 + .025 * sin(T * 2.6 + k * 2.0)))   # a little open: eager, breathing
	if k == 1:
		var n := glide(NUDGE, T) if T > NUDGE[0][0] and T < NUDGE[-1][0] else [T, 0.0, 0.0]
		var by := NUDGED.rotated(yaw) * float(n[1])
		sibs[k].view.global_position += Vector3(by.x, 0, by.y) * M
		sibs[k].view.rotate_object_local(Vector3.RIGHT, n[2])
	if pin[1] > .001: sibs[k].view.global_position += (goal - spot(r, held)) * pin[1]

## Turns a face toward something, by way of the neck, and levels it: to is the way there. w: how much of the turn is made.
## share: how much of it each of chest, neck, neck and skull takes. The way it looks follows smoothly behind.
func face(r: RexRig, who: int, to: Vector3, w: float, share: Array, side := 0.0, up := 0.0, tilt := 0.0) -> void:
	var was := to
	if who < 2:
		was = gaze.get(who, to)
		was = was.slerp(to.normalized(), 1.0 - exp(-step * 7.0)).normalized() if was.dot(to) > -.9 else to.normalized()
		gaze[who] = was
	var first := _facing(r)
	var had := _bearing(first)
	var rolled := _lean(first)
	for n in (4 if who < 2 else 12):
		var way := was
		if who == 2:                             # for her, to is a place: turning moves her head, so it is aimed anew
			way = (to - spot(r, HER_FACE)).normalized()
			if her_down.length() > .001: way = way.slerp(her_down.normalized(), her_down.length())
		var d := (r.skel.global_transform.basis.inverse() * way).normalized()
		var want := _bearing_of(d).clamp(Vector2(-1.15, -1.25 if who < 2 else -1.1), Vector2(1.15, 1.0)) + Vector2(side, up)
		var q := _facing(r)
		var f := q * Vector3.RIGHT
		var now := _bearing(q)
		var more := Vector2(Sim.wrap_angle(lerp_angle(had.x, want.x, w) - now.x), lerpf(had.y, want.y, w) - now.y) * (1.0 if who < 2 else .45)
		var over := f.cross(Vector3.UP).normalized()
		for i in 4:
			var b := r._chest if i == 0 else r._neck[i - 1]
			if share[i] <= 0: continue
			r._turn(b, Vector3.UP, more.x * share[i])
			r._turn(b, over, more.y * share[i])
		q = _facing(r)
		var lean := _lean(q) + rolled * (w - 1.0) + tilt
		for i in 3: r._turn(r._neck[i], q * Vector3.RIGHT, lean * r.WRING[i + 1])

const HER_FACE := Vector3(4.2, 3.9, 0)

func _bearing_of(d: Vector3) -> Vector2: return Vector2(atan2(-d.z, d.x), asin(clampf(d.y, -1, 1)))
func _bearing(q: Quaternion) -> Vector2: return _bearing_of(q * Vector3.RIGHT)

## how far a head is from level
func _lean(q: Quaternion) -> float:
	var f := q * Vector3.RIGHT
	return (q * Vector3.BACK).signed_angle_to(f.cross(Vector3.UP).normalized(), f)

func _facing(r: RexRig) -> Quaternion:
	var b := r._neck[2]
	return r.skel.get_bone_global_pose(b).basis.get_rotation_quaternion() * r.skel.get_bone_global_rest(b).basis.get_rotation_quaternion().inverse()

## where a point of the resting model's head is now
func spot(r: RexRig, p: Vector3) -> Vector3:
	var b := r._neck[2]
	return r.skel.global_transform * (r.skel.get_bone_global_pose(b) * (r.skel.get_bone_global_rest(b).affine_inverse() * p))

func all_but(r: RexRig, name: String, these: Array) -> Array[int]:
	if not parts.has(name):
		var got: Array[int] = []
		for b in r.skel.get_bone_count(): if b not in these: got.append(b)
		parts[name] = got
	return parts[name]

func blinks() -> void:
	for k: int in ([2] if sibs.size() < 2 else [0, 1, 2]):
		var r: RexRig = (mom if k == 2 else sibs[k]).rig
		if r == null: continue
		r._next = 3.0 + k   # none of its own while the scene lasts
		for t: float in BLINKS[k]: if T >= t and T - step < t: r.blink()

func sweep() -> void:
	if T < SWEEP[0] or view.egg or not view.shell: return
	var k := clampf((T - SWEEP[0]) / (SWEEP[1] - SWEEP[0]), 0, 1)
	k = k * k * (3 - 2 * k)
	var me := at(PI, 3.4) * M
	for i: int in SWEPT:
		var q := view.shell.get_child(i) as MeshInstance3D
		var mid := q.mesh.get_aabb().get_center()
		if not lay.has(i): lay[i] = q.global_transform
		var was: Transform3D = lay[i]
		var from := was * mid
		var to := me + (SWEPT[i] as Vector2).rotated(yaw)
		var here := Vector2(from.x, from.z).lerp(to, k)
		var turned_ := Basis(Vector3.UP, k * (1.3 if i % 4 else -1.6)) * was.basis
		var spot_ := Vector3(here.x, from.y + Nest.top(view.nest_view, Vector3(here.x, 0, here.y)) - Nest.top(view.nest_view, Vector3(from.x, 0, from.z)), here.y)
		q.global_transform = Transform3D(turned_, spot_ - turned_ * mid)

func act_mom() -> void:
	var r := mom.rig as RexRig
	if r == null: return
	if T < COMES or T > 49.6: return
	if not parts.has("legs"):
		var got: Array[int] = [r._jaw, r.skel.find_bone("hips")]
		for n in ["thigh_l", "shin_l", "hock_l", "meta_l", "toe_l", "thigh_r", "shin_r", "hock_r", "meta_r", "toe_r"]: got.append(r.skel.find_bone(n))
		parts.legs = got
	var legs: Array[int] = parts.legs            # and the hips and jaw
	var low: float = glide(BEND, T)[1]
	var planted := soft(clampf((T - HALTS[1] + .3) / 1.4, 0, 1)) * (1.0 - soft(clampf((T - LEAVES + 1.2) / 1.2, 0, 1)))   # while she walks only the front end reaches down
	r.layer("drink", .3, low * planted, all_but(r, "upper", legs.slice(1)))
	r.layer("drink", .3, low, legs)
	r.skel.set_bone_pose_rotation(r._jaw, r.skel.get_bone_pose_rotation(r._jaw).slerp(r.skel.get_bone_rest(r._jaw).basis.get_rotation_quaternion(), ramp(31.6, 33.6, 45.6, 47.6)))   # mouth shut: a nuzzle, not a bite
	var h := glide(MUM_HEAD, T)
	if r.clip == "idle":   # she looks where the scene says
		r.layer("idle", 0.0, .85 * (1.0 - low) * ramp(37.6, 39.6, 46.0, 47.6), all_but(r, "mom", r._neck))
	var puff := 0.0
	for t: float in SNIFFS:
		var u := (T - t) / .42
		if u > 0 and u < 1: puff = maxf(puff, sin(PI * pow(u, .7)))
	r.flare(maxf(puff, .15 * ramp(33.6, 34.6, 37.6, 38.6)))
	var mine: float = glide(AT_YOU, T)[1]
	r.aim(h[2] + .035 * puff, h[1], h[3] * (1.0 - mine))
	# they beg right under her chin, so she is given a direction, not a place: down between them, held still
	var to_them := Vector3(cos(yaw + DOWN.x) * cos(DOWN.y), sin(DOWN.y), sin(yaw + DOWN.x) * cos(DOWN.y))
	her_down = to_them * float(glide(AT_THEM, T)[1])
	if mine > .001: face(r, 2, _eye, mine, [.0, .0, .45, .55], 0.0, 0.0, h[3] * mine)

func see() -> void:
	var h := glide(HEAD, T)
	var cam := view.cam
	var pos := from_me(PI, h[4])
	quake_t += step
	var calm_eye: bool = main.reduced
	var q := 0.0 if calm_eye else quake * exp(-quake_t * 5.5)
	var c := Vector3(pos.x * M, stood(at(PI, 3.4)) + h[5] + sin(life * 1.9) * .004 - .012 * q * cos(quake_t * 34), pos.y * M)
	var mine := turned()
	var side: float = yaw + h[1] + mine.x
	var up: float = clampf(h[2] + mine.y, -1.2, 1.35)
	cam.fov = h[6]
	cam.look_at_from_position(c, c + Vector3(cos(side) * cos(up), sin(up), sin(side) * cos(up)), Vector3.UP)
	cam.rotate_object_local(Vector3.BACK, h[3] + sin(life * .8) * .006 + .006 * q * sin(quake_t * 27))
	cam.rotate_object_local(Vector3.RIGHT, -.011 * q * cos(quake_t * 31))
	if view.egg and view.egg.jolt > 0 and not calm_eye:   # each blow and each piece that falls is felt
		var j: float = view.egg.jolt * view.egg.jolt
		cam.rotate_object_local(Vector3.RIGHT, .022 * j * sin(life * 71))
		cam.rotate_object_local(Vector3.BACK, .016 * j * sin(life * 53 + 1))

# ---------------- you ----------------
## How far you have turned your head from where the scene points it. Not while a chick is right up against your face.
func turned() -> Vector2:
	var close := 0.0
	for p: Array in PINS: close = maxf(close, glide(p, T)[1])
	return turn * smoothstep(FREE, FREE + .8, T) * (1.0 - close)

func look(by: Vector2) -> void:
	if T < FREE: return
	last_turn = life
	var room := Vector2(.55, .32) if T < LEAVE else Vector2(1.3, .5)
	turn = (turn + by).clamp(-room, room)

## The button: a push from inside the egg, or, when it is all over, out of the nest.
func press() -> void:
	if handing >= 0: return
	if pushes < PUSH.size():
		if pushes == 0 or (T >= PUSH[pushes - 1] + .8 and not (view.egg and view.egg.busy())): pushes += 1
	elif T >= LEAVE and skipping < 0: hand_over()

func _push() -> void:
	var last: bool = T >= OUT
	main.rumble(.9 if last else .4, .8 if last else .5, 260 if last else 130)
	sim.hatch.n += 1
	view.push_egg()
	if last:
		while view.egg and view.egg.n < Egg.PUSHES: view.push_egg()
		sim.hatch = null
		sim.mode = "scene"

func hand_over() -> void:
	handing = 0.0
	sim.mode = "play"
	main.saw_opening()
	sim.F.out_t = sim.time               # the egg thief comes a while after this: see Thief.due
	var h := glide(HEAD, T)
	sim.p.yaw = yaw + h[1] + turned().x
	sim.p.pitch = h[2] + turned().y
	for e: Ent in sibs + [mom]:
		if e.rig is RexRig: (e.rig as RexRig).lead = {}
		e.moving = false; e.job = "idle"; e.state = "wander"; e.head_t = 0
	# she has gone to hunt, the way you saw her go, and will bring something back
	for d: float in [260.0, 200.0, 140.0, 80.0]:
		var q := Vector2(mom.x, mom.y) + Vector2(cos(mom.dir), sin(mom.dir)) * d
		if sim.biome_at(q.x, q.y).walk and not sim.in_water(q.x, q.y):
			sim.off_to_hunt(mom, q)
			break
	main.hud.set_play_visible(true)
	sim.later.append([3.0, func() -> void: main.hud.toast("Your goals are on the map. Press %s." % main.key_name("map"))])
	sim.later.append([11.0, func() -> void: main.hud.toast("Walk up to something and its buttons appear.")])

## Straight to the end of the scene.
func skip_on() -> void:
	T = LEAVE - .4
	turn = Vector2.ZERO
	quake = 0.0
	skip = 0.0

## All of it at once, for tests that only want to play.
func finish() -> void:
	if handing >= 0: return
	if pushes < PUSH.size() or T < OUT:
		pushes = PUSH.size()
		T = OUT
		_push()
	skip_on()
	T = LEAVE
	before(0.0)
	hand_over()

# ---------------- the scene ----------------
func begin(game: Node) -> void:
	main = game
	view = game.view
	sim = game.sim
	yaw = sim.scene.yaw
	nest = sim.nest_pos()
	if _way.is_empty(): _way = lay_way()
	way = _way
	mom = sim.find_tag("mother")
	sibs = sim.all_tag("sibling")
	for e in sim.ents:   # nothing stands about right by the nest while the scene plays
		e.moving = false; e.running = false
		if e == mom or e in sibs or e.S.is_empty() or e.S.sz < 6: continue
		var from := Vector2(e.x, e.y) - nest
		if from.length() > 320: continue
		var ok := false
		for k in 12:
			var q := nest + from.rotated(k * .5).normalized() * (340.0 + 20 * k)
			if sim.biome_at(q.x, q.y).walk and not sim.in_water(q.x, q.y) and absf(Sim.wrap_angle(from.angle() + k * .5 - yaw)) > .6:
				e.x = q.x; e.y = q.y; ok = true
				break
		if not ok: e.dead = true
	var n := 0
	for q: Vector2 in sim.scene.herds:   # the distant herds, there from the start
		n += 1
		var e := sim.ent("trike" if n % 4 == 0 else "edmonto", q.x, q.y, { scale = .8 + fmod(q.x, 7) * .04 })
		e.dir = yaw + n * 1.3
		if not sim.ents.has(e): sim.ents.append(e)
	view.egg.group.rotation.y = -yaw
	view.cam.near = .02
	main.hud.set_play_visible(false)
	layer = CanvasLayer.new()
	layer.layer = 0
	glare = _sheet(Color(1, .95, .82, 0))
	veil = _sheet(Color(0, 0, 0, 0))
	card = Label.new()
	card.add_theme_font_size_override("font_size", 34)
	card.add_theme_constant_override("outline_size", 9)
	card.add_theme_color_override("font_outline_color", Color(0, 0, 0, .7))
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 110)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.modulate.a = 0
	layer.add_child(card)
	main.add_child(layer)

func _sheet(c: Color) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.color = c
	layer.add_child(r)
	return r

func close() -> void:
	done = true
	view.cam.near = .05
	if layer: layer.queue_free()
	layer = null

## Before the frame is drawn: time moves on, and everyone goes to their places.
func before(dt: float) -> void:
	if handing >= 0:
		if sim.mode != "pause": handing += dt
		step = 0.0
		return
	step = dt if sim.mode in ["hatch", "scene"] else 0.0
	life += step
	if step > 0:
		var heave: bool = pushes > 0 and T < PUSH[pushes - 1]
		var stop_at: float = WAIT[pushes] if pushes < PUSH.size() else LEAVE + 1.0
		var was := T
		T = minf(T + step * (2.4 if heave and T < WAIT[3] else 1.0), maxf(T, stop_at))
		for t: float in PUSH:
			if was < t and T >= t: _push()
		if life - last_turn > 1.6 and T < LEAVE: turn *= exp(-step * 1.4)
		_skipping()
	stand(mom, [])
	if sibs.size() > 0: stand(sibs[0], LEFT)
	if sibs.size() > 1: stand(sibs[1], RIGHT)
	var me := at(PI, 3.4)
	sim.p.x = me.x; sim.p.y = me.y; sim.p.yaw = yaw; sim.p.pitch = 0
	if step <= 0: return
	for k in sibs.size(): perform(k)
	sweep()
	if T < LEAVE: blinks()
	sounds()
	walk_mom()
	glare.color.a = maxf(0, glare.color.a - step * .45)

func _skipping() -> void:
	var held: bool = main.holding()
	if (T < OUT + 1.5 and not main.seen_opening) or T > LEAVE - 3:   # once you have seen it, from the first second
		skip = 0.0
		was_held = held
	elif held and not was_held: skip += step
	else:
		skip = maxf(0, skip - step * 2)
		if not held: was_held = false
	if skip > 1.0 and skipping < 0: skipping = 0.0
	if skipping >= 0:
		var was := skipping
		skipping += step
		if was < .4 and skipping >= .4:
			if pushes < PUSH.size() or T < OUT:   # still in the egg
				pushes = PUSH.size()
				T = OUT
				_push()
			skip_on()
		veil.color.a = smoothstep(0.0, .35, skipping) * (1.0 - smoothstep(.55, 1.1, skipping))
		if skipping > 1.1: skipping = -1.0

## After it is drawn: the acting, laid over the bodies, and your own eyes.
func after() -> void:
	var cam := view.cam
	if handing >= 0:   # you settle back down to your own height
		var k := soft(clampf(handing / 1.4, 0, 1))
		cam.position = _eye.lerp(cam.position, k)
		cam.fov = lerpf(_fov, cam.fov, k)
		card.modulate.a = maxf(0, card.modulate.a - .06)
		if handing > 1.4: close()
		return
	if mom.view:   # her reach was staged with her standing this far below you: make up what the ground here adds or takes
		var stop := from_me(0, 0) + STOP.rotated(yaw)
		var off := clampf(stood(at(PI, 3.4)) - BELOW - view.height_at(stop.x, stop.y), -.4, .4)
		mom.view.global_position.y += off * soft(clampf((T - 24) / 8, 0, 1)) * (1.0 - soft(clampf((T - 47.8) / 7, 0, 1)))
	if step > 0: act_mom()
	see()
	_eye = cam.position
	_fov = cam.fov
	if step > 0:
		for k in sibs.size(): act_chick(k)
	_words()

static var _way: Array[Vector4] = []
var _eye := Vector3.ZERO
var _fov := 75.0

func _words() -> void:
	var key: String = "✕" if main.pad_on else "E"
	var show := false
	if skip > .12 and skipping < 0:
		show = true
		card.text = "Hold  %s  to skip" % key
	elif sim.mode == "hatch" and pushes < PUSH.size():
		show = T >= WAIT[pushes] - .5
		if show: card.text = "Press  %s  %s" % [key, ["to push", "to push again", "to push harder", "to break out"][pushes]] + ("\nHold to skip" if main.seen_opening and pushes == 0 else "")
	elif T >= LEAVE - .3:
		show = true
		card.text = "Press  %s  to leave the nest" % key
	card.modulate.a = move_toward(card.modulate.a, 1.0 if show else 0.0, maxf(step, .001) * 3.0)

# ---------------- where it all happens ----------------
## Every world needs a nest with a view: a level, open spot with the widest look over lower ground, near water, that the
## rest of the land can be reached from. Returns the nest's tile, the way you face, where herds can graze in sight,
## where the three eggs lie, and the tiles your mother walks over, where no tree may stand.
static func plan(s: Sim) -> Dictionary:
	var w := s.w
	var W := WorldGen.W
	var H := WorldGen.H
	var hg := View.heights(w)
	var reach := WorldGen.reachable(w, w.L.nest)
	var found: Array = []
	for ty in range(14, H - 14, 5):
		for tx in range(14, W - 14, 5):
			var b: int = w.t[ty * W + tx]
			if (b != WorldGen.FERN and b != WorldGen.FLATS) or not reach[ty * W + tx] or not s.room_at(tx, ty): continue
			var q := Vector2(tx * 16.0 + 8, ty * 16.0 + 8)
			var here := View.lift(hg, q.x, q.y)
			var bump := 0.0
			for k in 8: bump = maxf(bump, absf(View.lift(hg, q.x + cos(k * .785) * 9, q.y + sin(k * .785) * 9) - here))
			if bump > .22: continue
			var rough := 0
			for k in 12: rough = maxi(rough, in_sight(w, hg, q, k / 12.0 * TAU, 80, [0.0, -.5, .5], 32).size())
			found.append([rough, q])
	found.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	if _way.is_empty(): _way = lay_way()
	var ways: Array = []   # [how good, where, facing, how many boughs]
	var tried := 0
	for f: Array in found:
		if tried >= 36: break
		var tile := Vector2(f[1]) / 16
		if tile.distance_to(w.L.den) < 38 or tile.distance_to(w.L.range) < 60 or not _water_near(w, f[1]): continue   # not next door to the hunters' den or the old male
		var ferny: bool = w.t[int(tile.y) * W + int(tile.x)] == WorldGen.FERN
		var tall := _tall_by(s, f[1])
		if tall.is_empty(): continue
		tried += 1
		for k in 16:
			var a := k / 16.0 * TAU
			var boughs := _overhead(tall, f[1], a, {})
			if boughs < 1: continue
			var her: Vector2 = f[1] + (Vector2(-3.4, 0) + STOP).rotated(a)
			var off := absf(View.lift(hg, her.x, her.y) - View.lift(hg, f[1].x, f[1].y) + .354)
			ways.append([in_sight(w, hg, f[1], a, 55, WIDE, 20).size() + (100 if ferny else 0) + mini(3, boughs) * 3 - mini(20, int(off * 30)), f[1], a])   # she should stand level with the scene
	ways.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var nest_at := Vector2(w.L.nest.x * 16.0 + 8, w.L.nest.y * 16.0 + 8)
	if ways.is_empty(): ways.append([0, found[0][1] if found.size() else nest_at, 0.0])
	var face := 0.0
	var best := 0
	var path := {}
	var well := -1
	for k in mini(80, ways.size()):   # the trees on her way are left out: there must still be some overhead without them. And she keeps her feet dry
		var tiles := _her_path(ways[k][1], ways[k][2])
		var dry := true
		for c: Vector2i in tiles:
			if c.x < 2 or c.y < 2 or c.x > W - 3 or c.y > H - 3 or w.t[c.y * W + c.x] <= WorldGen.SWAMP or not WorldGen.BIOME[w.t[c.y * W + c.x]].walk: dry = false; break
		var n := (2 if dry else 0) + (1 if _overhead(_tall_by(s, ways[k][1]), ways[k][1], ways[k][2], tiles) > 0 else 0)
		if n > well: well = n; best = ways[k][0]; nest_at = ways[k][1]; face = ways[k][2]; path = tiles
		if n == 3: break
	var herds: Array[Vector2] = []
	var open := in_sight(w, hg, nest_at, face)
	while herds.size() < HERD and open.size():   # each as far from the others as the land allows, a few of them in pairs
		var far := -1.0
		var next := open[0]
		for q in open:
			var room := 260.0 + 90.0 * WorldGen.fhash(int(q.x), int(q.y), s.seed)
			for o in herds: room = minf(room, o.distance_to(q))
			if room > far: far = room; next = q
		if far < 45: break
		herds.append(next)
		if herds.size() % 4 == 1 and herds.size() < HERD:
			var by := next + Vector2(30, 0).rotated(WorldGen.fhash(int(next.x), 3, s.seed) * TAU)
			if s.biome_at(by.x, by.y).walk and not s.in_water(by.x, by.y): herds.append(by)
	var me := nest_at + Vector2(cos(face + PI), sin(face + PI)) * 3.4
	var eggs: Array[Vector2] = []
	for k in 3:
		var a: float = face + [-.80, .37, .62][k]
		eggs.append(me + Vector2(cos(a), sin(a)) * [6.7, 6.4, 6.9][k])
	return { nest = Vector2i(int(nest_at.x / 16), int(nest_at.y / 16)), yaw = face, me = me, herds = herds, eggs = eggs, path = path, view = best }

static func _her_path(q: Vector2, face: float) -> Dictionary:
	var me := q + Vector2(cos(face + PI), sin(face + PI)) * 3.4
	var path := {}
	for i in range(int((COMES - 1) * 60), int((LEAVE + 5) * 60), 20):
		var at_ := me + Vector2(_way[i].x, _way[i].y).rotated(face)
		for dy: float in [-9.0, 0.0, 9.0]:
			for dx: float in [-9.0, 0.0, 9.0]: path[Vector2i(int((at_.x + dx) / 16), int((at_.y + dy) / 16))] = true
	return path

## The tall trees about a nest: [tile, where, height].
static func _tall_by(s: Sim, q: Vector2) -> Array:
	var c := Vector2i(int(q.x / 16), int(q.y / 16))
	var res: Array = []
	for ty in range(c.y - 6, c.y + 7):
		for tx in range(c.x - 6, c.x + 7):
			var t := Flora.tree_at(s.w.t[ty * WorldGen.W + tx], tx, ty, s.seed)
			if not t.is_empty() and t[1] >= 12 and t[0] != "snag": res.append([Vector2i(tx, ty), Flora.spot(tx, ty, 0), t[1]])
	return res

## How many of them hang their branches into the edges of your first sight of the sky, facing this way.
## None at all if one stands across the middle, where there should be only sky.
static func _overhead(tall: Array, q: Vector2, face: float, gone: Dictionary) -> int:
	var me := q + Vector2(cos(face + PI), sin(face + PI)) * 3.4
	var side := face - .88                # as HEAD has it at 15 s
	var f := Vector3(cos(side) * cos(1.32), sin(1.32), sin(side) * cos(1.32))
	var right := Vector3(-sin(side), 0, cos(side))
	var up := right.cross(f)
	var n := 0
	for t: Array in tall:
		if gone.has(t[0]): continue
		var d: Vector2 = (t[1] - me) * M
		var v := Vector3(d.x, t[2] * .82, d.y)   # the middle of its crown
		var z := v.dot(f)
		if z < 1: continue
		var x := absf(v.dot(right)) / z / 1.245   # 1 at the edge of the picture
		var y := absf(v.dot(up)) / z / .70
		if x < .45 and y < .5: return 0
		if x < 1.0 and y < 1.0: n += 1
	return n

static func _water_near(w: WorldGen.World, q: Vector2) -> bool:
	var c := Vector2i(int(q.x / 16), int(q.y / 16))
	for r in range(2, 35, 2):
		for k in 20:
			var x := clampi(c.x + int(cos(k * TAU / 20) * r), 0, WorldGen.W - 1)
			var y := clampi(c.y + int(sin(k * TAU / 20) * r), 0, WorldGen.H - 1)
			var b: int = w.t[y * WorldGen.W + x]
			if b == WorldGen.SHALLOW or b == WorldGen.SWAMP: return true
	return false

const WIDE: Array = [0.0, -.12, .12, -.25, .25, -.4, .4, -.56, .56, -.72, .72]

## Open places between 70 and 150 m off, this way, that you could see an animal standing in.
static func in_sight(w: WorldGen.World, hg: PackedFloat32Array, from: Vector2, a: float, gap := 25, wide: Array = WIDE, stride := 10, nearest := GRAZE) -> Array[Vector2]:
	var res: Array[Vector2] = []
	var eye := View.lift(hg, from.x, from.y) + .9
	var W := WorldGen.W
	for d in range(nearest, nearest + 270, gap):
		for turn_by: float in wide:
			var u := Vector2(cos(a + turn_by), sin(a + turn_by))
			var q := from + u * d
			if q.x < 40 or q.y < 40 or q.x > W * 16 - 40 or q.y > WorldGen.H * 16 - 40: continue
			var b: int = w.t[int(q.y / 16) * W + int(q.x / 16)]
			if b == WorldGen.FOREST or b == WorldGen.SWAMP or b <= WorldGen.SHALLOW: continue
			var up := (View.lift(hg, q.x, q.y) + 1.6 - eye) / d
			var ok := true
			for s in range(16, d, stride):
				var g := from + u * s
				if w.t[int(g.y / 16) * W + int(g.x / 16)] == WorldGen.FOREST or (View.lift(hg, g.x, g.y) + 1.1 - eye) / s > up: ok = false; break
			if ok: res.append(q)
	return res
