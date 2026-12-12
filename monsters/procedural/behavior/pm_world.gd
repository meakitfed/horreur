class_name PMWorld
extends RefCounted
## Ce que le monde offre aux monstres procéduraux : joueur, lampe, bruits, autres monstres, limites.
## La visionneuse en fournit une version simple ; le jeu en fournira une branchée sur ses systèmes.

## Zone de déplacement (XZ) et hauteur du plafond (0 = pas de plafond praticable).
var bounds: Rect2 = Rect2(-6.0, -6.0, 12.0, 12.0)
var ceiling_height: float = 0.0
var monsters: Array[Node3D] = []
var noise_position: Vector3 = Vector3.ZERO
var noise_time: float = -100.0
var clock: float = 0.0


## Position des yeux du joueur (monde).
func player_eye() -> Vector3:
	return Vector3(0.0, 1.6, 6.0)


## Position du joueur au sol.
func player_ground() -> Vector3:
	var e: Vector3 = player_eye()
	return Vector3(e.x, 0.0, e.z)


## Lampe : 0 (dans le noir) .. 1 (en plein faisceau) au point donné.
func light_exposure(_point: Vector3) -> float:
	return 0.0


func light_origin() -> Vector3:
	return player_eye()


func make_noise(at: Vector3) -> void:
	noise_position = at
	noise_time = clock


## Bruit d'une source extérieure (arme, objet lancé) qui porte à radius m (ici : partout).
func emit_noise(at: Vector3, _radius: float) -> void:
	make_noise(at)


## Âge du dernier bruit (secondes).
func noise_age() -> float:
	return clock - noise_time


func clamp_to_bounds(pos: Vector3, margin: float) -> Vector3:
	var r: Rect2 = bounds.grow(-margin)
	return Vector3(clampf(pos.x, r.position.x, r.end.x), pos.y, clampf(pos.z, r.position.y, r.end.y))


# --------------------------------------------------------------------------- monde réel
# Points d'extension : la visionneuse garde ces versions simples (un joueur, sol plat, boîte) ;
# le jeu (PMGameWorld) les branche sur ses joueurs, son terrain et sa navigation.

## Distance d'attention supplémentaire (le monde du jeu est bien plus grand que la box).
var notice_bonus: float = 0.0
## Vrai si le sol n'est pas plat : les appuis des pattes suivent ground_at().
var uneven_ground: bool = false


## Yeux du joueur le plus pertinent pour un monstre placé en from.
func eye_for(_from: Vector3) -> Vector3:
	return player_eye()


## Pieds de ce joueur.
func ground_for(from: Vector3) -> Vector3:
	var e: Vector3 = eye_for(from)
	return Vector3(e.x, 0.0, e.z)


## Lampe qui éclaire le plus le point donné.
func light_origin_for(_point: Vector3) -> Vector3:
	return light_origin()


## Le dernier bruit porte-t-il jusqu'à ce point ?
func hears_noise(_at: Vector3) -> bool:
	return true


## Point de balade au hasard pour un monstre placé en from.
func pick_wander_point(rng: RandomNumberGenerator, _from: Vector3) -> Vector3:
	var r: Rect2 = bounds.grow(-1.0)
	return Vector3(rng.randf_range(r.position.x, r.end.x), 0.0, rng.randf_range(r.position.y, r.end.y))


## Prochain point de passage pour aller de m vers target (navigation) ; ici : tout droit.
func steer_point(_m: Node3D, target: Vector3) -> Vector3:
	return target


## Position admissible après un déplacement (dans la box, au sol).
func settle(_m: Node3D, pos: Vector3, margin: float) -> Vector3:
	var p: Vector3 = clamp_to_bounds(pos, margin)
	p.y = 0.0
	return p


## Hauteur du sol sous un point (monde).
func ground_at(_pos: Vector3) -> float:
	return 0.0


## Monstre retiré du monde (oubli des caches).
func forget(m: Node3D) -> void:
	monsters.erase(m)
