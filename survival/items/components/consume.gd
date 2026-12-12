class_name ConsumeComponent
extends ItemComponent
## Objet qui agit en l'avalant : effets ajoutés (souvent écrits directement dans le .tres de
## l'objet, ex. pilules : un + et un −) et effets retirés par tag.

@export var effects: Array[StatusEffect] = []
## Piles ajoutées par effet à chaque prise.
@export var stacks: int = 1
## Effets retirés (tags), ex. &"oreille" pour calmer un acouphène.
@export var removes_tags: Array[StringName] = []


func consumable() -> bool:
	return true


func on_consume(ctx: ConsumeContext) -> void:
	for tag: StringName in removes_tags:
		ctx.remove_effects_tagged(tag)
	for e: StatusEffect in effects:
		ctx.apply_effect(e, stacks)
