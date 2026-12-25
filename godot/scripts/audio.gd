class_name Sfx
extends Node
## Synthesised Late Cretaceous Hell Creek soundscape: footsteps, rustling, combat, dinosaur vocals,
## tactile UI, living atmospheric beds (wind, rain, babbling river, distant valley calls, thunder)
## and primal tension heartbeat. Nothing is loaded from disk.
## Each sound is rendered ahead on a side thread, or on first play if wanted sooner (3 takes, anti-repeat + pitch/gain micro-variation).
## Spatial placement: pan -1 (left) to 1 (right), vol 0 to 1, behind applies air-absorption muffling.

const RATE := 22050
const TAKES := 3
const PANS := [-1.0, -0.5, 0.0, 0.5, 1.0]

var muted := false
var _master_vol := 1.0
var _sfx_vol := 1.0
var _ambience_vol := 1.0

var _cache: Dictionary = {}       # kind -> Array[AudioStreamWAV]
var _last_take: Dictionary = {}   # kind -> int
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _amb_pool: Array[AudioStreamPlayer] = []
var _amb_next := 0
var _ui_pool: Array[AudioStreamPlayer] = []
var _ui_next := 0

var _wind: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _river: AudioStreamPlayer

var _bug_t := 1.2
var _valley_t := 7.0
var _thunder_t := 5.0
var _heart_t := 0.25
var _river_level := 0.0
var _last_wet := false

func _ready() -> void:
	_setup_buses()
	for i in 32:
		var p := AudioStreamPlayer.new()
		p.bus = &"SFX"
		add_child(p)
		_pool.append(p)
	for i in 8:
		var ap := AudioStreamPlayer.new()
		ap.bus = &"Ambience"
		add_child(ap)
		_amb_pool.append(ap)
	for i in 4:
		var up := AudioStreamPlayer.new()
		up.bus = &"UI"
		add_child(up)
		_ui_pool.append(up)
	_wind = _loop(_wind_loop(), -20.0, &"Ambience")
	_rain = _loop(_rain_loop(), -80.0, &"Ambience")
	_river = _loop(_river_loop(), -80.0, &"Ambience")
	_apply_master()
	_set_bus_vol("SFX", _sfx_vol)
	_set_bus_vol("Ambience", _ambience_vol)
	_maker = Thread.new()
	_maker.start(_make_all.bind(get_script().new()), Thread.PRIORITY_LOW)

# ---------------- every sound, made ahead ----------------
## Working out a sound takes up to most of a second, so it is done on the side while the title is up, those the opening
## needs first. One that is wanted before its turn is made on the spot.
const KINDS: Array[String] = ["snap", "heart", "click", "rustle", "chirp", "stepTitan", "mother", "sniff", "croon", "stepMe", "ui_move", "ui_click",
	"stepSmall", "stepMid", "stepBig", "bite", "hit", "hurt", "whoosh", "crunch", "tail", "claw", "dodge", "roar", "boom", "growl", "hiss", "snort",
	"honk", "cry", "squeak", "pant", "stamp", "splash", "grow", "goal", "frogs", "crickets", "insects", "thunder"]
var _maker: Thread
var _stop := false

func _make_all(bench: Node) -> void:   # a copy of this node does the work, so nothing here is shared with it
	for kind in KINDS:
		var takes: Array[AudioStreamWAV] = []
		for i in TAKES:
			if _stop: break
			takes.append(bench._render(kind))
		if _stop: break
		_keep.call_deferred(kind, takes)
	bench.free()

func _keep(kind: String, takes: Array[AudioStreamWAV]) -> void:
	if not _cache.has(kind): _cache[kind] = takes

func _exit_tree() -> void:
	_stop = true
	if _maker and _maker.is_started(): _maker.wait_to_finish()

func _setup_buses() -> void:
	# Master mastering limiter so intense multi-dinosaur herd battles never clip or distort
	var has_limiter := false
	for ei in AudioServer.get_bus_effect_count(0):
		if AudioServer.get_bus_effect(0, ei) is AudioEffectLimiter:
			has_limiter = true
			break
	if not has_limiter:
		var lim := AudioEffectLimiter.new()
		lim.ceiling_db = -1.0
		lim.threshold_db = -3.0
		lim.soft_clip_db = 2.0
		AudioServer.add_bus_effect(0, lim)

	# Core category buses sending to Master
	_ensure_bus("SFX", "Master")
	_ensure_bus("Ambience", "Master")
	_ensure_bus("UI", "Master")

	# Spatial SFX pan/behind sub-buses -> SFX
	for behind: bool in [false, true]:
		for pan: float in PANS:
			var bname := _bus(pan, behind)
			var idx := _ensure_bus(bname, "SFX")
			if AudioServer.get_bus_effect_count(idx) == 0:
				var pe := AudioEffectPanner.new()
				pe.pan = pan
				AudioServer.add_bus_effect(idx, pe)
				if behind:
					var lp := AudioEffectLowPassFilter.new()
					lp.cutoff_hz = 1200.0
					AudioServer.add_bus_effect(idx, lp)

	# Spatial Ambience pan/distant-muffle sub-buses -> Ambience
	for behind: bool in [false, true]:
		for pan: float in PANS:
			var aname := _amb_bus(pan, behind)
			var aidx := _ensure_bus(aname, "Ambience")
			if AudioServer.get_bus_effect_count(aidx) == 0:
				var ape := AudioEffectPanner.new()
				ape.pan = pan
				AudioServer.add_bus_effect(aidx, ape)
				if behind:
					var alp := AudioEffectLowPassFilter.new()
					alp.cutoff_hz = 920.0
					AudioServer.add_bus_effect(aidx, alp)

func _ensure_bus(bus_name: String, send_to: String) -> int:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1:
		idx = AudioServer.bus_count
		AudioServer.add_bus(idx)
		AudioServer.set_bus_name(idx, bus_name)
	AudioServer.set_bus_send(idx, send_to)
	return idx

func _bus(pan: float, behind: bool) -> String:
	return "pan%d%s" % [roundi(pan * 2.0), "m" if behind else ""]

func _amb_bus(pan: float, behind: bool) -> String:
	return "amb%d%s" % [roundi(pan * 2.0), "m" if behind else ""]

func _nearest_pan(pan: float) -> float:
	var c := clampf(pan, -1.0, 1.0)
	var best := 2
	for i in PANS.size():
		if absf(PANS[i] - c) < absf(PANS[best] - c):
			best = i
	return PANS[best]

# ---------------- volume & mute controls ----------------
func _apply_master() -> void:
	var off := muted or _master_vol <= 0.001
	AudioServer.set_bus_mute(0, off)
	if _master_vol > 0.001:
		AudioServer.set_bus_volume_db(0, linear_to_db(_master_vol * _master_vol))

func _set_bus_vol(bus_name: String, v: float) -> void:
	var idx := AudioServer.get_bus_index(bus_name)
	if idx == -1: return
	var g := clampf(v, 0.0, 1.0)
	AudioServer.set_bus_mute(idx, g <= 0.001)
	if g > 0.001:
		AudioServer.set_bus_volume_db(idx, linear_to_db(g * g))

func set_muted(m: bool) -> void:
	muted = m
	_apply_master()

func set_master_vol(v: float) -> void:
	_master_vol = clampf(v, 0.0, 1.0)
	_apply_master()

func set_sfx_vol(v: float) -> void:
	_sfx_vol = clampf(v, 0.0, 1.0)
	_set_bus_vol("SFX", _sfx_vol)

func set_ambience_vol(v: float) -> void:
	_ambience_vol = clampf(v, 0.0, 1.0)
	_set_bus_vol("Ambience", _ambience_vol)

# ---------------- playback & voice pooling ----------------
func _loop(s: AudioStreamWAV, db: float, bus_name: StringName = &"Ambience") -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.bus = bus_name
	p.volume_db = db
	add_child(p)
	p.play()
	return p

func _get_take(kind: String) -> AudioStreamWAV:
	if not _cache.has(kind):
		var takes: Array[AudioStreamWAV] = []
		for i in TAKES:
			var s := _render(kind)
			if s == null: return null
			takes.append(s)
		_cache[kind] = takes
	var cached: Array[AudioStreamWAV] = _cache[kind]
	var prev: int = _last_take.get(kind, -1)
	var idx := randi() % cached.size()
	if cached.size() > 1 and idx == prev:
		idx = (idx + 1 + (randi() % (cached.size() - 1))) % cached.size()
	_last_take[kind] = idx
	return cached[idx]

func _acquire(pool: Array[AudioStreamPlayer], cursor: int) -> Array:
	var n := pool.size()
	for step in n:
		var idx := (cursor + step) % n
		if not pool[idx].playing:
			return [pool[idx], (idx + 1) % n]
	return [pool[cursor], (cursor + 1) % n]

func play(kind: String, pan: float = 0.0, vol: float = 1.0, behind: bool = false) -> void:
	if muted or _pool.is_empty() or vol < 0.01: return
	var s := _get_take(kind)
	if s == null: return
	var got := _acquire(_pool, _next)
	var p: AudioStreamPlayer = got[0]
	_next = int(got[1])
	p.stream = s
	p.bus = _bus(_nearest_pan(pan), behind)
	if kind == "grow" or kind == "goal":
		p.pitch_scale = randf_range(0.985, 1.015)
	elif kind == "heart":
		p.pitch_scale = randf_range(0.96, 1.04)
	else:
		p.pitch_scale = randf_range(0.94, 1.06)
	var micro_db := randf_range(-0.8, 0.8)
	p.volume_db = linear_to_db(clampf(vol, 0.001, 1.0) * 0.8) + micro_db
	p.play()

func play_ui(kind: String, vol: float = 0.85) -> void:
	if muted or _ui_pool.is_empty() or vol < 0.01: return
	var s := _get_take(kind)
	if s == null: return
	var got := _acquire(_ui_pool, _ui_next)
	var p: AudioStreamPlayer = got[0]
	_ui_next = int(got[1])
	p.stream = s
	p.bus = &"UI"
	p.pitch_scale = randf_range(0.97, 1.03)
	p.volume_db = linear_to_db(clampf(vol, 0.001, 1.0) * 0.72) + randf_range(-0.4, 0.4)
	p.play()

func _play_amb(kind: String, pan: float, vol: float, behind: bool = false, pitch_lo: float = 0.94, pitch_hi: float = 1.06) -> void:
	if muted or _amb_pool.is_empty() or vol < 0.01: return
	var s := _get_take(kind)
	if s == null: return
	var got := _acquire(_amb_pool, _amb_next)
	var p: AudioStreamPlayer = got[0]
	_amb_next = int(got[1])
	p.stream = s
	p.bus = _amb_bus(_nearest_pan(pan), behind)
	p.pitch_scale = randf_range(pitch_lo, pitch_hi)
	p.volume_db = linear_to_db(clampf(vol, 0.001, 1.0) * 0.82) + randf_range(-0.8, 0.8)
	p.play()

# ---------------- living Hell Creek ambience & primal tension ----------------
## A breathing atmospheric bed: wind, rain, babbling river, insects/frogs, distant valley calls & storm thunder.
func ambience(night: bool, storm: bool, wet: bool, wind: float, dt: float) -> void:
	if _wind == null: return
	var d := clampf(dt, 0.0, 0.5)
	_last_wet = wet

	# Wind bed: gentle valley breeze rising into a heavy storm gale
	var wv := (0.036 + clampf(wind, 0.0, 1.5) * 0.032) * (2.35 if storm else 1.0)
	_wind.volume_db = lerpf(_wind.volume_db, linear_to_db(maxf(0.0001, wv * 4.0)), minf(1.0, d * 2.0))

	# Rain bed: lush storm canopy patter
	var rain_target := linear_to_db(0.095 * 4.0) if storm else -80.0
	_rain.volume_db = lerpf(_rain.volume_db, rain_target, minf(1.0, d * 1.25))

	# Babbling river bed: responds to both wet flag and continuous river proximity
	_update_river(d)

	if muted: return

	# Local insects / crickets / frogs panned naturally on Ambience
	_bug_t -= d
	if _bug_t <= 0.0:
		_bug_t = 1.5 + randf() * 3.0
		var bug_kind := "frogs" if (night and wet) else ("crickets" if night else "insects")
		var bug_vol := 0.55 if storm else 0.95
		_play_amb(bug_kind, (randf() - 0.5) * 1.7, bug_vol, false)

	# Distant valley atmosphere every 9-18s: muffled far hadrosaur honks, tyrannosaur booms, or far chirps
	_valley_t -= d
	if _valley_t <= 0.0:
		_valley_t = 9.0 + randf() * 9.0
		var side := -1.0 if randf() < 0.5 else 1.0
		var pan := side * randf_range(0.55, 1.0)
		var roll := randf()
		if night:
			if roll < 0.42:
				_play_amb("boom", pan, randf_range(0.14, 0.24), true, 0.84, 0.96)
			elif roll < 0.72:
				_play_amb("honk", pan, randf_range(0.12, 0.20), true, 0.86, 0.97)
			else:
				_play_amb("croon", pan, randf_range(0.11, 0.19), true, 0.88, 0.98)
		else:
			if roll < 0.45:
				_play_amb("honk", pan, randf_range(0.14, 0.24), true, 0.86, 0.98)
			elif roll < 0.78:
				_play_amb("chirp", pan, randf_range(0.11, 0.19), true, 0.88, 1.02)
			else:
				_play_amb("boom", pan, randf_range(0.14, 0.23), true, 0.84, 0.96)

	# Distant rolling storm thunder every 12-24s during storms
	if storm:
		_thunder_t -= d
		if _thunder_t <= 0.0:
			_thunder_t = 12.0 + randf() * 12.0
			_play_amb("thunder", randf_range(-0.85, 0.85), randf_range(0.45, 0.75), true, 0.88, 1.05)
	else:
		_thunder_t = minf(_thunder_t, 3.5 + randf() * 3.0)

## Continuous river proximity & primal heartbeat tension (low HP or stalked/high danger).
func set_tension(danger: float, low_hp: bool, river: float, dt: float) -> void:
	var d := clampf(dt, 0.0, 0.5)
	_river_level = clampf(river, 0.0, 1.0)
	_update_river(d)

	if muted: return
	var dg := clampf(danger, 0.0, 1.0)
	var tense := low_hp or dg > 0.55
	if tense:
		var u := clampf((dg - 0.55) / 0.45, 0.0, 1.0)
		if low_hp:
			u = maxf(u, 0.55 + dg * 0.45)
		var period := lerpf(1.05, 0.52, u)
		_heart_t -= d
		if _heart_t <= 0.0:
			_heart_t = period
			var hvol := lerpf(0.16, 0.36, u)
			play("heart", 0.0, hvol, false)
	else:
		_heart_t = minf(_heart_t, 0.25)

func _update_river(dt: float) -> void:
	if _river == null: return
	var rv := maxf(_river_level, 0.35 if _last_wet else 0.0)
	var target := linear_to_db(maxf(0.0001, rv * 0.36)) if rv > 0.01 else -80.0
	_river.volume_db = lerpf(_river.volume_db, target, minf(1.0, dt * 2.2))

# ---------------- DSP synthesis engine ----------------
var _buf := PackedFloat32Array()

func _ensure(n: int) -> void:
	if _buf.size() < n: _buf.resize(n)

## RBJ biquad filter (one channel, supports click-free coefficient sweeps)
class Biquad:
	var b0: float; var b1: float; var b2: float; var a1: float; var a2: float
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0

	func _init(type: String, f: float, q: float) -> void:
		set_params(type, f, q)

	func set_params(type: String, f: float, q: float) -> void:
		var w0 := TAU * clampf(f, 10.0, RATE * 0.45) / RATE
		var al := sin(w0) / (2.0 * maxf(q, 0.05))
		var c := cos(w0)
		var B0: float; var B1: float; var B2: float
		match type:
			"lowpass":
				B0 = (1.0 - c) * 0.5; B1 = 1.0 - c; B2 = (1.0 - c) * 0.5
			"highpass":
				B0 = (1.0 + c) * 0.5; B1 = -(1.0 + c); B2 = (1.0 + c) * 0.5
			_:   # bandpass, constant peak gain
				B0 = al; B1 = 0.0; B2 = -al
		var A0 := 1.0 + al
		b0 = B0 / A0; b1 = B1 / A0; b2 = B2 / A0
		a1 = -2.0 * c / A0; a2 = (1.0 - al) / A0

	func step(x: float) -> float:
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		return y

static func _env(t: float, dur: float, attack: float, vol: float) -> float:
	if t < 0.0 or t > dur: return 0.0
	var att := maxf(0.001, attack)
	if t < att: return 0.0001 * pow(maxf(0.0002, vol) / 0.0001, t / att)
	return maxf(0.0002, vol) * pow(0.0001 / maxf(0.0002, vol), (t - att) / maxf(0.001, dur - att))

static func _env_smooth(t: float, dur: float, attack: float, hold: float, vol: float) -> float:
	if t < 0.0 or t > dur: return 0.0
	var att := clampf(attack, 0.002, dur * 0.6)
	if t < att:
		var k := t / att
		return vol * k * k * (3.0 - 2.0 * k)
	var rel_start := minf(dur - 0.002, att + maxf(0.0, hold))
	if t < rel_start:
		return vol
	var u := (t - rel_start) / maxf(0.002, dur - rel_start)
	var fade := 1.0 - u
	return vol * fade * fade * (0.35 + 0.65 * fade)

## Subtle warm soft-clipping saturation for organic vocal grit and punchy impacts
func _saturate(drive: float) -> void:
	if drive <= 1.0: return
	var inv := 1.0 / tanh(drive)
	for i in _buf.size():
		_buf[i] = tanh(_buf[i] * drive) * inv

func noise(at: float, dur: float, freq: float, q: float, vol: float, type: String = "bandpass") -> void:
	var f := Biquad.new(type, freq, q)
	var i0 := int(at * RATE)
	var n := int(maxf(0.002, dur) * RATE)
	_ensure(i0 + n + 1)
	var att := minf(0.02, dur * 0.2)
	for i in n:
		var tt := float(i) / RATE
		_buf[i0 + i] += f.step(randf() * 2.0 - 1.0) * _env(tt, dur, att, vol)

## Swept filtered noise with smooth envelope and optional organic breath/flutter modulation
func _noise_sweep(at: float, dur: float, f0: float, f1: float, q: float, vol: float,
		type: String = "bandpass", att: float = 0.02, hold_frac: float = 0.15,
		flutter_hz: float = 0.0, flutter_depth: float = 0.0) -> void:
	var safe_dur := maxf(0.004, dur)
	var i0 := int(at * RATE)
	var n := int(safe_dur * RATE)
	_ensure(i0 + n + 1)
	var flt := Biquad.new(type, f0, q)
	var sweep := absf(f1 - f0) > 1.0
	var hold := safe_dur * clampf(hold_frac, 0.0, 0.85)
	var inv_n := 1.0 / float(maxi(1, n))
	for i in n:
		if sweep and (i & 31) == 0:
			var u := float(i) * inv_n
			flt.set_params(type, lerpf(f0, f1, u), q)
		var tt := float(i) / RATE
		var e := _env_smooth(tt, safe_dur, att, hold, vol)
		if flutter_hz > 0.0:
			e *= 1.0 - flutter_depth * 0.5 * (1.0 - sin(tt * TAU * flutter_hz))
		_buf[i0 + i] += flt.step(randf() * 2.0 - 1.0) * e

func tone(at: float, f0: float, f1: float, dur: float, vol: float, type: String = "sine", lp: float = 0.0) -> void:
	var safe_dur := maxf(0.003, dur)
	var i0 := int(at * RATE)
	var n := int(safe_dur * RATE)
	_ensure(i0 + n + 1)
	var flt: Biquad = Biquad.new("lowpass", lp, 0.707) if lp > 0.0 else null
	var ph := 0.0
	var att := minf(0.03, safe_dur * 0.2)
	var k := log(maxf(1.0, f1) / maxf(1.0, f0)) / safe_dur
	for i in n:
		var tt := float(i) / RATE
		ph += f0 * exp(k * tt) / RATE
		var x := fposmod(ph, 1.0)
		var s: float
		match type:
			"square": s = 1.0 if x < 0.5 else -1.0
			"sawtooth": s = 2.0 * x - 1.0
			"triangle": s = 4.0 * absf(x - 0.5) - 1.0
			_: s = sin(ph * TAU)
		if flt: s = flt.step(s)
		_buf[i0 + i] += s * _env(tt, safe_dur, att, vol)

## Organic vocal-cord oscillator: curved pitch glides, vibrato/growl-flutter, FM rasp & throat formants
func _vocal(at: float, f0: float, f1: float, dur: float, vol: float,
		wave: String = "glottal", lp: float = 0.0,
		vib_hz: float = 0.0, vib_depth: float = 0.0,
		fm_hz: float = 0.0, fm_idx: float = 0.0,
		att: float = 0.04, hold_frac: float = 0.25,
		curve: float = 1.0, bp_hz: float = 0.0, bp_q: float = 2.2) -> void:
	var safe_dur := maxf(0.005, dur)
	var i0 := int(at * RATE)
	var n := int(safe_dur * RATE)
	_ensure(i0 + n + 1)
	var lp_flt: Biquad = Biquad.new("lowpass", lp, 0.75) if lp > 0.0 else null
	var bp_flt: Biquad = Biquad.new("bandpass", bp_hz, bp_q) if bp_hz > 0.0 else null
	var ph := 0.0
	var hold := safe_dur * clampf(hold_frac, 0.0, 0.85)
	var k := log(maxf(1.0, f1) / maxf(1.0, f0))
	var inv_dur := 1.0 / safe_dur
	for i in n:
		var tt := float(i) / RATE
		var u := tt * inv_dur
		if curve != 1.0:
			u = pow(u, curve)
		var freq := f0 * exp(k * u)
		if vib_hz > 0.0:
			freq *= 1.0 + sin(tt * TAU * vib_hz) * vib_depth
		ph += freq / RATE
		var p := ph
		if fm_idx > 0.0:
			p += sin(tt * TAU * fm_hz) * fm_idx
		var s: float
		match wave:
			"glottal":
				var a := p * TAU
				s = sin(a) * 0.62 + sin(a * 2.0) * 0.26 + sin(a * 3.0) * 0.12
			"sawtooth":
				s = 2.0 * fposmod(p, 1.0) - 1.0
			"triangle":
				s = 4.0 * absf(fposmod(p, 1.0) - 0.5) - 1.0
			"square":
				s = 1.0 if fposmod(p, 1.0) < 0.5 else -1.0
			_:
				s = sin(p * TAU)
		if bp_flt:
			s = bp_flt.step(s) * 1.35 + s * 0.18
		if lp_flt:
			s = lp_flt.step(s)
		_buf[i0 + i] += s * _env_smooth(tt, safe_dur, att, hold, vol)

## Dedicated single-pass rolling distant storm thunder (2.7-3.4s)
func _synth_thunder() -> void:
	var dur := randf_range(2.7, 3.4)
	var n := int(dur * RATE)
	_ensure(n + 1)
	var sub_flt := Biquad.new("lowpass", 115.0, 0.85)
	var mid_flt := Biquad.new("bandpass", 260.0, 1.1)
	# 3-4 rolling cloud-echo rumble peaks across the storm horizon
	var p1 := randf_range(0.12, 0.26)
	var p2 := randf_range(0.55, 0.95)
	var p3 := randf_range(1.25, 1.85)
	var p4 := randf_range(2.05, dur - 0.55)
	var ph := 0.0
	var f_sub := randf_range(44.0, 56.0)
	var inv_dur := 1.0 / dur
	for i in n:
		var tt := float(i) / RATE
		var u := tt * inv_dur
		if (i & 63) == 0:
			sub_flt.set_params("lowpass", lerpf(135.0, 58.0, u), 0.85)
			mid_flt.set_params("bandpass", lerpf(340.0, 120.0, u), 1.1)
		# Multi-peak rolling envelope
		var e1 := exp(-pow((tt - p1) / 0.22, 2.0)) * 0.85
		var e2 := exp(-pow((tt - p2) / 0.42, 2.0)) * 0.95
		var e3 := exp(-pow((tt - p3) / 0.52, 2.0)) * 0.68
		var e4 := exp(-pow((tt - p4) / 0.55, 2.0)) * 0.42
		var env := (e1 + e2 + e3 + e4) * minf(1.0, tt / 0.08) * clampf((dur - tt) / 0.65, 0.0, 1.0)
		var wn := randf() * 2.0 - 1.0
		var rumble := sub_flt.step(wn) * 1.45
		var crack := mid_flt.step(wn) * 0.55 * (e1 * 1.1 + e2 * 0.45)
		ph += lerpf(f_sub, 26.0, u) / RATE
		var pressure := sin(ph * TAU) * 0.22 * (e1 + e2 * 0.8 + e3 * 0.5)
		_buf[i] += (rumble * env + crack + pressure) * 0.65
	_saturate(1.25)

func _render(kind: String) -> AudioStreamWAV:
	_buf = PackedFloat32Array()
	match kind:
		# ---------------- footsteps & movement ----------------
		"stepBig":
			tone(0.0, 62.0 + randf() * 6.0, 24.0, 0.38, 0.58, "sine")
			_noise_sweep(0.0, 0.24, 210.0, 95.0, 0.9, 0.34, "lowpass", 0.008, 0.12)
			noise(0.01, 0.09, 850.0 + randf() * 300.0, 1.2, 0.11, "bandpass")
			_saturate(1.2)
		"stepTitan":   # felt more than heard: the ground giving, then a long roll
			tone(0.0, 54.0 + randf() * 5.0, 23.0, 0.75, 0.80, "sine")
			tone(0.03, 88.0, 31.0, 0.30, 0.34, "sine")
			_noise_sweep(0.0, 0.95, 150.0, 48.0, 0.8, 0.85, "lowpass", 0.012, 0.6)
			noise(0.01, 0.12, 620.0 + randf() * 200.0, 1.0, 0.10, "bandpass")
			_saturate(1.3)
		"stepMid":
			tone(0.0, 102.0 + randf() * 14.0, 44.0, 0.15, 0.30, "sine")
			noise(0.0, 0.11, 560.0 + randf() * 180.0, 1.0, 0.19, "bandpass")
			noise(0.012, 0.06, 1900.0 + randf() * 600.0, 1.6, 0.08, "bandpass")
		"stepSmall":
			noise(0.0, 0.055, 1750.0 + randf() * 850.0, 1.5, 0.20, "bandpass")
			tone(0.0, 185.0 + randf() * 40.0, 88.0, 0.04, 0.08, "triangle")
		"stepMe":
			tone(0.0, 92.0 + randf() * 16.0, 46.0, 0.085, 0.09, "sine")
			noise(0.0, 0.075, 760.0 + randf() * 340.0, 1.0, 0.075, "bandpass")
			noise(0.01, 0.05, 2200.0 + randf() * 700.0, 1.4, 0.032, "bandpass")
		"stamp":
			tone(0.0, 78.0 + randf() * 8.0, 26.0, 0.26, 0.50, "sine")
			_noise_sweep(0.0, 0.16, 360.0, 120.0, 0.9, 0.34, "lowpass", 0.006, 0.1)
			noise(0.008, 0.08, 1250.0 + randf() * 400.0, 1.3, 0.14, "bandpass")
			_saturate(1.25)
		"rustle":
			for i in 4:
				_noise_sweep(i * 0.045 + randf() * 0.04, 0.14 + randf() * 0.10,
					2100.0 + randf() * 1400.0, 3200.0 + randf() * 1200.0,
					0.9, 0.18, "bandpass", 0.02, 0.2)
			noise(0.02, 0.18, 720.0 + randf() * 240.0, 1.0, 0.08, "bandpass")
		"snap":
			noise(0.0, 0.026, 3100.0 + randf() * 600.0, 1.8, 0.52, "highpass")
			tone(0.0, 1220.0 + randf() * 200.0, 310.0, 0.034, 0.16, "triangle")
			noise(0.022, 0.022, 2400.0 + randf() * 700.0, 2.2, 0.24, "bandpass")
		"splash":
			_noise_sweep(0.0, 0.42, 720.0, 260.0, 0.65, 0.34, "bandpass", 0.015, 0.15)
			tone(0.02, 220.0 + randf() * 60.0, 520.0 + randf() * 120.0, 0.08, 0.10, "sine")
			_noise_sweep(0.04, 0.36, 1500.0, 2800.0, 0.65, 0.22, "bandpass", 0.02, 0.12)
			for i in 3:
				noise(0.08 + i * 0.075 + randf() * 0.04, 0.07, 2600.0 + randf() * 1600.0, 1.4, 0.10, "highpass")
		"whoosh":
			_noise_sweep(0.0, 0.28, 460.0, 980.0, 0.6, 0.28, "bandpass", 0.04, 0.12)
			_noise_sweep(0.11, 0.19, 920.0, 340.0, 0.7, 0.20, "bandpass", 0.02, 0.08)
		"dodge":
			tone(0.0, 115.0 + randf() * 20.0, 52.0, 0.08, 0.22, "sine")
			_noise_sweep(0.0, 0.10, 1300.0, 720.0, 1.1, 0.24, "bandpass", 0.008, 0.1)
			_noise_sweep(0.02, 0.21, 520.0, 1480.0, 0.7, 0.28, "bandpass", 0.03, 0.15)
			_noise_sweep(0.10, 0.14, 1400.0, 540.0, 0.8, 0.18, "bandpass", 0.015, 0.05)

		# ---------------- combat & impacts ----------------
		"bite":
			noise(0.0, 0.032, 3400.0 + randf() * 500.0, 1.4, 0.44, "highpass")
			tone(0.0, 165.0 + randf() * 20.0, 48.0, 0.14, 0.46, "sine")
			tone(0.0, 1450.0, 320.0, 0.032, 0.16, "triangle")
			_noise_sweep(0.025, 0.15, 1850.0, 880.0, 0.85, 0.42, "bandpass", 0.008, 0.12)
			noise(0.065, 0.08, 3900.0, 1.2, 0.22, "highpass")
			_saturate(1.45)
		"claw":
			# the headbutt: a grunt of breath, then a dull knock of bone
			_noise_sweep(0.0, 0.12, 420.0, 900.0, 0.8, 0.20, "bandpass", 0.02, 0.06)
			tone(0.06, 118.0 + randf() * 14.0, 40.0, 0.20, 0.56, "sine")
			tone(0.06, 310.0 + randf() * 40.0, 150.0, 0.05, 0.24, "triangle", 700.0)
			noise(0.06, 0.05, 640.0 + randf() * 120.0, 1.2, 0.34, "bandpass")
			_saturate(1.4)
		"tail":
			_noise_sweep(0.0, 0.26, 210.0, 620.0, 0.65, 0.36, "bandpass", 0.05, 0.18)
			_noise_sweep(0.14, 0.28, 560.0, 150.0, 0.7, 0.34, "lowpass", 0.02, 0.12)
			tone(0.08, 90.0 + randf() * 10.0, 26.0, 0.30, 0.56, "sine")
			tone(0.08, 170.0, 54.0, 0.18, 0.20, "triangle", 260.0)
			_saturate(1.35)
		"hit":
			tone(0.0, 128.0 + randf() * 14.0, 38.0, 0.20, 0.54, "sine")
			tone(0.0, 240.0, 75.0, 0.09, 0.20, "triangle", 400.0)
			noise(0.0, 0.10, 980.0 + randf() * 240.0, 0.9, 0.34, "bandpass")
			noise(0.0, 0.028, 2900.0, 1.4, 0.24, "highpass")
			_saturate(1.4)
		"crunch":
			tone(0.0, 132.0 + randf() * 16.0, 34.0, 0.24, 0.48, "sine")
			for i in 4:
				var t0 := i * 0.034 + randf() * 0.012
				noise(t0, 0.042, 1500.0 + randf() * 2200.0, 1.6, 0.42, "bandpass")
				tone(t0, 1400.0 + randf() * 500.0, 360.0, 0.025, 0.13, "triangle")
			_noise_sweep(0.04, 0.18, 1100.0, 520.0, 0.9, 0.26, "bandpass", 0.01, 0.1)
			_saturate(1.45)

		# ---------------- dinosaur vocals (primal, resonant, alive) ----------------
		"roar":
			var f0 := 68.0 + randf() * 10.0
			# Deep sub-harmonic chest resonance
			_vocal(0.0, f0, 34.0 + randf() * 5.0, 1.80, 0.52, "glottal", 190.0,
				24.0 + randf() * 5.0, 0.045, 0.0, 0.0, 0.08, 0.28, 1.15)
			# Gravelly main larynx growl with FM rasp + throat formant
			_vocal(0.03, f0 * 1.28, 44.0 + randf() * 6.0, 1.62, 0.42, "sawtooth", 460.0,
				28.0, 0.05, 34.0 + randf() * 6.0, 0.18, 0.09, 0.26, 1.1, 260.0, 2.0)
			# Upper snarl overtone
			_vocal(0.08, f0 * 1.95, 68.0, 1.28, 0.22, "sawtooth", 780.0,
				18.0, 0.035, 42.0, 0.14, 0.10, 0.22, 1.2, 620.0, 2.5)
			# Trailing guttural breath & throat air decay
			_noise_sweep(0.02, 1.72, 420.0, 130.0, 0.85, 0.36, "lowpass", 0.08, 0.28, 22.0, 0.22)
			_noise_sweep(0.20, 1.55, 1150.0, 480.0, 1.1, 0.14, "bandpass", 0.15, 0.20)
			_saturate(1.6)
		"boom":
			var bf := 58.0 + randf() * 8.0
			# Massive infrasonic closed-mouth chest resonance
			_vocal(0.0, bf, 34.0 + randf() * 4.0, 1.75, 0.66, "sine", 160.0,
				16.0 + randf() * 4.0, 0.03, 0.0, 0.0, 0.14, 0.34, 1.1)
			_vocal(0.02, bf * 2.0, 68.0, 1.45, 0.22, "glottal", 270.0,
				12.0, 0.025, 22.0, 0.08, 0.14, 0.28, 1.15)
			_noise_sweep(0.04, 1.50, 180.0, 75.0, 0.9, 0.20, "lowpass", 0.16, 0.30, 15.0, 0.18)
			_saturate(1.35)
		"mother":
			var mf := 47.0 + randf() * 5.0
			# Warm, deep protective maternal rumble with gentle harmonic overtone
			_vocal(0.0, mf, 35.0 + randf() * 3.0, 1.55, 0.56, "sine", 180.0,
				4.5, 0.018, 0.0, 0.0, 0.18, 0.40, 1.0)
			_vocal(0.03, mf * 2.0, 70.0, 1.35, 0.18, "glottal", 240.0,
				4.5, 0.015, 0.0, 0.0, 0.20, 0.35, 1.0)
			_vocal(0.08, mf * 3.0, 106.0, 1.10, 0.06, "triangle", 340.0,
				5.0, 0.012, 0.0, 0.0, 0.22, 0.25, 1.0)
			_noise_sweep(0.05, 1.35, 220.0, 120.0, 0.9, 0.09, "lowpass", 0.20, 0.30)
		"chirp":
			var c0 := 1240.0 + randf() * 200.0
			# Expressive dual-syllable avian/juvenile call with curved pitch glides
			_vocal(0.0, c0, c0 * 1.85, 0.105, 0.22, "glottal", 3800.0,
				18.0, 0.022, 0.0, 0.0, 0.012, 0.18, 0.72)
			noise(0.0, 0.04, 2400.0, 1.6, 0.05, "bandpass")
			_vocal(0.145, c0 * 1.12, c0 * 2.15, 0.135, 0.20, "glottal", 4200.0,
				20.0, 0.025, 0.0, 0.0, 0.014, 0.20, 0.68)
			_vocal(0.24, c0 * 2.05, c0 * 1.55, 0.065, 0.09, "triangle", 3600.0,
				0.0, 0.0, 0.0, 0.0, 0.01, 0.10, 1.3)
		"cry":
			var y0 := 860.0 + randf() * 110.0
			var peak := 1520.0 + randf() * 180.0
			_vocal(0.0, y0, peak, 0.155, 0.24, "glottal", 2600.0,
				10.0, 0.022, 24.0, 0.05, 0.02, 0.22, 0.78)
			_vocal(0.145, peak, 660.0 + randf() * 90.0, 0.36, 0.26, "sawtooth", 2100.0,
				11.0, 0.032, 28.0, 0.08, 0.025, 0.20, 1.25, 1450.0, 2.0)
			_noise_sweep(0.02, 0.42, 1900.0, 950.0, 1.5, 0.08, "bandpass", 0.03, 0.18)
			_saturate(1.2)
		"croon":
			var cr := 85.0 + randf() * 8.0
			var hi := cr * 1.40
			# Haunting warm resonant mating call with smooth harmonic swell
			_vocal(0.0, cr, hi, 0.78, 0.42, "sine", 420.0,
				5.2, 0.016, 0.0, 0.0, 0.16, 0.35, 0.85)
			_vocal(0.04, cr * 2.0, hi * 2.0, 0.74, 0.12, "triangle", 520.0,
				5.2, 0.016, 0.0, 0.0, 0.18, 0.30, 0.85)
			_vocal(0.70, hi, cr * 0.88, 1.22, 0.44, "sine", 400.0,
				4.8, 0.020, 0.0, 0.0, 0.12, 0.32, 1.15)
			_vocal(0.74, hi * 2.0, cr * 1.76, 1.08, 0.11, "glottal", 500.0,
				4.8, 0.020, 0.0, 0.0, 0.14, 0.28, 1.15)
			_noise_sweep(0.12, 1.65, 360.0, 200.0, 1.1, 0.07, "bandpass", 0.22, 0.35)
		"honk":
			var hf := 178.0 + randf() * 24.0
			# Rich brassy hadrosaur cranial-crest horn with double formant
			_vocal(0.0, hf, hf * 0.78, 0.62, 0.28, "sawtooth", 1250.0,
				6.5, 0.018, 18.0, 0.04, 0.035, 0.40, 1.15, 430.0, 2.8)
			_vocal(0.018, hf * 1.50, hf * 1.16, 0.56, 0.17, "sawtooth", 1500.0,
				6.5, 0.016, 0.0, 0.0, 0.04, 0.35, 1.15, 920.0, 3.0)
			_noise_sweep(0.0, 0.12, 750.0, 480.0, 1.3, 0.12, "bandpass", 0.01, 0.15)
			_saturate(1.4)
		"growl":
			var gf := 50.0 + randf() * 8.0
			_vocal(0.0, gf, 36.0 + randf() * 5.0, 1.28, 0.44, "sawtooth", 230.0,
				28.0 + randf() * 5.0, 0.05, 32.0, 0.16, 0.10, 0.38, 1.1, 175.0, 2.0)
			_vocal(0.04, gf * 2.0, 72.0, 1.12, 0.18, "glottal", 320.0,
				24.0, 0.04, 0.0, 0.0, 0.12, 0.30, 1.1)
			_noise_sweep(0.0, 1.15, 220.0, 110.0, 0.9, 0.22, "lowpass", 0.08, 0.35, 24.0, 0.28)
			_saturate(1.45)
		"hiss":
			_noise_sweep(0.0, 0.34, 3000.0, 4600.0, 0.8, 0.34, "highpass", 0.04, 0.35)
			_noise_sweep(0.24, 0.52, 4300.0, 2300.0, 0.85, 0.26, "highpass", 0.04, 0.20)
			_noise_sweep(0.02, 0.66, 1750.0, 1250.0, 1.4, 0.16, "bandpass", 0.05, 0.30)
			_vocal(0.02, 390.0 + randf() * 50.0, 220.0, 0.48, 0.12, "sawtooth", 1150.0,
				32.0, 0.05, 45.0, 0.15, 0.05, 0.25, 1.2)
		"snort":
			_noise_sweep(0.0, 0.24, 580.0, 320.0, 0.85, 0.48, "bandpass", 0.012, 0.20, 36.0, 0.36)
			_noise_sweep(0.25, 0.17, 640.0, 400.0, 0.9, 0.30, "bandpass", 0.01, 0.15, 32.0, 0.28)
			_vocal(0.0, 96.0 + randf() * 14.0, 54.0, 0.26, 0.24, "glottal", 280.0,
				26.0, 0.05, 30.0, 0.12, 0.02, 0.20, 1.1)
			_saturate(1.3)
		"squeak":
			var sq := 2950.0 + randf() * 450.0
			_vocal(0.0, sq, sq * 1.42, 0.055, 0.095, "triangle", 5800.0,
				0.0, 0.0, 0.0, 0.0, 0.008, 0.15, 0.72)
			noise(0.0, 0.025, 3800.0, 2.0, 0.03, "bandpass")
		"click":
			var cnt := 3 + int(randf() * 3.0)
			var t := 0.0
			for i in cnt:
				tone(t, 2350.0 + randf() * 350.0, 1180.0, 0.018, 0.12, "triangle", 3200.0)
				noise(t, 0.014, 2900.0 + randf() * 700.0, 2.2, 0.14, "highpass")
				t += 0.055 + randf() * 0.024
		"hurt":
			_vocal(0.0, 920.0 + randf() * 110.0, 420.0 + randf() * 60.0, 0.22, 0.22, "sawtooth", 1850.0,
				22.0, 0.04, 35.0, 0.10, 0.012, 0.15, 1.2, 1350.0, 2.0)
			noise(0.0, 0.08, 1600.0, 1.2, 0.12, "bandpass")
			_saturate(1.25)
		"sniff":
			for i in 3:
				var t0 := i * 0.22 + randf() * 0.018
				_noise_sweep(t0, 0.16, 1550.0 + randf() * 200.0, 2350.0 + randf() * 250.0,
					0.8, 0.23, "bandpass", 0.025, 0.20)
				noise(t0, 0.12, 740.0, 1.2, 0.06, "bandpass")
		"pant":
			for i in 4:
				var t0 := i * 0.36 + randf() * 0.02
				if (i % 2) == 0:
					_noise_sweep(t0, 0.23, 820.0, 520.0, 0.85, 0.21, "bandpass", 0.03, 0.22)
					_vocal(t0 + 0.02, 210.0, 160.0, 0.16, 0.035, "sine", 340.0, 0.0, 0.0, 0.0, 0.0, 0.03, 0.15)
				else:
					_noise_sweep(t0, 0.21, 1020.0, 1420.0, 0.9, 0.18, "bandpass", 0.03, 0.18)

		# ---------------- progression, physiology & environment ----------------
		"grow":
			# Majestic organic prehistoric horn/chord bloom (G2 - D3 - G3 + warm overtone)
			for df: Array in [[0.0, 98.0, 0.18], [0.16, 146.83, 0.17], [0.34, 196.0, 0.17], [0.52, 293.66, 0.06]]:
				var t0 := float(df[0])
				var f0 := float(df[1])
				var v0 := float(df[2])
				_vocal(t0, f0, f0 * 1.006, 1.15, v0, "glottal", 820.0,
					4.2, 0.008, 0.0, 0.0, 0.14, 0.35, 1.0)
			_noise_sweep(0.0, 1.2, 320.0, 620.0, 1.4, 0.045, "bandpass", 0.25, 0.30)
		"goal":
			# Subtle, understated warm resonant marimba / bone-chime fifth (D4 -> A4)
			tone(0.0, 146.83, 146.5, 0.85, 0.075, "sine")
			_vocal(0.0, 293.66, 293.0, 0.72, 0.20, "sine", 1400.0, 3.8, 0.004, 0.0, 0.0, 0.006, 0.05)
			tone(0.0, 808.0, 790.0, 0.09, 0.045, "sine")   # woody marimba overtone
			noise(0.0, 0.016, 1650.0, 2.2, 0.05, "bandpass")   # soft mallet knock
			_vocal(0.14, 440.0, 439.2, 0.88, 0.21, "sine", 1800.0, 4.0, 0.004, 0.0, 0.0, 0.006, 0.08)
			tone(0.14, 1210.0, 1185.0, 0.10, 0.04, "sine")
			noise(0.14, 0.016, 2100.0, 2.2, 0.045, "bandpass")
		"heart":
			# Primal visceral lub-dub heartbeat
			tone(0.0, 64.0, 29.0, 0.20, 0.52, "sine")
			tone(0.0, 112.0, 52.0, 0.09, 0.12, "sine", 160.0)
			tone(0.175, 56.0, 28.0, 0.16, 0.34, "sine")
			tone(0.175, 96.0, 48.0, 0.07, 0.08, "sine", 150.0)
		"thunder":
			_synth_thunder()
		"frogs":
			var cnt := 3 + int(randf() * 2.0)
			var base := 385.0 + randf() * 65.0
			for i in cnt:
				_vocal(i * 0.18 + randf() * 0.02, base, base * 0.84, 0.12, 0.042, "glottal", 950.0,
					38.0, 0.045, 0.0, 0.0, 0.012, 0.35, 1.0, 680.0, 2.6)
		"crickets":
			var cf := 4050.0 + randf() * 350.0
			for i in 6:
				tone(i * 0.085, cf, cf * 0.98, 0.048, 0.016, "sine")
				tone(i * 0.085, cf * 1.5, cf * 1.48, 0.042, 0.004, "sine")
		"insects":
			var inf := 5400.0 + randf() * 1100.0
			for i in 5:
				noise(i * 0.105, 0.08, inf, 4.5, 0.026, "bandpass")

		# ---------------- tactile organic UI ----------------
		"ui_move":
			tone(0.0, 520.0 + randf() * 40.0, 310.0, 0.032, 0.16, "sine")
			noise(0.0, 0.018, 1850.0 + randf() * 250.0, 2.4, 0.075, "bandpass")
		"ui_click":
			tone(0.0, 370.0 + randf() * 25.0, 175.0, 0.068, 0.24, "sine")
			tone(0.0, 920.0 + randf() * 50.0, 510.0, 0.038, 0.13, "triangle", 1800.0)
			noise(0.0, 0.020, 2400.0 + randf() * 300.0, 2.0, 0.12, "bandpass")
		_:
			return null

	# Gentle safety soft-limit so no individual rendered WAV hard-clips
	var peak := 0.0
	for s in _buf:
		var a := absf(s)
		if a > peak: peak = a
	if peak > 0.94:
		var norm_scale := 0.94 / peak
		for i in _buf.size():
			_buf[i] *= norm_scale
	return _wav(_buf, false)

# ---------------- seamless looping atmospheric beds ----------------
func _crossfade_loop(raw: PackedFloat32Array, n: int, xfade: int) -> AudioStreamWAV:
	var b := PackedFloat32Array()
	b.resize(n)
	for i in n:
		b[i] = raw[i]
	# Equal-power crossfade preserves constant RMS loudness across the loop seam
	for i in xfade:
		var k := float(i) / float(xfade)
		b[i] = b[i] * sqrt(k) + raw[n + i] * sqrt(1.0 - k)
	return _wav(b, true)

func _wind_loop() -> AudioStreamWAV:
	var n := int(RATE * 2.2)
	var xfade := 2205
	var total := n + xfade
	var raw := PackedFloat32Array()
	raw.resize(total)
	var low := Biquad.new("lowpass", 340.0, 0.72)
	var air := Biquad.new("bandpass", 980.0, 1.1)
	var inv_n := TAU / float(n)
	for i in total:
		var wn := randf() * 2.0 - 1.0
		var gust := 0.85 + 0.15 * sin(float(i) * inv_n)
		raw[i] = (low.step(wn) * 0.68 + air.step(wn) * 0.18) * gust
	return _crossfade_loop(raw, n, xfade)

func _rain_loop() -> AudioStreamWAV:
	var n := int(RATE * 2.0)
	var xfade := 2205
	var total := n + xfade
	var raw := PackedFloat32Array()
	raw.resize(total)
	var hi := Biquad.new("highpass", 2400.0, 0.707)
	var mid := Biquad.new("bandpass", 1150.0, 0.9)
	for i in total:
		var wn := randf() * 2.0 - 1.0
		raw[i] = hi.step(wn) * 0.62 + mid.step(wn) * 0.24
	return _crossfade_loop(raw, n, xfade)

func _river_loop() -> AudioStreamWAV:
	var n := int(RATE * 2.5)
	var xfade := 2205
	var total := n + xfade
	var raw := PackedFloat32Array()
	raw.resize(total)
	var rush := Biquad.new("bandpass", 420.0, 0.85)
	var babble := Biquad.new("bandpass", 1620.0, 1.15)
	var sparkle := Biquad.new("bandpass", 3150.0, 1.8)
	var inv_n := TAU / float(n)
	for i in total:
		var wn := randf() * 2.0 - 1.0
		var ph := float(i) * inv_n
		# Integer-harmonic LFOs wrap cleanly at the loop point for continuous flowing water
		var eddy := 0.78 + 0.22 * sin(ph * 2.0) * cos(ph * 3.0 + 0.7)
		var ripple := 0.60 + 0.40 * sin(ph * 5.0 + 1.1) * sin(ph * 7.0 + 0.4)
		var foam := 0.50 + 0.50 * sin(ph * 9.0 + 2.0)
		raw[i] = rush.step(wn) * 0.52 * eddy + babble.step(wn) * 0.34 * ripple + sparkle.step(wn) * 0.12 * foam
	return _crossfade_loop(raw, n, xfade)

static func _wav(b: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size():
		data.encode_s16(i * 2, int(clampf(b[i], -1.0, 1.0) * 32000.0))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = b.size()
	return s
