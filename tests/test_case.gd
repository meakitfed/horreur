class_name TestCase
extends RefCounted
## Base des tests : surcharger run() et signaler les échecs avec check().

var failures := PackedStringArray()


## Corps du test ; peut attendre des images (await tree.process_frame / physics_frame).
func run(_tree: SceneTree) -> void:
	pass


func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)


static func physics_frames(tree: SceneTree, n: int) -> void:
	for i: int in n:
		await tree.physics_frame


## Attend condition en temps réel (pas en images : sans affichage, --fixed-fps enchaîne les images
## bien plus vite que 120 par seconde). Pour ce qui avance en tâche de fond, comme la mise à jour
## de la carte de navigation.
static func wait_real(tree: SceneTree, condition: Callable, seconds: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		if condition.call():
			return true
		await tree.physics_frame
	return condition.call()
