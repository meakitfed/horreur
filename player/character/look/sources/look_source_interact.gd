class_name LookSourceInteract
extends LookSource
## Objet visé par le rayon d'interaction : même règle qu'InteractionRay, refaite ici car un joueur
## distant n'a pas de rayon.

@export_flags_3d_physics var mask: int = 1 | Interactable.LAYER


func points(eye: Vector3, dir: Vector3, who: Node3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var q := PhysicsRayQueryParameters3D.create(eye, eye + dir * reach, mask)
	q.collide_with_areas = true
	var skip: Array[RID] = []
	if who is CollisionObject3D:
		skip.append((who as CollisionObject3D).get_rid())
	for i: int in 6:
		q.exclude = skip
		var hit: Dictionary = who.get_world_3d().direct_space_state.intersect_ray(q)
		if hit.is_empty():
			return out
		if Interactable.of(hit["collider"]) != null:
			out.append((hit["collider"] as Node3D).global_position)
			return out
		# Les zones sans interaction n'arrêtent pas le regard.
		if not hit["collider"] is Area3D:
			return out
		skip.append(hit["rid"])
	return out
