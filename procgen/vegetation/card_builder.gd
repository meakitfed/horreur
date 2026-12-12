class_name CardBuilder
extends RefCounted
## Accumule des cartes (quads texturés d'un atlas de feuillage) pour une surface de maillage.
## Normales « volume » : mélange de la direction depuis un centre (couronne, touffe) et de la
## normale de la carte, pour un éclairage doux et continu. Sommets : COLOR = (souplesse, occlusion,
## rameau sec, 1) lus par foliage.gdshader.

var verts := PackedVector3Array()
var normals := PackedVector3Array()
var tangents := PackedFloat32Array()
var colors := PackedColorArray()
var uvs := PackedVector2Array()
var indices := PackedInt32Array()


## Carte posée par le milieu de son bord bas `base`, montant selon `up` sur `h` mètres, large de
## `w` selon `side`. rect : zone UV de l'atlas (origine en haut à gauche). flex : souplesse en bas
## et en haut ; center : centre du volume pour les normales (y suit la hauteur du sommet si
## `follow_y`) ; ao : occlusion en bas / en haut ; dead : part de rameau sec.
func add_card(base: Vector3, up: Vector3, side: Vector3, w: float, h: float, rect: Rect2,
		flex: Vector2, center: Vector3, ao: Vector2, dead: float = 0.0, follow_y: bool = true) -> void:
	var face: Vector3 = side.cross(up).normalized()
	var start: int = verts.size()
	var corners: Array[Vector3] = [base - side * w * 0.5, base + side * w * 0.5,
		base + up * h + side * w * 0.5, base + up * h - side * w * 0.5]
	var uv_list: Array[Vector2] = [Vector2(rect.position.x, rect.end.y), rect.end,
		Vector2(rect.end.x, rect.position.y), rect.position]
	for k: int in 4:
		var p: Vector3 = corners[k]
		var top: bool = k >= 2
		var c: Vector3 = center
		if follow_y:
			c.y = p.y
		var radial: Vector3 = p - c
		radial = radial.normalized() if radial.length_squared() > 0.0001 else face
		var n: Vector3 = (radial * 0.75 + face * (0.25 if face.dot(radial) >= 0.0 else -0.25) + Vector3.UP * 0.3).normalized()
		verts.append(p)
		normals.append(n)
		var t: Vector3 = (side - n * n.dot(side)).normalized()
		tangents.append_array([t.x, t.y, t.z, signf(n.cross(t).dot(up)) if n.cross(t).dot(up) != 0.0 else 1.0])
		colors.append(Color(flex.y if top else flex.x, ao.y if top else ao.x, dead, 1.0))
		uvs.append(uv_list[k])
	indices.append_array([start, start + 1, start + 2, start, start + 2, start + 3])


func is_empty() -> bool:
	return verts.is_empty()


## Ajoute la surface au maillage, avec son matériau.
func commit(mesh: ArrayMesh, material: Material) -> void:
	if verts.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TANGENT] = tangents
	arrays[Mesh.ARRAY_COLOR] = colors
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.surface_set_material(mesh.get_surface_count() - 1, material)
