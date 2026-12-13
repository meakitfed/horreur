extends PMVoiceLayer
## Bruit texturé : bruit filtré en bande, modulé lentement (souffle, frottement, raclement).
## Souffle : inspiration claire / expiration grave avec râle. Chuchotement : syllables à formants.


func id() -> StringName:
	return &"noise"


func render(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(v.duration)
	if v.category == &"whisper":
		return _syllables(t, v, rng, n)
	var src: PackedFloat32Array = S.noise(n, rng)
	if v.category == &"breath":
		return _breath(t, v, rng, src)
	var out: PackedFloat32Array = S.svf(src, v.noise_hz * t.formant_shift, v.noise_q, 1)
	var rate: float = rng.randf_range(3.0, 12.0) * t.tempo
	var depth: float = rng.randf_range(0.2, 0.6)
	var ph0: float = rng.randf() * TAU
	for i: int in n:
		var sec: float = float(i) / float(S.RATE)
		out[i] *= 1.0 - depth * (0.5 + 0.5 * sin(sec * TAU * rate + ph0))
	if v.pulses > 0:
		S.gate(out, v.pulses, v.duty)
	S.envelope(out, maxf(v.attack, 0.01), maxf(v.release, 0.02))
	S.normalize(out, 0.5)
	return out


func _breath(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator, src: PackedFloat32Array) -> PackedFloat32Array:
	var n: int = src.size()
	var inhale: PackedFloat32Array = S.svf(src, v.noise_hz * 1.6 * t.formant_shift, 1.5, 1)
	var exhale: PackedFloat32Array = S.svf(src, v.noise_hz * 0.7 * t.formant_shift, 1.2, 1)
	var split: float = rng.randf_range(0.35, 0.5)
	var out := PackedFloat32Array()
	out.resize(n)
	var rattle_f: float = v.f_mid
	for i: int in n:
		var u: float = float(i) / float(n)
		var a_in: float = sin(clampf(u / split, 0.0, 1.0) * PI) * 0.5
		var a_out: float = sin(clampf((u - split - 0.05) / (0.95 - split), 0.0, 1.0) * PI)
		# Râle : le souffle sortant est haché à basse fréquence.
		var rattle: float = 1.0 - t.rasp * 0.8 * (0.5 + 0.5 * sin(float(i) / float(S.RATE) * TAU * rattle_f))
		out[i] = inhale[i] * a_in + exhale[i] * a_out * rattle
	S.normalize(out, 0.6)
	return out


func _syllables(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator, n: int) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(n)
	var count: int = maxi(v.pulses, 1)
	var slot: int = n / count
	var at: int = 0
	for k: int in count:
		var len_s: int = int(float(slot) * rng.randf_range(0.5, 0.95))
		var src: PackedFloat32Array = S.noise(maxi(len_s, 1), rng)
		var syl: PackedFloat32Array
		if rng.randf() < 0.3:
			syl = S.svf(src, v.noise_hz, 1.0, 2)  # « s »
		else:
			syl = S.formant(src, t.vowels[rng.randi_range(0, t.vowels.size() - 1)], t.formant_shift)
		S.envelope(syl, 0.02, 0.05)
		S.mix_into(out, syl, at, rng.randf_range(0.6, 1.0))
		at += slot + int(float(slot) * rng.randf_range(-0.2, 0.2))
		if at >= n:
			break
	S.normalize(out, 0.45)
	return out
