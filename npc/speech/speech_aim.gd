class_name SpeechAim
extends RefCounted
## Ce que vise le joueur qui parle : point et corps touchés par le rayon de sa caméra. Le chemin envoyé
## est relatif à la scène de partie, et l'hôte refuse tout ce qui n'est pas dessous.

const MAX_PATH: int = 256


## {point: Vector3 (INF si rien), path: String} depuis la caméra du joueur local.
static func from_camera(player: Node3D, reach: float, scene: Node) -> Dictionary[StringName, Variant]:
	var out: Dictionary[StringName, Variant] = {&"point": Vector3.INF, &"path": ""}
	var cam: Camera3D = player.get_node_or_null(^"Head/Camera3D") as Camera3D
	if cam == null:
		cam = player.get_viewport().get_camera_3d()
	if cam == null:
		return out
	var from: Vector3 = cam.global_position
	var q := PhysicsRayQueryParameters3D.create(from, from - cam.global_basis.z * reach)
	if player is CollisionObject3D:
		q.exclude = [(player as CollisionObject3D).get_rid()]
	var hit: Dictionary = player.get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return out
	out[&"point"] = hit[&"position"]
	var body: Node = hit[&"collider"] as Node
	if body != null and scene != null and scene.is_ancestor_of(body):
		var path: String = String(scene.get_path_to(body))
		out[&"path"] = path if path.length() <= MAX_PATH else ""
	return out


## Hôte : chemin absolu du corps visé, vide s'il n'existe pas ou sort de la scène.
static func checked_path(scene: Node, path: String) -> NodePath:
	if scene == null or path.is_empty() or path.length() > MAX_PATH or path.begins_with("/") or path.contains("..") or path.contains(":"):
		return NodePath()
	var n: Node = scene.get_node_or_null(NodePath(path))
	return n.get_path() if n is Node3D and scene.is_ancestor_of(n) else NodePath()
