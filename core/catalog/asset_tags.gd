class_name AssetTags
extends RefCounted
## Vocabulaire des catégories et des étiquettes du catalogue d'assets.
## Une étiquette s'écrit « clé:valeur » (ex. « room:kitchen »). Pour ajouter une valeur ou une clé,
## l'ajouter ici : le test du catalogue refuse toute étiquette absente de ce vocabulaire.

## Catégories par type d'asset.
const CATEGORIES: Dictionary[StringName, AssetEntry.Kind] = {
	# Matériaux PBR (ORMMaterial3D) ; size = taille réelle d'une répétition de la texture, en mètres.
	&"floor_wood": AssetEntry.Kind.MATERIAL,
	&"wallpaper": AssetEntry.Kind.MATERIAL,
	&"plaster": AssetEntry.Kind.MATERIAL,
	&"tile": AssetEntry.Kind.MATERIAL,
	&"panelling": AssetEntry.Kind.MATERIAL,
	&"cellar_masonry": AssetEntry.Kind.MATERIAL,
	&"concrete": AssetEntry.Kind.MATERIAL,
	&"door_wood": AssetEntry.Kind.MATERIAL,
	&"fabric": AssetEntry.Kind.MATERIAL,
	&"roof": AssetEntry.Kind.MATERIAL,
	&"metal_rust": AssetEntry.Kind.MATERIAL,
	&"carpet": AssetEntry.Kind.MATERIAL,
	&"damage": AssetEntry.Kind.MATERIAL,
	# Modèles (scènes glTF) ; size = AABB mesurée après mise à l'échelle.
	&"light_ceiling": AssetEntry.Kind.MODEL,
	&"light_wall": AssetEntry.Kind.MODEL,
	&"light_table": AssetEntry.Kind.MODEL,
	&"light_bulb": AssetEntry.Kind.MODEL,
	&"candle": AssetEntry.Kind.MODEL,
	&"book": AssetEntry.Kind.MODEL,
	&"bottle": AssetEntry.Kind.MODEL,
	&"tableware": AssetEntry.Kind.MODEL,
	&"clock": AssetEntry.Kind.MODEL,
	&"box": AssetEntry.Kind.MODEL,
	&"tool": AssetEntry.Kind.MODEL,
	&"toy": AssetEntry.Kind.MODEL,
	&"vase": AssetEntry.Kind.MODEL,
	&"frame": AssetEntry.Kind.MODEL,
	&"decor": AssetEntry.Kind.MODEL,
	&"furniture_seat": AssetEntry.Kind.MODEL,
	&"furniture_table": AssetEntry.Kind.MODEL,
	&"furniture_storage": AssetEntry.Kind.MODEL,
	&"furniture_bed": AssetEntry.Kind.MODEL,
	&"appliance": AssetEntry.Kind.MODEL,
	# Images ; size = dimensions réelles de la toile (largeur, hauteur), en mètres.
	&"painting": AssetEntry.Kind.IMAGE,
}

## Valeurs permises pour chaque clé d'étiquette.
const VOCAB: Dictionary[String, Array] = {
	# Pièce compatible (any = toutes les pièces intérieures).
	"room": ["any", "living", "dining", "kitchen", "bedroom", "bathroom", "hall", "study", "cellar", "attic", "exterior"],
	"style": ["bourgeois", "modest", "rural", "rustic", "gothic", "industrial"],
	"state": ["clean", "worn", "damaged", "ruined"],
	"era": ["old", "19c", "early20c", "mid20c"],
	"tone": ["light", "mid", "dark"],
	# Matériaux : surface d'emploi.
	"use": ["floor", "wall", "ceiling", "roof", "door", "trim", "curtain", "upholstery", "metal"],
	# Matériaux de dégâts : nature du dégât.
	"damage": ["plaster", "paint", "debris", "wood", "lath"],
	# Modèles : où on les pose (ancre : floor/surface = bas centré, wall = dos centré, ceiling/ceiling_hung = haut centré).
	"place": ["floor", "surface", "wall", "ceiling", "ceiling_hung"],
	# Modèles qui portent une source de lumière (ampoule, flamme).
	"light": ["emitter"],
	# Tableaux.
	"art": ["portrait", "landscape", "still_life", "religious", "genre"],
	"format": ["portrait", "landscape", "square"],
	# Ajoutées par build_catalog : modèle au-delà du budget de triangles.
	"budget": ["heavy"],
}


static func is_valid(tag: String) -> bool:
	var i: int = tag.find(":")
	if i <= 0:
		return false
	var key: String = tag.substr(0, i)
	return VOCAB.has(key) and (VOCAB[key] as Array).has(tag.substr(i + 1))
