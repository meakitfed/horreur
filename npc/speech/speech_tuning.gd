class_name SpeechTuning
extends Resource
## Réglages de la parole (speech_tuning.tres). Distances en mètres, durées en secondes.

@export_group("Portée")
@export var voice_radius: float = 16.0
@export var text_radius: float = 16.0
## Multiplicateur d'une phrase dite fort (« ! » ou majuscules).
@export var loud_multiplier: float = 1.8
@export var whistle_radius: float = 90.0

@export_group("Bruit perçu par les monstres (rayon, 0 : aucun)")
@export var talk_noise: float = 0.0
@export var loud_noise: float = 14.0
@export var whistle_noise: float = 45.0

@export_group("Limites par joueur")
@export var max_chars: int = 160
## Phrases d'affilée permises, puis une toutes les `refill_seconds`.
@export var burst: int = 4
@export var refill_seconds: float = 0.8
@export var whistle_interval: float = 1.2
## Indulgence de l'hôte (les paquets n'arrivent pas à intervalle régulier) : délais multipliés par ça, et phrases
## d'affilée en plus. Le joueur local garde la limite stricte.
@export_range(0.1, 1.0) var host_slack: float = 0.75
@export var host_extra_burst: int = 1

@export_group("Vie privée")
## Le texte d'une phrase apparaît ce temps (ms) après son début : micro ouvert depuis lors, elle peut partir.
@export var phrase_lead_ms: int = 1500

@export_group("Visée")
@export var aim_range: float = 60.0
## Écart toléré entre la position du joueur chez lui et chez l'hôte.
@export var aim_margin: float = 3.0

@export_group("Sifflet : son")
@export var whistle_volume_db: float = 4.0
@export var whistle_unit_size: float = 14.0

@export_group("Saisie")
## Durée d'affichage de ce que le joueur vient de taper.
@export var echo_seconds: float = 2.5
@export var echo_fade_seconds: float = 0.6

@export_group("Journal")
## Note sur cette machine seulement les phrases dites à un PNJ et incomprises (MisheardLog) ; jamais envoyé.
@export var log_misheard: bool = true
@export var misheard_path: String = "user://phrases_incomprises.txt"
@export var misheard_max_lines: int = 300
