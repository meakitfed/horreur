class_name DiseaseStage
extends Resource
## Un stade d'une maladie (DiseaseDef.stages) : durée et effets sur le malade pendant ce stade.
## Les modificateurs sont ceux des effets (StatModifier) : un stade est appliqué comme un effet
## (StatusEffect) d'id « <maladie>/<n° du stade> », tags [maladie, <id de la maladie>].

@export var name: String = ""
## Durée du stade (s).
@export var duration: float = 60.0
@export var modifiers: Array[StatModifier] = []
## Montée et descente progressives des symptômes (s).
@export var ramp_in: float = 5.0
@export var ramp_out: float = 5.0
## Couleur de la teinte (si un modificateur vision_tint est présent).
@export var tint_color: Color = Color(1.0, 1.0, 1.0)
