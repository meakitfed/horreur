class_name PMViewerWorld
extends PMWorld
## Monde de la visionneuse : le « joueur » est la caméra, la lampe est sa lampe torche.

var camera: PMViewerCamera


func player_eye() -> Vector3:
	return camera.global_position if camera != null else super.player_eye()


func light_origin() -> Vector3:
	return camera.flashlight.global_position if camera != null else super.light_origin()


## Exposition douce, même calcul que le jeu (PMLightExposure).
func light_exposure(point: Vector3) -> float:
	if camera == null:
		return 0.0
	return PMLightExposure.of_spot(camera.flashlight, point)
