class_name PMViewerWorld
extends PMWorld
## Monde de la visionneuse : le « joueur » est la caméra, la lampe est sa lampe torche.

var camera: PMViewerCamera


func player_eye() -> Vector3:
	return camera.global_position if camera != null else super.player_eye()


func light_origin() -> Vector3:
	return camera.flashlight.global_position if camera != null else super.light_origin()


func light_exposure(point: Vector3) -> float:
	if camera == null or not camera.flashlight.visible:
		return 0.0
	var light: SpotLight3D = camera.flashlight
	var to: Vector3 = point - light.global_position
	var dist: float = to.length()
	if dist < 0.01 or dist > light.spot_range:
		return 0.0
	var axis: Vector3 = -light.global_transform.basis.z
	var angle: float = rad_to_deg(axis.angle_to(to / dist))
	var cone: float = light.spot_angle * 1.3
	if angle > cone:
		return 0.0
	return (1.0 - angle / cone) * clampf(1.2 - dist / light.spot_range, 0.0, 1.0)
