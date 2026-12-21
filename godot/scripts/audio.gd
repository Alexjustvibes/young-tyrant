class_name Sfx
extends Node
## Synthesised sound: footsteps, rustling, clicks, bites, calls and an ambient bed. Nothing is loaded from disk.
## Each sound is rendered the first time it plays (two takes, so repeats vary) and kept. Ported from audio.js.
## Where a sound is: pan -1 (left) to 1 (right), vol 0 to 1, behind muffles it. Panning goes through a few buses.

const RATE := 22050
const PANS := [-1.0, -.5, 0.0, .5, 1.0]
var muted := false
var _cache: Dictionary = {}   # kind -> Array[AudioStreamWAV]
var _pool: Array[AudioStreamPlayer] = []
var _next := 0
var _wind: AudioStreamPlayer
var _rain: AudioStreamPlayer
var _bug_t := 0.0

func _ready() -> void:
	for behind in [false, true]:
		for pan: float in PANS:
			var i := AudioServer.bus_count
			AudioServer.add_bus(i)
			AudioServer.set_bus_name(i, _bus(pan, behind))
			AudioServer.set_bus_send(i, "Master")
			var pe := AudioEffectPanner.new()
			pe.pan = pan
			AudioServer.add_bus_effect(i, pe)
			if behind:
				var lp := AudioEffectLowPassFilter.new()
				lp.cutoff_hz = 1200
				AudioServer.add_bus_effect(i, lp)
	for i in 24:
		var p := AudioStreamPlayer.new()
		add_child(p)
		_pool.append(p)
	_wind = _loop(_noise_loop(380, "lowpass"), -20.0)
	_rain = _loop(_noise_loop(2500, "highpass"), -80.0)

func _bus(pan: float, behind: bool) -> String: return "pan%d%s" % [roundi(pan * 2), "m" if behind else ""]

func set_muted(m: bool) -> void:
	muted = m
	AudioServer.set_bus_mute(0, m)

func _loop(s: AudioStreamWAV, db: float) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.stream = s
	p.volume_db = db
	add_child(p)
	p.play()
	return p

func play(kind: String, pan: float = 0.0, vol: float = 1.0, behind: bool = false) -> void:
	if muted or vol < .01: return
	if not _cache.has(kind):
		var takes: Array[AudioStreamWAV] = []
		for i in 2:
			var s := _render(kind)
			if s == null: return
			takes.append(s)
		_cache[kind] = takes
	var takes: Array[AudioStreamWAV] = _cache[kind]
	var p := _pool[_next]
	_next = (_next + 1) % _pool.size()
	p.stream = takes[randi() % takes.size()]
	var best := 2
	for i in PANS.size():
		if absf(PANS[i] - clampf(pan, -1, 1)) < absf(PANS[best] - clampf(pan, -1, 1)): best = i
	p.bus = _bus(PANS[best], behind)
	p.volume_db = linear_to_db(clampf(vol, 0, 1) * .8)
	p.play()

## a soft bed so footsteps read: wind always, insects by day, frogs at night near water, rain in storms
func ambience(night: bool, storm: bool, wet: bool, wind: float, dt: float) -> void:
	var wv := (.035 + wind * .03) * (2.5 if storm else 1.0)
	_wind.volume_db = lerpf(_wind.volume_db, linear_to_db(wv * 4), minf(1, dt * 2))
	_rain.volume_db = lerpf(_rain.volume_db, linear_to_db(.09 * 4) if storm else -80.0, minf(1, dt * 1.2))
	_bug_t -= dt
	if muted or _bug_t > 0: return
	_bug_t = 1.5 + randf() * 3
	play("frogs" if night and wet else "crickets" if night else "insects", (randf() - .5) * 1.6, 1.0)

# ---------------- synthesis ----------------
var _buf := PackedFloat32Array()

func _ensure(n: int) -> void:
	if _buf.size() < n: _buf.resize(n)

## RBJ biquad, one channel
class Biquad:
	var b0: float; var b1: float; var b2: float; var a1: float; var a2: float
	var x1 := 0.0; var x2 := 0.0; var y1 := 0.0; var y2 := 0.0
	func _init(type: String, f: float, q: float) -> void:
		var w0 := TAU * clampf(f, 10, RATE * .45) / RATE
		var al := sin(w0) / (2 * maxf(q, .05))
		var c := cos(w0)
		var B0: float; var B1: float; var B2: float
		match type:
			"lowpass":
				B0 = (1 - c) / 2; B1 = 1 - c; B2 = (1 - c) / 2
			"highpass":
				B0 = (1 + c) / 2; B1 = -(1 + c); B2 = (1 + c) / 2
			_:   # bandpass, constant peak gain
				B0 = al; B1 = 0; B2 = -al
		var A0 := 1 + al
		b0 = B0 / A0; b1 = B1 / A0; b2 = B2 / A0; a1 = -2 * c / A0; a2 = (1 - al) / A0
	func step(x: float) -> float:
		var y := b0 * x + b1 * x1 + b2 * x2 - a1 * y1 - a2 * y2
		x2 = x1; x1 = x; y2 = y1; y1 = y
		return y

static func _env(t: float, dur: float, attack: float, vol: float) -> float:
	if t < 0 or t > dur: return 0.0
	if t < attack: return .0001 * pow(maxf(.0002, vol) / .0001, t / attack)
	return maxf(.0002, vol) * pow(.0001 / maxf(.0002, vol), (t - attack) / maxf(.001, dur - attack))

func noise(at: float, dur: float, freq: float, q: float, vol: float, type: String = "bandpass") -> void:
	var f := Biquad.new(type, freq, q)
	var i0 := int(at * RATE)
	var n := int(dur * RATE)
	_ensure(i0 + n + 1)
	var att := minf(.02, dur * .2)
	for i in n:
		var tt := float(i) / RATE
		_buf[i0 + i] += f.step(randf() * 2 - 1) * _env(tt, dur, att, vol)

func tone(at: float, f0: float, f1: float, dur: float, vol: float, type: String = "sine", lp: float = 0.0) -> void:
	var i0 := int(at * RATE)
	var n := int(dur * RATE)
	_ensure(i0 + n + 1)
	var flt: Biquad = Biquad.new("lowpass", lp, .707) if lp > 0 else null
	var ph := 0.0
	var att := minf(.03, dur * .2)
	var k := log(maxf(1, f1) / f0) / dur
	for i in n:
		var tt := float(i) / RATE
		ph += f0 * exp(k * tt) / RATE
		var x := fmod(ph, 1.0)
		var s: float
		match type:
			"square": s = 1.0 if x < .5 else -1.0
			"sawtooth": s = 2 * x - 1
			"triangle": s = 4 * absf(x - .5) - 1
			_: s = sin(ph * TAU)
		if flt: s = flt.step(s)
		_buf[i0 + i] += s * _env(tt, dur, att, vol)

func _render(kind: String) -> AudioStreamWAV:
	_buf = PackedFloat32Array()
	var r := func() -> float: return randf()
	match kind:
		"stepBig": tone(0, 58, 28, .35, .55); noise(0, .2, 160, 1, .3, "lowpass")
		"stepMid": tone(0, 95, 50, .14, .28); noise(0, .1, 500, 1, .18)
		"stepSmall": noise(0, .05, 1800 + r.call() * 800, 1.5, .2)
		"stepMe": noise(0, .07, 700 + r.call() * 300, 1, .07)
		"rustle":
			for i in 3: noise(i * .05 + r.call() * .05, .16 + r.call() * .1, 2400 + r.call() * 1800, .8, .2)
		"snap": noise(0, .03, 3200, 2, .5, "highpass"); tone(0, 1100, 300, .035, .12, "square")
		"click":
			for i in 3 + int(r.call() * 3): tone(i * .065, 2300, 1500, .02, .1, "square")
		"growl": tone(0, 52, 40, 1.2, .4, "sawtooth", 220); noise(0, 1, 140, 1, .15, "lowpass")
		"honk": tone(0, 190, 150, .55, .18, "sawtooth", 900); tone(.02, 285, 220, .5, .06, "sawtooth", 900)
		"squeak": tone(0, 3200, 4300, .05, .08, "triangle")
		"splash": noise(0, .45, 900, .5, .35); noise(.05, .3, 2500, .6, .15)
		"chirp": tone(0, 1300, 2300, .1, .2, "triangle"); tone(.16, 1500, 2600, .12, .18, "triangle")
		"boom": tone(0, 62, 36, 1.6, .7); tone(0, 124, 70, 1.2, .15, "triangle", 300)
		"mother": tone(0, 46, 34, 1.4, .5); tone(0, 92, 60, 1, .08, "sawtooth", 240)
		"bite": noise(0, .12, 1600, .7, .5); tone(0, 140, 60, .12, .4, "triangle"); noise(.06, .08, 4000, 1, .2, "highpass")
		"whoosh": noise(0, .28, 700, .5, .3)
		"hit": tone(0, 110, 45, .18, .5, "triangle"); noise(0, .1, 900, .8, .3)
		"hurt": tone(0, 900, 500, .18, .15, "sawtooth", 1800)
		"sniff":
			for i in 3: noise(i * .22, .16, 1900, .7, .22)
		"grow":
			for df: Array in [[0.0, 98.0], [.16, 147.0], [.34, 196.0]]: tone(df[0], df[1], df[1] * 1.01, 1.1, .16, "triangle", 900)
		"pant":
			for i in 4: noise(i * .36, .22, 900 - (i % 2) * 300, .8, .2)
		"snort": noise(0, .22, 420, .8, .5); noise(.26, .16, 520, .8, .3); tone(0, 90, 60, .25, .2, "sawtooth", 300)
		"stamp": tone(0, 70, 30, .22, .45); noise(0, .12, 300, 1, .3, "lowpass")
		"roar": tone(0, 74, 38, 1.7, .6, "sawtooth", 320); tone(.05, 110, 52, 1.4, .3, "sawtooth", 480); noise(0, 1.5, 260, .8, .4, "lowpass")
		"croon": tone(0, 88, 122, .7, .4); tone(.75, 122, 78, 1.1, .4); tone(0, 176, 244, .7, .05, "triangle", 500)
		"cry": tone(0, 900, 1500, .16, .22, "triangle"); tone(.16, 1500, 700, .3, .22, "sawtooth", 2200)
		"crunch":
			for i in 3: noise(i * .04, .05, 1500 + r.call() * 1500, 1.5, .4)
			tone(0, 120, 45, .2, .4, "triangle")
		"hiss": noise(0, .7, 3800, .7, .35, "highpass"); tone(0, 420, 260, .4, .08, "sawtooth", 1200)
		"heart":
			for dv: Array in [[0.0, .5], [.17, .3]]: tone(dv[0], 62, 32, .2, dv[1])
		"frogs":
			for i in 3: tone(i * .18, 420, 380, .12, .03, "square", 900)
		"crickets":
			for i in 6: tone(i * .09, 4200, 4100, .05, .015)
		"insects":
			for i in 4: noise(i * .11, .08, 6000, 4, .025)
		_: return null
	return _wav(_buf, false)

func _noise_loop(freq: float, type: String) -> AudioStreamWAV:
	var n := RATE * 2
	var f := Biquad.new(type, freq, .707)
	var b := PackedFloat32Array()
	b.resize(n)
	for i in n: b[i] = f.step(randf() * 2 - 1) * .8
	for i in 400:   # fade the seam
		var k := i / 400.0
		b[i] *= k
		b[n - 1 - i] *= k
	return _wav(b, true)

static func _wav(b: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(b.size() * 2)
	for i in b.size(): data.encode_s16(i * 2, int(clampf(b[i], -1, 1) * 32000))
	var s := AudioStreamWAV.new()
	s.format = AudioStreamWAV.FORMAT_16_BITS
	s.mix_rate = RATE
	s.stereo = false
	s.data = data
	if loop:
		s.loop_mode = AudioStreamWAV.LOOP_FORWARD
		s.loop_end = b.size()
	return s
