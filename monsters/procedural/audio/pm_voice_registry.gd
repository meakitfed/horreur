class_name PMVoiceRegistry
extends RefCounted
## Registre des couches de voix. Ajouter une couche : layers/pm_layer_<nom>.gd + 1 ligne ici.

const LAYERS: Array[GDScript] = [
	preload("res://monsters/procedural/audio/layers/pm_layer_voiced.gd"),
	preload("res://monsters/procedural/audio/layers/pm_layer_noise.gd"),
	preload("res://monsters/procedural/audio/layers/pm_layer_transient.gd"),
	preload("res://monsters/procedural/audio/layers/pm_layer_click.gd"),
	preload("res://monsters/procedural/audio/layers/pm_layer_gurgle.gd"),
	preload("res://monsters/procedural/audio/layers/pm_layer_grain.gd"),
]


## Une instance de chaque couche : id -> PMVoiceLayer.
static func make_all() -> Dictionary:
	var out: Dictionary = {}
	for s: GDScript in LAYERS:
		var layer: PMVoiceLayer = s.new() as PMVoiceLayer
		out[layer.id()] = layer
	return out


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in make_all().keys():
		out.append(StringName(str(k)))
	return out
