class_name MineLightTuning
extends Resource
## Réglages de l'éclairage allumable des mines (MineLightPlanner). Valeurs dans
## mine_light_tuning.tres.

@export_group("Zones éclairées")
## Chance qu'une zone serve de départ à un circuit, par genre.
@export_range(0.0, 1.0) var room_chance: float = 0.6
@export_range(0.0, 1.0) var junction_chance: float = 0.25
@export_range(0.0, 1.0) var gallery_chance: float = 0.12
@export_range(0.0, 1.0) var dead_end_chance: float = 0.2
## Chance qu'une zone voisine soit câblée sur le même circuit.
@export_range(0.0, 1.0) var wire_chance: float = 0.5
## Zones au plus par circuit, circuits au plus par réseau.
@export var max_zones: int = 3
@export var max_circuits: int = 5
## Au moins un circuit par réseau (dans sa première salle).
@export var at_least_one: bool = true

@export_group("État de l'installation")
## Santé de l'installation (0 ruinée .. 1 saine) tirée par circuit : pèse sur les comportements.
@export var health: Vector2 = Vector2(0.1, 0.6)

@export_group("Limites")
## Sources de lumière au plus par circuit.
@export var max_lights: int = 8
