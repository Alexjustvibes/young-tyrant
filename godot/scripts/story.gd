class_name Story
extends RefCounted
## Narrative pacing director, Act I 5-day chapter beats, quiet habit tracking, and Dawn checkpoint saves.
## Never touches SceneTree directly so headless simulations and tests stay clean.

const SAVE_PATH := "user://save.json"
const SAVE_VER := 1

const ACT1_BEATS := {
	1: {
		title = "First Light",
		note = "Stay near the nest, learn your footing, and sleep beside your mother when dusk falls.",
	},
	2: {
		title = "Alone in the Nest",
		note = "Your mother ranges farther to hunt today. The clearing is quiet, but the edges are watching.",
	},
	3: {
		title = "Aftermath & New Life",
		note = "What happened at the nest stays with you. Stay close to your family while the rain passes.",
	},
	4: {
		title = "The River Outing",
		note = "The floodplain stretches far beyond the ferns. Follow the scents and watch the water's edge.",
	},
	5: {
		title = "The Stranger",
		note = "Heavy footsteps echo across the valley. Everything you learned as a hatchling comes to a head.",
	},
}

const BABY_DAWN_GROWTH := [2.0, 2.0, 5.5, 9.5, 13.5, 17.5, 20.0]

static var _mem_save: Dictionary = {}

# ---------------- narrative beat progression ----------------
static func beat_for(day_num: int) -> Dictionary:
	var d := clampi(day_num, 1, 5)
	return ACT1_BEATS[d]

static func record_habit(sim: Sim, key: String, delta: float) -> void:
	if sim == null or sim.F.is_empty(): return
	var cur := float(sim.F.get(key, 0.0))
	sim.F[key] = clampf(cur + delta, -10.0, 10.0)

static func on_dawn(sim: Sim, day_num: int) -> void:
	if sim == null or sim.F.is_empty(): return
	var prev_day := int(sim.F.get("story_day", 1))
	if day_num <= prev_day: return
	sim.F.story_day = day_num
	if day_num >= 2 and String(sim.F.get("day1_beat", "")) != "done":
		sim.F.day1_beat = "done"
		var m := sim.find_tag("mother")
		if m != null and (m.job == "guide_water" or m.job == "guide_home"): m.job = "idle"
		for s in sim.all_tag("sibling"):
			if s.job == "guide": s.job = "idle"
	if sim.stage() != 0: return
	# Subtle morning growth across Act I so you physically feel yourself steadying each day
	var idx := clampi(day_num, 1, BABY_DAWN_GROWTH.size() - 1)
	sim.p.grow_to = maxf(sim.p.grow_to, BABY_DAWN_GROWTH[idx])
	match day_num:
		2:
			sim.toast("Day 2 · Your mother is restless — she will range farther today.")
		3:
			var th: Dictionary = sim.F.get("thief", {}) if sim.F.get("thief") is Dictionary else {}
			var choice := String(th.get("choice", ""))
			if choice == "attack":
				sim.F.scar = true
				sim.toast("Day 3 · Your side still aches where the thief struck.")
			elif choice == "freeze" and not sim.all_tag("sibling").is_empty():
				sim.F.sib_limp = true
				sim.toast("Day 3 · Your sibling stays close, favoring its hurt leg.")
			elif th.get("egg_lost", false) and int(sim.F.get("eggs", 0)) <= 0:
				sim.toast("Day 3 · The nest feels quiet and empty.")
			else:
				sim.toast("Day 3 · The air smells heavy with rain.")
			# Gentle atmospheric rain on Day 3 morning if dry
			if not sim.raining():
				sim.rain_end = sim.time + Sim.DAY * 0.28
				sim.next_rain = sim.rain_end + Sim.DAY * 0.7
		4:
			sim.toast("Day 4 · The valley beyond the ferns is calling.")
		5:
			sim.toast("Day 5 · Distant rumbles carry on the wind from across the floodplain.")
		_:
			if day_num >= 6:
				sim.F.act1_done = true
				sim.p.grow_to = Rules.STAGE[0].to

# ---------------- Day 1 Guided Nest Glade Beats ----------------
static func _day1_active(sim: Sim) -> bool:
	if sim == null or sim.F.is_empty() or sim.stage() != 0 or sim.day() != 1 or sim.mode != "play": return false
	if not sim.F.has("out_t"): return false
	if String(sim.F.get("day1_beat", "")) == "done": return false
	if sim.F.has("thief") or sim.F.has("thief_at"): return false
	# Yield immediately if the Egg Thief test/event is imminent
	if sim.time - float(sim.F.get("out_t", sim.time)) > Thief.WAITS - 35.0: return false
	return true

static func day1_roam_limit(sim: Sim) -> float:
	if not _day1_active(sim): return Sim.ROAM
	var beat := String(sim.F.get("day1_beat", "settle"))
	var n := sim.nest_pos()
	match beat:
		"settle", "first_meal": return 135.0
		"sibling_outing":
			var si := int(sim.F.get("day1_spot", -1))
			if si >= 0 and si < sim.spots.size():
				var sp: Dictionary = sim.spots[si]
				return maxf(155.0, Vector2(float(sp.x) - n.x, float(sp.y) - n.y).length() + 48.0)
			return 165.0
		"creek_outing", "dusk_return":
			if sim.water_spot != null:
				return maxf(195.0, (sim.water_spot as Vector2).distance_to(n) + 75.0)
			return 220.0
	return Sim.ROAM

static func day1_cue(sim: Sim) -> String:
	return active_mission(sim)

## Clean, single-line RDR2-style current objective so the player always has narrative direction.
static func active_mission(sim: Sim) -> String:
	if sim == null or sim.F.is_empty() or sim.stage() != 0 or sim.mode != "play": return ""
	if not sim.F.has("out_t"): return ""
	if _day1_active(sim):
		var beat := String(sim.F.get("day1_beat", ""))
		match beat:
			"settle": return "Find your footing around the nest"
			"first_meal": return "Eat beside the nest"
			"sibling_outing":
				var si := int(sim.F.get("day1_spot", -1))
				if si >= 0 and si < sim.spots.size() and Sim.dist(sim.p, sim.spots[si]) < 24.0:
					return "Sniff what your sibling found"
				return "Follow your sibling"
			"creek_outing":
				if sim.water_spot != null and Sim.dist(sim.p, sim.water_spot) < 42.0:
					return "Drink at the water's edge"
				return "Follow your mother to the water"
			"dusk_return":
				if sim.nest_tag() and (sim.night or sim.frac() >= 0.73):
					return "Sleep in the nest until morning"
				return "Follow your mother back to the nest"
	# Day 2+ Act I ongoing narrative objectives (RDR2 camp-style continuity)
	var d := sim.day()
	if sim.night or sim.frac() >= 0.73:
		return "Sleep in the nest until morning" if sim.nest_tag() else "Return to the nest before dark"
	match d:
		2:
			if sim.F.has("thief"):
				return "Stay close to your family until dusk"
			return "Watch over the nest while your mother hunts"
		3:
			if int(sim.F.get("eggs", 0)) > 0 and not sim.F.get("late_one", false):
				return "Stay near the nest — an egg is stirring"
			return "Spend the rainy day with your family"
		4:
			return "Explore toward the river with a sibling"
		5:
			return "Stay alert — something heavy is moving in the valley"
	return ""

static func step_day1(sim: Sim, dt: float) -> void:
	if not _day1_active(sim): return
	var F := sim.F
	var p := sim.p
	var n := sim.nest_pos()
	var m := sim.find_tag("mother")
	var sibs := sim.all_tag("sibling")
	var beat := String(F.get("day1_beat", ""))
	if beat == "":
		F.day1_beat = "settle"
		F.day1_t = sim.time + 12.0
		return
	match beat:
		"settle":
			if sim.time >= float(F.get("day1_t", 0.0)):
				F.day1_beat = "first_meal"
				F.day1_t = sim.time
				# Ensure there is a fresh meal right beside the nest glade
				var meal := sim.near_carcass(n, 70.0)
				if meal == null:
					var mx := n.x + cos(sim.scene.yaw + 0.55) * 18.0
					var my := n.y + sin(sim.scene.yaw + 0.55) * 18.0
					if not sim.biome_at(mx, my).walk:
						var s: Variant = sim.find_spot(n.x, n.y, sim.land_t, 5, 1)
						if s != null: mx = s.x; my = s.y
						else: mx = n.x + 8.0; my = n.y + 8.0
					meal = sim.carcass(mx, my, 65.0, "thesc")
				meal.known = true
				p.food = minf(p.food, 68.0)
				if m != null and m.state != "fight":
					m.head_t = sim.time + 5.0
					sim.say("mother", m, 0.95)
				sim.toast("Your mother rumbles softly beside fresh meat.")
		"first_meal":
			if p.eating != null or bool(F.get("day1_meal_done", false)):
				F.day1_meal_done = true
				if not F.has("day1_meal_t"):
					F.day1_meal_t = sim.time + 6.0
				elif sim.time >= float(F.day1_meal_t):
					# Pick the closest unfinished landmark for Bold sibling's mini-outing
					var best_i := -1
					var bd := 1e9
					for i in sim.spots.size():
						var sp: Dictionary = sim.spots[i]
						if sp.done: continue
						var dd := Vector2(float(sp.x) - n.x, float(sp.y) - n.y).length()
						if dd < bd:
							bd = dd
							best_i = i
					if best_i >= 0 and not sibs.is_empty():
						F.day1_beat = "sibling_outing"
						F.day1_spot = best_i
						F.day1_t = sim.time
						var guide_s: Ent = sibs[0]
						var sp: Dictionary = sim.spots[best_i]
						guide_s.job = "guide"
						guide_s.dpt = Vector2(float(sp.x), float(sp.y))
						guide_s.doing = ""
						sim.say("chirp", guide_s, 0.95)
						sim.toast("Your sibling chirps and trots toward the ferns, glancing back for you.")
					else:
						_start_creek_beat(sim)
		"sibling_outing":
			var si := int(F.get("day1_spot", -1))
			var done_spot := si < 0 or si >= sim.spots.size() or bool(sim.spots[si].done)
			if not done_spot:
				# Also advance if the player sniffed any landmark during the outing
				for sp in sim.spots:
					if sp.done:
						done_spot = true
						break
			if done_spot:
				for s in sibs:
					if s.job == "guide":
						s.job = "idle"
						sim.hop_ent(s, 2.6)
						sim.say("chirp", s, 0.9)
				if not F.has("day1_spot_t"):
					F.day1_spot_t = sim.time + 8.0
				elif sim.time >= float(F.day1_spot_t):
					_start_creek_beat(sim)
			elif not sibs.is_empty():
				var guide_s: Ent = sibs[0]
				if guide_s.job != "guide" and guide_s.job != "play" and guide_s.state != "fight":
					guide_s.job = "guide"
					guide_s.dpt = Vector2(float(sim.spots[si].x), float(sim.spots[si].y))
		"creek_outing":
			if sim.water_spot == null:
				_start_dusk_beat(sim)
				return
			if m != null and m.state != "fight" and m.job != "guide_water" and m.job != "pickup" and m.job != "carry":
				m.job = "guide_water"
			if p.drinking or (sim.at_water_edge(p.x, p.y) and p.water > 96.0):
				if not F.has("day1_drink_t"):
					F.day1_drink_t = sim.time + 8.0
				elif sim.time >= float(F.day1_drink_t):
					_start_dusk_beat(sim)
		"dusk_return":
			if m != null and m.state != "fight" and m.job != "guide_home" and m.job != "pickup" and m.job != "carry":
				m.job = "guide_home"
			# Gently ease the afternoon toward warm golden dusk so sunset arrives naturally as you return home
			if sim.frac() < 0.735 and sim.frac() > 0.25:
				var pace := 6.0 if sim.nest_tag() else 2.6
				sim.time = minf(float(sim.day() - 1) * Sim.DAY + Sim.DAY * 0.74, sim.time + dt * pace)
			if sim.nest_tag() and (sim.night or sim.frac() >= 0.73) and not F.get("day1_sleep_told", false):
				F.day1_sleep_told = true
				sim.toast("Dusk settles over the glade. Curl up in the nest to sleep until morning.")

static func _start_creek_beat(sim: Sim) -> void:
	var F := sim.F
	if sim.water_spot == null:
		_start_dusk_beat(sim)
		return
	F.day1_beat = "creek_outing"
	F.day1_t = sim.time
	sim.p.water = minf(sim.p.water, 72.0)
	var m := sim.find_tag("mother")
	if m != null and m.state != "fight":
		m.job = "guide_water"
		m.doing = ""
		sim.say("mother", m, 0.95)
	sim.toast("Your mother rises and leads the way toward the water.")

static func _start_dusk_beat(sim: Sim) -> void:
	var F := sim.F
	F.day1_beat = "dusk_return"
	F.day1_t = sim.time
	var m := sim.find_tag("mother")
	if m != null and m.state != "fight":
		m.job = "guide_home"
		m.doing = ""
		sim.say("mother", m, 0.9)
	sim.toast("The light is turning gold. Follow your mother back to the nest.")

# ---------------- Stage 0 narrative panel for the Big Map ----------------
static func map_summary(sim: Sim) -> String:
	var d := sim.day()
	var beat := beat_for(d)
	var F := sim.F
	var t := "[font_size=26][b]Act I · Baby[/b][/font_size]\n"
	t += "[color=#ffd890]Day %d — %s[/color]\n" % [d, beat.title]
	t += "[color=#c9bfa4]%s[/color]\n" % beat.note
	var cue := day1_cue(sim)
	if cue != "":
		t += "[color=#9fc27a]Now:[/color] [color=#f3ead2]%s[/color]\n" % cue
	t += "\n"
	t += "[b]Your family[/b]\n"
	var m := sim.find_tag("mother")
	if m and not m.dead:
		var m_note := "near the nest" if sim.mom_near() else "out hunting"
		t += "[color=#9fc27a]●[/color]  Mother   [color=#c9bfa4]%s[/color]\n" % m_note
	else:
		t += "[color=#e0634b]○[/color]  Mother   [color=#c9bfa4]gone[/color]\n"
	var sibs := sim.all_tag("sibling")
	var sib_n := sibs.size()
	if sib_n > 0:
		var limp_note := " (one limping)" if F.get("sib_limp", false) else ""
		t += "[color=#9fc27a]●[/color]  %d %s%s\n" % [sib_n, "sibling" if sib_n == 1 else "siblings", limp_note]
	else:
		t += "[color=#c9bfa4]○[/color]  No siblings left\n"
	var eggs := int(F.get("eggs", 0))
	if eggs > 0:
		t += "[color=#f6e7a8]●[/color]  %d unhatched %s in the nest\n" % [eggs, "egg" if eggs == 1 else "eggs"]
	elif F.get("late_one", false):
		t += "[color=#9fc27a]✓[/color]  The nest's last egg hatched\n"
	else:
		t += "[color=#c9bfa4]○[/color]  No unhatched eggs remain\n"
	# Quiet reflection of permanent story facts
	var notes: Array[String] = []
	if F.get("scar", false): notes.append("You carry a scar from defending the nest.")
	if F.has("thief") and F.thief is Dictionary:
		match String(F.thief.get("choice", "")):
			"run":
				if F.has("thief_at"): notes.append("The thief knows where the nest is.")
			"call": notes.append("Your mother killed the egg thief.")
			"away": notes.append("Something raided the nest while you were away.")
	if not notes.is_empty():
		t += "\n"
		for line in notes:
			t += "[color=#c9bfa4]%s[/color]\n" % line
	t += "\n[color=#c9bfa4]Sleep in the nest at dusk to save at dawn.[/color]"
	return t

# ---------------- Dawn Checkpoint Save / Load ----------------
static func _pack(v: Variant) -> Variant:
	if v is Vector2: return { "__v2": [v.x, v.y] }
	if v is Vector3: return { "__v3": [v.x, v.y, v.z] }
	if v is Vector2i: return { "__v2i": [v.x, v.y] }
	if v is Array:
		var out: Array = []
		for item in v: out.append(_pack(item))
		return out
	if v is Dictionary:
		var out := {}
		for k in v: out[String(k)] = _pack(v[k])
		return out
	return v

static func _unpack(v: Variant) -> Variant:
	if v is Array:
		var out: Array = []
		for item in v: out.append(_unpack(item))
		return out
	if v is Dictionary:
		if v.size() == 1:
			if v.has("__v2"):
				var a: Array = v["__v2"]
				return Vector2(float(a[0]), float(a[1]))
			if v.has("__v3"):
				var a: Array = v["__v3"]
				return Vector3(float(a[0]), float(a[1]), float(a[2]))
			if v.has("__v2i"):
				var a: Array = v["__v2i"]
				return Vector2i(int(a[0]), int(a[1]))
		var out := {}
		for k in v: out[k] = _unpack(v[k])
		return out
	return v

static func build_snapshot(sim: Sim, explored: PackedByteArray = PackedByteArray()) -> Dictionary:
	var p := sim.p
	var dawn_day := sim.day()
	var dawn_time := (dawn_day - 1) * Sim.DAY + Sim.DAY * 0.27
	# Preserve exact time if already past dawn on the same day (e.g. saving right after leaving nest on Day 1)
	if sim.time > dawn_time and sim.time < dawn_day * Sim.DAY - Sim.DAY * 0.15:
		dawn_time = sim.time
	var exp_b64 := ""
	if not explored.is_empty():
		exp_b64 = Marshalls.raw_to_base64(explored.compress(FileAccess.COMPRESSION_DEFLATE))
	var snap := {
		ver = SAVE_VER,
		seed = sim.seed,
		day = dawn_day,
		stage = sim.stage(),
		time = dawn_time,
		wind = sim.wind,
		p = {
			x = p.x, y = p.y, yaw = p.yaw, pitch = p.pitch,
			hp = maxf(p.hp, 45.0), food = maxf(p.food, 55.0), water = maxf(p.water, 60.0), sta = 100.0,
			growth = p.growth, grow_to = p.grow_to,
			cond = p.cond.duplicate(true),
		},
		F = _pack(sim.F),
		seen = sim.seen.duplicate(true),
		chron = _pack(sim.chron),
		explored = exp_b64,
		mother_alive = sim.find_tag("mother") != null,
		sib_count = sim.all_tag("sibling").size(),
	}
	return snap

static func save_dawn(sim: Sim, explored: PackedByteArray = PackedByteArray()) -> bool:
	if sim == null or sim.w == null or sim.mode == "title": return false
	var snap := build_snapshot(sim, explored)
	_mem_save = snap.duplicate(true)
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(snap))
	f.close()
	return true

static func _read_save() -> Dictionary:
	if FileAccess.file_exists(SAVE_PATH):
		var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
		if f != null:
			var parsed: Variant = JSON.parse_string(f.get_as_text())
			f.close()
			if parsed is Dictionary and int(parsed.get("ver", 0)) == SAVE_VER:
				return parsed
	if not _mem_save.is_empty():
		return _mem_save.duplicate(true)
	return {}

static func has_save() -> bool:
	return not _read_save().is_empty()

static func peek_save() -> Dictionary:
	var d := _read_save()
	if d.is_empty(): return {}
	var st := clampi(int(d.get("stage", 0)), 0, Rules.STAGE.size() - 1)
	return {
		day = int(d.get("day", 1)),
		stage = st,
		stage_name = String(Rules.STAGE[st].name),
		seed = int(d.get("seed", 0)),
	}

static func clear_save(clear_disk: bool = true) -> void:
	_mem_save.clear()
	if clear_disk and FileAccess.file_exists(SAVE_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))

static func apply_save(sim: Sim, snap: Dictionary) -> PackedByteArray:
	if snap.is_empty(): return PackedByteArray()
	var seed_val := int(snap.get("seed", sim.seed))
	sim.new_life(seed_val)
	sim.chap_q.clear()
	sim.hatch = null
	sim.mode = "play"
	sim.time = float(snap.get("time", Sim.DAY * 0.33))
	sim.last_day = sim.day()
	sim.wind = float(snap.get("wind", sim.wind))
	sim.night = sim.nightish()
	var saved_F: Dictionary = _unpack(snap.get("F", {}))
	for k in saved_F:
		sim.F[k] = saved_F[k]
	sim.F.story_day = maxi(int(sim.F.get("story_day", 1)), sim.day())
	if not sim.F.has("out_t"):
		sim.F.out_t = Sim.DAY * 0.33
	var sp: Dictionary = snap.get("p", {})
	var p := sim.p
	var n := sim.nest_pos()
	p.x = float(sp.get("x", n.x))
	p.y = float(sp.get("y", n.y))
	if not sim.biome_at(p.x, p.y).walk:
		p.x = n.x; p.y = n.y
	p.yaw = float(sp.get("yaw", p.yaw))
	p.pitch = float(sp.get("pitch", -0.05))
	p.hp = clampf(float(sp.get("hp", 100.0)), 35.0, 100.0)
	p.food = clampf(float(sp.get("food", 75.0)), 35.0, 100.0)
	p.water = clampf(float(sp.get("water", 80.0)), 40.0, 100.0)
	p.sta = 100.0
	p.growth = float(sp.get("growth", Rules.STAGE[sim.stage()].from))
	p.grow_to = float(sp.get("grow_to", p.growth))
	p.dead = false
	p.winded = false
	p.asleep = false
	p.cond = {}
	var sc: Dictionary = sp.get("cond", {})
	for ck in sc:
		if Rules.COND.has(ck): p.cond[ck] = float(sc[ck])
	# Reconcile family cast with saved facts
	var mom_alive := bool(snap.get("mother_alive", true))
	var m := sim.find_tag("mother")
	if m and (not mom_alive or sim.stage() >= 1):
		m.dead = true
	var want_sibs := int(snap.get("sib_count", sim.F.get("sibs", 2)))
	var cur_sibs := sim.all_tag("sibling")
	while cur_sibs.size() > want_sibs:
		var extra: Ent = cur_sibs.pop_back()
		extra.dead = true
	while cur_sibs.size() < want_sibs and sim.stage() < 2:
		cur_sibs.append(sim.add_sib(cur_sibs.size()))
	sim.F.sibs = cur_sibs.size()
	sim.seen = snap.get("seen", sim.seen).duplicate(true)
	sim.chron.clear()
	for entry in _unpack(snap.get("chron", [])):
		if entry is Dictionary: sim.chron.append(entry)
	# Decode explored fog-of-war if present
	var exp_b64 := String(snap.get("explored", ""))
	if exp_b64 != "":
		var raw := Marshalls.base64_to_raw(exp_b64)
		var out := raw.decompress(WorldGen.W * WorldGen.H, FileAccess.COMPRESSION_DEFLATE)
		if out.size() == WorldGen.W * WorldGen.H:
			return out
	return PackedByteArray()
