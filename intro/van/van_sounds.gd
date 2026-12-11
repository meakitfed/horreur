class_name VanSounds
extends RefCounted
## Sons de la camionnette fabriqués par le code (aucun fichier) : moteur + roulement en boucle,
## grésillement de radio en boucle. Mono 16 bits, basse fréquence d'échantillonnage (sons sourds
## ou filtrés « radio » de toute façon), générés une fois puis gardés en cache (~20 ms).
## Aléatoire local à graine fixe : purement sonore, sans lien avec le monde.

const RATE: int = 11025
## Fondu de raccord de boucle (s) : la fin de la boucle rejoint son début sans clic.
const SEAM: float = 0.12

static var _engine: AudioStreamWAV
static var _static: AudioStreamWAV


## Moteur diesel au ralenti de croisière + bruit de route (boucle de 1,5 s).
static func engine() -> AudioStreamWAV:
	if _engine == null:
		_engine = _to_wav(_engine_samples(1.5))
	return _engine


## Grésillement de radio : souffle filtré, crépitements, variations de niveau (boucle de 1,5 s).
static func radio_static() -> AudioStreamWAV:
	if _static == null:
		_static = _to_wav(_static_samples(1.5))
	return _static


static func _engine_samples(seconds: float) -> PackedFloat32Array:
	var n: int = int(seconds * RATE)
	var extra: int = int(SEAM * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1971
	var raw := PackedFloat32Array()
	raw.resize(n + extra)
	var brown: float = 0.0
	var hiss: float = 0.0
	for i: int in n + extra:
		var t: float = float(i) / RATE
		# Fréquences multiples de 1/1,5 s : un nombre entier de cycles par boucle.
		var am: float = 0.7 + 0.3 * sin(TAU * 12.0 * t)  # Rythme des cylindres.
		var hum: float = 0.5 * sin(TAU * 36.0 * t) + 0.3 * sin(TAU * 72.0 * t + 0.7) + 0.12 * sin(TAU * 108.0 * t + 1.9)
		brown = brown * 0.995 + rng.randf_range(-1.0, 1.0) * 0.05  # Grondement de la route.
		hiss += (rng.randf_range(-1.0, 1.0) - hiss) * 0.1  # Roulement des pneus.
		raw[i] = hum * am * 0.55 + brown * 0.5 + hiss * 0.1
	return _normalized(_looped(raw, n, extra), 0.8)


static func _static_samples(seconds: float) -> PackedFloat32Array:
	var n: int = int(seconds * RATE)
	var extra: int = int(SEAM * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1983
	var raw := PackedFloat32Array()
	raw.resize(n + extra)
	var low: float = 0.0
	var band: float = 0.0
	var level: float = 0.6
	var pop: float = 0.0
	for i: int in n + extra:
		var white: float = rng.randf_range(-1.0, 1.0)
		low += (white - low) * 0.06
		band += ((white - low) - band) * 0.5  # Souffle dans le médium (passe-haut puis passe-bas).
		level = clampf(level + rng.randf_range(-1.0, 1.0) * 0.002, 0.35, 0.9)
		if rng.randf() < 0.0012:
			pop = rng.randf_range(0.5, 1.0) * (1.0 if rng.randf() < 0.5 else -1.0)  # Crépitement.
		pop *= 0.93
		raw[i] = band * level + pop * 0.7
	return _normalized(_looped(raw, n, extra), 0.7)


## Replie les `extra` derniers échantillons sur le début en fondu : boucle sans couture.
static func _looped(raw: PackedFloat32Array, n: int, extra: int) -> PackedFloat32Array:
	var out: PackedFloat32Array = raw.slice(0, n)
	for k: int in extra:
		var w: float = float(k) / float(extra)
		out[k] = raw[k] * w + raw[n + k] * (1.0 - w)
	return out


static func _normalized(s: PackedFloat32Array, peak: float) -> PackedFloat32Array:
	var m: float = 0.0001
	for v: float in s:
		m = maxf(m, absf(v))
	var k: float = peak / m
	for i: int in s.size():
		s[i] *= k
	return s


static func _to_wav(s: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(s.size() * 2)
	for i: int in s.size():
		data.encode_s16(i * 2, int(clampf(s[i], -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.stereo = false
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_begin = 0
	wav.loop_end = s.size()
	return wav
