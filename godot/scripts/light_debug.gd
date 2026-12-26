class_name LightDebug
extends CanvasLayer
## Live in-game Lighting & Environment Studio overlay (toggle with F3).
## Controls sun pitch/yaw, energy, shadow blur, ambient light, glow/bloom, fog & volumetric fog,
## SSAO, SSIL, and tonemapper exposure, with clipboard copy + JSON preset save/load.

const TONEMAP_NAMES := ["Linear", "Reinhard", "Filmic", "AgX"]
const TONEMAP_MODES := [
	Environment.TONE_MAPPER_LINEAR,
	Environment.TONE_MAPPER_REINHARDT,
	Environment.TONE_MAPPER_FILMIC,
	Environment.TONE_MAPPER_AGX,
]

var game: Node
var view: View
var open := false

var _panel: PanelContainer
var _status_lbl: Label
var _preset_in: LineEdit
var _enable_cb: CheckBox
var _controls: Dictionary = {}   # key -> Control (HSlider, CheckBox, OptionButton)
var _val_lbls: Dictionary = {}   # key -> Label
var _syncing := false

var cfg: Dictionary = {
	enabled = false,
	sun_pitch = 26.0,
	sun_yaw = -40.0,
	sun_energy = 2.35,
	shadow_blur = 1.25,
	ambient_energy = 0.70,
	ambient_sky = 0.78,
	glow_enabled = true,
	glow_intensity = 0.42,
	glow_bloom = 0.12,
	glow_threshold = 1.08,
	fog_density = 0.0032,
	vol_fog_enabled = false,
	vol_fog_density = 0.011,
	vol_fog_anisotropy = 0.72,
	ssao_enabled = false,
	ssao_radius = 0.95,
	ssao_intensity = 1.35,
	ssil_enabled = false,
	ssil_radius = 4.2,
	ssil_intensity = 0.75,
	tonemap_mode = 3,   # AgX
	tonemap_exposure = 1.04,
	tonemap_white = 6.0,
}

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
		_set_status("F3 closes · F4 Look-Dev · Hold RMB to orbit")
	else:
		if game != null and game.has_method("_any_debug_open") and game._any_debug_open():
			return
		if game != null and game.has_method("_capture"):
			game._capture()

func _set_status(msg: String) -> void:
	if _status_lbl: _status_lbl.text = msg

func _make_sb(bg: Color, r: int = 8, border: Color = Color(0.86, 0.78, 0.58, 0.35), bw: int = 1, ph: int = 10, pv: int = 8) -> StyleBoxFlat:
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

	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_right = 1.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -368.0
	_panel.offset_top = 12.0
	_panel.offset_right = -12.0
	_panel.offset_bottom = -12.0
	_panel.add_theme_stylebox_override("panel", _make_sb(Color(0.045, 0.062, 0.054, 0.92), 12, Color(0.92, 0.82, 0.58, 0.42), 1, 12, 10))
	root.add_child(_panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 6)
	_panel.add_child(outer)

	# Header bar
	var hdr := HBoxContainer.new()
	hdr.add_theme_constant_override("separation", 6)
	outer.add_child(hdr)
	var title := Label.new()
	title.text = "Lighting & Environment (F3)"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color("#ffd890"))
	hdr.add_child(title)
	var close_b := _small_btn("✕", func() -> void: set_open(false))
	close_b.custom_minimum_size = Vector2(28, 26)
	hdr.add_child(close_b)

	# Master override checkbox + Capture / Reset row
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
		_set_status("Overrides ON" if on else "Live day/night cycle restored"))
	top_row.add_child(_enable_cb)
	top_row.add_child(_small_btn("Capture", func() -> void: capture_from_scene(true)))
	top_row.add_child(_small_btn("Reset", reset_to_cycle))

	# Scrollable slider groups
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	outer.add_child(sc)

	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 5)
	sc.add_child(list)

	_add_section(list, "SUN & SHADOWS")
	_add_slider(list, "sun_pitch", "Sun Pitch (°)", -10.0, 88.0, 0.5, "%.1f°")
	_add_slider(list, "sun_yaw", "Sun Yaw (°)", -180.0, 180.0, 1.0, "%.0f°")
	_add_slider(list, "sun_energy", "Light Energy", 0.0, 4.0, 0.02, "%.2f")
	_add_slider(list, "shadow_blur", "Shadow Blur", 0.0, 6.0, 0.05, "%.2f")

	_add_section(list, "AMBIENT LIGHT")
	_add_slider(list, "ambient_energy", "Ambient Energy", 0.0, 3.0, 0.02, "%.2f")
	_add_slider(list, "ambient_sky", "Sky Contribution", 0.0, 1.0, 0.02, "%.2f")

	_add_section(list, "GLOW / BLOOM")
	_add_toggle(list, "glow_enabled", "Glow Enabled")
	_add_slider(list, "glow_intensity", "Glow Intensity", 0.0, 3.0, 0.02, "%.2f")
	_add_slider(list, "glow_bloom", "Bloom", 0.0, 1.0, 0.01, "%.2f")
	_add_slider(list, "glow_threshold", "HDR Threshold", 0.0, 3.0, 0.05, "%.2f")

	_add_section(list, "FOG & VOLUMETRIC FOG")
	_add_slider(list, "fog_density", "Distance Fog", 0.0, 0.04, 0.0002, "%.4f")
	_add_toggle(list, "vol_fog_enabled", "Volumetric Fog Enabled")
	_add_slider(list, "vol_fog_density", "Vol. Fog Density", 0.0, 0.12, 0.001, "%.3f")
	_add_slider(list, "vol_fog_anisotropy", "Vol. Fog Anisotropy", -0.9, 0.9, 0.02, "%.2f")

	_add_section(list, "SSAO & SSIL")
	_add_toggle(list, "ssao_enabled", "SSAO Enabled")
	_add_slider(list, "ssao_radius", "SSAO Radius", 0.1, 5.0, 0.05, "%.2f")
	_add_slider(list, "ssao_intensity", "SSAO Intensity", 0.0, 4.0, 0.05, "%.2f")
	_add_toggle(list, "ssil_enabled", "SSIL Enabled")
	_add_slider(list, "ssil_radius", "SSIL Radius", 0.5, 12.0, 0.1, "%.1f")
	_add_slider(list, "ssil_intensity", "SSIL Intensity", 0.0, 3.0, 0.05, "%.2f")

	_add_section(list, "TONEMAPPER & EXPOSURE")
	_add_option(list, "tonemap_mode", "Tonemapper", TONEMAP_NAMES)
	_add_slider(list, "tonemap_exposure", "Exposure", 0.2, 3.0, 0.02, "%.2f")
	_add_slider(list, "tonemap_white", "White Point", 1.0, 16.0, 0.2, "%.1f")

	# Preset filename + Copy / Save / Load footer
	var div := ColorRect.new()
	div.color = Color(0.92, 0.82, 0.58, 0.28)
	div.custom_minimum_size = Vector2(0, 1)
	outer.add_child(div)

	var p_row := HBoxContainer.new()
	p_row.add_theme_constant_override("separation", 6)
	outer.add_child(p_row)
	var p_lbl := Label.new()
	p_lbl.text = "Preset:"
	p_lbl.add_theme_font_size_override("font_size", 12)
	p_lbl.add_theme_color_override("font_color", Color("#c9bfa4"))
	p_row.add_child(p_lbl)
	_preset_in = LineEdit.new()
	_preset_in.text = "lighting_preset"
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
	_status_lbl.text = "F3 closes"
	_status_lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_lbl.add_theme_font_size_override("font_size", 11)
	_status_lbl.add_theme_color_override("font_color", Color("#9fc27a"))
	outer.add_child(_status_lbl)

func _small_btn(txt: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.add_theme_font_size_override("font_size", 12)
	b.custom_minimum_size = Vector2(0, 26)
	b.add_theme_stylebox_override("normal", _make_sb(Color(0.14, 0.19, 0.16, 0.90), 6, Color(0.86, 0.78, 0.58, 0.35), 1, 8, 3))
	b.add_theme_stylebox_override("hover", _make_sb(Color(0.22, 0.28, 0.23, 0.95), 6, Color(1.0, 0.85, 0.56, 0.75), 1, 8, 3))
	b.add_theme_stylebox_override("pressed", _make_sb(Color(0.32, 0.25, 0.15, 0.95), 6, Color("#ffd890"), 1, 8, 3))
	b.pressed.connect(cb)
	return b

func _add_section(parent: VBoxContainer, txt: String) -> void:
	var l := Label.new()
	l.text = txt
	l.add_theme_font_size_override("font_size", 11)
	l.add_theme_color_override("font_color", Color("#ffd890"))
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

func _add_option(parent: VBoxContainer, key: String, label_txt: String, names: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	parent.add_child(row)
	var l := Label.new()
	l.text = label_txt
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	l.add_theme_font_size_override("font_size", 12)
	l.add_theme_color_override("font_color", Color("#f3ead2"))
	row.add_child(l)
	var ob := OptionButton.new()
	ob.add_theme_font_size_override("font_size", 12)
	for n: String in names: ob.add_item(n)
	ob.item_selected.connect(func(idx: int) -> void:
		if _syncing: return
		cfg[key] = idx
		cfg.enabled = true
		_sync_enable()
		_push_to_view())
	row.add_child(ob)
	_controls[key] = ob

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
	l.add_theme_color_override("font_color", Color("#e5dcc6"))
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
		elif c is OptionButton:
			(c as OptionButton).selected = clampi(int(cfg.get(key, 3)), 0, (c as OptionButton).item_count - 1)
	_syncing = false

func _push_to_view() -> void:
	if view == null: return
	view.debug_light = cfg.duplicate(true)

func capture_from_scene(enable_now: bool = true) -> void:
	if view == null or view.env == null or view.sun == null: return
	var e := view.env
	var s := view.sun
	# Extract sun direction from DirectionalLight3D (-Z forward -> light comes from +Z)
	var to_sun := s.global_transform.basis.z.normalized()
	cfg.sun_pitch = clampf(rad_to_deg(asin(clampf(to_sun.y, -1.0, 1.0))), -10.0, 88.0)
	cfg.sun_yaw = rad_to_deg(atan2(to_sun.z, to_sun.x))
	cfg.sun_energy = s.light_energy
	cfg.shadow_blur = s.shadow_blur
	cfg.ambient_energy = e.ambient_light_energy
	cfg.ambient_sky = e.ambient_light_sky_contribution
	cfg.glow_enabled = e.glow_enabled
	cfg.glow_intensity = e.glow_intensity
	cfg.glow_bloom = e.glow_bloom
	cfg.glow_threshold = e.glow_hdr_threshold
	cfg.fog_density = e.fog_density
	cfg.vol_fog_enabled = e.volumetric_fog_enabled
	cfg.vol_fog_density = e.volumetric_fog_density
	cfg.vol_fog_anisotropy = e.volumetric_fog_anisotropy
	cfg.ssao_enabled = e.ssao_enabled
	cfg.ssao_radius = e.ssao_radius
	cfg.ssao_intensity = e.ssao_intensity
	cfg.ssil_enabled = e.ssil_enabled
	cfg.ssil_radius = e.ssil_radius
	cfg.ssil_intensity = e.ssil_intensity
	var tm_i := TONEMAP_MODES.find(e.tonemap_mode)
	cfg.tonemap_mode = tm_i if tm_i >= 0 else 3
	cfg.tonemap_exposure = e.tonemap_exposure
	cfg.tonemap_white = e.tonemap_white
	if enable_now: cfg.enabled = true
	_sync_controls()
	_push_to_view()
	if enable_now: _set_status("Captured current live lighting")

func reset_to_cycle() -> void:
	cfg.enabled = false
	_push_to_view()
	if view != null:
		if view.env != null:
			view.env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
			view.env.ambient_light_sky_contribution = 0.78
			view.env.tonemap_mode = Environment.TONE_MAPPER_AGX
			view.env.glow_intensity = 0.42
			view.env.glow_bloom = 0.12
			view.env.glow_hdr_threshold = 1.08
			view.env.ssao_radius = 0.95
			view.env.ssao_intensity = 1.35
			view.env.ssil_radius = 4.2
			view.env.ssil_intensity = 0.75
		if view.sun != null:
			view.sun.shadow_blur = 1.25
		view.set_quality(view.quality)
	_sync_enable()
	_set_status("Reset to dynamic day/night cycle")

# ---------------- Export / Save / Load JSON ----------------
func to_dict() -> Dictionary:
	return {
		sun_pitch_deg = snappedf(float(cfg.sun_pitch), 0.1),
		sun_yaw_deg = snappedf(float(cfg.sun_yaw), 0.1),
		sun_energy = snappedf(float(cfg.sun_energy), 0.01),
		shadow_blur = snappedf(float(cfg.shadow_blur), 0.01),
		ambient_light_energy = snappedf(float(cfg.ambient_energy), 0.01),
		ambient_light_sky_contribution = snappedf(float(cfg.ambient_sky), 0.01),
		glow_enabled = bool(cfg.glow_enabled),
		glow_intensity = snappedf(float(cfg.glow_intensity), 0.01),
		glow_bloom = snappedf(float(cfg.glow_bloom), 0.01),
		glow_hdr_threshold = snappedf(float(cfg.glow_threshold), 0.01),
		fog_density = snappedf(float(cfg.fog_density), 0.0001),
		volumetric_fog_enabled = bool(cfg.vol_fog_enabled),
		volumetric_fog_density = snappedf(float(cfg.vol_fog_density), 0.001),
		volumetric_fog_anisotropy = snappedf(float(cfg.vol_fog_anisotropy), 0.01),
		ssao_enabled = bool(cfg.ssao_enabled),
		ssao_radius = snappedf(float(cfg.ssao_radius), 0.01),
		ssao_intensity = snappedf(float(cfg.ssao_intensity), 0.01),
		ssil_enabled = bool(cfg.ssil_enabled),
		ssil_radius = snappedf(float(cfg.ssil_radius), 0.1),
		ssil_intensity = snappedf(float(cfg.ssil_intensity), 0.01),
		tonemap_mode = TONEMAP_NAMES[clampi(int(cfg.tonemap_mode), 0, TONEMAP_NAMES.size() - 1)],
		tonemap_exposure = snappedf(float(cfg.tonemap_exposure), 0.01),
		tonemap_white = snappedf(float(cfg.tonemap_white), 0.1),
	}

func from_dict(d: Dictionary) -> void:
	if d.is_empty(): return
	if d.has("sun_pitch_deg"): cfg.sun_pitch = float(d.sun_pitch_deg)
	if d.has("sun_yaw_deg"): cfg.sun_yaw = float(d.sun_yaw_deg)
	if d.has("sun_energy"): cfg.sun_energy = float(d.sun_energy)
	if d.has("shadow_blur"): cfg.shadow_blur = float(d.shadow_blur)
	if d.has("ambient_light_energy"): cfg.ambient_energy = float(d.ambient_light_energy)
	if d.has("ambient_light_sky_contribution"): cfg.ambient_sky = float(d.ambient_light_sky_contribution)
	if d.has("glow_enabled"): cfg.glow_enabled = bool(d.glow_enabled)
	if d.has("glow_intensity"): cfg.glow_intensity = float(d.glow_intensity)
	if d.has("glow_bloom"): cfg.glow_bloom = float(d.glow_bloom)
	if d.has("glow_hdr_threshold"): cfg.glow_threshold = float(d.glow_hdr_threshold)
	if d.has("fog_density"): cfg.fog_density = float(d.fog_density)
	if d.has("volumetric_fog_enabled"): cfg.vol_fog_enabled = bool(d.volumetric_fog_enabled)
	if d.has("volumetric_fog_density"): cfg.vol_fog_density = float(d.volumetric_fog_density)
	if d.has("volumetric_fog_anisotropy"): cfg.vol_fog_anisotropy = float(d.volumetric_fog_anisotropy)
	if d.has("ssao_enabled"): cfg.ssao_enabled = bool(d.ssao_enabled)
	if d.has("ssao_radius"): cfg.ssao_radius = float(d.ssao_radius)
	if d.has("ssao_intensity"): cfg.ssao_intensity = float(d.ssao_intensity)
	if d.has("ssil_enabled"): cfg.ssil_enabled = bool(d.ssil_enabled)
	if d.has("ssil_radius"): cfg.ssil_radius = float(d.ssil_radius)
	if d.has("ssil_intensity"): cfg.ssil_intensity = float(d.ssil_intensity)
	if d.has("tonemap_mode"):
		var tm := String(d.tonemap_mode)
		var idx := TONEMAP_NAMES.find(tm)
		if idx >= 0: cfg.tonemap_mode = idx
	if d.has("tonemap_exposure"): cfg.tonemap_exposure = float(d.tonemap_exposure)
	if d.has("tonemap_white"): cfg.tonemap_white = float(d.tonemap_white)
	cfg.enabled = true
	_sync_controls()
	_push_to_view()

func to_json() -> String:
	return JSON.stringify(to_dict(), "\t")

func copy_values() -> String:
	var txt := to_json()
	DisplayServer.clipboard_set(txt)
	_set_status("Copied JSON values to clipboard!")
	return txt

static func _clean_name(raw: String) -> String:
	var s := raw.strip_edges().replace(".json", "")
	if s == "": s = "lighting_preset"
	var out := ""
	for i in s.length():
		var ch := s[i]
		if (ch >= "a" and ch <= "z") or (ch >= "A" and ch <= "Z") or (ch >= "0" and ch <= "9") or ch == "_" or ch == "-":
			out += ch
		elif ch == " ":
			out += "_"
	return out if out != "" else "lighting_preset"

func _preset_paths(preset_name: String) -> Array[String]:
	var fname := _clean_name(preset_name) + ".json"
	var paths: Array[String] = []
	# 1. Right beside the exported .exe (easy to find on Desktop / build folder!)
	if not OS.has_feature("editor"):
		var exe_dir := OS.get_executable_path().get_base_dir()
		if exe_dir != "":
			paths.append(exe_dir.path_join("lighting_presets").path_join(fname))
	else:
		paths.append("res://lighting_presets/" + fname)
	# 2. Godot user:// folder (always writable fallback)
	paths.append("user://lighting_presets/" + fname)
	return paths

func save_preset(preset_name: String = "lighting_preset") -> String:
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
		_set_status("Could not write preset file (copied to clipboard instead)")
		DisplayServer.clipboard_set(txt)
	return saved_to

func load_preset(preset_name: String = "lighting_preset") -> bool:
	for path in _preset_paths(preset_name):
		if not FileAccess.file_exists(path): continue
		var raw := FileAccess.get_file_as_string(path)
		var parsed: Variant = JSON.parse_string(raw)
		if parsed is Dictionary:
			from_dict(parsed as Dictionary)
			_set_status("Loaded: " + path.get_file())
			return true
	_set_status("Preset not found: " + _clean_name(preset_name) + ".json")
	return false
