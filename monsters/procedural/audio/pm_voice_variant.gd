class_name PMVoiceVariant
extends RefCounted
## Une variante de la banque : ses couches déjà synthétisées (stems), combinées au moment de jouer
## avec leur gain et leur décalage (PMAudio tire en plus des écarts de hauteur, gain et décalage).

var category: StringName = &""
var index: int = 0
var pitch: float = 1.0
var stems: Array[AudioStreamWAV] = []
var gains: PackedFloat32Array = []
var offsets: PackedFloat32Array = []
## Tampons bruts (seulement si demandé : tests, empreinte spectrale).
var raw: Array[PackedFloat32Array] = []


func add_stem(buf: PackedFloat32Array, gain: float, offset: float, loop: bool, keep_raw: bool) -> void:
	stems.append(PMSynth.to_wav(buf, loop))
	gains.append(gain)
	offsets.append(offset)
	if keep_raw:
		raw.append(buf)


## Durée totale (s) à hauteur 1.
func length() -> float:
	var l: float = 0.0
	for k: int in stems.size():
		l = maxf(l, offsets[k] + stems[k].get_length())
	return l


## Identité de la variante (« growl#2 ») : sert au test « jamais deux fois la même ».
func key() -> String:
	return "%s#%d" % [category, index]
