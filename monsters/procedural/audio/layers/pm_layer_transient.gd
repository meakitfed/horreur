extends PMVoiceLayer
## Transitoire : choc grave (pas, coup de mâchoire, attaque d'un cri) + craquement bref.
## Pour un pas, la hauteur du choc vient de la masse (PMVoiceRecipes, base « weight »).

const THUMP_SECONDS: float = 0.3


func id() -> StringName:
	return &"transient"


func render(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(v.duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var weight: float = clampf(t.size / 2.0, 0.1, 1.2)
	var f0: float = v.f_start if v.category == &"step" else clampf(v.f_start * 0.5, 40.0, 160.0)
	var hits: int = 1 if v.category == &"step" else clampi(v.pulses, 1, 4)
	for h: int in hits:
		var at: int = int(float(n) * float(h) / float(hits))
		var thump: PackedFloat32Array = _thump(f0 * rng.randf_range(0.9, 1.1), weight, mini(n, S.samples(THUMP_SECONDS)))
		var crunch: PackedFloat32Array = S.svf(S.noise(S.samples(0.08), rng), v.noise_hz, 0.8, 0)
		S.decay(crunch, 0.02)
		S.mix_into(thump, crunch, 0, 0.5)
		S.mix_into(out, thump, at, 1.0 if h == 0 else rng.randf_range(0.4, 0.8))
	S.normalize(out, 0.5 + weight * 0.4)
	return out


static func _thump(f0: float, weight: float, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var ph: float = 0.0
	for i: int in n:
		var u: float = float(i) / float(n)
		ph += f0 * (1.0 - u * 0.5) / float(S.RATE)
		out[i] = sin(ph * TAU) * exp(-u * (14.0 - weight * 6.0))
	return out
