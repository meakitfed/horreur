class_name LightingSounds
extends RefCounted
## Sons de l'éclairage, synthétisés une fois (cache statique, aléatoire à graine fixe : toujours
## les mêmes échantillons) : aucun fichier, aucune licence. Mono 16 bits, 44,1 kHz.
## - click_rotary : manette rotative en porcelaine (cran, ressort, claquement sourd) ;
## - click_toggle : petite manette à bascule (claquement sec et aigu) ;
## - click_rocker : touche à bascule (clac plus mat) ;
## - click_lamp : interrupteur de lampe (molette de douille) ;
## - click_chain : tirette (chaînette + déclic) ;
## - hum : bourdonnement du secteur (100 Hz et harmoniques, en boucle exacte de 1 s) ;
## - crackle : grésillement d'un mauvais contact ;
## - pop : ampoule qui claque (choc et tintement du verre) ;
## - tink : tintement du starter d'un tube ;
## - flick : petit clic de contact.

const RATE := 44100

static var _cache: Dictionary = {}


static func get_stream(id: StringName) -> AudioStreamWAV:
	if _cache.has(id):
		return _cache[id]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(String(id)) & 0x7fffffff
	var s: PackedFloat32Array
	var loop: bool = false
	match id:
		&"click_rotary":
			s = _click(rng, 0.11, [[620.0, 0.03], [1750.0, 0.012], [3300.0, 0.006]], 0.9, 0.028)
		&"click_toggle":
			s = _click(rng, 0.07, [[2400.0, 0.008], [4100.0, 0.005], [1100.0, 0.012]], 1.0, 0.0)
		&"click_rocker":
			s = _click(rng, 0.08, [[900.0, 0.018], [2100.0, 0.009]], 0.8, 0.0)
		&"click_lamp":
			s = _click(rng, 0.07, [[1500.0, 0.01], [3600.0, 0.005]], 0.6, 0.018)
		&"click_chain":
			s = _chain(rng)
		&"hum":
			s = _hum(rng)
			loop = true
		&"crackle":
			s = _crackle(rng)
		&"pop":
			s = _pop(rng)
		&"tink":
			s = _tink(rng)
		&"flick":
			s = _click(rng, 0.03, [[3000.0, 0.003], [1300.0, 0.005]], 0.35, 0.0)
		_:
			s = PackedFloat32Array([0.0])
	var w := _to_wav(s, loop)
	_cache[id] = w
	return w


## Clic mécanique : bruit bref + modes résonants amortis (fréquence, durée de décroissance),
## optionnellement doublé (cran puis claquement après `second` s).
static func _click(rng: RandomNumberGenerator, length: float, modes: Array, gain: float, second: float) -> PackedFloat32Array:
	var n: int = int(length * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var hits: Array[float] = [0.0]
	if second > 0.0:
		hits.append(second)
	for h: int in hits.size():
		var start: int = int(hits[h] * RATE)
		var amp: float = gain * (0.45 if h == 0 and hits.size() > 1 else 1.0)
		var phases: Array[float] = []
		for m: Array in modes:
			phases.append(rng.randf() * TAU)
		var lp: float = 0.0
		for i: int in range(start, n):
			var t: float = float(i - start) / RATE
			var v: float = 0.0
			# Transitoire : bruit filtré très court.
			if t < 0.004:
				var nz: float = rng.randf_range(-1.0, 1.0)
				lp = lerpf(lp, nz, 0.55)
				v += lp * (1.0 - t / 0.004) * 0.9
			for k: int in modes.size():
				var m: Array = modes[k]
				var f: float = float(m[0]) * (1.0 + 0.04 * float(h))
				v += sin(TAU * f * t + phases[k]) * exp(-t / float(m[1])) * 0.5
			out[i] += v * amp
	return _normalize(out, 0.9)


static func _chain(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = int(0.35 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	# Maillons qui s'entrechoquent puis déclic de la douille.
	var t: float = 0.0
	while t < 0.2:
		var start: int = int(t * RATE)
		var f: float = rng.randf_range(5000.0, 8000.0)
		var a: float = rng.randf_range(0.15, 0.4)
		for i: int in range(start, mini(start + int(0.02 * RATE), n)):
			var u: float = float(i - start) / RATE
			out[i] += sin(TAU * f * u) * exp(-u / 0.003) * a
		t += rng.randf_range(0.012, 0.04)
	var click: PackedFloat32Array = _click(rng, 0.08, [[1900.0, 0.009], [3800.0, 0.005]], 1.0, 0.0)
	var off: int = int(0.22 * RATE)
	for i: int in click.size():
		if off + i < n:
			out[off + i] += click[i]
	return _normalize(out, 0.85)


static func _hum(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = RATE
	var out := PackedFloat32Array()
	out.resize(n)
	var harm: Array[float] = [1.0, 0.55, 0.32, 0.22, 0.12, 0.08]
	var ph: Array[float] = []
	for k: int in harm.size():
		ph.append(rng.randf() * TAU)
	for i: int in n:
		var t: float = float(i) / RATE
		var v: float = 0.0
		for k: int in harm.size():
			v += sin(TAU * 100.0 * float(k + 1) * t + ph[k]) * harm[k]
		# Battement lent (fréquences entières : la boucle reste exacte).
		v *= 0.85 + 0.15 * sin(TAU * 3.0 * t)
		# Léger frisson du ballast : redressement asymétrique.
		v = v + 0.15 * absf(v)
		out[i] = v
	return _normalize(out, 0.6, false)


static func _crackle(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = int(0.45 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var i: int = 0
	while i < n:
		var burst: int = int(rng.randf_range(0.001, 0.006) * RATE)
		var a: float = rng.randf_range(0.2, 1.0) * (1.0 - float(i) / n * 0.6)
		var hp: float = 0.0
		var prev: float = 0.0
		for k: int in burst:
			if i + k >= n:
				break
			var nz: float = rng.randf_range(-1.0, 1.0)
			hp = nz - prev
			prev = nz
			out[i + k] += hp * a * exp(-float(k) / maxf(burst * 0.3, 1.0))
		i += burst + int(rng.randf_range(0.002, 0.04) * RATE)
	return _normalize(out, 0.8)


static func _pop(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = int(0.6 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var lp: float = 0.0
	var modes: Array[Vector2] = [Vector2(4300.0, 0.09), Vector2(6150.0, 0.07), Vector2(7900.0, 0.05), Vector2(2900.0, 0.12)]
	for i: int in n:
		var t: float = float(i) / RATE
		var v: float = 0.0
		# Choc : bruit large bande très bref, puis souffle.
		var nz: float = rng.randf_range(-1.0, 1.0)
		lp = lerpf(lp, nz, 0.35)
		v += nz * exp(-t / 0.004) * 1.2 + lp * exp(-t / 0.03) * 0.5
		# Tintement du filament et du verre.
		for m: Vector2 in modes:
			v += sin(TAU * m.x * t) * exp(-t / m.y) * 0.18
		out[i] = v
	return _normalize(out, 0.95)


static func _tink(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = int(0.25 * RATE)
	var out := PackedFloat32Array()
	out.resize(n)
	var f: float = rng.randf_range(2700.0, 3100.0)
	for i: int in n:
		var t: float = float(i) / RATE
		var v: float = sin(TAU * f * t) * exp(-t / 0.05) * 0.6 + sin(TAU * f * 2.71 * t) * exp(-t / 0.02) * 0.3
		if t < 0.002:
			v += rng.randf_range(-1.0, 1.0) * 0.6
		out[i] = v
	return _normalize(out, 0.7)


static func _normalize(s: PackedFloat32Array, peak: float, fade_out: bool = true) -> PackedFloat32Array:
	var m: float = 0.0001
	for v: float in s:
		m = maxf(m, absf(v))
	var k: float = peak / m
	for i: int in s.size():
		s[i] *= k
	# Petit fondu de sortie pour éviter un clic numérique.
	var fade: int = mini(64, s.size()) if fade_out else 0
	for i: int in fade:
		s[s.size() - 1 - i] *= float(i) / fade
	return s


static func _to_wav(s: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i: int in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = RATE
	w.stereo = false
	w.data = data
	if loop:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = s.size()
	return w
