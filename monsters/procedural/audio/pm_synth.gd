class_name PMSynth
extends RefCounted
## Petite synthèse sonore hors ligne (tampons PackedFloat32Array à 22 050 Hz) : bruit, source voisée,
## filtres à variables d'état, enveloppes, conversion en AudioStreamWAV.
## Déterministe : le bruit vient d'un RandomNumberGenerator seedé fourni par l'appelant.

const RATE: int = 22050


static func samples(seconds: float) -> int:
	return maxi(1, int(seconds * float(RATE)))


static func noise(n: int, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	for i: int in n:
		out[i] = rng.randf() * 2.0 - 1.0
	return out


## Source voisée (impulsions glottiques arrondies) : f0 glisse de f_start à f_end, vibrato,
## gigue aléatoire (chaos), sous-harmonique (voix « double » des grosses bêtes).
static func voiced(n: int, f_start: float, f_end: float, vibrato: float, jitter: float, sub: float,
		rng: RandomNumberGenerator) -> PackedFloat32Array:
	return voiced3(n, f_start, (f_start + f_end) * 0.5, f_end, vibrato, jitter, sub, rng)


## Comme voiced(), avec un contour de hauteur en trois points (début, milieu, fin).
static func voiced3(n: int, f_a: float, f_b: float, f_c: float, vibrato: float, jitter: float, sub: float,
		rng: RandomNumberGenerator) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var phase: float = 0.0
	var sub_phase: float = 0.0
	var drift: float = 0.0
	var inv_rate: float = 1.0 / float(RATE)
	for i: int in n:
		var u: float = float(i) / float(n)
		if i % 64 == 0:
			drift = clampf(drift + (rng.randf() - 0.5) * jitter * 0.3, -jitter, jitter)
		var base: float = lerpf(f_a, f_b, u * 2.0) if u < 0.5 else lerpf(f_b, f_c, u * 2.0 - 1.0)
		var f: float = base * (1.0 + vibrato * sin(float(i) * inv_rate * TAU * 5.5) + drift)
		phase = fmod(phase + f * inv_rate, 1.0)
		sub_phase = fmod(sub_phase + f * 0.5 * inv_rate, 1.0)
		# Impulsion : montée lente, chute brusque (spectre riche, plus doux qu'une dent de scie pure).
		var g: float = phase * phase * (1.0 - phase) * 6.75 - 0.5
		var s: float = sub_phase * sub_phase * (1.0 - sub_phase) * 6.75 - 0.5
		out[i] = g + s * sub
	return out


## Filtre à variables d'état (Chamberlin) : mode 0 passe-bas, 1 passe-bande, 2 passe-haut.
static func svf(input: PackedFloat32Array, freq: float, q: float, mode: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(input.size())
	# Suréchantillonné ×2 : le Chamberlin à une passe diverge (NaN) quand la fréquence est haute et
	# le Q bas (ex. « s » chuchoté, Q 1, 4 kHz) ; à deux passes il reste stable sur toute la plage.
	var f: float = 2.0 * sin(PI * minf(freq, float(RATE) * 0.22) / float(RATE * 2))
	var damp: float = 1.0 / maxf(q, 0.5)
	var low: float = 0.0
	var band: float = 0.0
	var high: float = 0.0
	for i: int in input.size():
		for _pass: int in 2:
			low += f * band
			high = input[i] - low - damp * band
			band += f * high
		out[i] = low if mode == 0 else (band if mode == 1 else high)
	return out


## Formants de voyelle (a, o, u, i, e) : trois passe-bandes en parallèle.
const FORMANTS: Array[Vector3] = [Vector3(800, 1150, 2900), Vector3(450, 800, 2830), Vector3(325, 700, 2530),
		Vector3(270, 2140, 2950), Vector3(400, 1700, 2600)]


static func formant(input: PackedFloat32Array, vowel: int, shift: float) -> PackedFloat32Array:
	var fm: Vector3 = FORMANTS[vowel % FORMANTS.size()] * shift
	var a: PackedFloat32Array = svf(input, fm.x, 6.0, 1)
	var b: PackedFloat32Array = svf(input, fm.y, 8.0, 1)
	var c: PackedFloat32Array = svf(input, fm.z, 10.0, 1)
	var out := PackedFloat32Array()
	out.resize(input.size())
	for i: int in input.size():
		out[i] = a[i] + b[i] * 0.6 + c[i] * 0.25
	return out


## Formants qui glissent de la voyelle a à la voyelle b au fil du tampon.
static func formant_glide(input: PackedFloat32Array, vowel_a: int, vowel_b: int, shift: float) -> PackedFloat32Array:
	if vowel_a == vowel_b:
		return formant(input, vowel_a, shift)
	var a: PackedFloat32Array = formant(input, vowel_a, shift)
	var b: PackedFloat32Array = formant(input, vowel_b, shift)
	var n: int = input.size()
	for i: int in n:
		a[i] = lerpf(a[i], b[i], smoothstep(0.0, 1.0, float(i) / float(n)))
	return a


## Hache le tampon en `pulses` impulsions régulières (rythme) ; duty = part ouverte de chaque impulsion.
static func gate(buf: PackedFloat32Array, pulses: int, duty: float) -> void:
	var n: int = buf.size()
	var d: float = clampf(duty, 0.05, 1.0)
	for i: int in n:
		var ph: float = fmod(float(i) / float(n) * float(pulses), 1.0)
		buf[i] *= sin(ph / d * PI) if ph < d else 0.0


## Lecture à vitesse `rate` (interpolation linéaire) : rate > 1 = plus aigu et plus court.
static func resample(buf: PackedFloat32Array, rate: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	var r: float = maxf(rate, 0.05)
	out.resize(maxi(1, int(float(buf.size()) / r)))
	for i: int in out.size():
		var x: float = float(i) * r
		var j: int = int(x)
		var a: float = buf[mini(j, buf.size() - 1)]
		var b: float = buf[mini(j + 1, buf.size() - 1)]
		out[i] = lerpf(a, b, x - float(j))
	return out


## Enveloppe attaque / maintien / relâche (secondes), multipliée en place.
static func envelope(buf: PackedFloat32Array, attack: float, release: float) -> void:
	var n: int = buf.size()
	var a: int = samples(attack)
	var r: int = samples(release)
	for i: int in n:
		var g: float = 1.0
		if i < a:
			g = float(i) / float(a)
		if i > n - r:
			g = minf(g, float(n - i) / float(r))
		buf[i] *= g


## Décroissance exponentielle (percussions).
static func decay(buf: PackedFloat32Array, seconds: float) -> void:
	var k: float = exp(-1.0 / (seconds * float(RATE)))
	var g: float = 1.0
	for i: int in buf.size():
		buf[i] *= g
		g *= k


static func mix_into(dst: PackedFloat32Array, src: PackedFloat32Array, at: int, gain: float) -> void:
	for i: int in src.size():
		var j: int = at + i
		if j >= dst.size():
			return
		dst[j] += src[i] * gain


static func normalize(buf: PackedFloat32Array, peak: float) -> void:
	var m: float = 1e-6
	for v: float in buf:
		m = maxf(m, absf(v))
	var g: float = peak / m
	for i: int in buf.size():
		buf[i] = clampf(buf[i] * g, -1.0, 1.0)


static func to_wav(buf: PackedFloat32Array, loop: bool) -> AudioStreamWAV:
	var bytes := PackedByteArray()
	bytes.resize(buf.size() * 2)
	for i: int in buf.size():
		bytes.encode_s16(i * 2, int(clampf(buf[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = bytes
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = buf.size()
	return wav
