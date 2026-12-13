class_name PMVoiceSpectrum
extends RefCounted
## Empreinte spectrale grossière (énergie par bandes d'octave, normalisée) : sert à vérifier que
## deux archétypes ne sonnent pas pareil (tests ; plus tard le score qualité).

const BANDS: PackedFloat32Array = [90.0, 180.0, 360.0, 720.0, 1440.0, 2880.0, 5760.0]
const BAND_Q: float = 1.4


static func of_buffer(buf: PackedFloat32Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	out.resize(BANDS.size())
	for b: int in BANDS.size():
		var band: PackedFloat32Array = PMSynth.svf(buf, BANDS[b], BAND_Q, 1)
		var e: float = 0.0
		for s: float in band:
			e += s * s
		out[b] = e
	return out


## Empreinte d'une banque construite avec keep_raw = true (catégories données, toutes variantes).
static func of_bank(bank: Dictionary, categories: Array[StringName]) -> PackedFloat32Array:
	var acc := PackedFloat32Array()
	acc.resize(BANDS.size())
	for cat: StringName in categories:
		if not bank.has(cat):
			continue
		var arr: Array = bank[cat]
		for item: Variant in arr:
			var v: PMVoiceVariant = item as PMVoiceVariant
			for k: int in v.raw.size():
				var e: PackedFloat32Array = of_buffer(v.raw[k])
				for b: int in BANDS.size():
					acc[b] += e[b] * v.gains[k]
	return normalized(acc)


static func normalized(e: PackedFloat32Array) -> PackedFloat32Array:
	var total: float = 1e-9
	for x: float in e:
		total += x
	var out := PackedFloat32Array()
	out.resize(e.size())
	for i: int in e.size():
		out[i] = e[i] / total
	return out


## Distance L1 entre deux empreintes normalisées (0 = identiques, 2 = disjointes).
static func distance(a: PackedFloat32Array, b: PackedFloat32Array) -> float:
	var d: float = 0.0
	for i: int in mini(a.size(), b.size()):
		d += absf(a[i] - b[i])
	return d
