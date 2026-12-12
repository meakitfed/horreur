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


## Âge du dernier bruit (secondes).
func noise_age() -> float:
	return clock - noise_time


func clamp_to_bounds(pos: Vector3, margin: float) -> Vector3:
	var r: Rect2 = bounds.grow(-margin)
	return Vector3(clampf(pos.x, r.position.x, r.end.x), pos.y, clampf(pos.z, r.position.y, r.end.y))
