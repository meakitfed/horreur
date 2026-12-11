class_name DecorSupport
extends RefCounted
## Dessus réel d'un meuble : carte des hauteurs (pas de CELL m) des faces tournées vers le haut
## de son maillage, dans le repère d'ancrage du modèle. La boîte englobante d'un meuble ne dit
## pas où est son plateau (dosseret d'une cuisinière, corniche d'une commode) : un objet n'est
## posé que là où le dessus mesuré est plat sous toute son empreinte, à cette hauteur.
## Calculée une fois par modèle (cache partagé par toutes les maisons).

const CELL := 0.025
const NONE := -1.0e9

var origin := Vector2.ZERO
var nx: int = 0
var nz: int = 0
var heights := PackedFloat32Array()

static var _cache: Dictionary = {}


## Carte d'un modèle de mobilier (clé de FurnitureModels), null s'il est inconnu.
static func of(model: StringName) -> DecorSupport:
	if _cache.has(model):
		return _cache[model]
	var info: FurnitureModels.ModelInfo = FurnitureModels.info(model)
	var s: DecorSupport = null
	if info != null:
		s = DecorSupport.new()
		s._build(_soups(FurnitureModels.parts_of(info)), info.aabb)
	_cache[model] = s
	return s


## Calcule les cartes des modèles donnés qui n'en ont pas encore, sur des threads de travail
## (sommets extraits sur le thread principal : les threads ne touchent ni maillage ni serveur de
## rendu), en rendant la main si le contexte le permet. En génération synchrone : calcul direct.
static func prepare(ctx: HouseContext, models: Array[StringName]) -> void:
	var todo: Array[DecorSupport] = []
	var parts: Array = []
	var boxes: Array[AABB] = []
	var keys: Array[StringName] = []
	for m: StringName in models:
		if _cache.has(m):
			continue
		var info: FurnitureModels.ModelInfo = FurnitureModels.info(m)
		if info == null:
			_cache[m] = null
			continue
		if not ctx.is_async():
			of(m)
			continue
		todo.append(DecorSupport.new())
		parts.append(_soups(FurnitureModels.parts_of(info)))
		boxes.append(info.aabb)
		keys.append(m)
		await ctx.step()
	if todo.is_empty():
		return
	var task: int = WorkerThreadPool.add_group_task(func(i: int) -> void: todo[i]._build(parts[i], boxes[i]), todo.size(), -1, true, "Décor : dessus des meubles")
	while not WorkerThreadPool.is_group_task_completed(task):
		await ctx.next_frame()
	WorkerThreadPool.wait_for_group_task_completion(task)
	for i: int in keys.size():
		_cache[keys[i]] = todo[i]


## Hauteur du dessus au point local (x, z) ; NONE si rien.
func height_at(p: Vector2) -> float:
	var i: int = floori((p.x - origin.x) / CELL)
	var j: int = floori((p.y - origin.y) / CELL)
	if i < 0 or j < 0 or i >= nx or j >= nz:
		return NONE
	return heights[j * nx + i]


## Triangles des morceaux, dans le repère d'ancrage : [sommets, indices] par surface.
static func _soups(parts: Array[HouseMeshCache.Part]) -> Array:
	var out: Array = []
	for part: HouseMeshCache.Part in parts:
		var mesh: Mesh = part.mesh
		for si: int in mesh.get_surface_count():
			var arr: Array = mesh.surface_get_arrays(si)
			var verts: PackedVector3Array = part.xf * (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array)
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			out.append([verts, idx])
	return out


func _build(soups: Array, aabb: AABB) -> void:
	origin = Vector2(aabb.position.x, aabb.position.z) - Vector2(CELL, CELL)
	nx = ceili((aabb.size.x + CELL * 2.0) / CELL) + 1
	nz = ceili((aabb.size.z + CELL * 2.0) / CELL) + 1
	heights.resize(nx * nz)
	heights.fill(NONE)
	for soup: Array in soups:
		var verts: PackedVector3Array = soup[0]
		var idx: PackedInt32Array = soup[1]
		var count: int = idx.size() if not idx.is_empty() else verts.size()
		for t: int in range(0, count - 2, 3):
			var a: Vector3 = verts[idx[t] if not idx.is_empty() else t]
			var b: Vector3 = verts[idx[t + 1] if not idx.is_empty() else t + 1]
			var c: Vector3 = verts[idx[t + 2] if not idx.is_empty() else t + 2]
			_raster(a, b, c)


func _raster(a: Vector3, b: Vector3, c: Vector3) -> void:
	var n: Vector3 = (b - a).cross(c - a)
	var nl: float = n.length()
	if nl < 1.0e-9 or absf(n.y) < 0.7 * nl:
		return
	var lo := Vector2(minf(a.x, minf(b.x, c.x)), minf(a.z, minf(b.z, c.z)))
	var hi := Vector2(maxf(a.x, maxf(b.x, c.x)), maxf(a.z, maxf(b.z, c.z)))
	var i0: int = floori((lo.x - origin.x) / CELL)
	var i1: int = floori((hi.x - origin.x) / CELL)
	var j0: int = floori((lo.y - origin.y) / CELL)
	var j1: int = floori((hi.y - origin.y) / CELL)
	if i0 == i1 and j0 == j1:
		# Petit triangle : sa hauteur maximale pour la cellule qui le contient.
		_put(i0, j0, maxf(a.y, maxf(b.y, c.y)))
		return
	var a2 := Vector2(a.x, a.z)
	var v0: Vector2 = Vector2(b.x, b.z) - a2
	var v1: Vector2 = Vector2(c.x, c.z) - a2
	var den: float = v0.x * v1.y - v1.x * v0.y
	if absf(den) < 1.0e-12:
		return
	for j: int in range(maxi(j0, 0), mini(j1, nz - 1) + 1):
		for i: int in range(maxi(i0, 0), mini(i1, nx - 1) + 1):
			var p := Vector2(origin.x + (i + 0.5) * CELL, origin.y + (j + 0.5) * CELL) - a2
			var s: float = (p.x * v1.y - v1.x * p.y) / den
			var t: float = (v0.x * p.y - p.x * v0.y) / den
			if s < -0.02 or t < -0.02 or s + t > 1.02:
				continue
			_put(i, j, a.y + s * (b.y - a.y) + t * (c.y - a.y))


func _put(i: int, j: int, y: float) -> void:
	if i < 0 or j < 0 or i >= nx or j >= nz:
		return
	var k: int = j * nx + i
	if y > heights[k]:
		heights[k] = y
