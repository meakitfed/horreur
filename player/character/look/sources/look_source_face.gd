class_name LookSourceFace
extends LookSource
## Visage des coéquipiers, seulement s'il est vraiment en vue (aucun mur entre les deux).

## Couches qui cachent la vue.
@export_flags_3d_physics var blockers: int = 1


func points(eye: Vector3, _dir: Vector3, who: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	for n: Node in who.get_tree().get_nodes_in_group(&"player"):
		var head: Node3D = n.get_node_or_null(^"Head") as Node3D
		if n == who or head == null or eye.distance_to(head.global_position) > reach:
			continue
		var q := PhysicsRayQueryParameters3D.create(eye, head.global_position, blockers)
		var skip: Array[RID] = []
		for body: Node in [who, n]:
			if body is CollisionObject3D:
				skip.append((body as CollisionObject3D).get_rid())
		q.exclude = skip
		if who.get_world_3d().direct_space_state.intersect_ray(q).is_empty():
			out.append(head.global_position)
	return out
