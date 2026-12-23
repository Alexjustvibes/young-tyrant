extends SceneTree
## Poses the opening cutscene in the real world, one still per shot, for the storyboards.
## godot --path godot --script res://tests/story_shots.gd -- <folder> [shot,shot]
const SEED := 586453295
const M := .25   # metres in one world unit
var main: Node
var out := ""
var only: PackedStringArray = []
var f := 0
var n := 0
var i := -1
var ready := false
var nest := Vector2.ZERO
var yaw := 0.0          # the way you face: the most open view from the nest
var mom: Ent
var sibs: Array[Ent] = []
var glare: ColorRect
var SHOTS: PackedStringArray = ["01_dark", "02_cracks", "03_break", "04_left", "04_right", "05_sky", "06_mother", "06_nuzzle", "07_begging", "08_leaving", "09_herds", "10_play", "plan"]

func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	out = a[0]
	if a.size() > 1: only = a[1].split(",")
	main = (load("res://main.tscn") as PackedScene).instantiate()
	root.add_child(main)
	process_frame.connect(_step)

func at(ang: float, d: float) -> Vector2: return nest + Vector2(cos(yaw + ang), sin(yaw + ang)) * d
func put(e: Ent, pos: Vector2, dir: float) -> void:
	e.x = pos.x; e.y = pos.y; e.dir = dir
	e.moving = false; e.running = false; e.act = ""; e.state = "wander"; e.job = "idle"; e.head_t = 0; e.voice_t = -99; e.roar_t = -99
func stood(q: Vector2) -> float: return main.view.stand_at(q.x, q.y)
func ground(q: Vector2) -> float: return main.view.height_at(q.x, q.y)

func setup() -> void:
	var sim: Sim = main.sim
	ready = true
	main.set_process(false); main.set_process_input(false); main.set_process_unhandled_input(false)
	nest = sim.nest_pos()
	sim.time = Sim.DAY * .33
	mom = sim.find_tag("mother")
	sim.F.eggs = 3
	for o in sim.ents:
		if o != mom and Vector2(o.x, o.y).distance_to(nest) < 700: o.dead = true
	sim.F.sibs = 2
	for k in 2:
		var s := sim.add_sib(k)
		sibs.append(s)
		if not sim.ents.has(s): sim.ents.append(s)
	var egg_up: float = main.view.egg.group.position.y - stood(Vector2(sim.p.x, sim.p.y))
	nest = overlook()   # the world's own nest is ringed by trees; the story needs one with a view
	main.view.seat_nest(main.view.nest_view, nest.x, nest.y)
	for o in sim.ents:
		if o != mom and Vector2(o.x, o.y).distance_to(nest) < 700: o.dead = true
	var best := -1
	var seen: Array[Vector2] = []
	for k in 36:   # face the way that shows the most far-off open ground
		var a := k / 36.0 * TAU
		var got := in_sight(a)
		if got.size() > best: best = got.size(); yaw = a; seen = got
	print("open view: yaw %.2f, %d places in sight" % [yaw, best])
	# your egg stands at the back of the nest, turned to the view
	var egg = main.view.egg
	var me := at(PI, 3.4)
	egg.group.position = Vector3(me.x * M, stood(me) + egg_up, me.y * M)
	egg.group.rotation.y = -yaw
	# the three unhatched eggs, to the left, clear of the view; the nest lifted out of the grass
	var nv: Node3D = main.view.nest_view
	var ev: Array[Node3D] = nv.get_meta("eggs")
	for k in 3:
		var q := at([-.95, -1.45, -1.95][k], [2.9, 2.2, 2.5][k])
		ev[k].global_position = Vector3(q.x * M, nv.global_position.y + .2, q.y * M)
	sim.p.yaw = yaw; sim.p.pitch = 0
	main.view.lid_k = 0
	main.hud.visible = false
	var layer := CanvasLayer.new()
	glare = ColorRect.new()
	glare.set_anchors_preset(Control.PRESET_FULL_RECT)
	glare.color = Color(1, .95, .82, 0)
	layer.add_child(glare); root.add_child(layer)
	# the distant herds, there from the start
	var placed: Array[Vector2] = []
	for q in seen:
		var d := q.distance_to(nest)
		var near := false
		for o in placed: near = near or o.distance_to(q) < 40
		if near or placed.size() >= 13: continue
		placed.append(q)
		herd("trike" if placed.size() % 4 == 0 else "edmonto", q, placed.size() * 1.3)
	print("herd animals: ", placed.size())

## a level, open spot with the widest view over lower ground
func overlook() -> Vector2:
	var sim: Sim = main.sim
	var top := -1.0
	var res := nest
	var t0 := Time.get_ticks_msec()
	for ty in range(14, View.H - 14, 5):
		for tx in range(14, View.W - 14, 5):
			var t: int = sim.w.t[ty * View.W + tx]
			if t != WorldGen.FERN and t != WorldGen.FLATS or not sim.clearing(tx, ty): continue
			var q := Vector2(tx * 16.0 + 8, ty * 16.0 + 8)
			var bump := 0.0
			for k in 8: bump = maxf(bump, absf(ground(q + Vector2(cos(k * .785), sin(k * .785)) * 9) - ground(q)))
			if bump > .22: continue
			nest = q
			for k in 12:
				var open := in_sight(k / 12.0 * TAU, 60).size()
				if open > top: top = open; res = q
			if Time.get_ticks_msec() - t0 > 25000: break
	print("overlook at ", res, " score ", top, " in ", Time.get_ticks_msec() - t0, " ms")
	return res

## open places between 45 and 130 m off that you could see an animal standing in
func in_sight(a: float, gap := 20) -> Array[Vector2]:
	var sim: Sim = main.sim
	var res: Array[Vector2] = []
	var eye := ground(nest) + .9
	for d in range(140, 520, gap):
		for w: float in [0.0, -.08, .08, -.17, .17, -.27, .27]:
			var u := Vector2(cos(a + w), sin(a + w))
			var q := nest + u * d
			if q.x < 40 or q.y < 40 or q.x > View.W * 16 - 40 or q.y > View.H * 16 - 40: continue
			var t: int = sim.w.t[int(q.y / 16) * View.W + int(q.x / 16)]
			if t == WorldGen.FOREST or sim.in_water(q.x, q.y): continue
			var up := (ground(q) + 2.2 - eye) / d
			var ok := true
			for s in range(16, d, 8):
				var g := nest + u * s
				if (ground(g) + 1.1 - eye) / s > up or sim.w.t[int(g.y / 16) * View.W + int(g.x / 16)] == WorldGen.FOREST: ok = false; break
			if ok: res.append(q)
	return res

func herd(sp: String, q: Vector2, turn: float) -> void:
	var sim: Sim = main.sim
	var e := sim.ent(sp, q.x, q.y, { scale = .8 + fmod(q.x, 7) * .04 })
	e.dir = yaw + turn
	if not sim.ents.has(e): sim.ents.append(e)

func pose(k: String) -> void:
	var sim: Sim = main.sim
	glare.color.a = 0
	main.view.nest_view.visible = k != "01_dark"
	put(mom, at(PI, 260), yaw)
	put(sibs[0], at(-.50, 3.4), yaw + 2.3)
	put(sibs[1], at(.95, 3.6), yaw - 2.4)
	var egg = main.view.egg
	match k:
		"02_cracks": for q in 3: main.view.push_egg()
		"03_break":
			while egg and egg.n < 5: main.view.push_egg()
			glare.color.a = .30
		"06_mother": put(sibs[0], at(-.6, 3.6), yaw + .3); put(mom, at(.75, 34), yaw - PI / 2 - .45); mom.act = "drink"
		"06_nuzzle": put(sibs[0], at(-1.5, 3.4), yaw + .8); put(mom, at(.35, 30), yaw - PI / 2 - .85); mom.act = "drink"
		"07_begging":
			put(mom, at(.12, 27), yaw + .12 + PI * .8); mom.act = "drink"
			put(sibs[0], at(-.35, 2.2), yaw + .35); put(sibs[1], at(.75, 2.8), yaw - .1)
			for s in sibs: s.moving = true; s.running = true
		"08_leaving":
			put(mom, at(.10, 54), yaw + .35); mom.moving = true
			put(sibs[0], at(-.3, 3.0), yaw + .3); put(sibs[1], at(.6, 3.0), yaw - .1)
		"09_herds": put(sibs[1], at(.95, 5.2), yaw - .3)
		"10_play": put(sibs[0], at(-.4, 3.4), yaw + 1.9); put(sibs[1], at(.55, 3.0), yaw - 2.2)

func look(k: String, t: float) -> void:
	var cam: Camera3D = main.view.cam
	var pos := at(PI, 3.4)   # you sit at the back of the nest, the eggs in front
	var eye := .40
	var a := 0.0; var p := -.04; var fov := 70.0; var tilt := 0.0
	match k:
		"01_dark", "02_cracks", "03_break": return   # the game's own view from inside the egg
		"04_left": a = -.72; p = -.14; tilt = .05
		"04_right": a = .85; p = -.18; tilt = -.05
		"05_sky": a = -.15; p = .85; fov = 78
		"06_mother": a = .34; p = .14
		"06_nuzzle": a = .10; p = .34; tilt = .14; fov = 80
		"07_begging": a = .03; p = .20
		"08_leaving": a = -.06; p = .03
		"09_herds": a = -.06; p = .03; fov = 33; eye = .75; pos = at(.1, 4.6)   # up on the rim to see out
		"10_play": p = -.07; fov = 75
	var c := Vector3(pos.x * M, ground(pos) + eye, pos.y * M)
	if k == "plan": 
		c = Vector3(nest.x * M, ground(nest) + 3.4, nest.y * M) - Vector3(cos(yaw), 0, sin(yaw)) * 2.2
		p = -.95
	cam.fov = fov
	cam.look_at_from_position(c, c + Vector3(cos(yaw + a) * cos(p), sin(p), sin(yaw + a) * cos(p)), Vector3.UP)
	cam.rotate_object_local(Vector3.BACK, tilt)

## slides your mother until her snout is where the shot wants it
func snout_to(a: float, d: float) -> void:
	if mom.rig == null: return
	var j: Vector3 = (mom.rig as RexRig).jaw.global_position
	var want := at(PI, 3.4) + Vector2(cos(yaw + a), sin(yaw + a)) * d
	mom.x += want.x - j.x / M; mom.y += want.y - j.z / M

func _step() -> void:
	f += 1
	var sim: Sim = main.sim
	if f == 2: main.begin(SEED)
	if sim.seed != SEED or main.hud.loading.visible: return
	if sim.mode == "chapter": sim.chap_end = 0
	if not ready:
		if sim.mode != "hatch" or f < 60: return
		setup()
		n = 999
	n += 1
	if n > 70:
		i += 1
		while i < SHOTS.size() and only.size() and not only.has(SHOTS[i]): i += 1
		if i >= SHOTS.size(): quit(0); return
		n = 0
		pose(SHOTS[i])
	var k := SHOTS[i]
	var dt := .033
	if not k.begins_with("0") or int(k.left(2)) > 3:
		if main.view.egg: main.view.egg.group.queue_free(); main.view.egg = null
		sim.hatch = null; sim.mode = "play"
	elif k != "03_break" or n > 58: main.view.step_hatch(dt)   # shards in mid-air
	var walk: float = { "07_begging": 14.0, "08_leaving": 6.0 }.get(k, 0.0)
	if walk > 0 and n < 68:
		for e: Ent in (sibs if k == "07_begging" else [mom]):   # on the spot: the ground speed only drives the legs
			var s := walk * dt * (1.0 if n % 2 else -1.0)
			e.x += cos(e.dir) * s; e.y += sin(e.dir) * s
	sim.p.x = at(PI, 3.4).x; sim.p.y = at(PI, 3.4).y; sim.p.yaw = yaw; sim.p.pitch = .05
	if n > 40:
		if k == "06_mother": snout_to(.36, 13.0)
		elif k == "06_nuzzle": snout_to(.10, 8.6)
		elif k == "07_begging": snout_to(.16, 19)
	main.view.render(sim.time + n * dt, dt)
	look(k, n * dt)
	if n == 67:
		root.get_texture().get_image().save_png(out.path_join(k + ".png"))
		print("shot ", k, "  mother's snout ", (mom.rig as RexRig).jaw.global_position.distance_to(main.view.cam.global_position) if mom.rig else -1.0, " m away")
