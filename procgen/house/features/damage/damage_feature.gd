extends HouseFeature
## Dégâts : murs arrachés, percés ou effondrés ; planchers aux planches manquantes, troués (on
## tombe au niveau du dessous si le trou est grand), affaissés ou affaiblis (ils cèdent sous le
## joueur) ; plafonds affaissés ou troués ; toits aux tuiles manquantes ou percés (la pluie entre).
## Tirés selon l'état et l'histoire de la maison, et cohérents entre eux : sous un trou du toit,
## le plafond est percé, le sol est mouillé (zone &"sky"), le plancher pourrit et peut céder ou
## se percer, et l'eau continue aux niveaux inférieurs (DamagePlanner.water).
##
## Passes : plan() place les dégâts (DamagePlanner) et modifie les données avant la géométrie
## (trous des régions de sol / plafond / toit, brèches des murs, réservations, zones mouillées) ;
## build() crée ce qui est permanent (collisions, gardes des petits trous, planchers affaiblis,
## surfaces qui remplacent celles retirées, toits) ; build_detail() le visuel streamé (bords
## éclatés, solives et lattes cassées, gravats, flaques sous le ciel, taches).
## Données publiées : ctx.data(&"damage") (DamageData) ; zones mouillées dans ctx.wet_zones.
##
## Étendre (1 fichier + 1 ligne) :
## - nouvelle variante : un .tres DamageArchetype dans archetypes/damage/ (copier un voisin,
##   changer réglages et poids) + son chemin dans DamageRegistry.ARCHETYPES ;
## - nouveau comportement : un script kinds/<nom>.gd (extends DamageKind : plan, apply, build,
##   detail) référencé par le champ implementation de son .tres.
## Seuils de jeu : trou ouvert >= 0,95 m de côté (capsule du joueur de 0,32 m de rayon), petit trou
## <= 0,6 m bloqué par une collision basse ; jamais dans la cage d'escalier ni le dégagement d'une
## porte ; les portes de chaque pièce restent reliées. La créature évite trous et planchers
## affaiblis (rien à cuire dans le navmesh / obstacle), traverse les brèches au ras du sol.

const INTERIOR_VISIBLE := 60.0
const DETAIL_VISIBLE := 45.0
const DECALS_VISIBLE := 40.0
const WET_SHADER := preload("res://procgen/house/features/damage/shaders/wet_patch.gdshader")

static var _wet_mat: ShaderMaterial


func id() -> StringName:
	return &"damage"


func plan(ctx: HouseContext) -> void:
	var planner := DamagePlanner.new(ctx)
	await planner.run()
	ctx.publish(&"damage", planner.data)


func build(ctx: HouseContext, out: Node3D) -> void:
	var data: DamageData = ctx.data(&"damage") as DamageData
	if data == null:
		return
	var o := DamageKind.Out.new()
	o.root = out
	for s: DamageSite in data.sites:
		s.kind.build(ctx, s, o)
		await ctx.step()
	await HouseMeshBatch.bake_many([o.interior, o.exterior] as Array[HouseMeshBatch], ctx)
	HouseMeshBatch.add_instance(out, "Interior", o.interior, true, INTERIOR_VISIBLE)
	HouseMeshBatch.add_instance(out, "Exterior", o.exterior, true, 0.0)


func build_detail(ctx: HouseContext, out: Node3D) -> void:
	var data: DamageData = ctx.data(&"damage") as DamageData
	if data == null or data.sites.is_empty():
		return
	var o := DamageKind.Out.new()
	o.root = out
	for s: DamageSite in data.sites:
		s.kind.detail(ctx, s, o)
		await ctx.step()
	await HouseMeshBatch.bake_many([o.interior, o.exterior] as Array[HouseMeshBatch], ctx)
	HouseMeshBatch.add_instance(out, "Debris", o.interior, true, DETAIL_VISIBLE)
	HouseMeshBatch.add_instance(out, "DebrisExterior", o.exterior, true, DETAIL_VISIBLE)
	for i: int in o.decals.size():
		var d: Array = o.decals[i]
		var decal := Decal.new()
		decal.name = "Stain%d" % i
		decal.texture_albedo = load(str(d[0])) as Texture2D
		decal.transform = d[1]
		decal.size = d[2]
		decal.modulate = Color(1, 1, 1, float(d[3]))
		decal.cull_mask = 1
		decal.distance_fade_enabled = true
		decal.distance_fade_begin = DECALS_VISIBLE - 8.0
		decal.distance_fade_length = 8.0
		out.add_child(decal)
	# Sol mouillé là où la pluie tombe vraiment (sous un trou du toit, et plus bas si le plancher
	# est percé).
	for i: int in data.sky.size():
		var z: WetZone = data.sky[i]
		var fp: FloorPlan = ctx.plan.levels[z.level]
		var plane := PlaneMesh.new()
		plane.size = z.rect.size + Vector2(0.5, 0.5)
		var mi := MeshInstance3D.new()
		mi.name = "WetPatch%d" % i
		mi.mesh = plane
		mi.material_override = wet_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_instance_shader_parameter(&"strength", z.strength)
		mi.position = Vector3(z.rect.get_center().x, fp.floor_y + 0.005, z.rect.get_center().y)
		mi.visibility_range_end = DETAIL_VISIBLE
		out.add_child(mi)


static func wet_material() -> ShaderMaterial:
	if _wet_mat == null:
		_wet_mat = ShaderMaterial.new()
		_wet_mat.shader = WET_SHADER
	return _wet_mat
