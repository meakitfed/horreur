class_name WeaponComponent
extends ItemComponent
## Arme : clic gauche avec l'objet en main. Corps à corps (le monstre visé dans le cône, à portée)
## ou lancer (l'objet part en cloche, se brise à l'arrivée). Les monstres ne meurent pas (sauf
## tuning.monsters_killable) : un coup les étourdit, les repousse puis les fait fuir ; le bruit attire
## ceux qui l'entendent (diversion). Résolution chez l'hôte : SurvivalWeapons (« Weapons »).
## Nouvelle arme : un objet (items/defs/weapons/<id>.tres) avec ce composant + 1 ligne ITEMS.

enum Kind { MELEE, THROW }

@export var kind: Kind = Kind.MELEE
@export_group("Coup")
## Portée (m) du corps à corps, depuis les yeux jusqu'à la surface du monstre.
@export var reach: float = 2.0
## Demi-angle du cône de visée (degrés).
@export var cone_degrees: float = 30.0
## Cadence : délai minimal entre deux coups (s).
@export var cooldown: float = 0.8
## Effet sur le monstre touché : étourdi (s), puis fuite (s), recul (m/s).
@export var stun: float = 1.5
@export var flee: float = 3.0
@export var knockback: float = 3.0
## Dégâts, seulement si tuning.monsters_killable.
@export var damage: float = 25.0
@export_group("Bruit")
## Rayon (m) dans lequel les monstres entendent l'impact (0 : silencieux).
@export var noise: float = 12.0
## Rayon (m) du bruit d'un coup dans le vide (0 : silencieux).
@export var miss_noise: float = 0.0
@export var impact_sound: AudioStream
@export var impact_volume_db: float = 0.0
@export var impact_pitch: float = 1.0
@export_group("Usure et lancer")
## Coups avant de casser (0 : inusable). Un objet lancé est toujours consommé.
@export var durability: int = 0
## Vitesse du lancer (m/s) et élévation ajoutée au regard (m/s vers le haut).
@export var throw_speed: float = 13.0
@export var throw_lift: float = 2.5
@export_group("Geste")
## Geste du personnage (CharacterAnimator.GESTURES) joué à l'attaque.
@export var gesture: StringName = &"strike"

const WEAR := "wear"


## Arme portée par une pile (null : pas une arme).
static func of(stack: ItemStack) -> WeaponComponent:
	var d: ItemDef = stack.def() if stack != null else null
	if d == null:
		return null
	for c: ItemComponent in d.components:
		if c is WeaponComponent:
			return c as WeaponComponent
	return null


## Coups déjà portés par cette pile.
static func wear_of(stack: ItemStack) -> int:
	return int(stack.state.get(WEAR, 0)) if stack != null else 0


## Clic gauche arrivé par la demande « use » (sans visée : celle de l'hôte) -> SurvivalWeapons.
func use(items: Node, peer: int, slot: int) -> bool:
	var weapons: Node = items.get_node_or_null(^"../Weapons")
	if weapons == null:
		return false
	weapons.call(&"attack", peer, slot, [])
	return true
