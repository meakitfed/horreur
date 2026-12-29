class_name DirectorEvent
extends Resource
## Événement du directeur (director/defs/<id>.tres + 1 ligne SurvivalRegistry.EVENTS) : quand il
## peut arriver (jour, nuit/jour, conditions, recharge), à quelle fréquence (poids), ce qu'il coûte
## sur le budget d'intensité, et ce qu'il fait (actions).

## GROUP : conditions de groupe, actions centrées sur un joueur vivant tiré au hasard.
## PLAYER : conditions testées joueur par joueur ; l'événement vise un joueur qui les remplit.
enum Target { GROUP, PLAYER }

@export var id: StringName = &""
@export var name: String = ""
## Poids du tirage au jour 1, + weight_per_day par jour au-delà (escalade du mélange).
@export var weight: float = 1.0
@export var weight_per_day: float = 0.0
## Jours où il peut arriver (max_day 0 : sans limite).
@export var min_day: int = 1
@export var max_day: int = 0
## Secondes minimales entre deux déclenchements.
@export var cooldown: float = 120.0
## Au plus N fois par journée de jeu (0 : sans limite).
@export var max_per_night: int = 0
## Coût sur le budget d'intensité (qui croît par jour).
@export var cost: float = 1.0
## Peut arriver soleil levé (jour, crépuscule) ? Sinon seulement la nuit (et à l'aube).
@export var allow_day: bool = false
## Peut arriver la nuit ?
@export var allow_night: bool = true
@export var target: Target = Target.GROUP
## Conditions : `required` (toutes doivent passer) ou bonus de poids (`weight_mul` si elle passe).
@export var conditions: Array[EventCondition] = []
@export var actions: Array[EventAction] = []


## Poids du tirage un jour donné (avant les bonus des conditions).
func weight_on(day: int) -> float:
	return maxf(weight + weight_per_day * float(maxi(day - 1, 0)), 0.0)


## Jour et moment de la journée permis.
func allowed_at(day: int, sun_up: bool) -> bool:
	if day < min_day or (max_day > 0 and day > max_day):
		return false
	return allow_day if sun_up else allow_night


## Poids final pour une cible (null : groupe), 0 si une condition requise échoue.
func weight_for(ctx: DirectorContext, who: Node3D) -> float:
	var w: float = weight_on(ctx.day)
	for c: EventCondition in conditions:
		var ok: bool = c.check(ctx, who)
		if c.required and not ok:
			return 0.0
		if not c.required and ok:
			w *= c.weight_mul
	return w


## Exécute toutes les actions sur la cible (hôte).
func run(ctx: DirectorContext, who: Node3D) -> void:
	for a: EventAction in actions:
		a.run(ctx, who)


## Vrai si une action fait apparaître des monstres procéduraux (événement écarté s'ils sont coupés).
func needs_proc_monsters() -> bool:
	return actions.any(func(a: EventAction) -> bool: return a.needs_proc_monsters())
