class_name SandboxDefCage
extends SandboxCage
## Cage d'un monstre de MonsterRegistry, créé par sa MonsterDef comme dans le monde.

var def: MonsterDef
var monster: Monster


func _init(p_def: MonsterDef) -> void:
	def = p_def


func id() -> StringName:
	return def.id


func title() -> String:
	return String(def.id).replace("_", " ").capitalize()


func spawn() -> void:
	remove()
	# Un monstre regarde vers -Z : demi-tour vers la vitre.
	var at := Transform3D(Basis(Vector3.UP, PI), Vector3(0.0, 0.05, -sandbox.tuning.cage_size.y * 0.5))
	monster = def.spawn_under(self, "Monstre", at)
	_apply_sleep()


## La vue est rendue au joueur s'il était saisi.
func remove() -> void:
	if has_monster():
		monster.attack.release()
		remove_child(monster)
		monster.queue_free()
	monster = null


func has_monster() -> bool:
	return is_instance_valid(monster) and not monster.is_queued_for_deletion()


func _apply_sleep() -> void:
	if not has_monster():
		return
	if asleep:
		monster.attack.release()
		monster.stop()
		monster.velocity = Vector3.ZERO
	monster.perception.enabled = not asleep
	monster.perception.set_physics_process(not asleep)
	monster.set_physics_process(not asleep)
