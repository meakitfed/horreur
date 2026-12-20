class_name UndergroundDecorTypes
extends RefCounted
## Registre du décor narratif du souterrain (mine abandonnée à la hâte). Ajouter un archétype :
## une ligne dans _build() (+ une ligne dans docs/CATALOGUE.md, section 6). Les ids d'objets sont
## ceux du catalogue (assets/library/catalog_source.json) ; un id absent est ignoré.
## Plus de détails dans les salles et les culs-de-sac (chances plus fortes), peu dans les galeries.


static var _list: Array[UndergroundDecorType] = []


static func list() -> Array[UndergroundDecorType]:
	if _list.is_empty():
		_list = _build()
	return _list


static func by_id(id: StringName) -> UndergroundDecorType:
	for t: UndergroundDecorType in list():
		if t.id == id:
			return t
	return null


static func _build() -> Array[UndergroundDecorType]:
	var chalk := Color(0.82, 0.8, 0.74, 0.9)
	var soot := Color(0.05, 0.045, 0.04, 0.85)
	var damp := Color(0.12, 0.1, 0.08, 0.8)
	return [
		# Outils lâchés là où l'on creusait.
		UndergroundDecorType.make(&"outils_abandonnes", UndergroundDecorType.Kind.PROP, PackedStringArray(["sledgehammer_01", "rusted_spade_01", "crowbar_01", "hatchet", "wooden_hammer_01", "vintage_hand_drill", "rusted_hacksaw"]),
			{&"room:chambre": 0.8, &"room:front": 0.9, &"dead_end": 0.35, &"gallery": 0.07, &"junction": 0.1}, Vector2i(1, 3), UndergroundDecorType.Pose.LYING),
		UndergroundDecorType.make(&"outils_appuyes", UndergroundDecorType.Kind.PROP, PackedStringArray(["rusted_spade_01", "wooden_broom", "wooden_ladder"]),
			{&"room:front": 0.6, &"room:depot": 0.5, &"room:chambre": 0.3, &"dead_end": 0.15}, Vector2i(1, 1), UndergroundDecorType.Pose.LEAN),
		# Lampes de mineur tombées, éteintes depuis longtemps.
		UndergroundDecorType.make(&"lampes_tombees", UndergroundDecorType.Kind.PROP, PackedStringArray(["lantern_01", "wooden_lantern_01", "vintage_oil_lamp"]),
			{&"room:effondree": 0.8, &"dead_end": 0.4, &"room": 0.3, &"gallery": 0.06, &"entrance": 0.1}, Vector2i(1, 2), UndergroundDecorType.Pose.LYING),
		UndergroundDecorType.make(&"lampe_posee", UndergroundDecorType.Kind.PROP, PackedStringArray(["lantern_01", "wooden_lantern_01"]),
			{&"room:depot": 0.5, &"junction": 0.15, &"room:chambre": 0.3}),
		# Ce qui reste d'une équipe : bidons, boîtes, masque, tabouret.
		UndergroundDecorType.make(&"reste_equipe", UndergroundDecorType.Kind.PROP, PackedStringArray(["can_rusted", "small_oil_can_01", "wine_bottles_01_bordeaux", "folding_wooden_stool", "wooden_stool_01"]),
			{&"room:depot": 0.8, &"room:chambre": 0.5, &"dead_end": 0.3, &"junction": 0.12}, Vector2i(1, 3)),
		UndergroundDecorType.make(&"masque_a_gaz", UndergroundDecorType.Kind.PROP, PackedStringArray(["old_gas_mask"]),
			{&"room:effondree": 0.5, &"dead_end": 0.2, &"room:front": 0.2}, Vector2i(1, 1), UndergroundDecorType.Pose.LYING),
		UndergroundDecorType.make(&"stock_depot", UndergroundDecorType.Kind.PROP, PackedStringArray(["barrel_01", "worn_metal_rack", "steel_frame_shelves_01", "wooden_table_02", "cardboard_box_01", "mousetrap"]),
			{&"room:depot": 1.0, &"dead_end": 0.12}, Vector2i(1, 3)),
		UndergroundDecorType.make(&"wagonnet_renverse", UndergroundDecorType.Kind.CART, PackedStringArray(),
			{&"room:effondree": 0.55, &"room:front": 0.25, &"room:chambre": 0.15}),
		# Inscriptions : décompte des jours, croix de danger, flèches vers la sortie, griffures.
		UndergroundDecorType.make(&"decompte_craie", UndergroundDecorType.Kind.MARK, PackedStringArray(["tally"]), {&"dead_end": 0.45, &"room": 0.35, &"gallery": 0.06}).look(0.55, chalk),
		UndergroundDecorType.make(&"croix_danger", UndergroundDecorType.Kind.MARK, PackedStringArray(["cross", "circle_cross"]), {&"room:effondree": 0.8, &"dead_end": 0.25, &"junction": 0.15}).look(0.6, chalk),
		UndergroundDecorType.make(&"fleche_sortie", UndergroundDecorType.Kind.MARK, PackedStringArray(["arrow"]), {&"junction": 0.55, &"gallery": 0.08}).look(0.5, chalk),
		UndergroundDecorType.make(&"griffures", UndergroundDecorType.Kind.MARK, PackedStringArray(["scratches"]), {&"dead_end": 0.18, &"room:front": 0.15}).look(0.55, soot, Vector2(0.4, 1.4)),
		UndergroundDecorType.make(&"suie_de_lampe", UndergroundDecorType.Kind.STAIN, PackedStringArray(["res://assets/decals/stain_0.png", "res://assets/decals/stain_1.png"]),
			{&"room:depot": 0.5, &"room:chambre": 0.4, &"junction": 0.15}).look(0.7, soot, Vector2(1.9, 2.3)),
		# Humidité : coulures, moisissure, flaques sous les gouttes.
		UndergroundDecorType.make(&"coulures", UndergroundDecorType.Kind.STAIN, PackedStringArray(["res://assets/decals/leak_0.png", "res://assets/decals/leak_1.png", "res://assets/decals/mold_0.png", "res://assets/decals/mold_1.png"]),
			{&"gallery": 0.2, &"dead_end": 0.4, &"room": 0.3, &"entrance": 0.25}, Vector2i(1, 2)).look(1.0, damp, Vector2(0.9, 1.7)),
		UndergroundDecorType.make(&"flaque", UndergroundDecorType.Kind.PUDDLE, PackedStringArray(), {&"gallery": 0.25, &"dead_end": 0.45, &"room": 0.4, &"junction": 0.2, &"entrance": 0.3},
			Vector2i(1, 2), UndergroundDecorType.Pose.UPRIGHT, &"goutte").look(1.1),
		# Toiles : surtout là où personne ne passe plus.
		UndergroundDecorType.make(&"toiles", UndergroundDecorType.Kind.WEB, PackedStringArray(), {&"dead_end": 0.8, &"room": 0.5, &"gallery": 0.25, &"junction": 0.2, &"entrance": 0.3}, Vector2i(1, 3)).look(1.0),
	]
