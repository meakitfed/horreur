class_name ToyComponent
extends ItemComponent
## Jouet à lancer (clic gauche) : l'objet quitte la main et devient un vrai corps qui rebondit, qu'un
## compagnon peut rapporter. Ni dégâts ni bruit. Le lancer est fait par qui écoute
## SurvivalItems.item_used (companions/_base/care/toy_box.gd).

## Vitesse du lancer (m/s) et élévation ajoutée au regard (m/s vers le haut).
@export var throw_speed: float = 11.0
@export var throw_lift: float = 2.5
@export_group("Corps")
@export var radius: float = 0.034
@export var mass: float = 0.06
@export_range(0.0, 1.0) var bounce: float = 0.6
@export_range(0.0, 1.0) var friction: float = 0.7
## Freinage dans l'air et en roulant (herbe, plancher).
@export var linear_damp: float = 0.25
@export var angular_damp: float = 2.5


## Jouet porté par une pile (null : pas un jouet).
static func of(stack: ItemStack) -> ToyComponent:
	var d: ItemDef = stack.def() if stack != null else null
	return d.component(ToyComponent) as ToyComponent if d != null else null


func use(_items: Node, _peer: int, _slot: int) -> bool:
	return true
