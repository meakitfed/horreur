class_name ItemComponent
extends Resource
## Composant d'un objet (ItemDef.components) : un objet = n'importe quelle combinaison de composants.
## Nouveau composant : components/<nom>.gd (extends ItemComponent), référencé dans les .tres d'objets.
## Toutes les méthodes sont appelées chez l'hôte.


## État initial d'une pile qui vient d'être créée (butin : rng tiré de la graine ; sinon rng de l'hôte).
## Ex. : maladies portées par un aliment (FoodComponent).
func init_state(_stack: ItemStack, _rng: RandomNumberGenerator) -> void:
	pass


## Utilisation (clic gauche) par le joueur du pair peer de la pile de l'emplacement slot ;
## items : le SurvivalItems (typé Node : SurvivalItems dépend du registre, qui précharge les objets).
## Vrai si le composant l'a prise en charge (les suivants ne sont alors pas appelés).
func use(_items: Node, _peer: int, _slot: int) -> bool:
	return false


## Vrai si l'objet s'avale (manger / boire / injecter) : le clic gauche lance alors l'ingestion
## (SurvivalFood : durée courte, interruptible) puis on_consume de chaque composant.
func consumable() -> bool:
	return false


## Un exemplaire de l'objet vient d'être consommé (ctx.stack : cet exemplaire et son état).
func on_consume(_ctx: ConsumeContext) -> void:
	pass
