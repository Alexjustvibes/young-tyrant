extends Node3D
## Young tyrant: the game flow and the controls. sim.gd is the living world, view.gd what you see,
## hud.gd what is drawn over it, audio.gd what you hear. This file connects them to you. Ported from main.js.

const LOOK := [["Slow", 1.5], ["Normal", 2.4], ["Fast", 3.4], ["Very fast", 4.6]]   # turn rate in radians a second at full stick
const VOL_STEPS := [100, 75, 50, 25, 0]
const QUALITY_NAMES := ["Balanced", "High", "Ultra"]
## every action has a key and a PlayStation button; prompts follow whichever was used last
const KEY := {
	interact = ["E", "Cross"], crouch = ["C", "Circle"], dodge = ["Space", "Circle"], sniff = ["Q", "Square"], call = ["V", "Triangle"],
	food = ["B", "D-pad down"], carry = ["X", "D-pad right"], bite = ["Click", "R2"], claw = ["Right-click", "R1"], tail = ["R", "L1"],
	map = ["M", "Touchpad"], run = ["Shift", "L2"],
}

var sim: Sim
var view: View
var hud: Hud
var sfx: Sfx
var light_debug: LightDebug = null
var cinematic_debug: CinematicDebug = null
var opening: Opening = null            # while the opening scene plays
var seen_opening := false              # then it can be skipped from its first second, also in later sessions
var thief: Thief = null                # while the egg thief is at the nest
var straight_there := false            # "thief" typed as the world seed: past the opening, to the choice
var reduced := false
var dynamic_hud := true
var third_person := true
var sound_off := false
var master_vol := 100
var amb_vol := 100
var quality := 1
var look_speed := 1
var invert := false
var paused_from := "play"
var prompts: Array[Dictionary] = []
var hud_t := 0.0
var stop := 0.0
var hit_seen := 0.0
var atk_seen := 0.0
var flash_seen := 0.0
var fight_t := -9.0
var circle_t := 0.0
var now := 0.0
# the controller
var pad_on := false
var pad_dev := -1
var pad_down: Dictionary = {}
var pad_run_tog := false
var pad_mx := 0.0
var pad_my := 0.0

## what the simulation asks of the screen and the speakers
class Hooks extends SimUI:
	var g: Node
	func _init(game: Node) -> void: g = game
	func toast(t: String) -> void: g.hud.toast(t)
	func play(kind: String, pan: float = 0.0, vol: float = 1.0, behind: bool = false) -> void: g.sfx.play(kind, pan, vol, behind)
	func fx(kind: String) -> void:
		g.hud.fx(kind)
	func burst(x: float, y: float, h: float, o: Dictionary = {}) -> void: g.view.burst(x, y, h, o)
	func ripple(x: float, y: float, r: float) -> void: g.view.ripple(x, y, r)
	func hit_dir(e: Object) -> void: g.hud.hit_dir(g.sim.rel_angle(e))
	func tell(e: Object) -> void:
		g.hud.tell(g.sim.rel_angle(e))
		g.rumble(.15, .35, 120)
		if g.sim.in_fight() and not g.sim.F.get("told_dodge", false):
			g.sim.F.told_dodge = true
			g.hud.toast("Move and press %s to dodge a blow." % g.key_name("dodge"))
	func end(kind: String) -> void: g.end_life(kind)
	func reveal(x: float, y: float, r: int) -> void: g.hud.reveal(x, y, r)
	func drop(e: Object) -> void: g.view.drop_view(e)
	func scent(found: Array, way: Variant) -> void: g.view.show_scent(found, way)
	func vomit() -> void:
		g.sfx.play("splash", 0, .5)
		g.sim.roll = .12
		var p: Player = g.sim.p
		g.view.burst(p.x + cos(p.yaw) * 4, p.y + sin(p.yaw) * 4, .1, { n = 14, color = "#8a8a3a", spread = .8, up = .5, size = .04 })
	func built() -> void: g.view.build_places()
	func new_life() -> void: g.on_new_life()
	func rumble(strong: float, weak: float, ms: int) -> void: g.rumble(strong, weak, ms)
	func cue(e: Object, vol: float) -> void: g.hud.cue_dir(g.sim.rel_angle(e), clampf(vol, 0.25, 1.0))
	func goal_progress(_id: String, label: String, n: int, need: int, done: bool) -> void: g.hud.show_goal_progress(label, n, need, done)
	func dawn(day_num: int) -> void: g.on_dawn(day_num)
	func key_name(action: String) -> String: return g.key_name(action)

func _ready() -> void:
	randomize()
	_load_opts()
	sim = Sim.new()
	sim.ui = Hooks.new(self)
	sfx = Sfx.new()
	add_child(sfx)
	view = View.new()
	view.sim = sim
	view.play_sound = func(k: String, p: float, v: float) -> void: sfx.play(k, p, v)
	add_child(view)
	hud = Hud.new()
	hud.sim = sim
	add_child(hud)
	hud.setup(self)
	light_debug = LightDebug.new()
	add_child(light_debug)
	light_debug.setup(self, view)
	cinematic_debug = CinematicDebug.new()
	add_child(cinematic_debug)
	cinematic_debug.setup(self, view)
	_apply_opts()
	get_viewport().size_changed.connect(_on_resize)
	_loading(_to_title)

## a dark screen with a line of text while a world is made, so the window never looks frozen
func _loading(fn: Callable) -> void:
	hud.loading.visible = true
	await get_tree().process_frame
	await get_tree().process_frame
	fn.call()
	hud.loading.visible = false

func _to_title() -> void:
	sim.new_life(randi() % 1000000000)
	sim.mode = "title"
	sim.stand_clear()
	sim.chron.clear()
	sim.chap_q.clear()
	hud.clear_toasts()
	hud.show_menu(hud.title, true)
	hud.set_play_visible(false)
	hud.seed_in.placeholder_text = "World seed (this one is %d)" % sim.seed
	hud.set_save_info(Story.peek_save())
	hud.build_keys(true, pad_on)
	(hud.continue_btn if hud.continue_btn.visible else hud.begin_btn).grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func on_new_life() -> void:
	if opening: opening.close()
	opening = null
	if thief: thief.close()
	thief = null
	fight_t = -9
	hit_seen = 0.0
	atk_seen = 0.0
	flash_seen = 0.0
	stop = 0.0
	hud.clear_toasts()
	hud.init_map()
	sim.p.third_person = third_person
	view.build_scene()
	view.set_quality(quality)
	_hide_overlays()
	hud.build_keys(false, pad_on)

func _hide_overlays() -> void:
	for m: Control in [hud.title, hud.end_menu, hud.pause_menu]: hud.show_menu(m, false)
	hud.chap.visible = false
	hud.set_big_map(false)
	hud.set_play_visible(true)

func begin(seed_value: int) -> void:
	Story.clear_save(false)
	_loading(func() -> void:
		sim.new_life(seed_value)
		_capture())

func _restore_dawn() -> void:
	var snap := Story._read_save()
	if snap.is_empty(): return
	_loading(func() -> void:
		var exp_bytes := Story.apply_save(sim, snap)
		if not exp_bytes.is_empty(): hud.restore_explored(exp_bytes)
		view.show_wrecks()
		hud.toast("Day %d · Dawn." % sim.day())
		_capture())

func continue_life() -> void:
	_restore_dawn()

func wake_at_dawn() -> void:
	_restore_dawn()

func _save_dawn() -> void:
	if sim == null or sim.mode != "play" or opening != null or thief != null: return
	Story.save_dawn(sim, hud.explored)

func on_dawn(_day_num: int) -> void:
	if sim.mode != "play": return
	_save_dawn()
	hud.peek_clock(4.5)

func on_begin(text: String) -> void:
	var v := text.strip_edges()
	straight_there = v.to_lower() == "thief"
	if straight_there: v = ""
	if v == "": begin(sim.seed)
	elif v.is_valid_int(): begin(int(v))
	else:   # any words make a world: FNV-1a, the same as the browser version
		var h := 2166136261
		for ch in v.to_utf8_buffer(): h = WorldGen.imul(h ^ ch, 16777619)
		begin(WorldGen.u32(h))

func keep_living() -> void:
	hud.show_menu(hud.end_menu, false)
	hud.set_play_visible(true)
	sim.mode = "play"
	_capture()

func key_name(a: String) -> String: return key_label(a, pad_on)
func key_label(a: String, pad: bool) -> String:
	var k: Array = KEY.get(a, [a, a])
	return k[1] if pad else k[0]

# ---------------- options ----------------
func _load_opts() -> void:
	var cf := ConfigFile.new()
	if cf.load("user://options.cfg") == OK:
		look_speed = clampi(int(cf.get_value("pad", "speed", 1)), 0, LOOK.size() - 1)
		invert = bool(cf.get_value("pad", "invert", false))
		sound_off = bool(cf.get_value("sound", "off", false))
		master_vol = clampi(int(cf.get_value("sound", "master", 100)), 0, 100)
		amb_vol = clampi(int(cf.get_value("sound", "ambience", 100)), 0, 100)
		reduced = bool(cf.get_value("access", "reduced", false))
		dynamic_hud = bool(cf.get_value("hud", "dynamic", true))
		third_person = bool(cf.get_value("camera", "third_person", true))
		seen_opening = bool(cf.get_value("story", "seen_opening", false))
		quality = clampi(int(cf.get_value("video", "quality", 1)), 0, QUALITY_NAMES.size() - 1)

func _apply_opts() -> void:
	if sfx:
		sfx.set_muted(sound_off)
		sfx.set_master_vol(master_vol / 100.0)
		sfx.set_ambience_vol(amb_vol / 100.0)
	if view:
		view.reduced = reduced
		view.set_quality(quality)
	if sim and sim.p:
		sim.p.third_person = third_person
	if hud:
		hud.set_options(sound_off, LOOK[look_speed][0], invert)
		hud.set_extra_options(master_vol, amb_vol, reduced, QUALITY_NAMES[quality])
		hud.set_hud_mode(dynamic_hud)
		hud.set_camera_mode(third_person)

func _save_opts() -> void:
	var cf := ConfigFile.new()
	cf.set_value("pad", "speed", look_speed)
	cf.set_value("pad", "invert", invert)
	cf.set_value("sound", "off", sound_off)
	cf.set_value("sound", "master", master_vol)
	cf.set_value("sound", "ambience", amb_vol)
	cf.set_value("access", "reduced", reduced)
	cf.set_value("hud", "dynamic", dynamic_hud)
	cf.set_value("camera", "third_person", third_person)
	cf.set_value("video", "quality", quality)
	cf.set_value("story", "seen_opening", seen_opening)
	cf.save("user://options.cfg")
	_apply_opts()

func saw_opening() -> void:
	if seen_opening: return
	seen_opening = true
	_save_opts()
func toggle_sound() -> void:
	sound_off = not sound_off
	_save_opts()
func cycle_master_vol() -> void:
	var idx := VOL_STEPS.find(master_vol)
	master_vol = VOL_STEPS[(idx + 1) % VOL_STEPS.size()]
	if master_vol > 0 and sound_off: sound_off = false
	_save_opts()
func cycle_amb_vol() -> void:
	var idx := VOL_STEPS.find(amb_vol)
	amb_vol = VOL_STEPS[(idx + 1) % VOL_STEPS.size()]
	_save_opts()
func toggle_reduced() -> void:
	reduced = not reduced
	_save_opts()
func toggle_dynamic_hud() -> void:
	dynamic_hud = not dynamic_hud
	_save_opts()
func toggle_camera() -> void:
	third_person = not third_person
	_save_opts()
	if sim and sim.mode == "play":
		hud.toast("Third-person view" if third_person else "First-person view")
func cycle_quality() -> void:
	quality = (quality + 1) % QUALITY_NAMES.size()
	_save_opts()
func cycle_look() -> void:
	look_speed = (look_speed + 1) % LOOK.size()
	_save_opts()
func toggle_invert() -> void:
	invert = not invert
	_save_opts()
func ui_sfx(kind: String) -> void:
	if sfx: sfx.play_ui("ui_" + kind)

# ---------------- feel ----------------
func rumble(strong: float, weak: float, ms: int) -> void:
	if pad_on and pad_dev >= 0: Input.start_joy_vibration(pad_dev, weak, strong, ms / 1000.0)

func _capture() -> void:
	if light_debug != null and light_debug.open: return
	if not pad_on and sim.mode in ["play", "hatch", "scene", "chapter"]: Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

# ---------------- chapters, hatching and endings ----------------
func show_chapter(n: int) -> void:
	sim.mode = "chapter"
	sim.chap_end = now + (2.6 if reduced else 4.2)
	hud.show_chapter(n)
	if n == 1:
		view.start_hatch()
		opening = Opening.new()
		opening.begin(self)

func hatch_push() -> void:
	if opening: opening.press()

func skip_opening() -> void:
	if opening: opening.finish()

## Is the main button down right now? Holding it skips the opening.
func holding() -> bool:
	return Input.is_physical_key_pressed(KEY_E) or Input.is_physical_key_pressed(KEY_SPACE) or (pad_on and pad_down.get("cross", false))

func end_life(kind: String) -> void:
	if kind == "full":
		_show_end(true)
		return
	sim.mode = "dying"
	sim.die_at = now + 2.1
	if hud.big_map: hud.set_big_map(false)
	hud.prompt.visible = false
	sfx.play("crunch", 0, 1)
	rumble(1, 1, 500)

func _show_end(full: bool) -> void:
	sim.mode = "end"
	hud.set_big_map(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	hud.show_end(full)

# ---------------- pause ----------------
func pause() -> void:
	if not sim.mode in ["play", "hatch", "scene"]: return
	if hud.big_map: toggle_map()
	paused_from = sim.mode
	sim.mode = "pause"
	hud.build_keys(false, pad_on)
	hud.show_menu(hud.pause_menu, true)
	hud.resume_btn.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

func resume() -> void:
	if sim.mode != "pause": return
	sim.mode = paused_from
	hud.show_menu(hud.pause_menu, false)
	_capture()

func toggle_map() -> void:
	if sim.mode != "play": return
	hud.set_big_map(not hud.big_map)
	if hud.big_map: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else: _capture()

func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and sim and not pad_on: pause()

# ---------------- each frame ----------------
func _process(delta: float) -> void:
	if sim.w == null or view.world == null: return
	var real := delta
	var dt := minf(.05, real)
	now += real
	_poll_pad(minf(.12, real / maxf(.01, Engine.time_scale)))
	if straight_there and opening and sim.mode == "hatch":
		skip_opening()
		sim.F.out_t = sim.time - Thief.WAITS + 3
		straight_there = false
	if sim.mode == "play" and opening == null and thief == null and Thief.due(self):
		thief = Thief.new()
		thief.begin(self)
	if sim.mode == "play" and sim.chap_q.size(): show_chapter(sim.chap_q.pop_front())
	if sim.mode == "chapter" and now >= sim.chap_end:
		hud.chap.visible = false
		sim.mode = "hatch" if sim.hatch != null else "play"
		if sim.hatch != null: view.lid_k = .98
	if sim.mode == "play" and not hud.big_map:
		var kf := (1.0 if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN) else 0.0)
		var ks := (1.0 if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT) else 0.0)
		sim.input_f = clampf(kf - pad_my, -1, 1)
		sim.input_s = clampf(ks + pad_mx, -1, 1)
		var pad_run: bool = pad_on and (pad_down.get("l2", false) or pad_run_tog)
		sim.input_run = Input.is_physical_key_pressed(KEY_SHIFT) or pad_run
		if sim.in_fight(): fight_t = sim.time
		if sim.p.crouch and sim.input_run and sim.input_f > .5 and sim.p.sta > 10: sim.p.crouch = false   # running stands you up
		stop -= real
		if stop <= 0:
			for i in maxi(1, sim.time_scale):
				if sim.mode != "play": break
				sim.tick(dt)
		if sim.last_atk_t > 0.0 and sim.last_atk_t != atk_seen:
			atk_seen = sim.last_atk_t
			view.trigger_attack(sim.last_atk_kind)
			if sim.last_atk_kind == "tail": hud.fx("tail")
		if sim.last_hit and sim.last_hit != hit_seen:
			hit_seen = sim.last_hit
			var tier := sim.hit_tier
			if not reduced:
				stop = 0.095 if tier >= 3 else (0.062 if tier == 2 else 0.038)
			view.add_trauma(0.68 if tier >= 3 else (0.42 if tier == 2 else 0.22))
			if tier >= 3: rumble(.85, .95, 190)
			elif tier == 2: rumble(.55, .75, 130)
			else: rumble(.25, .55, 85)
		if sim.flash > flash_seen + .01:
			view.add_trauma(clampf(sim.flash * .75, .2, .7))
			rumble(clampf(sim.flash, .4, 1), .5, int(160 + sim.flash * 160))
		flash_seen = sim.flash
	if sim.mode == "dying" and now > sim.die_at: _show_end(false)
	if sim.mode == "title": sim.p.yaw += dt * .05
	if opening: opening.before(dt)
	if thief: thief.before(dt)
	if sim.mode != "pause" and sim.mode != "chapter": view.step_hatch(dt)
	view.step_bits(0.0 if sim.mode == "pause" or hud.big_map else dt)
	if hud.big_map: _map_keys(dt)
	if not ((opening or thief) and sim.mode == "pause"):   # a paused scene holds its last picture
		view.render(now, dt)
		if opening:
			opening.after()
			if opening.done:
				opening = null
				_save_dawn()
		if thief:
			thief.after()
			if thief.done:
				thief = null
				_save_dawn()
	sim.shake = maxf(0, sim.shake - dt * 2)
	sim.roll *= maxf(0, 1 - dt * 8)
	sim.punch = maxf(0, sim.punch - dt * 5)
	if sim.flash > 0: sim.flash = maxf(0, sim.flash - dt * 1.5)
	hud.step(dt)
	hud_t -= dt
	if hud_t <= 0:
		hud_t = .1
		if sim.mode != "title":
			if (opening and opening.handing < 0) or (thief and thief.handing < 0): prompts = []
			else: prompts = sim.verbs()
			hud.refresh(prompts, sim.track_at() if prompts.is_empty() else "", pad_on, Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not _any_debug_open())
		sfx.ambience(sim.night, sim.raining(), sim.near_water(sim.p.x, sim.p.y, 3), .5 + sin(sim.wind * 3) * .5, .1)
		sfx.set_tension(sim.danger_level() if sim.mode == "play" else 0.0, sim.mode == "play" and sim.p.hp < 32.0 and sim.p.hp > 0.0, sim.river_proximity(), .1)

func _map_keys(dt: float) -> void:
	var z := (1.0 if Input.is_physical_key_pressed(KEY_EQUAL) or Input.is_physical_key_pressed(KEY_E) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_MINUS) or Input.is_physical_key_pressed(KEY_Q) else 0.0)
	if z: hud.zoom_map(exp(z * 1.6 * dt))
	var x := (1.0 if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT) else 0.0)
	var y := (1.0 if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN) else 0.0) - (1.0 if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP) else 0.0)
	hud.pan_map(x, y, dt)

# ---------------- actions ----------------
func _playing() -> bool: return sim.mode == "play" and not hud.big_map

func _do_verb(k: String) -> bool:
	prompts = sim.verbs()
	for v in prompts:
		if v.k == k:
			(v.act as Callable).call()
			hud_t = 0
			return true
	return false

func interact() -> void:
	if opening and sim.mode in ["hatch", "scene"]:
		opening.press()
		return
	if _playing(): _do_verb("interact")

func carry() -> void:
	if _playing(): _do_verb("carry")

func toggle_crouch() -> void:
	if _playing() and sim.carry == null: sim.p.crouch = not sim.p.crouch

## Circle crouches. In a fight it dodges instead; hold it to crouch.
func circle() -> void:
	if not _playing(): return
	var fighting := sim.in_fight() if sim.p.crouch else (sim.in_fight() or sim.time < fight_t + 2.5)
	if fighting:
		sim.p.crouch = false
		sim.dodge()
		circle_t = now
	else: toggle_crouch()

func _attack(kind: String) -> void:
	if _playing(): sim.attack(kind)
func _dodge() -> void:
	if _playing(): sim.dodge()
func _sniff() -> void:
	if _playing(): sim.sniff()
func _call() -> void:
	if _playing(): sim.call_out()
func _call2() -> void:
	if _playing(): sim.call2()
func _on_resize() -> void:
	if hud.big_map: hud.fill_map()

func _any_debug_open() -> bool:
	return (light_debug != null and light_debug.open) or (cinematic_debug != null and cinematic_debug.open)

# ---------------- keyboard and mouse ----------------
func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey:
		var k := ev as InputEventKey
		if not k.pressed or k.echo: return
		_set_pad(false)
		var code := k.physical_keycode
		if code == KEY_F3 or code == KEY_F8:
			if light_debug != null: light_debug.toggle()
			get_viewport().set_input_as_handled()
			return
		if code == KEY_F4 or code == KEY_F9:
			if cinematic_debug != null: cinematic_debug.toggle()
			get_viewport().set_input_as_handled()
			return
		if code == KEY_ESCAPE or code == KEY_P:
			if _any_debug_open():
				if light_debug != null and light_debug.open: light_debug.set_open(false)
				if cinematic_debug != null and cinematic_debug.open: cinematic_debug.set_open(false)
				get_viewport().set_input_as_handled()
				return
			if sim.mode == "pause": resume()
			elif hud.big_map: toggle_map()
			elif sim.mode in ["play", "hatch", "scene"]: pause()
			get_viewport().set_input_as_handled()
			return
		if sim.mode in ["hatch", "scene"]:
			if code == KEY_E or code == KEY_SPACE: interact()
			elif thief and code == KEY_F: thief.choose("attack")
			elif thief and code == KEY_SHIFT: thief.choose("run")
			elif thief and code == KEY_V: thief.choose("call")
			return
		if sim.mode != "play": return
		if hud.big_map:
			if code == KEY_M: toggle_map()
			if code == KEY_C: hud.map_c = null
			return
		if _any_debug_open(): return
		match code:
			KEY_E: interact()
			KEY_X: carry()
			KEY_SPACE: _dodge()
			KEY_C: toggle_crouch()
			KEY_F: _attack("bite")
			KEY_G: _attack("claw")
			KEY_R: _attack("tail")
			KEY_Q: _sniff()
			KEY_V: _call()
			KEY_B: _call2()
			KEY_M: toggle_map()
			KEY_TAB: toggle_camera()
			KEY_H: hud.peek_hud(4.5)
			KEY_N: hud.nums.visible = not hud.nums.visible
	elif ev is InputEventMouseMotion:
		var mm := ev as InputEventMouseMotion
		if _any_debug_open():
			if Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and sim.mode == "play" and not sim.p.asleep:
				sim.p.yaw += mm.relative.x * .0025
				sim.p.pitch = clampf(sim.p.pitch - mm.relative.y * .0025, -1.1, 1.1)
			return
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and sim.mode in ["play", "hatch", "scene"] and not hud.big_map:
			if opening and opening.handing < 0:
				opening.look(Vector2(mm.relative.x, -mm.relative.y) * .0018)
				return
			if thief and thief.handing < 0:
				thief.look(Vector2(mm.relative.x, -mm.relative.y) * .0018)
				return
			if sim.p.asleep: return
			sim.p.yaw += mm.relative.x * .0025
			sim.p.pitch = clampf(sim.p.pitch - mm.relative.y * .0025, -1.1, 1.1)
	elif ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if not mb.pressed: return
		if _any_debug_open(): return
		_set_pad(false)
		if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
			if sim.mode in ["play", "hatch", "scene", "chapter"] and not hud.big_map: _capture()
			if not (thief and thief.choosing()): return   # a choice is never lost to catching the pointer
		if sim.mode in ["hatch", "scene"]:
			if thief and mb.button_index == MOUSE_BUTTON_LEFT: thief.choose("attack")
			interact()
			return
		if mb.button_index == MOUSE_BUTTON_LEFT: _attack("bite")
		elif mb.button_index == MOUSE_BUTTON_RIGHT: _attack("claw")

# ---------------- the controller ----------------
func _set_pad(on: bool) -> void:
	if pad_on == on: return
	pad_on = on
	hud_t = 0
	if on:
		if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED: Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	else:
		pad_mx = 0; pad_my = 0
		pad_run_tog = false
	hud.build_keys(sim.mode == "title", on)

static func _dead(v: Vector2) -> Vector2:
	var l := v.length()
	if l < .15: return Vector2.ZERO
	return v / l * minf(1, (l - .15) / .85)

const BUTTONS := { cross = JOY_BUTTON_A, circle = JOY_BUTTON_B, square = JOY_BUTTON_X, triangle = JOY_BUTTON_Y, l1 = JOY_BUTTON_LEFT_SHOULDER, r1 = JOY_BUTTON_RIGHT_SHOULDER,
	create = JOY_BUTTON_BACK, options = JOY_BUTTON_START, l3 = JOY_BUTTON_LEFT_STICK, r3 = JOY_BUTTON_RIGHT_STICK, up = JOY_BUTTON_DPAD_UP, down = JOY_BUTTON_DPAD_DOWN,
	left = JOY_BUTTON_DPAD_LEFT, right = JOY_BUTTON_DPAD_RIGHT, touchpad = JOY_BUTTON_TOUCHPAD }

func _poll_pad(dt: float) -> void:
	pad_mx = 0; pad_my = 0
	var pads := Input.get_connected_joypads()
	if pad_dev >= 0 and not pad_dev in pads:   # unplugged, asleep or out of battery
		pad_dev = -1
		pad_down = {}
		if pad_on:
			_set_pad(false)
			pause()
	for d in pads:   # the pad that was touched last is the one in use
		if d == pad_dev: continue
		for b: int in BUTTONS.values():
			if Input.is_joy_button_pressed(d, b):
				pad_dev = d
				pad_down = {}
				break
	if pad_dev < 0: return
	var was := pad_down
	var down := {}
	for n: String in BUTTONS: down[n] = Input.is_joy_button_pressed(pad_dev, BUTTONS[n])
	down.l2 = Input.get_joy_axis(pad_dev, JOY_AXIS_TRIGGER_LEFT) > .5
	down.r2 = Input.get_joy_axis(pad_dev, JOY_AXIS_TRIGGER_RIGHT) > .5
	pad_down = down
	var left := _dead(Vector2(Input.get_joy_axis(pad_dev, JOY_AXIS_LEFT_X), Input.get_joy_axis(pad_dev, JOY_AXIS_LEFT_Y)))
	var right := _dead(Vector2(Input.get_joy_axis(pad_dev, JOY_AXIS_RIGHT_X), Input.get_joy_axis(pad_dev, JOY_AXIS_RIGHT_Y)))
	var hit := func(n: String) -> bool: return down.get(n, false) and not was.get(n, false)
	var any := false
	for n: String in down:
		if hit.call(n): any = true
	if any or left.length() > .3 or right.length() > .3: _set_pad(true)
	if not pad_on: return
	if hit.call("options"):
		if sim.mode == "pause": resume()
		elif sim.mode in ["play", "hatch", "scene"]: pause()
		return
	if sim.mode in ["pause", "end", "title"]:   # menus: Godot's own focus moves with the d-pad and stick
		if hit.call("circle") and sim.mode == "pause": resume()
		return
	if sim.mode in ["hatch", "scene"]:
		_pad_look(right, dt)
		if thief and hit.call("r2"): thief.choose("attack")
		elif thief and hit.call("l2"): thief.choose("run")
		elif thief and hit.call("triangle"): thief.choose("call")
		elif hit.call("cross") or hit.call("r2"): interact()
		return
	if sim.mode != "play": return
	if hud.big_map:
		for n: String in ["circle", "up", "touchpad", "create"]:
			if hit.call(n):
				toggle_map()
				return
		var z := (1.0 if down.r2 or down.r1 else 0.0) - (1.0 if down.l2 or down.l1 else 0.0)
		if z: hud.zoom_map(exp(z * 1.6 * dt))
		if hit.call("r3") or hit.call("cross"): hud.map_c = null
		hud.pan_map(clampf(left.x + right.x, -1, 1), clampf(left.y + right.y, -1, 1), dt)
		return
	pad_mx = left.x
	pad_my = left.y
	_pad_look(right, dt)
	if hit.call("l3"): pad_run_tog = not pad_run_tog
	if left == Vector2.ZERO: pad_run_tog = false
	if circle_t and down.circle and now - circle_t > .42:
		circle_t = 0
		sim.p.crouch = true
	if not down.circle: circle_t = 0
	var press := { cross = interact, circle = circle, square = _sniff, triangle = _call,
		r2 = func() -> void: _attack("bite"), r1 = func() -> void: _attack("claw"), l1 = func() -> void: _attack("tail"), down = _call2,
		left = func() -> void: hud.peek_hud(4.5), right = carry, r3 = toggle_camera, up = toggle_map, touchpad = toggle_map, create = toggle_map }
	for n: String in press:
		if hit.call(n):
			(press[n] as Callable).call()
			if sim.mode != "play": break

func _pad_look(st: Vector2, dt: float) -> void:
	if st == Vector2.ZERO: return
	var rate: float = LOOK[look_speed][1]
	if opening and opening.handing < 0:
		opening.look(Vector2(st.x, -st.y * .65 * (-1.0 if invert else 1.0)) * rate * .6 * dt)
		return
	if thief and thief.handing < 0:
		thief.look(Vector2(st.x, -st.y * .65 * (-1.0 if invert else 1.0)) * rate * .6 * dt)
		return
	if sim.p.asleep: return
	sim.p.yaw += st.x * rate * dt
	sim.p.pitch = clampf(sim.p.pitch - st.y * rate * .65 * dt * (-1.0 if invert else 1.0), -1.1, 1.1)
