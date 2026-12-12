class_name MonsterHit
extends RefCounted
## Coup porté à un monstre (arme d'un joueur, objet lancé...), commun à toutes les familles :
## Monster.apply_hit(hit) (monstres de base) et ProcMonster.apply_hit(hit) (procéduraux).
## Appliqué chez l'hôte (là où tourne le cerveau) ; ce qui se voit suit la synchronisation existante
## des monstres. Le monstre est étourdi `stun` s (recul `knockback`), puis fuit loin d'`origin`
## pendant `flee` s, puis reprend son comportement. Les dégâts sont laissés au jeu (`damage`).

## Groupe de tous les monstres qui acceptent un coup (apply_hit) : l'appelant les y trouve.
const GROUP: StringName = &"monster"

## D'où vient le coup (le monstre fuit à l'opposé).
var origin: Vector3 = Vector3.ZERO
## Sens du coup (recul), monde.
var direction: Vector3 = Vector3.FORWARD
## Temps étourdi (s).
var stun: float = 1.5
## Temps de fuite après l'étourdissement (s ; 0 : reprend aussitôt).
var flee: float = 0.0
## Vitesse de recul donnée par le coup (m/s).
var knockback: float = 0.0
## Dégâts (à la discrétion du jeu ; les monstres n'ont pas de santé).
var damage: float = 0.0
## Auteur du coup (joueur), facultatif.
var attacker: Node3D


static func create(p_origin: Vector3, p_direction: Vector3, p_stun: float, p_flee: float, p_knockback: float) -> MonsterHit:
	var h := MonsterHit.new()
	h.origin = p_origin
	h.direction = p_direction
	h.stun = p_stun
	h.flee = p_flee
	h.knockback = p_knockback
	return h


## Sens horizontal du recul (nul si le coup est vertical).
func push_direction() -> Vector3:
	var d := Vector3(direction.x, 0.0, direction.z)
	return d.normalized() if d.length() > 0.01 else Vector3.ZERO
