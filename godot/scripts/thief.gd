class_name Thief
extends RefCounted
## The egg thief, and your first big choice (docs/baby-stage-plan.md). A ROUGH version: a big Pectinodon stands in for the
## real thief, and the outcomes are short.
## Your mother is away. Something climbs onto the nest and reaches for an egg; as its jaws close the world slows down, and you
## fight, run, call your mother, or let the time run out and freeze. If you run, it is back the next night. If you were not
## there at all you see nothing: only what it left behind (missed()).
## main.gd owns it, as it does the opening: due() says when, then begin(), and before() and after() round every frame.
const M := .25                       # metres in one world unit

# ---- how it feels: change these ----
const WAITS := Sim.DAY * 1.12        # Day 2 afternoon (~11 min after leaving the nest, or ~2 min after waking on Day 2)
const LIMIT := 6.0                   # real seconds to choose in
const SLOW := .07                    # how slow the world goes meanwhile
const DEAF := .30                    # real seconds before a press counts, so that nobody chooses by accident
const CHOICE := 9.7                  # when in the scene it happens
const SIZE := 2.0                    # of the stand-in: about 4 m long. It should loom
const STAND := 5.9                   # how far from the egg its hips are when its jaws reach it
const NEAR := 28.0                   # how close to the nest you have to be for the scene: 7 m. Otherwise it happens without you
const BACK_AT := .92                 # what part of the day it comes back at: deep in the night
const MEET := 5.2                    # if you call: when your mother's jaws reach it
const LINE := Vector2(.47, -.88)     # and in what direction: across the nest, so that you see it from the side

# Where everyone goes. The thief: time, how far ahead and to the right of that place, turned how far from facing the egg, 1 walks 2 runs.
const COMES: Array = [[0.0, 30.0, -13.0, .6, 1], [2.4, 14.0, -6.0, .6, 1], [4.4, 5.0, -2.2, .6, 0], [5.6, 5.0, -2.2, .6, 1], [7.5, .0, .0, .0, 0], [60.0, .0, .0, .0, 0]]
const GOES := {
	fight = [[0.0, .0, .0, .0, 0], [.46, .0, .0, .0, 0], [.72, 1.2, -1.2, .15, 1], [1.30, 1.3, -1.0, .55, 1], [1.56, -2.4, .4, .75, 0], [2.1, -2.0, .2, .7, 0], [2.55, -1.7, .0, .8, 0], [2.80, -1.5, -.2, -.5, 1], [3.05, -1.4, -.2, .7, 1], [3.7, -.8, -.4, .2, 0], [4.6, 4.0, -2.0, -1.9, 2], [7.0, 60.0, -14.0, -2.3, 2], [60.0, 60.0, -14.0, -2.3, 0]],
	run = [[0.0, .0, .0, .0, 0], [3.6, .0, .0, .0, 0], [4.8, 3.0, -1.4, -1.9, 1], [7.4, 34.0, -9.0, -2.3, 1], [60.0, 34.0, -9.0, -2.3, 0]],
	call = [[0.0, .0, .0, .0, 0], [1.3, .0, .0, .0, 0], [2.1, .8, -.6, .15, 1], [3.1, .8, -.6, .15, 0], [3.9, 1.6, -1.8, -.15, 1], [4.6, 1.8, -2.4, -.2, 1], [60.0, 1.8, -2.4, -.2, 0]],
	froze = [[0.0, .0, .0, .0, 0], [1.10, .0, .0, .0, 0], [1.30, 1.0, -.6, .1, 1], [1.62, 1.0, -.6, .5, 0], [1.85, .2, .2, .7, 0], [2.6, .4, .0, .5, 1], [3.5, 4.0, -2.0, -1.9, 2], [6.0, 60.0, -14.0, -2.3, 2], [60.0, 60.0, -14.0, -2.3, 0]],
}
# You: time, share of the way to the egg, ahead, to the right, how high (1: standing)
const YOU := {
	wait = [[0.0, .0, .0, .0, 1.0], [6.0, .0, .0, .0, 1.0], [8.2, .0, -.5, -.2, .92], [60.0, .0, -.5, -.2, .92]],
	fight = [[0.0, .0, -.5, -.2, .92], [.14, .0, -.8, -.2, .84], [.46, .62, .0, .0, 1.05], [.62, .60, .0, .0, 1.0], [1.5, .42, .0, .0, 1.0], [1.74, .0, -1.2, -.9, .45], [3.4, .0, -1.2, -.9, .42], [5.2, .0, -.3, -.3, .80], [60.0, .0, -.3, -.3, .80]],
	call = [[0.0, .0, -.5, -.2, .92], [.9, .0, -1.2, -.4, .95], [3.6, .0, -2.2, -.8, .80], [5.3, .0, -2.8, -1.0, .62], [7.4, .0, -2.6, -1.0, .70], [9.6, .0, -1.4, -.6, 1.0], [60.0, .0, -1.4, -.6, 1.0]],
	run = [[0.0, .0, -.5, -.2, .92], [.35, .0, -1.0, -.4, .92], [1.5, .0, -7.4, -2.6, .95], [1.9, .0, -8.4, -3.0, .72], [2.7, .0, -7.0, -2.5, 1.12], [60.0, .0, -7.0, -2.5, 1.12]],
	froze = [[0.0, .0, -.5, -.2, .92], [1.0, .0, -.9, -.2, .80], [3.2, .0, -.9, -.2, .80], [5.0, .0, .0, -.2, 1.0], [60.0, .0, .0, -.2, 1.0]],
}
# What you look at, from when. You can still turn your head a little either way.
const EYES := {
	wait = [[0.0, "rim"], [2.0, "thief"], [6.6, "head"], [7.4, "both"]],
	fight = [[0.0, "head"], [.6, "both"], [1.3, "head"], [1.95, "both"], [2.75, "pal"], [3.7, "thief"], [6.0, "pal"]],
	call = [[0.0, "head"], [1.5, "mom"], [3.2, "both"], [5.0, "mom"], [7.0, "wreck"], [8.8, "mom"]],
	run = [[0.0, "away"], [1.75, "thief"]],
	froze = [[0.0, "head"], [.55, "pal"], [1.5, "head"], [2.0, "pal"], [3.0, "thief"], [4.3, "pal"]],
}
const ENDS := { fight = 8.0, run = 7.6, call = 10.6, froze = 6.8 }
const LETS_GO := { fight = .46, froze = 1.12 }     # when it drops the egg
const FLUNG := [2.62, 2.92]                        # when it throws each of the two little ones off
const WORDS := {
	fight = "It dropped the egg and got away. You are hurt.",
	run = "It got away with an egg. It knows the way now.",
	call = "Your mother killed it. The egg broke in the fight.",
	froze = "You froze. Your sibling went in for you, and was hurt.",
	froze_alone = "You froze. One egg is gone.",
}

var main: Node
var view: View
var sim: Sim
var T := 0.0
var B := 0.0                           # seconds since you chose
var way := "wait"                      # then fight, run, call or froze
var picked := ""                       # attack, run, call or freeze
var left := LIMIT
var step := 0.0
var life := 0.0
var real := 0.0
var yaw := 0.0
var me := Vector2.ZERO                 # where the scene has you stand
var egg_i := 0
var post := Vector2.ZERO               # where its hips are as it takes the egg
var egg_q := Vector2.ZERO              # that egg, seen from there
var egg_at := Transform3D.IDENTITY     # and how it lay
var egg_node: Node3D
var it: Ent
var sibs: Array[Ent] = []
var mom: Ent = null                    # hers is a part only if you call
var mom_from := Vector2.ZERO
var mom_to := Vector2.ZERO
var smashed := false
var smash_at := Vector3.ZERO
var body_to := Vector3.ZERO
var pose := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0])
var walks := 0.0
var turn := Vector2.ZERO
var last_turn := 0.0
var gaze := Vector2.ZERO               # turn and pitch of your eyes, before your own turning
var from_eye := Vector3.ZERO
var eye := Vector3.ZERO
var held := 0.0                        # how firmly it has the egg
var fall := -1.0
var fall_from := Vector3.ZERO
var fired := {}
var beat := 0.0
var handing := -1.0
var done := false
var stepped := 0.0
var layer: CanvasLayer
var sheet: ColorRect
var box: Control
var bar: ColorRect
var cards := {}
var card: Label
var muffle: AudioEffectLowPassFilter

# ---------------- when it comes ----------------
## Asked every frame you play. True: play the scene. If you are away it happens without you.
static func due(g: Node) -> bool:
	var s: Sim = g.sim
	var F := s.F
	if s.stage() != 0 or s.mode != "play" or not F.has("out_t") or int(F.get("eggs", 0)) < 1: return false
	var again: bool = F.has("thief_at")
	if F.has("thief") and not again: return false
	var at: float = F.thief_at if again else F.out_t + WAITS
	var m := s.find_tag("mother")
	if again and not F.get("thief_out", false) and s.time > at - 45:   # she goes to hunt that night
		F.thief_out = true
		if m and m.state != "fight" and m.job != "fetch":
			var by := s.nest_pos()
			for k in 12:
				var q := by + Vector2(300, 0).rotated(k * .9)
				if s.biome_at(q.x, q.y).walk and not s.in_water(q.x, q.y): by = q; break
			if s.mom_near() and not s.p.asleep: s.toast("Your mother goes to hunt. The nest is unguarded.")
			s.off_to_hunt(m, by)
	if s.time < at or (s.night and not again): return false
	var n := s.nest_pos()
	if m and m.job != "fetch" and m.state != "leave" and Vector2(m.x, m.y).distance_to(n) < 170: return false   # not while she is there
	if g.hud.big_map: return false
	var off := Vector2(s.p.x, s.p.y).distance_to(n)
	if off > NEAR:
		if off > 240 or absf(s.rel_angle({ x = n.x, y = n.y })) > 1.0: missed(g)   # never while you are looking
		return false
	if s.in_fight() or s.tense or s.play_fight != null or s.carry != null or s.p.busy != null: return false
	if s.p.asleep: s.wake()
	return true

## You were not there. Nobody tells you: an egg is gone, the one beside it lies broken, and its tracks lead away.
static func missed(g: Node) -> void:
	var s: Sim = g.sim
	var F := s.F
	F.eggs -= 1
	leave_tracks(s, s.scene.eggs[F.eggs])
	if F.eggs > 0:
		F.eggs -= 1
		var q: Vector2 = s.scene.eggs[F.eggs]
		F.wrecks = F.get("wrecks", []) + [{ x = q.x, y = q.y, a = (q - s.nest_pos()).angle() + PI }]   # spilled in toward the middle
	F.thief = { choice = "away", way = "away", egg_lost = true, day = s.day() }
	F.erase("thief_at")
	g.view.show_wrecks()

## Its footprints, from the nest off into the nearest thick plants.
static func leave_tracks(s: Sim, from: Vector2) -> void:
	var best := Vector2.RIGHT.rotated(s.scene.yaw)
	var top := -1e9
	for k in 16:
		var u := Vector2.RIGHT.rotated(k * TAU / 16)
		var k_ := 0.0
		for d in range(16, 150, 8):
			var q := from + u * d
			if not s.biome_at(q.x, q.y).walk or s.in_water(q.x, q.y): k_ -= 40; continue
			if s.w.t[s.t_idx(q.x, q.y)] == WorldGen.FOREST: k_ += 3.0 if d > 40 else -2.0
		if k_ > top: top = k_; best = u
	var list: Array = []
	var bend := .35 if s.chance(.5) else -.35
	for i in 38:
		var d := 3.0 + i * 3.9
		var u := best.rotated(bend * (d / 140.0) * (d / 140.0))
		var q := from + u * d + u.orthogonal() * (.75 if i % 2 else -.75)
		list.append(Vector3(q.x, q.y, u.angle()))
	s.F.tracks = s.F.get("tracks", []) + [list]

# ---------------- small tools ----------------
static func soft(u: float) -> float: return u * u * (3.0 - 2.0 * u)
static func keyed(keys: Array, t: float, smooth := true) -> Array:
	var a: Array = keys[0]
	for b: Array in keys:
		if b[0] > t:
			var k := clampf((t - a[0]) / maxf(.001, b[0] - a[0]), 0, 1)
			if smooth: k = soft(k)
			var res := [t]
			for q in range(1, a.size()): res.append(lerpf(a[q], b[q], k))
			res[-1] = a[-1] if a[-1] is int else res[-1]
			return res
		a = b
	return a
func world(q: Vector2) -> Vector2: return me + q.rotated(yaw)
func local(q: Vector2) -> Vector2: return (q - me).rotated(-yaw)
func grabs() -> float: return 2.5 if way == "run" else .5     # when it lifts the egg: after you have turned round, if you ran
func clock() -> float: return T if way == "wait" else B
func cue(w: String, t: float, name: String, what: Callable) -> void:
	if way == w and clock() >= t and not fired.has(w + name):
		fired[w + name] = 1
		what.call()

func begin(game: Node) -> void:
	main = game
	view = game.view
	sim = game.sim
	yaw = sim.scene.yaw
	me = sim.scene.me
	sibs = sim.all_tag("sibling")
	egg_i = mini(3, int(sim.F.eggs)) - 1
	_nearest_last()
	egg_q = local(sim.scene.eggs[egg_i])
	egg_node = (view.nest_view.get_meta("eggs") as Array)[egg_i]
	egg_at = egg_node.global_transform
	it = sim.ent("trood", 0, 0, { scale = SIZE, state = "scene" })
	_place()
	sim.p.eating = null; sim.p.drinking = false; sim.p.crouch = false; sim.p.moving = false; sim.p.sprint = false
	sim.p.lunge = 0.0; sim.p.push = null
	sim.mode = "scene"
	from_eye = view.cam.global_position
	eye = from_eye
	gaze = Vector2(sim.p.yaw, sim.p.pitch)
	view.cam.near = .03
	for s in sibs:   # any that were left behind come running from close by
		if local(Vector2(s.x, s.y)).length() > 40:
			var q := world(Vector2(-16, -8 + 5 * s.slot))
			s.x = q.x; s.y = q.y
		s.job = "idle"; s.state = "wander"; s.doing = ""; s.act = ""; s.nip = null; s.mv = null; s.creep = false
	mom = sim.find_tag("mother")
	if mom:   # out of sight, but near enough to hear you
		var far := Vector2(mom.x, mom.y).distance_to(me)
		if far < 300 or far > Sim.EARSHOT - 60:
			for k in 12:
				var q := world(Vector2(-400, 0).rotated((k + 1) / 2 * .3 * (1 if k % 2 else -1)))
				if sim.biome_at(q.x, q.y).walk and not sim.in_water(q.x, q.y):
					mom.x = q.x; mom.y = q.y
					break
	main.hud.clear_toasts()
	main.hud.set_play_visible(false)
	_build_screen()
	if AudioServer.get_bus_index("Ambience") >= 0:
		muffle = AudioEffectLowPassFilter.new()
		muffle.cutoff_hz = 20000
		AudioServer.add_bus_effect(AudioServer.get_bus_index("Ambience"), muffle)

## The last egg on the list is the one that goes, so the one straightest ahead of you is put there: the thief reaches it without
## leaning over another.
func _nearest_last() -> void:
	var spots: Array = sim.scene.eggs
	var nodes: Array = view.nest_view.get_meta("eggs")
	var best := egg_i
	for i in egg_i + 1:
		if absf(local(spots[i]).angle()) < absf(local(spots[best]).angle()): best = i
	var q: Vector2 = spots[best]
	spots[best] = spots[egg_i]
	spots[egg_i] = q
	for i in egg_i + 1:   # and the eggs you see in the same order
		var near := i
		for j in range(i, egg_i + 1):
			var d := func(n: Node3D) -> float: return Vector2(n.global_position.x, n.global_position.z).distance_to(spots[i] * M)
			if d.call(nodes[j]) < d.call(nodes[near]): near = j
		var n: Node3D = nodes[i]
		nodes[i] = nodes[near]
		nodes[near] = n

## Puts everything back the way it was, however the scene ended.
func close() -> void:
	done = true
	Engine.time_scale = 1.0
	if view and view.cam: view.cam.near = .05
	if is_instance_valid(egg_node): egg_node.global_transform = egg_at
	if layer: layer.queue_free()
	layer = null
	if muffle:
		var b := AudioServer.get_bus_index("Ambience")
		for i in range(AudioServer.get_bus_effect_count(b) - 1, -1, -1):
			if AudioServer.get_bus_effect(b, i) == muffle: AudioServer.remove_bus_effect(b, i)
	muffle = null

# ---------------- choosing ----------------
func choosing() -> bool: return way == "wait" and T >= CHOICE and picked == ""
func choose(what: String) -> void:
	if not choosing() or LIMIT - left < DEAF or sim.mode != "scene": return
	if what == "call" and mom == null: return
	_settle(what)

func _settle(what: String) -> void:
	picked = what
	match what:
		"attack": way = "fight"
		"call":
			way = "call"
			_mom_sets_off()
		"run": way = "run"
		_: way = "froze"
	B = 0.0
	if what != "freeze":
		main.sfx.play("whoosh", 0, .8)
		main.rumble(.5, .7, 160)
	for k: String in cards:
		var c: Control = cards[k]
		c.create_tween().set_ignore_time_scale(true).tween_property(c, "modulate:a", 1.0 if k == what else .12, .12)

func look(by: Vector2) -> void:
	last_turn = life
	turn = (turn + by).clamp(Vector2(-.6, -.35), Vector2(.6, .35))
func press() -> void: pass

# ---------------- each frame ----------------
func before(dt: float) -> void:
	if sim.mode == "pause":
		Engine.time_scale = 1.0
		step = 0.0
		return
	real = dt / maxf(.01, Engine.time_scale)
	step = dt
	life += real
	if handing >= 0:
		Engine.time_scale = 1.0
		handing += dt
		return
	if way == "wait":
		if T < CHOICE: T = minf(T + dt, CHOICE)
		elif picked == "":
			T += dt
			left -= real
			if left <= 0: _settle("freeze")
	else: B += dt
	var to := SLOW if choosing() else 1.0
	Engine.time_scale = clampf(lerpf(Engine.time_scale, to, 1.0 - exp(-real * (11.0 if to < 1 else 7.0))), .01, 1.0)
	if to == 1.0 and Engine.time_scale > .985: Engine.time_scale = 1.0
	if muffle: muffle.cutoff_hz = lerpf(500.0, 20000.0, pow(inverse_lerp(SLOW, 1.0, maxf(SLOW, Engine.time_scale)), 2.0))
	if choosing():
		beat -= real
		if beat <= 0:
			beat = lerpf(.42, .85, left / LIMIT)
			main.sfx.play("heart", 0, 1.0)
			main.rumble(.35, .0, 90)
	if life - last_turn > 1.2: turn *= exp(-real * 1.8)
	_place()
	_siblings()
	if way == "call": _mother()
	_sounds()
	sim.p.x = me.x; sim.p.y = me.y
	if way != "wait" and B >= ENDS[way]: hand_over()

## the thief's body: where it is, which way it faces
func _place() -> void:
	var k := keyed(COMES if way == "wait" else GOES[way], clock())
	var side := 1.0 if egg_q.y > 0 else -1.0      # the mirror image, for an egg on your left
	var out := Vector2(LINE.x, LINE.y * side)
	post = egg_q + out * STAND
	var q := world(post + Vector2(k[1], k[2] * side))
	it.x = q.x; it.y = q.y
	it.dir = yaw + out.angle() + PI + k[3] * side
	it.moving = false
	walks = move_toward(walks, float(k[4]), step * 8)
	it.running = k[4] == 2

## She comes back along the open way she left by in the opening, straight at it.
func _mom_sets_off() -> void:
	var last: Array = (GOES.call as Array)[-1]
	var side := 1.0 if egg_q.y > 0 else -1.0
	var it_q := egg_q + Vector2(LINE.x, LINE.y * side) * STAND + Vector2(last[1], last[2] * side)
	var far := Vector2(230, -20)
	for w: Vector4 in Opening._way:
		if w.x > far.x or Vector2(w.x, w.y).length() > 230: far = Vector2(w.x, w.y); if far.length() > 230: break
	far = far.normalized() * 230.0 if far.length() < 230 else far
	var d := (it_q - far).normalized()
	mom_from = world(far)
	mom_to = world(it_q - d * 16.5)
	mom.x = mom_from.x; mom.y = mom_from.y
	mom.state = "wander"; mom.job = "idle"; mom.carrying = false; mom.prey = null; mom.fpt = null; mom.mv = null; mom.creep = false; mom.target = null
	mom.dir = (mom_to - mom_from).angle()

func _mother() -> void:
	var u := clampf((B - .4) / (MEET - .1 - .4), 0, 1)
	var was := Vector2(mom.x, mom.y)
	var q := mom_from.lerp(mom_to, u * (1.16 - .16 * u * u * u))   # full tilt, braking only at the very end
	mom.x = q.x; mom.y = q.y
	mom.moving = u < 1
	mom.running = u < 1
	mom.head_t = -99
	mom.dir = (mom_to - mom_from).angle()
	var r := mom.rig as RexRig
	if r == null: return
	if B < MEET - .55: r.lead = { clip = "run", blend = .25, speed = clampf(was.distance_to(q) / maxf(step, .0001) * M / float(r.stride.run), .7, 1.9) }
	elif B < MEET + .9: r.lead = { clip = "bite", blend = .16, speed = 1.0 }
	else: r.lead = { clip = "idle", blend = .5, speed = 1.0 }
	mom_steps -= step
	if u > 0 and u < 1 and mom_steps <= 0:   # you feel her before you see her
		mom_steps = .34
		var near := clampf(1.0 - Vector2(mom.x, mom.y).distance_to(me) / 240.0, 0, 1)
		main.sfx.play("stepBig", .1, .25 + .75 * near)
		view.add_trauma((.10 + .30 * near) * (.3 if main.reduced else 1.0))
		main.rumble(.15 + .6 * near, .3 * near, 110)
var mom_steps := 0.0

func mom_jaw() -> Vector3:
	if mom == null or mom.view == null: return mouth_at()
	var u := Models.u_of(mom.view)
	return (u.jaw as Node3D).to_global(Vector3(float(u.hl) * .45, -.15, 0))

## the egg falls out of the thief's jaws and breaks
func _smash(t: float) -> void:
	if smash_at == Vector3.ZERO:
		fall_from = egg_node.global_position
		var q := world(egg_q * .70 + Vector2(0, -1.3))   # flung out of its jaws, down in front of you
		smash_at = Vector3(q.x * M, view.stand_at(q.x, q.y) + .1, q.y * M)
	var u := clampf(t / .62, 0, 1)
	if u < 1:
		egg_node.global_transform = Transform3D(Basis(Vector3(sin(yaw), 0, -cos(yaw)), u * 5.0) * egg_at.basis, Vector3(lerpf(fall_from.x, smash_at.x, u), lerpf(fall_from.y, smash_at.y, u) + sin(u * PI) * .55, lerpf(fall_from.z, smash_at.z, u)))
	elif not smashed:
		smashed = true
		sim.F.eggs = maxi(0, int(sim.F.eggs) - 1)   # the last on the list: this one
		var q := Vector2(smash_at.x, smash_at.z) / M
		sim.F.wrecks = sim.F.get("wrecks", []) + [{ x = q.x, y = q.y, a = (me - q).angle() }]
		view.show_wrecks()
		view.burst(q.x, q.y, .15, { n = 14, color = "#e6dcc4", spread = .9, up = 1.1, size = .03 })
		view.burst(q.x, q.y, .12, { n = 12, color = "#c98f3e", spread = .7, up = .9, size = .025 })
		main.sfx.play("snap", .1, 1.0)
		main.sfx.play("crunch", .1, .8)
		main.rumble(.4, .6, 140)

## where each of them wants to be: ahead, to the right, and what it faces
func _siblings() -> void:
	for i in sibs.size():
		var s := sibs[i]
		var want: Vector2 = [Vector2(3.4, -2.7), Vector2(5.4, -4.6), Vector2(1.6, -5.2)][i % 3]
		var fast := 9.0
		var act := ""
		var t := clock()
		if way == "wait" and T > 5.6: want = [Vector2(2.4, -3.3), Vector2(3.1, -5.8), Vector2(.4, -6.0)][i % 3]
		var goes_in: bool = i == 0 and way == "froze"
		s.hop = 0.0
		if goes_in:
			var beside := post + Vector2(-3.4, -.4)
			if t > .12 and t < 1.62:
				want = beside; fast = 15.0
				if t > .50: act = "headbutt"
			elif t > 1.95 and t < 3.9:
				want = egg_q * .62 + Vector2(-.4, -2.6); fast = 7.0
				act = "stumble" if t < 3.35 else "crouch"
			elif t >= 1.62: want = egg_q * .55 + Vector2(.4, -2.9); fast = 5.0
			if t >= 3.9: act = "crouch"
		elif way == "fight" and t > .3 and i < 2:   # they shrink back, then go for it, and are thrown off
			var off: float = FLUNG[i]
			var here := local(Vector2(it.x, it.y))
			if t < 1.35: want = [Vector2(2.0, -5.2), Vector2(.4, -6.6)][i]; fast = 7.0
			elif t < off:
				want = here + [Vector2(-1.6, -2.9), Vector2(1.4, 2.5)][i]; fast = 17.0
				if t > off - .66: act = "headbutt"
			else:
				var land: Vector2 = [Vector2(5.2, -7.6), Vector2(1.2, -4.6)][i]
				want = land; fast = 15.0
				s.hop = sin(PI * clampf((t - off) / .5, 0, 1)) * .42
				act = "stumble" if t < off + 1.4 else "crouch" if t < 5.9 else ""
				if t > 6.2: want = [Vector2(4.2, -5.4), Vector2(2.2, -4.0)][i]; fast = 4.0
		elif way == "run":   # they hide with you
			want = [Vector2(-5.4, -6.4), Vector2(-9.0, -7.2), Vector2(-7.6, -9.0)][i % 3]; fast = 13.0
			if t > 2.0: act = "crouch"
		elif way == "call" and t > .3:   # they get out of the way of her feet
			want = [Vector2(-2.4, -5.6), Vector2(-4.4, -7.0), Vector2(-5.6, -5.2)][i % 3]; fast = 8.0
			if t > 2.2 and t < 7.8: act = "crouch"
		var at := Vector2(s.x, s.y)
		var to := world(want)
		var was := at
		at = at.move_toward(to, fast * step)
		var v := was.distance_to(at) / maxf(step, .0001)
		s.x = at.x; s.y = at.y
		s.moving = v > .5
		var face := Sim.ang_to(s, it)
		if s.moving and v > 6 and act != "stumble" and act != "headbutt": face = (to - was).angle()
		if way != "wait" and t > (6.4 if way == "fight" else 9.0 if way == "call" else 4.6): face = Sim.ang_to(s, { x = me.x, y = me.y })
		s.dir += Sim.wrap_angle(face - s.dir) * (1.0 - exp(-step * 9.0))
		var r := s.rig as RexRig
		if r == null: continue
		var pace: float = v * M / (float(r.stride.run if v > 8 else r.stride.walk) * s.scale)
		if act != "": r.lead = { clip = act, blend = .14, speed = 1.5 if act == "headbutt" else 1.0 }
		elif s.moving: r.lead = { clip = "run" if v > 8 else "walk", blend = .2, speed = clampf(pace, .8, 3.2) }
		else: r.lead = { clip = "crouch" if way == "wait" and T > 7.0 else "idle", blend = .4, speed = 1.0 }

func _sounds() -> void:
	var s: Sfx = main.sfx
	cue("wait", .1, "rustle", func() -> void: s.play("rustle", .5, 1.0))
	cue("wait", 1.5, "rustle2", func() -> void: s.play("rustle", .5, .8))
	cue("wait", 2.3, "chirp", func() -> void: s.play("chirp", -.5, .6))
	cue("wait", 4.7, "click", func() -> void: s.play("click", .5, .9))
	cue("wait", 5.9, "snap", func() -> void: s.play("snap", .5, .7))
	cue("wait", 6.4, "cry", func() -> void: s.play("chirp", -.5, .8))
	cue("wait", 7.7, "sniff", func() -> void: s.play("sniff", .5, .8))
	cue("wait", 8.5, "hiss", func() -> void: s.play("hiss", .5, 1.0))
	if walks > .5 and way != "run":
		stepped -= step * walks
		if stepped <= 0: stepped = .55; s.play("stepSmall", .5, .5)
	cue("fight", .1, "bite", func() -> void: view.trigger_attack("bite"))
	cue("fight", .46, "hit", func() -> void: _thud(.55); s.play("bite", .2, 1.0); s.play("hit", .2, 1.0); s.play("hiss", .3, .9))
	cue("fight", 1.32, "hiss", func() -> void: s.play("hiss", .3, 1.0))
	cue("fight", 1.60, "cut", func() -> void:
		_thud(.7)
		s.play("claw", 0, 1.0); s.play("hurt", 0, 1.0)
		sim.flash = .5
		sim.roll = .16 if not main.reduced else 0.0
		sim.p.hp = maxf(minf(sim.p.hp, 45), sim.p.hp - 34))
	for i in mini(2, sibs.size()):
		cue("fight", FLUNG[i] - .8, "go%d" % i, func() -> void: s.play("chirp", -.4 + i * .5, 1.0))
		cue("fight", FLUNG[i], "off%d" % i, func() -> void: _thud(.35); s.play("hit", .3, .9); s.play("squeak", -.3 + i * .3, 1.0))
		cue("fight", FLUNG[i] + .5, "down%d" % i, func() -> void: s.play("rustle", -.3, .9))
	cue("fight", 6.2, "sad", func() -> void: s.play("chirp", -.3, .6))
	cue("call", .02, "cry", func() -> void: s.play("cry", 0, 1.0, true))
	cue("call", .75, "cry2", func() -> void: s.play("cry", 0, .8, true))
	cue("call", 1.25, "roar", func() -> void: s.play("roar", .1, .55); main.rumble(.4, .1, 500))
	cue("call", 1.5, "hiss", func() -> void: s.play("hiss", .3, .8))
	cue("call", MEET - .9, "roar2", func() -> void: s.play("growl", .1, 1.0))
	cue("call", MEET, "kill", func() -> void: _thud(1.0); s.play("bite", .1, 1.0); s.play("crunch", .1, 1.0); s.play("squeak", .2, 1.0))
	cue("call", MEET + 1.75, "drop", func() -> void: _thud(.4); s.play("hit", .2, .7))
	cue("call", 9.0, "croon", func() -> void: s.play("mother", 0, .8))
	cue("run", .05, "steps", func() -> void: s.play("stepMe", 0, 1.0))
	for k in 6: cue("run", .25 + k * .22, "step%d" % k, func() -> void: s.play("stepMe", 0, .9))
	cue("run", 1.1, "snap", func() -> void: s.play("snap", 0, .9, true))
	cue("run", 1.3, "cry", func() -> void: s.play("cry", 0, .8, true))
	cue("run", 4.4, "click", func() -> void: s.play("click", .3, .7))
	cue("froze", .5, "chirp", func() -> void: s.play("chirp", -.4, 1.0))
	if sibs.size():
		cue("froze", 1.12, "hit", func() -> void: _thud(.3); s.play("hit", .3, .9); s.play("hiss", .4, .9))
		cue("froze", 1.85, "bite", func() -> void: _thud(.4); s.play("bite", .3, 1.0); s.play("cry", 0, 1.0))
	else: cue("froze", 1.4, "snap", func() -> void: s.play("snap", .4, 1.0))

func _thud(k: float) -> void:
	view.add_trauma(k if not main.reduced else k * .3)
	main.rumble(k, .9, 180)
	view.burst(it.x, it.y, .5, { n = 8, color = "#b8a888", spread = .8, up = .8, size = .03 })

## nose down, jaws, a flinch: its pose, and how open its mouth is
func _acts() -> void:
	var r := it.rig as Models.Rig
	if r == null or it.view == null: return
	var down := Models.reach_cached(r, .20 / SIZE)
	var g := PackedFloat32Array([-.12, .02, 0, .0, 0, 0, .0, 0, 0])     # creeping
	var rate := 6.0
	var t := clock()
	if way == "wait":
		if T > 4.4 and T < 5.5: g = PackedFloat32Array([0, .04, 0, .28, sin(T * 2.6) * .5, 0, .1, 0, 0])
		if T > 7.1: g = down.duplicate(); g[Models.PMOUTH] = .05; g[Models.PNECK] += .10 + sin(T * 9) * .03
		if T > 8.3 and T < 9.15: g = PackedFloat32Array([-.06, .0, 0, .12, 0, .05, .85, .2, 0]); rate = 9
		if T >= 9.15: g = down.duplicate(); g[Models.PMOUTH] = .95 - .7 * clampf((T - CHOICE) / (LIMIT * SLOW * 1.15), 0, 1); rate = 10
	else:
		var takes: bool = way == "run" or way == "call" or (way == "froze" and sibs.is_empty())
		var hit: float = LETS_GO.get(way, 99.0)
		if takes: g = down.duplicate() if t < grabs() + .2 else PackedFloat32Array([0, .06, 0, .25, 0, .1, .55, 0, 0]); rate = 4.0
		elif t < hit: g = down.duplicate(); g[Models.PMOUTH] = .3
		elif t < hit + .4: g = PackedFloat32Array([0, .16, .22, .38, .5, 0, .9, .4, 0]); rate = 26
		elif it.running: g = PackedFloat32Array([-.05, -.02, 0, -.1, 0, 0, .3, 0, 0])
		else: g = PackedFloat32Array([-.1, 0, 0, .05, 0, 0, .8, .2, 0]); rate = 12
		if way == "fight" and t > 1.30 and t < 1.75: g = PackedFloat32Array([-.05, -.12, 0, -.35, 0, 0, 1.0, 0, 0]); rate = 24
		for off: float in FLUNG if way == "fight" else []:   # it whips round and throws them off
			if t > off - .12 and t < off + .14: g = PackedFloat32Array([-.12, .05, -.35 if off == FLUNG[0] else .35, .1, -.7 if off == FLUNG[0] else .7, 0, 1.0, -.6, 0]); rate = 28
		if way == "call" and t > 1.4: g[Models.PNECK] = .16; g[Models.PNECKY] = .5 * sin(t * 2.1)   # it has heard her
		if way == "call" and t > MEET: g = PackedFloat32Array([0, 0, 0, -.2, .3, 0, .6, 0, 0]); rate = 14
		if way == "froze" and sibs.size() and t > 1.5 and t < 2.1: g = PackedFloat32Array([-.1, -.14, 0, -.55, .35, 0, 1.0 if t < 1.85 else .1, 0, 0]); rate = 24
	for i in 9: pose[i] += (g[i] - pose[i]) * (1.0 - exp(-step * rate))
	var here := Vector2(it.x, it.y)
	var fwd := Vector2(cos(it.dir), sin(it.dir))
	var tilt := atan2(view.stand_at(here.x + fwd.x * 3, here.y + fwd.y * 3) - view.stand_at(here.x - fwd.x * 3, here.y - fwd.y * 3), 6 * M) * .6
	tilt = clampf(tilt, -.16, .16)   # on the rim it bends its legs, not its whole body
	it.view.transform = Transform3D(Basis.from_euler(Vector3(pose[Models.PROLL], -it.dir, tilt)).scaled(Vector3.ONE * SIZE), Vector3(it.x * M, view.stand_at(it.x, it.y), it.y * M))
	if way == "call" and t > MEET: _killed(t - MEET)
	Models.pose_rig(r, life_slow, walks if walks > .15 else 0.0, it.id, pose)

var life_slow := 0.0

## caught up in her jaws, shaken once, and thrown down
func _killed(t: float) -> void:
	var g := Vector3(it.x * M, view.stand_at(it.x, it.y), it.y * M)
	var held_by := mom_jaw() - Vector3(0, 1.05, 0)
	if body_to == Vector3.ZERO:
		var out := (mom_to - mom_from).normalized().orthogonal() * (-1.0 if local(Vector2(it.x, it.y)).y < 0 else 1.0)
		var q := Vector2(it.x, it.y) + out * 5.0 - (mom_to - mom_from).normalized() * 1.0
		body_to = Vector3(q.x * M, view.stand_at(q.x, q.y), q.y * M)
	var up := soft(clampf(t / .35, 0, 1))
	var at := g.lerp(held_by, up)
	var roll := 1.35 * up + sin(clampf((t - .35) / .9, 0, 1) * TAU * 1.5) * .35
	if t > 1.3:
		var u := clampf((t - 1.3) / .45, 0, 1)
		at = Vector3(lerpf(held_by.x, body_to.x, u), lerpf(held_by.y, body_to.y, u * u), lerpf(held_by.z, body_to.z, u))
		roll = 1.35
	it.view.transform = Transform3D(Basis.from_euler(Vector3(roll, -it.dir, 0)).scaled(Vector3.ONE * SIZE), at)

func mouth_at() -> Vector3:
	if it.view == null: return Vector3(it.x * M, 1, it.y * M)
	var u := Models.u_of(it.view)
	return (u.jaw as Node3D).to_global(Vector3(float(u.hl) * .75, -float(u.hh) * .1, 0))

## the egg: in the nest, in its jaws, or dropped
func _egg() -> void:
	var takes: bool = way == "run" or way == "call" or (way == "froze" and sibs.is_empty())
	var t := clock()
	if way == "call" and t > MEET + .1:
		_smash(t - MEET - .1)
		return
	if way != "wait" and takes and t > grabs() and fall != -2.0:
		held = move_toward(held, 1.0, step * 3)
		var b := egg_at.basis
		egg_node.global_transform = Transform3D(b, egg_at.origin.lerp(mouth_at() + Vector3(cos(it.dir) * .10, -.10, sin(it.dir) * .10), soft(held)))
	elif LETS_GO.has(way) and not takes and fall < 0 and t >= float(LETS_GO[way]):
		fall = 0.0
	if fall >= 0 and fall < .7:   # knocked out of its jaws: it hops and rolls back
		fall = minf(.7, fall + step)
		var u := fall / .7
		var o := egg_at.origin + Vector3(0, sin(u * PI) * .10 + absf(sin(u * PI * 3)) * .02 * (1 - u), 0)
		egg_node.global_transform = Transform3D(Basis(Vector3(cos(yaw), 0, sin(yaw)), sin(u * PI * 2) * .35 * (1 - u)) * egg_at.basis, o)

func _goal(what: String) -> Vector3:
	match what:
		"rim": var q := world(egg_q * 1.9); return Vector3(q.x * M, view.stand_at(q.x, q.y) + .35, q.y * M)
		"thief": return Vector3(it.x * M, view.stand_at(it.x, it.y) + 1.0, it.y * M)
		"head": return mouth_at()
		"both":
			var m := mouth_at()
			return m.lerp(Vector3(it.x * M, view.stand_at(it.x, it.y) + 1.0, it.y * M), .38)
		"egg": return egg_node.global_position
		"wreck": return smash_at
		"mom": return mom_jaw().lerp(Vector3(mom.x * M, view.stand_at(mom.x, mom.y) + 2.0, mom.y * M), .15)
		"away": var q := world(Vector2(-16, -7)); return Vector3(q.x * M, view.stand_at(q.x, q.y) + .2, q.y * M)
		"pal":
			if sibs.is_empty(): return egg_node.global_position
			var s := sibs[0]
			return Vector3((s.x + cos(s.dir) * 1.5) * M, view.stand_at(s.x, s.y) + .32, (s.y + sin(s.dir) * 1.5) * M)
	return Vector3.ZERO

func after() -> void:
	var cam := view.cam
	if handing >= 0:   # back to your own height, and the words fade
		var k := soft(clampf(handing / 1.2, 0, 1))
		if handing < 1.2: cam.global_position = eye.lerp(cam.global_position, k)
		elif cam.near < .05: cam.near = .05
		if card: card.modulate.a = clampf(minf(handing * 1.5, 6.5 - handing), 0, 1)
		if handing > 6.5: close()
		return
	if sim.mode == "pause":
		box.visible = false
		return
	life_slow += step
	if way == "call" and mom.rig is RexRig:   # her head goes down to it, and later to you
		var low := smoothstep(MEET - .6, MEET - .05, B) * (1.0 - smoothstep(MEET + .15, MEET + .7, B))
		(mom.rig as RexRig).aim(-.55 * low - .35 * smoothstep(MEET + 1.4, MEET + 2.6, B), 0.0)
	_acts()
	_egg()
	var t := clock()
	var y := keyed(YOU[way], t)
	var q := world(egg_q * y[1] + Vector2(y[2], y[3]))
	var tall: float = Species.ALL.trex.sz * sim.p_scale() * M * .34
	var at := Vector3(q.x * M, view.stand_at(q.x, q.y) + tall * y[4] + sin(life * 1.9) * .004, q.y * M)
	eye = from_eye.lerp(at, soft(clampf(T / 1.6, 0, 1))) if way == "wait" else at
	var what: String = EYES[way][0][1]
	for e: Array in EYES[way]:
		if t >= e[0]: what = e[1]
	var d := (_goal(what) - eye).normalized()
	var want := Vector2(atan2(d.z, d.x), minf(asin(clampf(d.y, -1, 1)), .30))
	var quick := 9.0 if way == "run" else 3.2 if way == "wait" else 6.0
	var k := 1.0 - exp(-step * quick)
	gaze.x += Sim.wrap_angle(want.x - gaze.x) * k
	gaze.y += (want.y - gaze.y) * k
	var shook := cam.global_transform.basis.get_euler().z   # the shaking and the roll the view has already worked out
	var jolt := cam.global_position
	var side := gaze.x + turn.x
	var up := clampf(gaze.y + turn.y, -1.2, 1.2)
	cam.look_at_from_position(eye, eye + Vector3(cos(side) * cos(up), sin(up), sin(side) * cos(up)), Vector3.UP)
	cam.rotate_object_local(Vector3.BACK, shook)
	if not main.reduced and view.trauma > .02:
		var a := view.trauma * view.trauma * .05
		cam.rotate_object_local(Vector3.RIGHT, sin(life * 47) * a)
		cam.rotate_object_local(Vector3.UP, sin(life * 39 + 1) * a)
	var slow := 1.0 - inverse_lerp(SLOW, 1.0, clampf(Engine.time_scale, SLOW, 1.0))
	cam.fov = 75.0 - (0.0 if main.reduced else (9.0 + 5.0 * (1.0 - left / LIMIT)) * slow)
	_screen(slow)

func hand_over() -> void:
	handing = 0.0
	Engine.time_scale = 1.0
	sim.mode = "play"
	var q := Vector2(eye.x, eye.z) / M
	sim.p.x = q.x; sim.p.y = q.y
	sim.p.yaw = gaze.x + turn.x
	sim.p.pitch = clampf(gaze.y + turn.y, -1.1, 1.1)
	var lost: bool = way == "run" or (way == "froze" and sibs.is_empty())
	if lost:
		sim.F.eggs = maxi(0, int(sim.F.eggs) - 1)
		leave_tracks(sim, world(egg_q))
		view.show_wrecks()
	egg_node.global_transform = egg_at
	fall = -2.0
	sim.F.thief = { choice = picked, way = way, egg_lost = lost or smashed, day = sim.day() }   # what later scenes will ask about
	if way == "fight":
		sim.F.scar = true
		Story.record_habit(sim, "boldness", 2.5)
		Story.record_habit(sim, "family_bond", 1.8)
	elif way == "run":
		Story.record_habit(sim, "boldness", -2.0)
		Story.record_habit(sim, "family_bond", -1.2)
	elif way == "call":
		Story.record_habit(sim, "family_bond", 1.0)
	elif way == "froze":
		Story.record_habit(sim, "boldness", -1.5)
		if sibs.size(): sim.F.sib_limp = true
	sim.F.erase("thief_at")
	sim.F.erase("thief_out")
	if way == "run":   # it knows the way now: the next night it is back for another
		var back := (floorf(sim.time / Sim.DAY) + BACK_AT) * Sim.DAY
		sim.F.thief_at = back if back > sim.time + 50 else back + Sim.DAY
	if way == "froze" and sibs.size():
		sibs[0].hp = sibs[0].max_hp * .45
		sim.F.thief.hurt = sibs[0].slot
	for s in sibs:
		if s.rig is RexRig: (s.rig as RexRig).lead = {}
		s.moving = false; s.job = "idle"; s.state = "wander"; s.head_t = sim.time + 3; s.hop = 0.0
	it.scale = SIZE; it.state = "leave"; it.running = true; it.ap = pose
	sim.quiet = 0.0
	sim.calm_for = maxf(sim.calm_for, 90.0)        # nothing else for a while
	if way == "call":
		it.x = body_to.x / M; it.y = body_to.z / M
		var body := sim.kill(it, mom)
		if body: body.fall_t = 1.0
		if mom.rig is RexRig: (mom.rig as RexRig).lead = {}
		mom.moving = false; mom.running = false
		mom.job = "idle"; mom.state = "wander"
		mom.head_t = sim.time + 6
		mom.fed_t = sim.time + 120         # she stays with you now
	var key := "froze_alone" if way == "froze" and sibs.is_empty() else way
	sim.log_event({ fight = "Fought an egg thief off and was hurt. The egg was saved.", run = "Hid while a thief took an egg.", call = "Called your mother to an egg thief. She killed it, and the egg was broken.",
		froze = "Froze when a thief came. A sibling was hurt.", froze_alone = "Froze when a thief came. It took an egg." }[key], true)
	card.text = WORDS[key]
	box.visible = false
	sheet.visible = false
	main.hud.set_play_visible(true)

# ---------------- what is drawn over it ----------------
const GREY := "shader_type canvas_item;
uniform sampler2D seen : hint_screen_texture, filter_linear;
uniform float k = 0.0;
uniform float late = 0.0;
void fragment() {
	vec3 c = texture(seen, SCREEN_UV).rgb;
	float g = dot(c, vec3(.3, .59, .11));
	float d = length((UV - .5) * vec2(1.15, 1.0));
	c = mix(c, vec3(g) * vec3(1.04, 1.0, .92), .55 * k * smoothstep(.12, .6, d));
	c *= 1.0 - k * smoothstep(.30, .85, d) * .85;
	c = mix(c, c * vec3(1.25, .55, .45), k * late * smoothstep(.35, .8, d));
	COLOR = vec4(c, 1.0);
}"

func _build_screen() -> void:
	layer = CanvasLayer.new()
	layer.layer = 0
	sheet = ColorRect.new()
	sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
	sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mt := ShaderMaterial.new()
	mt.shader = Shader.new()
	mt.shader.code = GREY
	sheet.material = mt
	sheet.visible = false
	layer.add_child(sheet)
	box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 16)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var line := Control.new()
	line.custom_minimum_size = Vector2(560, 8)
	var back := ColorRect.new()
	back.color = Color(0, 0, 0, .55)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.add_child(back)
	bar = ColorRect.new()
	line.add_child(bar)
	box.add_child(line)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 20)
	box.add_child(row)
	for o: Array in [["run", "Run"], ["attack", "Fight"], ["call", "Call mother"]]:
		var c := PanelContainer.new()
		c.add_theme_stylebox_override("panel", main.hud._make_sb(Color(.04, .055, .046, .82), 12, Hud.BORDER_HI, 2, 22, 12))
		c.custom_minimum_size = Vector2(250, 74)
		var h := HBoxContainer.new()
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		h.add_theme_constant_override("separation", 16)
		var key: Label = main.hud._label("", 20, Hud.AMBER)
		key.name = "key"
		var kp := PanelContainer.new()
		kp.add_theme_stylebox_override("panel", main.hud._make_sb(Color(.32, .22, .1, .9), 7, Color(Hud.AMBER, .6), 1, 12, 5))
		kp.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		kp.add_child(key)
		h.add_child(kp)
		h.add_child(main.hud._label(o[1], 32, Hud.INK))
		c.add_child(h)
		c.set_meta("key", key)
		row.add_child(c)
		cards[o[0]] = c
		if o[0] == "call": c.visible = mom != null
	layer.add_child(box)
	box.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 30)
	box.grow_horizontal = Control.GROW_DIRECTION_BOTH
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.visible = false
	card = main.hud._label("", 26, Hud.INK)
	card.add_theme_constant_override("outline_size", 8)
	card.add_theme_color_override("font_outline_color", Color(0, 0, 0, .75))
	card.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM, Control.PRESET_MODE_MINSIZE, 150)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.modulate.a = 0
	layer.add_child(card)
	for c: Control in layer.find_children("*", "Control", true, false): c.mouse_filter = Control.MOUSE_FILTER_IGNORE   # clicks go to the game
	main.add_child(layer)

func _screen(slow: float) -> void:
	sheet.visible = slow > .01
	var u := clampf(left / LIMIT, 0, 1)
	(sheet.material as ShaderMaterial).set_shader_parameter("k", slow)
	(sheet.material as ShaderMaterial).set_shader_parameter("late", 1.0 - smoothstep(.0, .45, u))
	box.visible = choosing() or (picked != "" and B < .45 and slow > .02)
	if not box.visible: return
	box.modulate.a = minf(1.0, (LIMIT - left) / .22) if choosing() else clampf(slow * 2.0, 0, 1)
	for k: String in cards:
		var pad: bool = main.pad_on
		(cards[k].get_meta("key") as Label).text = { attack = "R2", run = "L2", call = "△" }[k] if pad else { attack = "Click", run = "Shift", call = "V" }[k]
	var w := (bar.get_parent() as Control).size.x
	bar.size = Vector2(w * u, 8)
	bar.position = Vector2(w * (1 - u) * .5, 0)
	bar.color = Hud.AMBER.lerp(Hud.TERRA, 1.0 - smoothstep(.15, .5, u))
