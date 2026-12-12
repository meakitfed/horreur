class_name EventCondition
extends Resource
## Condition d'un DirectorEvent (script paramétré, souvent inline dans le .tres de l'événement).
## Nouvelle condition : director/conditions/<nom>.gd (`extends EventCondition`, surcharge `test`).

## Vrai : l'événement est impossible si elle échoue. Faux : simple bonus de poids (× weight_mul)
## quand elle passe (« plus probable si… »).
@export var required: bool = true
@export var weight_mul: float = 2.0
## Inverse le résultat (ex. IsNight inversé = soleil levé).
@export var negate: bool = false


## Résultat final (negate appliqué). who : joueur visé (null pour un événement de groupe).
func check(ctx: DirectorContext, who: Node3D) -> bool:
	return test(ctx, who) != negate


## À surcharger.
func test(_ctx: DirectorContext, _who: Node3D) -> bool:
	return true
