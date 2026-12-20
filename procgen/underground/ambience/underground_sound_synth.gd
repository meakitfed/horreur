class_name UndergroundSoundSynth
extends RefCounted
## Sons d'ambiance synthétisés (aucun enregistrement dans le dépôt pour ces bruits) : goutte,
## craquement et plainte de bois, grondement, chute de cailloux, coups, souffle, traînée.
## « synth:<nom>:<variante> » -> AudioStreamWAV mono 16 bits, graine fixe par variante, en cache.
## À remplacer par de vrais enregistrements dès qu'il y en a (UndergroundSoundTypes.streams).

const RATE := 16000

static var _cache: Dictionary[String, AudioStream] = {}


## Flux d'un chemin (asset res:// ou synth:...) ; null si introuvable.
static func stream(path: String) -> AudioStream:
	if _cache.has(path):
		return _cache[path]
	var s: AudioStream = null
	if path.begins_with("synth:"):
		var parts: PackedStringArray = path.split(":")
		var v: int = int(parts[2]) if parts.size() > 2 else 0
		s = _make(StringName(parts[1]), v)
	elif ResourceLoader.exists(path):
		s = load(path) as AudioStream
	_cache[path] = s
	return s


static func _make(id: StringName, v: int) -> AudioStreamWAV:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("underground_sound/%s/%d" % [id, v])
	var buf := PackedFloat32Array()
	match id:
		&"drip":
			buf = _drip(rng)
		&"creak":
			buf = _creak(rng, 1.3 + rng.randf() * 0.6, Vector2(25.0, 80.0), [320.0, 780.0, 1500.0])
		&"groan":
			buf = _creak(rng, 3.0, Vector2(7.0, 16.0), [120.0, 260.0, 540.0])
		&"rumble":
			buf = _rumble(rng)
		&"pebbles":
			buf = _pebbles(rng)
		&"knock":
			buf = _knock(rng)
		&"breath":
			buf = _breath(rng)
		&"drag":
			buf = _drag(rng)
		_:
			return null
	return _wav(buf)


static func _wav(buf: PackedFloat32Array) -> AudioStreamWAV:
	var peak: float = 0.0001
	for x: float in buf:
		peak = maxf(peak, absf(x))
	var k: float = 0.9 / peak
	var data := PackedByteArray()
	data.resize(buf.size() * 2)
	for i: int in buf.size():
		data.encode_s16(i * 2, int(clampf(buf[i] * k, -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	return w


## Résonateur à deux pôles (fréquence f, amortissement r) appliqué à x.
static func _resonate(x: PackedFloat32Array, f: float, r: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(x.size())
	var c: float = 2.0 * r * cos(TAU * f / RATE)
	var y1: float = 0.0
	var y2: float = 0.0
	for i: int in x.size():
		var y: float = x[i] + c * y1 - r * r * y2
		out[i] = y
		y2 = y1
		y1 = y
	return out


static func _drip(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = int(0.4 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var f0: float = rng.randf_range(700.0, 1100.0)
	var phase: float = 0.0
	for i: int in n:
		var t: float = float(i) / RATE
		# « Plic » : la fréquence monte vite (bulle qui se referme), décroissance rapide.
		var f: float = f0 * (1.0 + 1.4 * (1.0 - exp(-t * 60.0)))
		phase += TAU * f / RATE
		buf[i] = sin(phase) * exp(-t * 30.0) + (rng.randf() * 2.0 - 1.0) * 0.04 * exp(-t * 80.0)
	return buf


## Frottement collant-glissant d'une poutre : impulsions à cadence variable dans des résonateurs.
static func _creak(rng: RandomNumberGenerator, dur: float, rate: Vector2, formants: Array) -> PackedFloat32Array:
	var n: int = int(dur * RATE)
	var x := PackedFloat32Array()
	x.resize(n)
	var acc: float = 0.0
	for i: int in n:
		var t: float = float(i) / n
		var env: float = pow(sin(PI * t), 0.7)
		var r: float = lerpf(rate.x, rate.y, 0.5 + 0.5 * sin(TAU * t * rng.randf_range(0.6, 1.4) + 1.0))
		acc += r / RATE * rng.randf_range(0.7, 1.3)
		if acc >= 1.0:
			acc -= 1.0
			x[i] = env * rng.randf_range(0.6, 1.0)
	var out := PackedFloat32Array()
	out.resize(n)
	for f: Variant in formants:
		var y: PackedFloat32Array = _resonate(x, float(f) * rng.randf_range(0.9, 1.1), 0.993)
		for i: int in n:
			out[i] += y[i]
	return out


static func _rumble(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur: float = rng.randf_range(4.0, 6.0)
	var n: int = int(dur * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var b: float = 0.0
	var l1: float = 0.0
	var l2: float = 0.0
	for i: int in n:
		var t: float = float(i) / n
		b = b * 0.998 + (rng.randf() * 2.0 - 1.0) * 0.05
		l1 += (b - l1) * 0.02
		l2 += (l1 - l2) * 0.02
		var env: float = pow(sin(PI * pow(t, 0.7)), 1.5) * (0.7 + 0.3 * sin(TAU * t * 3.0))
		buf[i] = l2 * env
	return buf


static func _pebbles(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = int(1.8 * RATE)
	var x := PackedFloat32Array()
	x.resize(n)
	var t: float = 0.0
	var gap: float = rng.randf_range(0.18, 0.3)
	var amp: float = 1.0
	while t < 1.6 and amp > 0.05:
		var i0: int = int(t * RATE)
		for k: int in int(0.012 * RATE):
			if i0 + k < n:
				x[i0 + k] += (rng.randf() * 2.0 - 1.0) * amp * exp(-k / (0.003 * RATE))
		t += gap * rng.randf_range(0.6, 1.2)
		gap *= 0.78
		amp *= rng.randf_range(0.65, 0.92)
	var y: PackedFloat32Array = _resonate(x, rng.randf_range(2200.0, 3200.0), 0.96)
	for i: int in n:
		y[i] = y[i] * 0.3 + x[i]
	return y


static func _knock(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = int(2.0 * RATE)
	var buf := PackedFloat32Array()
	buf.resize(n)
	var times: Array[float] = [0.05, 0.05 + rng.randf_range(0.5, 0.65), 0.0]
	times[2] = times[1] + rng.randf_range(0.45, 0.7)
	var lp: float = 0.0
	for t0: float in times:
		var i0: int = int(t0 * RATE)
		for k: int in int(0.35 * RATE):
			if i0 + k >= n:
				break
			var t: float = float(k) / RATE
			lp += ((rng.randf() * 2.0 - 1.0) - lp) * 0.08
			buf[i0 + k] += sin(TAU * 82.0 * t) * exp(-t * 24.0) + lp * 2.0 * exp(-t * 55.0)
	return buf


static func _breath(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur: float = 3.2
	var n: int = int(dur * RATE)
	var x := PackedFloat32Array()
	x.resize(n)
	for i: int in n:
		var t: float = float(i) / n
		# Deux souffles : inspiration courte, expiration longue.
		var env: float = maxf(sin(PI * clampf(t / 0.35, 0.0, 1.0)), 0.0) * 0.6 if t < 0.35 else maxf(sin(PI * (t - 0.4) / 0.6), 0.0) if t > 0.4 else 0.0
		x[i] = (rng.randf() * 2.0 - 1.0) * env
	var a: PackedFloat32Array = _resonate(x, 420.0, 0.985)
	var b: PackedFloat32Array = _resonate(x, 1150.0, 0.975)
	for i: int in n:
		a[i] = a[i] * 0.06 + b[i] * 0.03
	return a


static func _drag(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var dur: float = rng.randf_range(2.0, 2.8)
	var n: int = int(dur * RATE)
	var x := PackedFloat32Array()
	x.resize(n)
	var grain: float = 0.0
	var lp: float = 0.0
	for i: int in n:
		var t: float = float(i) / n
		grain += (rng.randf_range(6.0, 16.0)) / RATE
		var g: float = 0.4 + 0.6 * absf(sin(PI * grain))
		lp += ((rng.randf() * 2.0 - 1.0) - lp) * 0.25
		x[i] = lp * g * pow(sin(PI * t), 0.6)
	var y: PackedFloat32Array = _resonate(x, 620.0, 0.9)
	for i: int in n:
		y[i] = y[i] * 0.15 + x[i] * 0.5
	return y
