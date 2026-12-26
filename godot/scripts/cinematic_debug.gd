class_name CinematicDebug
extends CanvasLayer
## Live in-game Cinematic Look-Dev Studio overlay (toggle with F4 / F9).
## Controls color grading (contrast/saturation/brightness/warmth/shadow tint),
## dinosaur rim light, SSS, feather backlight, wet scale sheen, fern translucency,
## dappled canopy light, aerial perspective, height fog, sky energy, and Depth of Field bokeh,
## with 1-click reference mood presets plus Copy / Save / Load JSON.

var game: Node
var view: View
var open := false

var _panel: PanelContainer
var _status_lbl: Label
var _preset_in: LineEdit
var _enable_cb: CheckBox
var _controls: Dictionary = {}
var _val_lbls: Dictionary = {}
var _syncing := false

const DEFAULTS := {
	enabled = false,
	# Color grading & split-temperature look
	contrast = 1.07,
	saturation = 1.12,
	brightness = 1.01,
	sun_warmth = 0.0,        # -1 cool daylight .. +1 golden amber
	shadow_tint = 0.0,       # -1 cool blue-teal .. +1 warm earthy/violet
	# Dinosaur materials (RexRig & Models)
	skin_rim = 0.42,
	feather_rim = 0.78,
	rim_tint = 0.60,
	skin_sss = 0.34,
	feather_backlight = 1.0,
	wet_override_on = false,
	wet_scale_sheen = 0.20,
	# Foliage & forest floor
	fern_backlight = 1.0,
	canopy_dapple = 0.42,
	# Atmosphere & aerial depth
	aerial_perspective = 0.55,
	height_fog = 0.06,
	sun_scatter = 0.52,
	sky_energy = 1.12,
	# Camera Depth of Field (wildlife lens bokeh)
	dof_enabled = false,
	dof_distance = 14.0,
	dof_transition = 18.0,
	dof_amount = 0.08,
}

## 1-click starting moods inspired by the 5 prehistoric reference paintings
const MOODS := {
	golden_prairie = {
		label = "Golden Prairie",
		contrast = 1.12, saturation = 1.18, brightness = 1.03,
		sun_warmth = 0.72, shadow_tint = -0.35,
		skin_rim = 0.65, feather_rim = 1.15, rim_tint = 0.75,
		skin_sss = 0.48, feather_backlight = 1.35,
		wet_override_on = false, wet_scale_sheen = 0.12,
		fern_backlight = 1.25, canopy_dapple = 0.25,
		aerial_perspective = 0.72, height_fog = 0.09, sun_scatter = 0.85, sky_energy = 1.28,
		dof_enabled = false, dof_distance = 16.0, dof_transition = 22.0, dof_amount = 0.06,
	},
	misty_raptor = {
		label = "Misty Raptor",
		contrast = 1.10, saturation = 1.14, brightness = 1.00,
		sun_warmth = -0.18, shadow_tint = -0.65,
		skin_rim = 0.72, feather_rim = 1.45, rim_tint = 0.32,
		skin_sss = 0.32, feather_backlight = 1.40,
		wet_override_on = false, wet_scale_sheen = 0.28,
		fern_backlight = 1.45, canopy_dapple = 0.50,
		aerial_perspective = 0.82, height_fog = 0.16, sun_scatter = 0.92, sky_energy = 1.18,
		dof_enabled = true, dof_distance = 9.0, dof_transition = 14.0, dof_amount = 0.10,
	},
	dappled_canopy = {
		label = "Dappled Canopy",
		contrast = 1.16, saturation = 1.16, brightness = 0.98,
		sun_warmth = 0.35, shadow_tint = -0.25,
		skin_rim = 0.50, feather_rim = 0.95, rim_tint = 0.55,
		skin_sss = 0.38, feather_backlight = 1.20,
		wet_override_on = false, wet_scale_sheen = 0.22,
		fern_backlight = 1.60, canopy_dapple = 0.88,
		aerial_perspective = 0.48, height_fog = 0.07, sun_scatter = 0.78, sky_energy = 1.08,
		dof_enabled = false, dof_distance = 12.0, dof_transition = 16.0, dof_amount = 0.07,
	},
	swamp_gloss = {
		label = "Swamp Gloss",
		contrast = 1.09, saturation = 1.22, brightness = 1.00,
		sun_warmth = 0.12, shadow_tint = -0.50,
		skin_rim = 0.80, feather_rim = 0.85, rim_tint = 0.42,
		skin_sss = 0.56, feather_backlight = 1.10,
		wet_override_on = true, wet_scale_sheen = 0.92,
		fern_backlight = 1.35, canopy_dapple = 0.35,
		aerial_perspective = 0.76, height_fog = 0.18, sun_scatter = 0.65, sky_energy = 1.15,
		dof_enabled = true, dof_distance = 8.0, dof_transition = 12.0, dof_amount = 0.11,
	},
}

var cfg: Dictionary = DEFAULTS.duplicate(true)

func setup(g: Node, v: View) -> void:
	game = g
	view = v
	layer = 5
	visible = false
	_build_ui()
	_sync_controls()

func toggle() -> void:
	set_open(not open)

func set_open(on: bool) -> void:
	open = on
	visible = on
	if on:
		if not bool(cfg.enabled):
			capture_from_scene(false)
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
		_set_status("F4 closes · F3 Env · Hold RMB to orbit")
	else:
		if game != null and game.has_method("_any_debug_open") and game._any_debug_open():
			return
		if game != null and game.has_method("_capture"):
			game._capture()

func _set_status(msg: String) -> void:
	if _status_lbl: _status_lbl.text = msg

func _make_sb(bg: Color, r: int = 8, border: Color = Color(0.68, 0.84, 0.82, 0.35), bw: int = 1, ph: int = 10, pv: int = 8) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(r)
	if bw > 0:
		sb.border_color = border
		sb.set_border_width_all(bw)
	sb.content_margin_left = ph
	sb.content_margin_right = ph
	sb.content_margin_top = pv
	sb.content_margin_bottom = pv
	return sb

func _build_ui() -> void:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	# Docked on the LEFT so F4 (Look-Dev) and F3 (Environment) can even be open side-by-side!
	_panel = PanelContainer.new()
	_panel.anchor_left = 0.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = 12.0
	_panel.offset_top = 12.0
	_panel.offset_right = 382.0
	_panel.offset_bottom = -12.0
	_panel.add_theme_stylebox_override("panel", _make_sb(Color(0.045, 0.056, 0.068, 0.92), 12, Color(0.62, 0.84, 0.86, 0.42), 1, 12, 10))
	root.add_child(_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	_panel.add_child(outer)

	# Header
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	outer.add_child(hdr)
	var title := Label.new()
	title.text = "Cinematic Look-Dev (F4)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("#9be3e8"))
	hdr.add_child(title)
	var close_b := _small_btn("✕", func() -> void: set_open(false))
	close_b.custom_minimum_size = Vector2(28, 26)
	hdr.add_child(close_b)

	# Master override + Capture / Reset
	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 6)
	outer.add_child(top_row)
	_enable_cb = CheckBox.new()
	_enable_cb.text = "Override Live"
	_enable_cb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_enable_cb.add_theme_font_size_override("font_size", 13)
	_enable_cb.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		cfg.enabled = on
		_push_to_view()
		_set_status("Look-Dev overrides ON" if on else "Default Hell Creek look restored"))
	top_row.add_child(_enable_cb)
	top_row.add_child(_small_btn("Capture", func() -> void: capture_from_scene(true)))
	top_row.add_child(_small_btn("Reset", reset_defaults))

	# 1-Click Reference Mood Presets (2x2 grid)
	_add_section(outer, "QUICK REFERENCE MOODS")
	var mood_grid := GridContainer.new()
	mood_grid.columns = 2
	mood_grid.add_theme_constant_override("h_separation", 5)
	mood_grid.add_theme_constant_override("v_separation", 5)
	outer.add_child(mood_grid)
	for mk: String in ["golden_prairie", "misty_raptor", "dappled_canopy", "swamp_gloss"]:
		var md: Dictionary = MOODS[mk]
		var mb := _small_btn(String(md.label), func() -> void: apply_mood(mk))
		mb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		mood_grid.add_child(mb)

	# Scrollable slider groups
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	sc.add_child(list)

	_add_section(list, "COLOR GRADING & FILM LOOK")
	_add_slider(list, "contrast", "Contrast", 0.60, 1.60, 0.01, "%.2f")
	_add_slider(list, "saturation", "Saturation", 0.00, 2.00, 0.02, "%.2f")
	_add_slider(list, "brightness", "Brightness", 0.50, 1.60, 0.01, "%.2f")
	_add_slider(list, "sun_warmth", "Sun Warmth (Cool↔Gold)", -1.0, 1.0, 0.02, "%+.2f")
	_add_slider(list, "shadow_tint", "Shadow Fill (Teal↔Warm)", -1.0, 1.0, 0.02, "%+.2f")

	_add_section(list, "DINOSAUR RIM LIGHT, SSS & WETNESS")
	_add_slider(list, "skin_rim", "Skin Rim Light", 0.0, 1.6, 0.02, "%.2f")
	_add_slider(list, "feather_rim", "Feather Rim Halo", 0.0, 2.2, 0.02, "%.2f")
	_add_slider(list, "rim_tint", "Rim Color Tint", 0.0, 1.0, 0.02, "%.2f")
	_add_slider(list, "skin_sss", "Skin Subsurface (SSS)", 0.0, 1.0, 0.02, "%.2f")
	_add_slider(list, "feather_backlight", "Feather Backlight Glow", 0.0, 2.2, 0.05, "%.2f")
	_add_toggle(list, "wet_override_on", "Override Wet Scale Sheen")
	_add_slider(list, "wet_scale_sheen", "Wet Sheen / Gloss", 0.0, 1.0, 0.02, "%.2f")

	_add_section(list, "FOLIAGE & FOREST CANOPY")
	_add_slider(list, "fern_backlight", "Fern Translucency", 0.0, 2.4, 0.05, "%.2f")
	_add_slider(list, "canopy_dapple", "Dappled Canopy Light", 0.0, 1.0, 0.02, "%.2f")

	_add_section(list, "ATMOSPHERE & AERIAL DEPTH")
	_add_slider(list, "aerial_perspective", "Aerial Perspective", 0.0, 1.0, 0.02, "%.2f")
	_add_slider(list, "height_fog", "Valley Height Mist", 0.0, 0.35, 0.005, "%.3f")
	_add_slider(list, "sun_scatter", "Sun Scatter (God-Ray)", 0.0, 1.5, 0.02, "%.2f")
	_add_slider(list, "sky_energy", "Sky Energy", 0.3, 2.5, 0.02, "%.2f")

	_add_section(list, "CAMERA DEPTH OF FIELD (BOKEH)")
	_add_toggle(list, "dof_enabled", "Depth of Field Enabled")
	_add_slider(list, "dof_distance", "Focus Distance (m)", 2.0, 45.0, 0.5, "%.1f m")
	_add_slider(list, "dof_transition", "Blur Falloff (m)", 2.0, 50.0, 0.5, "%.1f m")
	_add_slider(list, "dof_amount", "Bokeh Strength", 0.0, 0.25, 0.005, "%.3f")

	# Preset filename + Copy / Save / Load footer
	var div := ColorRect.new()
	div.color = Color(0.62, 0.84, 0.86, 0.28)
	div.custom_minimum_size = Vector2(0, 1)
	outer.add_child(div)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	outer.add_child(p_row)
	var p_lbl := Label.new()
	p_lbl.text = "Preset:"
	p_lbl.add_theme_font_size_override("font_size", 12)
	p_lbl.add_theme_color_override("font_color", Color("#b7d0d2"))
	p_row.add_child(p_lbl)
	_preset_in = LineEdit.new()
	_preset_in.text = "cinematic_preset"
	_preset_in.placeholder_text = "preset name"
	_preset_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preset_in.add_theme_font_size_override("font_size", 13)
	p_row.add_child(_preset_in)

	var btn_row := HBoxContainer.new()
	btn_row.add_theme_constant_override("separation", 6)
	outer.add_child(btn_row)
	var b_copy := _small_btn("Copy JSON", copy_values)
	b_copy.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_save := _small_btn("Save JSON", func() -> void: save_preset(_preset_in.text))
	b_save.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var b_load := _small_btn("Load JSON", func() -> void: load_preset(_preset_in.text))
	b_load.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btn_row.add_child(b_copy)
	btn_row.add_child(b_save)
	btn_row.add_child(b_load)

	_status_lbl = Label.new()
	_status_lbl.text = "F4 closes · Hold RMB to orbit"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color("#9be3e8"))
	outer.add_child(_status_lbl)

func _small_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", 12)
	b.custom_minimum_size = Vector2(0, 26)
	b.add_theme_stylebox_override("normal", _make_sb(Color(0.12, 0.17, 0.20, 0.92), 6, Color(0.62, 0.84, 0.86, 0.35), 1, 8, 3))
	b.add_theme_stylebox_override("hover", _make_sb(Color(0.18, 0.26, 0.30, 0.96), 6, Color(0.75, 0.95, 0.98, 0.78), 1, 8, 3))
	b.add_theme_stylebox_override("pressed", _make_sb(Color(0.20, 0.32, 0.36, 0.96), 6, Color("#9be3e8"), 1, 8, 3))
	b.pressed.connect(cb)
	return b

func _add_section(parent: VBoxContainer, txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#9be3e8"))
	parent.add_child(l)

func _add_toggle(parent: VBoxContainer, key: String, label_txt: String) -> void:
	var cb := CheckBox.new()
	cb.text = label_txt
	cb.add_theme_font_size_override("font_size", 12)
	cb.toggled.connect(func(on: bool) -> void:
		if _syncing: return
		cfg[key] = on
		cfg.enabled = true
		_sync_enable()
		_push_to_view())
	parent.add_child(cb)
	_controls[key] = cb

func _add_slider(parent: VBoxContainer, key: String, label_txt: String, lo: float, hi: float, stp: float, fmt: String) -> void:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 1)
	parent.add_child(box)
	var top := HBoxContainer.new()
	box.add_child(top)
	var l := Label.new()
	l.text = label_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color("#e2ecee"))
	top.add_child(l)
	var vl := Label.new()
	vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	vl.add_theme_font_size_override("font_size", 12)
	vl.add_theme_color_override("font_color", Color("#ffd890"))
	vl.set_meta("fmt", fmt)
	top.add_child(vl)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = stp
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sl.value_changed.connect(func(val: float) -> void:
		vl.text = fmt % val
		if _syncing: return
		cfg[key] = val
		cfg.enabled = true
		_sync_enable()
		_push_to_view())
	box.add_child(sl)
	_controls[key] = sl
	_val_lbls[key] = vl

func _sync_enable() -> void:
	_syncing = true
	if _enable_cb: _enable_cb.button_pressed = bool(cfg.enabled)
	_syncing = false

func _sync_controls() -> void:
	_syncing = true
	if _enable_cb: _enable_cb.button_pressed = bool(cfg.enabled)
	for key: String in _controls:
		var c: Control = _controls[key]
		if c is HSlider:
			var val := float(cfg.get(key, 0.0))
			(c as HSlider).value = val
			if _val_lbls.has(key):
				var vl: Label = _val_lbls[key]
				vl.text = String(vl.get_meta("fmt", "%.2f")) % val
		elif c is CheckBox:
			(c as CheckBox).button_pressed = bool(cfg.get(key, false))
	_syncing = false

func _push_to_view() -> void:
	if view == null: return
	view.debug_cinema = cfg.duplicate(true)

func apply_mood(mood_key: String) -> void:
	if not MOODS.has(mood_key): return
	var md: Dictionary = MOODS[mood_key]
	for k: String in md:
		if k != "label":
			cfg[k] = md[k]
	cfg.enabled = true
	if _preset_in: _preset_in.text = mood_key
	_sync_controls()
	_push_to_view()
	_set_status("Applied mood: " + String(md.label))

func capture_from_scene(enable_now: bool = true) -> void:
	if view == null or view.env == null: return
	var e := view.env
	cfg.contrast = e.adjustment_contrast
	cfg.saturation = e.adjustment_saturation
	cfg.brightness = e.adjustment_brightness
	cfg.aerial_perspective = e.fog_aerial_perspective
	cfg.height_fog = e.fog_height_density
	cfg.sun_scatter = e.fog_sun_scatter
	if view.sky_mat:
		cfg.sky_energy = view.sky_mat.sky_energy_multiplier
	if view.cam_attr:
		cfg.dof_enabled = view.cam_attr.dof_blur_far_enabled
		cfg.dof_distance = view.cam_attr.dof_blur_far_distance
		cfg.dof_transition = view.cam_attr.dof_blur_far_transition
		cfg.dof_amount = view.cam_attr.dof_blur_amount
	if enable_now: cfg.enabled = true
	_sync_controls()
	_push_to_view()
	if enable_now: _set_status("Captured live cinematic settings")

func reset_defaults() -> void:
	cfg = DEFAULTS.duplicate(true)
	cfg.enabled = false
	_sync_controls()
	_push_to_view()
	if view != null:
		view.reset_cinematic_overrides()
	_set_status("Reset to default Hell Creek look")

# ---------------- Export / Save / Load JSON ----------------
func to_dict() -> Dictionary:
	return {
		contrast = snappedf(float(cfg.contrast), 0.01),
		saturation = snappedf(float(cfg.saturation), 0.01),
		brightness = snappedf(float(cfg.brightness), 0.01),
		sun_warmth = snappedf(float(cfg.sun_warmth), 0.01),
		shadow_tint = snappedf(float(cfg.shadow_tint), 0.01),
		skin_rim = snappedf(float(cfg.skin_rim), 0.01),
		feather_rim = snappedf(float(cfg.feather_rim), 0.01),
		rim_tint = snappedf(float(cfg.rim_tint), 0.01),
		skin_sss = snappedf(float(cfg.skin_sss), 0.01),
		feather_backlight = snappedf(float(cfg.feather_backlight), 0.01),
		wet_override_on = bool(cfg.wet_override_on),
		wet_scale_sheen = snappedf(float(cfg.wet_scale_sheen), 0.01),
		fern_backlight = snappedf(float(cfg.fern_backlight), 0.01),
		canopy_dapple = snappedf(float(cfg.canopy_dapple), 0.01),
		aerial_perspective = snappedf(float(cfg.aerial_perspective), 0.01),
		height_fog = snappedf(float(cfg.height_fog), 0.001),
		sun_scatter = snappedf(float(cfg.sun_scatter), 0.01),
		sky_energy = snappedf(float(cfg.sky_energy), 0.01),
		dof_enabled = bool(cfg.dof_enabled),
		dof_distance = snappedf(float(cfg.dof_distance), 0.1),
		dof_transition = snappedf(float(cfg.dof_transition), 0.1),
		dof_amount = snappedf(float(cfg.dof_amount), 0.001),
	}

func from_dict(d: Dictionary) -> void:
	if d.is_empty(): return
	for k: String in DEFAULTS:
		if k != "enabled" and d.has(k):
			if DEFAULTS[k] is bool: cfg[k] = bool(d[k])
			else: cfg[k] = float(d[k])
	cfg.enabled = true
	_sync_controls()
	_push_to_view()

func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")

func copy_values() -> String:
	var txt := to_json()
	DisplayServer.clipboard_set(txt)
	_set_status("Copied Cinematic JSON to clipboard!")
	return txt

func _preset_paths(preset_name: String) -> Array[String]:
	var fname := LightDebug._clean_name(preset_name) + ".json"
	var paths: Array[String] = []
	if not OS.has_feature("editor"):
		var exe_dir := OS.get_executable_path().get_base_dir()
		if exe_dir != "":
			paths.append(exe_dir.path_join("lighting_presets").path_join(fname))
	else:
		paths.append("res://lighting_presets/" + fname)
	paths.append("user://lighting_presets/" + fname)
	return paths

func save_preset(preset_name: String = "cinematic_preset") -> String:
	var txt := to_json()
	var saved_to := ""
	for path in _preset_paths(preset_name):
		var dir_path := path.get_base_dir()
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir_path))
		var f := FileAccess.open(path, FileAccess.WRITE)
		if f != null:
			f.store_string(txt)
			f.close()
			if saved_to == "": saved_to = ProjectSettings.globalize_path(path)
	if saved_to != "":
		_set_status("Saved: " + saved_to)
	else:
		_set_status("Could not write file (copied to clipboard)")
		DisplayServer.clipboard_set(txt)
	return saved_to

func load_preset(preset_name: String = "cinematic_preset") -> bool:
	for path in _preset_paths(preset_name):
		if not FileAccess.file_exists(path): continue
		var raw := FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			from_dict(parsed as Dictionary)
			_set_status("Loaded: " + path.get_file())
			return true
	_set_status("Preset not found: " + LightDebug._clean_name(preset_name) + ".json")
	return false
