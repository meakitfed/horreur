class_name GripShape
extends RefCounted
## Forme simplifiée d'un objet tenu (distance signée) : cylindre, sphère ou boîte, lue dans son
## maillage. Sert à poser la paume à la surface et à arrêter les doigts dessus.

enum Kind { BOX, CYLINDER, SPHERE }

var kind: Kind = Kind.BOX
var center := Vector3.ZERO
var size := Vector3(0.1, 0.1, 0.1)
var top: float = 0.0
var bottom: float = 0.0


static func cylinder(radius: float, height: float) -> GripShape:
	var s := GripShape.new()
	s.kind = Kind.CYLINDER
	s.size = Vector3(radius * 2.0, height, radius * 2.0)
	s.top = radius
	s.bottom = radius
	return s


## Forme d'un visuel (nœud, éventuellement une scène entière : boîte englobante), à l'échelle k.
static func of(visual: Node3D, k: float = 1.0) -> GripShape:
	var s := GripShape.new()
	var mi: MeshInstance3D = visual as MeshInstance3D
	if mi != null and mi.mesh != null and mi.get_child_count() == 0:
		var a: AABB = mi.mesh.get_aabb()
		s.center = a.get_center() * k
		s.size = a.size * k
		if mi.mesh is CylinderMesh:
			s.kind = Kind.CYLINDER
			s.top = (mi.mesh as CylinderMesh).top_radius * k
			s.bottom = (mi.mesh as CylinderMesh).bottom_radius * k
		elif mi.mesh is SphereMesh:
			s.kind = Kind.SPHERE
		return s
	var box := AABB()
	var first: bool = true
	for pair: Array in _meshes(visual, Transform3D.IDENTITY):
		var b: AABB = (pair[1] as Transform3D) * (pair[0] as MeshInstance3D).mesh.get_aabb()
		box = b if first else box.merge(b)
		first = false
	if not first:
		s.center = box.get_center() * k
		s.size = box.size * k
	return s


static func _meshes(n: Node, xf: Transform3D) -> Array[Array]:
	var out: Array[Array] = []
	if n is MeshInstance3D and (n as MeshInstance3D).mesh != null:
		out.append([n, xf])
	for c: Node in n.get_children():
		out.append_array(_meshes(c, xf * (c as Node3D).transform if c is Node3D else xf))
	return out


## Distance signée (m) d'un point à la surface (négative : dedans).
func distance(point: Vector3) -> float:
	var p: Vector3 = point - center
	var q: Vector3
	match kind:
		Kind.SPHERE:
			return p.length() - size.x * 0.5
		Kind.CYLINDER:
			var r: float = lerpf(bottom, top, clampf(p.y / maxf(size.y, 0.001) + 0.5, 0.0, 1.0))
			q = Vector3(Vector2(p.x, p.z).length() - r, absf(p.y) - size.y * 0.5, -1.0)
		_:
			q = p.abs() - size * 0.5
	return minf(maxf(q.x, maxf(q.y, q.z)), 0.0) + q.max(Vector3.ZERO).length()


## Distance de point à la surface dans la direction dir (point à l'intérieur).
func depth(point: Vector3, dir: Vector3) -> float:
	var near: float = 0.0
	var far: float = size.length() + 0.01
	for i: int in 24:
		var mid: float = (near + far) * 0.5
		if distance(point + dir * mid) < 0.0:
			near = mid
		else:
			far = mid
	return near
