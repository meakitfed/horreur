extends TestCase
## Catalogue d'assets : chaque entrée se charge, a des dimensions plausibles et des étiquettes
## valides ; le tirage est déterministe ; l'anti-répétition fonctionne.

## Bornes plausibles (mètres) de la plus grande dimension, par catégorie de modèle.
const MODEL_RANGE: Dictionary[StringName, Vector2] = {
	&"light_ceiling": Vector2(0.08, 2.0), &"light_wall": Vector2(0.08, 1.0), &"light_table": Vector2(0.05, 1.2),
	&"light_bulb": Vector2(0.03, 0.3), &"candle": Vector2(0.05, 1.0), &"book": Vector2(0.05, 1.0),
	&"bottle": Vector2(0.05, 0.8), &"tableware": Vector2(0.03, 0.8), &"clock": Vector2(0.03, 2.5),
	&"box": Vector2(0.1, 1.5), &"tool": Vector2(0.05, 3.0), &"toy": Vector2(0.03, 0.8), &"vase": Vector2(0.08, 1.2),
	&"frame": Vector2(0.08, 1.5), &"decor": Vector2(0.03, 1.8), &"furniture_seat": Vector2(0.2, 3.0),
	&"furniture_table": Vector2(0.3, 3.0), &"furniture_storage": Vector2(0.3, 2.6), &"furniture_bed": Vector2(1.2, 2.6),
	&"appliance": Vector2(0.3, 3.0),
}


func run(_tree: SceneTree) -> void:
	var cat: AssetCatalog = AssetCatalog.load_default()
	check(cat != null and cat.entries.size() > 200, "catalogue absent ou trop petit")
	if cat == null:
		return
	_check_entries(cat)
	_check_counts(cat)
	_check_determinism(cat)
	_check_anti_repetition(cat)
	_check_query(cat)


func _check_entries(cat: AssetCatalog) -> void:
	var ids: Dictionary[StringName, bool] = {}
	var prev: String = ""
	for e: AssetEntry in cat.entries:
		check(not ids.has(e.id), "id en double : %s" % e.id)
		ids[e.id] = true
		check(String(e.id) > prev, "entrées non triées par id : %s" % e.id)
		prev = String(e.id)
		check(AssetTags.CATEGORIES.has(e.category), "%s : catégorie inconnue %s" % [e.id, e.category])
		check(AssetTags.CATEGORIES.get(e.category, -1) == e.kind, "%s : kind incohérent avec la catégorie" % e.id)
		check(e.weight > 0.0, "%s : poids nul" % e.id)
		for t: String in e.tags:
			check(AssetTags.is_valid(t), "%s : étiquette invalide « %s »" % [e.id, t])
		check(not e.tag_values("room").is_empty(), "%s : aucune étiquette room:*" % e.id)
		check(not e.tag_values("state").is_empty(), "%s : aucune étiquette state:*" % e.id)
		check(ResourceLoader.exists(e.path), "%s : fichier absent %s" % [e.id, e.path])
		match e.kind:
			AssetEntry.Kind.MODEL:
				_check_model(e)
			AssetEntry.Kind.MATERIAL:
				var m: ORMMaterial3D = e.material() as ORMMaterial3D
				check(m != null and m.albedo_texture != null, "%s : matériau sans albedo" % e.id)
				if m != null:
					check(m.normal_texture != null and m.orm_texture != null, "%s : normal ou ORM manquant" % e.id)
				check(e.size.x >= 0.1 and e.size.x <= 6.0 and e.size.y >= 0.1 and e.size.y <= 6.0,
					"%s : taille de répétition implausible %s" % [e.id, e.size])
				check(not e.tag_values("use").is_empty(), "%s : aucune étiquette use:*" % e.id)
			AssetEntry.Kind.IMAGE:
				var tex: Texture2D = e.texture()
				check(tex != null and maxi(tex.get_width(), tex.get_height()) <= 1024, "%s : image absente ou > 1k" % e.id)
				check(e.size.x >= 0.1 and e.size.x <= 2.5 and e.size.y >= 0.1 and e.size.y <= 2.5,
					"%s : toile implausible %s" % [e.id, e.size])
				if tex != null:
					var ra: float = float(tex.get_width()) / tex.get_height()
					var rb: float = e.size.x / e.size.y
					check(absf(ra / rb - 1.0) < 0.2, "%s : format de l'image différent de la toile" % e.id)


func _check_model(e: AssetEntry) -> void:
	var r: Vector2 = MODEL_RANGE.get(e.category, Vector2(0.02, 4.0))
	var longest: float = e.size[e.size.max_axis_index()]
	check(longest >= r.x and longest <= r.y, "%s : dimensions implausibles %s" % [e.id, e.size])
	check(e.triangles > 0, "%s : aucun triangle" % e.id)
	check(e.triangles <= 50000 or e.has_tag("budget:heavy"), "%s : lourd sans budget:heavy" % e.id)
	check(e.tag_values("place").size() > 0, "%s : aucune étiquette place:*" % e.id)
	var n: Node3D = e.instantiate()
	check(n != null and n.get_child_count() == 1, "%s : instanciation" % e.id)
	if n != null:
		n.free()


func _check_counts(cat: AssetCatalog) -> void:
	for c: StringName in [&"floor_wood", &"wallpaper", &"plaster", &"tile", &"panelling", &"cellar_masonry",
			&"concrete", &"door_wood", &"fabric", &"roof", &"metal_rust", &"carpet", &"damage"]:
		check(cat.query(c).size() >= 5, "catégorie %s : moins de 5 matériaux" % c)
	var p: int = cat.query(&"painting").size()
	check(p >= 30 and p <= 60, "tableaux : %d (attendu 30 à 60)" % p)


func _draw_sequence(cat: AssetCatalog, seed_value: int, n: int, usage: AssetUsage) -> PackedStringArray:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var out := PackedStringArray()
	for i: int in n:
		var e: AssetEntry = cat.pick(rng, &"vase", PackedStringArray(), PackedStringArray(), PackedStringArray(), usage)
		out.append(String(e.id) if e != null else "")
	return out


func _check_determinism(cat: AssetCatalog) -> void:
	var a: PackedStringArray = _draw_sequence(cat, 1234, 40, null)
	var b: PackedStringArray = _draw_sequence(cat, 1234, 40, null)
	var c: PackedStringArray = _draw_sequence(cat, 99, 40, null)
	check(a == b, "tirage non déterministe")
	check(a != c, "deux graines donnent la même suite")
	var ua: PackedStringArray = _draw_sequence(cat, 7, 30, AssetUsage.new(0.2))
	var ub: PackedStringArray = _draw_sequence(cat, 7, 30, AssetUsage.new(0.2))
	check(ua == ub, "tirage avec anti-répétition non déterministe")


func _distinct(seq: PackedStringArray) -> int:
	var d: Dictionary[String, bool] = {}
	for s: String in seq:
		d[s] = true
	return d.size()


func _check_anti_repetition(cat: AssetCatalog) -> void:
	var n_vases: int = cat.query(&"vase").size()
	# Sans pénalité vs avec pénalité : sur n tirages, on couvre plus d'entrées distinctes.
	var total_plain: int = 0
	var total_usage: int = 0
	for s: int in 20:
		total_plain += _distinct(_draw_sequence(cat, s, n_vases, null))
		total_usage += _distinct(_draw_sequence(cat, s, n_vases, AssetUsage.new(0.05)))
	check(total_usage > total_plain, "l'anti-répétition n'augmente pas la variété (%d <= %d)" % [total_usage, total_plain])
	# Pénalité très forte : n tirages consécutifs donnent n entrées toutes différentes.
	check(_distinct(_draw_sequence(cat, 3, n_vases, AssetUsage.new(0.0001))) == n_vases, "pénalité forte : répétition")
	# Portées emboîtées : marquer dans l'enfant pénalise aussi le parent.
	var house := AssetUsage.new(0.5)
	var room: AssetUsage = house.child(0.1)
	room.mark(&"x")
	check(is_equal_approx(house.factor(&"x"), 0.5) and is_equal_approx(room.factor(&"x"), 0.05), "portées emboîtées")
	var room2: AssetUsage = house.child(0.1)
	check(is_equal_approx(room2.factor(&"x"), 0.5), "une autre pièce hérite seulement de la pénalité maison")


func _check_query(cat: AssetCatalog) -> void:
	for e: AssetEntry in cat.query(&"light_ceiling", ["light:emitter"], ["room:cellar"], ["state:ruined"]):
		check(e.has_tag("light:emitter") and (e.has_tag("room:cellar") or e.has_tag("room:any")), "requête : filtre faux")
	check(not cat.query(&"light_ceiling", [], ["room:cellar"]).is_empty(), "requête : aucun plafonnier de cave")
	check(cat.get_entry(cat.entries[0].id) == cat.entries[0], "get_entry")
	var rng := RandomNumberGenerator.new()
	check(cat.pick(rng, &"vase", ["room:nowhere"]) == null, "pick sans candidat doit renvoyer null")
