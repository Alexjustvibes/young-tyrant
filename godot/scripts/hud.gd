class_name Hud
extends CanvasLayer
## Everything drawn over the 3D view: your body, the prompts, messages, the map, and the title, pause,
## chapter and end screens. main.gd owns the game flow; this only shows it.

const ROMAN := ["I", "II", "III", "IV", "V"]
const INK := Color("#f3ead2")
const DIM := Color("#c9bfa4")
const AMBER := Color("#ffd890")
const SAGE := Color("#9fc27a")
const TERRA := Color("#d0563e")
const FOOD_COL := Color("#c99a52")
const WATER_COL := Color("#5aa3b0")
const PANEL := Color(0.055, 0.075, 0.062, 0.84)
const PANEL_DARK := Color(0.04, 0.055, 0.046, 0.90)
const BORDER := Color(0.86, 0.78, 0.58, 0.30)
const BORDER_HI := Color(1.0, 0.85, 0.56, 0.94)
const RGB := { food = Color8(255, 205, 50), water = Color8(80, 160, 255), mate = Color8(255, 130, 190) }
const SEVERE_CONDS := ["bleeding", "infection", "starving", "dehydrated"]
const LOW_HP := 30.0
const LOW_FOOD := 22.0
const LOW_WATER := 22.0
const NEED_RED := Color("#d82822")
const NEED_RED_HI := Color("#ff473e")
const NEED_RED_RIM := Color("#f23c34")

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

# public widgets (kept 100% backward-compatible with main.gd and tests)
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
var dawn_btn: Button
var again_btn: Button
var resume_btn: Button
var continue_btn: Button
var begin_btn: Button
var keys_lbls: Array[RichTextLabel] = []
var snd_btns: Array[Button] = []
var look_btn: Button
var inv_btn: Button
var restart_btn: Button
var sure_t := 0.0
var loading: Control

# new settings buttons & banners
var master_btn: Button
var amb_btn: Button
var reduced_btn: Button
var hud_btn: Button
var cam_btn: Button
var qual_btn: Button
var qual_btns: Array[Button] = []
var goal_banner: PanelContainer

# internal visual state
var _same_btn: Button
var _title_snd_btn: Button
var _title_qual_btn: Button
var _pause_snd_btn: Button
var _goal_lbl: RichTextLabel
var _goal_sb: StyleBoxFlat
var _goal_t := 0.0
var _goal_dur := 3.6
var _goal_base_y := 86.0
var _foe_trail_bar: ProgressBar
var _foe_trail := 1.0
var _foe_trail_hold := 0.0
var _last_foe: Ent = null
var _notes_sb: StyleBoxFlat
var _notes_empty: StyleBoxEmpty
var _map_left: PanelContainer
var _map_right: PanelContainer
var _map_hint: RichTextLabel
var _legend_c: Control
var _chap_tw: Tween
var _ui_t := 0.0
var _vitals_ready := false
var _disp_hp := 100.0
var _disp_food := 100.0
var _disp_water := 100.0
var _disp_grow := 0.0
var _trail_hp := 100.0
var _hp_flash_t := 0.0
var _fx_kind := ""
var _fx_dur := 0.35
var _cues: Array[Dictionary] = []
var _last_conds: Array[String] = []
var _pad_cache := false
var _play_on := true
var _sb_stats_card: StyleBoxFlat
var _sb_bar_bg: StyleBoxFlat
var _sb_bar_fill: StyleBoxFlat
var _sb_bar_trail: StyleBoxFlat
var dynamic_hud := true
var _hud_peek_t := 0.0
var _clock_peek_t := 0.0
var _hud_alpha := 0.0
var _map_alpha := 0.0
var _need_a := { hp = 0.0, food = 0.0, water = 0.0 }

func _is_reduced() -> bool:
	return bool(game.get("reduced")) if game != null else false

func _ui_sfx(kind: String) -> void:
	if game != null and game.has_method("ui_sfx"):
		game.ui_sfx(kind)

func _anchor(c: Control, al: float, at: float, ar: float, ab: float, ol: float, ot: float, or_: float, ob: float) -> void:
	c.anchor_left = al
	c.anchor_top = at
	c.anchor_right = ar
	c.anchor_bottom = ab
	c.offset_left = ol
	c.offset_top = ot
	c.offset_right = or_
	c.offset_bottom = ob

func _make_sb(bg: Color, radius: int = 10, border: Color = Color(0, 0, 0, 0), bw: int = 0, pad_h: int = 0, pad_v: int = 0) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	if pad_h > 0 or pad_v > 0:
		sb.content_margin_left = pad_h
		sb.content_margin_right = pad_h
		sb.content_margin_top = pad_v
		sb.content_margin_bottom = pad_v
	return sb

func setup(g: Node) -> void:
	game = g
	layer = 1
	root = Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)
	var th := Theme.new()
	var ui_font := FontVariation.new()
	ui_font.base_font = ThemeDB.fallback_font
	var sys_fb := SystemFont.new()
	sys_fb.font_names = PackedStringArray(["Segoe UI Symbol", "Segoe UI", "Noto Sans Symbols2", "DejaVu Sans", "Arial Unicode MS", "sans-serif"])
	ui_font.fallbacks = [sys_fb]
	th.default_font = ui_font
	th.default_font_size = 16
	th.set_color("font_color", "Label", INK)
	th.set_color("default_color", "RichTextLabel", INK)
	th.set_constant("outline_size", "Label", 4)
	th.set_color("font_outline_color", "Label", Color(0.02, 0.03, 0.02, 0.78))
	th.set_constant("outline_size", "RichTextLabel", 4)
	th.set_color("font_outline_color", "RichTextLabel", Color(0.02, 0.03, 0.02, 0.78))
	th.set_color("font_color", "Button", INK)
	th.set_color("font_hover_color", "Button", Color("#fff8e6"))
	th.set_color("font_focus_color", "Button", Color("#fff8e6"))
	th.set_color("font_pressed_color", "Button", AMBER)
	root.theme = th
	_init_shared_styles()
	_build_play_hud()
	_build_big_map()
	_build_menus()
	loading = ColorRect.new()
	loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	(loading as ColorRect).color = Color("#0a0d0b")
	var lcc := CenterContainer.new()
	lcc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	loading.add_child(lcc)
	var lvb := VBoxContainer.new()
	lvb.add_theme_constant_override("separation", 8)
	lcc.add_child(lvb)
	var ll := _label("Preparing a world…", 26, INK)
	ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lvb.add_child(ll)
	var lsub := _label("Hell Creek, 66 million years ago", 15, DIM)
	lsub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lvb.add_child(lsub)
	loading.visible = false
	root.add_child(loading)

func _init_shared_styles() -> void:
	_sb_stats_card = _make_sb(PANEL, 10, BORDER, 1)
	_sb_stats_card.shadow_color = Color(0, 0, 0, 0.32)
	_sb_stats_card.shadow_size = 6
	_sb_stats_card.shadow_offset = Vector2(0, 2)
	_sb_bar_bg = _make_sb(Color(0.015, 0.025, 0.02, 0.78), 5, Color(1, 0.96, 0.85, 0.10), 1)
	_sb_bar_fill = _make_sb(TERRA, 4)
	_sb_bar_trail = _make_sb(Color(1.0, 0.95, 0.86, 0.88), 4)
	_notes_sb = _make_sb(Color(0.045, 0.065, 0.055, 0.76), 8, BORDER, 1, 10, 6)
	_notes_empty = StyleBoxEmpty.new()

# ---------------- building ----------------
func _label(text: String, size: int = 16, col: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l

func _divider(col: Color = Color(AMBER, 0.42), h: float = 2.0) -> ColorRect:
	var d := ColorRect.new()
	d.color = col
	d.custom_minimum_size = Vector2(0, h)
	d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return d

func _panel(c: Color = PANEL, pad_h: int = 22, pad_v: int = 18) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _make_sb(c, 12, BORDER, 1, pad_h, pad_v)
	sb.shadow_color = Color(0, 0, 0, 0.48)
	sb.shadow_size = 14
	sb.shadow_offset = Vector2(0, 5)
	p.add_theme_stylebox_override("panel", sb)
	return p

func _button(text: String, cb: Callable, go: bool = false, compact: bool = false) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_ALL
	b.custom_minimum_size = Vector2(260, 36 if compact else 42)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 16 if compact else 18)
	var base := Color("#8a5a2e") if go else Color(0.14, 0.18, 0.155, 0.72)
	var sb := _make_sb(base, 8, Color(AMBER, 0.55) if go else Color(INK, 0.18), 1, 14, 6)
	b.add_theme_stylebox_override("normal", sb)
	var sh := sb.duplicate() as StyleBoxFlat
	sh.bg_color = base.lightened(0.16)
	sh.border_color = Color(AMBER, 0.75)
	b.add_theme_stylebox_override("hover", sh)
	var sf := sb.duplicate() as StyleBoxFlat
	sf.bg_color = base.lightened(0.22)
	sf.border_color = BORDER_HI
	sf.set_border_width_all(3)
	sf.shadow_color = Color(1.0, 0.84, 0.50, 0.36)
	sf.shadow_size = 6
	b.add_theme_stylebox_override("focus", sf)
	var sp := sb.duplicate() as StyleBoxFlat
	sp.bg_color = base.darkened(0.12)
	sp.border_color = AMBER
	sp.set_border_width_all(2)
	b.add_theme_stylebox_override("pressed", sp)
	b.pressed.connect(func() -> void:
		_ui_sfx("click")
		cb.call())
	b.focus_entered.connect(func() -> void:
		if b.is_visible_in_tree(): _ui_sfx("move"))
	return b

func _build_play_hud() -> void:
	# 1. Center overlay (crosshair, breath, combat arcs, stalker cues, low-HP vignette, directional fx)
	# Placed early in z-order so HUD cards and prompts stay crisp on top
	center = Control.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.draw.connect(_draw_center)
	root.add_child(center)

	# 2. Top-left Low-Need Icon Meters (red icon-only gauges, shown only when very low)
	stats = Control.new()
	_anchor(stats, 0.0, 0.0, 0.0, 0.0, 18.0, 14.0, 210.0, 66.0)
	stats.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stats.draw.connect(_draw_stats)
	root.add_child(stats)

	# Conditions pills directly below Low-Need icons
	conds = VBoxContainer.new()
	_anchor(conds, 0.0, 0.0, 0.0, 0.0, 18.0, 68.0, 300.0, 340.0)
	conds.add_theme_constant_override("separation", 5)
	conds.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(conds)

	# 3. Top-center Enemy Health Frame (foe_box)
	foe_box = VBoxContainer.new()
	_anchor(foe_box, 0.5, 0.0, 0.5, 0.0, -174.0, 16.0, 174.0, 74.0)
	foe_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var foe_card := PanelContainer.new()
	foe_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var foe_sb := _make_sb(PANEL, 10, Color(TERRA, 0.55), 1, 14, 8)
	foe_sb.shadow_color = Color(0, 0, 0, 0.35)
	foe_sb.shadow_size = 6
	foe_card.add_theme_stylebox_override("panel", foe_sb)
	foe_box.add_child(foe_card)
	var foe_in := VBoxContainer.new()
	foe_in.add_theme_constant_override("separation", 5)
	foe_in.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foe_card.add_child(foe_in)
	foe_name = _label("", 15, INK)
	foe_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	foe_in.add_child(foe_name)
	var bar_stack := Control.new()
	bar_stack.custom_minimum_size = Vector2(316, 12)
	bar_stack.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foe_in.add_child(bar_stack)
	_foe_trail_bar = ProgressBar.new()
	_foe_trail_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_foe_trail_bar.show_percentage = false
	_foe_trail_bar.max_value = 1.0
	_foe_trail_bar.value = 1.0
	_foe_trail_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_foe_trail_bar.add_theme_stylebox_override("background", _make_sb(Color(0.02, 0.02, 0.02, 0.72), 5, Color(1, 0.9, 0.8, 0.14), 1))
	_foe_trail_bar.add_theme_stylebox_override("fill", _make_sb(Color(1.0, 0.90, 0.72, 0.85), 4))
	bar_stack.add_child(_foe_trail_bar)
	foe_bar = ProgressBar.new()
	foe_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	foe_bar.show_percentage = false
	foe_bar.max_value = 1.0
	foe_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	foe_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	foe_bar.add_theme_stylebox_override("fill", _make_sb(TERRA, 4))
	bar_stack.add_child(foe_bar)
	foe_box.visible = false
	root.add_child(foe_box)

	# 4. Goal Progress Banner (top-center, right below foe_box)
	goal_banner = PanelContainer.new()
	_anchor(goal_banner, 0.5, 0.0, 0.5, 0.0, -240.0, _goal_base_y, 240.0, _goal_base_y + 42.0)
	goal_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_sb = _make_sb(PANEL_DARK, 10, Color(AMBER, 0.65), 1, 16, 8)
	_goal_sb.shadow_color = Color(0, 0, 0, 0.35)
	_goal_sb.shadow_size = 8
	goal_banner.add_theme_stylebox_override("panel", _goal_sb)
	_goal_lbl = RichTextLabel.new()
	_goal_lbl.bbcode_enabled = true
	_goal_lbl.fit_content = true
	_goal_lbl.scroll_active = false
	_goal_lbl.focus_mode = Control.FOCUS_NONE
	_goal_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_goal_lbl.add_theme_font_size_override("normal_font_size", 15)
	_goal_lbl.add_theme_font_size_override("bold_font_size", 15)
	goal_banner.add_child(_goal_lbl)
	goal_banner.visible = false
	root.add_child(goal_banner)

	# 5. Top-right Clock pill & Status notes (minimap kept off UI — map opens only via the map button)
	minimap = Control.new()
	_anchor(minimap, 1.0, 0.0, 1.0, 0.0, -196.0, 16.0, -18.0, 194.0)
	minimap.clip_contents = true
	minimap.visible = false
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap.draw.connect(func() -> void: _draw_map(minimap, false))
	root.add_child(minimap)

	clock = _label("", 14, INK)
	_anchor(clock, 1.0, 0.0, 1.0, 0.0, -196.0, 16.0, -18.0, 44.0)
	clock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	clock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	clock.add_theme_stylebox_override("normal", _make_sb(PANEL, 8, BORDER, 1, 8, 3))
	root.add_child(clock)

	notes = _label("", 14, INK)
	_anchor(notes, 1.0, 0.0, 1.0, 0.0, -318.0, 50.0, -18.0, 50.0)
	notes.custom_minimum_size = Vector2(300.0, 0.0)
	notes.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	notes.add_theme_constant_override("line_spacing", 4)
	notes.add_theme_stylebox_override("normal", _notes_empty)
	root.add_child(notes)

	# 6. Bottom-center Action Prompts
	prompt = RichTextLabel.new()
	prompt.bbcode_enabled = true
	prompt.fit_content = true
	prompt.scroll_active = false
	prompt.focus_mode = Control.FOCUS_NONE
	prompt.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_anchor(prompt, 0.5, 1.0, 0.5, 1.0, -300.0, -30.0, 300.0, -22.0)
	prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt.add_theme_font_size_override("normal_font_size", 17)
	prompt.add_theme_font_size_override("bold_font_size", 17)
	prompt.add_theme_constant_override("line_separation", 6)
	root.add_child(prompt)

	# 7. Bottom-left Toasts
	toast_box = VBoxContainer.new()
	_anchor(toast_box, 0.0, 1.0, 0.0, 1.0, 20.0, -196.0, 500.0, -20.0)
	toast_box.alignment = BoxContainer.ALIGNMENT_END
	toast_box.add_theme_constant_override("separation", 6)
	toast_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast_box)

	# Mouse capture hint
	look_hint = _label("Click to look around", 16, INK)
	_anchor(look_hint, 0.5, 0.5, 0.5, 0.5, -130.0, 44.0, 130.0, 76.0)
	look_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	look_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	look_hint.add_theme_stylebox_override("normal", _make_sb(PANEL, 8, BORDER, 1, 12, 4))
	look_hint.visible = false
	root.add_child(look_hint)

	# Debug telemetry (N key)
	nums = _label("", 13, INK)
	_anchor(nums, 0.0, 0.0, 0.0, 0.0, 18.0, 310.0, 540.0, 420.0)
	nums.visible = false
	root.add_child(nums)

	# Kept for backward compatibility (fx now renders directionally on center)
	fx_rect = ColorRect.new()
	fx_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	fx_rect.color = Color(0, 0, 0, 0)
	fx_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(fx_rect)

	flash = ColorRect.new()
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	flash.color = Color(0.6, 0.05, 0.03, 0.0)
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(flash)

	for top: bool in [true, false]:
		var lid := ColorRect.new()
		lid.color = Color("#050302")
		lid.visible = false
		lid.mouse_filter = Control.MOUSE_FILTER_IGNORE
		root.add_child(lid)
		if top: lid_t = lid
		else: lid_b = lid

func _build_big_map() -> void:
	big = Control.new()
	big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	big.visible = false
	root.add_child(big)
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.025, 0.038, 0.032, 0.90)
	big.add_child(shade)

	big_map_c = Control.new()
	big_map_c.clip_contents = true
	big_map_c.draw.connect(func() -> void: _draw_map(big_map_c, true))
	big_map_c.gui_input.connect(_big_map_input)
	big.add_child(big_map_c)

	# Left card: Goals + Map Legend
	_map_left = _panel(PANEL_DARK, 18, 16)
	_anchor(_map_left, 0.0, 0.0, 0.0, 1.0, 20.0, 20.0, 344.0, -56.0)
	_map_left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.add_child(_map_left)
	var lv := VBoxContainer.new()
	lv.add_theme_constant_override("separation", 10)
	lv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_left.add_child(lv)
	goals_lbl = RichTextLabel.new()
	goals_lbl.bbcode_enabled = true
	goals_lbl.fit_content = false
	goals_lbl.focus_mode = Control.FOCUS_NONE
	goals_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	goals_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goals_lbl.add_theme_font_size_override("normal_font_size", 15)
	goals_lbl.add_theme_font_size_override("bold_font_size", 15)
	lv.add_child(goals_lbl)
	lv.add_child(_divider(Color(AMBER, 0.28), 1.0))
	var leg_title := _label("MAP LEGEND", 12, AMBER)
	lv.add_child(leg_title)
	_legend_c = Control.new()
	_legend_c.custom_minimum_size = Vector2(280, 114)
	_legend_c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_legend_c.draw.connect(_draw_legend)
	lv.add_child(_legend_c)

	# Right card: Your Body & Conditions
	_map_right = _panel(PANEL_DARK, 18, 16)
	_anchor(_map_right, 1.0, 0.0, 1.0, 1.0, -344.0, 20.0, -20.0, -56.0)
	_map_right.mouse_filter = Control.MOUSE_FILTER_IGNORE
	big.add_child(_map_right)
	body_lbl = RichTextLabel.new()
	body_lbl.bbcode_enabled = true
	body_lbl.fit_content = false
	body_lbl.focus_mode = Control.FOCUS_NONE
	body_lbl.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	body_lbl.add_theme_font_size_override("normal_font_size", 15)
	body_lbl.add_theme_font_size_override("bold_font_size", 15)
	_map_right.add_child(body_lbl)

	# Bottom adaptive map control bar
	_map_hint = RichTextLabel.new()
	_map_hint.bbcode_enabled = true
	_map_hint.fit_content = true
	_map_hint.scroll_active = false
	_map_hint.focus_mode = Control.FOCUS_NONE
	_map_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_map_hint.add_theme_font_size_override("normal_font_size", 14)
	_map_hint.add_theme_font_size_override("bold_font_size", 14)
	_anchor(_map_hint, 0.5, 1.0, 0.5, 1.0, -460.0, -42.0, 460.0, -14.0)
	big.add_child(_map_hint)
	_update_map_hint(false)

func _menu(title_text: String) -> Array:
	var holder := CenterContainer.new()
	holder.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	holder.visible = false
	holder.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.015, 0.025, 0.02, 0.62)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(shade)
	holder.set_meta("shade", shade)
	shade.visible = false
	root.add_child(holder)
	var p := _panel(PANEL_DARK, 26, 20)
	holder.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	p.add_child(v)
	if title_text != "":
		var t := _label(title_text, 36, INK)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		v.add_child(_divider(Color(AMBER, 0.50), 2.0))
	return [holder, v]

func _keys_label() -> RichTextLabel:
	var k := RichTextLabel.new()
	k.bbcode_enabled = true
	k.fit_content = true
	k.scroll_active = false
	k.focus_mode = Control.FOCUS_NONE
	k.mouse_filter = Control.MOUSE_FILTER_IGNORE
	k.custom_minimum_size = Vector2(610, 0)
	k.add_theme_font_size_override("normal_font_size", 14)
	k.add_theme_font_size_override("bold_font_size", 14)
	k.add_theme_constant_override("line_separation", 2)
	keys_lbls.append(k)
	return k

func _style_line_edit(le: LineEdit) -> void:
	le.focus_mode = Control.FOCUS_ALL
	le.add_theme_font_size_override("font_size", 15)
	le.add_theme_color_override("font_color", INK)
	le.add_theme_color_override("font_placeholder_color", Color(DIM, 0.72))
	le.add_theme_stylebox_override("normal", _make_sb(Color(0.025, 0.04, 0.032, 0.88), 8, BORDER, 1, 12, 6))
	var sf := _make_sb(Color(0.045, 0.068, 0.055, 0.94), 8, BORDER_HI, 3, 12, 6)
	sf.shadow_color = Color(1.0, 0.84, 0.50, 0.28)
	sf.shadow_size = 5
	le.add_theme_stylebox_override("focus", sf)
	le.focus_entered.connect(func() -> void:
		if le.is_visible_in_tree(): _ui_sfx("move"))

func _build_menus() -> void:
	# ---- Title Menu ----
	var m := _menu("Young Tyrant")
	title = m[0]
	var v: VBoxContainer = m[1]
	var sub := _label("You are a young Tyrannosaurus. Live through it.", 16, DIM)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(sub)
	continue_btn = _button("Continue", func() -> void:
		if game.has_method("continue_life"): game.continue_life(), true)
	continue_btn.visible = false
	v.add_child(continue_btn)
	begin_btn = _button("Hatch", func() -> void: game.on_begin(seed_in.text), true)
	v.add_child(begin_btn)
	seed_in = LineEdit.new()
	seed_in.placeholder_text = "World seed (leave empty for this one)"
	seed_in.custom_minimum_size = Vector2(260, 36)
	_style_line_edit(seed_in)
	seed_in.text_submitted.connect(func(txt: String) -> void:
		_ui_sfx("click")
		game.on_begin(txt))
	v.add_child(seed_in)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 10)
	v.add_child(trow)
	_title_snd_btn = _button("Sound: on", func() -> void: game.toggle_sound(), false, true)
	snd_btns.append(_title_snd_btn)
	trow.add_child(_title_snd_btn)
	_title_qual_btn = _button("Graphics: high", func() -> void:
		if game.has_method("cycle_quality"): game.cycle_quality(), false, true)
	qual_btns.append(_title_qual_btn)
	trow.add_child(_title_qual_btn)
	v.add_child(_divider(Color(INK, 0.14), 1.0))
	v.add_child(_keys_label())

	# ---- Pause Menu ----
	m = _menu("Paused")
	pause_menu = m[0]
	v = m[1]
	resume_btn = _button("Resume", func() -> void: game.resume(), true)
	v.add_child(resume_btn)
	cam_btn = _button("Camera: third-person", func() -> void:
		if game.has_method("toggle_camera"): game.toggle_camera(), false, true)
	v.add_child(cam_btn)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 10)
	grid.add_theme_constant_override("v_separation", 8)
	v.add_child(grid)
	_pause_snd_btn = _button("Sound: on", func() -> void: game.toggle_sound(), false, true)
	snd_btns.append(_pause_snd_btn)
	grid.add_child(_pause_snd_btn)
	master_btn = _button("Master volume: 100%", func() -> void:
		if game.has_method("cycle_master_vol"): game.cycle_master_vol(), false, true)
	grid.add_child(master_btn)
	amb_btn = _button("Ambience: 100%", func() -> void:
		if game.has_method("cycle_amb_vol"): game.cycle_amb_vol(), false, true)
	grid.add_child(amb_btn)
	look_btn = _button("Look speed: normal", func() -> void: game.cycle_look(), false, true)
	grid.add_child(look_btn)
	inv_btn = _button("Invert look: off", func() -> void: game.toggle_invert(), false, true)
	grid.add_child(inv_btn)
	reduced_btn = _button("Reduced motion: off", func() -> void:
		if game.has_method("toggle_reduced"): game.toggle_reduced(), false, true)
	grid.add_child(reduced_btn)
	hud_btn = _button("HUD: dynamic", func() -> void:
		if game.has_method("toggle_dynamic_hud"): game.toggle_dynamic_hud(), false, true)
	grid.add_child(hud_btn)
	qual_btn = _button("Graphics: high", func() -> void:
		if game.has_method("cycle_quality"): game.cycle_quality(), false, true)
	qual_btns.append(qual_btn)
	grid.add_child(qual_btn)
	restart_btn = _button("Start a new life", _restart, false, true)
	v.add_child(restart_btn)
	v.add_child(_divider(Color(INK, 0.14), 1.0))
	v.add_child(_keys_label())

	# ---- Chapter Card ----
	chap = CenterContainer.new()
	chap.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	chap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chap.visible = false
	root.add_child(chap)
	var chap_card := PanelContainer.new()
	chap_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chap_card.add_theme_stylebox_override("panel", _make_sb(Color(0.03, 0.045, 0.038, 0.72), 14, Color(AMBER, 0.35), 1, 44, 24))
	chap.add_child(chap_card)
	var cv := VBoxContainer.new()
	cv.add_theme_constant_override("separation", 6)
	cv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chap_card.add_child(cv)
	chap_num = _label("I", 26, AMBER)
	chap_name = _label("", 50, INK)
	chap_goal = _label("", 20, DIM)
	chap_num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chap_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chap_goal.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cv.add_child(chap_num)
	cv.add_child(chap_name)
	cv.add_child(_divider(Color(AMBER, 0.45), 2.0))
	cv.add_child(chap_goal)

	# ---- End Menu ----
	m = _menu("")
	end_menu = m[0]
	v = m[1]
	end_title = _label("", 36, INK)
	end_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_title)
	v.add_child(_divider(Color(AMBER, 0.48), 2.0))
	end_cause = _label("", 16, DIM)
	end_cause.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	end_cause.custom_minimum_size = Vector2(610, 0)
	end_cause.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_cause)
	end_stats = _label("", 15, AMBER)
	end_stats.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(end_stats)
	end_log = RichTextLabel.new()
	end_log.bbcode_enabled = true
	end_log.focus_mode = Control.FOCUS_NONE
	end_log.custom_minimum_size = Vector2(610, 170)
	end_log.add_theme_font_size_override("normal_font_size", 14)
	end_log.add_theme_stylebox_override("normal", _make_sb(Color(0.02, 0.032, 0.026, 0.72), 8, Color(INK, 0.12), 1, 12, 8))
	v.add_child(end_log)
	keep_btn = _button("Keep living here", func() -> void: game.keep_living(), true)
	v.add_child(keep_btn)
	dawn_btn = _button("Wake at Dawn", func() -> void:
		if game.has_method("wake_at_dawn"): game.wake_at_dawn(), true)
	dawn_btn.visible = false
	v.add_child(dawn_btn)
	again_btn = _button("Live another life", func() -> void: game.begin(randi()), true)
	v.add_child(again_btn)
	_same_btn = _button("Same world again", func() -> void: game.begin(sim.seed))
	v.add_child(_same_btn)
	_wire_all_focus()
	if not tree_entered.is_connected(_wire_all_focus):
		tree_entered.connect(_wire_all_focus)

func _wire_all_focus() -> void:
	if not is_inside_tree(): return
	_wire_title_focus()
	_wire_pause_focus()
	_wire_end_focus(keep_btn != null and keep_btn.visible)

func _wire_title_focus() -> void:
	if not is_inside_tree(): return
	var top_btn: Control = continue_btn if (continue_btn != null and continue_btn.visible) else begin_btn
	if continue_btn != null and continue_btn.visible:
		continue_btn.focus_neighbor_top = continue_btn.get_path_to(_title_snd_btn)
		continue_btn.focus_neighbor_bottom = continue_btn.get_path_to(begin_btn)
		continue_btn.focus_neighbor_left = continue_btn.get_path_to(continue_btn)
		continue_btn.focus_neighbor_right = continue_btn.get_path_to(continue_btn)
	begin_btn.focus_neighbor_top = begin_btn.get_path_to(continue_btn if (continue_btn != null and continue_btn.visible) else _title_snd_btn)
	begin_btn.focus_neighbor_bottom = begin_btn.get_path_to(seed_in)
	begin_btn.focus_neighbor_left = begin_btn.get_path_to(begin_btn)
	begin_btn.focus_neighbor_right = begin_btn.get_path_to(begin_btn)
	seed_in.focus_neighbor_top = seed_in.get_path_to(begin_btn)
	seed_in.focus_neighbor_bottom = seed_in.get_path_to(_title_snd_btn)
	_title_snd_btn.focus_neighbor_top = _title_snd_btn.get_path_to(seed_in)
	_title_snd_btn.focus_neighbor_bottom = _title_snd_btn.get_path_to(top_btn)
	_title_snd_btn.focus_neighbor_left = _title_snd_btn.get_path_to(_title_qual_btn)
	_title_snd_btn.focus_neighbor_right = _title_snd_btn.get_path_to(_title_qual_btn)
	_title_qual_btn.focus_neighbor_top = _title_qual_btn.get_path_to(seed_in)
	_title_qual_btn.focus_neighbor_bottom = _title_qual_btn.get_path_to(top_btn)
	_title_qual_btn.focus_neighbor_left = _title_qual_btn.get_path_to(_title_snd_btn)
	_title_qual_btn.focus_neighbor_right = _title_qual_btn.get_path_to(_title_snd_btn)

func _wire_pause_focus() -> void:
	if not is_inside_tree(): return
	var rows: Array = [
		[_pause_snd_btn, master_btn],
		[amb_btn, look_btn],
		[inv_btn, reduced_btn],
		[hud_btn, qual_btn],
	]
	resume_btn.focus_neighbor_bottom = resume_btn.get_path_to(cam_btn)
	resume_btn.focus_neighbor_top = resume_btn.get_path_to(restart_btn)
	resume_btn.focus_neighbor_left = resume_btn.get_path_to(resume_btn)
	resume_btn.focus_neighbor_right = resume_btn.get_path_to(resume_btn)
	cam_btn.focus_neighbor_top = cam_btn.get_path_to(resume_btn)
	cam_btn.focus_neighbor_bottom = cam_btn.get_path_to(_pause_snd_btn)
	cam_btn.focus_neighbor_left = cam_btn.get_path_to(cam_btn)
	cam_btn.focus_neighbor_right = cam_btn.get_path_to(cam_btn)
	for r in rows.size():
		var left: Control = rows[r][0]
		var right: Control = rows[r][1]
		var up_l: Control = cam_btn if r == 0 else rows[r - 1][0]
		var up_r: Control = cam_btn if r == 0 else rows[r - 1][1]
		var dn_l: Control = restart_btn if r == rows.size() - 1 else rows[r + 1][0]
		var dn_r: Control = restart_btn if r == rows.size() - 1 else rows[r + 1][1]
		left.focus_neighbor_top = left.get_path_to(up_l)
		left.focus_neighbor_bottom = left.get_path_to(dn_l)
		left.focus_neighbor_left = left.get_path_to(right)
		left.focus_neighbor_right = left.get_path_to(right)
		right.focus_neighbor_top = right.get_path_to(up_r)
		right.focus_neighbor_bottom = right.get_path_to(dn_r)
		right.focus_neighbor_left = right.get_path_to(left)
		right.focus_neighbor_right = right.get_path_to(left)
	restart_btn.focus_neighbor_top = restart_btn.get_path_to(hud_btn)
	restart_btn.focus_neighbor_bottom = restart_btn.get_path_to(resume_btn)
	restart_btn.focus_neighbor_left = restart_btn.get_path_to(restart_btn)
	restart_btn.focus_neighbor_right = restart_btn.get_path_to(restart_btn)

func _wire_end_focus(full: bool) -> void:
	if not is_inside_tree(): return
	var list: Array[Control] = []
	if full: list.append(keep_btn)
	if not full and dawn_btn != null and dawn_btn.visible: list.append(dawn_btn)
	list.append(again_btn)
	list.append(_same_btn)
	for i in list.size():
		var cur := list[i]
		var prev := list[(i - 1 + list.size()) % list.size()]
		var nxt := list[(i + 1) % list.size()]
		cur.focus_neighbor_top = cur.get_path_to(prev)
		cur.focus_neighbor_bottom = cur.get_path_to(nxt)
		cur.focus_neighbor_left = cur.get_path_to(cur)
		cur.focus_neighbor_right = cur.get_path_to(cur)

func _restart() -> void:
	if sure_t > 0:
		sure_t = 0.0
		restart_btn.text = "Start a new life"
		game.begin(randi())
		return
	sure_t = 3.0
	restart_btn.text = "Press again to restart"

func show_menu(c: Control, on: bool) -> void:
	c.visible = on
	c.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED if on else Control.FOCUS_BEHAVIOR_DISABLED
	if c.has_meta("shade"):
		(c.get_meta("shade") as Control).visible = on
	if on and is_inside_tree():
		if c == title: _wire_title_focus()
		elif c == pause_menu: _wire_pause_focus()
		elif c == end_menu: _wire_end_focus(keep_btn != null and keep_btn.visible)

func set_options(sound_off: bool, look_name: String, invert: bool) -> void:
	for b in snd_btns: b.text = "Sound: off" if sound_off else "Sound: on"
	look_btn.text = "Look speed: " + look_name.to_lower()
	inv_btn.text = "Invert look: " + ("on" if invert else "off")

func set_extra_options(master_pct: int, amb_pct: int, reduced_on: bool, quality_name: String) -> void:
	if master_btn: master_btn.text = "Master volume: %d%%" % clampi(master_pct, 0, 200)
	if amb_btn: amb_btn.text = "Ambience: %d%%" % clampi(amb_pct, 0, 200)
	if reduced_btn: reduced_btn.text = "Reduced motion: %s" % ("on" if reduced_on else "off")
	for b in qual_btns: b.text = "Graphics: %s" % quality_name.to_lower()

func set_hud_mode(dyn: bool) -> void:
	dynamic_hud = dyn
	if hud_btn: hud_btn.text = "HUD: dynamic" if dyn else "HUD: always"
	if not dyn:
		_hud_alpha = 1.0
		_map_alpha = 1.0

func set_camera_mode(tp: bool) -> void:
	if cam_btn: cam_btn.text = "Camera: third-person" if tp else "Camera: first-person"

func peek_hud(secs: float = 4.5) -> void:
	_hud_peek_t = maxf(_hud_peek_t, secs)
	_clock_peek_t = maxf(_clock_peek_t, secs)

func peek_clock(secs: float = 4.5) -> void:
	_clock_peek_t = maxf(_clock_peek_t, secs)

func set_save_info(info: Dictionary) -> void:
	var has := not info.is_empty()
	if continue_btn:
		continue_btn.visible = has
		if has: continue_btn.text = "Continue (Day %d · %s)" % [int(info.day), String(info.stage_name)]
	if dawn_btn:
		dawn_btn.visible = has
		if has: dawn_btn.text = "Wake at Dawn (Day %d)" % int(info.day)
	if is_inside_tree():
		_wire_title_focus()
		_wire_end_focus(keep_btn != null and keep_btn.visible)

func restore_explored(bytes: PackedByteArray) -> void:
	if bytes.size() != WorldGen.W * WorldGen.H or sim == null or sim.w == null: return
	explored = bytes.duplicate()
	map_img.fill(Color(0, 0, 0, 0))
	for y in WorldGen.H:
		for x in WorldGen.W:
			var i := y * WorldGen.W + x
			if explored[i]:
				var c: Array = WorldGen.BIOME[sim.w.t[i]].c
				map_img.set_pixel(x, y, Color8(c[0], c[1], c[2]))
	map_dirty = true

# ---------------- messages & combat cues ----------------
func toast(t: String) -> void:
	if toasts.size() and toasts[toasts.size() - 1] == t: return
	toasts.append(t)
	if toasts.size() > 3: toasts.pop_front()
	toast_t = 5.2
	_render_toasts()

func clear_toasts() -> void:
	toasts.clear()
	_goal_t = 0.0
	if goal_banner: goal_banner.visible = false
	_render_toasts()

func _render_toasts() -> void:
	for c in toast_box.get_children(): c.queue_free()
	for i in toasts.size():
		var t := toasts[i]
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var is_latest := i == toasts.size() - 1
		var sb := _make_sb(Color(0.045, 0.065, 0.054, 0.82 if is_latest else 0.66), 8, Color(AMBER, 0.32 if is_latest else 0.14), 1, 12, 6)
		pill.add_theme_stylebox_override("panel", sb)
		var l := _label(t, 16, INK if is_latest else DIM)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.custom_minimum_size = Vector2(minf(460.0, maxf(180.0, t.length() * 9.5)), 0)
		pill.add_child(l)
		toast_box.add_child(pill)

func show_goal_progress(label: String, n: int, need: int, done: bool) -> void:
	if not goal_banner or not _goal_lbl: return
	if done:
		_goal_sb.border_color = Color(SAGE, 0.85)
		_goal_lbl.text = "[center][color=#9fc27a][b]✓  Goal Complete[/b][/color]  [color=#c9bfa4]·[/color]  [color=#f3ead2]%s[/color][/center]" % label
	else:
		_goal_sb.border_color = Color(AMBER, 0.78)
		var tail := "  [color=#ffd890][b]·  %d of %d[/b][/color]" % [n, need] if need > 1 else ""
		_goal_lbl.text = "[center][color=#ffd890][b]✓[/b][/color]  [color=#f3ead2]%s[/color]%s[/center]" % [label, tail]
	_goal_dur = 3.6
	_goal_t = _goal_dur
	goal_banner.visible = _play_on and not big_map
	goal_banner.modulate.a = 0.0 if not _is_reduced() else 1.0

func fx(kind: String) -> void:
	_fx_kind = kind
	_fx_dur = 0.35 if kind == "jaws" else 0.28
	fx_t = _fx_dur
	fx_rect.color.a = 0.0

func hit_dir(a: float) -> void:
	hit_a = a
	hit_t = 0.9

func tell(a: float) -> void:
	tell_a = a
	tell_t = 0.7

func cue_dir(angle: float, strength: float) -> void:
	var s := clampf(strength, 0.15, 1.0)
	for q in _cues:
		if absf(Sim.wrap_angle(float(q.a) - angle)) < 0.45:
			q.a = angle
			q.s = maxf(float(q.s), s)
			q.t = 1.15
			q.dur = 1.15
			return
	if _cues.size() >= 4: _cues.pop_front()
	_cues.append({ a = angle, s = s, t = 1.15, dur = 1.15 })

# ---------------- keycap formatting ----------------
func _fmt_key(raw: String, pad: bool) -> String:
	if pad:
		match raw:
			"Cross": return "[bgcolor=#1b283cee] [b][color=#7eb6ff]✕[/color][/b] [color=#dbe8ff]Cross[/color] [/bgcolor]"
			"Circle": return "[bgcolor=#361c1bee] [b][color=#ff7a70]○[/color][/b] [color=#ffd8d4]Circle[/color] [/bgcolor]"
			"Square": return "[bgcolor=#311d30ee] [b][color=#f094d8]□[/color][/b] [color=#f8dcf0]Square[/color] [/bgcolor]"
			"Triangle": return "[bgcolor=#183022ee] [b][color=#7ee0a0]△[/color][/b] [color=#d4f5df]Triangle[/color] [/bgcolor]"
			"D-pad down": return "[bgcolor=#212a24ee] [b][color=#f3ead2]D-pad ↓[/color][/b] [/bgcolor]"
			"D-pad right": return "[bgcolor=#212a24ee] [b][color=#f3ead2]D-pad →[/color][/b] [/bgcolor]"
			_: return "[bgcolor=#212a24ee] [b][color=#f3ead2]%s[/color][/b] [/bgcolor]" % raw
	return "[bgcolor=#302414ee] [b][color=#ffd890]%s[/color][/b] [/bgcolor]" % raw

func _fmt_key_compact(raw: String, pad: bool) -> String:
	if pad:
		match raw:
			"Cross": return "[bgcolor=#1b283cee] [b][color=#7eb6ff]✕[/color][/b] [/bgcolor]"
			"Circle": return "[bgcolor=#361c1bee] [b][color=#ff7a70]○[/color][/b] [/bgcolor]"
			"Square": return "[bgcolor=#311d30ee] [b][color=#f094d8]□[/color][/b] [/bgcolor]"
			"Triangle": return "[bgcolor=#183022ee] [b][color=#7ee0a0]△[/color][/b] [/bgcolor]"
			"D-pad down": return "[bgcolor=#212a24ee] [b][color=#f3ead2]D-pad ↓[/color][/b] [/bgcolor]"
			"D-pad right": return "[bgcolor=#212a24ee] [b][color=#f3ead2]D-pad →[/color][/b] [/bgcolor]"
			_: return "[bgcolor=#212a24ee] [b][color=#f3ead2]%s[/color][/b] [/bgcolor]" % raw
	return "[bgcolor=#302414ee] [b][color=#ffd890]%s[/color][/b] [/bgcolor]" % raw

# ---------------- the map ----------------
func init_map() -> void:
	_vitals_ready = false
	_last_conds.clear()
	_cues.clear()
	_last_foe = null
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

func zoom_map(f: float) -> void: map_z = clampf(map_z * f, 1.0, 8.0)

func pan_map(x: float, y: float, dt: float) -> void:
	if not x and not y: return
	var span := WorldGen.W / map_z
	if map_c == null: map_c = Vector2(sim.p.x / WorldGen.T, sim.p.y / WorldGen.T)
	var c: Vector2 = map_c
	map_c = Vector2(clampf(c.x + x * span * 0.7 * dt, span / 2.0, WorldGen.W - span / 2.0), clampf(c.y + y * span * 0.7 * dt, span / 2.0, WorldGen.H - span / 2.0))

var _drag: Variant = null
func _big_map_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton:
		var mb := ev as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed: zoom_map(1.15)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed: zoom_map(1.0 / 1.15)
		elif mb.button_index == MOUSE_BUTTON_LEFT: _drag = mb.position if mb.pressed else null
	elif ev is InputEventMouseMotion and _drag != null:
		var mm := ev as InputEventMouseMotion
		var k := 1.0 / maxf(1.0, big_map_c.size.x) / 0.7
		pan_map(-mm.relative.x * k, -mm.relative.y * k, 1.0)

func _icon_dot(c: Control, at: Vector2, r: float, col: Color) -> void:
	c.draw_circle(at, r + 1.5, Color(0.03, 0.04, 0.03, 0.88))
	c.draw_circle(at, r, col)

func _draw_legend() -> void:
	var font := ThemeDB.fallback_font
	var items := [
		["landmark", "Landmark"],
		["family", "Family"],
		["carcass", "Carcass"],
		["scent", "Scent clouds"],
		["nest", "Your nest"],
		["mark", "Territory marks"],
	]
	var col_w := _legend_c.size.x * 0.5
	for i in items.size():
		var col_i := i / 3
		var row_i := i % 3
		var x := col_i * col_w + 14.0
		var y := 16.0 + row_i * 34.0
		var at := Vector2(x, y)
		var kind: String = items[i][0]
		match kind:
			"landmark":
				_icon_dot(_legend_c, at, 4.5, INK)
			"family":
				_icon_dot(_legend_c, at, 5.5, Color("#8ee08a"))
			"carcass":
				_icon_dot(_legend_c, at, 6.0, Color("#e8785a"))
			"scent":
				_legend_c.draw_circle(at, 7.5, Color(RGB.food, 0.25))
				_legend_c.draw_arc(at, 7.0, 0.0, TAU, 24, Color(RGB.food, 0.9), 1.6)
				_legend_c.draw_circle(at + Vector2(3.5, -2.5), 2.5, Color(RGB.water, 0.85))
			"nest":
				_icon_dot(_legend_c, at, 6.5, INK)
				_legend_c.draw_arc(at, 9.2, 0.0, TAU, 24, Color(AMBER, 0.55), 1.2)
			"mark":
				var r := 7.0
				var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
				_legend_c.draw_colored_polygon(pts, SAGE)
				pts.append(pts[0])
				_legend_c.draw_polyline(pts, Color(0.05, 0.07, 0.05, 0.9), 1.2)
		_legend_c.draw_string(font, Vector2(x + 16.0, y + 5.0), items[i][1], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, DIM)

func _update_map_hint(pad: bool) -> void:
	if not _map_hint: return
	if pad:
		_map_hint.text = "[center][color=#c9bfa4][b][color=#f3ead2]Sticks[/color][/b] pan   ·   [b][color=#f3ead2]L2 / R2[/color][/b] zoom   ·   %s / [b][color=#f3ead2]R3[/color][/b] centres   ·   %s / [b][color=#f3ead2]Touchpad[/color][/b] closes[/color][/center]" % [_fmt_key_compact("Cross", true), _fmt_key_compact("Circle", true)]
	else:
		_map_hint.text = "[center][color=#c9bfa4][b][color=#ffd890]WASD[/color][/b] or drag to pan   ·   [b][color=#ffd890]Q / E[/color][/b] or wheel to zoom   ·   [b][color=#ffd890]C[/color][/b] centres   ·   [b][color=#ffd890]M[/color][/b] closes[/color][/center]"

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
	# Tasteful earthy forest-slate unexplored terrain
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color("#0f1713"))
	var span := W / map_z if bigv else 70.0
	var cc: Vector2 = map_c if bigv and map_c != null else Vector2(p.x / T, p.y / T)
	var sx := clampf(cc.x - span / 2.0, 0.0, W - span)
	var sy := clampf(cc.y - span / 2.0, 0.0, H - span)
	var k := s / span

	# Faint topographic grid lines aligned to world tiles
	var step_t := 16.0 if span <= 140.0 else 32.0
	var gx0 := ceilf(sx / step_t) * step_t
	while gx0 < sx + span:
		var px_x := (gx0 - sx) * k
		var major := int(roundf(gx0)) % 64 == 0
		c.draw_line(Vector2(px_x, 0.0), Vector2(px_x, s), Color(0.84, 0.78, 0.62, 0.11 if major else 0.055), 1.0)
		gx0 += step_t
	var gy0 := ceilf(sy / step_t) * step_t
	while gy0 < sy + span:
		var px_y := (gy0 - sy) * k
		var major := int(roundf(gy0)) % 64 == 0
		c.draw_line(Vector2(0.0, px_y), Vector2(s, px_y), Color(0.84, 0.78, 0.62, 0.11 if major else 0.055), 1.0)
		gy0 += step_t

	c.draw_texture_rect_region(map_tex, Rect2(Vector2.ZERO, Vector2(s, s)), Rect2(sx, sy, span, span))
	var X := func(x: float) -> float: return (x / T - sx) * k
	var Y := func(y: float) -> float: return (y / T - sy) * k
	var font := ThemeDB.fallback_font
	var label := func(t: String, at: Vector2, col: Color) -> void:
		var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_CENTER, -1, 14).x
		c.draw_string_outline(font, at - Vector2(w / 2.0, 0.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, 4, Color(0, 0, 0, 0.78))
		c.draw_string(font, at - Vector2(w / 2.0, 0.0), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
	var px := 1.0 if bigv else 0.82

	# scents you have picked up, fading
	var keep: Array[Dictionary] = []
	for q in sim.scents:
		if sim.time - q.t < Sim.SCENT_LIFE: keep.append(q)
	sim.scents = keep
	for q in sim.scents:
		var a := 1.0 - maxf(0.0, (sim.time - q.t) / Sim.SCENT_LIFE - 0.5) * 1.7
		var at := Vector2(X.call(q.x), Y.call(q.y))
		var r: float = q.r / T * k
		var col: Color = RGB.get(q.kind, Color.WHITE)
		c.draw_circle(at, r, Color(col, 0.28 * a))
		c.draw_arc(at, r * 0.85, 0.0, TAU, 32, Color(col, 0.85 * a), 1.5 * px)

	for key: String in sim.w.L:
		if sim.seen.get(key, false):
			var L: Vector2i = sim.w.L[key]
			var at := Vector2(X.call(L.x * T + 8.0), Y.call(L.y * T + 8.0))
			c.draw_circle(at, 3.0 * px, INK)
			if bigv: label.call(String(WorldGen.NAMES.get(key, key)), at - Vector2(0, 8), INK)

	# goals & markers (Act I Baby uses organic curiosity & scent rather than floating '?' chore icons)
	if sim.stage() == 3:
		for q in sim.marks:
			var at := Vector2(X.call(q.x), Y.call(q.y))
			var r := (9.0 if bigv else 6.0) * px
			var pts := PackedVector2Array([at + Vector2(0, -r), at + Vector2(r, 0), at + Vector2(0, r), at + Vector2(-r, 0)])
			c.draw_colored_polygon(pts, SAGE if q.get("done", false) else Color("#f6e7a8"))
			if bigv: label.call("Marked" if q.get("done", false) else "Mark here", at - Vector2(0, r + 4), INK)
	if sim.F.get("home") != null:
		var hm: Variant = sim.F.home
		var at := Vector2(X.call(hm.x), Y.call(hm.y))
		_icon_dot(c, at, (9.0 if bigv else 7.0) * px, INK)
		if bigv: label.call("Your nest", at - Vector2(0, 14), INK)
	for e in sim.ents:
		if e.sp == "carcass" and e.known and not e.dead:
			_icon_dot(c, Vector2(X.call(e.x), Y.call(e.y)), (6.0 if bigv else 5.0) * px, Color("#e8785a"))
	for e in sim.ents:
		if not e.dead and sim.kin(e) and e.state != "leave":
			_icon_dot(c, Vector2(X.call(e.x), Y.call(e.y)), (5.0 if e.tag == "mother" or e.tag == "mate" else 3.4) * px, Color("#8ee08a"))
	if sim.raid_now != null and (int(sim.time * 3.0) % 2 or _is_reduced()):
		var hm: Variant = sim.F.get("home") if sim.F.get("home") != null else Vector2(p.x, p.y)
		c.draw_arc(Vector2(X.call(hm.x), Y.call(hm.y)), 16.0 * px, 0.0, TAU, 32, Color("#ff7a5c"), 3.0 * px)

	# you: arrowhead pointing where you look
	var me := Vector2(X.call(p.x), Y.call(p.y))
	var arrow := PackedVector2Array()
	for v: Vector2 in [Vector2(8, 0), Vector2(-5, 5), Vector2(-2.5, 0), Vector2(-5, -5)]:
		arrow.append(me + v.rotated(p.yaw) * px * 1.3)
	c.draw_colored_polygon(arrow, Color("#fff6e0"))
	arrow.append(arrow[0])
	c.draw_polyline(arrow, Color("#1a0f0a"), 1.4)

	if not bigv:
		# Wind-drift indicator on rim when dry
		if not sim.raining():
			var r := s * 0.5 - 15.0
			var dir := Vector2(cos(sim.wind), sin(sim.wind))
			var at := Vector2(s * 0.5, s * 0.5) + dir * r
			var perp := Vector2(-dir.y, dir.x)
			# Delicate wind-stream trails behind chevron
			c.draw_line(at - dir * 13.0 + perp * 3.0, at - dir * 5.0 + perp * 2.0, Color(0.86, 0.93, 1.0, 0.55), 1.3)
			c.draw_line(at - dir * 13.0 - perp * 3.0, at - dir * 5.0 - perp * 2.0, Color(0.86, 0.93, 1.0, 0.55), 1.3)
			var ch := PackedVector2Array()
			for v: Vector2 in [Vector2(7.5, 0), Vector2(-4.5, 5.5), Vector2(-1.8, 0), Vector2(-4.5, -5.5)]:
				ch.append(at + v.rotated(sim.wind))
			c.draw_colored_polygon(ch, Color("#dcecff"))
			ch.append(ch[0])
			c.draw_polyline(ch, Color(0.05, 0.1, 0.16, 0.85), 1.1)

		# Subtle N / E / S / W cardinal markers around minimap rim
		var mid := s * 0.5
		# North pill badge
		c.draw_rect(Rect2(mid - 10.0, 3.0, 20.0, 15.0), Color(0.04, 0.06, 0.05, 0.82))
		c.draw_string_outline(font, Vector2(mid - 4.5, 15.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 3, Color(0, 0, 0, 0.85))
		c.draw_string(font, Vector2(mid - 4.5, 15.0), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, AMBER)
		# S / W / E subtle ticks + letters
		c.draw_string_outline(font, Vector2(mid - 3.5, s - 5.0), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
		c.draw_string(font, Vector2(mid - 3.5, s - 5.0), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(DIM, 0.85))
		c.draw_string_outline(font, Vector2(5.0, mid + 4.0), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
		c.draw_string(font, Vector2(5.0, mid + 4.0), "W", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(DIM, 0.85))
		c.draw_string_outline(font, Vector2(s - 13.0, mid + 4.0), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, 3, Color(0, 0, 0, 0.8))
		c.draw_string(font, Vector2(s - 13.0, mid + 4.0), "E", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(DIM, 0.85))

	# Crisp double frame border
	c.draw_rect(Rect2(Vector2.ZERO, c.size), Color(0.02, 0.03, 0.02, 0.90), false, 4.0)
	c.draw_rect(Rect2(Vector2(1.5, 1.5), c.size - Vector2(3.0, 3.0)), Color(BORDER.r, BORDER.g, BORDER.b, 0.55 if bigv else 0.45), false, 1.5)

func set_big_map(on: bool) -> void:
	big_map = on
	map_c = null
	big.visible = on
	for c: Control in [stats, conds, clock, notes, prompt, toast_box]: c.visible = not on and _play_on
	minimap.visible = false
	if goal_banner: goal_banner.visible = not on and _play_on and _goal_t > 0.0
	if on: fill_map()

func fill_map() -> void:
	var st := sim.stage()
	if st == 0:
		goals_lbl.text = Story.map_summary(sim)
	else:
		var goals := sim.goals_now()
		var t := "[font_size=26][b]%s[/b][/font_size]\n[color=#c9bfa4]%s[/color]\n\n" % [Rules.STAGE[st].name, Rules.STAGE[st].goal]
		var all := true
		for g in goals:
			if not g.done: all = false
			var tail := "[color=#9fc27a]Done[/color]" if g.done else ("[color=#ffd890]%d of %d[/color]" % [g.n, g.need] if g.need > 1 else "")
			t += "%s  %s   %s\n" % ["[color=#9fc27a]✓[/color]" if g.done else "[color=#c9bfa4]○[/color]", g.label, tail]
		t += "\n[color=#c9bfa4]%s[/color]" % ("All done. You will grow up once you are safe." if all else "Every goal you finish makes you grow.")
		goals_lbl.text = t
	var p := sim.p
	var word := func(v: float) -> String: return "[color=#9fc27a]good[/color]" if v > 70 else "[color=#f3ead2]fair[/color]" if v > 35 else "[color=#ffd890]low[/color]" if v > 12 else "[color=#ff7a60]very low[/color]"
	var b := "[font_size=22][b]Your body[/b][/font_size]\n"
	for row: Array in [["Health", p.hp], ["Food", p.food], ["Water", p.water], ["Breath", p.sta]]:
		b += "%s: %s\n" % [row[0], word.call(row[1])]
	var list := sim.conditions()
	if list.is_empty(): b += "\n[color=#9fc27a]No injuries or sickness.[/color]\n"
	for k in list:
		var c_hex := "#ff8a75" if k in SEVERE_CONDS else "#ffd890"
		b += "\n[b][color=%s]%s[/color][/b]\n[color=#c9bfa4]%s[/color]\n" % [c_hex, Rules.COND[k].name, Rules.COND[k].tip]
	if sim.raining(): b += "\n[color=#9fc8ff]It is raining. Nothing can smell you.[/color]"
	body_lbl.text = b
	_update_map_hint(bool(game.get("pad_on")) if game != null else _pad_cache)
	var vs := get_viewport().get_visible_rect().size
	var panel_w := 324.0 if vs.x >= 1140.0 else clampf(vs.x * 0.27, 230.0, 310.0)
	_anchor(_map_left, 0.0, 0.0, 0.0, 1.0, 20.0, 20.0, 20.0 + panel_w, -56.0)
	_anchor(_map_right, 1.0, 0.0, 1.0, 1.0, -20.0 - panel_w, 20.0, -20.0, -56.0)
	var avail_w := vs.x - (panel_w + 36.0) * 2.0
	var avail_h := vs.y - 94.0
	var size := maxf(180.0, minf(avail_w, avail_h))
	big_map_c.position = Vector2((vs.x - size) * 0.5, 20.0 + (avail_h - size) * 0.5)
	big_map_c.size = Vector2(size, size)
	if _legend_c: _legend_c.queue_redraw()

# ---------------- custom vector icons & red-only low-need gauges ----------------
static func _need_poly(kind: String, at: Vector2, rad: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	match kind:
		"hp":
			# Smooth heart silhouette (24 samples, star-shaped around at + (0, 1))
			for i in 24:
				var a := float(i) / 24.0 * TAU
				var sx := 16.0 * pow(sin(a), 3.0)
				var sy := -(13.0 * cos(a) - 5.0 * cos(2.0 * a) - 2.0 * cos(3.0 * a) - cos(4.0 * a))
				pts.append(at + Vector2(sx, sy) * (rad / 16.5))
		"food":
			# Iconic carnivore fang / meat haunch silhouette (clean, star-shaped around center)
			var raw := [
				Vector2(-0.56, -0.88), Vector2(0.46, -0.86), Vector2(0.76, -0.44),
				Vector2(0.68, 0.08), Vector2(0.40, 0.56), Vector2(0.06, 0.96),
				Vector2(-0.26, 0.58), Vector2(-0.52, 0.14), Vector2(-0.72, -0.38),
			]
			for v: Vector2 in raw: pts.append(at + v * rad)
		"water":
			# Smooth teardrop droplet silhouette
			pts = PackedVector2Array([
				at + Vector2(0.0, -rad * 1.02),
				at + Vector2(rad * 0.34, -rad * 0.44),
				at + Vector2(rad * 0.68, rad * 0.04),
				at + Vector2(rad * 0.74, rad * 0.44),
				at + Vector2(rad * 0.54, rad * 0.78),
				at + Vector2(rad * 0.22, rad * 0.96),
				at + Vector2(-rad * 0.22, rad * 0.96),
				at + Vector2(-rad * 0.54, rad * 0.78),
				at + Vector2(-rad * 0.74, rad * 0.44),
				at + Vector2(-rad * 0.68, rad * 0.04),
				at + Vector2(-rad * 0.34, -rad * 0.44),
			])
	return pts

static func _clip_tri_below(a: Vector2, b: Vector2, c: Vector2, cut_y: float) -> PackedVector2Array:
	var src: Array[Vector2] = [a, b, c]
	var out := PackedVector2Array()
	for i in 3:
		var p0 := src[i]
		var p1 := src[(i + 1) % 3]
		var in0 := p0.y >= cut_y
		var in1 := p1.y >= cut_y
		if in0 and in1:
			out.append(p1)
		elif in0 and not in1:
			var t := (cut_y - p0.y) / (p1.y - p0.y)
			out.append(p0.lerp(p1, t))
		elif not in0 and in1:
			var t := (cut_y - p0.y) / (p1.y - p0.y)
			out.append(p0.lerp(p1, t))
			out.append(p1)
	return out

func _draw_need_icon_meter(kind: String, at: Vector2, val: float, alpha: float, pulse: float) -> void:
	if alpha <= 0.01: return
	var rad := 17.5
	var poly := _need_poly(kind, at, rad)
	if poly.size() < 3: return
	var min_y := 1e9
	var max_y := -1e9
	for pt in poly:
		min_y = minf(min_y, pt.y)
		max_y = maxf(max_y, pt.y)
	var fill := clampf(val / 100.0, 0.0, 1.0)
	var cut_y := lerpf(max_y, min_y, fill)
	var crit := val < 12.0
	var outline_pts := poly.duplicate()
	outline_pts.append(poly[0])
	# Soft dark drop-shadow behind icon
	var shadow_pts := PackedVector2Array()
	for pt in poly: shadow_pts.append(pt + Vector2(0.0, 2.0))
	stats.draw_colored_polygon(shadow_pts, Color(0.02, 0.01, 0.01, 0.50 * alpha))
	# Dark empty icon interior (subtle crimson-black tint)
	stats.draw_colored_polygon(poly, Color(0.11, 0.025, 0.025, 0.76 * alpha))
	# Red-only bottom-to-top fill meter clipped cleanly inside the icon silhouette
	if fill > 0.005:
		var fill_col := NEED_RED.lerp(NEED_RED_HI, (0.55 if crit else 0.25) * pulse)
		fill_col.a = 0.96 * alpha
		var fan_c := at + Vector2(0.0, 1.0 if kind == "hp" else 0.0)
		for i in poly.size():
			var tri := _clip_tri_below(fan_c, poly[i], poly[(i + 1) % poly.size()], cut_y)
			if tri.size() >= 3:
				stats.draw_colored_polygon(tri, fill_col)
	# Crisp dark outer stroke + red icon rim (pulses stronger red when critical)
	stats.draw_polyline(outline_pts, Color(0.04, 0.01, 0.01, 0.90 * alpha), 3.4, true)
	var rim_col := NEED_RED_RIM.lerp(NEED_RED_HI, (0.75 if crit else 0.25) * pulse)
	rim_col.a = (0.95 if crit else 0.85) * alpha
	stats.draw_polyline(outline_pts, rim_col, 1.7, true)

func _sync_vitals(dt: float, snap: bool) -> void:
	if not sim or sim.p == null or sim.F.is_empty(): return
	var p := sim.p
	var st := sim.stage()
	var stg: Dictionary = Rules.STAGE[st]
	var grow_pct := clampf((p.growth - float(stg.from)) / maxf(0.001, float(stg.to) - float(stg.from)) * 100.0, 0.0, 100.0)
	if snap or not _vitals_ready:
		_disp_hp = p.hp
		_disp_food = p.food
		_disp_water = p.water
		_disp_grow = grow_pct
		_trail_hp = p.hp
		_hp_flash_t = 0.0
		_vitals_ready = true
		return
	var k := 1.0 - exp(-dt * 9.5)
	if p.hp < _disp_hp - 0.8:
		_hp_flash_t = 0.24
	_disp_hp = lerpf(_disp_hp, p.hp, k)
	_disp_food = lerpf(_disp_food, p.food, k)
	_disp_water = lerpf(_disp_water, p.water, k)
	_disp_grow = lerpf(_disp_grow, grow_pct, 1.0 - exp(-dt * 6.5))
	if p.hp > _trail_hp:
		_trail_hp = p.hp
	elif _hp_flash_t > 0.0:
		_hp_flash_t = maxf(0.0, _hp_flash_t - dt)
	else:
		_trail_hp = lerpf(_trail_hp, p.hp, 1.0 - exp(-dt * 3.8))

func _draw_stats() -> void:
	if not sim or sim.p == null or sim.F.is_empty(): return
	if not _vitals_ready: _sync_vitals(0.0, true)
	var reduced := _is_reduced()
	var pulse := 0.55 if reduced else (0.5 + 0.5 * sin(_ui_t * 4.5))
	var items := [
		["hp", _disp_hp, float(_need_a.hp)],
		["food", _disp_food, float(_need_a.food)],
		["water", _disp_water, float(_need_a.water)],
	]
	var slot_x := 22.0
	for it: Array in items:
		var a: float = it[2]
		if a <= 0.01: continue
		_draw_need_icon_meter(String(it[0]), Vector2(slot_x, 24.0), float(it[1]), a, pulse)
		slot_x += 48.0

# ---------------- center screen feedback ----------------
func _draw_low_hp_vignette(vs: Vector2, hp: float, reduced: bool) -> void:
	if hp >= 35.0: return
	var sev := clampf((35.0 - hp) / 30.0, 0.0, 1.0)
	var breath := 0.68 if reduced else (0.76 + 0.24 * sin(_ui_t * 2.8))
	var base_a := sev * 0.30 * breath
	var bands := 5
	var max_d := minf(vs.x, vs.y) * 0.16 * (0.55 + 0.45 * sev)
	for i in bands:
		var t := float(i) / float(bands)
		var thick := max_d * (1.0 - t) / float(bands) * 1.55
		var inset := max_d * t * 0.72
		var a := base_a * pow(1.0 - t, 1.65)
		var col := Color(0.55, 0.06, 0.04, a)
		center.draw_rect(Rect2(inset, inset, vs.x - inset * 2.0, thick), col)
		center.draw_rect(Rect2(inset, vs.y - inset - thick, vs.x - inset * 2.0, thick), col)
		center.draw_rect(Rect2(inset, inset + thick, thick, vs.y - (inset + thick) * 2.0), col)
		center.draw_rect(Rect2(vs.x - inset - thick, inset + thick, thick, vs.y - (inset + thick) * 2.0), col)

func _draw_fx_overlay(vs: Vector2, reduced: bool) -> void:
	if fx_t <= 0.0 or _fx_dur <= 0.0: return
	var u := clampf(1.0 - fx_t / _fx_dur, 0.0, 1.0)   # 0 at start, 1 at end
	var fade := clampf(fx_t / _fx_dur, 0.0, 1.0)
	var c := vs * 0.5
	match _fx_kind:
		"jaws":
			# Curved top & bottom jaw-bite dark vignette snap
			var snap := sin(minf(1.0, u * 3.0) * PI * 0.5) * pow(fade, 0.75)
			var depth := vs.y * (0.11 if reduced else 0.23) * snap
			var alpha := (0.52 if reduced else 0.78) * snap
			var segs := 18
			for side: float in [-1.0, 1.0]:
				var poly := PackedVector2Array()
				var edge_y: float = 0.0 if side < 0.0 else vs.y
				poly.append(Vector2(0.0, edge_y))
				poly.append(Vector2(vs.x, edge_y))
				for i in range(segs, -1, -1):
					var f := float(i) / float(segs)
					var x := f * vs.x
					var arch := sin(f * PI)
					var tooth: float = (1.0 if i % 2 == 1 and i > 2 and i < segs - 2 else 0.0) * (0.0 if reduced else depth * 0.16)
					var inner_y: float = edge_y - side * (depth * (0.28 + 0.72 * arch) + tooth)
					poly.append(Vector2(x, inner_y))
				center.draw_colored_polygon(poly, Color(0.03, 0.02, 0.018, alpha))
		"butt":
			# A blunt knock: a thick ring that opens out, with short cracks around it
			var prog := 1.0 if reduced else clampf(u / 0.30, 0.0, 1.0)
			var a := (0.30 if reduced else 0.66) * pow(fade, 0.9)
			var r := minf(vs.x, vs.y) * lerpf(0.05, 0.20, 1.0 - pow(1.0 - prog, 2.0))
			center.draw_arc(c, r, 0.0, TAU, 48, Color(0.86, 0.34, 0.22, a * 0.45), lerpf(16.0, 5.0, prog), true)
			center.draw_arc(c, r, 0.0, TAU, 48, Color(1.0, 0.88, 0.62, a), 3.0, true)
			for k: int in 8:
				var d := Vector2.from_angle(TAU * (float(k) + 0.35 * float(k % 2)) / 8.0)
				center.draw_line(c + d * r * 1.12, c + d * r * lerpf(1.2, 1.55, prog), Color(1.0, 0.88, 0.62, a * 0.8), 3.0, true)
		"tail":
			# Curved horizontal motion-arc sweep across lower-center
			var prog := 1.0 if reduced else clampf(u / 0.30, 0.0, 1.0)
			var a := (0.34 if reduced else 0.72) * pow(fade, 0.85)
			var r_x := vs.x * 0.30
			var r_y := vs.y * 0.09
			var base := c + Vector2(0.0, vs.y * 0.09)
			var a0 := PI * 0.88
			var a1 := lerpf(a0, PI * 0.12, prog)
			var pts := PackedVector2Array()
			for s in 17:
				var ang := lerpf(a0, a1, float(s) / 16.0)
				pts.append(base + Vector2(cos(ang) * r_x, sin(ang) * r_y))
			center.draw_polyline(pts, Color(0.85, 0.68, 0.42, a * 0.45), 11.0, true)
			center.draw_polyline(pts, Color(0.98, 0.92, 0.78, a * 0.90), 4.0, true)

func _draw_center() -> void:
	if not sim or sim.p == null or sim.mode != "play" or big_map: return
	var vs := center.size
	var c := vs * 0.5
	var p := sim.p
	var reduced := _is_reduced()

	# Underwater murky wash & drowning edge pulse
	if p.submerged:
		var pulse_u := 0.55 if reduced else (0.75 + 0.25 * sin(_ui_t * 4.5))
		center.draw_rect(Rect2(Vector2.ZERO, vs), Color(0.06, 0.24, 0.25, 0.34 if p.drowning else 0.24))
		if p.drowning:
			var edge_col := Color(0.62, 0.08, 0.08, 0.32 * pulse_u)
			var th := minf(vs.x, vs.y) * 0.09
			center.draw_rect(Rect2(0.0, 0.0, vs.x, th), edge_col)
			center.draw_rect(Rect2(0.0, vs.y - th, vs.x, th), edge_col)
			center.draw_rect(Rect2(0.0, th, th, vs.y - th * 2.0), edge_col)
			center.draw_rect(Rect2(vs.x - th, th, th, vs.y - th * 2.0), edge_col)

	# Low-HP edge vignette
	_draw_low_hp_vignette(vs, p.hp, reduced)
	# Directional attack FX (jaws / headbutt / tail)
	_draw_fx_overlay(vs, reduced)

	# Subtle center aim dot (first-person only — third-person stays clean like RDR2/Stray)
	if not p.third_person:
		center.draw_circle(c, 3.4, Color(0.02, 0.03, 0.02, 0.45))
		center.draw_circle(c, 2.0, Color(INK, 0.72))

	# Stamina / breath ring
	if p.sta < 99.0 or p.swimming:
		center.draw_arc(c, 16.0, 0.0, TAU, 40, Color(0.02, 0.03, 0.02, 0.42), 4.0, true)
		var col := NEED_RED_HI if p.drowning else (Color("#ff8a6a") if p.winded or p.sta < 20.0 else Color(INK, 0.68))
		center.draw_arc(c, 16.0, -PI * 0.5, -PI * 0.5 + TAU * clampf(p.sta / 100.0, 0.0, 1.0), 40, col, 2.6, true)

	# Stalker directional edge cues (cue_dir)
	var cue_r := minf(vs.x, vs.y) * 0.37
	for q in _cues:
		var frac := clampf(float(q.t) / maxf(0.001, float(q.dur)), 0.0, 1.0)
		var str_v: float = float(q.s)
		var a_ang: float = float(q.a) - PI * 0.5
		var pulse := 1.0 if reduced else (0.82 + 0.18 * sin(_ui_t * 6.0))
		var alpha := frac * (0.28 if reduced else 0.52) * str_v * pulse
		var spread := 0.22 + 0.16 * str_v
		var col := Color(0.95, 0.58, 0.30, alpha * 0.45) if str_v < 0.6 else Color(0.92, 0.34, 0.24, alpha * 0.50)
		center.draw_arc(c, cue_r, a_ang - spread, a_ang + spread, 20, col, 10.0, true)
		center.draw_arc(c, cue_r, a_ang - spread * 0.65, a_ang + spread * 0.65, 16, Color(AMBER, alpha), 3.2, true)

	# Directional hit & attack warning arcs
	for it: Array in [[hit_a, hit_t / 0.9, Color("#ff5a3c"), 92.0], [tell_a, tell_t / 0.7, AMBER, 84.0]]:
		var k_a: float = clampf(it[1], 0.0, 1.0)
		if k_a <= 0.0: continue
		var a: float = float(it[0]) - PI * 0.5
		var rad: float = float(it[3])
		var col: Color = it[2]
		center.draw_arc(c, rad - 4.0, a - 0.30, a + 0.30, 16, Color(col, k_a * 0.78), 3.6, true)
		var at := c + Vector2(cos(a), sin(a)) * (rad + 4.0)
		var tri := PackedVector2Array()
		for v: Vector2 in [Vector2(13, 0), Vector2(-4, 9), Vector2(-1, 0), Vector2(-4, -9)]:
			tri.append(at + v.rotated(a))
		center.draw_colored_polygon(tri, Color(col, k_a))

# ---------------- per-frame & 10Hz updates ----------------
func _tod_label() -> String:
	var td := sim.tod()
	if td == "day":
		var f := sim.frac()
		if f < 0.43: return "Morning"
		if f < 0.58: return "Midday"
		return "Afternoon"
	return td.capitalize()

func step(dt: float) -> void:
	if not sim: return
	_ui_t += dt
	_sync_vitals(dt, false)
	if toast_t > 0.0:
		toast_t -= dt
		if toast_t <= 0.0 and toasts.size():
			toasts.pop_front()
			_render_toasts()
			if toasts.size(): toast_t = 5.2
	if sure_t > 0.0:
		sure_t -= dt
		if sure_t <= 0.0: restart_btn.text = "Start a new life"
	if _goal_t > 0.0:
		_goal_t = maxf(0.0, _goal_t - dt)
		if goal_banner:
			if _goal_t <= 0.0:
				goal_banner.visible = false
			else:
				goal_banner.visible = _play_on and not big_map
				var elapsed := _goal_dur - _goal_t
				var a := 1.0
				var slide := 0.0
				if elapsed < 0.25:
					a = elapsed / 0.25
					slide = (1.0 - a) * (-8.0) if not _is_reduced() else 0.0
				elif _goal_t < 0.45:
					a = _goal_t / 0.45
				goal_banner.modulate.a = clampf(a, 0.0, 1.0)
				goal_banner.offset_top = _goal_base_y + slide
				goal_banner.offset_bottom = _goal_base_y + 42.0 + slide
	if _foe_trail_bar and foe_box.visible:
		if _foe_trail_hold > 0.0:
			_foe_trail_hold = maxf(0.0, _foe_trail_hold - dt)
		elif _foe_trail > foe_bar.value:
			_foe_trail = lerpf(_foe_trail, foe_bar.value, 1.0 - exp(-dt * 4.5))
		else:
			_foe_trail = foe_bar.value
		_foe_trail_bar.value = _foe_trail
	fx_t = maxf(0.0, fx_t - dt)
	if fx_t <= 0.0: fx_rect.color.a = 0.0
	hit_t = maxf(0.0, hit_t - dt)
	tell_t = maxf(0.0, tell_t - dt)
	var keep_cues: Array[Dictionary] = []
	for q in _cues:
		q.t = float(q.t) - dt
		if float(q.t) > 0.0: keep_cues.append(q)
	_cues = keep_cues
	flash.color.a = sim.flash if not _is_reduced() else 0.0
	var vs := get_viewport().get_visible_rect().size
	var k: float = game.view.lid_k
	var lids_on := k > 0.001
	lid_t.visible = lids_on
	lid_b.visible = lids_on
	if lids_on:
		var half_h := vs.y * 0.52
		lid_t.position = Vector2(0, (k - 1.0) * half_h)
		lid_t.size = Vector2(vs.x, half_h)
		lid_b.position = Vector2(0, vs.y - k * half_h)
		lid_b.size = Vector2(vs.x, half_h)
	if _hud_peek_t > 0.0:
		_hud_peek_t = maxf(0.0, _hud_peek_t - dt)
	if _clock_peek_t > 0.0:
		_clock_peek_t = maxf(0.0, _clock_peek_t - dt)
	minimap.visible = false
	if _play_on and not big_map and sim.mode == "play" and sim.p != null:
		var p := sim.p
		var show_all := (not dynamic_hud) or _hud_peek_t > 0.0
		var want_hp := 1.0 if (p.hp < LOW_HP or show_all) else 0.0
		var want_food := 1.0 if (p.food < LOW_FOOD or show_all) else 0.0
		var want_water := 1.0 if (p.water < LOW_WATER or show_all) else 0.0
		for pair: Array in [["hp", want_hp], ["food", want_food], ["water", want_water]]:
			var key: String = pair[0]
			var wv: float = pair[1]
			var cur: float = float(_need_a[key])
			var rate := 5.5 if wv > cur else 1.8
			_need_a[key] = lerpf(cur, wv, 1.0 - exp(-dt * rate))
			if float(_need_a[key]) < 0.005 and wv == 0.0: _need_a[key] = 0.0
		_hud_alpha = maxf(float(_need_a.hp), maxf(float(_need_a.food), float(_need_a.water)))
		stats.modulate.a = 1.0
		if _hud_alpha > 0.01: stats.queue_redraw()
		var want_clock := 1.0 if ((not dynamic_hud) or _clock_peek_t > 0.0 or _hud_peek_t > 0.0) else 0.0
		var kc := 1.0 - exp(-dt * (5.0 if want_clock > _map_alpha else 1.4))
		_map_alpha = lerpf(_map_alpha, want_clock, kc)
		clock.modulate.a = _map_alpha
	else:
		_hud_alpha = 0.0
		_map_alpha = 0.0
		_need_a.hp = 0.0
		_need_a.food = 0.0
		_need_a.water = 0.0
		clock.modulate.a = 0.0
	center.queue_redraw()
	if big_map: big_map_c.queue_redraw()

func set_play_visible(on: bool) -> void:
	_play_on = on
	for c: Control in [stats, conds, clock, notes, center, prompt, toast_box]: c.visible = on
	minimap.visible = false
	if goal_banner: goal_banner.visible = on and not big_map and _goal_t > 0.0
	if not on:
		foe_box.visible = false
		look_hint.visible = false

func _rebuild_conds(list: Array[String]) -> void:
	_last_conds = list.duplicate()
	for c in conds.get_children(): c.queue_free()
	for kc in list:
		var severe := kc in SEVERE_CONDS
		var pill := PanelContainer.new()
		pill.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var bg := Color(0.24, 0.065, 0.052, 0.88) if severe else Color(0.22, 0.15, 0.052, 0.88)
		var rim := Color("#e0634b") if severe else Color("#e6b05c")
		pill.add_theme_stylebox_override("panel", _make_sb(bg, 11, rim, 1, 10, 4))
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 7)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pill.add_child(hb)
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(9, 14)
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dcol := Color("#ff7a64") if severe else AMBER
		dot.draw.connect(func() -> void: dot.draw_circle(Vector2(4.5, 7.5), 3.6, dcol))
		hb.add_child(dot)
		var lbl := _label(Rules.COND[kc].name, 14, INK)
		hb.add_child(lbl)
		conds.add_child(pill)

## the slower part, ten times a second
func refresh(prompts: Array, track: String, pad_on: bool, mouse_free: bool) -> void:
	_pad_cache = pad_on
	var p := sim.p
	var F := sim.F
	stats.queue_redraw()
	var clist := sim.conditions()
	if clist != _last_conds:
		_rebuild_conds(clist)
	var calm := p.hidden
	for e in sim.ents:
		if not e.dead and e.target is Player and e.state == "fight" and Sim.dist(e, p) < 60.0: calm = false
	var list: Array[String] = []
	var mission := Story.active_mission(sim)
	if mission != "": list.append("› " + mission)
	if sim.raining(): list.append("Raining · scent masked")
	if sim.carry != null: list.append("In your mother's jaws")
	elif p.asleep: list.append("Asleep")
	elif calm: list.append("Hidden · resting" if p.resting else "Hidden")
	elif p.resting: list.append("Crouching in the open")
	elif p.crouch: list.append("Crouching")
	if p.meat > 0: list.append("Carrying meat")
	if F.get("herd_t", 0.0) > sim.time: list.append("The herd is watching over you")
	var ntxt := "\n".join(list)
	notes.text = ntxt
	notes.add_theme_stylebox_override("normal", _notes_sb if ntxt != "" else _notes_empty)
	notes.offset_bottom = notes.offset_top
	notes.reset_size()
	clock.text = "Day %d · %s" % [sim.day(), _tod_label()]
	var f: Ent = sim.foe if sim.foe != null and not sim.foe.dead and not sim.foe.swimmer else null
	foe_box.visible = f != null and not big_map and _play_on
	if f:
		foe_name.text = "Male Tyrannosaurus" if f.tag == "male" else String(f.S.name)
		var ratio := clampf(f.hp / maxf(1.0, f.max_hp), 0.0, 1.0)
		if f != _last_foe:
			_last_foe = f
			_foe_trail = ratio
			_foe_trail_hold = 0.0
		elif ratio < foe_bar.value - 0.005:
			_foe_trail_hold = 0.16
		foe_bar.value = ratio
		_foe_trail_bar.value = maxf(_foe_trail, ratio)
	else:
		_last_foe = null
	var html := ""
	for v: Dictionary in prompts:
		var kp := _fmt_key_compact(game.key_name(v.k), pad_on)
		html += "[bgcolor=#0c120ec8] %s  [color=#f3ead2]%s[/color]  [/bgcolor]\n" % [kp, v.label]
	if prompts.is_empty() and track != "":
		html += "[bgcolor=#0c120eb4]  [color=#d8ceb6]%s[/color]  [/bgcolor]" % track
	if html != "": html = "[center]" + html.strip_edges() + "[/center]"
	prompt.text = html
	prompt.visible = html != "" and (sim.mode == "play" or (sim.hatch != null and sim.mode == "hatch")) and not big_map and _play_on
	look_hint.visible = mouse_free and not pad_on and sim.mode == "play" and not big_map and _play_on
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
	if _chap_tw and _chap_tw.is_valid(): _chap_tw.kill()
	chap.modulate.a = 0.0
	var reduced := _is_reduced()
	var fade_in := 0.35 if reduced else 0.75
	var hold := 1.7 if reduced else 2.4
	var fade_out := 0.35 if reduced else 0.75
	_chap_tw = create_tween()
	_chap_tw.tween_property(chap, "modulate:a", 1.0, fade_in)
	_chap_tw.tween_interval(hold)
	_chap_tw.tween_property(chap, "modulate:a", 0.0, fade_out)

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
		if c.has("ch"): txt += "\n[b][color=#ffd890]Chapter %s: %s[/color][/b]\n" % [ROMAN[c.ch - 1] if c.ch - 1 < ROMAN.size() else str(c.ch), Rules.STAGE[mini(3, c.ch - 1)].name]
		else: txt += "[color=#c9bfa4]Day %d[/color]  %s\n" % [c.day, c.t]
	end_log.text = txt + "\n[color=#c9bfa4]World seed %d[/color]" % sim.seed
	keep_btn.visible = full
	var has_dawn := not full and Story.has_save()
	if dawn_btn:
		dawn_btn.visible = has_dawn
		if has_dawn:
			var info := Story.peek_save()
			dawn_btn.text = "Wake at Dawn (Day %d)" % int(info.get("day", sim.day()))
	_wire_end_focus(full)
	show_menu(end_menu, true)
	set_play_visible(false)
	(keep_btn if full else (dawn_btn if has_dawn else again_btn)).grab_focus()

## the list of controls, in words that fit the stage you are in. On the title it covers the whole life.
func build_keys(title_mode: bool, pad: bool) -> void:
	_pad_cache = pad
	_update_map_hint(pad)
	var st := -1 if title_mode else sim.stage()
	var F := sim.F
	var k := func(a: String) -> String: return _fmt_key(game.key_label(a, pad), pad)
	var rows: Array = [
		[_fmt_key("Sticks" if pad else "WASD", pad), "Left stick walks, right stick looks" if pad else "Walk. Move the mouse to look"],
		[k.call("run"), "Hold to run (or click the left stick)" if pad else "Run"],
		[k.call("interact"), "Do what the prompt says: eat, drink, play, sleep, stare something down"],
		[k.call("bite"), "Bite"],
	]
	if title_mode: rows.append([k.call("claw") + " " + k.call("tail"), "Headbutt (learned as a juvenile), tail swipe (subadult)"])
	elif st >= 1: rows.append([k.call("claw"), "Headbutt" if F.get("claw", false) else "Headbutt (you have not learned it yet)"])
	if not title_mode and st >= 2: rows.append([k.call("tail"), "Tail swipe, hits what is behind you"])
	rows.append([k.call("crouch"), "Crouch to hide, keep still to heal. In a fight: dodge (hold it to crouch)"] if pad else [k.call("crouch") + " " + k.call("dodge"), "Crouch to hide, keep still to heal. Space dodges"])
	rows.append([k.call("sniff"), "Sniff: pink is a female, yellow food, blue water, red hunts you" if st >= 2 else "Sniff: yellow is food, blue water, red hunts you. Footprints show too"])
	rows.append([k.call("call"), "Call for help when you are young. Threaten when you are grown" if title_mode else ("Call for help" if st == 0 else "Call for help. Only a sibling nearby can come" if st == 1 else "Threaten")])
	if title_mode: rows.append([k.call("food"), "Call others to food as a baby. Call for a mate when you are grown"])
	elif st == 0: rows.append([k.call("food"), "Call your family to food"])
	elif st >= 2: rows.append([k.call("food"), "Attract a mate"])
	if not title_mode and st == 0: rows.append([k.call("carry"), "Explore with a sibling, or let them eat first"])
	if not title_mode and st == 3: rows.append([k.call("carry"), "Pick up meat for your young"])
	rows.append([k.call("map"), "Map, story & family. " + ("R3 switches camera · D-pad left peeks HUD · Options pauses" if pad else "Tab switches camera · H peeks HUD · P pauses")])
	var t := ""
	for r: Array in rows: t += "%s   %s\n" % [r[0], r[1]]
	for l in keys_lbls: l.text = t.strip_edges()
