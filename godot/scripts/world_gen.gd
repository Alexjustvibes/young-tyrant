class_name WorldGen
extends RefCounted
## Seeded world generation, ported bit for bit from prototypes/first-person/js/world.js,
## so a seed makes the same floodplain here as in the browser version.
## JavaScript does its integer maths in 32 bits; the helpers below copy that on Godot's 64-bit ints.

const T := 16
const W := 288
const H := 288
const M := 0.25   # metres per game unit

enum { SEA, DEEP, SHALLOW, MUD, SWAMP, FOREST, FERN, FLATS, UPLAND, BEACH, CLIFF, BURNED }

# speed multiplier, cover (0..1, how well it hides you when crouched), passable, drinkable
const BIOME: Array[Dictionary] = [
	{ k = "sea",     name = "The seaway",     c = [30, 66, 88],    speed = 0.0,  cover = 0.0,  walk = false, drink = false },
	{ k = "deep",    name = "Deep water",     c = [34, 80, 94],    speed = 0.0,  cover = 0.0,  walk = false, drink = true },
	{ k = "shallow", name = "Shallows",       c = [74, 128, 128],  speed = 0.5,  cover = 0.0,  walk = true,  drink = true },
	{ k = "mud",     name = "Mud bank",       c = [120, 104, 76],  speed = 0.8,  cover = 0.0,  walk = true,  drink = false },
	{ k = "swamp",   name = "Swamp",          c = [66, 92, 62],    speed = 0.6,  cover = 0.6,  walk = true,  drink = true },
	{ k = "forest",  name = "Conifer forest", c = [52, 78, 48],    speed = 0.85, cover = 0.8,  walk = true,  drink = false },
	{ k = "fern",    name = "Fern meadow",    c = [98, 124, 64],   speed = 1.0,  cover = 0.55, walk = true,  drink = false },
	{ k = "flats",   name = "Open flats",     c = [160, 146, 96],  speed = 1.0,  cover = 0.0,  walk = true,  drink = false },
	{ k = "upland",  name = "Uplands",        c = [140, 124, 102], speed = 0.9,  cover = 0.1,  walk = true,  drink = false },
	{ k = "beach",   name = "Shore",          c = [206, 188, 140], speed = 0.9,  cover = 0.0,  walk = true,  drink = false },
	{ k = "cliff",   name = "Cliffs",         c = [98, 86, 74],    speed = 0.0,  cover = 0.0,  walk = false, drink = false },
	{ k = "burned",  name = "Burned stand",   c = [74, 66, 58],    speed = 1.0,  cover = 0.15, walk = true,  drink = false },
]

const NAMES := {
	nest = "The nest", pool = "The deep pool", crossing = "The old crossing", bones = "The bone flats",
	shore = "The seaway shore", swamp = "The drowned forest", den = "The raptor thicket",
	overlook = "The high ground", burned = "The burned stand", range = "The stranger's range",
}
const PLACE_ORDER := ["nest", "pool", "crossing", "bones", "shore", "swamp", "den", "overlook", "burned", "range"]

# ---- 32-bit integer helpers. Values are kept as unsigned 32-bit (0 .. 2^32-1) in 64-bit ints.
const MASK := 0xFFFFFFFF

static func u32(v: int) -> int:
	return v & MASK

static func imul(a: int, b: int) -> int:   # Math.imul: low 32 bits of the product, without 64-bit overflow
	a &= MASK
	b &= MASK
	var lo := (a & 0xFFFF) * b
	var hi := (((a >> 16) & 0xFFFF) * b) & 0xFFFF
	return (lo + (hi << 16)) & MASK

## Math.floor(x) | 0 on any number, as unsigned bits
static func int_bits(x: float) -> int:
	return int(floor(x)) & MASK


class Rng extends RefCounted:
	## mulberry32, the same sequence as the browser version for the same seed
	var a: int
	func _init(seed_value: int) -> void:
		a = seed_value & 0xFFFFFFFF
	func next() -> float:
		a = (a + 0x6D2B79F5) & 0xFFFFFFFF
		var t := WorldGen.imul(a ^ (a >> 15), 1 | a)
		t = ((t + WorldGen.imul(t ^ (t >> 7), 61 | t)) & 0xFFFFFFFF) ^ t
		return float(t ^ (t >> 14)) / 4294967296.0
	func range_f(lo: float, hi: float) -> float:
		return lo + next() * (hi - lo)
	func chance(k: float) -> bool:
		return next() < k


static func hash3(x: int, y: int, s: int) -> float:
	var h := (imul(x, 374761393) + imul(y, 668265263) + imul(s, 2246822519)) & MASK
	h = imul(h ^ (h >> 13), 1274126177)
	return float(h ^ (h >> 16)) / 4294967296.0

## Value noise. hash3() is inlined here, because function calls are slow in GDScript and the
## world generator calls this a million times: same results, about three times faster.
static func vnoise(x: float, y: float, s: int) -> float:
	var fx := floorf(x)
	var fy := floorf(y)
	var xi := int(fx) & MASK
	var yi := int(fy) & MASK
	var xj := (xi + 1) & MASK
	var yj := (yi + 1) & MASK
	var xf := x - fx
	var yf := y - fy
	var u := xf * xf * (3.0 - 2.0 * xf)
	var v := yf * yf * (3.0 - 2.0 * yf)
	s &= MASK
	# imul(n, C) = (lo16(n) * C + ((hi16(n) * C) & 0xFFFF) << 16) & MASK
	var lo := 0
	var hi := 0
	lo = (s & 0xFFFF) * 2246822519
	hi = (((s >> 16) & 0xFFFF) * 2246822519) & 0xFFFF
	var hs := (lo + (hi << 16)) & MASK
	lo = (xi & 0xFFFF) * 374761393
	hi = (((xi >> 16) & 0xFFFF) * 374761393) & 0xFFFF
	var hx0 := (lo + (hi << 16)) & MASK
	lo = (xj & 0xFFFF) * 374761393
	hi = (((xj >> 16) & 0xFFFF) * 374761393) & 0xFFFF
	var hx1 := (lo + (hi << 16)) & MASK
	lo = (yi & 0xFFFF) * 668265263
	hi = (((yi >> 16) & 0xFFFF) * 668265263) & 0xFFFF
	var hy0 := (lo + (hi << 16) + hs) & MASK
	lo = (yj & 0xFFFF) * 668265263
	hi = (((yj >> 16) & 0xFFFF) * 668265263) & 0xFFFF
	var hy1 := (lo + (hi << 16) + hs) & MASK
	var h := (hx0 + hy0) & MASK
	h ^= h >> 13
	lo = (h & 0xFFFF) * 1274126177
	hi = (((h >> 16) & 0xFFFF) * 1274126177) & 0xFFFF
	h = (lo + (hi << 16)) & MASK
	var a := float(h ^ (h >> 16)) / 4294967296.0
	h = (hx1 + hy0) & MASK
	h ^= h >> 13
	lo = (h & 0xFFFF) * 1274126177
	hi = (((h >> 16) & 0xFFFF) * 1274126177) & 0xFFFF
	h = (lo + (hi << 16)) & MASK
	var b := float(h ^ (h >> 16)) / 4294967296.0
	h = (hx0 + hy1) & MASK
	h ^= h >> 13
	lo = (h & 0xFFFF) * 1274126177
	hi = (((h >> 16) & 0xFFFF) * 1274126177) & 0xFFFF
	h = (lo + (hi << 16)) & MASK
	var c := float(h ^ (h >> 16)) / 4294967296.0
	h = (hx1 + hy1) & MASK
	h ^= h >> 13
	lo = (h & 0xFFFF) * 1274126177
	hi = (((h >> 16) & 0xFFFF) * 1274126177) & 0xFFFF
	h = (lo + (hi << 16)) & MASK
	var d := float(h ^ (h >> 16)) / 4294967296.0
	return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v

static func fbm(x: float, y: float, s: int, oct: int) -> float:
	var t := 0.0
	var amp := 1.0
	var sum := 0.0
	var f := 1.0
	for i in oct:
		t += vnoise(x * f, y * f, s + i * 101) * amp
		sum += amp
		amp *= 0.5
		f *= 2.0
	return t / sum



## A fast hash for things only this version draws (plant scatter): Godot's own, not the browser's.
static func fhash(x: int, y: int, s: int) -> float:
	return float(hash(Vector3i(x, y, s)) & MASK) / 4294967296.0

## fbm() over a known area, with every lattice value hashed once up front instead of four times per call.
## Gives exactly the numbers fbm() gives, several times faster when called for every tile.
class Fbm extends RefCounted:
	var oct: int
	var tabs: Array[PackedFloat64Array] = []
	var x0 := PackedInt32Array()
	var y0 := PackedInt32Array()
	var nx := PackedInt32Array()
	func _init(s: int, octaves: int, xmin: float, xmax: float, ymin: float, ymax: float) -> void:
		oct = octaves
		var f := 1.0
		for i in oct:
			var sd := (s + i * 101) & WorldGen.MASK
			var ax := int(floorf(xmin * f)) - 1
			var bx := int(floorf(xmax * f)) + 2
			var ay := int(floorf(ymin * f)) - 1
			var by := int(floorf(ymax * f)) + 2
			var tab := PackedFloat64Array()
			tab.resize((bx - ax + 1) * (by - ay + 1))
			var k := 0
			for iy in range(ay, by + 1):
				for ix in range(ax, bx + 1):
					tab[k] = WorldGen.hash3(ix, iy, sd)
					k += 1
			tabs.append(tab)
			x0.append(ax)
			y0.append(ay)
			nx.append(bx - ax + 1)
			f *= 2.0
	func at(x: float, y: float) -> float:
		var t := 0.0
		var amp := 1.0
		var sum := 0.0
		var f := 1.0
		for i in oct:
			var X := x * f
			var Y := y * f
			var fx := floorf(X)
			var fy := floorf(Y)
			var xf := X - fx
			var yf := Y - fy
			var u := xf * xf * (3.0 - 2.0 * xf)
			var v := yf * yf * (3.0 - 2.0 * yf)
			var w := nx[i]
			var k := (int(fy) - y0[i]) * w + int(fx) - x0[i]
			var tab := tabs[i]
			var a: float = tab[k]
			var b: float = tab[k + 1]
			var c: float = tab[k + w]
			var d: float = tab[k + w + 1]
			t += (a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v) * amp
			sum += amp
			amp *= 0.5
			f *= 2.0
		return t / sum
## A generated world: tiles, elevation, water depth and the named places.
class World extends RefCounted:
	var seed: int
	var t: PackedByteArray
	var elev: PackedFloat32Array
	var depth: PackedFloat32Array
	var L: Dictionary = {}   # name -> Vector2i tile, missing if it could not be placed
	var tries := 1


static func _js_round(v: float) -> int:   # Math.round: halves go up
	return int(floor(v + 0.5))

static func generate(seed_value: int) -> World:
	var R := Rng.new(seed_value)
	var sE := u32(seed_value * 7 + 1)
	var sM := u32(seed_value * 13 + 5)
	var sC := u32(seed_value * 31 + 9)
	var sD := u32(seed_value * 43 + 3)
	var t := PackedByteArray()
	t.resize(W * H)
	var elev := PackedFloat32Array()
	elev.resize(W * H)
	var depth := PackedFloat32Array()
	depth.resize(W * H)
	var coast := W - 34 - int(floor(R.next() * 16.0))
	var fE := Fbm.new(sE, 5, 0.0, (W - 1) / 70.0, 0.0, (H - 1) / 70.0)
	var fM := Fbm.new(sM, 4, 40.0, (W - 1) / 52.0 + 40.0, 0.0, (H - 1) / 52.0)
	for y in H:
		var cx := coast + (fbm(3.3, y / 38.0, sC, 3) - 0.5) * 34.0
		for x in W:
			var i := y * W + x
			var e := fE.at(x / 70.0, y / 70.0) * 0.72 + (1.0 - float(x) / W) * 0.42
			var m := fM.at(x / 52.0 + 40.0, y / 52.0)
			elev[i] = e
			var b: int
			if x > cx: b = SEA
			elif x > cx - 3.5: b = BEACH
			elif e > 0.8: b = CLIFF if fbm(x / 9.0, y / 9.0, sD, 2) > 0.63 else UPLAND
			elif e > 0.71: b = UPLAND
			elif e < 0.4 and m > 0.58:
				b = DEEP if e < 0.37 else SHALLOW
				depth[i] = 0.5 + (0.4 - e) * 6.0
			elif m > 0.6 and e < 0.5:
				b = SWAMP
				depth[i] = 0.25
			elif m > 0.5: b = FOREST
			elif m > 0.37: b = FERN
			else: b = FLATS
			if x < 2 or y < 2 or y > H - 3: b = CLIFF
			t[i] = b
	# Rivers run downhill from the uplands to the seaway, meandering on noise.
	var rivers := 2 + int(floor(R.next() * 2.0))
	for r in rivers:
		var x := 6.0
		var y := 30.0 + R.next() * (H - 60)
		var ang := (R.next() - 0.5) * 0.6
		for step in W * 3:
			ang += (vnoise(step / 18.0, r * 9.7, sD) - 0.5) * 0.35
			ang = clampf(ang * 0.97, -1.1, 1.1)
			x += cos(ang) * 0.7
			y += sin(ang) * 0.7
			if y < 8 or y > H - 8:
				ang = -ang
				y = clampf(y, 8, H - 8)
			var w := 1.2 + (x / W) * 2.6
			var hit_sea := false
			var rx := _js_round(x)   # Math.round(x + dx) is Math.round(x) + dx for whole dx
			var ry := _js_round(y)
			var reach := w + 1.6
			for dy in range(-6, 7):
				for dx in range(-6, 7):
					if dx * dx + dy * dy > reach * reach and dx * dx + dy * dy >= 1: continue   # touches nothing
					var tx := rx + dx
					var ty := ry + dy
					if tx < 2 or ty < 2 or tx >= W - 1 or ty >= H - 2: continue
					var i := ty * W + tx
					var d := sqrt(float(dx * dx + dy * dy))
					if t[i] == SEA:
						if d < 1: hit_sea = true
						continue
					if d <= w:
						if t[i] != DEEP:
							t[i] = SHALLOW
							depth[i] = maxf(depth[i], 0.35 + (1.0 - d / w) * 0.55)
					elif d <= w + 1.6 and t[i] != SHALLOW and t[i] != DEEP and t[i] != BEACH:
						t[i] = MUD
			if hit_sea or x >= W - 2: break
	# Lakes get a shallow rim so animals can drink from them.
	for y in range(1, H - 1):
		for x in range(1, W - 1):
			var i := y * W + x
			if t[i] != DEEP: continue
			for o in [1, -1, W, -W]:
				var j: int = i + o
				if t[j] > MUD and t[j] != CLIFF:
					t[j] = SHALLOW
					depth[j] = 0.7

	var w := World.new()
	w.seed = seed_value
	w.t = t
	w.elev = elev
	w.depth = depth
	var at := func(x: int, y: int) -> int: return t[y * W + x]
	var pick := func(test: Callable) -> Variant:
		for k in 4000:
			var x := 4 + int(floor(R.next() * (W - 8)))
			var y := 4 + int(floor(R.next() * (H - 8)))
			if test.call(x, y): return Vector2i(x, y)
		return null
	var near := func(x: int, y: int, r: int, b: int) -> bool:
		for dy in range(-r, r + 1):
			for dx in range(-r, r + 1):
				var tx := x + dx
				var ty := y + dy
				if tx >= 0 and ty >= 0 and tx < W and ty < H and t[ty * W + tx] == b: return true
		return false
	var far := func(p: Vector2i, q: Variant, d: float) -> bool:
		return q == null or Vector2(p - (q as Vector2i)).length() > d
	var L := w.L
	var n: Variant = pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == FERN and x > W * 0.28 and x < W * 0.62 and near.call(x, y, 6, FOREST) and near.call(x, y, 22, SHALLOW))
	if n == null:
		n = pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == FERN or at.call(x, y) == FOREST)
	_put(L, "nest", n)
	_put(L, "pool", pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == SHALLOW and near.call(x, y, 2, DEEP) and far.call(Vector2i(x, y), n, 25)))
	_put(L, "crossing", pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == SHALLOW and depth[y * W + x] < 0.65 and near.call(x, y, 3, MUD) and far.call(Vector2i(x, y), n, 20) and not near.call(x, y, 4, DEEP)))
	_put(L, "bones", pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == FLATS and far.call(Vector2i(x, y), n, 45)))
	_put(L, "shore", pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == BEACH and far.call(Vector2i(x, y), n, 30)))
	_put(L, "swamp", pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == SWAMP and near.call(x, y, 3, SWAMP) and far.call(Vector2i(x, y), n, 30)))
	_put(L, "den", pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == FOREST and far.call(Vector2i(x, y), n, 40)))
	# The high ground: the highest walkable upland tile.
	var best := -1.0
	for y in range(4, H - 4):
		for x in range(4, W - 4):
			var i := y * W + x
			if t[i] == UPLAND and elev[i] > best and far.call(Vector2i(x, y), n, 40):
				best = elev[i]
				L["overlook"] = Vector2i(x, y)
	var den: Variant = L.get("den")
	_put(L, "burned", pick.call(func(x: int, y: int) -> bool: return at.call(x, y) == FOREST and far.call(Vector2i(x, y), n, 50) and far.call(Vector2i(x, y), den, 30)))
	if L.has("burned"):
		var bp: Vector2i = L["burned"]
		for dy in range(-9, 10):
			for dx in range(-9, 10):
				var tx := bp.x + dx
				var ty := bp.y + dy
				if tx < 0 or ty < 0 or tx >= W or ty >= H: continue
				var i := ty * W + tx
				if sqrt(float(dx * dx + dy * dy)) + vnoise(tx / 3.0, ty / 3.0, sD) * 4.0 < 10.0 and (t[i] == FOREST or t[i] == FERN):
					t[i] = BURNED
	# The stranger's home range: far from the nest.
	_put(L, "range", pick.call(func(x: int, y: int) -> bool: return BIOME[at.call(x, y)].walk and far.call(Vector2i(x, y), n, 80) and not near.call(x, y, 1, CLIFF)))
	w.t = t
	return w

static func _put(L: Dictionary, k: String, v: Variant) -> void:
	if v != null: L[k] = v

static func reachable(w: World, from: Vector2i) -> PackedByteArray:
	var walk := PackedByteArray()
	for b in BIOME: walk.append(1 if b.walk else 0)
	var seen := PackedByteArray()
	seen.resize(W * H)
	var q: Array[int] = [from.y * W + from.x]
	seen[q[0]] = 1
	while not q.is_empty():
		var i: int = q.pop_back()
		var x := i % W
		var y := i / W
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx := x + d.x
			var ny := y + d.y
			if nx < 0 or ny < 0 or nx >= W or ny >= H: continue
			var j := ny * W + nx
			if not seen[j] and walk[w.t[j]]:
				seen[j] = 1
				q.append(j)
	return seen

## Problems with a generated world, or [] if it is fine to play.
static func validate(w: World) -> Array[String]:
	var bad: Array[String] = []
	for k: String in NAMES:
		if not w.L.has(k): bad.append("missing " + k)
	if not w.L.has("nest") or not BIOME[w.t[w.L.nest.y * W + w.L.nest.x]].walk:
		bad.append("nest not walkable")
		return bad
	var seen := reachable(w, w.L.nest)
	for k: String in w.L:
		var p: Vector2i = w.L[k]
		if not seen[p.y * W + p.x] and w.t[p.y * W + p.x] != SHALLOW: bad.append(k + " unreachable")
	var land := 0
	var got := 0
	var walk := PackedByteArray()
	for b in BIOME: walk.append(1 if b.walk else 0)
	for i in w.t.size():
		if walk[w.t[i]]:
			land += 1
			if seen[i]: got += 1
	if float(got) / land < 0.9: bad.append("only %d%% of land reachable" % roundi(float(got) / land * 100))
	return bad

## Retry with derived seeds until a world validates.
static func make(seed_value: int) -> World:
	for k in 20:
		var w := generate(u32(seed_value + k * 7919))
		if validate(w).is_empty():
			w.tries = k + 1
			return w
	return generate(seed_value)
