class_name PMVoiceLayer
extends RefCounted
## Couche de voix : produit un tampon (durée de la variante) depuis les traits du monstre et les
## paramètres tirés de la variante. Pur : appelé sur le fil de travail de la banque.
## Ajouter une couche : layers/pm_layer_<nom>.gd (dérive PMVoiceLayer) + 1 ligne dans PMVoiceRegistry.

const S := preload("res://monsters/procedural/audio/pm_synth.gd")


## Identifiant (clé des profils et des recettes).
func id() -> StringName:
	return &""


func render(_t: PMVoiceTraits, _v: PMVoiceParams, _rng: RandomNumberGenerator) -> PackedFloat32Array:
	return PackedFloat32Array()
