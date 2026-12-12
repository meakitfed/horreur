class_name PMVoice
extends RefCounted
## Banque de sons d'un monstre, synthétisée depuis son phénotype (pur, appelable hors fil principal).
## Taille -> grave ; raucité -> bruit modulé ; voyelle -> formants ; chaos -> gigue et vibrato ;
## combos : chorale (voix multiples), rieur, gargouillis (noyé), craquements (arbre).

const S := preload("res://monsters/procedural/audio/pm_synth.gd")


static func build_bank(p: PMPhenotype) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("pm_voice:%d" % p.genome.seed_id)
	var bank: Dictionary = {}
	bank[&"breath"] = S.to_wav(_breath(p, rng), true)
	bank[&"growl"] = S.to_wav(_growl(p, rng, 1.0), false)
	bank[&"growl2"] = S.to_wav(_growl(p, rng, 1.25), false)
	bank[&"scream"] = S.to_wav(_scream(p, rng), false)
	bank[&"click"] = S.to_wav(_clicks(p, rng, 3 + int(p.click * 4.0), 0.06), false)
	bank[&"step"] = S.to_wav(_step(p, rng), false)
	bank[&"step2"] = S.to_wav(_step(p, rng), false)
	if p.whisper > 0.35 or p.has_fx(&"whisper_choir") or p.has_fx(&"ventriloquist"):
		bank[&"whisper"] = S.to_wav(_whisper(p, rng), false)
	if p.has_fx(&"giggle"):
		bank[&"giggle"] = S.to_wav(_giggle(p, rng), false)
	if p.plan == PMGeneTable.Plan.SERPENT or p.plan == PMGeneTable.Plan.CRAWLER or p.has_fx(&"limp"):
		bank[&"slither"] = S.to_wav(_slither(rng), false)
	if p.leg_pairs >= 3:
		bank[&"chitter"] = S.to_wav(_clicks(p, rng, 12, 0.025), false)
	return bank


static func _breath(p: PMPhenotype, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var cycle: float = clampf(1.0 / p.breath_rate, 1.2, 5.0)
	var n: int = S.samples(cycle)
	var src: PackedFloat32Array = S.noise(n, rng)
	var shift: float = clampf(1.3 / sqrt(p.body_size()), 0.6, 1.6)
	var inhale: PackedFloat32Array = S.svf(src, 1400.0 * shift, 1.5, 1)
	var exhale: PackedFloat32Array = S.svf(src, 600.0 * shift, 1.2, 1)
	var out := PackedFloat32Array()
	out.resize(n)
	var rattle_f: float = p.pitch_hz * 0.25
	for i: int in n:
		var u: float = float(i) / float(n)
		var a_in: float = sin(clampf(u / 0.4, 0.0, 1.0) * PI) * 0.5
		var a_out: float = sin(clampf((u - 0.45) / 0.45, 0.0, 1.0) * PI)
		# Râle : le souffle sortant est haché à basse fréquence.
		var rattle: float = 1.0 - p.rasp * 0.8 * (0.5 + 0.5 * sin(float(i) / float(S.RATE) * TAU * rattle_f))
		out[i] = inhale[i] * a_in + exhale[i] * a_out * rattle
	if p.has_fx(&"gurgle") or p.wetness > 0.8:
		for b: int in 6:
			var bubble: PackedFloat32Array = _bubble(rng)
			S.mix_into(out, bubble, rng.randi_range(0, maxi(1, n - bubble.size())), 0.5)
	S.normalize(out, 0.6)
	return out


static func _bubble(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(0.05)
	var out := PackedFloat32Array()
	out.resize(n)
	var f0: float = rng.randf_range(250.0, 600.0)
	var ph: float = 0.0
	for i: int in n:
		var u: float = float(i) / float(n)
		ph += f0 * (1.0 + u * 1.5) / float(S.RATE)
		out[i] = sin(ph * TAU) * (1.0 - u)
	return out


static func _growl(p: PMPhenotype, rng: RandomNumberGenerator, variant: float) -> PackedFloat32Array:
	var dur: float = lerpf(0.8, 1.6, rng.randf())
	var n: int = S.samples(dur)
	var f0: float = p.pitch_hz * 0.7 * variant
	var src: PackedFloat32Array = S.voiced(n, f0 * 1.1, f0 * 0.85, 0.01 + p.voice_chaos * 0.06,
			0.02 + p.voice_chaos * 0.2, clampf(p.body_size() - 1.0, 0.0, 0.8), rng)
	var nz: PackedFloat32Array = S.svf(S.noise(n, rng), 300.0, 1.0, 0)
	for i: int in n:
		src[i] = src[i] * (1.0 + p.rasp * 2.5 * nz[i]) + nz[i] * p.rasp * 0.6
	var out: PackedFloat32Array = S.formant(src, p.vowel, clampf(1.2 / sqrt(p.body_size()), 0.6, 1.5))
	S.envelope(out, 0.12, 0.45)
	S.normalize(out, 0.8)
	return out


static func _scream(p: PMPhenotype, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(1.3)
	var out := PackedFloat32Array()
	out.resize(n)
	var voices: int = 1
	if p.has_fx(&"chorus"):
		voices = clampi(p.head_count + p.body_mouths, 2, 3)
	var intervals: PackedFloat32Array = [1.0, 1.19, 1.41]  # accord diminué, dissonant
	for v: int in voices:
		var f0: float = p.pitch_hz * 2.0 * intervals[v]
		var src: PackedFloat32Array = S.voiced(n, f0 * 0.8, f0 * 1.3, 0.03 + p.voice_chaos * 0.08,
				0.05 + p.voice_chaos * 0.3, 0.0, rng)
		var nz: PackedFloat32Array = S.noise(n, rng)
		for i: int in n:
			src[i] += nz[i] * (0.3 + p.rasp * 0.7)
		S.mix_into(out, S.formant(src, (p.vowel + v) % 5, 1.2), 0, 1.0 / float(voices))
	for i: int in n:
		var u: float = float(i) / float(n)
		out[i] *= smoothstep(0.0, 0.08, u) * (1.0 - smoothstep(0.55, 1.0, u)) * (1.0 + 0.3 * sin(u * 60.0))
	S.normalize(out, 0.9)
	return out


static func _clicks(p: PMPhenotype, rng: RandomNumberGenerator, count: int, gap: float) -> PackedFloat32Array:
	var n: int = S.samples(float(count) * gap * 1.6 + 0.1)
	var out := PackedFloat32Array()
	out.resize(n)
	var freq: float = lerpf(1500.0, 4200.0, p.click) / sqrt(p.body_size())
	if p.has_fx(&"creak"):
		freq = lerpf(350.0, 800.0, p.click)
	var at: int = 0
	for c: int in count:
		var burst: PackedFloat32Array = S.noise(S.samples(0.03 if not p.has_fx(&"creak") else 0.12), rng)
		burst = S.svf(burst, freq * rng.randf_range(0.85, 1.15), 18.0, 1)
		S.decay(burst, 0.006 if not p.has_fx(&"creak") else 0.04)
		S.mix_into(out, burst, at, rng.randf_range(0.6, 1.0))
		at += S.samples(gap * rng.randf_range(0.7, 1.5))
	S.normalize(out, 0.7)
	return out


static func _step(p: PMPhenotype, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(0.3)
	var out := PackedFloat32Array()
	out.resize(n)
	var weight: float = clampf(p.body_size() / 2.0, 0.1, 1.2)
	var f0: float = lerpf(130.0, 42.0, clampf(weight, 0.0, 1.0)) * rng.randf_range(0.9, 1.1)
	var ph: float = 0.0
	for i: int in n:
		var u: float = float(i) / float(n)
		ph += f0 * (1.0 - u * 0.5) / float(S.RATE)
		out[i] = sin(ph * TAU) * exp(-u * (14.0 - weight * 6.0))
	var crunch: PackedFloat32Array = S.svf(S.noise(S.samples(0.08), rng), 900.0, 0.8, 0)
	S.decay(crunch, 0.02)
	S.mix_into(out, crunch, 0, 0.5)
	if p.claws > 0.5:
		var tick: PackedFloat32Array = S.svf(S.noise(S.samples(0.015), rng), 3500.0, 12.0, 1)
		S.decay(tick, 0.003)
		S.mix_into(out, tick, S.samples(0.01), 0.8)
	S.normalize(out, 0.5 + weight * 0.4)
	return out


static func _whisper(p: PMPhenotype, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(1.8)
	var out := PackedFloat32Array()
	out.resize(n)
	var syllables: int = 6 + rng.randi_range(0, 4)
	var at: int = 0
	for k: int in syllables:
		var len_s: int = S.samples(rng.randf_range(0.08, 0.2))
		var src: PackedFloat32Array = S.noise(len_s, rng)
		var syl: PackedFloat32Array = S.formant(src, rng.randi_range(0, 4), 1.0)
		if rng.randf() < 0.3:
			syl = S.svf(src, 4500.0, 1.0, 2)  # « s »
		S.envelope(syl, 0.02, 0.05)
		S.mix_into(out, syl, at, 1.0)
		at += len_s + S.samples(rng.randf_range(0.01, 0.08))
		if at >= n:
			break
	S.normalize(out, 0.45)
	return out


static func _giggle(p: PMPhenotype, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(1.1)
	var out := PackedFloat32Array()
	out.resize(n)
	var pulses: int = 5 + rng.randi_range(0, 3)
	for k: int in pulses:
		var len_s: int = S.samples(0.09)
		var f0: float = p.pitch_hz * 2.4 * (1.0 + 0.15 * sin(float(k) * 1.3))
		var src: PackedFloat32Array = S.voiced(len_s, f0 * 1.05, f0 * 0.9, 0.02, 0.05, 0.0, rng)
		var syl: PackedFloat32Array = S.formant(src, 4, 1.3)
		S.envelope(syl, 0.01, 0.05)
		S.mix_into(out, syl, int(float(k) * 0.13 * float(S.RATE)), 1.0)
	S.normalize(out, 0.6)
	return out


static func _slither(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(1.2)
	var out: PackedFloat32Array = S.svf(S.noise(n, rng), 700.0, 0.9, 1)
	for i: int in n:
		var u: float = float(i) / float(n)
		out[i] *= sin(u * PI) * (0.6 + 0.4 * sin(u * 19.0))
	S.normalize(out, 0.4)
	return out
