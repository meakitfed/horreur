class_name CareEvent
extends Resource
## Événement de soin (ou de brutalité) : tout ce qui change la relation passe par un de ces fichiers.

@export var id: StringName = &""
@export var name: String = ""

@export_group("Effet sur la relation")
@export var affection: float = 0.0
@export var trust: float = 0.0
@export var familiarity: float = 0.0
## Soins récents (0..100), qui comptent dans le score du maître.
@export var care: float = 0.0

@export_group("Répétition")
## Part du gain perdue à chaque répétition (0 : jamais lassé). Les pertes ne s'émoussent pas.
@export_range(0, 1) var fatigue: float = 0.0
## Secondes pour oublier une répétition.
@export var recovery: float = 60.0

@export_group("Suites")
## Effet sur ses besoins (identifiant -> ajout), appliqué par Needs.apply_care.
@export var needs: Dictionary[StringName, float] = {}
## Message court au joueur (vide : aucun).
@export var message: String = ""
