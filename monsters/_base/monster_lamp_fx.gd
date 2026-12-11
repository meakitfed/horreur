class_name MonsterLampFx
extends Node
## Fait vaciller la lampe torche du joueur quand la créature est proche.
## La lampe est le premier SpotLight3D trouvé sous le joueur (ou `flashlight` si on l'injecte).
## Seul `light_energy` est modulé ; l'énergie d'origine est mémorisée dans la meta
## "monster_base_energy" de la lampe et rétablie quand la créature s'éloigne.

@export var enabled: bool = true
## Distance où le vacillement commence.
@export var far_distance: float = 14.0
## Distance où il est maximal.
@export var near_distance: float = 3.0

var flashlight: SpotLight3D
## Intensité courante 0..1, fixée par le Monster (proximité, état).
var intensity: float = 0.0

var _rng := RandomNumberGenerator.new()
var _dropout: float = 0.0
var _gap: float = 0.0
var _applied: bool = false


func _ready() -> void:
	_rng.randomize()


## Intensité selon la distance, entre near_distance et far_distance.
func intensity_for_distance(distance: float) -> float:
	return clampf((far_distance - distance) / maxf(far_distance - near_distance, 0.01), 0.0, 1.0)


func _process(delta: float) -> void:
	if flashlight == null or not is_instance_valid(flashlight):
		_applied = false
		return
	var base: float = _base_energy()
	if not enabled or intensity <= 0.001:
		if _applied:
			flashlight.light_energy = base
			_applied = false
		return
	_applied = true
	var mult: float = 1.0 - 0.12 * intensity * (0.5 + 0.5 * sin(Time.get_ticks_msec() * 0.031))
	if _dropout > 0.0:
		_dropout -= delta
		mult *= 0.04 if _rng.randf() < 0.7 else 0.4
	else:
		_gap -= delta
		if _gap <= 0.0:
			# Coupures plus fréquentes et plus longues à mesure qu'elle approche.
			_gap = _rng.randf_range(0.15, 1.6) / maxf(intensity * intensity, 0.05)
			_dropout = _rng.randf_range(0.03, 0.09 + 0.18 * intensity)
	flashlight.light_energy = base * mult


func restore() -> void:
	if flashlight != null and is_instance_valid(flashlight) and _applied:
		flashlight.light_energy = _base_energy()
	_applied = false


func _base_energy() -> float:
	if not flashlight.has_meta(&"monster_base_energy"):
		flashlight.set_meta(&"monster_base_energy", flashlight.light_energy)
	var base: float = flashlight.get_meta(&"monster_base_energy")
	return base


func _exit_tree() -> void:
	restore()
