extends PMVoiceLayer
## Couche voisée à formants : source glottique sur le contour de hauteur, raucité (bruit modulé),
## voyelle qui glisse, chœur dissonant (combo « chorale »), rythme haché si la variante en a un.

const INTERVALS: PackedFloat32Array = [1.0, 1.19, 1.41]  # accord diminué, dissonant


func id() -> StringName:
	return &"voiced"


func render(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(v.duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var voices: int = clampi(v.voices, 1, INTERVALS.size())
	for k: int in voices:
		var m: float = INTERVALS[k]
		var src: PackedFloat32Array = S.voiced3(n, v.f_start * m, v.f_mid * m, v.f_end * m,
				0.01 + t.chaos * 0.06, 0.02 + t.chaos * 0.2, t.sub, rng)
		if v.rasp > 0.01:
			var nz: PackedFloat32Array = S.svf(S.noise(n, rng), 300.0, 1.0, 0)
			for i: int in n:
				src[i] = src[i] * (1.0 + v.rasp * 2.5 * nz[i]) + nz[i] * v.rasp * 0.6
		var shaped: PackedFloat32Array = S.formant_glide(src, (v.vowel_a + k) % 5, (v.vowel_b + k) % 5, t.formant_shift)
		S.mix_into(out, shaped, 0, 1.0 / float(voices))
	if v.pulses > 0:
		S.gate(out, v.pulses, v.duty)
	S.envelope(out, v.attack, v.release)
	S.normalize(out, 0.8)
	return out
