class_name Rules
extends RefCounted
## The rules of a life, as plain data and small pure functions: stages, goals, conditions, and how every
## animal fights. Nothing here touches the world or the screen.

# growth runs from 2 to 100. Only finished goals add to it.
const STAGE: Array[Dictionary] = [
	{ name = "Baby",     from = 2.0,  to = 20.0,  goal = "Eat, grow, and learn",                     run = 2.5,  hunger = 1.0, seen = 0.5 },
	{ name = "Juvenile", from = 20.0, to = 55.0,  goal = "Fend for yourself",                        run = 3.0,  hunger = 1.0, seen = 0.75 },
	{ name = "Subadult", from = 55.0, to = 85.0,  goal = "Compete with other males and find a mate", run = 2.5,  hunger = 0.9, seen = 1.05 },
	{ name = "Adult",    from = 85.0, to = 100.0, goal = "Feed and protect your young",              run = 1.75, hunger = 0.5, seen = 1.7 },
]
const GOALS: Array = [
	[{ id = "explore", need = 4 }, { id = "play", need = 3 }, { id = "night", need = 1 }],
	[{ id = "claw", need = 6 }, { id = "stalk", need = 2 }, { id = "hunt", need = 4 }],
	[{ id = "mate", need = 1 }, { id = "nest", need = 3 }, { id = "young", need = 1 }, { id = "protect", need = 2 }],
	[{ id = "feed", need = 4 }, { id = "mark", need = 4 }, { id = "defend", need = 3 }],
]

## the words for a goal can depend on what has happened so far (F: the flags of this life)
static func goal_label(id: String, F: Dictionary) -> String:
	match id:
		"explore": return "Explore around the nest"
		"play": return "Play fight with your siblings" if F.get("sibs", 0) else "Play fight with your mother"
		"night": return "Stay in the nest at night"
		"claw":
			if F.get("claw", 0): return "Use your new headbutt"
			return "Play fight a sibling to learn to headbutt" if F.get("sibs", 0) else "Catch small prey to learn to headbutt"
		"stalk": return "Stalk prey and strike unseen"
		"hunt": return "Hunt your own prey"
		"mate": return "Win a mate"
		"nest": return "Make a nest with her"
		"young": return "Reproduce"
		"protect": return "Protect your mate"
		"feed": return "Bring food to your young"
		"mark": return "Mark your territory"
		"defend": return "Defend your family"
	return id

static func share_of(st: int) -> float:   # growth for one goal
	return (STAGE[st].to - STAGE[st].from) / GOALS[st].size()

# the only conditions there are. secs: how long it lasts if you keep moving; rest: how many times faster it heals at rest
const COND := {
	exhausted =  { name = "Exhausted",      tip = "You cannot run. Slow down to get your breath back." },
	bleeding =   { name = "Bleeding",       tip = "You lose health, and others smell the blood. Rest to stop it.", secs = 45.0,  rest = 3.0 },
	broken =     { name = "Broken bone",    tip = "You cannot run or dodge. Rest to heal it.",                     secs = 240.0, rest = 4.0 },
	infection =  { name = "Infection",      tip = "You lose health slowly. Eat, drink and rest to fight it.",      secs = 150.0, rest = 3.0 },
	poison =     { name = "Food poisoning", tip = "Bad meat. You are losing food and strength. Rest.",             secs = 75.0,  rest = 2.5 },
	starving =   { name = "Starving",       tip = "You lose health until you eat." },
	dehydrated = { name = "Dehydrated",     tip = "You lose health until you drink." },
}
const COND_ORDER := ["exhausted", "bleeding", "broken", "infection", "poison", "starving", "dehydrated"]

# ---- strength. s is body scale (1 = a full-grown tyrannosaur). Every animal uses the same yardstick.
static func rex_hp(s: float) -> float: return maxf(45.0, 620.0 * pow(s, 1.2))
static func rex_bite(s: float) -> float: return 55.0 * pow(s, 1.1)
const ATK := {
	bite = { cd = 0.8,  sta = 8.0,  reach = 1.0,  arc = 0.55, dmg = 1.0,  bleed = 0.25 },
	claw = { cd = 0.7,  sta = 7.0,  reach = 0.95, arc = 0.75, dmg = 0.6,  bleed = 0.0 },   # the headbutt. It was a claw swipe once: saved games still know it by that name
	tail = { cd = 1.3,  sta = 13.0, reach = 1.25, arc = 1.5,  dmg = 0.55, bleed = 0.0, knock = 1.0 },
}
# hp: a full-sized one. front: share of damage that gets through from the front (horns, frill, armour), hide: from anywhere.
# brave: below this share of health it gives up. group: how many of its herd or pack turn on an attacker.
const BODY := {
	trex =    { hp = 620.0, brave = 0.3 },
	edmonto = { hp = 820.0, brave = 0.2, group = 4 },
	trike =   { hp = 760.0, front = 0.3, brave = 0.12, group = 3 },
	ankylo =  { hp = 560.0, hide = 0.5, brave = 0.1 },
	pachy =   { hp = 170.0, front = 0.5, brave = 0.25, group = 3 },
	thesc =   { hp = 44.0,  brave = 0.5 },
	raptor =  { hp = 80.0,  brave = 0.35, group = 9 },
	trood =   { hp = 36.0,  brave = 0.4 },
	didel =   { hp = 10.0,  brave = 0.3 },
	mesodma = { hp = 3.0,   brave = 1.0 },
	croc =    { hp = 320.0, hide = 0.7, brave = 0.4 },
	gar =     { hp = 9.0,   brave = 1.0 },
	bowfin =  { hp = 4.0,   brave = 1.0 },
}
static func body_hp(sp: String, scale: float) -> float:
	return rex_hp(scale) * 1.6 if sp == "trex" else float(BODY[sp].hp) * pow(scale, 1.3)
## how much of a blow gets through. off: angle between where the animal faces and where the blow comes from
static func armour(sp: String, off: float) -> float:
	var b: Dictionary = BODY[sp]
	return float(b.get("hide", 1.0)) * (float(b.get("front", 1.0)) if absf(off) < 0.95 else 1.0)

# Natural weapons. wind: the warning before it lands. act: the blow. rec: off balance afterwards (hits then count extra).
# min/max: distance it is used from, beyond touching. r: reach. bone, bleed, rot: chance of a broken bone, bleeding, infection.
const MOVES := {
	trex = [
		{ k = "bite",   side = "front", max = 8.0,  dmg = 55.0, wind = 0.5,  act = 0.2,  rec = 0.75, r = 1.05, bleed = 0.45, w = 4.0 },
		{ k = "tail",   side = "rear",  max = 10.0, dmg = 34.0, wind = 0.4,  act = 0.3,  rec = 0.6,  r = 1.2,  bone = 0.12, knock = 1.2, w = 5.0 },
		{ k = "charge", side = "front", min = 34.0, max = 170.0, dmg = 40.0, wind = 0.55, rec = 0.9, speed = 1.15, bone = 0.16, knock = 1.2, w = 2.0 } ],
	edmonto = [
		{ k = "tail",   side = "any",   max = 12.0, dmg = 46.0, wind = 0.6,  act = 0.35, rec = 0.8,  r = 1.2,  bone = 0.14, knock = 1.3, w = 3.0 },
		{ k = "stamp",  side = "front", max = 5.0,  dmg = 62.0, wind = 0.75, act = 0.2,  rec = 0.9,  r = 0.95, bone = 0.25, w = 3.0 },
		{ k = "charge", side = "front", min = 30.0, max = 170.0, dmg = 46.0, wind = 0.6, rec = 1.0, speed = 1.05, bone = 0.14, knock = 1.0, w = 2.0 } ],
	trike = [
		{ k = "charge", side = "front", min = 26.0, max = 260.0, dmg = 125.0, wind = 0.8, rec = 1.1, speed = 1.3, bone = 0.3, bleed = 0.6, knock = 1.6, w = 4.0 },
		{ k = "gore",   side = "front", max = 8.0,  dmg = 95.0, wind = 0.5,  act = 0.2,  rec = 0.7,  r = 1.12, bleed = 0.75, knock = 0.8, w = 4.0 } ],
	ankylo = [
		{ k = "club",   side = "any",   max = 12.0, dmg = 120.0, wind = 0.7, act = 0.3,  rec = 0.85, r = 1.25, bone = 0.55, knock = 1.6, w = 1.0 } ],
	pachy = [
		{ k = "charge", side = "front", min = 14.0, max = 130.0, dmg = 40.0, wind = 0.45, rec = 0.6, speed = 1.15, bone = 0.16, knock = 1.2, w = 4.0 },
		{ k = "butt",   side = "front", max = 6.0,  dmg = 24.0, wind = 0.32, act = 0.16, rec = 0.5,  r = 1.1,  bone = 0.06, w = 2.0 } ],
	thesc = [ { k = "kick", side = "any", max = 5.0, dmg = 9.0, wind = 0.25, act = 0.15, rec = 0.5, r = 1.1, w = 1.0 } ],
	raptor = [
		{ k = "leap",   side = "front", min = 8.0,  max = 42.0, dmg = 17.0, wind = 0.45, act = 0.38, rec = 0.9, r = 1.1, bleed = 0.4, w = 3.0 },
		{ k = "slash",  side = "front", max = 7.0,  dmg = 11.0, wind = 0.28, act = 0.15, rec = 0.6, r = 1.1, bleed = 0.25, w = 3.0 } ],
	trood = [ { k = "bite", side = "front", max = 6.0, dmg = 8.0, wind = 0.28, act = 0.15, rec = 0.7, r = 1.1, bleed = 0.15, w = 1.0 } ],
	didel = [ { k = "bite", side = "front", max = 5.0, dmg = 6.0, wind = 0.3, act = 0.15, rec = 0.8, r = 1.2, rot = 0.18, w = 1.0 } ],
	croc = [ { k = "snap", side = "front", min = 0.0, max = 26.0, dmg = 58.0, wind = 0.5, act = 0.24, rec = 1.1, r = 1.1, lunge = 22.0, bleed = 0.6, rot = 0.15, w = 1.0 } ],
	mesodma = [], gar = [], bowfin = [],
}
# How close you may come before it minds. see: lifts its head. warn: threatens. hit: attacks at once. fuse: seconds of patience.
const WARY := {
	edmonto = { see = 190.0, warn = 72.0,  hit = 22.0, fuse = 4.0 },
	trike =   { see = 210.0, warn = 120.0, hit = 46.0, fuse = 3.2 },
	ankylo =  { see = 130.0, warn = 62.0,  hit = 26.0, fuse = 3.0 },
	pachy =   { see = 170.0, warn = 88.0,  hit = 34.0, fuse = 2.6 },
	trex =    { see = 330.0, warn = 190.0, hit = 70.0, fuse = 5.0 },
}
