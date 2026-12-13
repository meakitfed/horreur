extends PMVoiceLayer
## Grain : granulation d'une matière source (grains de 20-70 ms, lus à vitesse variable, fenêtre
## de Hann, semés au hasard) : texture organique, voix « cassée ».
## Matière : un échantillon de sample_sources s'il y en a (CC0 transformé, à charger plus tard,
## voir docs/monstres/PLAN.md phase 7), sinon une courte voix à formants synthétisée.

## Tampons mono à PMSynth.RATE, remplis au démarrage par un futur chargeur d'échantillons CC0.
static var sample_sources: Array[PackedFloat32Array] = []

const SOURCE_SECONDS: float = 0.4


func id() -> StringName:
	return &"grain"


func render(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(v.duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var src: PackedFloat32Array = _source(t, v, rng)
	var density: float = rng.randf_range(20.0, 60.0) * t.tempo
	var count: int = maxi(1, int(v.duration * density))
	for g: int in count:
		var len_s: int = S.samples(rng.randf_range(0.02, 0.07))
		var start: int = rng.randi_range(0, maxi(0, src.size() - len_s * 2))
		var piece: PackedFloat32Array = src.slice(start, start + len_s * 2)
		var grain: PackedFloat32Array = S.resample(piece, rng.randf_range(0.6, 1.6))
		var gn: int = mini(grain.size(), len_s)
		grain.resize(gn)
		for i: int in gn:
			grain[i] *= 0.5 - 0.5 * cos(TAU * float(i) / float(maxi(gn - 1, 1)))
		S.mix_into(out, grain, rng.randi_range(0, maxi(0, n - gn)), rng.randf_range(0.3, 1.0))
	S.envelope(out, maxf(v.attack, 0.01), maxf(v.release, 0.02))
	S.normalize(out, 0.6)
	return out


func _source(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator) -> PackedFloat32Array:
	if not sample_sources.is_empty():
		return sample_sources[rng.randi_range(0, sample_sources.size() - 1)]
	var n: int = S.samples(SOURCE_SECONDS)
	var f: float = v.f_mid * rng.randf_range(0.8, 1.25)
	var src: PackedFloat32Array = S.voiced3(n, f, f * 1.1, f * 0.9, 0.03, 0.1 + t.chaos * 0.3, t.sub, rng)
	return S.formant(src, v.vowel_a, t.formant_shift)
