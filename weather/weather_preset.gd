class_name WeatherPreset
extends Resource
## Un type de météo : toutes les variables réglables, interpolées par WeatherController.
##
## Les valeurs par défaut sont celles de la « nuit claire et froide » (rendu de base du jeu,
## identique à env/environment.tres et main.tscn).
## Ajouter une variable = une ligne `@export_range(...) var ...` ici : elle est interpolée (float,
## Color, Vector2/3) et apparaît toute seule dans le HUD (F1). Seul l'effet qui la lit est à écrire.

static var _names_cache: Array[StringName] = []

@export var display_name: String = "Nuit claire"

@export_group("Précipitations")
## Intensité de la pluie (0 : aucune goutte, 1 : averse maximale).
@export_range(0.0, 1.0, 0.01) var rain_intensity: float = 0.0
## Intensité de la neige / du grésil (s'ajoute à la pluie : les deux à la fois = grésil).
@export_range(0.0, 1.0, 0.01) var snow_intensity: float = 0.0
## Vitesse de chute des gouttes (m/s).
@export_range(3.0, 14.0, 0.1) var rain_fall_speed: float = 9.0
## Longueur visible d'une goutte (traînée de flou de mouvement, m).
@export_range(0.05, 1.2, 0.01) var rain_drop_length: float = 0.45
## Épaisseur d'une goutte (m).
@export_range(0.002, 0.04, 0.001) var rain_drop_width: float = 0.009
## Opacité des gouttes.
@export_range(0.0, 1.0, 0.01) var rain_opacity: float = 0.32
## Éclaboussures au sol (0 : aucune).
@export_range(0.0, 1.0, 0.01) var splash_intensity: float = 0.7
## Rideaux de pluie lointaine (0 : invisibles).
@export_range(0.0, 1.0, 0.01) var rain_curtain_opacity: float = 0.5
## Vitesse de chute des flocons (m/s).
@export_range(0.2, 4.0, 0.05) var snow_fall_speed: float = 1.0
## Taille des flocons (m).
@export_range(0.005, 0.06, 0.001) var snow_flake_size: float = 0.018

@export_group("Vent")
## Vent moyen (m/s) : penche la pluie, emporte la neige.
@export_range(0.0, 25.0, 0.1) var wind_speed: float = 2.0
## Direction vers laquelle souffle le vent, en degrés (0 = +X, 90 = +Z).
@export_range(0.0, 360.0, 1.0) var wind_direction_deg: float = 35.0
## Amplitude des rafales (fraction du vent moyen).
@export_range(0.0, 1.0, 0.01) var wind_gustiness: float = 0.3
## Volume du son de vent (dB) ; -6 = rendu de base.
@export_range(-40.0, 6.0, 0.5) var wind_volume_db: float = -6.0

@export_group("Surfaces")
## Humidité visée des surfaces (sol mouillé). L'humidité réelle la rejoint lentement.
@export_range(0.0, 1.0, 0.01) var wetness: float = 0.0
## Flaques visées (0 : aucune, 1 : sol inondé dans les creux).
@export_range(0.0, 1.0, 0.01) var puddles: float = 0.0

@export_group("Brouillard")
## Brouillard de profondeur (Environment.fog_density).
@export_range(0.0, 0.3, 0.001) var fog_density: float = 0.035
@export var fog_light_color: Color = Color(0.16, 0.2, 0.26)
## Le brouillard couvre le ciel (1 : ciel invisible, couvert).
@export_range(0.0, 1.0, 0.01) var fog_sky_affect: float = 0.85
@export_range(5.0, 300.0, 1.0) var fog_depth_end: float = 60.0
## Brouillard volumétrique (densité).
@export_range(0.0, 0.5, 0.001) var volumetric_density: float = 0.07
@export var volumetric_albedo: Color = Color(0.4, 0.45, 0.52)
@export var volumetric_emission: Color = Color(0.003, 0.004, 0.006)
@export_range(0.0, 4.0, 0.01) var volumetric_emission_energy: float = 1.0
@export_range(-0.9, 0.9, 0.01) var volumetric_anisotropy: float = 0.35
@export_range(5.0, 200.0, 1.0) var volumetric_length: float = 40.0
## Part de la lumière ambiante injectée dans la brume (0 = la brume n'éclaire pas, elle masque).
@export_range(0.0, 1.0, 0.01) var volumetric_ambient_inject: float = 0.0
## Diffusion de la lune dans la brume (DirectionalLight3D.light_volumetric_fog_energy).
@export_range(0.0, 8.0, 0.05) var moon_fog_energy: float = 1.0

@export_group("Ciel et lumière")
## Énergie de la lune (DirectionalLight Moon).
@export_range(0.0, 1.0, 0.005) var moon_energy: float = 0.18
## Énergie du ciel étoilé (nuages : plus sombre).
@export_range(0.0, 1.0, 0.005) var sky_energy: float = 0.22
## Lumière ambiante.
@export_range(0.0, 1.0, 0.005) var ambient_energy: float = 0.18

@export_group("Orage")
## Éclairs par minute (0 : aucun).
@export_range(0.0, 20.0, 0.1) var lightning_per_minute: float = 0.0
## Distance minimale et maximale d'un impact (m) : règle le retard et la force du tonnerre.
@export_range(100.0, 8000.0, 10.0) var lightning_min_distance: float = 400.0
@export_range(100.0, 12000.0, 10.0) var lightning_max_distance: float = 5000.0
## Puissance du flash.
@export_range(0.0, 10.0, 0.05) var lightning_brightness: float = 3.0
## Volume du tonnerre (dB, à 300 m).
@export_range(-30.0, 6.0, 0.5) var thunder_volume_db: float = 0.0

@export_group("Audio")
## Volume du son de pluie à intensité 1 (dB).
@export_range(-40.0, 6.0, 0.5) var rain_volume_db: float = -2.0


## Écrit dans `out` le mélange de `a` (t = 0) et `b` (t = 1). Les nombres, couleurs et vecteurs
## sont interpolés ; le reste (texte...) bascule à mi-chemin. Aucune allocation : appelé à chaque image.
static func blend(out: WeatherPreset, a: WeatherPreset, b: WeatherPreset, t: float) -> void:
	for key: StringName in out.tunable_names():
		var va: Variant = a.get(key)
		var vb: Variant = b.get(key)
		match typeof(va):
			TYPE_FLOAT, TYPE_COLOR, TYPE_VECTOR2, TYPE_VECTOR3:
				out.set(key, lerp(va, vb, t))
			_:
				out.set(key, vb if t > 0.5 else va)


## Copie toutes les variables de `from` dans ce preset.
func copy_from(from: WeatherPreset) -> void:
	for key: StringName in tunable_names():
		set(key, from.get(key))


## Noms des variables réglables (mis en cache : la liste ne change pas pendant le jeu).
func tunable_names() -> Array[StringName]:
	if _names_cache.is_empty():
		for prop: Dictionary in tunable_properties():
			_names_cache.append(prop["name"])
	return _names_cache


## Propriétés exportées par ce script, dans l'ordre (avec les entrées de groupe
## `usage & PROPERTY_USAGE_GROUP` si with_groups). Sert à l'interpolation et au HUD.
func tunable_properties(with_groups: bool = false) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for prop: Dictionary in get_property_list():
		var usage: int = prop["usage"]
		if usage & PROPERTY_USAGE_GROUP:
			if with_groups:
				out.append(prop)
		elif usage & PROPERTY_USAGE_SCRIPT_VARIABLE and usage & PROPERTY_USAGE_EDITOR:
			out.append(prop)
	return out


## Les valeurs sous forme de texte « nom = valeur » (une par ligne), pour le presse-papiers.
func to_text() -> String:
	var lines: PackedStringArray = ["# WeatherPreset « %s »" % display_name]
	for key: StringName in tunable_names():
		lines.append("%s = %s" % [key, var_to_str(get(key))])
	return "\n".join(lines)
