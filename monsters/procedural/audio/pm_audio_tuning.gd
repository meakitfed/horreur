class_name PMAudioTuning
extends Resource
## Réglages de la voix des monstres procéduraux (tuning/pm_audio_tuning.tres) : taille de la banque,
## couches par vocalise, rythme et catégories par humeur, limite de voix simultanées, seuils de test.

@export_group("Banque")
## Variantes par catégorie vocale (grognement, cri, râle, cliquetis...). Au moins 2.
@export_range(2, 12) var variants_per_category: int = 4
@export_range(2, 8) var breath_variants: int = 3
@export_range(2, 8) var step_variants: int = 4
## Couches par vocalise (la principale comprise).
@export_range(1, 4) var layers_min: int = 2
@export_range(1, 4) var layers_max: int = 3

@export_group("Jeu")
## Vocalises simultanées, tous monstres confondus (8 monstres en partie).
@export var max_voices: int = 4
## Humeur -> { catégorie -> poids } (clés texte).
@export var mood_weights: Dictionary = {}
## Humeur -> Vector2 (secondes entre deux vocalises, min / max).
@export var mood_interval: Dictionary = {}
@export var default_interval: Vector2 = Vector2(2.5, 7.0)
## Le délai entre vocalises est divisé par (1 + excitation × ce facteur).
@export var excitement_speedup: float = 2.0
## Tirages au moment de jouer (hauteur ±, gain ± dB, décalage ± s).
@export var play_pitch_jitter: float = 0.06
@export var play_gain_jitter_db: float = 2.0
@export var play_offset_jitter: float = 0.04
@export var voice_volume_db: float = -2.0
@export var voice_distance: float = 40.0
@export var click_volume_db: float = -8.0
@export var click_distance: float = 22.0
@export var breath_volume_db: float = -12.0
@export var breath_distance: float = 14.0
@export var step_distance: float = 30.0

@export_group("Tests")
@export var test_sim_seconds: float = 60.0
## Variantes distinctes entendues au minimum sur test_sim_seconds.
@export var test_min_distinct: int = 8
## Distance spectrale moyenne minimale entre deux archétypes (L1 sur l'énergie par bandes, 0..2).
@export var test_spectral_min_distance: float = 0.1


func count_for(category: StringName) -> int:
	if category == &"breath":
		return maxi(breath_variants, 2)
	if category == &"step" or category == &"slither":
		return maxi(step_variants, 2)
	return maxi(variants_per_category, 2)


func weights_for(mood: StringName) -> Dictionary:
	var d: Variant = mood_weights.get(String(mood), mood_weights.get("calm", {}))
	return d if d is Dictionary else {}


func interval_for(mood: StringName) -> Vector2:
	var v: Variant = mood_interval.get(String(mood), default_interval)
	return v if v is Vector2 else default_interval
