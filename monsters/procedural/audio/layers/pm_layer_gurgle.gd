extends PMVoiceLayer
## Gargouillis : bulles (sinus montants brefs) semées dans la durée, plus nombreuses si humide.


func id() -> StringName:
	return &"gurgle"


func render(t: PMVoiceTraits, v: PMVoiceParams, rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(v.duration)
	var out := PackedFloat32Array()
	out.resize(n)
	var count: int = maxi(1, int(v.duration * rng.randf_range(4.0, 10.0) * (0.5 + t.wet)))
	for b: int in count:
		var bubble: PackedFloat32Array = _bubble(rng)
		S.mix_into(out, bubble, rng.randi_range(0, maxi(1, n - bubble.size())), rng.randf_range(0.4, 1.0))
	S.normalize(out, 0.5)
	return out


static func _bubble(rng: RandomNumberGenerator) -> PackedFloat32Array:
	var n: int = S.samples(rng.randf_range(0.03, 0.08))
	var out := PackedFloat32Array()
	out.resize(n)
	var f0: float = rng.randf_range(200.0, 700.0)
	var ph: float = 0.0
	for i: int in n:
		var u: float = float(i) / float(n)
		ph += f0 * (1.0 + u * 1.5) / float(S.RATE)
		out[i] = sin(ph * TAU) * (1.0 - u)
	return out
