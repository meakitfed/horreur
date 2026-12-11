class_name FurnitureModels
extends RefCounted
## Modèles de mobilier : ceux d'origine (assets/models, clés courtes) et toute entrée MODEL du
## catalogue (par son id). Boîte englobante dans le repère d'ancrage, collision, plateau.

## Clé -> [dossier/fichier glTF, échelle, solide].
const LEGACY: Dictionary = {
	&"table": ["WoodenTable_01", 1.0, true],
	&"chair": ["WoodenChair_01", 0.55, true],
	&"rocking": ["Rockingchair_01", 1.0, true],
	&"bookshelf": ["wooden_bookshelf_worn", 1.0, true],
	&"crate1": ["wooden_crate_01", 1.0, true],
	&"crate2": ["wooden_crate_02", 1.0, true],
	&"bucket": ["wooden_bucket_01", 1.0, false],
	&"wheel": ["rusted_wheel_rim_01", 1.0, false],
	&"bed_iron": ["old_bed_frame", 1.0, true],
	&"bed_gothic": ["GothicBed_01", 1.0, true],
	&"nightstand": ["painted_wooden_nightstand", 1.0, true],
	&"stove": ["electric_stove", 1.0, true],
	&"cabinet": ["painted_wooden_cabinet", 1.0, true],
	&"drawers": ["drawer_cabinet", 1.0, true],
	&"sofa": ["sofa_02", 1.0, true],
	&"mirror": ["ornate_mirror_01", 1.0, false],
}
## Modèles d'origine dont le dessus est un plateau (petits objets du décor).
const LEGACY_SURFACES: Array[StringName] = [&"table", &"nightstand", &"drawers", &"cabinet", &"stove", &"crate1", &"crate2"]
## Catégories du catalogue dont le dessus est un plateau.
const CATALOG_SURFACES: Array[StringName] = [&"furniture_table", &"furniture_storage"]


class ModelInfo:
	var key: StringName
	var path: String = ""
	var parts: PackedStringArray = PackedStringArray()
	## Repère de la scène -> repère d'ancrage (échelle, décalage).
	var root_xf := Transform3D.IDENTITY
	## Boîte englobante dans le repère d'ancrage.
	var aabb := AABB()
	var solid: bool = true
	var surface: bool = false


static var _infos: Dictionary = {}


## Description d'un modèle (null s'il est inconnu).
static func info(key: StringName) -> ModelInfo:
	if _infos.has(key):
		return _infos[key]
	var mi: ModelInfo = null
	if key == &"tub":
		mi = _tub()
	elif LEGACY.has(key):
		var m: Array = LEGACY[key]
		var file: String = m[0]
		mi = ModelInfo.new()
		mi.key = key
		mi.path = "res://assets/models/%s/%s.gltf" % [file, file]
		var s: float = m[1]
		mi.root_xf = Transform3D(Basis.from_scale(Vector3.ONE * s), Vector3.ZERO)
		mi.solid = m[2]
		mi.surface = LEGACY_SURFACES.has(key)
		var box := AABB()
		var first: bool = true
		for p: HouseMeshCache.Part in parts_of(mi):
			var b: AABB = p.xf * p.mesh.get_aabb()
			box = b if first else box.merge(b)
			first = false
		mi.aabb = box
	else:
		var e: AssetEntry = AssetCatalog.load_default().get_entry(key)
		if e != null and e.kind == AssetEntry.Kind.MODEL:
			mi = ModelInfo.new()
			mi.key = key
			mi.path = e.path
			mi.parts = e.parts
			mi.root_xf = Transform3D(Basis.from_scale(Vector3.ONE * e.scale), e.offset * e.scale)
			mi.aabb = AABB(Vector3(-e.size.x * 0.5, 0.0, -e.size.z * 0.5), e.size)
			mi.solid = e.collision != AssetEntry.Collision.NONE
			mi.surface = CATALOG_SURFACES.has(e.category) and e.has_tag("place:floor")
	_infos[key] = mi
	return mi


static func parts_of(mi: ModelInfo) -> Array[HouseMeshCache.Part]:
	if mi.key == &"tub" and not HouseMeshCache.has(&"tub"):
		_make_tub_parts()
	return HouseMeshCache.parts(mi.key, mi.path, mi.parts, mi.root_xf)


static func _tub() -> ModelInfo:
	var mi := ModelInfo.new()
	mi.key = &"tub"
	mi.aabb = AABB(Vector3(-0.8, 0.0, -0.36), Vector3(1.6, 0.6, 0.72))
	mi.solid = true
	return mi


## Baignoire en émail sale : cuve en boîtes, quatre pieds, eau croupie au fond (maillage partagé).
static func _make_tub_parts() -> void:
	var enamel := StandardMaterial3D.new()
	enamel.albedo_color = Color(0.62, 0.61, 0.56)
	enamel.roughness = 0.35
	var water := StandardMaterial3D.new()
	water.albedo_color = Color(0.09, 0.08, 0.05)
	water.roughness = 0.05
	var batch := HouseMeshBatch.new()
	var l: float = 1.6
	var w: float = 0.72
	var h: float = 0.6
	var t: float = 0.07
	var foot: float = 0.1
	batch.box(enamel, Vector3(-l * 0.5, foot, -w * 0.5), Vector3(l * 0.5, foot + 0.08, w * 0.5))
	batch.box(enamel, Vector3(-l * 0.5, foot, -w * 0.5), Vector3(l * 0.5, h, -w * 0.5 + t))
	batch.box(enamel, Vector3(-l * 0.5, foot, w * 0.5 - t), Vector3(l * 0.5, h, w * 0.5))
	batch.box(enamel, Vector3(-l * 0.5, foot, -w * 0.5 + t), Vector3(-l * 0.5 + t, h, w * 0.5 - t))
	batch.box(enamel, Vector3(l * 0.5 - t, foot, -w * 0.5 + t), Vector3(l * 0.5, h, w * 0.5 - t))
	for fx: float in [-1.0, 1.0]:
		for fz: float in [-1.0, 1.0]:
			var c := Vector3(fx * (l * 0.5 - 0.12), 0.0, fz * (w * 0.5 - 0.1))
			batch.box(enamel, c + Vector3(-0.05, 0.0, -0.05), c + Vector3(0.05, foot, 0.05))
	batch.box(water, Vector3(-l * 0.5 + t, foot + 0.08, -w * 0.5 + t), Vector3(l * 0.5 - t, foot + 0.12, w * 0.5 - t))
	var p := HouseMeshCache.Part.new()
	p.mesh = batch.commit()
	HouseMeshCache.register(&"tub", [p] as Array[HouseMeshCache.Part])
