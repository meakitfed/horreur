class_name CompanionSound
extends Resource
## Un son de voix d'un compagnon (aboiement, grognement…) : prises, réglages, bruit perçu par les
## monstres, et ce que le corps en montre. Aucune donnée d'état ici (ressource partagée).

## Prises : une au hasard, jamais deux fois la même de suite.
@export var streams: Array[AudioStream] = []
@export_range(-40.0, 12.0) var volume_db: float = 0.0
@export var pitch_min: float = 0.94
@export var pitch_max: float = 1.06
@export var unit_size: float = 6.0
@export var max_distance: float = 50.0
## Rayon (m) où les monstres l'entendent ; 0 : aucun.
@export var noise: float = 0.0
## Prises enchaînées tant qu'on le redemande : durée tenue (s) après chaque demande. 0 : une seule prise.
@export var hold: float = 0.0
## Chevauchement de deux prises enchaînées (s).
@export var overlap: float = 0.12
## Ouverture de la gueule, 0..1.
@export_range(0.0, 1.0) var mouth: float = 0.5
## Geste joué si le compagnon est debout et à l'arrêt, et s'il est assis (&"" : la gueule seule).
@export var clip: StringName = &""
@export var clip_seated: StringName = &""
## Geste étiré à la durée du son.
@export var clip_fits_sound: bool = false
## Instants (s) du geste où une prise est jouée. Vide : une prise tout de suite.
@export var clip_times := PackedFloat32Array()
