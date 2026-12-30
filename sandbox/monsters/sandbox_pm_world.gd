class_name SandboxPMWorld
extends PMGameWorld
## Monde des monstres procéduraux qui sait en garder dans une cage : ils n'ont pas de collision.

## Monstre -> intérieur de sa cage (x, z).
var cages: Dictionary[Node3D, Rect2] = {}


func settle(m: Node3D, pos: Vector3, margin: float) -> Vector3:
	if cages.has(m):
		var r: Rect2 = cages[m]
		var keep: float = minf(margin + 0.2, minf(r.size.x, r.size.y) * 0.45)
		r = r.grow(-keep)
		pos.x = clampf(pos.x, r.position.x, r.end.x)
		pos.z = clampf(pos.z, r.position.y, r.end.y)
	return super(m, pos, margin)


func forget(m: Node3D) -> void:
	super(m)
	cages.erase(m)
