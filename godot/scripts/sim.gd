class_name Sim
extends RefCounted
## The living world: your body, every animal, the fights, the family and the goals. No screen code here.
## Ported from prototypes/first-person/js/sim.js. What the player should see or hear goes out through
## `ui` (a SimUI), which main.gd fills in. Units: 1 = 0.25 m. Positions are (x, y) on the map;
## the 3D view puts map y on Godot's z axis.

const DAY := 600.0              # seconds in a day (10-minute narrative pace)
const HUNGER := 0.115           # per second (unhurried calm exploration; sprinting & injury still carry real stakes)
const THIRST := 0.13
const ROAM := 520.0             # how far from the nest your mother lets a baby go
const ROAM_NIGHT := 110.0
const EARSHOT := 560.0          # how far off your mother still hears you call (140 m). Further than that you are on your own
# While you are a baby the big animals keep their distance from the nest: how near they may start or wander, in world units (4 to a metre)
const KEEP_OFF := { edmonto = 800.0, trike = 800.0, ankylo = 800.0, pachy = 700.0, raptor = 1100.0, trood = 650.0, trex = 1200.0, croc = 500.0, thesc = 380.0 }
const POP := { edmonto = 11, trike = 9, ankylo = 7, pachy = 8, thesc = 46, didel = 26, raptor = 6, croc = 22, mesodma = 28, gar = 18, trood = 6 }
const FAMILY := ["mother", "sibling", "mate", "chick"]
const MALE := ["#463a30", "#55402e", "#3e3a34", "#6a4c38"]
const FEM := ["#6b5640", "#5e5038", "#70604a"]
const SCENT_LIFE := 170.0
const HUNGRY := 60.0
const T := WorldGen.T
const W := WorldGen.W
const H := WorldGen.H
const BIOME := WorldGen.BIOME

var ui: SimUI = SimUI.new()
var w: WorldGen.World
var seed := 0
var rng := RandomNumberGenerator.new()
var walk_map: PackedByteArray   # 1 where land animals (and you) can walk
var swim_map: PackedByteArray   # 1 where water animals can swim
var ents: Array[Ent] = []
var next_id := 1
var F: Dictionary = {}
var p: Player
var time := 0.0
var chron: Array[Dictionary] = []
var mode := "play"
var seen: Dictionary = {}
var last_day := 1
var state_t := 0.0
var wind := 0.0
var rain_end := 0.0
var next_rain := 0.0
var trail: Array[Vector2] = []
var trail_t := 0.0
var chap_q: Array[int] = []
var time_scale := 1
var carry: Variant = null       # { by: Ent, to: Vector2 }
var shake := 0.0
var roll := 0.0
var punch := 0.0
var flash := 0.0
var sniff_t := -99.0
var noise_t := -99.0
var last_meal_t := -99.0
var scents: Array[Dictionary] = []
var quiet := 0.0
var calm_for := 32.0
var heat_n := 0.0
var heat_t := 0.0
var combat_t := -99.0
var foe: Ent = null
var foe_t := 0.0
var later: Array = []           # [seconds, Callable]
var play_fight: Variant = null  # { s: Ent, n, t, got, told }
var raid_now: Variant = null    # { g: Array[Ent], t, near }
var raid_t := 0.0
var spots: Array[Dictionary] = []
var marks: Array[Dictionary] = []
var fish_t := 0.0
var tense := false
var tense_t := 0.0
var reach_map: PackedByteArray
var water_spot: Variant = null  # Vector2
var night := false
var night_in := 0.0
var night_all := 0.0
var last_tile := -1
var last_hurt := 0.0
var last_hit := 0.0
var hit_tier := 0
var last_atk_kind := ""
var last_atk_t := 0.0
var dodged := 0
var not_yet := 0.0
var call_cd := 0.0
var sniff_cd := 0.0
var thief_t := 0.0
var sib_roam_t := 0.0
var croc_warn: Ent = null
var look_e: Ent = null
var print_at: Array[Dictionary] = []
var held_k := 0.0
var scene: Dictionary = {}    # where the opening is played: see Opening.plan
var hatch: Variant = null       # { n } while you are still in the egg
var chap_end := 0.0
var die_at := 0.0
var _buf_act := ""
var _buf_t := 0.0
var _bite_sweep_t := 0.0
var _bite_sneak := false
var _bite_tired := 1.0
var _vis_cache := 1.0
var _busy_targets: Dictionary = {}
var _wp_from := PackedInt32Array()
var _wp_stamp := PackedInt32Array()
var _wp_q := PackedInt32Array()
var _wp_gen := 0

func clampf_(v: float, a: float, b: float) -> float: return clampf(v, a, b)

# =============== helpers ===============
static func wrap_angle(a: float) -> float: return atan2(sin(a), cos(a))
static func dist(a: Variant, b: Variant) -> float: return Vector2(a.x - b.x, a.y - b.y).length()
static func ang_to(a: Variant, b: Variant) -> float: return atan2(b.y - a.y, b.x - a.x)
func R(a: float, b: float) -> float: return a + rng.randf() * (b - a)
func chance(k: float) -> bool: return rng.randf() < k
func pick(list: Array) -> Variant: return list[int(rng.randf() * list.size())]
func weighted(list: Array) -> Variant:
	var tot := 0.0
	for o: Array in list: tot += float(o[1])
	var r := rng.randf() * tot
	for o: Array in list:
		r -= float(o[1])
		if r <= 0: return o[0]
	return list[0][0] if list.size() else null

func t_idx(x: float, y: float) -> int:
	var X := int(x / T)
	var Y := int(y / T)
	if X < 0: X = 0
	elif X >= W: X = W - 1
	if Y < 0: Y = 0
	elif Y >= H: Y = H - 1
	return Y * W + X
func biome_at(x: float, y: float) -> Dictionary: return BIOME[w.t[t_idx(x, y)]]
func near_water(x: float, y: float, r: int) -> bool:
	var tx := floori(x / T)
	var ty := floori(y / T)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			var X := tx + dx
			var Y := ty + dy
			if X >= 0 and Y >= 0 and X < W and Y < H and BIOME[w.t[Y * W + X]].drink: return true
	return false
func in_water(x: float, y: float) -> bool:
	var k: String = biome_at(x, y).k
	return k == "shallow" or k == "swamp" or k == "deep"
func _can_enter(x: float, y: float) -> bool:
	var b := biome_at(x, y)
	return b.walk or b.k == "deep"
func _tile_water_depth(tx: int, ty: int) -> float:
	var X := clampi(tx, 0, W - 1)
	var Y := clampi(ty, 0, H - 1)
	var i := Y * W + X
	var b := w.t[i]
	if b == WorldGen.SEA: return 4.0
	if b == WorldGen.DEEP: return 3.2
	if b == WorldGen.SHALLOW or b == WorldGen.SWAMP: return 0.3 + w.depth[i] * 1.4
	return 0.0
## Interpolated water depth in metres at (x, y) (0.0 on dry land, >0 in water; matches View.heights).
func water_depth_at(x: float, y: float) -> float:
	var fx := clampf(x / T - 0.5, 0.0, W - 1.001)
	var fy := clampf(y / T - 0.5, 0.0, H - 1.001)
	var ix := int(fx)
	var iy := int(fy)
	var ax := fx - ix
	var ay := fy - iy
	var d00 := _tile_water_depth(ix, iy)
	var d10 := _tile_water_depth(ix + 1, iy)
	var d01 := _tile_water_depth(ix, iy + 1)
	var d11 := _tile_water_depth(ix + 1, iy + 1)
	return maxf(0.0, lerpf(lerpf(d00, d10, ax), lerpf(d01, d11, ax), ay))
## True only when standing in water or right at the shoreline edge (not 4-8 m back on dry land).
func at_water_edge(x: float, y: float, max_dist: float = -1.0) -> bool:
	if biome_at(x, y).drink: return true
	var lim := max_dist if max_dist > 0.0 else (2.6 + p_size() * 0.25)
	var lim2 := lim * lim
	var tx := floori(x / T)
	var ty := floori(y / T)
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if dx == 0 and dy == 0: continue
			var X := tx + dx
			var Y := ty + dy
			if X < 0 or Y < 0 or X >= W or Y >= H: continue
			if not BIOME[w.t[Y * W + X]].drink: continue
			var cx := clampf(x, float(X * T), float((X + 1) * T))
			var cy := clampf(y, float(Y * T), float((Y + 1) * T))
			var ddx := x - cx
			var ddy := y - cy
			if ddx * ddx + ddy * ddy <= lim2: return true
	return false
## True when (x, y) is safely inside water with margin away from sloping dry banks so fish never clip onto land.
func is_fish_water(x: float, y: float, margin: float = 5.0) -> bool:
	if swim_map.is_empty(): return false
	if swim_map[t_idx(x, y)] != 1: return false
	if margin <= 0.0: return true
	for o: Vector2 in [Vector2(margin, 0), Vector2(-margin, 0), Vector2(0, margin), Vector2(0, -margin)]:
		var nx := x + o.x
		var ny := y + o.y
		if nx < T or ny < T or nx >= (W - 1) * T or ny >= (H - 1) * T: return false
		if swim_map[t_idx(nx, ny)] != 1: return false
	return true
static func scale_of(g: float) -> float: return 0.08 + 0.92 * g / 100.0
func p_scale() -> float: return scale_of(p.growth)
func p_size() -> float: return Species.ALL.trex.sz * p_scale()
func stage() -> int: return F.stage
func day() -> int: return floori(time / DAY) + 1
func frac() -> float: return fmod(time, DAY) / DAY
func tod() -> String:
	var f := frac()
	return "night" if f < 0.22 else "dawn" if f < 0.3 else "day" if f < 0.7 else "dusk" if f < 0.78 else "night"
func nest_pos() -> Vector2: return Vector2(w.L.nest.x * T + 8, w.L.nest.y * T + 8)
func raining() -> bool: return time < rain_end
func has(k: String) -> bool:
	if k == "exhausted": return p.winded
	if k == "starving": return p.food <= 8
	if k == "dehydrated": return p.water <= 8
	return p.cond.has(k)
func conditions() -> Array[String]:
	var out: Array[String] = []
	for k: String in Rules.COND_ORDER:
		if has(k): out.append(k)
	return out
func size_of(o: Variant) -> float:
	if o == p: return p_size()
	if o.sp == "carcass": return 4.0 + sqrt(o.max_meat) * 0.35
	return o.S.sz * o.scale
func rel_angle(e: Variant) -> float: return wrap_angle(ang_to(p, e) - p.yaw)
func face_angle(e: Variant) -> float:
	if p.third_person:
		return minf(absf(wrap_angle(ang_to(p, e) - p.dir)), absf(rel_angle(e)))
	return absf(rel_angle(e))
func pan_for(e: Variant) -> Array:
	var ra := rel_angle(e)
	return [sin(ra), cos(ra) < -0.25]
func say(kind: String, e: Variant, vol: float = 1.0) -> void:
	if e == null or (e is Ent and e.dead): return
	if e is Ent and kind in ["roar", "growl", "mother", "boom", "chirp"]:
		e.voice_t = time
		if kind == "roar": e.roar_t = time
	var d := dist(e, p)
	var v := vol * pow(clampf(1.0 - d / 620.0, 0, 1), 1.3)
	if v > 0.02:
		var pb := pan_for(e)
		ui.play(kind, pb[0], v, pb[1])
func in_view(e: Variant, d: float, half: float = 0.62) -> bool: return d < 320.0 * (0.6 if night else 1.0) and absf(rel_angle(e)) < half
func find_spot(cx: float, cy: float, test: Callable, max_r: int = 70, min_r: int = 1) -> Variant:
	var X0 := floori(cx / T)
	var Y0 := floori(cy / T)
	for r in range(min_r, max_r + 1):
		var n := ceili(r * 6.3)
		var o := int(rng.randf() * n)
		for k in n:
			var a := float(k + o) / n * 6.283
			var X := roundi(X0 + cos(a) * r)
			var Y := roundi(Y0 + sin(a) * r)
			if X < 2 or Y < 2 or X >= W - 2 or Y >= H - 2: continue
			if test.call(X, Y): return Vector2(X * T + 8, Y * T + 8)
	return null
func land_t(X: int, Y: int) -> bool:
	var i := Y * W + X
	var b: Dictionary = BIOME[w.t[i]]
	return b.walk and not b.drink and reach_map[i] != 0
func water_t(X: int, Y: int) -> bool: return BIOME[w.t[Y * W + X]].k == "shallow"
func beside_water_t(X: int, Y: int) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var nx := X + dx
			var ny := Y + dy
			if nx >= 0 and ny >= 0 and nx < W and ny < H and BIOME[w.t[ny * W + nx]].drink: return true
	return false

func log_event(t: String, quiet_log: bool = false) -> void:   # the same thing twice in a life is told once
	for c in chron:
		if c.get("t", "") == t:
			if not quiet_log: ui.toast(t)
			return
	chron.append({ day = day(), t = t })
	if not quiet_log: ui.toast(t)
func toast(t: String) -> void: ui.toast(t)

# =============== entities ===============
func ent(sp: String, x: float, y: float, o: Dictionary = {}) -> Ent:
	var e := Ent.new()
	e.id = next_id
	next_id += 1
	e.sp = sp
	e.S = Species.ALL.get(sp, {})
	e.swimmer = sp == "croc" or sp == "gar" or sp == "bowfin"
	e.x = x
	e.y = y
	e.tx = x
	e.ty = y
	e.dir = rng.randf() * 6.28
	e.nerve = R(0.75, 1.3)
	e.hunger_t = time + R(60, 260)
	e.pt = rng.randf() * 0.25
	for k: String in o: e.set(k, o[k])
	if Rules.BODY.has(sp):
		e.max_hp = Rules.body_hp(sp, e.scale)
		e.hp = e.max_hp
	ents.append(e)
	_index_dirty = true
	return e
func keep_off(sp: String) -> float: return float(KEEP_OFF.get(sp, 0.0)) if F.get("stage", 0) == 0 else 0.0
func random_tile(test: Callable, avoid: Variant, min_d: float, tries: int = 800) -> Variant:
	for k in tries:
		var x := (4 + rng.randf() * (W - 8)) * T
		var y := (4 + rng.randf() * (H - 8)) * T
		if test.call(biome_at(x, y).k, x, y) and (avoid == null or Vector2(x - avoid.x, y - avoid.y).length() > min_d): return Vector2(x, y)
	return null
func spawn_group(sp: String, avoid: Variant, min_d: float, at: Variant = null, n0: int = 0) -> Array[Ent]:
	var S: Dictionary = Species.ALL[sp]
	var is_fish := sp == "gar" or sp == "bowfin"
	var pos: Variant = at
	if pos == null:
		pos = random_tile(func(k: String, x: float, y: float) -> bool: return S.biomes.has(k) and (sp != "croc" or w.depth[t_idx(x, y)] > 0.45) and (not is_fish or is_fish_water(x, y, 5.0)) and Vector2(x, y).distance_to(nest_pos()) > keep_off(sp), avoid, min_d)
	var out: Array[Ent] = []
	if pos == null: return out
	var n := n0 if n0 else int(S.group[0]) + floori(rng.randf() * (int(S.group[1]) - int(S.group[0]) + 1))
	var g := next_id
	var lead_dir := rng.randf() * 6.28
	for i in n:
		var a := rng.randf() * 6.28
		var r := (4.0 + rng.randf() * 6.0 if is_fish else (8 + rng.randf() * (8 if S.sz < 6 else 20))) if i else 0.0
		var young := (sp == "edmonto" or sp == "trike") and i > 1 and chance(0.45)
		var sc := R(0.35, 0.5) if young else R(0.85, 1.1)
		var x: float = pos.x + cos(a) * r
		var y: float = pos.y + sin(a) * r
		var e := ent(sp, x, y, { g = g, leader = i == 0, scale = sc, calf = young, dir = lead_dir })
		if is_fish and i > 0:
			var row := int((i + 1) / 2)
			var side := -1.0 if i % 2 == 1 else 1.0
			e.off = Vector2(-float(row) * R(3.4, 5.2), side * float(row) * R(2.6, 4.2))
			var fx: float = pos.x + e.off.x * cos(lead_dir) - e.off.y * sin(lead_dir)
			var fy: float = pos.y + e.off.x * sin(lead_dir) + e.off.y * cos(lead_dir)
			if is_fish_water(fx, fy, 4.0):
				e.x = fx
				e.y = fy
			else:
				e.x = pos.x
				e.y = pos.y
		elif not can_walk(e, x, y) or (is_fish and not is_fish_water(x, y, 4.0)):
			e.x = pos.x
			e.y = pos.y
		out.append(e)
	old_tracks(out, pos)
	return out
func swims(e: Ent) -> bool: return e.swimmer
func can_walk(e: Ent, x: float, y: float) -> bool:
	var i := t_idx(x, y)
	return (swim_map[i] if e.swimmer else walk_map[i]) == 1
func build_maps() -> void:
	walk_map = PackedByteArray()
	walk_map.resize(W * H)
	swim_map = PackedByteArray()
	swim_map.resize(W * H)
	for i in W * H:
		var b: Dictionary = BIOME[w.t[i]]
		walk_map[i] = 1 if b.walk else 0
		swim_map[i] = 1 if b.k == "shallow" or b.k == "deep" or b.k == "swamp" else 0
	if _wp_from.size() != W * H:
		_wp_from.resize(W * H)
		_wp_stamp.resize(W * H)
		_wp_stamp.fill(0)
		_wp_q.resize(W * H)
		_wp_gen = 0
## the leader of e's herd, school or pack, or null
func leader_of(e: Ent) -> Ent:
	if _index_dirty: _reindex()
	for o: Ent in _by_group.get(e.g, []):
		if o.leader and not o.dead: return o
	return null
# Herds, packs and family roles are looked up many times a tick, so they are indexed.
# The index is rebuilt after anything is born or changes role; the dead are skipped when read.
var _by_group: Dictionary = {}   # group id -> Array[Ent]
var _by_tag: Dictionary = {}     # tag -> Array[Ent]
var _index_dirty := true
func _reindex() -> void:
	_by_group = {}
	_by_tag = {}
	for o in ents:
		if o.dead: continue
		if o.g:
			if not _by_group.has(o.g): _by_group[o.g] = [] as Array[Ent]
			_by_group[o.g].append(o)
		if o.tag != "":
			if not _by_tag.has(o.tag): _by_tag[o.tag] = [] as Array[Ent]
			_by_tag[o.tag].append(o)
	_index_dirty = false
func group_of(e: Ent) -> Array[Ent]:
	var out: Array[Ent] = []
	if not e.g:
		out.append(e)
		return out
	if _index_dirty: _reindex()
	for o: Ent in _by_group.get(e.g, []):
		if not o.dead: out.append(o)
	return out
func find_tag(t: String) -> Ent:
	if _index_dirty: _reindex()
	for o: Ent in _by_tag.get(t, []):
		if not o.dead and o.tag == t: return o
	return null
func all_tag(t: String) -> Array[Ent]:
	if _index_dirty: _reindex()
	var out: Array[Ent] = []
	for o: Ent in _by_tag.get(t, []):
		if not o.dead and o.tag == t: out.append(o)
	return out
func kin(e: Variant) -> bool: return e is Ent and e.tag != "" and e.tag != "male" and e.tag != "female"
func big_rex(e: Ent) -> bool: return e.sp == "trex" and not kin(e)

func spawn_male(at: Variant = null, o: Dictionary = {}) -> Ent:
	var pos: Variant = at if at != null else random_tile(func(k: String, _x: float, _y: float) -> bool: return (k == "fern" or k == "forest" or k == "flats") and Vector2(_x, _y).distance_to(nest_pos()) > keep_off("trex"), Vector2(p.x, p.y), 420)
	if pos == null: return null
	var opts := { tag = "male", scale = R(0.82, 1.02), col = pick(MALE) }
	opts.merge(o, true)
	return ent("trex", pos.x, pos.y, opts)
func spawn_female(at: Variant = null, o: Dictionary = {}) -> Ent:
	var pos: Variant = at if at != null else random_tile(func(k: String, x: float, y: float) -> bool: return (k == "fern" or k == "forest" or k == "flats") and reach_map[t_idx(x, y)] != 0 and Vector2(x, y).distance_to(nest_pos()) > keep_off("trex"), Vector2(p.x, p.y), 420)
	if pos == null: return null
	var opts := { tag = "female", scale = R(0.86, 0.98), col = pick(FEM), interest = 0.0, rival = 0.0 }
	opts.merge(o, true)
	var e := ent("trex", pos.x, pos.y, opts)
	old_tracks([e], Vector2(e.x, e.y))
	return e
func populate() -> void:
	var n := nest_pos()
	for sp: String in POP:
		for i in int(POP[sp]):
			spawn_group(sp, Vector2(p.x, p.y), 300.0 if sp == "raptor" or sp == "trike" else 260.0 if sp == "croc" else 60.0 if sp == "mesodma" or sp == "gar" else 140.0)
	var den: Vector2i = w.L.den
	var lair := Vector2(den.x * T, den.y * T)
	if lair.distance_to(n) < keep_off("raptor"):
		var s: Variant = random_tile(func(k: String, _x: float, _y: float) -> bool: return Species.ALL.raptor.biomes.has(k), n, keep_off("raptor"))
		if s != null: lair = s
	for e in spawn_group("raptor", null, 0, lair): e.home = lair
	var r: Vector2i = w.L.range
	var his := Vector2(r.x * T, r.y * T)
	if his.distance_to(n) < keep_off("trex"):
		var s: Variant = random_tile(func(k: String, _x: float, _y: float) -> bool: return k == "fern" or k == "forest" or k == "flats", n, keep_off("trex"))
		if s != null: his = s
	spawn_male(his, { scale = 1.1, milky = true, home = his })
	spawn_male(); spawn_male(); spawn_female(); spawn_female(); spawn_female()
	if F.stage == 0 and not F.get("mother_dead", false):
		var m := ent("trex", n.x + 24, n.y - 12, { tag = "mother", col = "#4e4032", job = "idle", fed_t = time + 25, food = R(62, 100), water = R(55, 90) })
		m.dir = ang_to(m, p)
	if F.stage < 2:
		for i in int(F.sibs): add_sib(i)
	if F.get("home") != null:
		var h: Vector2 = F.home
		if F.get("has_mate", 0): ent("trex", h.x + 30, h.y, { tag = "mate", scale = 0.94, col = FEM[0], food = 70.0 })
		for i in int(F.get("chicks", 0)): add_chick()
func add_sib(i: int) -> Ent:
	var n := nest_pos()
	var tr: String = ["bold", "gentle", "little"][mini(2, i)]
	var sc: float = [0.98, 0.87, 0.78][mini(2, i)]
	var cl: String = ["#5e4632", "#a8926e", "#96865e"][mini(2, i)]
	return ent("trex", n.x + [-3.2, .8, 4.6][i % 3], n.y + [2.8, 4.4, 2.6][i % 3], { tag = "sibling", nature = tr, scale = p_scale() * sc, col = cl, slot = i, food = R(40, 80), water = R(50, 90), job = "idle" })
func add_chick() -> Ent:
	var h: Vector2 = F.home
	var a := rng.randf() * 6.28
	return ent("trex", h.x + cos(a) * 8, h.y + sin(a) * 8, { tag = "chick", scale = R(0.1, 0.12), col = pick(["#86704e", "#7a6448", "#947c58"]), food = R(25, 45), job = "idle" })

# =============== new life ===============
func new_life(seed_value: int, world: WorldGen.World = null) -> void:
	seed = seed_value & WorldGen.MASK
	w = world if world != null else WorldGen.make(seed)
	scene = { path = {} }
	scene = Opening.plan(self)
	w.L.nest = scene.nest
	ents = []
	_index_dirty = true
	next_id = 1
	time = DAY * 0.33
	chron = []
	mode = "play"
	seen = {}
	last_day = 1
	wind = WorldGen.Rng.new(seed ^ 0x51ed).next() * 6.28
	rain_end = 0.0
	trail = []
	trail_t = 0.0
	chap_q = []
	time_scale = 1
	carry = null
	shake = 0.0; roll = 0.0; punch = 0.0; flash = 0.0
	sniff_t = -99.0; noise_t = -99.0; last_meal_t = -99.0
	scents = []
	quiet = 0.0; heat_n = 0.0; heat_t = 0.0; combat_t = -99.0
	foe = null
	later = []
	play_fight = null
	raid_now = null
	raid_t = 0.0
	spots = []
	marks = []
	fish_t = 0.0
	hatch = null
	look_e = null
	print_at = []
	hit_tier = 0
	last_atk_kind = ""
	last_atk_t = 0.0
	_buf_act = ""
	_buf_t = 0.0
	_bite_sweep_t = 0.0
	_bite_sneak = false
	_bite_tired = 1.0
	_busy_targets.clear()
	rng = RandomNumberGenerator.new()
	rng.seed = seed ^ 0x9e3779b9
	calm_for = 32.0
	next_rain = R(90, 260)
	var n := nest_pos()
	reach_map = WorldGen.reachable(w, w.L.nest)
	build_maps()
	p = Player.new()
	p.x = scene.me.x
	p.y = scene.me.y
	p.yaw = scene.yaw
	p.dir = scene.yaw
	F = { stage = 0, chapter = 0, sibs = 2, eggs = 3, bond = 0, goals = {}, claw = 0, home = null }
	_vis_cache = visibility()
	water_spot = find_spot(n.x, n.y, func(X: int, Y: int) -> bool: return land_t(X, Y) and beside_water_t(X, Y), 40)
	populate()
	place_spots()
	log_event("Hatched at the nest, with one sibling." if F.sibs == 1 else "Hatched at the nest, one of %d." % (F.sibs + 1), true)
	chapter()
	seen["nest"] = 1
	ui.new_life()
	ui.reveal(p.x, p.y, 9)
func chapter() -> void:
	F.chapter += 1
	chron.append({ day = day(), ch = F.chapter })
	chap_q.append(F.chapter)

# things worth a closer look, scattered round the nest for a baby to find
const SPOTS := [["bones", "Old bones, bigger than you are. Something was eaten here."], ["ammonite", "A stone coil, smooth and cold. It smells of nothing."], ["skull", "A skull with three horns. It does not move."], ["beetle", "Beetles under rotting wood. They crunch."], ["shoot", "New green shoots, pushing up through ash."], ["feather", "A long feather. It smells of the things that hunt at night."]]
# open ground, with light on it and room to stand
func clearing(X: int, Y: int) -> bool:
	return land_t(X, Y) and room_at(X, Y)
## no trunk close enough to be in the way
func room_at(X: int, Y: int) -> bool:
	var cx := (X + 0.5) * T
	var cy := (Y + 0.5) * T
	var ok := [true]
	trunks(cx, cy, func(x: float, y: float, r: float) -> void:
		if Vector2(cx - x, cy - y).length() < r + 13: ok[0] = false)
	return ok[0]
func place_spots() -> void:
	var n := nest_pos()
	var a0 := rng.randf() * 6.28
	spots = []
	var used: Array[int] = []
	for i in SPOTS.size():
		var a := a0 + float(i) / SPOTS.size() * 6.28
		# Keep the first two landmarks cozy inside the Day 1 Nest Glade for the sibling mini-outing
		var d := (68.0 + i * 24.0 + rng.randf() * 22.0) if i < 2 else (135.0 + (i % 3) * 90.0 + rng.randf() * 40.0)
		var min_dn := 46.0 if i < 2 else 90.0
		var s: Variant = find_spot(n.x + cos(a) * d, n.y + sin(a) * d, func(X: int, Y: int) -> bool:
			var dn := Vector2(X * T - n.x, Y * T - n.y).length()
			return clearing(X, Y) and dn > min_dn and dn < 460, 12)
		if s != null:
			spots.append({ x = s.x, y = s.y, kind = SPOTS[i][0], text = SPOTS[i][1], done = false })
			used.append(i)
	if spots.size() < 4:
		var unused: Array[int] = []
		for i in SPOTS.size():
			if not used.has(i): unused.append(i)
		var idx := 0
		for pass_i in 3:
			if spots.size() >= 4: break
			var min_sep := 55.0 if pass_i == 0 else 28.0 if pass_i == 1 else 0.0
			var max_r := 36 if pass_i == 0 else 50 if pass_i == 1 else 65
			var use_clear := pass_i == 0
			while spots.size() < 4 and idx < unused.size():
				var sp_i := unused[idx]
				var s: Variant = find_spot(n.x, n.y, func(X: int, Y: int) -> bool:
					if use_clear:
						if not clearing(X, Y): return false
					else:
						if not land_t(X, Y): return false
					var px := X * T + 8.0
					var py := Y * T + 8.0
					if Vector2(px - n.x, py - n.y).length() < 32.0: return false
					for ex in spots:
						if Vector2(px - ex.x, py - ex.y).length() < min_sep: return false
					return true, max_r, 2)
				if s == null: break
				spots.append({ x = s.x, y = s.y, kind = SPOTS[sp_i][0], text = SPOTS[sp_i][1], done = false })
				idx += 1
		while spots.size() < 4 and idx < unused.size():
			var sp_i := unused[idx]
			idx += 1
			var s: Variant = find_spot(n.x, n.y, land_t, 70, 1)
			var pos: Vector2 = s if s != null else n
			spots.append({ x = pos.x, y = pos.y, kind = SPOTS[sp_i][0], text = SPOTS[sp_i][1], done = false })

# =============== goals: the only way to grow ===============
func goals_now() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for g: Dictionary in Rules.GOALS[stage()]:
		var n: int = F.goals.get(g.id, 0)
		out.append({ id = g.id, label = Rules.goal_label(g.id, F), n = mini(g.need, n), need = g.need, done = n >= g.need })
	return out
func goal_add(id: String, n: int = 1) -> void:
	var g: Variant = null
	for q: Dictionary in Rules.GOALS[stage()]:
		if q.id == id: g = q
	if g == null: return
	var was: int = F.goals.get(id, 0)
	var now_n := mini(int(g.need), was + n)
	F.goals[id] = now_n
	# Act I (Baby) is narrative-paced: quiet lived experiences shape habits & family bond instead of chore popups or rushing childhood
	if stage() == 0:
		if id == "explore": Story.record_habit(self, "boldness", 0.35 * n)
		elif id == "play": Story.record_habit(self, "family_bond", 0.55 * n)
		elif id == "night": Story.record_habit(self, "family_bond", 0.7 * n)
		return
	if was >= g.need: return
	var label := Rules.goal_label(id, F)
	var done := now_n >= int(g.need)
	ui.goal_progress(id, label, now_n, int(g.need), done)
	if not done:
		toast("%s: %d of %d" % [label, now_n, g.need])
		return
	p.grow_to = minf(Rules.STAGE[stage()].to, p.grow_to + Rules.share_of(stage()))
	ui.play("goal", 0.0, 0.55)
	ui.play("grow", 0, 1)
	p.hp = minf(100, p.hp + 25)
	toast(label + ": done. You have grown.")
func goal_check() -> void:
	if stage() == 0:
		if not F.get("act1_done", false): return
		if time - combat_t < 8 or play_fight != null or carry != null: return
		next_stage()
		return
	for g in goals_now():
		if not g.done: return
	if time - combat_t < 8 or play_fight != null or carry != null or p.growth < Rules.STAGE[stage()].to - 0.3: return
	if stage() < 3:
		next_stage()
		return
	if not F.get("full", 0):
		F.full = 1
		log_event("Raised a family on land of your own.", true)
		mode = "end"
		ui.end("full")
func next_stage() -> void:
	F.stage += 1
	p.growth = maxf(p.grow_to, Rules.STAGE[F.stage].from)
	p.grow_to = p.growth
	p.winded = false
	chapter()
	log_event("Became %s on day %d." % [["a baby", "a juvenile", "a subadult", "an adult"][F.stage], day()], true)
	var m := find_tag("mother")
	var sibs := all_tag("sibling")
	if F.stage == 1:
		F.eggs = 0
		sib_roam_t = time + 170
		if m:
			m.state = "leave"; m.slow = true; m.job = "idle"; m.target = null; m.head_t = time + 4
			say("mother", m, 1)
			later.append([6.0, func() -> void: toast("Your mother is walking away. She does not look back.")])
			log_event("Your mother left on day %d." % day(), true)
		later.append([22.0, func() -> void: toast("To hunt, crouch (%s) and come from behind. Strike before it sees you." % ui.key_name("crouch"))])
		later.append([12.0, func() -> void: toast("Only a sibling nearby can answer a call for help now." if F.sibs else "Nobody is left to call.")])
	if F.stage == 2:
		for s in sibs:
			s.state = "leave"; s.job = "idle"; s.slow = true; s.target = null
		F.sibs = 0
		if sibs.size(): log_event("Your siblings went their own ways.", true)
		while all_tag("female").size() < 3:
			if spawn_female() == null: break
		later.append([5.0, func() -> void: toast("You have learned a tail swipe (%s), a threat (%s) and a mating call (%s)." % [ui.key_name("tail"), ui.key_name("call"), ui.key_name("food")])])
		later.append([12.0, func() -> void: toast("Sniff (%s) to find females. Their scent is pink." % ui.key_name("sniff"))])
	if F.stage == 3:
		if F.get("home") == null: F.home = Vector2(p.x, p.y)
		F.has_mate = 1 if find_tag("mate") else 0
		F.clutch = 0
		F.chicks = 3
		for i in 3: add_chick()
		place_marks()
		log_event("Your eggs hatched. Three young.", true)
		later.append([5.0, func() -> void: toast("Your eggs have hatched. Three young, and all of them are hungry.")])
		raid_t = time + 70
	ui.built()
func place_marks() -> void:
	var h: Vector2 = F.home if F.get("home") != null else Vector2(p.x, p.y)
	marks = []
	for i in 4:
		var a := i / 4.0 * 6.28 + 0.4
		var s: Variant = find_spot(h.x + cos(a) * 300, h.y + sin(a) * 300, clearing, 24)
		if s != null: marks.append({ x = s.x, y = s.y, done = false })
	while marks.size() < 4: marks.append({ x = h.x + 60, y = h.y + 60, done = false })

# =============== your body ===============
func add_cond(k: String) -> void:
	var C: Dictionary = Rules.COND.get(k, {})
	if not C.has("secs"): return
	var fresh := not p.cond.has(k)
	p.cond[k] = C.secs
	if fresh: toast(C.name + ". " + C.tip)
	if fresh and k == "broken":
		ui.play("snap", 0, 1)
		log_event("Broke a bone on day %d." % day(), true)
func end_cond(k: String) -> void:
	p.cond.erase(k)
	toast({ bleeding = "The bleeding has stopped.", broken = "The bone has healed.", infection = "The infection has passed.", poison = "Your stomach has settled." }.get(k, ""))
	if k == "bleeding" and chance(0.45 if in_water(p.x, p.y) or biome_at(p.x, p.y).k == "mud" else 0.14): add_cond("infection")
func hurt(n: float, cause: String, from: Variant = null) -> void:
	p.hp -= n
	p.cause = cause
	last_hurt = time
	if p.asleep: wake()
	if n > 1.5:
		p.busy = null; p.eating = null; p.drinking = false
		flash = minf(1, 0.4 + n / 35.0)
		shake = maxf(shake, minf(1, n / 25.0))
		ui.play("hurt", 0, minf(1, n / 15.0))
		if from != null: ui.hit_dir(from)
func wake() -> void:
	if not p.asleep: return
	p.asleep = false
	time_scale = 1
## Trees, fallen logs, thick-stemmed plants, and rocks are solid. The view plants from the same place, so what you see is what you bump into.
func trunks(x: float, y: float, fn: Callable) -> void:
	var X := floori(x / T)
	var Y := floori(y / T)
	var hm: Variant = F.get("home")
	for ty in range(Y - 1, Y + 2):
		for tx in range(X - 1, X + 2):
			if tx < 0 or ty < 0 or tx >= W or ty >= H or scene.path.has(Vector2i(tx, ty)): continue
			var b := w.t[ty * W + tx]
			Flora.solid(b, tx, ty, seed, func(sx: float, sy: float, r: float) -> void:
				if hm != null and Vector2(sx - hm.x, sy - hm.y).length() < 11.0 and Flora.tree_at(b, tx, ty, seed).is_empty(): return
				fn.call(sx, sy, r))
func _push_circle(cx: float, cy: float, min_d: float) -> void:
	var dx := p.x - cx
	var dy := p.y - cy
	var d2 := dx * dx + dy * dy
	if d2 >= min_d * min_d: return
	var d := sqrt(d2)
	var nx := (dx / d) if d > 0.01 else cos(p.yaw + PI)
	var ny := (dy / d) if d > 0.01 else sin(p.yaw + PI)
	var X := cx + nx * min_d
	var Y := cy + ny * min_d
	if biome_at(X, Y).walk:
		p.x = X
		p.y = Y
func bump() -> void:
	var pr := maxf(0.85, p_size() * 0.11)
	var st := stage()
	for _pass in 2:
		trunks(p.x, p.y, func(x: float, y: float, r: float) -> void:
			_push_circle(x, y, r + pr))
		# Solid props: Stage 3 territory stumps and Stage 0 solid landmarks (bones, skull, rotting log)
		if st == 3:
			for m in marks:
				_push_circle(float(m.x), float(m.y), 3.3 + pr)
		if st == 0:
			for s in spots:
				var k: String = String(s.kind)
				var sr := 3.0 if k == "bones" else (2.5 if k == "skull" else 0.0)
				if sr > 0.0: _push_circle(float(s.x), float(s.y), sr + pr)
		# Solid live land animals and carcasses (capsule along spine so body shape is accurate)
		for e in ents:
			if e.dead or e.hidden: continue
			if carry != null and carry.by == e: continue
			if e.swimmer and e.sp != "croc": continue
			var dx := p.x - e.x
			var dy := p.y - e.y
			var sz := size_of(e)
			var bound := sz * 0.55 + pr + 2.0
			if dx * dx + dy * dy > bound * bound: continue
			if e.sp == "carcass":
				_push_circle(e.x, e.y, clampf(sz * 0.34, 1.0, 4.8) + pr)
				continue
			var fwd := Vector2(cos(e.dir), sin(e.dir))
			var hl := sz * (0.16 if sz > 5.0 else 0.09)
			var proj := clampf(dx * fwd.x + dy * fwd.y, -hl, hl)
			var cx := e.x + fwd.x * proj
			var cy := e.y + fwd.y * proj
			var er := maxf(0.85, sz * (0.10 if e.sp == "trex" else 0.13))
			_push_circle(cx, cy, er + pr)
func _bump_ent(e: Ent) -> void:
	if e.swimmer or e.raid: return
	var er := maxf(0.75, size_of(e) * 0.09)
	trunks(e.x, e.y, func(sx: float, sy: float, r: float) -> void:
		var dx := e.x - sx
		var dy := e.y - sy
		var need := r + er
		var d2 := dx * dx + dy * dy
		if d2 < need * need:
			var d := maxf(0.01, sqrt(d2))
			var nx := sx + dx / d * need
			var ny := sy + dy / d * need
			if can_walk(e, nx, ny):
				e.x = nx
				e.y = ny)
## Small animals go round the eggs in the nest, not through them.
func round_eggs(o: Variant, half: float) -> void:
	if not F.get("eggs", 0) or stage() != 0: return
	for i in mini(3, int(F.eggs)):
		var q: Vector2 = scene.eggs[i]
		var d := Vector2(o.x, o.y) - q
		var gap := .17 / View.M + half
		if d.length() < gap:
			d = (d if d.length() > .01 else Vector2.DOWN).normalized() * gap
			o.x = q.x + d.x; o.y = q.y + d.y
## Keep a sibling from clipping directly into the camera eye without sliding it backwards while it walks.
func keep_clear(e: Ent, dt: float) -> void:
	if stage() != 0 or play_fight != null or carry != null or e.moving: return
	var fwd := Vector2(cos(e.dir), sin(e.dir))
	var to_me := Vector2(p.x - e.x, p.y - e.y)
	var on := fwd * clampf(to_me.dot(fwd), -size_of(e) * .45, size_of(e) * .42)
	var off := to_me - on
	var gap := size_of(e) * .20
	if off.length() >= gap: return
	var way := -off.normalized() if off.length() > .05 else (-fwd if to_me.dot(fwd) >= 0 else fwd)
	var k := minf(gap - off.length(), 8.0 * dt)
	if can_walk(e, e.x + way.x * k, e.y + way.y * k):
		e.x += way.x * k; e.y += way.y * k
## Nobody stands where you are looking from: for the title, where nothing moves and the view turns all the way round.
func stand_clear() -> void:
	for e in ents:
		var room := size_of(e) * .5 + 7.0
		var d := Vector2(e.x - p.x, e.y - p.y)
		if e.dead or d.length() >= room: continue
		var way := d.normalized() if d.length() > .1 else Vector2.RIGHT.rotated(e.id * 2.4)
		e.x = p.x + way.x * room
		e.y = p.y + way.y * room
		e.dir = way.orthogonal().angle()   # side on
		if e.tag == "sibling": round_eggs(e, 1.4)
func speed_mul() -> float: return Rules.STAGE[stage()].run
var input_f := 0.0
var input_s := 0.0
var input_run := false
func _step(vx: float, vy: float) -> void:
	if _can_enter(p.x + vx, p.y): p.x += vx
	if _can_enter(p.x, p.y + vy): p.y += vy
func update_player(dt: float) -> void:
	if p.dead and p.hp > 0.0 and mode == "play": p.dead = false
	var st := stage()
	var bio := biome_at(p.x, p.y)
	if p.growth < p.grow_to: p.growth = minf(p.grow_to, p.growth + dt * 1.6)
	if carry != null:
		var m: Ent = carry.by
		if m.dead or m.state == "leave" or time - float(carry.get("t", time)) > 26.0 or m.stuck > 3.5:
			drop_player()
		else:
			var off_d: float = Species.ALL.trex.sz * m.scale * 0.42
			p.x = m.x + cos(m.dir) * off_d
			p.y = m.y + sin(m.dir) * off_d
			p.crouch = false; p.eating = null; p.drinking = false
	var dyaw := wrap_angle(p.yaw - p.prev_yaw)
	p.prev_yaw = p.yaw
	var ddir := wrap_angle(p.dir - p.prev_dir)
	p.prev_dir = p.dir
	var turn_delta := ddir if (p.third_person and absf(ddir) > absf(dyaw)) else dyaw
	var inst_turn := (absf(turn_delta) / maxf(0.01, dt)) if absf(turn_delta) < 1.8 else 0.0
	p.turn_rate = lerpf(p.turn_rate, inst_turn, minf(1.0, dt * 10.0))
	if p.tumble_cd > 0.0: p.tumble_cd = maxf(0.0, p.tumble_cd - dt)
	if p.nuzzle_t > 0.0: p.nuzzle_t = maxf(0.0, p.nuzzle_t - dt)
	if p.asleep:
		p.sleep_t += dt
		p.moving = false
		p.sprint = false
		p.swimming = false
		p.submerged = false
		p.drowning = false
		p.vx = 0.0; p.vy = 0.0
		p.mvx = 0.0; p.mvy = 0.0
		if p.sleep_t >= 1.55:
			_finish_sleep_to_morning()
		return
	var f := input_f
	var s := input_s
	if carry != null or p.busy != null or p.sniffing > time or p.tumble_t > 0.0:
		f = 0; s = 0
	var len := Vector2(f, s).length()
	p.moving = len > 0.1
	var sprinting := p.moving and input_run and not p.winded and not p.crouch and not has("broken") and not p.meat and p.tumble_t <= 0.0 and not p.swimming
	p.sprint = sprinting
	var fx := cos(p.yaw)
	var fy := sin(p.yaw)
	var steady := clampf((p.growth - 2.0) / 18.0, 0.0, 1.0) if st == 0 else 1.0
	var base := (1.4 + p.growth * 0.012) * 4.0 * (lerpf(0.46, 0.78, steady) if st == 0 else 1.0)
	var tvx := 0.0
	var tvy := 0.0
	if p.moving:
		p.eating = null
		p.drinking = false
		var weak := 0.65 + 0.35 * p.hp / 40.0 if p.hp < 40 else 1.0
		var swim_mul := 0.36 if p.swimming else maxf(0.4, float(bio.speed))
		var sp := base * swim_mul * (0.6 if p.crouch and not p.swimming else 1.0) * (speed_mul() if sprinting else 1.0) * (0.5 if has("broken") else 1.0) * (0.8 if p.winded else 1.0) * (0.8 if p.meat else 1.0) * (0.9 if st == 3 else 1.0) * weak * minf(1, len)
		p.spd = sp / maxf(0.2, len)
		tvx = (fx * f - fy * s) / len * sp
		tvy = (fy * f + fx * s) / len * sp
		p.vx = fx * f - fy * s
		p.vy = fy * f + fx * s
		if p.third_person:
			var move_ang := atan2(p.vy, p.vx)
			var turn_k := 3.6 if p.swimming else (9.5 if st == 0 else 7.5)
			p.dir += wrap_angle(move_ang - p.dir) * minf(1.0, dt * turn_k)
		else:
			p.dir = p.yaw
	else:
		p.vx = 0; p.vy = 0
		if not p.third_person:
			p.dir = p.yaw
	if p.tumble_t > 0.0:
		p.tumble_t = maxf(0.0, p.tumble_t - dt)
		var drag := maxf(0.0, 1.0 - dt * 4.5)
		p.mvx *= drag
		p.mvy *= drag
		_step(p.mvx * dt, p.mvy * dt)
	else:
		var accel := 2.8 if p.swimming else ((lerpf(5.5, 9.5, steady) if st == 0 else 14.0) if p.moving else (lerpf(6.8, 10.5, steady) if st == 0 else 16.0))
		var ak := 1.0 - exp(-dt * accel)
		p.mvx = lerpf(p.mvx, tvx, ak)
		p.mvy = lerpf(p.mvy, tvy, ak)
		var cur_spd := Vector2(p.mvx, p.mvy).length()
		if cur_spd > 0.08:
			_step(p.mvx * dt, p.mvy * dt)
		if p.moving:
			p.bob += dt * (10.5 if sprinting else 6.2)
			p.step_t -= dt * (1.75 if sprinting else 1.0)
			if p.step_t <= 0:
				p.step_t = 0.42
				var rain_k := 0.72 if raining() else 1.0
				ui.play("stepMid" if st == 3 else "stepMe", 0, (0.5 + st * 0.25) * rain_k)
				if bio.cover >= 0.5 and not p.crouch: ui.play("rustle", 0, 0.15 * rain_k)
				if bio.k == "shallow": ui.ripple(p.x, p.y, 0.6 + p_scale() * 2)
			var ti := t_idx(p.x, p.y)
			if ti != last_tile:
				last_tile = ti
				ui.reveal(p.x, p.y, 4 if night else 7)
		# Clumsy baby tumble: turning sharply while sprinting during early baby days
		if st == 0 and sprinting and p.growth < 15.0 and p.tumble_cd <= 0.0 and p.turn_rate > 3.0 and cur_spd > base * 1.45 and not in_fight() and not in_water(p.x, p.y) and carry == null and p.busy == null:
			p.tumble_t = 0.85
			p.tumble_cd = 6.5
			p.tumble_dir = 1.0 if turn_delta >= 0.0 else -1.0
			ui.play("rustle", 0, 0.75)
			ui.play("chirp", 0, 0.65)
			ui.burst(p.x, p.y, 0.08, { n = 10, color = "#6e5c40", spread = 0.9, up = 0.75, size = 0.035 })
			ui.rumble(0.18, 0.42, 120)
			if not F.get("told_tumble", false):
				F.told_tumble = true
				toast("Your legs tangle beneath you — still finding your footing.")
	if p.lunge > 0:
		var k := minf(p.lunge, dt)
		var v := p_size() * 2.2 * k
		p.lunge -= dt
		var la := p.dir if p.third_person else p.yaw
		_step(cos(la) * v, sin(la) * v)
	if _bite_sweep_t > 0.0:
		_bite_sweep_t -= dt
		if p.lunge <= 0.0 or carry != null or mode != "play":
			_bite_sweep_t = 0.0
		elif _try_bite_hit(_bite_sneak, _bite_tired):
			_bite_sweep_t = 0.0
	if p.push != null:
		var k := minf(p.push.t, dt)
		p.push.t -= dt
		_step(p.push.x * k, p.push.y * k)
		if p.push.t <= 0: p.push = null
	if carry == null:
		bump()
		round_eggs(p, .6)
	# Swimming, energy drain & drowning:
	# Slow, clumsy swimming in water deep enough for your size, draining energy faster than sprinting (no sudden drowning while energy remains).
	# Babies drown when energy runs out in deep-enough water; once grown (Stage 1+), you only drown if literally under the water after energy runs out.
	var wd := water_depth_at(p.x, p.y)
	var stand_eye := Species.ALL.trex.sz * p_scale() * WorldGen.M * 0.30
	var baby_deep := st == 0 and in_water(p.x, p.y) and wd > stand_eye * 0.85
	var grown_swim: bool = st >= 1 and in_water(p.x, p.y) and (String(bio.k) == "deep" or wd > stand_eye * (0.58 if p.crouch else 1.02))
	var grown_under := st >= 1 and in_water(p.x, p.y) and wd > stand_eye * (0.58 if p.crouch else 1.02)
	p.swimming = (baby_deep or grown_swim) and carry == null
	if p.swimming:
		# Faster energy depletion than sprinting (sprint is 13/s): ~22/s paddling, ~15/s treading water
		var swim_drain := 22.0 if p.moving else 15.0
		p.sta = clampf(p.sta - swim_drain * dt, 0.0, 100.0)
		if p.sta <= 0.5 and not p.winded:
			p.winded = true
			ui.play("pant", 0, 1)
		if p.moving and chance(dt * 3.2):
			ui.ripple(p.x, p.y, 0.9 + p_scale() * 1.6)
		var can_drown := baby_deep or grown_under
		if p.sta <= 0.5 and can_drown:
			p.drowning = true
			p.submerged = true
			hurt(15.0 * dt, "drowned")
			p.drown_fx_t -= dt
			if p.drown_fx_t <= 0.0:
				p.drown_fx_t = 0.65
				ui.play("splash", 0, 0.65)
				ui.ripple(p.x, p.y, 1.4)
				ui.burst(p.x, p.y, 0.05, { n = 6, color = "#cfe4e6", spread = 0.7, up = 0.9, size = 0.035 })
				ui.rumble(0.25, 0.55, 160)
		else:
			p.drowning = false
			p.submerged = grown_under
	else:
		p.drowning = false
		p.submerged = false
		# breath. Run or fight it down to nothing and you are exhausted until it is half back
		var regen := (8.0 if p.moving else 13.0) * (0.5 if p.food < 15 else 1.0) * (0.6 if has("infection") or has("poison") else 1.0)
		p.sta = clampf(p.sta + (-13.0 if sprinting else regen) * dt, 0, 100)
		if p.sta <= 0.5 and not p.winded:
			p.winded = true
			ui.play("pant", 0, 1)
		elif p.winded and p.sta > 50: p.winded = false
	var slow := 0.35 if p.asleep else 1.0
	var S: Dictionary = Rules.STAGE[st]
	p.food = clampf(p.food - (HUNGER * S.hunger * (1.6 if sprinting else 1.0) * slow + (0.45 if has("poison") else 0.0)) * dt, 0, 100)
	p.water = clampf(p.water - THIRST * (0.7 if st == 3 else 1.0) * (1.4 if sprinting else 1.0) * slow * (0.4 if raining() else 1.0) * dt, 0, 100)
	if has("starving"): hurt((0.7 if p.food <= 0 else 0.25) * dt, "starved")
	if has("dehydrated"): hurt((1.0 if p.water <= 0 else 0.35) * dt, "died of thirst")
	p.resting = (p.crouch or p.asleep) and not p.moving and p.eating == null and not p.drinking and carry == null
	for k: String in p.cond.keys():
		var fed := p.food > 15 and p.water > 15
		p.cond[k] -= dt * (float(Rules.COND[k].rest) if p.resting else 1.0) * (1.0 if fed else 0.0 if k == "infection" else 0.4)
		if p.cond[k] <= 0: end_cond(k)
	if has("bleeding"):
		hurt(0.32 * dt, "bled to death")
		p.drip_t -= dt
		if p.drip_t <= 0:
			p.drip_t = 1
			ui.burst(p.x, p.y, 0.1, { n = 3, color = "#7a1c14", spread = 0.4, up = 0.2, size = 0.04 })
	if has("infection"): hurt(0.11 * dt, "died of an infected wound")
	if has("poison"):
		hurt(0.09 * dt, "died of bad meat")
		p.sick_t -= dt
		if p.sick_t <= 0:
			p.sick_t = R(11, 18)
			p.food = maxf(0, p.food - 5)
			p.sta *= 0.6
			ui.vomit()
	if p.food > 20 and p.water > 20 and not has("infection") and not has("poison"):
		var heal := (0.25 if has("bleeding") else 0.85) if p.resting and time - combat_t > 5 else 0.04
		p.hp = minf(100, p.hp + heal * dt)
	p.hidden = p.crouch and bio.cover >= 0.5
	if not F.get("told_rest", 0) and p.hp < 65 and time - combat_t > 6:
		F.told_rest = 1
		toast("Crouch (%s) in deep cover and keep still to heal." % ui.key_name("crouch"))
	if p.eating != null: eat(p.eating, dt)
	if p.drinking:
		if not at_water_edge(p.x, p.y) or p.water >= 99.5: p.drinking = false
		else: p.water = minf(100, p.water + 20 * dt)
	if p.busy != null:
		var b: Dictionary = p.busy
		b.t += dt
		if b.tick.is_valid(): b.tick.call(dt)
		if p.busy != null and b.t >= b.dur:
			p.busy = null
			b.done.call()
	trail_t -= dt
	if trail_t <= 0:
		trail_t = 2
		trail.append(Vector2(p.x, p.y))
		if trail.size() > 40: trail.pop_front()
	if _buf_act != "":
		if time > _buf_t or mode != "play" or carry != null or p.busy != null:
			_buf_act = ""
		elif _buf_act == "dodge":
			if time - p.dodge_t >= 0.55:
				_buf_act = ""
				dodge()
		elif time >= p.atk_t:
			var act := _buf_act
			_buf_act = ""
			attack(act)
func reach(e: Ent) -> float:
	var body: float = 4 + sqrt(e.max_meat) * 0.35 if e.sp == "carcass" else e.S.sz * e.scale * 0.55
	return 8 + body + p_size() * 0.4
func rotten(c: Ent) -> bool: return time - c.born > 210
func eat(c: Ent, dt: float) -> void:
	if c.dead or dist(c, p) > reach(c) + 6 or p.food >= 99.5:
		p.eating = null
		return
	var amt := minf(minf((8 + 8 * p_scale()) * dt, c.meat), 100 - p.food)
	c.meat -= amt
	p.food += amt
	last_meal_t = time
	if c.meat <= 0: c.dead = true
	p.chew_t -= dt
	if p.chew_t <= 0:
		p.chew_t = 0.55
		ui.play("bite", 0, 0.3)
		punch = 0.25
		ui.burst(c.x, c.y, 0.2, { n = 4, color = "#7a1c14", spread = 0.6, up = 0.8, size = 0.04 })
	if rotten(c):
		F.rot_eaten = F.get("rot_eaten", 0.0) + amt
		if F.rot_eaten > 12:
			F.rot_eaten = 0.0
			if chance(0.7):
				add_cond("poison")
				p.eating = null
	# blood on the wind: something else may come for it
	if not raining() and c.meat > 12 and time > thief_t and not mom_near() and chance(dt * 0.035):
		thief_t = time + 80
		scavenger(c.x, c.y, "Something has smelled your meal.")

# =============== being noticed ===============
func nightish() -> bool: return tod() == "night"
func visibility() -> float:
	var b := biome_at(p.x, p.y)
	return (1 - b.cover * (1.0 if p.crouch else 0.35)) * Rules.STAGE[stage()].seen * (1.3 if p.sprint else 1.0 if p.moving else 0.8) * (0.75 if raining() else 1.0) * (0.75 if night else 1.0)
func scent_mul() -> float:
	if raining(): return 0.0
	return 1 + (1.3 if has("bleeding") else 0.0) + (0.5 if time - last_meal_t < 25 else 0.0) + (0.5 if has("infection") else 0.0)
## can e smell you? Only if you are upwind of it, and never in the rain
func smells(e: Ent, d: float) -> bool:
	var k := scent_mul()
	if not k: return false
	if has("bleeding") and d < 100: return true
	if d > e.S.sense * 1.9 * k: return false
	return ((e.x - p.x) * cos(wind) + (e.y - p.y) * sin(wind)) / maxf(1, d) > 0.6

# =============== movement ===============
const SLIDE_ANGS: Array[float] = [0.7854, -0.7854, 1.5708, -1.5708]
func _nearest_water(x: float, y: float) -> Variant:
	return find_spot(x, y, func(X: int, Y: int) -> bool: return swim_map[Y * W + X] == 1, 14, 1)
func move_to(e: Ent, tx: float, ty: float, speed: float, dt: float) -> bool:
	if e.swimmer and not can_walk(e, e.x, e.y):
		var ws: Variant = _nearest_water(e.x, e.y)
		if ws != null:
			var wdx: float = ws.x - e.x
			var wdy: float = ws.y - e.y
			var wd := Vector2(wdx, wdy).length()
			if wd > 0.5:
				var ws_step := speed * 0.75 * dt
				var wnx := e.x + wdx / wd * ws_step
				var wny := e.y + wdy / wd * ws_step
				var wi := t_idx(wnx, wny)
				if swim_map[wi] == 1 or walk_map[wi] == 1:
					e.x = wnx
					e.y = wny
					e.moving = true
					e.stuck = 0.0
					e.dir += wrap_angle(atan2(wdy, wdx) - e.dir) * minf(1, dt * 5)
					return false
	var dx := tx - e.x
	var dy := ty - e.y
	var d := Vector2(dx, dy).length()
	if d < maxf(2, speed * dt):
		e.moving = false
		return true
	var b := biome_at(e.x, e.y)
	var big := 0.68 if size_of(e) > 28 and b.k == "forest" else 1.0   # trees slow the big ones: somewhere to run to
	var hurt_k := e.hp / e.max_hp
	var tired := clampf(1.12 - e.legs * 0.055, 0.58, 1) if e.state == "flee" and not swims(e) else 1.0   # runners tire, and the wounded limp
	var s := speed * (1.0 if swims(e) else maxf(0.4, b.speed if b.speed else 0.5)) * big * (0.55 if hurt_k < 0.35 else 0.74 if hurt_k < 0.75 else 1.0) * tired * dt
	var ang := atan2(dy, dx)
	var move_ang := ang
	var nx := e.x + dx / d * s
	var ny := e.y + dy / d * s
	var moved := false
	if can_walk(e, nx, e.y):
		e.x = nx
		moved = true
	if can_walk(e, e.x, ny):
		e.y = ny
		moved = true
	if not moved:
		var side := 1.0 if (e.id & 1) == 0 else -1.0
		for base_off in SLIDE_ANGS:
			var ta := ang + base_off * side
			var tx2 := e.x + cos(ta) * s
			var ty2 := e.y + sin(ta) * s
			if can_walk(e, tx2, ty2):
				e.x = tx2
				e.y = ty2
				move_ang = ta
				moved = true
				break
	e.moving = moved
	if moved and not e.swimmer and dist(e, p) < 420.0: _bump_ent(e)
	e.stuck = 0.0 if moved else e.stuck + dt
	if not moved:
		e.wait = 0
		e.tx = e.x + (rng.randf() - 0.5) * 200
		e.ty = e.y + (rng.randf() - 0.5) * 200
	e.dir += wrap_angle(move_ang - e.dir) * minf(1, dt * 4)
	return false
func face(e: Ent, t: Variant, dt: float, k: float = 4.0) -> void:
	e.moving = false
	e.dir += wrap_angle(ang_to(e, t) - e.dir) * minf(1, dt * k)
func pick_wander(e: Ent, r: float, home: Variant = null) -> void:
	var S: Dictionary = e.S
	for k in 8:
		var x: float = (home.x if home != null else e.x) + (rng.randf() - 0.5) * r * 2
		var y: float = (home.y if home != null else e.y) + (rng.randf() - 0.5) * r * 2
		if keep_off(e.sp) > 0 and not kin(e):   # not toward the nest, once they are near it
			var n := nest_pos()
			var there := Vector2(x, y).distance_to(n)
			if there < keep_off(e.sp) and there < Vector2(e.x, e.y).distance_to(n) + 20: continue
		if can_walk(e, x, y) and (S.biomes.is_empty() or S.biomes.has(biome_at(x, y).k) or k > 5):
			e.tx = x
			e.ty = y
			return
func flee(e: Ent, from: Variant, secs: float, alone: bool = false) -> void:
	var list: Array[Ent] = []
	if alone: list.append(e)
	else: list = group_of(e)
	for o in list:
		o.state = "flee"; o.target = null; o.mv = null; o.fuse = 0; o.mood = 0; o.flee_t = time + secs
		var far := minf(420, o.S.sz * 25 + 60)
		var a := ang_to(from, o) + (rng.randf() - 0.5) * 0.7
		o.tx = o.x + cos(a) * far
		o.ty = o.y + sin(a) * far
func soothe(e: Ent, secs: float) -> void:
	for o in group_of(e):
		o.calm = time + secs; o.fuse = 0; o.mood = 0

# =============== fighting: the same rules for you and for everything else ===============
# A fighter's target is an Ent or the Player (p). Both answer .x .y .dead .hidden .state.
func contact(e: Variant, t: Variant) -> float:
	return size_of(e) * 0.42 + (p_size() * 0.4 if t == p else size_of(t) * 0.28) + 2
func aggro(e: Ent, t: Object, secs: float = 35.0) -> void:
	if e.dead or (t == p and (kin(e) or (F.stage >= 2 and e.tag == "mate"))): return
	if e.state != "fight":
		e.next_mv = time + R(0.15, 0.7)
		e.post = Vector2(e.x, e.y)
		e.mv = null
		say("growl" if size_of(e) > 14 else "click", e, 1)
	e.state = "fight"; e.target = t; e.fight_end = time + secs; e.mood = 2; e.lost = 0; e.stalking = false
	if t == p:
		quiet = 0
		if p.asleep: wake()
func pack(e: Ent, t: Object, secs: float) -> void:
	for o in group_of(e): aggro(o, t, secs)
func end_fight(e: Ent, calm: float = 30.0) -> void:
	e.state = e.after if e.after != "" else "wander"
	e.after = ""; e.target = null; e.mv = null; e.mood = 0; e.fuse = 0; e.calm = time + calm; e.wait = 1; e.tx = e.x; e.ty = e.y
	if e.job == "defend": e.job = "return" if e.carrying else "come" if e.tag == "mother" and F.stage == 0 else "idle"   # she goes on home with the food, or comes over to you
func fight(e: Ent, dt: float) -> void:
	var t: Object = e.target
	var S: Dictionary = e.S
	var Bd: Dictionary = Rules.BODY[e.sp]
	var mine := t == p
	e.running = false
	if t == null or t.dead or t.hidden or (t.state == "leave" and dist(e, t) > 60) or (mine and carry != null):
		end_fight(e, 12)
		return
	if e.mv != null:
		do_move(e, t, dt)
		return
	var d := dist(e, t)
	var touch := contact(e, t)
	var brave: float = 0.08 if e.tag == "mother" or e.tag == "mate" else float(Bd.brave)
	if e.hp < e.max_hp * brave:
		flee(e, t, 9, true)
		e.calm = time + 80
		if t == p: e.beaten = true
		if e.raid: e.state = "leave"
		if e.sp == "raptor" and chance(0.5):
			flee(e, t, 9)
			soothe(e, 70)
		return
	if t.state == "flee" and d > 75 and not mine:
		end_fight(e, 5)
		return
	var far: float = Vector2(e.x - e.post.x, e.y - e.post.y).length() if e.post != null else 0.0
	var hunter: bool = S.diet == "meat"
	if time > e.fight_end or d > (EARSHOT + 200 if e.tag == "mother" else 420.0 if hunter else 300.0) or far > (900 if hunter else 360) or e.stuck > 2:
		end_fight(e, 30 if hunter else 12)
		return
	if e.sp == "croc" and mine and not near_water(t.x, t.y, 1):
		end_fight(e, 25)
		return
	# hide from a hunter that cannot smell you and it loses you
	if mine and p.hidden and d > 38 and not smells(e, d):
		e.lost += dt
		if e.lost > 2.2:
			for o in group_of(e):
				if o.state == "fight":
					end_fight(o, 22)
					o.state = "search"; o.search_t = time + 13; o.seek = Vector2(t.x, t.y)
			return
	elif mine: e.lost = maxf(0, e.lost - dt)
	var off := wrap_angle(ang_to(e, t) - e.dir)
	var busy := int(_busy_targets.get(e.target, 0))
	var cap: int = [1, 2, 2, 3][F.stage] if mine else 3
	if time >= e.next_mv and busy < cap:
		var gap := d - touch
		var can: Array = []
		for m: Dictionary in Rules.MOVES[e.sp]:
			if gap <= float(m.max) + 2 and gap >= float(m.get("min", -99.0)) and (m.side == "any" or (m.side == "rear") == (absf(off) > 1.9)):
				can.append([m, m.w])
		var mv: Variant = weighted(can)
		if mv != null:
			e.mv = { m = mv, t = 0.0, ph = 0, x = e.x, y = e.y, hit = false, a = 0.0, d = 0.0 }
			_busy_targets[e.target] = busy + 1
			e.moving = false
			if mine:
				combat_t = time
				if absf(rel_angle(e)) > 0.7 or d > 60: ui.tell(e)
			say("snort" if mv.k == "charge" else "growl" if size_of(e) > 14 else "click", e, 0.9)
			return
	if S.social == "pack" and (busy >= cap or time < e.next_mv):   # packs circle just out of reach, looking for an opening
		var r := touch + 16 + (e.id % 3) * 5
		var a := ang_to(t, e) + (0.5 if e.id % 2 else -0.5)
		e.running = d > r + 20
		move_to(e, t.x + cos(a) * r, t.y + sin(a) * r, S.run * (0.92 if d > r + 20 else 0.5), dt)
		if not e.running: e.dir += wrap_angle(ang_to(e, t) - e.dir) * minf(1, dt * 9)
		return
	if d > touch * 0.95:
		e.running = true
		move_to(e, t.x, t.y, S.run * (0.95 if e.tag == "mother" else 0.82 if hunter and mine and size_of(e) > 30 else 0.9), dt)
	else: face(e, t, dt, 3.5)
func do_move(e: Ent, t: Object, dt: float) -> void:
	var v: Dictionary = e.mv
	var m: Dictionary = v.m
	var S: Dictionary = e.S
	var mine := t == p
	var lead: float = 0.4 if m.k == "charge" else float(m.get("act", 0.2)) * 0.75
	v.t += dt
	e.moving = false
	if v.ph == 0:   # the warning: you can see it coming, so you can get out of the way
		if m.k == "tail" or m.k == "club": e.dir += wrap_angle(ang_to(t, e) + 0.5 - e.dir) * minf(1, dt * 5)
		else: face(e, t, dt, 6.0 if m.k == "charge" else 7.0)
		if v.t >= m.wind:
			v.ph = 1; v.t = 0.0; v.hit = false; v.x = e.x; v.y = e.y
			var L: Vector2 = Vector2(p.x + p.vx * p.spd * lead, p.y + p.vy * p.spd * lead) if mine else Vector2(t.x, t.y)
			v.a = ang_to(e, L)
			v.d = dist(e, L)
			if m.k == "charge": e.dir = v.a
			say("whoosh", e, 0.8)
			if m.k == "charge" and size_of(e) > 20: say("roar", e, 0.7)
		return
	if v.ph == 1:
		var touch := contact(e, t)
		var over: bool = m.has("act") and v.t >= float(m.act)
		if m.k == "charge":
			e.moving = true
			e.running = true
			var dd := wrap_angle(ang_to(e, t) - e.dir)
			if absf(dd) < 1.2: e.dir += clampf(dd, -0.75 * dt, 0.75 * dt)   # it cannot turn fast: step aside
			var sp: float = S.run * m.speed
			var nx := e.x + cos(e.dir) * sp * dt
			var ny := e.y + sin(e.dir) * sp * dt
			if can_walk(e, nx, ny):
				e.x = nx
				e.y = ny
			else: over = true
			if not v.hit and dist(e, t) < touch * 0.92:
				v.hit = true
				land(e, t, m, 1)
			if v.t > 3.2 or Vector2(e.x - v.x, e.y - v.y).length() > v.d + 45: over = true
			if chance(dt * 12): ui.burst(e.x, e.y, 0.1, { n = 4, color = "#8a7a5a", spread = 1.4, up = 1.0, size = 0.08 })
			if not over: return
		else:
			var k: float = v.t / m.act
			if m.k == "leap" or m.has("lunge"):
				var go: float = minf(v.d - touch * 0.6, 46) if m.k == "leap" else minf(v.d - touch * 0.6, m.lunge)
				if go > 0:
					var q := minf(1, k)
					var x: float = v.x + cos(v.a) * go * q
					var y: float = v.y + sin(v.a) * go * q
					if can_walk(e, x, y):
						e.x = x
						e.y = y
					if m.k == "leap": e.hop = sin(PI * q) * 1.1
			elif m.k == "tail" or m.k == "club": e.dir += dt / m.act * 2.6
			else:
				var ox := e.x
				var oy := e.y
				var step: float = maxf(0, minf(6, v.d - touch * 0.8)) * dt / m.act
				e.x += cos(v.a) * step
				e.y += sin(v.a) * step
				if not can_walk(e, e.x, e.y):
					e.x = ox
					e.y = oy
			if not v.hit and k >= 0.7:
				v.hit = true
				e.strike_t = time
				var ok: bool = dist(e, t) < touch * float(m.r) + (2.0 if m.k == "leap" else 0.0) and (m.side == "any" or m.side == "rear" or absf(wrap_angle(ang_to(e, t) - v.a)) < 1)
				if ok: land(e, t, m, 1)
				elif mine: say("bite", e, 0.5)
			if not over: return
			e.hop = 0
		v.ph = 2
		v.t = 0.0
		return
	if v.t >= m.rec:   # hurt, it comes faster, not slower
		e.mv = null
		e.next_mv = time + (R(0.5, 1.7) if S.social == "pack" else R(0.1, 0.75)) * (0.7 if e.hp < e.max_hp * 0.5 else 1.0)
func land(e: Ent, t: Object, m: Dictionary, k: float) -> void:
	var raw: float = m.dmg * pow(e.scale, 1.1) * R(0.85, 1.15) * k
	var big := size_of(e) > 14
	heat(e.x, e.y)
	if t != p:
		var victim: Ent = t
		var off := wrap_angle(ang_to(victim, e) - victim.dir)
		damage(victim, raw * Rules.armour(victim.sp, off), e)
		if m.has("knock") and size_of(e) > size_of(victim) * 0.7:
			var a := ang_to(e, victim)
			var x := victim.x + cos(a) * 8
			var y := victim.y + sin(a) * 8
			if can_walk(victim, x, y):
				victim.x = x
				victim.y = y
		return
	if time - p.dodge_t < 0.34:
		say("whoosh", e, 1)
		dodged += 1
		p.sta = minf(100.0, p.sta + 8.0)
		punch = maxf(punch, 0.25)
		ui.rumble(0.2, 0.45, 70)
		return
	var n := raw / Rules.rex_hp(p_scale()) * 100 * (1.25 if p.asleep or p.resting else 1.0)
	if p.hp > 70: n = minf(n, 68)   # from full health, nothing kills in one blow
	var nm: String = e.S.name
	hurt(n, "killed by " + ("an " if "AEIO".contains(nm[0]) else "a ") + nm, e)
	combat_t = time; foe = e; quiet = 0; e.fight_end = maxf(e.fight_end, time + 14)
	var pan: float = pan_for(e)[0]
	ui.play("hit", pan, 1)
	ui.play("crunch" if big else "bite", pan, 0.9)
	var a0 := ang_to(p, e)
	ui.burst(p.x + cos(a0) * 2, p.y + sin(a0) * 2, 0.3 + p_scale() * 2, { n = 12, color = "#7a1c14", spread = 1.0, up = 1.2, size = 0.05 })
	if m.has("bleed") and chance(m.bleed): add_cond("bleeding")
	if m.has("bone") and n > 12 and chance(m.bone): add_cond("broken")
	if m.has("rot") and chance(m.rot): add_cond("infection")
	if m.has("knock"):
		var a := ang_to(e, p)
		var v: float = 46.0 * m.knock * clampf(size_of(e) / p_size(), 0.3, 1.6)
		p.push = { x = cos(a) * v, y = sin(a) * v, t = 0.35 }
		roll = 0.3 * (-1 if chance(0.5) else 1)
		p.sta = maxf(1, p.sta - 14)
	if p.meat: drop_meat()
## anything that takes a wound: animals, and your family
func damage(e: Ent, n: float, by: Object) -> void:
	if e.dead: return
	e.hp -= n; e.hurt_t = time; e.alert_t = time + 12
	ui.burst(e.x, e.y, minf(1.6, size_of(e) * 0.06), { n = 9, color = "#7a1c14", spread = 1.2, up = 1.4, size = 0.05 })
	say("hit", e, 0.8)
	if e.hp <= 0:
		kill(e, by)
		return
	if by != p and kin(e) and e.state != "fight" and e.tag != "chick":
		defend(e, by)
		return
	provoke(e, by)
func kill(e: Ent, by: Object = null) -> Ent:
	if e == null or e.dead: return null
	e.dead = true
	var S: Dictionary = e.S
	say("crunch", e, 1)
	if e.tag == "sibling":
		F.sibs = maxi(0, F.sibs - 1)
		if dist(e, p) < 900: log_event("Your sibling was killed on day %d." % day())
	if e.tag == "mother":
		F.mother_dead = true
		log_event("Your mother died fighting for you, on day %d." % day())
	if e.tag == "mate":
		F.has_mate = 0
		if F.goals.get("protect", 0) < 2: F.goals.protect = 0
		log_event("Your mate was killed on day %d." % day())
	if e.tag == "chick":
		F.chicks = maxi(0, F.get("chicks", 0) - 1)
		log_event("One of your young was killed on day %d." % day())
	if by == p: return slain(e)
	if S.sz * e.scale < 6 and by != null: return null   # swallowed whole
	return body_of(e)
func body_of(e: Ent) -> Ent:
	var S: Dictionary = e.S
	var m: float = S.meat * pow(e.scale, 1.3)
	var c := ent("carcass", e.x, e.y, { meat = m, max_meat = m, born = time, label = "Your mother" if e.tag == "mother" else S.name + " carcass", of = { sp = e.sp, scale = e.scale, col = e.col, milky = e.milky } })
	c.dir = e.dir
	return c
func carcass(x: float, y: float, meat: float, sp: String) -> Ent:
	var S: Dictionary = Species.ALL[sp]
	return ent("carcass", x, y, { meat = meat, max_meat = meat, born = time, label = S.name + " carcass", of = { sp = sp, scale = clampf(sqrt(meat / S.meat), 0.45, 1) } })

## How an animal answers being attacked. Herds stand together. Nothing dangerous just takes it.
func provoke(e: Ent, by: Object) -> void:
	var S: Dictionary = e.S
	var Bd: Dictionary = Rules.BODY[e.sp]
	var src: Object = by
	var sz := size_of(src)
	e.fuse = 9
	if kin(e) or (e.state == "leave" and not e.raid): return
	if e.sp == "thesc":
		if e.hp < e.max_hp * 0.6 and chance(0.35) and dist(e, src) < contact(e, src) + 6: aggro(e, by, 3)
		elif e.state != "fight": flee(e, src, 8)
		return
	if S.sz < 6:
		if e.sp == "didel" and sz < 9: aggro(e, by, 12)
		else: flee(e, src, 6)
		return
	if e.sp == "croc":
		if in_water(src.x, src.y) or dist(e, src) < 40: aggro(e, by, 14)
		else: flee(e, src, 6)
		return
	if (e.sp == "raptor" or e.sp == "trood") and sz > S.sz * 3.4 and not e.raid:
		flee(e, src, 8)
		soothe(e, 40)
		return
	if not Bd.has("group") or (S.social == "defend" and group_of(e).size() < 2):
		if e.state == "fight" and e.target != by and not chance(0.6): return
		aggro(e, by, 45)
		return
	var mates: Array[Ent] = []
	for o in group_of(e):
		if not o.calf and dist(o, e) < 320: mates.append(o)
	mates.sort_custom(func(a: Ent, b: Ent) -> bool: return dist(a, src) < dist(b, src))
	var n: int = Bd.group
	var grown: bool = by == p and S.diet == "plants" and e.sp != "trike" and sz > S.sz * 0.62 and F.stage == 3
	if e.sp == "edmonto" and sz > 38: n = 3
	if grown: n = 2   # against an adult, two turn to fight and the rest run
	for i in mates.size():
		var o := mates[i]
		if i < n or (o == e and not e.calf):
			if o.state != "fight" or o.target == by: aggro(o, by, 16.0 if grown else 26.0 if S.diet == "plants" else 45.0)
	for o in group_of(e):
		if (o.calf or o.state != "fight") and o.state != "flee": flee(o, src, 7, true)
	if by == p and not F.get("herd_" + e.sp, 0) and mates.size() > 1 and S.diet == "plants":
		F["herd_" + e.sp] = 1
		toast("The whole herd turns on you.")
## noise and blood carry. A long fight brings something hungry.
func heat(x: float, y: float) -> void:
	heat_n += 1
	if heat_n < 7 or time < heat_t or Vector2(x - p.x, y - p.y).length() > 260 or mom_near(): return
	heat_n = 0
	heat_t = time + R(55, 95)
	scavenger(p.x, p.y, "Something has heard the fight.")
func scavenger(x: float, y: float, note: String) -> void:
	var at := Vector2(x, y)
	var e: Ent = null
	var bd := INF
	for o in ents:
		if o.dead or not ((o.sp == "raptor" and o.leader) or o.tag == "male") or not (o.state == "wander" or o.state == "eat") or o.raid: continue
		var d := dist(o, at)
		if d > 170 and d < 1000 and d < bd:
			bd = d
			e = o
	if e == null:
		var a := rng.randf() * 6.28 if raining() else wind + R(-0.6, 0.6)
		var s: Variant = find_spot(x + cos(a) * 330, y + sin(a) * 330, land_t, 14)
		if s == null: return
		if F.stage >= 1 and chance(0.35): e = spawn_male(s)
		else:
			var g := spawn_group("raptor", null, 0, s)
			if g.size(): e = g[0]
	if e == null: return
	for o in group_of(e):
		o.state = "scavenge"; o.to = at; o.calm = 0; o.scav_t = time + 70
	toast(note)
	say("click" if e.sp == "raptor" else "boom", e, 1)
	quiet = 0

# =============== your attacks ===============
func knows(kind: String) -> bool:
	if kind == "bite": return true
	if kind == "claw": return bool(F.claw)
	return F.stage >= 2
func _try_bite_hit(sneaking: bool, tired: float) -> bool:
	if play_fight != null:
		var s: Ent = play_fight.s
		var d := dist(s, p)
		if d < contact(s, p) + 16 + p_size() * 0.3 and absf(rel_angle(s)) < 1.1:
			hit_ent(s, "bite", sneaking, tired)
			return true
		return false
	var A: Dictionary = Rules.ATK.bite
	var best: Ent = null
	var bs := 1e9
	for e in ents:
		if e.dead or e.sp == "carcass" or e.hidden: continue
		var d := dist(e, p)
		if d > reach(e) * A.reach + p_size() * 0.3: continue
		var ra := absf(rel_angle(e))
		if ra > A.arc + (0.3 if d < 10 else 0.0): continue
		var sc := d + ra * 20.0
		if sc < bs:
			bs = sc
			best = e
	if best != null:
		hit_ent(best, "bite", sneaking, tired)
		return true
	return false
func attack(kind: String) -> void:
	if mode != "play" or carry != null: return
	var A: Dictionary = Rules.ATK[kind]
	if p.asleep: wake()
	if not knows(kind):
		if time > not_yet:
			not_yet = time + 6
			if kind == "claw": toast("Play fight with a sibling to learn this." if F.stage else "You are too young to headbutt.")
			else: toast("You will learn to use your tail when you are older.")
		return
	if p.busy != null: return
	if time < p.atk_t:
		if p.atk_t - time <= 0.14:
			_buf_act = kind
			_buf_t = time + 0.14
		return
	if p.sta < 3: return
	var tired := 0.6 if p.winded else 1.0
	p.atk_t = time + A.cd * (1.4 if p.winded else 1.0)
	p.sta = maxf(0, p.sta - A.sta)
	last_atk_kind = kind
	last_atk_t = time
	_bite_sweep_t = 0.0
	var sneaking := p.crouch
	p.crouch = false
	p.eating = null
	if p.meat: drop_meat()
	if kind == "bite":
		if p.third_person: p.dir = p.yaw
		p.lunge = 0.16; punch = 1; ui.fx("jaws"); ui.play("bite", 0, 0.8)
	if kind == "claw":
		if p.third_person: p.dir = p.yaw
		p.lunge = 0.14; punch = 0.8; ui.fx("butt"); ui.play("claw", 0, 0.85); ui.play("whoosh", 0, 0.45)
	if kind == "tail":
		roll = 0.16 * (-1 if chance(0.5) else 1)
		ui.play("tail", 0, 0.95, true)
		ui.play("whoosh", 0, 0.7, true)
		shake = maxf(shake, 0.25)
		ui.burst(p.x - cos(p.yaw) * p_size() * 0.5, p.y - sin(p.yaw) * p_size() * 0.5, 0.2, { n = 12, color = "#8a7a5a", spread = 2.0, up = 1.0, size = 0.09 })
	if play_fight != null:
		if kind == "bite" or kind == "claw":
			var s: Ent = play_fight.s
			var d := dist(s, p)
			if d < contact(s, p) + 16 + p_size() * 0.3 and absf(rel_angle(s)) < 1.1:
				hit_ent(s, kind, sneaking, tired)
				return
			if kind == "bite":
				_bite_sweep_t = 0.12
				_bite_sneak = sneaking
				_bite_tired = tired
			if not play_fight.told:
				play_fight.told = true
				toast("Missed. Get close, and nip when it crouches.")
		return
	var hits: Array = []
	for e in ents:
		if e.dead or e.sp == "carcass" or e.hidden: continue
		var d := dist(e, p)
		if d > reach(e) * A.reach + (p_size() * 0.3 if kind == "bite" else 0.0): continue
		var ra := absf(rel_angle(e))
		if kind == "tail": ra = PI - ra
		if ra > A.arc + (0.3 if d < 10 else 0.0): continue
		hits.append([d + ra * 20, e])
	hits.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	if hits.is_empty():
		if kind == "bite":
			_bite_sweep_t = 0.12
			_bite_sneak = sneaking
			_bite_tired = tired
		return
	for i in mini(4 if kind == "tail" else 1, hits.size()): hit_ent(hits[i][1], kind, sneaking, tired)
func hit_ent(e: Ent, kind: String, sneaking: bool, tired: float) -> void:
	var A: Dictionary = Rules.ATK[kind]
	var S: Dictionary = e.S
	if play_fight != null and play_fight.s == e:
		hit_tier = 1
		last_hit = time
		play_hit()
		return
	if e.tag == "sibling" or e.tag == "chick":
		say("chirp", e, 1)
		e.head_t = time + 2
		return
	if e.tag == "mother":
		e.head_t = time + 2
		say("mother", e, 0.6)
		return
	var off := wrap_angle(ang_to(e, p) - e.dir)
	var mx := 1.5 if e.sp == "thesc" else (float(Rules.WARY[e.sp].fuse) * e.nerve if Rules.WARY.has(e.sp) else 1.5)
	var not_engaged := e.state != "fight" and e.state != "flee" and e.state != "confront"
	var unseen := not_engaged and ((e.mood == 0 and e.alert_t < time) or (e.mood <= 1 and e.fuse < mx * 0.35) or absf(off) > 2.0)
	var ambush := sneaking and unseen
	var open := 1.4 if e.mv != null and e.mv.ph == 2 else 1.0
	var arm := Rules.armour(e.sp, off)
	var n: float = Rules.rex_bite(p_scale()) * A.dmg * R(0.88, 1.12) * tired * open * (2.6 if ambush else 1.3 if unseen else 1.0) * arm
	F.hits = F.get("hits", 0) + 1
	foe = e; foe_t = time; combat_t = time; quiet = 0; shake = maxf(shake, 0.28)
	var pan: float = pan_for(e)[0]
	ui.play("hit", pan, 0.9)
	heat(e.x, e.y)
	if arm < 0.6:
		ui.play("snap", pan, 0.5)
		if not F.get("armour_" + e.sp, 0):
			F["armour_" + e.sp] = 1
			toast("Your teeth slide on armour. This will take a long time." if e.sp == "ankylo" else "Horn and bone in front. Get round to its side.")
	var did_bleed := false
	if chance(A.bleed):
		e.bleed_t = time + 9
		did_bleed = true
	var was := e.state
	var heavy_tail := false
	if kind == "tail" and size_of(e) < p_size() * 1.15:
		heavy_tail = true
		var a := ang_to(p, e)
		var x := e.x + cos(a) * 12
		var y := e.y + sin(a) * 12
		if can_walk(e, x, y):
			e.x = x
			e.y = y
		e.mv = null
		e.stun = time + 0.8
	if kind == "claw" and size_of(e) < p_size() * 0.8:   # a headbutt draws no blood, but it staggers anything smaller
		e.mv = null
		e.stun = time + 0.55
		var a := ang_to(p, e)
		if can_walk(e, e.x + cos(a) * 5, e.y + sin(a) * 5):
			e.x += cos(a) * 5
			e.y += sin(a) * 5
	if ambush and S.sz >= 4 and not swims(e):
		if not F.get("told_ambush", 0):
			F.told_ambush = 1
			toast("It never saw you. A strike from hiding hurts far more.")
		if S.diet == "plants": goal_add("stalk")
	if kind == "claw" and not kin(e) and e.tag != "female" and e.tag != "mate" and not (swims(e) and e.sp != "croc"):
		goal_add("claw")
	if e.tag == "female":
		e.interest = maxf(0, e.interest - 60)
		toast("She will remember that.")
	if e.tag == "mate":
		toast("She snaps back at you.")
		e.interest = 60
		return
	if big_rex(e) and stage() == 0:
		foe = null
		if time > e.swat_t:
			e.swat_t = time + 5
			say("growl", e, 1)
			hurt(minf(25, maxf(0, p.hp - 20)), "a grown tyrannosaur", e)
			var a := ang_to(e, p)
			p.push = { x = cos(a) * 60, y = sin(a) * 60, t = 0.3 }
			toast("He swats you aside like nothing. Leave the grown males alone.")
		e.mood = 0
		e.fuse = 0
		hit_tier = 1
		last_hit = time
		return
	damage(e, n, p)
	if ambush or e.dead:
		hit_tier = 3
	elif open > 1.0 or heavy_tail or did_bleed:
		hit_tier = 2
	else:
		hit_tier = 1
	if hit_tier == 3:
		shake = maxf(shake, 0.48)
		punch = maxf(punch, 0.85)
		if not e.dead: ui.play("crunch", pan, 0.85)
	elif hit_tier == 2:
		shake = maxf(shake, 0.36)
		punch = maxf(punch, 0.55)
		if not e.dead: ui.play("crunch", pan, 0.5)
	last_hit = time
	if not e.dead and was == "eat" and e.state != "flee": aggro(e, p)
func slain(e: Ent) -> Ent:
	var S: Dictionary = e.S
	var small: bool = S.sz * e.scale < 6
	if swims(e): say("splash", e, 1)
	var c := body_of(e)
	c.known = true
	if swims(e) and e.sp != "croc":
		var fx := p.x + cos(p.yaw) * 4
		var fy := p.y + sin(p.yaw) * 4
		if biome_at(fx, fy).walk:
			c.x = fx
			c.y = fy
		else:
			c.x = p.x
			c.y = p.y
	if not F.get("killed_" + e.sp, 0):
		F["killed_" + e.sp] = 1
		log_event(("Caught your first " if small else "Killed your first ") + S.name + " on day %d." % day())
	else: toast(("Caught a " + S.name + ".") if small or swims(e) else ("The " + S.name + " is dead."))
	if not swims(e): goal_add("hunt")
	if stage() == 1 and not F.claw:
		F.s1_kills = F.get("s1_kills", 0) + 1
		var sib_near := false
		if F.sibs:
			for s in all_tag("sibling"):
				if dist(s, p) <= 400.0:
					sib_near = true
					break
		if not F.sibs or not sib_near or F.s1_kills >= 3:
			learn_claw()
	if e.tag == "male": F.males_beaten = F.get("males_beaten", 0) + 1
	if S.diet == "plants" and e.sp != "trike":   # one falls, and the herd breaks
		for o in group_of(e):
			o.mv = null
			flee(o, p, 9, true)
	if e.sp == "raptor":
		for o in group_of(e):
			if chance(0.45):
				flee(o, p, 8, true)
				o.calm = time + 60
	return c
func dodge() -> bool:
	if mode != "play" or p.winded or has("broken") or p.busy != null or carry != null: return false
	if time - p.dodge_t < 0.55:
		if 0.55 - (time - p.dodge_t) <= 0.14 and p.sta >= 10.0:
			_buf_act = "dodge"
			_buf_t = time + 0.14
		return false
	if p.sta < 10.0: return false
	var f := input_f
	var s := input_s
	if Vector2(f, s).length() < 0.2:
		f = -1
		s = 0
	var l := Vector2(f, s).length()
	var c := cos(p.yaw)
	var n := sin(p.yaw)
	var v := 46 + p_size() * 1.9
	p.dodge_t = time
	p.sta = maxf(0.0, p.sta - minf(p.sta, 10.0))
	p.crouch = false
	p.eating = null
	p.drinking = false
	p.lunge = 0.0
	_bite_sweep_t = 0.0
	p.push = { x = (c * f - n * s) / l * v, y = (n * f + c * s) / l * v, t = 0.28 }
	roll = -0.12 * signf(s) if absf(s) > 0.05 else 0.0
	ui.play("dodge", 0.0, 0.7)
	ui.play("whoosh", 0, 0.45)
	ui.play("rustle", 0, 0.25)
	return true
func in_fight() -> bool:
	if time - combat_t < 6: return true
	for e in ents:
		if not e.dead and e.target == p and (e.state == "fight" or e.state == "confront") and dist(e, p) < 260: return true
	return false
func learn_claw() -> void:
	if F.claw: return
	F.claw = 1
	toast("You have learned to headbutt. Press %s." % ui.key_name("claw"))
	ui.play("grow", 0, 0.7)
	log_event("Learned to headbutt on day %d." % day(), true)

# =============== play fights ===============
func start_play(s: Ent) -> void:
	if play_fight != null: return
	play_fight = { s = s, n = 0, t = 0.0, got = 0, told = false }
	set_do(s, "", 0)
	s.job = "play"; s.nip = null; s.nip_t = time + 1.6
	say("chirp", s, 1)
	if stage() == 1 and not F.claw: toast("It butts at you with its head. Nip it three times (%s) to learn how." % ui.key_name("bite"))
	else: toast("Play fight: nip it three times (%s) to win." % ui.key_name("bite"))
func play_hit() -> void:
	var g: Dictionary = play_fight
	var s: Ent = g.s
	g.n += 1
	say("chirp", s, 1)
	ui.play("hit", 0, 0.3)
	ui.burst(s.x, s.y, 0.2, { n = 6, color = "#8a7a5a", spread = 0.8, up = 0.8, size = 0.04 })
	var a := ang_to(p, s)
	if can_walk(s, s.x + cos(a) * 5, s.y + sin(a) * 5):
		s.x += cos(a) * 5
		s.y += sin(a) * 5
	s.nip = null; s.nip_t = time + R(0.8, 1.6); shake = maxf(shake, 0.12)
	if g.n < 3:
		toast("Nip %d of 3" % g.n)
		return
	end_play()
	F.bond += 1
	s.tired_t = time + 28; s.head_t = time + 2.5
	toast("You won the play fight.")
	if stage() == 0: goal_add("play")
	elif not F.claw: learn_claw()
func _start_nuzzle(e: Ent, dur: float = 2.2) -> void:
	e.nuzzle_start = time
	e.cuddle = time + dur
	e.head_t = time + dur + 0.4
	if p.third_person: p.dir = ang_to(p, e)
	p.nuzzle_dur = 1.65
	p.nuzzle_t = 1.65
	p.nuzzle_dir = 1.0 if rel_angle(e) >= 0.0 else -1.0
	punch = maxf(punch, 0.22)
	ui.rumble(0.14, 0.28, 130)
	var mx := lerpf(p.x, e.x, 0.55)
	var my := lerpf(p.y, e.y, 0.55)
	ui.burst(mx, my, 0.22 + p_scale() * 0.6, { n = 5, color = "#e4d4b0", spread = 0.35, up = 0.35, size = 0.018, grav = 0.8 })
func nuzzle(e: Ent) -> void:
	set_do(e, "", 0)
	say("chirp", e, 0.9)
	ui.play("croon", 0, 0.3)
	_start_nuzzle(e, 2.2)
	if time > e.nuz_t:
		e.nuz_t = time + 40
		p.hp = minf(100, p.hp + 5)
		F.bond += 1
	toast("Your sibling leans its head against yours." if chance(0.5) else "Your sibling presses in close and chirps.")
func end_play() -> void:
	if play_fight == null: return
	var s: Ent = play_fight.s
	s.job = "idle"
	s.nip = null
	play_fight = null
func think_play(e: Ent, dt: float) -> void:
	var d := dist(e, p)
	if play_fight == null or play_fight.s != e:
		e.job = "idle"
		return
	var g: Dictionary = play_fight
	g.t += dt
	var danger := false
	for o in ents:
		if threat(o) and dist(o, p) < 130:
			danger = true
			break
	if d > 150 or g.t > 70 or danger:
		toast("The play stops.")
		end_play()
		return
	var r := contact(e, p)
	var ring := r + 9
	if e.nip != null:   # crouches and wriggles before it jumps: that is your moment
		var v: Dictionary = e.nip
		v.t += dt
		if v.t < 0.5:
			face(e, p, dt, 10)
			return
		var k: float = (v.t - 0.5) / 0.3
		if not v.has("a"): v.a = ang_to(e, p)
		var x: float = e.x + cos(v.a) * 40 * dt
		var y: float = e.y + sin(v.a) * 40 * dt
		if can_walk(e, x, y):
			e.x = x
			e.y = y
		e.hop = sin(PI * minf(1, k)) * 0.15
		e.moving = true
		if not v.get("hit", false) and dist(e, p) < r:
			v.hit = true
			if time - p.dodge_t > 0.34:
				roll = 0.12 * (-1 if chance(0.5) else 1)
				shake = maxf(shake, 0.15)
				ui.play("chirp", 0, 0.6)
				p.sta = maxf(5, p.sta - 5)
		if k >= 1:
			e.nip = null
			e.hop = 0
			e.nip_t = time + R(1.4, 2.6)
		return
	if time > e.nip_t and d < ring + 14:
		e.nip = { t = 0.0 }
		say("chirp", e, 0.7)
		return
	var a := ang_to(p, e) + (0.7 if e.slot % 2 else -0.7)
	e.running = true
	move_to(e, p.x + cos(a) * ring, p.y + sin(a) * ring, 12 + p.growth * 0.15 + (12.0 if d > 40 else 0.0), dt)
	if d < ring + 6: e.dir += wrap_angle(ang_to(e, p) - e.dir) * minf(1, dt * 12)

# =============== animals: what each one does, second by second ===============
func threat(o: Ent) -> bool:
	if o.dead or o.hidden or o.sp == "carcass" or kin(o): return false
	return (o.state == "fight" and (o.target == p or kin(o.target))) or o.state == "confront" or o.state == "raid" or (o.state == "stalk" and dist(o, p) < 130)
func hop_ent(e: Ent, v: float = 2.6) -> void:
	if e == null or e.dead: return
	e.hop_v = maxf(e.hop_v, v)
func think(e: Ent, dt: float) -> void:
	if e.sp == "carcass":
		e.meat -= dt * 0.035
		if e.meat <= 0: e.dead = true
		return
	if e.nip == null and e.jump == null and e.mv == null:
		if e.hop > 0.0 or e.hop_v > 0.0:
			e.hop += e.hop_v * dt
			e.hop_v -= 12.5 * dt
			if e.hop <= 0.0:
				e.hop = 0.0
				e.hop_v = 0.0
	var S: Dictionary = e.S
	var d := dist(e, p)
	e.running = false
	e.creep = false
	if e.legs > 0 and e.state != "flee": e.legs -= dt * 0.4
	if e.bleed_t > time:
		e.hp -= Rules.rex_bite(p_scale()) * 0.045 * dt
		if e.hp <= 0:
			kill(e, p)
			return
	elif e.state != "fight" and e.hp < e.max_hp: e.hp = minf(e.max_hp, e.hp + e.max_hp * 0.006 * dt)
	if e.stun > time:
		e.moving = false
		return
	if kin(e) and e.state != "leave":
		e.food = maxf(0, e.food - HUNGER * (1.0 if e.tag == "chick" else 0.8) * dt)
		match e.tag:
			"mother": think_mother(e, dt, d)
			"sibling": think_sib(e, dt, d)
			"mate": think_mate(e, dt, d)
			_: think_chick(e, dt, d)
		return
	if e.tag == "female" and e.state != "fight" and e.state != "flee" and e.state != "leave":
		think_female(e, dt, d)
		return
	if swims(e) and e.sp != "croc":
		think_fish(e, dt, d)
		return
	e.pt -= dt
	if e.pt <= 0:
		if carry == null: perceive(e, d, 0.25)
		e.pt = 0.25
	match e.state:
		"fight":
			fight(e, dt)
			return
		"flee":
			e.running = true
			e.legs = minf(10, e.legs + dt)
			if S.sz < 15:
				e.zig -= dt
				if e.zig <= 0:
					e.zig = R(0.35, 0.65)
					var za := atan2(e.ty - e.y, e.tx - e.x) + (rng.randf() - 0.5) * 1.6
					var zr := Vector2(e.tx - e.x, e.ty - e.y).length()
					e.tx = e.x + cos(za) * zr
					e.ty = e.y + sin(za) * zr
			if move_to(e, e.tx, e.ty, S.run * 0.92, dt) or time > e.flee_t:
				e.state = "wander"
				e.wait = R(1, 4)
			return
		"leave":
			var la := ang_to(p, e)
			e.running = not e.slow
			move_to(e, e.x + cos(la) * 100, e.y + sin(la) * 100, S.speed * 1.5 * maxf(0.6, e.scale) if e.slow else S.run * 0.7, dt)
			if d > 620: e.dead = true
			return
		"confront":
			confront(e, dt, d)
			return
		"stalk":
			stalk(e, dt, d)
			return
		"search":
			var c: Vector2 = e.seek
			var sa := time * 0.6 + e.id
			e.creep = true
			move_to(e, c.x + cos(sa) * 55, c.y + sin(sa) * 55, S.speed * 1.3, dt)
			if chance(dt * 0.3): say("sniff", e, 0.8)
			if (d < 30 and not p.hidden) or d < 16 or (smells(e, d) and d < 60):
				pack(e, p, 35)
				return
			if time > e.search_t:
				soothe(e, 50)
				for o in group_of(e): o.state = "wander"
				toast("It has lost you.")
			return
		"scavenge":
			var meal := near_carcass(e, 130)
			var to: Variant = meal if meal != null else e.to
			e.running = dist(e, to) > 90
			if time > e.scav_t:
				e.state = "wander"
				return
			if move_to(e, to.x, to.y, S.run * 0.7 if e.running else S.speed * 1.4, dt) or dist(e, to) < 34:
				if meal != null:
					for o in group_of(e):
						o.state = "eat"; o.meal = meal; o.eat_t = time + 45
				elif d < 170: start_confront(e)
				else: e.state = "wander"
			return
		"eat":
			var meal: Ent = e.meal if e.meal != null and not e.meal.dead else near_carcass(e, 120)
			if meal == null or time > e.eat_t:
				e.state = "wander"
				return
			if dist(e, meal) > 6 + sqrt(meal.max_meat) * 0.3 + size_of(e) * 0.3: move_to(e, meal.x, meal.y, S.speed * 1.4, dt)
			else:
				face(e, meal, dt)
				meal.meat -= dt * (2.2 if size_of(e) > 20 else 0.8)
				if meal.meat <= 0:
					meal.dead = true
					e.meal = null
					e.state = "wander"
			return
		"raid":
			think_raid(e, dt, d)
			return
		"stampede":
			e.running = true
			if d < contact(e, p) * 0.8 and time > e.tramp_t:
				e.tramp_t = time + 1.5
				land(e, p, { k = "trample", dmg = 34.0, bone = 0.1, knock = 1.0 }, 1)
			if move_to(e, e.tx, e.ty, S.run, dt) or time > e.flee_t:
				e.state = "wander"
				e.wait = 2
			return
	if e.mood > 0 and e.sp != "croc":
		face(e, p, dt, 3)
		if e.mood > 1:
			e.noise_t -= dt
			if e.noise_t <= 0:
				e.noise_t = R(1.1, 2)
				say("honk" if e.sp == "edmonto" else "growl" if e.sp == "trex" else "snort", e, 1)
				if size_of(e) > 16:
					say("stamp", e, 0.9)
					ui.burst(e.x, e.y, 0.1, { n = 5, color = "#8a7a5a", spread = 1.2, up = 0.8, size = 0.08 })
		return
	if e.court != null:
		think_suitor(e, dt, d)
		return
	if ((e.sp == "raptor" and e.leader) or e.tag == "male" or e.sp == "trood") and time > e.hunger_t:   # they hunt each other too
		var c := near_carcass(e, 300)
		e.hunger_t = time + R(50, 140)
		if c != null:
			for o in group_of(e):
				o.state = "eat"; o.meal = c; o.eat_t = time + 30
			return
		var ok: Array = ["thesc", "mesodma", "didel"] if e.sp == "raptor" else ["mesodma"] if e.sp == "trood" else ["edmonto", "pachy", "thesc"]
		var best: Ent = null
		var bd: float = S.sense
		for o in ents:
			if not o.dead and ok.has(o.sp) and o.state != "leave":
				var q := dist(o, e)
				if q < bd:
					bd = q
					best = o
		if best != null:
			for o in group_of(e): aggro(o, best, 22)
			flee(best, e, 8)
			return
	if e.g and not e.leader:
		var L := leader_of(e)
		if L == null:
			e.leader = true
			return
		if e.off == null: e.off = Vector2((rng.randf() - 0.5) * 50, (rng.randf() - 0.5) * 50)
		var k := 0.3 if S.sz < 6 else 1.0
		var tx: float = L.x + e.off.x * k
		var ty: float = L.y + e.off.y * k
		if Vector2(tx - e.x, ty - e.y).length() > 8: move_to(e, tx, ty, S.speed * 1.2, dt)
		else: e.moving = false
		return
	e.wait -= dt
	if e.wait > 0:
		e.moving = false
		return
	if move_to(e, e.tx, e.ty, S.speed * (0.8 if S.diet == "plants" else 1.0), dt):
		var graze: bool = S.diet == "plants"
		e.wait = R(6, 14) if graze else R(1, 6)
		pick_wander(e, 300.0 if e.home != null else 60.0 if S.sz < 6 else 110.0 if graze else 170.0, e.home)
func near_carcass(e: Variant, r: float) -> Ent:
	var best: Ent = null
	var bd := r
	for o in ents:
		if o.sp == "carcass" and not o.dead and o.meat > 5:
			var d := dist(o, e)
			if d < bd:
				bd = d
				best = o
	return best

## What prey can see of you. They see badly behind them, and a low, slow shape hardly at all.
## When one lifts its head, stand still: it settles. Keep walking, and it runs.
func eyes(e: Ent, vis: float) -> float:
	var off := absf(wrap_angle(ang_to(e, p) - e.dir))
	return vis * (0.5 if off > 2 else 0.8 if off > 1.2 else 1.0) * (0.62 if p.crouch else 1.0)
func spook(e: Ent, d: float, see: float, near: float, dt: float, mx: float) -> bool:   # true when it has had enough
	if d < near: return true
	if d > see:
		e.mood = 0
		e.fuse = maxf(0, e.fuse - dt * 0.5)
		return false
	if not e.mood and p.crouch:
		e.head_t = time + 1
		if not F.get("told_freeze", 0):
			F.told_freeze = 1
			toast("It has lifted its head. Keep still until it settles.")
	e.mood = 1
	e.alert_t = time + 0.6
	if p.moving or not p.crouch: e.fuse += dt * (2.2 if d < see * 0.55 else 1.0) * (2.5 if p.sprint else 0.7 if p.crouch else 1.2)
	else: e.fuse -= dt * 0.9
	if e.fuse <= 0:
		e.fuse = 0
		e.mood = 0
		e.numb = time + 5
	return e.fuse > mx

## Four times a second: does it see or smell you, and what does it make of you?
func perceive(e: Ent, d: float, dt: float) -> void:
	if d > 460.0 and e.mood == 0: return
	if p.asleep and in_safe_nest() and not e.raid: return
	var S: Dictionary = e.S
	var st: int = F.stage
	var ps := p_size()
	var ratio := ps / size_of(e)
	if e.state in ["leave", "fight", "flee", "stalk", "confront", "raid", "search", "stampede"]: return
	var calm := e.calm > time
	var vis := _vis_cache
	if e.sp == "croc":
		if not calm and d < 120 and (in_water(p.x, p.y) or p.drinking) and not (mom_near() and st == 0 and chance(0.7)):
			aggro(e, p, 11)
			e.next_mv = time + R(1.1, 2.2)
			croc_warn = e
			ui.ripple(e.x, e.y, 1.8)
			say("splash", e, 0.45)
		return
	if e.numb > time and p.crouch and d > 12: return   # it has just looked you over and decided you are nothing
	if e.sp == "mesodma":
		if d < 100 * eyes(e, vis):
			flee(e, p, 4)
			say("squeak", e, 0.7)
		return
	if e.sp == "didel":
		if night and st == 0 and not calm and d < 70 and not mom_near():
			aggro(e, p, 14)
			return
		if d < 75 * eyes(e, vis): flee(e, p, 4)
		return
	if e.sp == "thesc":
		var v := eyes(e, vis)
		if spook(e, d, 150 * v, 30 * v, dt, 1.5):
			say("squeak", e, 0.8)
			flee(e, p, R(5, 8))
		return
	if e.sp == "trood" or e.sp == "raptor":
		var sees: bool = d < S.sense * vis * (1.4 if night else 1.0)
		var nose := smells(e, d)
		if (not sees and not nose) or calm: return
		var bold: bool
		if e.sp == "trood": bold = (night or d < 34 or p.hp < 40) if st == 0 else (st == 1 and night)
		else: bold = ratio < 1.9 or (ratio < 3.2 and (p.hp < 50 or has("bleeding")))
		if not bold or (mom_near() and chance(0.93)):
			if d < 150 * vis and (ratio > 1.6 or (st == 0 and e.sp == "trood")):   # by day they slip away from you
				flee(e, p, 6)
				soothe(e, 20)
			return
		if d > 230:
			if e.leader and chance(0.1): start_stalk(e)
		elif chance(0.35): start_confront(e)
		return
	if not Rules.WARY.has(e.sp): return
	var wy: Dictionary = Rules.WARY[e.sp]
	if big_rex(e) and st == 0:   # a hatchling is beneath a grown rex's notice
		e.fuse = 0
		e.mood = 0
		return
	if e.tag == "male" and st >= 1 and not calm and near_mine(e):
		start_confront(e)
		return
	var young := 1.0
	for o in group_of(e):
		if o.calf:
			young = 1.45
			break
	var see: float = wy.see * vis * 1.25
	var warn: float = wy.warn * e.nerve * young * minf(1.3, 0.45 + vis * 0.75) + ps * 0.35
	var hit: float = wy.hit * young * minf(1.2, 0.5 + vis * 0.6) + ps * 0.3 + size_of(e) * 0.2
	# big enough to eat them: the herd runs, but the ones you corner fight
	if (e.sp == "edmonto" and ratio > 0.62) or (e.sp == "pachy" and ratio > 1.7):
		if d < hit:
			if not e.calf: aggro(e, p, 7)
			for o in group_of(e):
				if o != e: flee(o, p, 7, true)
		else:
			var v := eyes(e, 1)
			if spook(e, d, see * v * (0.5 if calm else 1.0), see * v * 0.22, dt, 2.2):
				say("honk", e, 1)
				flee(e, p, R(6, 9))
		return
	if e.tag == "male" and st == 1 and play_fight == null and d < see * 0.8 and not calm:
		if chance(0.12):
			start_confront(e)
			return
	if calm:
		if d < hit * 0.7 and p.sprint: e.calm = 0
		e.mood = 0
		return
	if d < hit:
		e.fuse += dt * 2.5
		e.mood = 2
	elif d < warn:
		var closing := (p.vx * (e.x - p.x) + p.vy * (e.y - p.y)) / maxf(1, d)
		var near := clampf(1 - (d - hit) / maxf(1, warn - hit), 0, 1)
		var rate := (0.7 + near * 1.1) if closing > 0.3 else -0.8 if closing < -0.3 else (0.25 + near * 0.6)
		e.fuse += dt * rate * (1.7 if p.sprint else 1.0)
		if not F.get("told_warn", 0):
			F.told_warn = 1
			toast("It is warning you. Back off, or be ready to fight.")
		e.fuse = maxf(0, e.fuse)
		e.mood = 2
		quiet = 0
		e.alert_t = time + 3
	else:
		e.mood = 1 if d < see else 0
		if e.mood: e.alert_t = time + 1
		e.fuse = maxf(0, e.fuse - dt)
	if e.fuse > wy.fuse * e.nerve:
		e.fuse = 0
		if e.sp == "trex":
			aggro(e, p, 40)
			return
		provoke(e, p)
		if e.state != "fight" and not e.calf: aggro(e, p, 22)
func near_mine(e: Ent) -> bool:
	var h: Variant = F.get("home")
	return h != null and Vector2(e.x - h.x, e.y - h.y).length() < 190

# ---- they come out into the open and look you over. Face them and they hesitate. Turn away, and they chase.
func start_confront(e: Ent) -> void:
	if carry != null: return
	var first := true
	for o in ents:
		if o.state == "confront":
			first = false
			break
	for o in group_of(e):
		if o.dead or o.state == "fight": continue
		o.state = "confront"; o.target = p; o.con_t = 0; o.away = 0; o.mood = 2; o.con_max = R(5, 10); o.stalking = false
	quiet = 0
	if p.asleep: wake()
	say("roar" if size_of(e) > 14 else "click", e, 1)
	if first: ui.tell(e)
func confront(e: Ent, dt: float, d: float) -> void:
	var S: Dictionary = e.S
	var big := size_of(e) > 25
	if carry != null or e.calm > time:
		e.state = "wander"
		e.mood = 0
		return
	if mom_near() and size_of(e) < 30 and chance(dt * 0.5):
		flee(e, find_tag("mother"), 8)
		soothe(e, 60)
		return
	if d > 420:
		e.state = "wander"
		e.mood = 0
		soothe(e, 15)
		return
	var ring := contact(e, p) + (48.0 if big else 30.0) + (e.id % 3) * 6
	var a := ang_to(p, e) + (0.0 if big else (1 if e.id % 2 else -1) * (0.25 + (e.id % 3) * 0.2))
	if d > ring + 8:
		e.running = d > ring + 70
		move_to(e, p.x + cos(a) * ring, p.y + sin(a) * ring, S.run * 0.7 if e.running else S.speed * 1.6, dt)
	else:
		if not big and chance(0.02): e.sway = rng.randf() - 0.5
		var q := ang_to(p, e) + 0.25 * (1 if e.id % 2 else -1)
		move_to(e, p.x + cos(q) * ring, p.y + sin(q) * ring, S.speed * 0.8, dt)
	if d < ring + 80: e.dir += wrap_angle(ang_to(e, p) - e.dir) * minf(1, dt * 9)
	e.noise_t -= dt
	if e.noise_t <= 0:
		e.noise_t = R(1.4, 2.8)
		say("growl" if big else "click", e, 1)
	if d > ring + 60: return
	e.con_t += dt
	var leaving := (p.vx * (p.x - e.x) + p.vy * (p.y - e.y)) / maxf(1, d) > 0.35
	var blind := absf(rel_angle(e)) > 1.5
	if leaving: e.away += dt * (3.0 if p.sprint else 1.6)
	elif blind: e.away += dt * 0.9
	else: e.away = maxf(0, e.away - dt)
	if e.away > 1 or e.con_t > e.con_max or (p.hp < 25 and e.con_t > 2): pack(e, p, 50)
## ✕ near something hostile: hold your ground and bluff. Size, health and numbers decide it.
func stare_down(e: Ent) -> void:
	var all: Array[Ent] = []
	for o in group_of(e):
		if dist(o, p) < 200: all.append(o)
	var his := size_of(e) * (0.4 + 0.6 * e.hp / e.max_hp) * (1 + 0.3 * (all.size() - 1)) * R(0.65, 1.15)
	var fam := 0.0
	for o in ents:
		if kin(o) and not o.dead and dist(o, p) < 90: fam += size_of(o) * 0.7
	var mine := (p_size() + fam) * (0.4 + 0.6 * p.hp / 100) * R(0.75, 1.3)
	punch = 0.6
	shake = maxf(shake, 0.2)
	ui.play("hiss" if stage() < 2 else "roar", 0, 1)
	if time < e.stare_t: return
	e.stare_t = time + 4
	if mine > his:
		var beaten := e.tag == "male" and e.court != null
		flee(e, p, 8)
		soothe(e, 110)
		if beaten:
			e.state = "leave"
			e.court = null
		toast("They lose their nerve." if all.size() > 1 else "It loses its nerve.")
	else:
		toast("It is not impressed.")
		pack(e, p, 45)
		e.next_mv = time + 0.3
## ✕ near a calm plant-eater: walk up and let it smell you
func greet(e: Ent) -> void:
	var ok := chance((0.75 if e.sp == "edmonto" else 0.55 if e.sp == "ankylo" else 0.35) * (1.2 if p.crouch else 1.0) * (0.4 if p_size() > 24 else 1.0) * (2 - e.nerve))
	e.head_t = time + 2
	say("snort", e, 0.8)
	if ok:
		soothe(e, 45)
		F.herd_t = time + 45
		F.herd_id = e.g if e.g else e.id
		toast("It breathes you in. The herd lets you stay." if group_of(e).size() > 2 else "It breathes you in, and goes back to feeding.")
	else:
		e.fuse = 9
		e.calm = 0
		provoke(e, p)
		aggro(e, p, 18)

# ---- stalking: follow your trail, creep close, strike from behind
func start_stalk(e: Ent) -> void:
	if e == null or e.dead: return
	var sc := smells(e, dist(e, p))
	for o in group_of(e):
		if o.state == "fight": continue
		o.state = "stalk"; o.stalk_end = time + 130; o.seen_t = 0; o.calm = 0; o.scented = sc; o.search = 0; o.mood = 0
func end_stalk(e: Ent, why: String = "") -> void:
	for o in group_of(e):
		if o.state == "stalk": o.state = "wander"
		o.calm = time + 45
	if why != "": toast(why)
func stalk(e: Ent, dt: float, d: float) -> void:
	var S: Dictionary = e.S
	if time > e.stalk_end or e.calm > time or carry != null:
		end_stalk(e)
		return
	if e.scented and raining():
		e.scented = false
		if d > 120:
			end_stalk(e, "The rain has hidden your trail from something.")
			return
	var tx: float
	var ty: float
	if d < 170:
		tx = p.x
		ty = p.y
		if d > 45:
			var a := p.yaw + PI + (e.id % 3 - 1) * 0.8
			tx += cos(a) * 35
			ty += sin(a) * 35
	else:
		var c: Vector2 = trail[maxi(0, trail.size() - 4)] if trail.size() else Vector2(p.x, p.y)
		tx = c.x
		ty = c.y
		if in_water(tx, ty) and not e.scented:
			e.cold += dt
			if e.cold > 6:
				end_stalk(e, "Something has lost your trail at the water.")
				return
	if e.g and not e.leader and e.off != null:
		tx += e.off.x * 0.6
		ty += e.off.y * 0.6
	if p.hidden and d < 150 and not smells(e, d):
		e.search += dt
		tx = p.x + sin(time * 0.5 + e.id) * 80
		ty = p.y + cos(time * 0.4 + e.id) * 80
		if e.search > 12:
			end_stalk(e, "Something that was hunting you has given up.")
			return
	e.creep = d < 320
	move_to(e, tx, ty, S.run * 0.55 if d > 320 else S.speed * 1.4 if d > 150 else S.speed * 0.9, dt)
	if mom_near() and d < 200 and chance(dt * 0.25):
		end_stalk(e)
		return
	if in_view(e, d) and not (p.hidden and d > 70):
		e.seen_t += dt
		if e.seen_t > 1.2:
			start_confront(e)
			if not F.get("told_spotted", 0):
				F.told_spotted = 1
				toast("It knows you have seen it.")
			return
	if d < contact(e, p) + 26 and (not in_view(e, d, 1.1) or p.resting):
		pack(e, p, 45)
		e.next_mv = 0
		toast("Ambush!")

# =============== fish ===============
func _nearest_fish_water(x: float, y: float) -> Variant:
	var s: Variant = find_spot(x, y, func(X: int, Y: int) -> bool: return is_fish_water(X * T + 8.0, Y * T + 8.0, 5.0), 14, 1)
	return s if s != null else _nearest_water(x, y)
func _fish_escape_spot(from: Variant, e: Ent) -> Vector2:
	var base := ang_to(from, e)
	var best := Vector2(e.x, e.y)
	var best_score := -1e9
	for off: float in [0.0, 0.35, -0.35, 0.75, -0.75, 1.2, -1.2, 1.75, -1.75, 2.4, -2.4, PI]:
		var a := base + off
		for dist_try: float in [78.0, 56.0, 38.0]:
			var tx := e.x + cos(a) * dist_try
			var ty := e.y + sin(a) * dist_try
			if not is_fish_water(tx, ty, 5.0): continue
			# Check midpoint too so we don't cut across a dry peninsula
			if not is_fish_water((e.x + tx) * 0.5, (e.y + ty) * 0.5, 4.0): continue
			var away_d := Vector2(tx - from.x, ty - from.y).length()
			var score := away_d - absf(off) * 14.0
			if score > best_score:
				best_score = score
				best = Vector2(tx, ty)
			break
	return best
func _flee_fish_school(e: Ent, from: Variant) -> void:
	var L := e if e.leader else leader_of(e)
	if L == null: L = e
	var target := _fish_escape_spot(from, L)
	var esc_dir := atan2(target.y - L.y, target.x - L.x)
	for o in group_of(L):
		o.state = "flee"
		o.flee_t = time + R(2.0, 2.8)
		o.jump = null
		o.hop = 0.0
		var ox := 0.0
		var oy := 0.0
		if o != L and o.off != null:
			ox = o.off.x * cos(esc_dir) - o.off.y * sin(esc_dir)
			oy = o.off.x * sin(esc_dir) + o.off.y * cos(esc_dir)
		var tx := target.x + ox
		var ty := target.y + oy
		if not is_fish_water(tx, ty, 4.5):
			tx = target.x
			ty = target.y
		o.tx = tx
		o.ty = ty
func _pick_fish_cruise(e: Ent) -> void:
	for k in 12:
		var spread := 1.1 if k < 6 else TAU
		var a := e.dir + (rng.randf() - 0.5) * spread
		var r := R(28.0, 74.0)
		var tx := e.x + cos(a) * r
		var ty := e.y + sin(a) * r
		if is_fish_water(tx, ty, 5.0) and is_fish_water((e.x + tx) * 0.5, (e.y + ty) * 0.5, 4.0):
			e.tx = tx
			e.ty = ty
			return
	var safe: Variant = _nearest_fish_water(e.x, e.y)
	if safe != null:
		e.tx = safe.x
		e.ty = safe.y
func _swim_step(e: Ent, tx: float, ty: float, speed: float, dt: float) -> bool:
	var dx := tx - e.x
	var dy := ty - e.y
	var d := Vector2(dx, dy).length()
	if d < maxf(2.0, speed * dt):
		e.moving = false
		return true
	var ang := atan2(dy, dx)
	e.dir += wrap_angle(ang - e.dir) * minf(1.0, dt * (8.0 if e.running else 4.5))
	var step := speed * dt
	var nx := e.x + cos(e.dir) * step
	var ny := e.y + sin(e.dir) * step
	if is_fish_water(nx, ny, 4.0):
		e.x = nx
		e.y = ny
		e.moving = true
		return false
	# Try direct vector or steering toward deeper water — never onto dry land
	for off: float in [0.0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6]:
		var ta := ang + off
		var cx := e.x + cos(ta) * step
		var cy := e.y + sin(ta) * step
		if is_fish_water(cx, cy, 4.0):
			e.x = cx
			e.y = cy
			e.dir = ta
			e.moving = true
			return false
	e.moving = false
	return true
func think_fish(e: Ent, dt: float, d: float) -> void:
	var S: Dictionary = e.S
	e.running = false
	# Keep fish strictly inside water away from sloping banks
	if not is_fish_water(e.x, e.y, 3.5):
		var ws: Variant = _nearest_fish_water(e.x, e.y)
		if ws != null:
			var a := ang_to(e, ws)
			var step: float = float(S.run) * 0.75 * dt
			var nx := e.x + cos(a) * step
			var ny := e.y + sin(a) * step
			if swim_map[t_idx(nx, ny)] == 1:
				e.x = nx
				e.y = ny
			e.dir += wrap_angle(a - e.dir) * minf(1.0, dt * 6.0)
			e.moving = true
			return
	if e.jump != null:
		var j: Dictionary = e.jump
		j.t += dt
		e.hop = sin(PI * minf(1, j.t / 0.8)) * (0.75 if e.sp == "gar" else 0.5)
		var x := e.x + cos(e.dir) * 6.5 * dt
		var y := e.y + sin(e.dir) * 6.5 * dt
		if is_fish_water(x, y, 4.5):
			e.x = x
			e.y = y
		if j.t >= 0.8:
			e.jump = null
			e.hop = 0
			ui.ripple(e.x, e.y, 2.2 if e.sp == "gar" else 1.2)
			if d < 220:
				say("splash", e, 0.5)
				ui.burst(e.x, e.y, 0, { n = 8, color = "#cfe4e6", spread = 0.6, up = 1.6, size = 0.04 })
		return
	if d < 260:
		if is_fish_water(e.x, e.y, 6.5) and e.state != "flee" and chance(dt * (0.06 if raining() else 0.03)):
			e.jump = { t = 0.0 }
			ui.ripple(e.x, e.y, 1)
			return
		if chance(dt * (0.35 if raining() else 0.22)): ui.ripple(e.x, e.y, 1.1 if e.sp == "gar" else 0.6)
	# Flee together as a school into deeper water when approached (whether wading or walking up to the bank)
	var scare_r := (42.0 if in_water(p.x, p.y) else 28.0) + p_size() * 0.4
	if e.state != "flee" and d < scare_r and (not p.crouch or d < 16.0) and (p.moving or d < 18.0):
		_flee_fish_school(e, p)
		ui.ripple(e.x, e.y, 1.4 if e.sp == "gar" else 0.9)
	if e.state == "flee":
		e.running = true
		if _swim_step(e, e.tx, e.ty, S.run, dt) or time > e.flee_t:
			e.state = "wander"
			e.wait = 0.2
		return
	var L: Ent = e
	if not e.leader:
		L = leader_of(e)
		if L == null:
			e.leader = true
			L = e
	if e == L:
		e.wait -= dt
		if e.wait <= 0.0 or Vector2(e.tx - e.x, e.ty - e.y).length() < 6.0 or not is_fish_water(e.tx, e.ty, 4.5):
			e.wait = R(2.2, 4.8)
			_pick_fish_cruise(e)
		if _swim_step(e, e.tx, e.ty, S.speed * 1.45, dt):
			e.wait = 0.0
	else:
		if e.off == null:
			var side := -1.0 if (e.id & 1) == 0 else 1.0
			e.off = Vector2(-R(3.5, 11.0), side * R(2.5, 8.5))
		var ox: float = e.off.x * cos(L.dir) - e.off.y * sin(L.dir)
		var oy: float = e.off.x * sin(L.dir) + e.off.y * cos(L.dir)
		var gx := L.x + ox
		var gy := L.y + oy
		if not is_fish_water(gx, gy, 4.0):
			gx = L.x
			gy = L.y
		var dist_slot := Vector2(gx - e.x, gy - e.y).length()
		var spd: float = float(S.speed) * (2.2 if dist_slot > 14.0 else 1.5)
		_swim_step(e, gx, gy, spd, dt)
		# Gently align heading with leader when in formation so the whole school glides together
		if dist_slot < 10.0:
			e.dir += wrap_angle(L.dir - e.dir) * minf(1.0, dt * 4.0)
## the water near you is never empty: some close enough to see, more further off
func stock_river() -> void:
	var heads: Array[Ent] = []
	for e in ents:
		if not e.dead and (e.sp == "bowfin" or e.sp == "gar") and e.leader: heads.append(e)
	for e in ents:
		if e.sp == "bowfin" and dist(e, p) > 900: e.dead = true
	for band: Array in [[26.0, 150.0, 2], [120.0, 430.0, 7]]:
		var n := 0
		for e in heads:
			if dist(e, p) < band[1]: n += 1
		if n >= band[2]: continue
		for k in 16:
			var a := rng.randf() * 6.28
			var dd := R(band[0], band[1])
			var x := p.x + cos(a) * dd
			var y := p.y + sin(a) * dd
			var b: String = biome_at(x, y).k
			if (b == "shallow" or b == "swamp") and is_fish_water(x, y, 5.0):
				spawn_group("gar" if chance(0.3) else "bowfin", null, 0, Vector2(x, y))
				break

# =============== family ===============
func mom_near() -> bool:
	var m := find_tag("mother")
	return m != null and m.state != "leave" and m.job != "fetch" and m.job != "return" and dist(m, p) < 150
func defend(e: Ent, t: Ent) -> void:
	if t == null or t.dead: return
	e.job = "defend"
	aggro(e, t, 30)
	for o in group_of(t):
		if o.state == "confront" and chance(0.7): aggro(o, e, 25)
	if t.state == "fight" and t.target == p and dist(t, e) < 130 and chance(0.75): t.target = e   # it does not know what is coming until she is close
func worst(r: float, c: Variant = null) -> Ent:
	var at: Variant = c if c != null else p
	var best: Ent = null
	var bd := r
	for o in ents:
		if threat(o):
			var d := dist(o, at)
			if d < bd:
				bd = d
				best = o
	return best
func kin_eat(e: Ent, dt: float) -> void:
	var c: Ent = e.meal
	if c == null or c.dead or c.meat < 2 or e.food >= 94:
		e.job = "idle"
		e.meal = null
		if e.share_thanks:
			e.share_thanks = false
			e.nuzzle_start = time
			e.head_t = time + 3.5
			e.cuddle = time + 3.5
			say("chirp", e, 0.9)
		return
	var r := size_of(e) * 0.36 + 4
	if dist(e, c) > r:
		e.running = dist(e, c) > 90
		move_to(e, c.x, c.y, 9.0 if e.tag == "chick" else 10 + 14 * e.scale + (8.0 if e.running else 0.0), dt)
		return
	face(e, c, dt)
	var bite := minf(c.meat, (2.5 + 5 * e.scale) * dt)
	c.meat -= bite
	e.food = minf(100, e.food + bite * (1 + 3 * (1 - e.scale)))
	if e.share_thanks and e.food > 74:
		e.share_thanks = false
		e.job = "idle"
		e.meal = null
		e.head_t = time + 3.5
		e.cuddle = time + 3.5
		say("chirp", e, 0.9)
		toast("Your sibling finishes eating and nudges your flank.")
	if c.meat <= 0: c.dead = true
func follow(e: Ent, dt: float, d: float, near: float, side: float) -> void:
	var stop_d := near + 3.5
	var start_d := near + 13.5
	if not e.follow_go:
		if d <= start_d:
			e.moving = false
			e.running = false
			e.follow_pause = maxf(0.0, e.follow_pause - dt)
			return
		e.follow_go = true
	if d <= stop_d:
		e.follow_go = false
		e.moving = false
		e.running = false
		e.follow_pause = R(2.2, 4.4)
		return
	# Walk independently toward a natural spot beside the player (using approach angle, NOT player camera yaw)
	var from_p := ang_to(p, e)
	var slot_a := from_p + side * 0.28
	var gx := p.x + cos(slot_a) * near
	var gy := p.y + sin(slot_a) * near
	e.running = d > near + 36.0
	var walk_spd := (3.1 + p.growth * 0.08) if e.tag == "sibling" else (5.0 + p.growth * 0.06)
	var run_spd := (8.5 + p.growth * 0.12) if e.tag == "sibling" else (20.0 + p.growth * 0.06)
	move_to(e, gx, gy, run_spd if e.running else walk_spd, dt)
# ---- family life: they have their own things to do
func near2(e: Ent, x: float, y: float, r: float) -> bool: return Vector2(x - e.x, y - e.y).length() < r
func spot_near(x: float, y: float, r0: float, r1: float) -> Variant:
	for k in 8:
		var a := rng.randf() * 6.28
		var r := R(r0, r1)
		var s: Variant = find_spot(x + cos(a) * r, y + sin(a) * r, land_t, 4)
		if s != null and not in_water(s.x, s.y): return s
	return null
func set_do(e: Ent, k: String, secs: float, o: Dictionary = {}) -> void:
	e.doing = k
	e.do_t = time + secs
	e.act = ""
	e.nip = null
	e.dpt = null
	for key: String in o: e.set(key, o[key])
func _go_sib(e: Ent, x: float, y: float, v: float, dt: float) -> bool:
	e.act = ""
	e.running = v > 14
	return move_to(e, x, y, v + p.growth * 0.06, dt)
func _go_mom(e: Ent, x: float, y: float, v: float, dt: float) -> bool:
	e.act = ""
	e.running = false
	return move_to(e, x, y, v, dt)
func sib_life(e: Ent, dt: float, d: float) -> void:
	var n := nest_pos()
	var m := find_tag("mother")
	var tr: String = e.nature if e.nature != "" else String(["bold", "gentle", "little"][mini(2, e.slot)])
	var limping := bool(F.get("sib_limp", false)) and e.slot == int(F.get("thief", {}).get("hurt", 0))
	var base: Variant = p if tr == "little" else (n if tr == "gentle" and dist(n, p) < 200 else (m if m != null and dist(m, p) < 260 else p))
	var side := 1.0 if e.slot % 2 else -1.0
	if d > 170 and e.doing != "tag": set_do(e, "tag", R(12, 20))   # you went off: catch up
	if e.doing == "" or time > e.do_t:
		var free: Array[Ent] = []
		for o in all_tag("sibling"):
			if o != e and o.job == "idle" and o.doing != "tussle" and o.state != "fight" and dist(o, e) < 120 and not (play_fight != null and play_fight.s == o): free.append(o)
		var prey: Ent = null
		if not night and not limping:
			for o in ents:
				if not o.dead and not o.hidden and o.sp == "mesodma" and dist(o, e) < (210 if tr == "bold" else 150):
					prey = o
					break
		var w_tag := 4.5 if tr == "little" else (2.4 if tr == "gentle" else 1.5)
		var w_poke := 3.6 if tr == "bold" else (2.2 if tr == "gentle" else 1.8)
		var w_nap := (3.2 if limping else 2.4 if tr == "gentle" else 0.9) if not night else 5.0
		var w_tuss := (2.6 if tr == "bold" else 1.1) if free.size() and not night and not limping else 0.0
		var w_chase := (3.6 if tr == "bold" else 1.4) if prey != null else 0.0
		var k: String = weighted([["tag", 0.4 if night else w_tag], ["poke", 0.0 if night else w_poke], ["nap", w_nap], ["tussle", w_tuss], ["chase", w_chase], ["drink", 2.0 if water_spot != null and e.water < 60 and not night else 0.0]])
		if k == "tussle":
			var o: Ent = pick(free)
			set_do(e, "tussle", R(7, 13), { pal = o })
			set_do(o, "tussle", e.do_t - time, { pal = e })
			say("chirp", e, 0.7)
		elif k == "chase":
			set_do(e, "chase", 10, { prey = prey })
			flee(prey, e, 5, true)
		else: set_do(e, k, R(18, 34) if k == "nap" else 14.0 if k == "drink" else R(10, 20))
	e.water = maxf(0, e.water - dt * 0.12)
	match e.doing:
		"tag":
			follow(e, dt, d, 11 + e.slot * 4 + p_size() * 0.5, side)
			return
		"poke":   # nose about near the family: Bold ranges wider, Gentle stays near the nest
			if e.dpt == null:
				var r0 := 22.0 if tr == "bold" else 6.0
				var r1 := 92.0 if tr == "bold" else (38.0 if tr == "gentle" else 52.0)
				var s: Variant = spot_near(base.x, base.y, r0, r1)
				e.dpt = s if s != null else Vector2(e.x, e.y)
				e.dwell = R(2, 5)
			if not near2(e, e.dpt.x, e.dpt.y, 5):
				_go_sib(e, e.dpt.x, e.dpt.y, 5.0 if limping else 7.0, dt)
				return
			e.moving = false
			e.act = "sniff"
			e.dwell -= dt
			if chance(dt * 0.25): say("sniff", e, 0.4)
			if e.dwell <= 0: e.dpt = null
			return
		"nap":
			var t: Variant = m if m != null and dist(m, p) < 400 else n
			var a := e.slot * 2.1
			var x: float = t.x + cos(a) * 12
			var y: float = t.y + sin(a) * 12
			if not near2(e, x, y, 5):
				_go_sib(e, x, y, 8, dt)
				return
			e.moving = false
			e.act = "rest"
			return
		"drink":
			var ws: Variant = water_spot
			if ws == null:
				set_do(e, "", 0)
				return
			if not near2(e, ws.x, ws.y, 8):
				_go_sib(e, ws.x, ws.y, 9, dt)
				return
			e.moving = false
			e.act = "drink"
			e.water = minf(100, e.water + dt * 10)
			if e.water > 97: set_do(e, "", 0)
			return
		"chase":
			var q: Ent = e.prey
			if q == null or q.dead:
				set_do(e, "", 0)
				return
			var dq := dist(e, q)
			if dq > 200:
				set_do(e, "", 0)
				return
			if dq < contact(e, q) + 1.5:
				q.dead = true
				say("squeak", q, 0.8)
				say("chirp", e, 1)
				var c := carcass(q.x, q.y, Species.ALL.mesodma.meat, "mesodma")
				e.job = "eat"
				e.meal = c
				e.food = maxf(0, e.food - 20)
				set_do(e, "", 0)
				if dist(e, p) < 120 and not F.get("told_sib_hunt", 0):
					F.told_sib_hunt = 1
					toast("Your sibling has caught something.")
				return
			e.act = ""
			e.running = true
			move_to(e, q.x, q.y, 22 + p.growth * 0.06, dt)
			return
		"tussle":
			var o: Ent = e.pal
			if o == null or o.dead or o.doing != "tussle" or o.pal != e or o.job != "idle" or o.head_t > time:
				set_do(e, "", 0)
				return
			var dd := dist(e, o)
			var ring := contact(e, o) + 5
			if e.nip != null:
				e.nip.t += dt
				if e.nip.t > 0.5 and e.nip.t < 0.8:
					var na := ang_to(e, o)
					if can_walk(e, e.x + cos(na) * 30 * dt, e.y + sin(na) * 30 * dt):
						e.x += cos(na) * 30 * dt
						e.y += sin(na) * 30 * dt
					e.moving = true
				if e.nip.t > 0.8:
					e.nip = null
					if dist(e, o) < ring:
						say("chirp", o, 0.6)
						o.hurt_t = time
						var b := ang_to(e, o)
						if can_walk(o, o.x + cos(b) * 4, o.y + sin(b) * 4):
							o.x += cos(b) * 4
							o.y += sin(b) * 4
				else: face(e, o, dt, 10)
				return
			if dd > ring + 8:
				_go_sib(e, o.x, o.y, 16, dt)
				return
			var a := ang_to(o, e) + 0.9 * dt * side
			_go_sib(e, o.x + cos(a) * ring, o.y + sin(a) * ring, 10, dt)
			e.dir += wrap_angle(ang_to(e, o) - e.dir) * minf(1, dt * 8)
			if chance(dt * 0.7): e.nip = { t = 0.0 }
			return
	follow(e, dt, d, 13 + e.slot * 5 + p_size() * 0.5, side)
func mom_life(e: Ent, dt: float, d: float) -> void:
	var n := nest_pos()
	var S: Dictionary = Species.ALL.trex
	var hx := n.x + 24
	var hy := n.y - 12
	if e.doing == "" or time > e.do_t:
		var thirsty: bool = water_spot != null and (water_spot as Vector2).distance_to(n) < 330 and e.water < 55
		var k: String = "rest" if night else weighted([["watch", 3.0], ["patrol", 2.5], ["rest", 1.6], ["tend", 1.4], ["drink", 3.0 if thirsty else 0.0]])
		set_do(e, k, R(25, 40) if k == "patrol" else R(20, 40) if k == "rest" else 30.0 if k == "drink" else R(10, 18))
	e.water = maxf(0, e.water - dt * 0.1)
	match e.doing:
		"watch":
			if not near2(e, hx, hy, 10):
				_go_mom(e, hx, hy, S.speed * 1.4, dt)
				return
			e.moving = false
			e.act = "watch"
			return
		"rest":
			if not near2(e, hx, hy, 10):
				_go_mom(e, hx, hy, S.speed * 1.2, dt)
				return
			e.moving = false
			e.act = "rest"
			if chance(dt * 0.05): say("mother", e, 0.25)
			return
		"tend":
			if not near2(e, n.x + 6, n.y - 6, 12):
				_go_mom(e, n.x + 6, n.y - 6, S.speed, dt)
				return
			e.moving = false
			e.act = "dig"
			face(e, n, dt, 2)
			e.dig_t -= dt
			if e.dig_t <= 0:
				e.dig_t = R(0.8, 1.6)
				ui.burst(n.x, n.y, 0.1, { n = 5, color = "#5c4630", spread = 1.4, up = 1.2, size = 0.08 })
				if dist(e, p) < 200: say("rustle", e, 0.6)
			return
		"patrol":
			if e.dpt == null:
				var s: Variant = spot_near(n.x, n.y, 40, 95)
				e.dpt = s if s != null else Vector2(hx, hy)
				e.dwell = R(3, 7)
				e.pact = "sniff" if chance(0.5) else "watch"
			if not near2(e, e.dpt.x, e.dpt.y, 8):
				_go_mom(e, e.dpt.x, e.dpt.y, S.speed * 0.9, dt)
				return
			e.moving = false
			e.act = e.pact
			e.dwell -= dt
			if chance(dt * 0.15): say("sniff", e, 0.5)
			if e.dwell <= 0: e.dpt = null
			return
		"drink":
			var ws: Variant = water_spot
			if ws == null:
				set_do(e, "", 0)
				return
			if not near2(e, ws.x, ws.y, 12):
				_go_mom(e, ws.x, ws.y, S.speed * 1.5, dt)
				return
			e.moving = false
			e.act = "drink"
			e.water = minf(100, e.water + dt * 6)
			if e.water > 97: set_do(e, "watch", R(8, 14))
			return
	if not near2(e, hx, hy, 10): _go_mom(e, hx, hy, S.speed * 1.4, dt)
	else: face(e, p, dt, 1.5)
func think_sib(e: Ent, dt: float, d: float) -> void:
	e.act = ""
	e.creep = false
	var want: float = p_scale() * [0.98, 0.87, 0.78][mini(2, e.slot)]
	if absf(e.scale - want) > 0.004:
		var k := e.hp / e.max_hp
		e.scale = want
		e.max_hp = Rules.body_hp("trex", want)
		e.hp = e.max_hp * k
	if e.state == "fight":
		fight(e, dt)
		return
	if e.state == "flee":
		e.running = true
		if move_to(e, e.tx, e.ty, 26, dt) or time > e.flee_t: e.state = "wander"
		return
	if carry != null:
		var m: Ent = carry.by
		if dist(e, m) > 34:
			e.running = true
			move_to(e, m.x, m.y, 32, dt)
		else: e.moving = false
		return
	if e.job == "play":
		think_play(e, dt)
		return
	if e.job == "eat":
		kin_eat(e, dt)
		return
	if e.job == "guide":
		if e.dpt == null:
			e.job = "idle"
			return
		var gdest: Vector2 = e.dpt
		var d_goal := Vector2(gdest.x - e.x, gdest.y - e.y).length()
		if d_goal < 10.0:
			e.moving = false
			e.running = false
			e.follow_go = false
			if d > 16.0:
				face(e, p, dt, 4.0)
				if chance(dt * 0.30): say("chirp", e, 0.85)
			else:
				e.act = "sniff"
			return
		# Always wait (or trot back if you got far behind) so you never lose your guide
		if d > 34.0:
			e.follow_go = true
			e.running = false
			move_to(e, p.x, p.y, 4.4 + p.growth * 0.06, dt)
			if chance(dt * 0.35): say("chirp", e, 0.9)
			return
		if d > 16.0 or (e.follow_go and d > 11.0):
			e.follow_go = true
			e.moving = false
			e.running = false
			face(e, p, dt, 4.5)
			if chance(dt * 0.35): say("chirp", e, 0.85)
			return
		e.follow_go = false
		e.running = false
		move_to(e, gdest.x, gdest.y, 3.2 + p.growth * 0.06, dt)
		return
	if e.job == "come":
		if d < 16 + p_size(): e.job = "idle"
		else:
			e.running = true
			move_to(e, p.x, p.y, 26 + p.growth * 0.12, dt)
		return
	if p.eating != null and e.food < HUNGRY and dist(e, p.eating) < 90:
		e.job = "eat"
		e.meal = p.eating
		return
	if e.head_t > time:
		if e.cuddle > time and dist(e, p) > contact(e, p) + 3.5:
			e.running = false
			move_to(e, p.x, p.y, 6.2 + p.growth * 0.08, dt)
		else: face(e, p, dt)
		return
	if p.asleep:
		follow(e, dt, d, 9 + e.slot * 3, 1.0 if e.slot % 2 else -1.0)
		return
	# Gentle sibling checks on you automatically if you are hurt
	if F.stage == 0 and e.nature == "gentle" and p.hp < 75.0 and d < 120.0 and time > e.nuz_t:
		e.nuz_t = time + 55.0
		_start_nuzzle(e, 2.4)
		say("chirp", e, 0.7)
		p.hp = minf(100.0, p.hp + 4.0)
		return
	# Play-stalk curiosity: when you crouch hidden in ferns nearby, sibling pauses and searches for you
	if F.stage == 0 and p.crouch and p.hidden and d < 95.0 and d > 12.0 and play_fight == null:
		e.stalk_play_t = time + 3.5
		e.moving = false
		e.act = "watch"
		return
	if e.stalk_play_t > time:
		e.moving = false
		e.act = "watch"
		return
	# Walking/exploring together ("Explore together" bonding verb)
	if F.stage == 0 and e.escort_t > time:
		var side := 1.0 if e.slot % 2 else -1.0
		var big_near: Ent = null
		for o in ents:
			if not o.dead and not kin(o) and o.sp != "carcass" and size_of(o) > 18.0 and dist(e, o) < 180.0:
				big_near = o
				break
		if big_near != null:
			if e.nature == "gentle":
				e.creep = true
				follow(e, dt, d, 10.0, side)
			else:
				e.moving = false
				face(e, big_near, dt, 4.0)
				if chance(dt * 0.2): say("chirp", e, 0.7)
			return
		follow(e, dt, d, 11.0 + e.slot * 3.5, side)
		if not e.moving and e.follow_pause <= 0.0: e.act = "sniff"
		if chance(dt * 0.05): Story.record_habit(self, "family_bond", 0.08)
		return
	# juveniles drift apart: a little further off each day
	if F.stage == 1 and F.claw and time > sib_roam_t:
		if e.roam == null or time > e.roam_t:
			e.roam_t = time + R(25, 60)
			var back := chance(0.3)
			var a := rng.randf() * 6.28
			var r := 60.0 if back else R(180, 520)
			var s: Variant = find_spot(p.x + cos(a) * r, p.y + sin(a) * r, land_t, 10)
			e.roam = s if s != null else Vector2(e.x, e.y)
		if Vector2(e.roam.x - e.x, e.roam.y - e.y).length() > 10: move_to(e, e.roam.x, e.roam.y, 10, dt)
		else: e.moving = false
		return
	sib_life(e, dt, d)
func think_mother(e: Ent, dt: float, d: float) -> void:
	e.act = ""
	var S: Dictionary = Species.ALL.trex
	var n := nest_pos()
	if carry != null and carry.by == e:
		if time - float(carry.get("t", time)) > 25.0 or e.stuck > 3.0 or move_to(e, carry.to.x, carry.to.y, S.speed * 1.9, dt):
			drop_player()
		return
	if e.state == "fight":
		fight(e, dt)
		return
	if e.state == "flee": e.state = "wander"
	if e.job == "defend": e.job = "idle"
	e.hp = minf(e.max_hp, e.hp + 2 * dt)
	e.scan_t -= dt
	if e.scan_t <= 0:
		e.scan_t = 0.5
		if e.job != "fetch" and e.job != "return" and d < 300:
			var t := worst(190)
			if t != null and chance(0.8):
				say("roar", e, 1)
				defend(e, t)
				return
	match e.job:
		"eat":
			kin_eat(e, dt)
			return
		"come":
			e.running = d > 60
			if d < 42:
				e.job = "idle"
				e.home_t = time + 6
			else: move_to(e, p.x, p.y, S.run * 0.9 if e.running else S.speed, dt)
			return
		"pickup":
			e.running = d > 60
			if d < reach(e) * 0.8 or move_to(e, p.x, p.y, S.run * 0.9 if d > 60 else S.speed * 1.5, dt):
				start_carry(e, water_spot if e.next_job == "water" else Vector2(n.x + 6, n.y + 4))
			return
		"guard":
			face(e, p, dt)
			if p.drinking and p.water < 97: e.job_t = maxf(e.job_t, time + 4)
			if time > e.job_t or d > 200 or p.water > 97:
				e.job = "pickup"
				e.next_job = "nest"
				if d > 60 or not near_water(p.x, p.y, 4): e.job = "idle"
			return
		"guide_water":
			if water_spot == null:
				e.job = "idle"
				return
			var ws: Vector2 = water_spot
			var dw := Vector2(ws.x - e.x, ws.y - e.y).length()
			if dw < 18.0:
				e.moving = false
				e.follow_go = false
				face(e, p, dt, 2.5)
				return
			# If player falls far behind, walk back to fetch them; otherwise wait patiently and rumble
			if d > 46.0:
				e.follow_go = true
				e.running = false
				move_to(e, p.x, p.y, S.speed * 0.85, dt)
				if chance(dt * 0.32): say("mother", e, 0.9)
				return
			if d > 22.0 or (e.follow_go and d > 15.0):
				e.follow_go = true
				e.moving = false
				face(e, p, dt, 3.2)
				if chance(dt * 0.30): say("mother", e, 0.85)
				return
			e.follow_go = false
			e.running = false
			move_to(e, ws.x, ws.y, S.speed * 0.56, dt)
			return
		"guide_home":
			var hx := n.x + 18.0
			var hy := n.y - 10.0
			var dh := Vector2(hx - e.x, hy - e.y).length()
			if dh < 16.0:
				e.moving = false
				e.follow_go = false
				face(e, p, dt, 2.5)
				return
			if d > 46.0:
				e.follow_go = true
				e.running = false
				move_to(e, p.x, p.y, S.speed * 0.85, dt)
				if chance(dt * 0.32): say("mother", e, 0.9)
				return
			if d > 22.0 or (e.follow_go and d > 15.0):
				e.follow_go = true
				e.moving = false
				face(e, p, dt, 3.2)
				if chance(dt * 0.30): say("mother", e, 0.85)
				return
			e.follow_go = false
			e.running = false
			move_to(e, hx, hy, S.speed * 0.56, dt)
			return
		"fetch":
			hunt(e, dt)
			return
		"return":
			if move_to(e, n.x + 12, n.y - 8, S.speed * 2.2, dt) or Vector2(e.x - n.x - 12, e.y - n.y + 8).length() < 22:
				e.carrying = false
				e.job = "idle"
				e.fed_t = time + R(90, 140)   # she stays with you a while, then goes again
				e.food = minf(100, e.food + 40)
				var cx := n.x + 9
				var cy := n.y + 13
				if not biome_at(cx, cy).walk:
					cx = n.x if biome_at(n.x, n.y).walk else e.x
					cy = n.y if biome_at(n.x, n.y).walk else e.y
				carcass(cx, cy, 70, "thesc").known = true
				toast("Your mother has brought food to the nest.")
				say("mother", e, 1)
			return
	var day1_guiding := Story._day1_active(self)
	if not day1_guiding and time > e.fed_t - (45.0 if e.begged or p.food < 40 else 0.0) and not night and not raining():
		var left := near_carcass(n, 120)   # no need while there is plenty left
		if left != null and left.meat > 45 and time < e.fed_t + 60:
			mom_life(e, dt, d)
			return
		start_fetch(e)
		return
	var roam_lim := ROAM_NIGHT if night else Story.day1_roam_limit(self)
	if d > roam_lim and dist(p, n) > roam_lim and time > e.retr_t and d < 1400:
		e.job = "pickup"
		e.next_job = "nest"
		e.retr_t = time + 40
		if d < 900: toast("It is dark. Your mother is coming for you." if night else "You have gone too far. Your mother is coming.")
		return
	if e.head_t > time or e.home_t > time:
		face(e, p, dt)
		return
	mom_life(e, dt, d)
func start_fetch(m: Ent) -> void:
	var a0 := rng.randf() * 6.28
	var pt: Variant = null
	for k in 10:
		var b := a0 + k * 0.7
		var x := m.x + cos(b) * 260
		var y := m.y + sin(b) * 260
		if biome_at(x, y).walk and not in_water(x, y):
			pt = Vector2(x, y)
			break
	if pt == null:
		m.fed_t = time + 30
		return
	off_to_hunt(m, pt)
	toast("Your mother goes to hunt. The nest is unguarded.")
func off_to_hunt(m: Ent, by: Vector2) -> void:   # by: the way she goes first
	m.job = "fetch"
	m.fpt = by
	m.prey = null
	m.job_t = 0
	m.fed_t = time + 95
	m.begged = false
	m.carrying = false
	m.creep = false
## Her hunt, from beginning to end: out over the land, along the wind to something she can catch, low and slow for the last
## stretch, a rush, a few mouthfuls for herself, and the rest goes home to you. You can follow her and watch.
func hunt(e: Ent, dt: float) -> void:
	var S: Dictionary = Species.ALL.trex
	e.creep = false
	e.running = false
	if e.job_t > 0:   # over the kill
		e.moving = false
		e.act = "feed"
		if time < e.job_t: return
		e.job = "return"
		e.job_t = 0
		e.prey = null
		e.carrying = true
		return
	if e.fpt != null:
		if e.hunt_end <= 0: e.hunt_end = time + 110
		if move_to(e, e.fpt.x, e.fpt.y, S.speed * 2.4, dt) or e.stuck > 3: e.fpt = null
		return
	if e.prey == null or e.prey.dead:
		var n := nest_pos()
		var best := 1e9
		e.prey = null
		for o in ents:
			if o.dead or not (o.sp in ["thesc", "pachy"] or (o.sp == "edmonto" and o.calf)): continue
			var home := Vector2(o.x, o.y).distance_to(n)
			var far := dist(o, e)
			if home < 300 or home > 1500 or far > 1300: continue
			if far + home * .4 < best:
				best = far + home * .4
				e.prey = o
	var q := e.prey
	if q == null or time > e.hunt_end:   # nothing doing: she comes back with what she can find
		_her_kill(e, null)
		return
	var d := dist(e, q)
	if d < reach(e) * .55 + size_of(q) * .3:
		say("bite", e, 1)
		_her_kill(e, q)
	elif d < 95 or e.chase > time:
		if e.chase <= time:
			e.chase = time + 9
			say("growl", e, 1)
			if q.state != "fight": flee(q, e, 7)
		e.running = true
		move_to(e, q.x, q.y, 46.0, dt)   # faster than she could keep up, for these few seconds
	elif d < 210:
		e.creep = true
		move_to(e, q.x, q.y, S.speed * 1.7, dt)
	else: move_to(e, q.x, q.y, S.speed * 2.6, dt)
	if e.stuck > 4:
		q.calm = time + 20
		e.prey = null
		e.stuck = 0
		e.hunt_end -= 30
func _her_kill(e: Ent, q: Ent) -> void:
	if q != null:
		var body := kill(q, e)
		if body != null: body.dead = true   # it goes home in her jaws
		e.food = minf(100, e.food + 25)
	e.hunt_end = 0
	e.chase = 0
	e.job_t = time + R(9, 15)
	if not F.get("first_hunt", false):   # the first time she is gone long enough for something to find the nest
		F.first_hunt = true
		e.job_t = maxf(e.job_t, float(F.get("out_t", 0.0)) + Thief.WAITS + 14)
func start_carry(m: Ent, to: Variant) -> void:
	if to == null:
		m.job = "idle"
		return
	m.job = "carry"
	m.stuck = 0.0
	carry = { by = m, to = to, t = time }
	time_scale = 3
	p.crouch = false
	p.eating = null
	p.drinking = false
	p.busy = null
	end_play()
	ui.play("mother", 0, 0.5)
	if not F.get("carried", 0):
		F.carried = 1
		log_event("Your mother carried you in her jaws.", true)
func drop_player() -> void:
	if carry == null: return
	var m: Ent = carry.by
	var x := m.x + cos(m.dir) * 16
	var y := m.y + sin(m.dir) * 16
	if biome_at(x, y).walk:
		p.x = x
		p.y = y
	elif biome_at(m.x, m.y).walk:
		p.x = m.x
		p.y = m.y
	elif not biome_at(p.x, p.y).walk:
		var safe: Variant = find_spot(m.x, m.y, land_t, 20, 1)
		var pos: Vector2 = safe if safe != null else nest_pos()
		p.x = pos.x
		p.y = pos.y
	carry = null
	time_scale = 1
	m.stuck = 0.0
	if not m.dead:
		m.job = "guard" if m.next_job == "water" else "idle"
		m.job_t = time + 28
		m.retr_t = time + 20
		if m.next_job == "water": toast("She stands over you while you drink.")

# ---- females, rivals, a mate
func think_female(e: Ent, dt: float, d: float) -> void:
	var S: Dictionary = Species.ALL.trex
	var st: int = F.stage
	e.pt -= dt
	if st < 2:
		if e.pt <= 0:
			e.pt = 0.25
			perceive(e, d, 0.25)
		if e.state == "fight": return
		if e.mood > 0:
			face(e, p, dt, 3)
			return
	else:
		if d < 420 and not e.met:
			e.met = true
			toast("A female. Call to her (%s)." % ui.key_name("food"))
			if chance(0.75):
				var a := rng.randf() * 6.28
				var s: Variant = find_spot(e.x + cos(a) * 240, e.y + sin(a) * 240, land_t, 12)
				var m: Ent = spawn_male(s, { scale = clampf(p_scale() * R(0.88, 1.1), 0.6, 1.08) }) if s != null else null
				if m != null:
					m.court = e
					m.calm = 0
					later.append([7.0, _rival_arrives.bind(m)])
		if e.rival >= 100:
			var m: Ent = null
			for o in all_tag("male"):
				if o.court == e:
					m = o
					break
			for o: Ent in [e, m]:
				if o != null:
					o.state = "leave"
					o.slow = true
					o.court = null
					o.mood = 0
			toast("She has chosen the other male. They walk away together.")
			return
		e.interest = maxf(0, e.interest - dt * 0.25)
		if e.head_t > time:
			face(e, p, dt)
			return
		if e.interest > 25 and d < 300:
			if d > contact(e, p) + 12: move_to(e, p.x, p.y, S.speed * 1.3, dt)
			else: face(e, p, dt)
			return
	e.wait -= dt
	if e.wait > 0:
		e.moving = false
		return
	if move_to(e, e.tx, e.ty, S.speed * 0.8, dt):
		e.wait = R(3, 8)
		pick_wander(e, 140)
func _rival_arrives(m: Ent) -> void:
	if not m.dead and m.court != null:
		toast("Another male has found her too.")
		say("boom", m, 1)
func think_suitor(e: Ent, dt: float, d: float) -> void:   # a rival courting the same female
	var f: Ent = e.court
	if f == null or f.dead or f.tag != "female" or f.state == "leave":
		e.court = null
		return
	var df := dist(e, f)
	var dp := dist(p, f)
	if df > 40:
		e.running = df > 120
		move_to(e, f.x, f.y, Species.ALL.trex.run * 0.6 if e.running else 9.0, dt)
	elif d < 150: face(e, p, dt)
	else: face(e, f, dt)
	if df < 120:
		f.rival += dt * 1.1
		e.call_t -= dt
		if e.call_t <= 0:
			e.call_t = R(5, 9)
			say("croon", e, 1)
			e.head_t = time + 1
	if dp < 120 and d < 175:
		e.fuse += dt
		e.mood = 2
		if chance(dt * 0.5): say("roar", e, 1)
		if e.fuse > 6 * e.nerve:
			e.fuse = 0
			aggro(e, p, 60)
	else:
		e.fuse = maxf(0, e.fuse - dt * 0.5)
		e.mood = 0
func woo(e: Ent, n: float) -> void:
	var rival_near := false
	for m in all_tag("male"):
		if m.court == e and m.state != "flee" and dist(m, e) < 130: rival_near = true
	if rival_near:
		n *= 0.35
		if not F.get("told_rival", 0):
			F.told_rival = 1
			toast("She is watching both of you. Drive the other male off.")
	if near_carcass(e, 80) != null: n *= 1.6
	e.interest += n
	e.head_t = time + 1.8
	later.append([0.7, say.bind("croon", e, 1.0)])
	if e.interest >= 100:
		e.tag = "mate"
		_index_dirty = true
		e.job = "idle"
		e.state = "wander"
		e.food = 60
		F.has_mate = 1
		raid_t = time + 80
		for m in all_tag("male"):
			if m.court == e: m.court = null
		log_event("Found a mate on day %d." % day(), true)
		goal_add("mate")
		later.append([5.0, _mate_follows])
	elif e.interest >= 80.0 and e.woo_tier < 2:
		e.woo_tier = 2
		toast("She draws close, answering your call.")
	elif e.interest >= 50.0 and e.woo_tier < 1:
		e.woo_tier = 1
		toast("She lingers, listening to you.")
func _mate_follows() -> void:
	toast("She follows you to your nest." if F.get("home") != null else "She follows you. Find soft ground away from water and scrape out a nest.")
func think_mate(e: Ent, dt: float, d: float) -> void:
	var h: Variant = F.get("home")
	var S: Dictionary = Species.ALL.trex
	if e.state == "fight":
		fight(e, dt)
		return
	if e.state == "flee":
		e.running = true
		if move_to(e, e.tx, e.ty, S.run * 0.8, dt) or time > e.flee_t: e.state = "wander"
		return
	if e.job == "eat":
		kin_eat(e, dt)
		return
	if e.job == "defend": e.job = "idle"
	e.scan_t -= dt
	if e.scan_t <= 0:
		e.scan_t = 0.6
		var t := worst(150, e)
		if t != null:
			defend(e, t)
			return
		if e.food < HUNGRY:
			var c := near_carcass(e, 90)
			if c != null:
				e.job = "eat"
				e.meal = c
				return
	if e.head_t > time:
		face(e, p, dt)
		return
	if e.job == "come":
		if d < contact(e, p) + 14: e.job = "idle"
		else:
			e.running = d > 80
			move_to(e, p.x, p.y, S.run * 0.7 if e.running else 10.0, dt)
		return
	if h != null and (F.get("clutch", 0) or F.get("chicks", 0)):
		var a := time * 0.02 + e.id
		var x: float = h.x + cos(a) * 34
		var y: float = h.y + sin(a) * 34
		if Vector2(x - e.x, y - e.y).length() > 14: move_to(e, x, y, 8, dt)
		else: e.moving = false
		return
	follow(e, dt, d, contact(e, p) + 16, 1)
func think_chick(e: Ent, dt: float, d: float) -> void:
	var h: Variant = F.get("home") if F.get("home") != null else Vector2(p.x, p.y)
	e.scale = minf(0.24, e.scale + dt * 0.00012)
	e.max_hp = Rules.body_hp("trex", e.scale)
	e.hp = minf(e.hp, e.max_hp)
	if e.state == "fight":
		e.state = "wander"
		e.target = null
	if e.state == "flee":
		e.running = true
		if move_to(e, e.tx, e.ty, 15, dt) or time > e.flee_t: e.state = "wander"
		return
	if e.food <= 0:
		e.hp -= dt * 0.25
		e.hurt_t = time
		if e.hp <= 0:
			kill(e)
			toast("One of your young has starved.")
			return
	if e.job == "eat":
		kin_eat(e, dt)
		return
	e.scan_t -= dt
	if e.scan_t <= 0:
		e.scan_t = 0.5
		var t := worst(70, e)
		if t != null:
			flee(e, t, 2, true)
			say("chirp", e, 1)
			return
		if e.food < 88:
			var c := near_carcass(e, 70)
			if c != null:
				e.job = "eat"
				e.meal = c
				return
	if e.food < 30 and chance(dt * 0.12): say("chirp", e, 0.8)
	var by_you: bool = d < 90 and Vector2(p.x - h.x, p.y - h.y).length() < 90
	var cx: float = p.x if by_you else h.x
	var cy: float = p.y if by_you else h.y
	e.wait -= dt
	if e.wait <= 0:
		e.wait = R(2, 6)
		var a := rng.randf() * 6.28
		var r := R(8, 30) + (p_size() * 0.4 if by_you else 0.0)
		e.tx = cx + cos(a) * r
		e.ty = cy + sin(a) * r
	move_to(e, e.tx, e.ty, 5, dt)
# ---- something comes for your family. If you are not there, they face it alone.
func family_home() -> Variant:
	if F.get("home") != null: return F.home
	var m := find_tag("mate")
	return m if m != null else p
func start_raid(kind: String = "") -> void:
	var h: Variant = family_home()
	if raid_now != null: return
	var a := rng.randf() * 6.28
	var s: Variant = find_spot(h.x + cos(a) * 290, h.y + sin(a) * 290, land_t, 14)
	if s == null: return
	if kind == "": kind = weighted([["raptor", 4.0], ["male", 3.0], ["trood", 2.0]]) if F.stage == 3 else weighted([["male", 4.0], ["raptor", 3.0]])
	var g: Array[Ent] = []
	if kind == "male":
		var m := spawn_male(s, { scale = clampf(p_scale() * R(0.9, 1.06), 0.7, 1.1) })
		if m != null: g.append(m)
	else: g = spawn_group(kind, null, 0, s, 4 if kind == "raptor" else 2)
	for o in g:
		o.raid = true
		o.state = "raid"
		o.calm = 0
	raid_now = { g = g, t = time, near = false }
	var far := Vector2(p.x - h.x, p.y - h.y).length() > 200
	var why := { male = "Another male is coming for your family.", raptor = "Raptors are circling your family.", trood = "Something small is creeping toward your young." }
	toast("Your family is calling. Something is at the nest." if far else str(why[kind]))
	ui.play("cry", pan_for(h)[0], 0.9)
	quiet = 0
func raid_prey(e: Ent) -> Ent:
	var best: Ent = null
	var bd := INF
	for o in ents:
		if not o.dead and (o.tag == "chick" or o.tag == "mate"):
			var q := dist(o, e) * (0.7 if o.tag == "chick" else 1.0)
			if q < bd:
				bd = q
				best = o
	return best
func think_raid(e: Ent, dt: float, d: float) -> void:
	var t := raid_prey(e)
	var S: Dictionary = e.S
	if t == null:
		e.state = "leave"
		return
	e.after = "raid"
	if d < 70 and d < dist(e, t) * 1.2 and chance(dt * 1.2):
		aggro(e, p, 40)
		return
	if dist(e, t) < 60:
		aggro(e, t, 40)
		return
	e.running = true
	move_to(e, t.x, t.y, S.run * 0.55, dt)
func raid_tick() -> void:
	if raid_now == null: return
	var r: Dictionary = raid_now
	var h: Variant = family_home()
	if Vector2(p.x - h.x, p.y - h.y).length() < 260: r.near = true
	var live := 0
	for o: Ent in r.g:
		if not o.dead and o.state != "leave" and o.state != "flee" and not (o.calm > time): live += 1
	if live and time - r.t < 150: return
	for o: Ent in r.g:
		if not o.dead:
			o.raid = false
			o.state = "leave"
	raid_now = null
	raid_t = time + R(75, 130)
	if find_tag("mate") == null and all_tag("chick").is_empty(): return
	if not r.near:
		toast("It is over. You were not there.")
		return
	toast("They are gone. Your family is safe.")
	goal_add("defend" if F.stage == 3 else "protect")

# =============== calls ===============
func call_out() -> void:
	if mode != "play" or carry != null or time < call_cd: return
	if p.asleep: wake()
	call_cd = time + 2.5
	punch = 0.5
	noise_t = time + 20
	if F.stage < 2: call_help()
	else: threaten()
func call_help() -> void:
	var st: int = F.stage
	ui.play("cry", 0, 1)
	later.append([0.35, ui.play.bind("cry", 0.0, 0.8, false)])
	if chance(0.3 if night else 0.12): quiet += 25
	var list: Array[Ent] = []
	for o in ents:
		if not o.dead and o.state != "leave" and o.state != "fight" and ((o.tag == "mother" and dist(o, p) < EARSHOT) or (o.tag == "sibling" and dist(o, p) < (240 if st else 600))): list.append(o)
	list.sort_custom(func(a: Ent, b: Ent) -> bool: return dist(a, p) < dist(b, p))
	if list.is_empty():
		if F.get("mother_dead", false) == false and find_tag("mother") != null: toast("She is too far away to hear you.")
		else: toast("Nobody answers.")
		return
	var k := list[0]
	for o in list:   # your mother before any brother or sister, if she can hear you
		if o.tag == "mother": k = o
	if st == 0 and k.tag != "mother" and find_tag("mother") != null: toast("She is too far away to hear you.")
	if play_fight != null and play_fight.s == k: end_play()
	later.append([0.6, say.bind("mother" if k.tag == "mother" else "chirp", k, 1.0)])
	k.meal = null
	k.head_t = 0
	k.fpt = null
	k.prey = null
	k.creep = false
	k.job_t = 0
	k.hunt_end = 0
	var t := worst(320)
	if t == null:
		for o in ents:
			if not o.dead and (o.sp == "raptor" or o.sp == "trood" or o.tag == "male") and dist(o, p) < 170:
				t = o
				break
	if t != null:
		k.job = "defend"
		defend(k, t)
		if k.tag == "mother":
			later.append([0.7, say.bind("roar", k, 1.0)])
			k.fight_end = time + 45   # it may take her a while to get here
		if k.tag == "sibling":
			for s in list:
				if s != k and s.tag == "sibling" and dist(s, p) < 120: defend(s, t)
	else: k.job = "come"
## subadults and adults do not ask for help
func threaten() -> void:
	ui.play("roar", 0, 1)
	ui.play("boom", 0, 1)
	shake = maxf(shake, 0.5)
	p.sta = maxf(0, p.sta - 12)
	ui.burst(p.x, p.y, 0.2, { n = 12, color = "#8a7a5a", spread = 2.4, up = 0.8, size = 0.08 })
	call_cd = time + 4
	var n_ents := ents.size()
	for i in n_ents:
		var e: Ent = ents[i]
		if e.dead or e.sp == "carcass" or kin(e) or swims(e) or e.state == "leave": continue
		var d := dist(e, p)
		if d > 300: continue
		if e.g and not e.leader:
			var lead_near := false
			for o in group_of(e):
				if o.leader and dist(o, p) < 300: lead_near = true
			if lead_near: continue
		if e.tag == "female":
			e.head_t = time + 2
			continue
		if e.tag == "male":   # a contest: who looks stronger?
			var mine: float = p_scale() * (0.35 + 0.65 * p.hp / 100) * (0.7 if p.winded else 1.0) * R(0.82, 1.22) + F.get("males_beaten", 0) * 0.02
			var his: float = e.scale * (0.35 + 0.65 * e.hp / e.max_hp) * R(0.82, 1.22) * (1.5 if e.hp > e.max_hp * 0.72 else 1.0)
			e.head_t = time + 1
			if mine > his:
				toast("He backs down.")
				e.court = null
				e.state = "leave"
				e.target = null
				e.mv = null
				e.mood = 0
				F.males_beaten = F.get("males_beaten", 0) + 1
				say("growl", e, 0.6)
			else:
				if e.state != "fight": toast("He answers the threat.")
				say("roar", e, 1)
				aggro(e, p, 60)
			continue
		var r := p_size() / size_of(e)
		if e.sp == "trike" or e.sp == "ankylo":
			if d < 170:
				if r > 1.25 and e.hp < e.max_hp * 0.7 and chance(0.6):
					flee(e, p, 7)
					soothe(e, 40)
				else: aggro(e, p, 25)
			continue
		if r > 1.1 * (1.6 if e.sp == "raptor" else 1.0) or chance(0.3):
			flee(e, p, 8)
			if e.S.diet == "meat": soothe(e, 60)
## second call: food when you are a baby, a mate when you are grown. In between there is nobody to feed.
func call2() -> void:
	if mode != "play" or carry != null or time < call_cd: return
	var st: int = F.stage
	if st == 1:
		if time > not_yet:
			not_yet = time + 6
			toast("There is nobody to share food with any more.")
		return
	var share_c: Ent = null
	if st == 0:
		share_c = near_carcass(p, 120)
		if share_c == null:
			toast("There is no food here to share.")
			return
	if p.asleep: wake()
	call_cd = time + 2.6
	punch = 0.4
	if st == 0:
		var c := share_c
		for t0: float in [0.0, 0.26, 0.52]:
			later.append([t0, ui.play.bind("chirp", 0.0, 0.8, false)])
		var k: Ent = null
		var bd := 900.0
		for o in ents:
			if not o.dead and (o.tag == "mother" or o.tag == "sibling") and o.state != "fight" and o.state != "leave":
				var dd := dist(o, p)
				if dd < bd:
					bd = dd
					k = o
		if k == null:
			toast("Nobody answers.")
			return
		if k.food < HUNGRY:
			later.append([0.6, say.bind("mother" if k.tag == "mother" else "chirp", k, 1.0)])
			k.job = "eat"
			k.meal = c
		else:
			k.head_t = time + 1.6
			toast(("Your mother" if k.tag == "mother" else "Your sibling") + " is not hungry.")
		return
	ui.play("croon", 0, 1)
	var mate := find_tag("mate")
	if mate != null:
		if dist(mate, p) < 900:
			later.append([0.7, say.bind("croon", mate, 1.0)])
			if mate.state != "fight": mate.job = "come"
		for c in all_tag("chick"):
			if dist(c, p) < 200:
				c.tx = p.x
				c.ty = p.y
				c.wait = 6
		return
	var f: Ent = null
	var fd := 320.0
	for o in all_tag("female"):
		if o.state != "leave" and dist(o, p) < fd:
			fd = dist(o, p)
			f = o
	if f != null:
		woo(f, 13.0 + (5.0 if f.interest > 25 else 0.0))
		return
	var q: Ent = null
	var qd := INF
	for o in all_tag("female"):
		if dist(o, p) < qd:
			qd = dist(o, p)
			q = o
	if q != null and qd < 1000:
		later.append([1.2, say.bind("croon", q, 1.0)])
		q.tx = p.x
		q.ty = p.y
		q.wait = 0
		toast("Far away, something answers.")
	else: toast("Nothing answers. Sniff for a female.")
	if chance(0.25): quiet += 30

# =============== nest, meat, marks: actions that take a moment ===============
func act_busy(dur: float, tick_fn: Callable, done: Callable) -> void:
	p.busy = { t = 0.0, dur = dur, tick = tick_fn, done = done }
	p.eating = null
	p.drinking = false
	p.crouch = false
func scratch() -> Callable:
	var n := [0.0]   # an array, so the closure can change it
	return func(dt: float) -> void:
		n[0] -= dt
		if n[0] <= 0:
			n[0] = 0.38
			roll = 0.07 * (-1 if chance(0.5) else 1)
			punch = 0.3
			ui.play("rustle", 0, 0.7)
			ui.burst(p.x + cos(p.yaw) * p_size() * 0.3, p.y + sin(p.yaw) * p_size() * 0.3, 0.1, { n = 8, color = "#5c4630", spread = 1.2, up = 1.4, size = 0.08 })
func soft_ground() -> bool:
	var k: String = biome_at(p.x, p.y).k
	return (k == "fern" or k == "forest" or k == "flats") and not near_water(p.x, p.y, 3)
func scrape() -> void: act_busy(2, scratch(), _scrape_done)
func _scrape_done() -> void:
	if F.get("scrape") == null: F.scrape = { x = p.x + cos(p.yaw) * p_size() * 0.35, y = p.y + sin(p.yaw) * p_size() * 0.35, n = 0 }
	F.scrape.n += 1
	goal_add("nest")
	if F.scrape.n >= 3:
		F.home = Vector2(F.scrape.x, F.scrape.y)
		F.scrape = null
		log_event("Made a nest on day %d." % day(), true)
	ui.built()
func lay_eggs() -> void: act_busy(4.5, Callable(), _lay_done)
func _lay_done() -> void:
	F.clutch = 3
	ui.built()
	log_event("Three eggs in your nest, on day %d." % day(), true)
	if F.stage == 2: goal_add("young")
	toast("She lays three eggs. Things will come for them.")
	raid_t = minf(raid_t, time + 45)
	F.hatch_t = time + 100
func take_meat(c: Ent) -> void:
	var n := minf(45, c.meat)
	c.meat -= n
	if c.meat < 1: c.dead = true
	p.meat = n
	p.meat_sp = c.of.get("sp", "edmonto")
	ui.play("bite", 0, 0.8)
	toast("You carry the meat in your jaws. Take it to your young.")
func drop_meat() -> void:
	if not p.meat: return
	var dx := p.x + cos(p.yaw) * 10
	var dy := p.y + sin(p.yaw) * 10
	if not biome_at(dx, dy).walk:
		dx = p.x
		dy = p.y
	carcass(dx, dy, p.meat, p.meat_sp).known = true
	p.meat = 0
func nest_tag() -> bool: return dist(p, nest_pos()) < 36
func in_safe_nest() -> bool:
	var h: Variant = F.get("home")
	return (F.stage == 0 and nest_tag()) or (h != null and Vector2(h.x - p.x, h.y - p.y).length() < 48.0)
func can_sleep_now() -> bool:
	var sleep_time := night or frac() >= 0.73
	return sleep_time and in_safe_nest() and not in_fight() and play_fight == null
func go_sleep() -> void:
	p.asleep = true
	p.sleep_t = 0.0
	time_scale = 1
	p.crouch = false
	p.eating = null
	p.drinking = false
	quiet = 0.0
	var m := find_tag("mother")
	if m != null and m.job == "pickup" and nest_tag():
		m.job = "idle"
func _finish_sleep_to_morning() -> void:
	var f := frac()
	var target_day := day() + (1 if f >= 0.22 else 0)
	var target_time := float(target_day - 1) * DAY + DAY * 0.235
	var slept := maxf(10.0, target_time - time)
	time = target_time
	night = false
	var st := stage()
	if st == 0 and nest_tag():
		goal_add("night")
	# Gentle overnight metabolism and rest recovery
	var S: Dictionary = Rules.STAGE[st]
	if p.food > 18.0: p.food = maxf(18.0, p.food - slept * HUNGER * float(S.hunger) * 0.14)
	if p.water > 18.0: p.water = maxf(18.0, p.water - slept * THIRST * 0.14)
	p.sta = 100.0
	p.winded = false
	for k: String in p.cond.keys():
		p.cond[k] -= slept * 0.5
		if p.cond[k] <= 0.0: end_cond(k)
	if p.food > 15.0 and p.water > 15.0 and not has("infection") and not has("poison"):
		p.hp = minf(100.0, p.hp + 28.0)
	p.sleep_t = 0.0
	wake()
	var dnow := day()
	if dnow != last_day:
		last_day = dnow
		if st == 0: Story.on_dawn(self, dnow)
		else: toast("Day %d" % dnow)
	else:
		toast("Morning.")
	ui.dawn(dnow)

# =============== what you can do right now: the buttons that show up when you are close enough ===============
func name_of(e: Ent) -> String:
	match e.tag:
		"mother": return "your mother"
		"sibling": return "your sibling"
		"mate": return "your mate"
		"chick": return "your young"
		"male": return "the male"
		"female": return "the female"
	return "the " + str(e.S.name)
func is_hostile(e: Ent) -> bool:
	return e.state == "confront" or e.mood > 1 or (e.state == "fight" and e.target == p)
func _press(out: Array[Dictionary], label: String, fn: Callable, k: String = "interact") -> void:
	out.append({ k = k, label = label, act = fn })
func interact_reach(e: Ent) -> float:
	if e.sp == "carcass":
		return 3.5 + 3.0 + sqrt(e.max_meat) * 0.30 + p_size() * 0.32
	return 3.5 + e.S.sz * e.scale * 0.44 + p_size() * 0.35
## Each entry: { k: the button ("interact", "bite" or "carry"), label, act: Callable }
func verbs() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var st: int = F.stage
	if carry != null or p.asleep or p.busy != null: return out
	# what you are looking at, with a longer arm only for things sizing you up
	var best: Ent = null
	var bs := 1e9
	var keep := 1e9
	for e in ents:
		if e.dead or e.hidden: continue
		var dx := e.x - p.x
		var dy := e.y - p.y
		if dx * dx + dy * dy > 180.0 * 180.0: continue
		var hostile := is_hostile(e)
		var d := sqrt(dx * dx + dy * dy)
		var base_r := reach(e) if (hostile or e.sp == "carcass" and p.eating == e) else interact_reach(e)
		var r := base_r * (1.2 if e.sp != "carcass" and size_of(e) < 6 else 1.0) + (50.0 if hostile else 10.0 if Rules.WARY.has(e.sp) and not kin(e) else 0.0)
		if d > r: continue
		var a := face_angle(e)
		if a > (1.05 if p.third_person else 0.72) and d > 6.0: continue
		var s := d + a * 26 - (20.0 if hostile else 0.0)
		if e == look_e: keep = s
		if s < bs:
			bs = s
			best = e
	if keep < 1e9 and keep < bs + 18: best = look_e   # stay on the same animal (if it is still in reach) unless another is clearly nearer the middle of your view
	look_e = best
	var spot: Variant = null
	if st == 0:
		for s in spots:
			if not s.done and dist(s, p) < 9.5:
				spot = s
				break
	var mark: Variant = null
	if st == 3:
		for s in marks:
			if not s.done and dist(s, p) < 22:
				mark = s
				break
	var h: Variant = F.get("home")
	var at_home: bool = h != null and Vector2(h.x - p.x, h.y - p.y).length() < 48
	if p.meat:
		var young: Ent = null
		for c in all_tag("chick"):
			if dist(c, p) < 48:
				young = c
				break
		if at_home or young != null: _press(out, "Feed your young", _feed_young.bind(young))
		else: _press(out, "Put the meat down", drop_meat)
		return out
	if best != null and best.sp == "carcass":
		var eater: Ent = null
		for o in ents:
			if not o.dead and o.state == "eat" and o.meal == best and dist(o, best) < 50 and not kin(o):
				eater = o
				break
		var nm: String = "your mother's body" if best.label == "Your mother" else "the " + ("rotten " if rotten(best) else "") + best.label.trim_suffix(" carcass")
		_press(out, "Stop eating" if p.eating == best else ("Steal from " if eater != null else "Eat ") + nm, _eat_toggle.bind(best, eater))
		if st == 0 and p.eating != best and best.meat > 4:
			var hungry_sib := _hungriest_sib_near(best, 130.0)
			if hungry_sib != null:
				_press(out, "Let your sibling eat first", _share_food.bind(best, hungry_sib), "carry")
		if st == 3 and F.get("chicks", 0) and best.meat > 10: _press(out, "Carry meat to your young", take_meat.bind(best), "carry")
		return out
	if at_water_edge(p.x, p.y) and (best == null or (kin(best) and play_fight == null)):
		_press(out, "Stop drinking" if p.drinking else "Drink", _drink_toggle)
		return out
	# At dusk/night inside the nest, "Sleep until morning" takes priority over family prompts so a sibling never hijacks Sleep
	if can_sleep_now():
		_press(out, "Sleep until morning", go_sleep)
		if best != null and kin(best):
			if best.tag == "sibling": _press(out, "Nuzzle your sibling", nuzzle.bind(best), "carry")
			elif best.tag == "mother": _press(out, "Nuzzle your mother", _nuzzle_mother.bind(best), "carry")
			elif best.tag == "mate": _press(out, "Nuzzle your mate", _nuzzle_mate.bind(best), "carry")
			elif best.tag == "chick": _press(out, "Nuzzle your young", _nuzzle_chick.bind(best), "carry")
		return out
	if spot != null:
		_press(out, "Sniff this", _sniff_spot.bind(spot))
		return out
	if best != null:
		var e := best
		var hostile := is_hostile(e)
		if e.tag == "mother":
			if p.water < 55 and water_spot != null and not near_water(p.x, p.y, 4): _press(out, "Ask to go to water", _ask_water.bind(e))
			elif p.food < 72 and time > e.fed_t and near_carcass(nest_pos(), 120) == null: _press(out, "Beg for food", _beg.bind(e))
			elif not F.sibs and F.goals.get("play", 0) < 3 and time > e.tired_t: _press(out, "Play with your mother", _play_mother.bind(e))
			else: _press(out, "Nuzzle your mother", _nuzzle_mother.bind(e))
		elif e.tag == "sibling":
			if play_fight == null and e.state != "fight":
				if st == 0 and p.crouch and not night:
					_press(out, "Play-pounce!", _play_pounce.bind(e))
				elif time > e.tired_t and not night and frac() < 0.73: _press(out, "Play fight", start_play.bind(e))
				else: _press(out, "Nuzzle your sibling", nuzzle.bind(e))
				if st == 0:
					_press(out, "Stay near the nest" if e.escort_t > time else "Explore together", _toggle_escort.bind(e), "carry")
			elif play_fight != null: _press(out, "Nip", attack.bind("bite"), "bite")
		elif e.tag == "chick": _press(out, "Nuzzle your young", _nuzzle_chick.bind(e))
		elif e.tag == "mate":
			if h != null and at_home and not F.get("clutch", 0) and not F.get("chicks", 0) and time > F.get("hatch_t", 0.0): _press(out, "Nest with her", lay_eggs)
			elif h == null and soft_ground() and (F.get("scrape") == null or dist(F.scrape, p) < 45):
				_press(out, ("Scrape deeper (%d of 3)" % F.scrape.n) if F.get("scrape") != null else "Scrape out a nest here", scrape)
			else: _press(out, "Nuzzle your mate", _nuzzle_mate.bind(e))
		elif e.tag == "female" and st >= 2 and not hostile: _press(out, "Nuzzle her", _nuzzle_female.bind(e))
		elif hostile and e.state != "fight":
			_press(out, "Stare it down", stare_down.bind(e))
			_press(out, "Attack", attack.bind("bite"), "bite")
		elif hostile:
			if F.get("hits", 0) < 8: _press(out, "Attack", attack.bind("bite"), "bite")
			else: return out
		elif Rules.WARY.has(e.sp) and e.sp != "trex" and size_of(e) > p_size() * 0.7:
			_press(out, "Let it smell you", greet.bind(e))
			_press(out, "Attack", attack.bind("bite"), "bite")
		else: _press(out, ("Snap at " if swims(e) and e.sp != "croc" else "Attack ") + name_of(e), attack.bind("bite"), "bite")
		if out.size(): return out
	var mate := find_tag("mate")
	if st >= 2 and mate != null and h == null and dist(mate, p) < 170:
		if soft_ground() and (F.get("scrape") == null or dist(F.scrape, p) < 45):
			_press(out, ("Scrape deeper (%d of 3)" % F.scrape.n) if F.get("scrape") != null else "Scrape out a nest here", scrape)
			return out
	if mark != null:
		_press(out, "Mark this ground", _mark.bind(mark))
		return out
	if at_home and mate != null and not F.get("clutch", 0) and not F.get("chicks", 0) and dist(mate, p) < 90 and time > F.get("hatch_t", 0.0):
		_press(out, "Nest with her", lay_eggs)
		return out
	if at_water_edge(p.x, p.y):
		_press(out, "Stop drinking" if p.drinking else "Drink", _drink_toggle)
		return out
	return out
func _feed_young(young: Ent) -> void:
	var m := p.meat
	var sp := p.meat_sp
	var at: Variant = young if young != null else F.home
	p.meat = 0
	var dx: float = at.x + 6
	var dy: float = at.y + 10
	if not biome_at(dx, dy).walk:
		dx = at.x if biome_at(at.x, at.y).walk else p.x
		dy = at.y if biome_at(at.x, at.y).walk else p.y
	carcass(dx, dy, m, sp).known = true
	ui.play("bite", 0, 0.6)
	if F.get("chicks", 0): goal_add("feed")
func _eat_toggle(c: Ent, eater: Ent) -> void:
	var was_eating := p.eating == c
	p.eating = null if was_eating else c
	if not was_eating and stage() == 0 and _hungriest_sib_near(c, 70.0) != null:
		Story.record_habit(self, "family_bond", -0.25)
	if eater != null and p.eating != null and chance(0.75): pack(eater, p, 35)
func _hungriest_sib_near(at: Ent, r: float) -> Ent:
	var best: Ent = null
	var low := 88.0
	for s in all_tag("sibling"):
		if s.dead or s.state == "fight" or s.job == "eat" or dist(s, at) > r: continue
		var limping := bool(F.get("sib_limp", false)) and s.slot == int(F.get("thief", {}).get("hurt", 0))
		var eff := s.food - (20.0 if limping else 0.0)
		if eff < low:
			low = eff
			best = s
	return best
func _share_food(c: Ent, sib: Ent) -> void:
	if sib == null or sib.dead or c == null or c.dead: return
	p.eating = null
	F.day1_meal_done = true
	sib.job = "eat"
	sib.meal = c
	sib.share_thanks = true
	sib.bond += 1.5
	Story.record_habit(self, "family_bond", 1.2)
	ui.play("chirp", 0, 0.9)
	toast("You step back and chirp. Your sibling trots over to eat.")
func _toggle_escort(sib: Ent) -> void:
	if sib == null or sib.dead: return
	if sib.escort_t > time:
		sib.escort_t = 0.0
		say("chirp", sib, 0.6)
		toast("Your sibling drifts back toward the nest.")
	else:
		sib.escort_t = time + 180.0
		sib.doing = ""
		sib.bond += 0.8
		Story.record_habit(self, "family_bond", 0.6)
		say("chirp", sib, 0.9)
		toast("Your sibling trots up beside you.")
func _play_pounce(sib: Ent) -> void:
	if sib == null or sib.dead: return
	p.crouch = false
	p.lunge = 0.22
	punch = 0.45
	ui.play("chirp", 0, 1.0)
	ui.play("rustle", 0, 0.7)
	hop_ent(sib, 2.8)
	sib.stalk_play_t = 0.0
	sib.head_t = time + 2.5
	sib.bond += 1.0
	ui.burst(sib.x, sib.y, 0.15, { n = 10, color = "#6e5c40", spread = 0.9, up = 1.0, size = 0.04 })
	Story.record_habit(self, "family_bond", 0.7)
	Story.record_habit(self, "boldness", 0.5)
	goal_add("play")
	toast("You burst from the ferns! Your sibling leaps in surprise.")
func _drink_toggle() -> void: p.drinking = not p.drinking
func _sniff_spot(spot: Dictionary) -> void:
	spot.done = true
	ui.play("sniff", 0, 1)
	punch = 0.3
	toast(spot.text)
	for s in all_tag("sibling"):
		if s.escort_t > time and dist(s, p) < 85.0:
			say("chirp", s, 0.75)
			s.bond += 0.5
			Story.record_habit(self, "family_bond", 0.4)
			break
	goal_add("explore")
func _ask_water(e: Ent) -> void:
	e.job = "pickup"
	e.next_job = "water"
	e.head_t = 0
func _beg(e: Ent) -> void:
	e.begged = true
	ui.play("chirp", 0, 1)
	start_fetch(e)
func _play_mother(e: Ent) -> void: act_busy(2.5, scratch(), _play_mother_done.bind(e))
func _play_mother_done(e: Ent) -> void:
	e.tired_t = time + 25
	goal_add("play")
func _nuzzle_mother(e: Ent) -> void:
	_start_nuzzle(e, 2.3)
	say("mother", e, 0.8)
	if time > e.nuz_t:
		e.nuz_t = time + 40
		p.hp = minf(100, p.hp + 8)
func _nuzzle_chick(e: Ent) -> void:
	_start_nuzzle(e, 1.9)
	say("chirp", e, 0.9)
func _nuzzle_mate(e: Ent) -> void:
	_start_nuzzle(e, 2.3)
	say("croon", e, 0.8)
	ui.play("croon", 0, 0.5)
func _nuzzle_female(e: Ent) -> void:
	if e.interest > 40:
		_start_nuzzle(e, 2.2)
		woo(e, 20)
		return
	say("growl", e, 0.8)
	e.interest = maxf(0, e.interest - 4)
	toast("Too soon. Call to her first.")
	e.head_t = time + 2
func _mark(mark: Dictionary) -> void: act_busy(2, scratch(), _mark_done.bind(mark))
func _mark_done(mark: Dictionary) -> void:
	mark.done = true
	ui.built()
	goal_add("mark")

# =============== tracks and scent ===============
const STEPS := 130
func stride_of(e: Ent) -> float: return maxf(3, e.S.sz * e.scale * 0.32)
func tracks(e: Ent) -> bool: return e.sp != "carcass" and not swims(e)
func step_trail(e: Ent) -> void:
	if not e.moving: return
	if not tracks(e): return
	var S := e.steps
	if S.size():
		var l := S[S.size() - 1]
		var st := stride_of(e)
		if (e.x - l.x) * (e.x - l.x) + (e.y - l.y) * (e.y - l.y) < st * st: return
	S.append(Vector3(e.x, e.y, time))
	if S.size() > STEPS: S.pop_front()
func old_tracks(group: Array[Ent], pos: Vector2) -> void:
	if group.is_empty() or not tracks(group[0]): return
	var L := group[0]
	var S: Dictionary = L.S
	var n := 45 if S.sz < 4 else 105
	var st := stride_of(L)
	var path: Array[Vector3] = []
	var x := pos.x
	var y := pos.y
	var a := rng.randf() * 6.28
	for i in n:
		path.append(Vector3(x, y, time - i * st / float(S.speed) * 1.6))
		a += (rng.randf() - 0.5) * 0.45
		for k in 8:
			var nx := x + cos(a) * st
			var ny := y + sin(a) * st
			if can_walk(L, nx, ny) and not in_water(nx, ny):
				x = nx
				y = ny
				break
			a += 0.8
	path.reverse()
	for e in group:
		var ox := e.x - pos.x
		var oy := e.y - pos.y
		var mine: Array[Vector3] = []
		for q in path:
			if can_walk(e, q.x + ox, q.y + oy): mine.append(Vector3(q.x + ox, q.y + oy, q.z))
		e.steps = mine
## what the tracks under your nose say, while a sniff lasts. print_at is filled in by the view: { x, y, t, e }
func track_at() -> String:
	if not (sniff_t > time) or print_at.is_empty(): return ""
	var best: Variant = null
	var bd := 34 + p_size() * 0.5
	for q in print_at:
		var d := dist(q, p)
		if d > bd or (d > 5 and absf(rel_angle(q)) > 0.35) or q.e.dead: continue
		bd = d
		best = q
	if best == null: return ""
	var e: Ent = best.e
	var n := group_of(e).size()
	var old: float = time - best.t
	var names := { mother = "Your mother", sibling = "Your sibling", mate = "Your mate", chick = "Your young", male = "Male Tyrannosaurus", female = "Female Tyrannosaurus" }
	var s: String = names.get(e.tag, name_of(e).trim_prefix("the "))
	var crowd := ""
	if n > 2: crowd = " pack" if e.S.social == "pack" else " herd"
	return s + crowd + (", just passed" if old < 45 else ", a while ago" if old < 160 else ", long ago")
func scent_of(e: Ent) -> String:
	if e.sp == "carcass": return "food"
	if kin(e): return "kin"
	if e.tag == "female": return "mate" if F.stage >= 2 else "big"
	var S: Dictionary = e.S
	var sz := size_of(e)
	if e.sp == "trex" or e.sp == "croc" or (S.diet == "meat" and sz > 6 and p_size() < sz * 3): return "hunter"
	return "food" if sz <= p_size() * 3 else "big"
const DIRS8: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1), Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1)]
## the shortest way on foot to drinkable water: an array of points, or null
func water_path() -> Variant:
	var t := w.t
	var s := t_idx(p.x, p.y)
	var sx := s % W
	var sy := s / W
	if _wp_from.size() != W * H:
		_wp_from.resize(W * H)
		_wp_stamp.resize(W * H)
		_wp_stamp.fill(0)
		_wp_q.resize(W * H)
		_wp_gen = 0
	_wp_gen += 1
	if _wp_gen <= 0:
		_wp_stamp.fill(0)
		_wp_gen = 1
	var gen := _wp_gen
	var head := 0
	var tail := 1
	_wp_q[0] = s
	_wp_from[s] = s
	_wp_stamp[s] = gen
	const MAX_R2 := 75 * 75
	while head < tail:
		var i := _wp_q[head]
		head += 1
		if BIOME[t[i]].drink:
			var path: Array[Vector2] = []
			var j := i
			while j != s:
				path.append(Vector2((j % W + 0.5) * T, (j / W + 0.5) * T))
				j = _wp_from[j]
			path.reverse()
			return path
		var x := i % W
		var y := i / W
		for dd in DIRS8:
			var X := x + dd.x
			var Y := y + dd.y
			if X < 1 or Y < 1 or X >= W - 1 or Y >= H - 1: continue
			var rdx := X - sx
			var rdy := Y - sy
			if rdx * rdx + rdy * rdy > MAX_R2: continue
			var nj := Y * W + X
			if _wp_stamp[nj] == gen: continue
			var b: Dictionary = BIOME[t[nj]]
			if not b.walk and not b.drink: continue
			if dd.x and dd.y and (not BIOME[t[y * W + X]].walk or not BIOME[t[Y * W + x]].walk): continue
			_wp_stamp[nj] = gen
			_wp_from[nj] = i
			_wp_q[tail] = nj
			tail += 1
	return null
func mark_scent(kind: String, key: String, x: float, y: float, r: float) -> void:
	for s in scents:
		if s.key == key and Vector2(s.x - x, s.y - y).length() < r * 0.8:
			s.t = time
			return
	var kept: Array[Dictionary] = []
	for s in scents:
		if s.key != key: kept.append(s)
	scents = kept
	var a := rng.randf() * 6.28
	var o := rng.randf() * r * 0.55
	scents.append({ kind = kind, key = key, x = x + cos(a) * o, y = y + sin(a) * o, r = r, t = time })
	if scents.size() > 16: scents.pop_front()
func _scent_order(a: Array, b: Array) -> bool:
	var sa := 1 if a[0].state == "stalk" else 0
	var sb := 1 if b[0].state == "stalk" else 0
	if sa != sb: return sa > sb
	var ma := 1 if a[2] == "mate" else 0
	var mb := 1 if b[2] == "mate" else 0
	if ma != mb: return ma > mb
	return a[1] < b[1]
func _nearest_scent(found: Array, kind: String, r: float) -> void:   # there is always one faint trail to follow
	for f: Array in found:
		if f[2] == kind: return
	var best: Ent = null
	var bd := r
	for e in ents:
		if not e.dead and scent_of(e) == kind and not swims(e) and e.state != "leave":
			var d := dist(e, p)
			if d < bd:
				bd = d
				best = e
	if best != null: found.append([best, bd, kind])
func sniff() -> void:
	if mode != "play" or carry != null or p.asleep or time < sniff_cd: return
	sniff_cd = time + 2.5
	sniff_t = time + 12
	p.sniffing = time + 0.9
	ui.play("sniff", 0, 1)
	var range_ := 650.0 * (0.5 if raining() else 1.0)
	var wx := cos(wind)
	var wy := sin(wind)
	var way: Variant = water_path()
	var found: Array = []
	if way != null:
		var end: Vector2 = way[way.size() - 1] if way.size() else Vector2(p.x, p.y)
		mark_scent("water", "w%d_%d" % [roundi(end.x / 160), roundi(end.y / 160)], end.x, end.y, 130 + minf(120, way.size() * 2))
	for e in ents:
		if e.dead or e.hidden: continue
		var d := dist(e, p)
		if d < 3: continue
		var up := -((e.x - p.x) * wx + (e.y - p.y) * wy) / d
		var kind := scent_of(e)
		if d <= range_ * (0.4 + maxf(0, up) * 1.1) * (1.5 if e.sp == "carcass" else 1.8 if kind == "mate" else 1.0): found.append([e, d, kind])
	found.sort_custom(_scent_order)
	_nearest_scent(found, "food", 2600)
	if F.stage >= 2 and not F.get("has_mate", 0): _nearest_scent(found, "mate", 1e9)
	var areas := {}
	for f: Array in found:
		var e: Ent = f[0]
		var d: float = f[1]
		var kind: String = f[2]
		if e.sp == "carcass": e.known = true
		if kind != "food" and kind != "mate": continue
		var key := kind[0] + str(e.g if e.g else e.id)
		if not areas.has(key) and (areas.size() < 6 or kind == "mate"):
			areas[key] = true
			mark_scent(kind, key, e.x, e.y, 70 + minf(130, d * 0.2))
	ui.scent(found, way)
	for f: Array in found:
		if f[0].state == "stalk":
			var ra := rel_angle(f[0])
			toast("Something is following you, " + ("ahead" if absf(ra) < 0.6 else "behind you" if absf(ra) > 2.4 else "to your right" if ra > 0 else "to your left") + ".")
			break
	if F.stage >= 2 and not F.get("told_pink", 0):
		F.told_pink = 1
		F.told_sniff = 1
		toast("Pink leads to a female. Yellow is food, blue is water, red hunts you.")
	elif not F.get("told_sniff", 0):
		F.told_sniff = 1
		toast("Yellow leads to food, blue to water. Red hunts you. Green is family.")

# =============== the director: it never stays quiet for long ===============
func director(dt: float) -> void:
	var st: int = F.stage
	if carry != null or play_fight != null: return
	if p.asleep and ((st == 0 and nest_tag()) or (F.get("home") != null and Vector2(F.home.x - p.x, F.home.y - p.y).length() < 48.0)): return
	tense_t -= dt
	if tense_t <= 0:   # four times a second is plenty
		tense_t = 0.25
		tense = false
		for e in ents:
			if not e.dead and threat(e) and dist(e, p) < 300:
				tense = true
				break
	quiet = 0.0 if tense else quiet + dt * (0.16 if p.asleep else 1.0)
	if (st >= 2 and find_tag("mate") != null) or (F.get("chicks", 0) and not all_tag("chick").is_empty()):
		raid_tick()
		if raid_now == null and time > raid_t and F.get("home") != null and not tense:
			start_raid()
			return
	if quiet < calm_for: return
	quiet = 0
	calm_for = R(26, 50) * (0.8 if night else 1.0) if st else R(70, 120) if night else R(200, 340)   # a baby's days are mostly quiet
	if st == 0 and not night and (time < DAY * .33 + 260 or dist(p, nest_pos()) < 260): return      # and near the nest, entirely
	trouble()
func _at(d: float, a: float) -> Variant: return find_spot(p.x + cos(a) * d, p.y + sin(a) * d, land_t, 16)
func trouble(kind: String = "") -> void:
	var st: int = F.stage
	var safe: bool = F.get("herd_t", 0.0) > time
	var up := wind + R(-0.5, 0.5)
	var any := rng.randf() * 6.28
	if kind == "":
		var nest_full: bool = F.get("home") != null and ((F.get("chicks", 0) and not all_tag("chick").is_empty()) or F.get("clutch", 0)) and raid_now == null
		var all := [
			["stalk", 0.0 if safe or (st == 0 and dist(p, nest_pos()) < 90) else float([1, 4, 2, 0.4][st])],
			["prowler", 0.0 if safe else float([0, 1.6, 2.4, 2][st])],
			["stampede", 0.0 if st == 0 and dist(p, nest_pos()) < 260 else float([0.8, 1.6, 1.6, 1.4][st])],
			["bull", float([0.0, 1.3, 1.5, 1.6][st])],
			["night", 3.0 if night and st == 0 else 0.0],
			["rival", 2.0 if st >= 2 and not F.get("has_mate", 0) else 0.0],
			["pack", 1.0 if st == 3 and nest_full else 0.0],
		]
		var opts: Array = []
		for o: Array in all:
			if o[1] > 0: opts.append(o)
		if opts.is_empty(): return
		kind = weighted(opts)
	match kind:
		"stalk":
			var e: Ent = null
			for o in ents:
				if not o.dead and o.sp == "raptor" and o.leader and o.state == "wander" and dist(o, p) > 250 and dist(o, p) < 900:
					e = o
					break
			if e == null:
				var s: Variant = _at(420, up)
				if s != null:
					var g := spawn_group("trood" if st == 0 or (st == 1 and chance(0.3)) else "raptor", null, 0, s)
					if g.size(): e = g[0]
			start_stalk(e)
		"night":
			var s: Variant = _at(120, any)
			if s != null:
				var d := ent("didel", s.x, s.y, { scale = R(0.9, 1.2) })
				aggro(d, p, 30)
		"prowler", "rival":
			var s: Variant = _at(330, up if st < 2 else any)
			var m: Ent = null
			if s != null: m = spawn_male(s, { scale = clampf(p_scale() * R(0.85, 1.12), 0.6, 1.1) } if st >= 2 else {})
			if m != null:
				if mom_near():
					m.calm = time + 60
					m.tx = p.x
					m.ty = p.y
					return
				start_confront(m)
				toast("Heavy footsteps.")
		"stampede":
			var L: Ent = null
			for o in ents:
				if not o.dead and o.sp == "edmonto" and o.leader and o.state == "wander" and dist(o, p) > 130 and dist(o, p) < 600:
					L = o
					break
			if L == null:
				var s: Variant = _at(380, any)
				if s != null:
					var g := spawn_group("edmonto", null, 0, s)
					if g.size(): L = g[0]
			if L == null: return
			var a := ang_to(L, p)
			var x := p.x + cos(a) * 320
			var y := p.y + sin(a) * 320
			for o in group_of(L):
				o.state = "stampede"
				o.mood = 0
				o.tx = x + R(-40, 40)
				o.ty = y + R(-40, 40)
				o.flee_t = time + 22
			say("honk", L, 1)
			toast("The ground is shaking. Get out of the way.")
			shake = maxf(shake, 0.4)
		"bull":
			var s: Variant = _at(230, any)
			var sp: String = weighted([["trike", 3.0], ["ankylo", 1.5], ["pachy", 2.0]])
			if s != null:
				for o in spawn_group(sp, null, 0, s):
					o.tx = p.x
					o.ty = p.y
					o.wait = 0
					o.nerve = R(0.7, 0.95)
		"pack": start_raid()   # raptors will not face a grown tyrant, but they will come for its young
func respawn() -> void:
	var n := {}
	for e in ents:
		if not e.dead and POP.has(e.sp) and e.leader: n[e.sp] = n.get(e.sp, 0) + 1
	for sp: String in POP:
		if n.get(sp, 0) < POP[sp]: spawn_group(sp, Vector2(p.x, p.y), 600)
	if all_tag("male").size() < 3: spawn_male()
	if all_tag("female").size() < 3 and not F.get("has_mate", 0): spawn_female()
	# animals the director brought in and you have long left behind
	for sp: String in POP:
		if n.get(sp, 0) > POP[sp] + 4:
			for e in ents:
				if e.sp == sp and e.leader and e.home == null and not e.raid and dist(e, p) > 1200:
					for o in group_of(e): o.dead = true
					break
	var males := all_tag("male")
	if males.size() > 6:
		for m in males:
			if m.home == null and m.court == null and not m.raid and dist(m, p) > 900:
				m.dead = true
				break

# =============== time ===============
func tick(dt: float) -> void:
	time += dt
	var f := frac()
	var was := night
	night = f < 0.22 or f > 0.78
	wind += (WorldGen.vnoise(time / 40, 3.3, seed) - 0.5) * dt * 0.12
	if night and not was and F.stage == 0:
		night_in = 0
		night_all = 0
		toast("It is getting dark. Stay in the nest.")
	if night and F.stage == 0:
		night_all += dt
		if dist(p, nest_pos()) < 70: night_in += dt
	if not night and was and F.stage == 0 and night_all > 40:
		if night_in > night_all * 0.6: goal_add("night")
		else: toast("You were out of the nest for most of the night.")
	# weather: it just rains now and then
	if not raining() and time > next_rain:
		rain_end = time + R(70, 130)
		next_rain = rain_end + R(170, 420)
		toast("Rain. Nothing can smell you while it lasts.")
	var due: Array[Callable] = []
	var still: Array = []
	for l: Array in later:
		l[0] -= dt
		if l[0] <= 0: due.append(l[1])
		else: still.append(l)
	later = still
	for fn in due: fn.call()
	var dnow := day()
	if dnow != last_day:
		last_day = dnow
		if stage() == 0: Story.on_dawn(self, dnow)
		else: toast("Day %d" % dnow)
		ui.dawn(dnow)
	update_player(dt)
	Story.step_day1(self, dt)
	_vis_cache = visibility()
	_busy_targets.clear()
	var n_ents := ents.size()
	for i in n_ents:
		var o := ents[i]
		if not o.dead and o.mv != null and o.target != null:
			_busy_targets[o.target] = int(_busy_targets.get(o.target, 0)) + 1
	for i in n_ents:
		var e: Ent = ents[i]
		if e.dead: continue
		var dd := dist(e, p)
		var far: bool = dd > 900 and not kin(e) and not e.raid and e.state != "stalk"
		if far:   # far away, they think less often
			e.acc += dt
			if e.acc < 0.5: continue
			step_trail(e)
			think(e, e.acc)
			e.acc = 0
			continue
		step_trail(e)
		think(e, dt)
		if e.tag == "sibling":
			round_eggs(e, 1.0)
			keep_clear(e, dt)
		if e.sp != "carcass" and dd < 420 and e.moving: sounds(e, dd, dt)
	director(dt)
	heat_n = maxf(0, heat_n - dt * 0.12)
	if F.eggs and F.stage == 0 and not F.get("late_one", false) and time > DAY * 2.25 and dist(p, nest_pos()) < 75:
		F.late_one = true
		F.eggs -= 1
		F.sibs += 1
		var s := add_sib(F.sibs - 1)
		var at: Vector2 = scene.eggs[F.eggs]
		s.x = at.x
		s.y = at.y
		ui.burst(at.x, at.y, 0.3, { n = 18, color = "#e6dcc4", spread = 1.0, up = 1.4, size = 0.05 })
		say("snap", s, 1)
		say("chirp", s, 1)
		toast("An egg cracks open in the nest. You have a new sibling.")
		log_event("One of the eggs hatched. You have another sibling.")
	if F.stage == 3 and not F.get("chicks", 0) and F.get("clutch", 0) and time > F.get("hatch_t", 0.0):
		F.chicks = F.clutch
		F.clutch = 0
		for i in int(F.chicks): add_chick()
		ui.built()
		toast("Your eggs have hatched.")
	fish_t -= dt
	if fish_t <= 0:
		fish_t = 1.2
		stock_river()
	state_t -= dt
	if state_t <= 0:
		state_t = 1
		var alive: Array[Ent] = []
		for e in ents:
			if e.dead: ui.drop(e)
			else: alive.append(e)
		ents = alive
		_index_dirty = true
		if chance(0.08): respawn()
		for e in ents:
			if e.sp == "carcass" and not e.known and dist(e, p) < 170: e.known = true
		if foe != null and (foe.dead or time - maxf(foe_t, combat_t) > 9 or dist(foe, p) > 300): foe = null
		for k: String in w.L:
			var L: Vector2i = w.L[k]
			if not seen.has(k) and Vector2(p.x - L.x * T, p.y - L.y * T).length() < 120:
				seen[k] = 1
				var nm: String = WorldGen.NAMES[k]
				log_event("Found " + ("the" + nm.substr(3) if nm.begins_with("The") else nm) + ".")
		goal_check()
	if p.hp <= 0 and mode == "play":
		p.dead = true
		mode = "end"
		ui.end("")
func sounds(e: Ent, d: float, dt: float) -> void:
	if swims(e): return
	var size := size_of(e)
	var range_ := 420.0 if size > 30 else 260.0 if size > 8 else 110.0
	if d > range_: return
	e.step_t -= dt
	if e.step_t > 0: return
	e.step_t = (0.28 if e.running else 0.55) * (1.8 if size > 30 else 1.0 if size > 8 else 0.55) * (1.7 if e.creep else 1.0) * (0.85 + rng.randf() * 0.3)
	var vol := pow(1 - d / range_, 1.5) * (0.55 if e.creep else 1.0)
	var pb := pan_for(e)
	var pan: float = pb[0]
	var behind: bool = pb[1]
	var bio := biome_at(e.x, e.y)
	ui.play("stepBig" if size > 30 else "stepMid" if size > 8 else "stepSmall", pan, vol, behind)
	if bio.cover >= 0.4 and rng.randf() < 0.65: ui.play("rustle", pan, vol * (1.0 if size > 8 else 0.4) * (0.5 + float(bio.cover)), behind)
	if bio.k == "forest" and rng.randf() < 0.05: ui.play("snap", pan, vol, behind)
	var hunting: bool = e.state == "stalk" or (e.state == "fight" and e.target == p)
	if hunting and rng.randf() < 0.1: ui.play("click" if size < 14 else "growl", pan, vol, behind)
	if size > 30 and d < 170 and e.running: shake = maxf(shake, 0.14 * (1 - d / 170))
	if hunting: ui.cue(e, vol)

# =============== audio and atmosphere queries ===============
## 0..1 intensity of immediate danger: active combat, nearby hostile or stalking predators, or a raid
func danger_level() -> float:
	if p == null: return 0.0
	var lv := 0.0
	if time - combat_t < 6.0:
		lv = maxf(lv, clampf(1.0 - (time - combat_t) / 6.0, 0.55, 1.0))
	if raid_now != null:
		var h: Variant = family_home()
		var hr := Vector2(p.x - h.x, p.y - h.y).length()
		lv = maxf(lv, 0.85 if hr < 260.0 else 0.45)
	for e in ents:
		if e.dead or e.hidden or e.sp == "carcass" or kin(e): continue
		var dx := e.x - p.x
		var dy := e.y - p.y
		var d2 := dx * dx + dy * dy
		if d2 > 360.0 * 360.0: continue
		if e.state == "fight" and (e.target == p or kin(e.target)):
			lv = maxf(lv, clampf(1.0 - sqrt(d2) / 360.0, 0.65, 1.0))
		elif e.state == "confront" or e.mood >= 2.0:
			lv = maxf(lv, clampf(0.85 - sqrt(d2) / 420.0, 0.35, 0.85))
		elif e.state == "stalk" and d2 < 260.0 * 260.0:
			lv = maxf(lv, clampf(0.7 - sqrt(d2) / 340.0, 0.25, 0.7))
		elif e.state == "raid" and d2 < 320.0 * 320.0:
			lv = maxf(lv, clampf(0.8 - sqrt(d2) / 400.0, 0.35, 0.8))
		if lv >= 0.99: return 1.0
	return clampf(lv, 0.0, 1.0)

## 0..1 closeness to water tiles (shallow, deep, swamp) for dynamic river audio
func river_proximity() -> float:
	if w == null or p == null or swim_map.is_empty(): return 0.0
	var tx := floori(p.x / T)
	var ty := floori(p.y / T)
	const R_TILES := 6
	var best_d2 := (R_TILES + 1) * (R_TILES + 1)
	for dy in range(-R_TILES, R_TILES + 1):
		var Y := ty + dy
		if Y < 0 or Y >= H: continue
		var row := Y * W
		for dx in range(-R_TILES, R_TILES + 1):
			var X := tx + dx
			if X < 0 or X >= W: continue
			if swim_map[row + X] == 1:
				var d2 := dx * dx + dy * dy
				if d2 < best_d2:
					best_d2 = d2
					if d2 == 0: return 1.0
	if best_d2 > R_TILES * R_TILES: return 0.0
	return clampf(1.0 - sqrt(float(best_d2)) / float(R_TILES), 0.0, 1.0)
