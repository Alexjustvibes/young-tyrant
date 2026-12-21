class_name Hud
extends CanvasLayer
## Everything drawn over the 3D view: your body, the prompts, messages, the map, and the title, pause,
## chapter and end screens. main.gd owns the game flow; this only shows it. Ported from main.js and index.html.

const ROMAN := ["I", "II", "III", "IV", "V"]
const INK := Color("#f3ead2")
const DIM := Color("#c9bfa4")
const PANEL := Color(0.05, 0.07, 0.06, 0.78)
const RGB := { food = Color8(255, 205, 50), water = Color8(80, 160, 255), mate = Color8(255, 130, 190) }

var game: Node   # main.gd
var sim: Sim

# map
var map_img: Image
var map_tex: ImageTexture
var map_dirty := true
var explored := PackedByteArray()
var big_map := false
var map_z := 3.0
var map_c: Variant = null   # Vector2 in tiles, or null to follow you

# widgets
var root: Control
var stats: Control
var conds: VBoxContainer
var notes: Label
var clock: Label
var foe_box: VBoxContainer
var foe_name: Label
var foe_bar: ProgressBar
var center: Control
var prompt: RichTextLabel
var toast_box: VBoxContainer
var toasts: Array[String] = []
var toast_t := 0.0
var minimap: Control
var flash: ColorRect
var fx_rect: ColorRect
var fx_t := 0.0
var lid_t: ColorRect
var lid_b: ColorRect
var hit_a := 0.0
var hit_t := 0.0
var tell_a := 0.0
var tell_t := 0.0
var look_hint: Label
var nums: Label
var big: Control
var big_map_c: Control
var goals_lbl: RichTextLabel
var body_lbl: RichTextLabel
var title: Control
var seed_in: LineEdit
var pause_menu: Control
var chap: Control
var chap_num: Label
var chap_name: Label
var chap_goal: Label
var end_menu: Control
var end_title: Label
var end_cause: Label
var end_stats: Label
var end_log: RichTextLabel
var keep_btn: Button
var again_btn: Button
var resume_btn: Button
var begin_btn: Button
var keys_lbls: Array[RichTextLabel] = []
var snd_btns: Array[Button] = []
var look_btn: Button
var inv_btn: Button
var restart_btn: Button
var sure_t := 0.0
var loading: Control

func setup(g: Node) -> void:
	game = g
	layer = 1
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var th := Theme.new()
	th.default_font_size = 17
	th.set_color("font_color", "Label", INK)
	th.set_color("default_color", "RichTextLabel", INK)
	th.set_constant("outline_size", "Label", 4)
	th.set_color("font_outline_color", "Label", Color(0, 0, 0, .7))
	th.set_constant("outline_size", "RichTextLabel", 4)
	th.set_color("font_outline_color", "RichTextLabel", Color(0, 0, 0, .7))
	root.theme = th
	_build_play_hud()
	_build_big_map()
	_build_menus()
	loading = ColorRect.new()
	loading.set_anchors_preset(Control.PRESET_FULL_RECT)
	(loading as ColorRect).color = Color("#0b0d0b")
	var ll := _label("Preparing a world…", 26, DIM)
	ll.set_anchors_preset(Control.PRESET_CENTER)
	ll.position = Vector2(-200, -20)
	ll.size = Vector2(400, 40)
	ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	loading.add_child(ll)
	loading.visible = false
	root.add_child(loading)

# ---------------- building ----------------
func _label(text: String, size: int = 17, col: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _panel(c: Color = PANEL) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.set_corner_radius_all(10)
	sb.set_content_margin_all(18)
	p.add_theme_stylebox_override("panel", sb)
	return p

func _button(text: String, cb: Callable, go: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(260, 42)
	b.add_theme_font_size_override("font_size", 19)
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("#8a5a2e") if go else Color(1, 1, 1, .08)
	sb.set_corner_radius_all(8)
	b.add_theme_stylebox_override("normal", sb)
	var sh := sb.duplicate() as StyleBoxFlat
	sh.bg_color = sb.bg_color.lightened(.2)
	b.add_theme_stylebox_override("hover", sh)
	var sf := sh.duplicate() as StyleBoxFlat
	sf.border_color = INK
	sf.set_border_width_all(2)
	b.add_theme_stylebox_override("focus", sf)
	b.add_theme_stylebox_override("pressed", sh)
	b.pressed.connect(cb)
	return b

func _build_play_hud() -> void:
	# your body, top left
	stats = Control.new()
	stats.position = Vector2(18, 16)
	stats.size = Vector2(260, 120)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.draw.connect(_draw_stats)
	root.add_child(stats)
	conds = VBoxContainer.new()
	conds.position = Vector2(18, 134)
	conds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(conds)
	# the one you are fighting, top middle
	foe_box = VBoxContainer.new()
	foe_box.set_anchors_preset(Control.PRESET_CENTER_TOP)
	foe_box.position = Vector2(-160, 16)
	foe_box.custom_minimum_size = Vector2(320, 0)
	foe_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foe_name = _label("", 16)
	foe_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foe_box.add_child(foe_name)
	foe_bar = ProgressBar.new()
	foe_bar.custom_minimum_size = Vector2(320, 10)
	foe_bar.show_percentage = false
	foe_bar.max_value = 1.0
	var fg := StyleBoxFlat.new()
	fg.bg_color = Color("#d0563e")
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0, 0, 0, .5)
	foe_bar.add_theme_stylebox_override("fill", fg)
	foe_bar.add_theme_stylebox_override("background", bg)
	foe_box.add_child(foe_bar)
	foe_box.visible = false
	root.add_child(foe_box)
	# the map, the clock and plain words for where you stand, top right
	minimap = Control.new()
	minimap.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	minimap.position = Vector2(-186, 16)
	minimap.size = Vector2(170, 170)
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.draw.connect(func() -> void: _draw_map(minimap, false))
	root.add_child(minimap)
	clock = _label("", 16)
	clock.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	clock.position = Vector2(-186, 190)
	clock.size = Vector2(170, 24)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(clock)
	notes = _label("", 15, DIM)
	notes.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	notes.position = Vector2(-306, 214)
	notes.size = Vector2(290, 80)
	notes.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	root.add_child(notes)
	# the middle: a dot to aim with, your breath, which way blows come from
	center = Control.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.draw.connect(_draw_center)
	root.add_child(center)
	# what you can do right now, bottom middle
	prompt = RichTextLabel.new()
	prompt.bbcode_enabled = true
	prompt.fit_content = true
	prompt.scroll_active = false
	prompt.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	prompt.position = Vector2(-260, -190)
	prompt.size = Vector2(520, 170)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_theme_font_size_override("normal_font_size", 19)
	prompt.add_theme_font_size_override("bold_font_size", 19)
	root.add_child(prompt)
	# messages, bottom left
	toast_box = VBoxContainer.new()
	toast_box.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	toast_box.position = Vector2(22, -170)
	toast_box.size = Vector2(520, 150)
	toast_box.alignment = BoxContainer.ALIGNMENT_END
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)
	look_hint = _label("Click to look around", 18)
	look_hint.set_anchors_preset(Control.PRESET_CENTER)
	look_hint.position = Vector2(-120, 40)
	look_hint.size = Vector2(240, 30)
	look_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look_hint.visible = false
	root.add_child(look_hint)
	nums = _label("", 13)
	nums.position = Vector2(18, 300)
	nums.visible = false
	root.add_child(nums)
	fx_rect = ColorRect.new()
	fx_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	fx_rect.color = Color(0, 0, 0, 0)
	fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fx_rect)
	flash = ColorRect.new()
	flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(.6, .05, .03, 0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)
	for top in [true, false]:
		var lid := ColorRect.new()
		lid.color = Color("#050302")
		lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(lid)
		if top: lid_t = lid
		else: lid_b = lid

func _build_big_map() -> void:
	big = Control.new()
	big.set_anchors_preset(Control.PRESET_FULL_RECT)
	big.visible = false
	root.add_child(big)
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.03, 0.03, .86)
	big.add_child(shade)
	big_map_c = Control.new()
	big_map_c.draw.connect(func() -> void: _draw_map(big_map_c, true))
	big_map_c.gui_input.connect(_big_map_input)
	big.add_child(big_map_c)
	goals_lbl = RichTextLabel.new()
	goals_lbl.bbcode_enabled = true
	goals_lbl.fit_content = true
	goals_lbl.position = Vector2(24, 20)
	goals_lbl.size = Vector2(330, 500)
	goals_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.add_child(goals_lbl)
	body_lbl = RichTextLabel.new()
	body_lbl.bbcode_enabled = true
	body_lbl.fit_content = true
	body_lbl.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	body_lbl.position = Vector2(-354, 20)
	body_lbl.size = Vector2(330, 600)
	body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.add_child(body_lbl)
	var bar := _label("WASD or drag to move the map   ·   Q / E or wheel to zoom   ·   C centres it   ·   M closes", 15, DIM)
	bar.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	bar.position = Vector2(-400, -36)
	bar.size = Vector2(800, 24)
	bar.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	big.add_child(bar)

func _menu(title_text: String) -> Array:
	var holder := CenterContainer.new()
	holder.set_anchors_preset(Control.PRESET_FULL_RECT)
	holder.visible = false
	var shade := ColorRect.new()
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0, 0, 0, .55)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	holder.set_meta("shade", shade)
	shade.visible = false
	root.add_child(holder)
	var p := _panel()
	holder.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	if title_text != "":
		var t := _label(title_text, 40)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
	return [holder, v]

func _keys_label() -> RichTextLabel:
	var k := RichTextLabel.new()
	k.bbcode_enabled = true
	k.fit_content = true
	k.custom_minimum_size = Vector2(620, 0)
	k.add_theme_font_size_override("normal_font_size", 15)
	k.add_theme_font_size_override("bold_font_size", 15)
	keys_lbls.append(k)
	return k

func _build_menus() -> void:
	var m := _menu("Young tyrant")
	title = m[0]
	var v: VBoxContainer = m[1]
	var sub := _label("You are a young Tyrannosaurus. Live through it.", 18, DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	begin_btn = _button("Hatch", func() -> void: game.on_begin(seed_in.text), true)
	v.add_child(begin_btn)
	seed_in = LineEdit.new()
	seed_in.placeholder_text = "World seed (leave empty for this one)"
	seed_in.custom_minimum_size = Vector2(260, 36)
	v.add_child(seed_in)
	var sb := _button("Sound: on", func() -> void: game.toggle_sound())
	snd_btns.append(sb)
	v.add_child(sb)
	v.add_child(_keys_label())
	m = _menu("Paused")
	pause_menu = m[0]
	v = m[1]
	resume_btn = _button("Resume", func() -> void: game.resume(), true)
	v.add_child(resume_btn)
	sb = _button("Sound: on", func() -> void: game.toggle_sound())
	snd_btns.append(sb)
	v.add_child(sb)
	look_btn = _button("", func() -> void: game.cycle_look())
	v.add_child(look_btn)
	inv_btn = _button("", func() -> void: game.toggle_invert())
	v.add_child(inv_btn)
	restart_btn = _button("Start a new life", _restart)
	v.add_child(restart_btn)
	v.add_child(_keys_label())
	# the chapter card
	chap = CenterContainer.new()
	chap.set_anchors_preset(Control.PRESET_FULL_RECT)
	chap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chap.visible = false
	root.add_child(chap)
	var cv := VBoxContainer.new()
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chap.add_child(cv)
	chap_num = _label("I", 30, DIM)
	chap_name = _label("", 54)
	chap_goal = _label("", 22, DIM)
	for l: Label in [chap_num, chap_name, chap_goal]:
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cv.add_child(l)
	# the end of a life
	m = _menu("")
	end_menu = m[0]
	v = m[1]
	end_title = _label("", 40)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_title)
	end_cause = _label("", 18, DIM)
	end_cause.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_cause.custom_minimum_size = Vector2(620, 0)
	end_cause.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_cause)
	end_stats = _label("", 17)
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_stats)
	end_log = RichTextLabel.new()
	end_log.bbcode_enabled = true
	end_log.custom_minimum_size = Vector2(620, 200)
	end_log.add_theme_font_size_override("normal_font_size", 15)
	v.add_child(end_log)
	keep_btn = _button("Keep living here", func() -> void: game.keep_living(), true)
	v.add_child(keep_btn)
	again_btn = _button("Live another life", func() -> void: game.begin(randi()), true)
	v.add_child(again_btn)
	v.add_child(_button("Same world again", func() -> void: game.begin(sim.seed)))

func _restart() -> void:
	if sure_t > 0:
		game.begin(randi())
		return
	sure_t = 3.0
	restart_btn.text = "Press again to give up this life"

func show_menu(c: Control, on: bool) -> void:
	c.visible = on
	if c.has_meta("shade"): (c.get_meta("shade") as Control).visible = on

func set_options(sound_off: bool, look_name: String, invert: bool) -> void:
	for b in snd_btns: b.text = "Sound: off" if sound_off else "Sound: on"
	look_btn.text = "Look speed: " + look_name.to_lower()
	inv_btn.text = "Invert look: " + ("on" if invert else "off")

# ---------------- messages ----------------
func toast(t: String) -> void:
	if toasts.size() and toasts[toasts.size() - 1] == t: return
	toasts.append(t)
	if toasts.size() > 3: toasts.pop_front()
	toast_t = 5.2
	_render_toasts()

func clear_toasts() -> void:
	toasts.clear()
	_render_toasts()

func _render_toasts() -> void:
	for c in toast_box.get_children(): c.queue_free()
	for t in toasts:
		var l := _label(t, 18)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(520, 0)
		toast_box.add_child(l)

func fx(kind: String) -> void:
	fx_t = .35 if kind == "jaws" else .2
	fx_rect.color = Color(0, 0, 0, .5) if kind == "jaws" else Color(.35, .3, .25, .25)

func hit_dir(a: float) -> void:
	hit_a = a
	hit_t = .9

func tell(a: float) -> void:
	tell_a = a
	tell_t = .7

# ---------------- the map ----------------
func init_map() -> void:
	explored = PackedByteArray()
	explored.resize(WorldGen.W * WorldGen.H)
	map_img = Image.create(WorldGen.W, WorldGen.H, false, Image.FORMAT_RGBA8)
	map_img.fill(Color(0, 0, 0, 0))
	map_tex = ImageTexture.create_from_image(map_img)
	map_dirty = false

func reveal(x: float, y: float, r: int) -> void:
	if explored.is_empty(): return
	var tx := floori(x / WorldGen.T)
	var ty := floori(y / WorldGen.T)
	for dy in range(-r, r + 1):
		for dx in range(-r, r + 1):
			if dx * dx + dy * dy > r * r: continue
			var X := tx + dx
			var Y := ty + dy
			if X < 0 or Y < 0 or X >= WorldGen.W or Y >= WorldGen.H: continue
			var i := Y * WorldGen.W + X
			if explored[i]: continue
			explored[i] = 1
			var c: Array = WorldGen.BIOME[sim.w.t[i]].c
			map_img.set_pixel(X, Y, Color8(c[0], c[1], c[2]))
			map_dirty = true

func zoom_map(f: float) -> void: map_z = clampf(map_z * f, 1, 8)

func pan_map(x: float, y: float, dt: float) -> void:
	if not x and not y: return
	var span := WorldGen.W / map_z
	if map_c == null: map_c = Vector2(sim.p.x / WorldGen.T, sim.p.y / WorldGen.T)
	var c: Vector2 = map_c
	map_c = Vector2(clampf(c.x + x * span * .7 * dt, span / 2, WorldGen.W - span / 2), clampf(c.y + y * span * .7 * dt, span / 2, WorldGen.H - span / 2))

var _drag: Variant = null
func _big_map_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed: zoom_map(1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed: zoom_map(1 / 1.15)
		elif mb.button_index == MOUSE_BUTTON_LEFT: _drag = mb.position if mb.pressed else null
	elif ev is InputEventMouseMotion and _drag != null:
		var mm := ev as InputEventMouseMotion
		var k := 1.0 / big_map_c.size.x / .7
		pan_map(-mm.relative.x * k, -mm.relative.y * k, 1)

func _icon_dot(c: Control, at: Vector2, r: float, col: Color) -> void:
	c.draw_circle(at, r + 1.5, Color(0.03, 0.04, 0.03, .85))
	c.draw_circle(at, r, col)

func _draw_map(c: Control, bigv: bool) -> void:
	if not sim or explored.is_empty(): return
	if map_dirty:
		map_tex.update(map_img)
		map_dirty = false
	var s := c.size.x
	var W := WorldGen.W
	var H := WorldGen.H
	var T := WorldGen.T
	var p := sim.p
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#0b1210"))
	var span := W / map_z if bigv else 70.0
	var cc: Vector2 = map_c if bigv and map_c != null else Vector2(p.x / T, p.y / T)
	var sx := clampf(cc.x - span / 2, 0, W - span)
	var sy := clampf(cc.y - span / 2, 0, H - span)
	var k := s / span
	c.draw_texture_rect_region(map_tex, Rect2(Vector2.ZERO, Vector2(s, s)), Rect2(sx, sy, span, span))
	var X := func(x: float) -> float: return (x / T - sx) * k
	var Y := func(y: float) -> float: return (y / T - sy) * k
	var font := ThemeDB.fallback_font
	var label := func(t: String, at: Vector2, col: Color) -> void:
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, -1, 14).x
		c.draw_string_outline(font, at - Vector2(w / 2, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, .7))
		c.draw_string(font, at - Vector2(w / 2, 0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
	var px := 1.0 if bigv else .8
	# scents you have picked up, fading
	var keep: Array[Dictionary] = []
	for q in sim.scents:
		if sim.time - q.t < Sim.SCENT_LIFE: keep.append(q)
	sim.scents = keep
	for q in sim.scents:
		var a := 1 - maxf(0, (sim.time - q.t) / Sim.SCENT_LIFE - .5) * 1.7
		var at := Vector2(X.call(q.x), Y.call(q.y))
		var r: float = q.r / T * k
		var col: Color = RGB.get(q.kind, Color.WHITE)
		c.draw_circle(at, r, Color(col, .3 * a))
		c.draw_arc(at, r * .85, 0, TAU, 32, Color(col, .85 * a), 1.5 * px)
	for key: String in sim.w.L:
		if sim.seen.get(key, false):
			var L: Vector2i = sim.w.L[key]
			var at := Vector2(X.call(L.x * T + 8), Y.call(L.y * T + 8))
			c.draw_circle(at, 3 * px, INK)
			if bigv: label.call(String(WorldGen.NAMES.get(key, key)), at - Vector2(0, 8), INK)
	# what your goals point at: things to find as a baby, ground to mark as an adult, your own nest
	if sim.stage() == 0:
		for q in sim.spots:
			if q.get("done", false): continue
			var at := Vector2(X.call(q.x), Y.call(q.y))
			var r := (10.0 if bigv else 7.0) * px
			_icon_dot(c, at, r, Color("#f6e7a8"))
			c.draw_string(font, at + Vector2(-r * .45, r * .55), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, int(r * 1.6), Color("#20180a"))
	if sim.stage() == 3:
		for q in sim.marks:
			var at := Vector2(X.call(q.x), Y.call(q.y))
			var r := (9.0 if bigv else 6.0) * px
			var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
			c.draw_colored_polygon(pts, Color("#9fc27a") if q.get("done", false) else Color("#f6e7a8"))
			if bigv: label.call("Marked" if q.get("done", false) else "Mark here", at - Vector2(0, r + 4), INK)
	if sim.F.get("home") != null:
		var hm: Variant = sim.F.home
		var at := Vector2(X.call(hm.x), Y.call(hm.y))
		_icon_dot(c, at, (9.0 if bigv else 7.0) * px, INK)
		if bigv: label.call("Your nest", at - Vector2(0, 14), INK)
	for e in sim.ents:
		if e.sp == "carcass" and e.known and not e.dead: _icon_dot(c, Vector2(X.call(e.x), Y.call(e.y)), (6.0 if bigv else 5.0) * px, Color("#e8785a"))
	for e in sim.ents:
		if not e.dead and sim.kin(e) and e.state != "leave":
			_icon_dot(c, Vector2(X.call(e.x), Y.call(e.y)), (5.0 if e.tag == "mother" or e.tag == "mate" else 3.4) * px, Color("#8ee08a"))
	if sim.raid_now != null and int(sim.time * 3) % 2:
		var hm: Variant = sim.F.get("home") if sim.F.get("home") != null else Vector2(p.x, p.y)
		c.draw_arc(Vector2(X.call(hm.x), Y.call(hm.y)), 16 * px, 0, TAU, 32, Color("#ff7a5c"), 3 * px)
	# you: an arrowhead pointing where you look
	var me := Vector2(X.call(p.x), Y.call(p.y))
	var arrow := PackedVector2Array()
	for v: Vector2 in [Vector2(8, 0), Vector2(-5, 5), Vector2(-2.5, 0), Vector2(-5, -5)]: arrow.append(me + v.rotated(p.yaw) * px * 1.3)
	c.draw_colored_polygon(arrow, Color("#fff6e0"))
	arrow.append(arrow[0])
	c.draw_polyline(arrow, Color("#1a0f0a"), 1.4)
	# the wind: a pale chevron on the rim, pointing where your scent drifts
	if not bigv and not sim.raining():
		var r := s / 2 - 9
		var at := Vector2(s / 2, s / 2) + Vector2(cos(sim.wind), sin(sim.wind)) * r
		var ch := PackedVector2Array()
		for v: Vector2 in [Vector2(7, 0), Vector2(-5, 6), Vector2(-2, 0), Vector2(-5, -6)]: ch.append(at + v.rotated(sim.wind))
		c.draw_colored_polygon(ch, Color("#dcecff"))
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0, 0, 0, .6), false, 2)

func set_big_map(on: bool) -> void:
	big_map = on
	map_c = null
	big.visible = on
	for c: Control in [stats, conds, minimap, clock, notes, prompt, toast_box]: c.visible = not on
	if on: fill_map()

func fill_map() -> void:
	var st := sim.stage()
	var goals := sim.goals_now()
	var t := "[font_size=28][b]%s[/b][/font_size]\n[color=#c9bfa4]%s[/color]\n\n" % [Rules.STAGE[st].name, Rules.STAGE[st].goal]
	var all := true
	for g in goals:
		if not g.done: all = false
		var tail := "Done" if g.done else ("%d of %d" % [g.n, g.need] if g.need > 1 else "")
		t += "%s  %s   [color=#c9bfa4]%s[/color]\n" % ["[color=#9fc27a]✓[/color]" if g.done else "○", g.label, tail]
	t += "\n[color=#c9bfa4]%s[/color]" % ("All done. You will grow up once you are safe." if all else "Every goal you finish makes you grow.")
	goals_lbl.text = t
	var p := sim.p
	var word := func(v: float) -> String: return "good" if v > 70 else "fair" if v > 35 else "low" if v > 12 else "very low"
	var b := "[font_size=24][b]Your body[/b][/font_size]\n"
	for row: Array in [["Health", p.hp], ["Food", p.food], ["Water", p.water], ["Breath", p.sta]]:
		b += "%s: %s\n" % [row[0], word.call(row[1])]
	var list := sim.conditions()
	if list.is_empty(): b += "\nNo injuries or sickness.\n"
	for k in list: b += "\n[b]%s[/b]\n[color=#c9bfa4]%s[/color]\n" % [Rules.COND[k].name, Rules.COND[k].tip]
	if sim.raining(): b += "\n[color=#9fc8ff]It is raining. Nothing can smell you.[/color]"
	body_lbl.text = b
	var vs := get_viewport().get_visible_rect().size
	var side := 2 * 354.0 + 40 if vs.x > 1000 else 20.0
	var size := maxf(160, minf(vs.x - side, vs.y - 90))
	big_map_c.position = Vector2((vs.x - size) / 2, (vs.y - size) / 2 - 10)
	big_map_c.size = Vector2(size, size)

# ---------------- each frame ----------------
func _draw_stats() -> void:
	if not sim or sim.p == null or sim.F.is_empty(): return
	var p := sim.p
	var st := sim.stage()
	var font := ThemeDB.fallback_font
	var stg: Dictionary = Rules.STAGE[st]
	var rows := [["Health", p.hp, Color("#d0563e"), 30.0], ["Food", p.food, Color("#c99a52"), 22.0], ["Water", p.water, Color("#5aa3b0"), 22.0], [stg.name, (p.growth - stg.from) / (stg.to - stg.from) * 100, Color("#b9c98a"), -1.0]]
	for i in rows.size():
		var r: Array = rows[i]
		var y := 6.0 + i * 26
		var low: bool = r[1] < r[3]
		stats.draw_string_outline(font, Vector2(0, y + 14), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, .7))
		stats.draw_string(font, Vector2(0, y + 14), r[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("#ff9a80") if low else INK)
		stats.draw_rect(Rect2(86, y + 3, 150, 10), Color(0, 0, 0, .5))
		stats.draw_rect(Rect2(86, y + 3, 150 * clampf(r[1] / 100.0, 0, 1), 10), r[2])

func _draw_center() -> void:
	if not sim or sim.p == null or sim.mode != "play" or big_map: return
	var c := center.size / 2
	center.draw_circle(c, 2.2, Color(1, 1, 1, .6))
	var p := sim.p
	if p.sta < 99:   # your breath, a ring that empties
		var col := Color("#ff8a6a") if p.winded or p.sta < 20 else Color(1, 1, 1, .55)
		center.draw_arc(c, 16, -PI / 2, -PI / 2 + TAU * p.sta / 100, 40, col, 3)
	for it: Array in [[hit_a, hit_t / .9, Color("#ff5a3c")], [tell_a, tell_t / .7, Color("#ffd27a")]]:
		if it[1] <= 0: continue
		var a: float = it[0] - PI / 2
		var at := c + Vector2(cos(a), sin(a)) * 90
		var tri := PackedVector2Array()
		for v: Vector2 in [Vector2(16, 0), Vector2(-6, 11), Vector2(-6, -11)]: tri.append(at + v.rotated(a))
		center.draw_colored_polygon(tri, Color(it[2], clampf(it[1], 0, 1)))

func step(dt: float) -> void:
	if not sim: return
	if toast_t > 0:
		toast_t -= dt
		if toast_t <= 0 and toasts.size():
			toasts.pop_front()
			_render_toasts()
			if toasts.size(): toast_t = 5.2
	if sure_t > 0:
		sure_t -= dt
		if sure_t <= 0: restart_btn.text = "Start a new life"
	fx_t = maxf(0, fx_t - dt)
	if fx_t <= 0: fx_rect.color.a = 0
	hit_t = maxf(0, hit_t - dt)
	tell_t = maxf(0, tell_t - dt)
	flash.color.a = sim.flash if not game.reduced else 0.0
	var vs := get_viewport().get_visible_rect().size
	var k: float = game.view.lid_k
	lid_t.position = Vector2(0, (k - 1) * vs.y * .51)
	lid_t.size = Vector2(vs.x, vs.y * .51)
	lid_b.position = Vector2(0, vs.y - k * vs.y * .51)
	lid_b.size = Vector2(vs.x, vs.y * .51)
	center.queue_redraw()
	if big_map: big_map_c.queue_redraw()

func set_play_visible(on: bool) -> void:
	for c: Control in [stats, conds, minimap, clock, notes, center, prompt, toast_box]: c.visible = on

## the slower part, ten times a second
func refresh(prompts: Array, track: String, pad_on: bool, mouse_free: bool) -> void:
	var p := sim.p
	var F := sim.F
	stats.queue_redraw()
	minimap.queue_redraw()
	for c in conds.get_children(): c.queue_free()
	for kc in sim.conditions():
		var l := _label(Rules.COND[kc].name, 16, Color("#ff9a80"))
		conds.add_child(l)
	var calm := p.hidden
	for e in sim.ents:
		if not e.dead and e.target is Player and e.state == "fight" and Sim.dist(e, p) < 60: calm = false
	var list: Array[String] = []
	if sim.raining(): list.append("Raining: nothing can smell you")
	if sim.carry != null: list.append("In your mother's jaws")
	elif p.asleep: list.append("Asleep")
	elif calm: list.append("Hidden, resting" if p.resting else "Hidden")
	elif p.resting: list.append("Crouching in the open")
	elif p.crouch: list.append("Crouching")
	if p.meat > 0: list.append("Carrying meat")
	if F.get("herd_t", 0.0) > sim.time: list.append("The herd is watching over you")
	notes.text = "\n".join(list)
	var td := sim.tod()
	clock.text = "Day %d · %s" % [sim.day(), td.capitalize()]
	var f: Ent = sim.foe if sim.foe != null and not sim.foe.dead and not sim.foe.swimmer else null
	foe_box.visible = f != null and not big_map
	if f:
		foe_name.text = "Male Tyrannosaurus" if f.tag == "male" else String(f.S.name)
		foe_bar.value = clampf(f.hp / f.max_hp, 0, 1)
	var html := ""
	for v: Dictionary in prompts: html += "[bgcolor=#00000088] [b][color=#ffd890]%s[/color][/b]  %s [/bgcolor]\n" % [game.key_name(v.k), v.label]
	if prompts.is_empty() and track != "": html += "[color=#c9bfa4]%s[/color]" % track
	if html != "": html = "[center]" + html + "[/center]"
	prompt.text = html
	prompt.visible = html != "" and (sim.mode == "play" or (sim.hatch != null and sim.mode == "hatch")) and not big_map
	look_hint.visible = mouse_free and not pad_on and sim.mode == "play" and not big_map
	if big_map: fill_map()
	if nums.visible:
		var alive := 0
		for e in sim.ents:
			if not e.dead and e.sp != "carcass": alive += 1
		nums.text = "seed %d  fps %d  animals %d  growth %.1f  hp %d  vis %.2f\n%s" % [sim.seed, Engine.get_frames_per_second(), alive, p.growth, p.hp, sim.visibility(), str(F)]

# ---------------- chapters and endings ----------------
func show_chapter(n: int) -> void:
	var st := sim.stage()
	chap_num.text = ROMAN[n - 1] if n - 1 < ROMAN.size() else str(n)
	chap_name.text = Rules.STAGE[st].name
	chap_goal.text = Rules.STAGE[st].goal
	chap.visible = true
	chap.modulate.a = 0
	var tw := create_tween()
	tw.tween_property(chap, "modulate:a", 1.0, .8)
	tw.tween_interval(2.4)
	tw.tween_property(chap, "modulate:a", 0.0, .8)

func show_end(full: bool) -> void:
	var p := sim.p
	var st := sim.stage()
	end_title.text = "The land is yours" if full else "Your life ended"
	var cause := p.cause if p.cause != "" else "lost"
	var verb := "" if cause.begins_with("starved") or cause.begins_with("died") or cause.begins_with("bled") else "were "
	end_cause.text = "You fed your young, marked your ground and drove off everything that came for them. One day they will walk away from you, too." if full else "On day %d, as %s, you %s%s." % [sim.day(), ["a baby", "a juvenile", "a subadult", "an adult"][st], verb, cause]
	var goals := sim.goals_now()
	var done := 0
	for g in goals:
		if g.done: done += 1
	end_stats.text = "Days lived %d   ·   Reached %s   ·   Goals done %d of %d   ·   Rivals beaten %d" % [sim.day(), Rules.STAGE[st].name, done, goals.size(), int(sim.F.get("males_beaten", 0))]
	var txt := ""
	for c in sim.chron:
		if c.has("ch"): txt += "\n[b]Chapter %s: %s[/b]\n" % [ROMAN[c.ch - 1] if c.ch - 1 < ROMAN.size() else str(c.ch), Rules.STAGE[mini(3, c.ch - 1)].name]
		else: txt += "[color=#c9bfa4]Day %d[/color]  %s\n" % [c.day, c.t]
	end_log.text = txt + "\n[color=#c9bfa4]World seed %d[/color]" % sim.seed
	keep_btn.visible = full
	show_menu(end_menu, true)
	set_play_visible(false)
	(keep_btn if full else again_btn).grab_focus()

## the list of controls, in words that fit the stage you are in. On the title it covers the whole life.
func build_keys(title_mode: bool, pad: bool) -> void:
	var st := -1 if title_mode else sim.stage()
	var F := sim.F
	var k := func(a: String) -> String: return "[b][color=#ffd890]%s[/color][/b]" % game.key_label(a, pad)
	var rows: Array = [
		["[b][color=#ffd890]Sticks[/color][/b]" if pad else "[b][color=#ffd890]WASD[/color][/b]", "Left stick walks, right stick looks" if pad else "Walk. Move the mouse to look"],
		[k.call("run"), "Hold to run (or click the left stick)" if pad else "Run"],
		[k.call("interact"), "Do what the prompt says: eat, drink, play, sleep, stare something down"],
		[k.call("bite"), "Bite"],
	]
	if title_mode: rows.append([k.call("claw") + " " + k.call("tail"), "Claw (learned as a juvenile), tail swipe (subadult)"])
	elif st >= 1: rows.append([k.call("claw"), "Claw" if F.get("claw", false) else "Claw (you have not learned it yet)"])
	if not title_mode and st >= 2: rows.append([k.call("tail"), "Tail swipe, hits what is behind you"])
	rows.append([k.call("crouch"), "Crouch to hide, keep still to heal. In a fight: dodge (hold it to crouch)"] if pad else [k.call("crouch") + " " + k.call("dodge"), "Crouch to hide, keep still to heal. Space dodges"])
	rows.append([k.call("sniff"), "Sniff: pink is a female, yellow food, blue water, red hunts you" if st >= 2 else "Sniff: yellow is food, blue water, red hunts you. Footprints show too"])
	rows.append([k.call("call"), "Call for help when you are young. Threaten when you are grown" if title_mode else ("Call for help" if st == 0 else "Call for help. Only a sibling nearby can come" if st == 1 else "Threaten")])
	if title_mode: rows.append([k.call("food"), "Call others to food as a baby. Call for a mate when you are grown"])
	elif st == 0: rows.append([k.call("food"), "Call your family to food"])
	elif st >= 2: rows.append([k.call("food"), "Attract a mate"])
	if not title_mode and st == 3: rows.append([k.call("carry"), "Pick up meat for your young"])
	rows.append([k.call("map"), "Map, goals and health. " + ("Options pauses" if pad else "P pauses")])
	var t := ""
	for r: Array in rows: t += "%s   %s\n" % [r[0], r[1]]
	for l in keys_lbls: l.text = t
