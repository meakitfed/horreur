extends PMVoiceLayer
## Cliquetis : train de salves brèves filtrées (mandibules, griffes) ; grincement de bois (combo
## « craquements ») : salves plus longues et plus graves. Rythme : v.pulses salves.


func id() -> StringName:
	return &"click"


func render(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(v.duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var count: int = maxi(v.pulses, 1)
	var gap: float = v.duration / float(count)
	var burst_s: float = 0.12 if t.creak else 0.03
	var decay_s: float = 0.04 if t.creak else 0.006
	var at: int = 0
	for c: int in count:
		var burst: PackedFloat32Array = S.noise(S.samples(burst_s), rng)
		burst = S.svf(burst, v.click_hz * rng.randf_range(0.85, 1.15), 18.0, 1)
		S.decay(burst, decay_s)
		S.mix_into(out, burst, at, rng.randf_range(0.6, 1.0))
		at += S.samples(gap * rng.randf_range(0.7, 1.3))
		if at >= n:
			break
	S.normalize(out, 0.7)
	return out
