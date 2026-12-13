class_name PMSkinPreset
extends Resource
## Une matière de peau des monstres procéduraux (phase 5 du plan) : un fichier .tres par matière,
## nommé comme son identifiant (PMArchetype.SKIN_IDS : pale, raw, bark, mold...). Le shader
## pm_skin.gdshader n'a plus de cas par matière : il combine des couches génériques (bosses,
## cellules/pores, sillons, craquelures, plaques, coulures) dont les poids viennent d'ici.
## Les noms des propriétés exportées sont ceux des uniformes du shader (voir SHADER_PARAMS).

## Propriétés recopiées telles quelles dans les uniformes du même nom.
const SHADER_PARAMS: PackedStringArray = [
	"saturation", "ramp_low", "ramp_high", "ramp_contrast", "relief_tone",
	"roughness", "roughness_wet", "specular", "specular_wet",
	"wet_base", "wet_cavity", "wet_blood", "wet_crease",
	"sss_strength", "sss_translucency", "transmission", "transmission_color",
	"cavity_strength", "cavity_color", "cavity_ao", "cavity_light_affect", "micro_cavity",
	"relief_freq", "relief_bumps", "relief_cells", "relief_pores", "cell_freq", "cell_edge_width",
	"pore_size", "pore_darken",
	"groove_strength", "groove_freq", "groove_axis", "groove_warp", "groove_warp_freq",
	"groove_sharpness", "groove_darken",
	"crack_strength", "crack_freq", "crack_width", "crack_darken", "crack_emission",
	"patch_strength", "patch_color", "patch_freq", "patch_relief", "patch_roughness",
	"drip_strength", "drip_freq", "drip_lighten",
	"keratin_tint", "keratin_roughness", "keratin_relief", "cloth_roughness",
	"detail_tex_scale", "detail_tex_strength",
]
## Profondeur de relief maximale admise (mètres, avant l'échelle du monstre).
const MAX_RELIEF_DEPTH: float = 0.02

## Identifiant stable (= nom du fichier, = entrée de PMArchetype.SKIN_IDS).
@export var id: StringName = &"pale"
@export var display_name: String = "peau pâle"

## Couleurs de la matière (transmission, cavité, craquelures, plaques, kératine) : valeurs
## linéaires passées telles quelles au shader (pas de conversion sRGB).
@export_group("Albédo")
## Saturation de la teinte de sommet (1 = inchangée ; < 1 = palette désaturée).
@export_range(0.0, 1.5) var saturation: float = 0.85
## Rampe d'albédo : multiplicateurs de la teinte aux creux et aux bosses du bruit de base.
@export_range(0.0, 2.0) var ramp_low: float = 0.7
@export_range(0.0, 2.0) var ramp_high: float = 1.1
## Contraste du bruit de base sur la rampe.
@export_range(0.0, 3.0) var ramp_contrast: float = 1.0
## Part du relief dans la rampe (les bosses plus claires, les creux plus sombres).
@export_range(0.0, 2.0) var relief_tone: float = 0.4

@export_group("Surface")
## Rugosité sèche et mouillée (la rugosité plancher anti-scintillement de PMLightTuning s'applique en plus).
@export_range(0.0, 1.0) var roughness: float = 0.6
@export_range(0.0, 1.0) var roughness_wet: float = 0.3
@export_range(0.0, 1.0) var specular: float = 0.4
@export_range(0.0, 1.0) var specular_wet: float = 0.6
## Liseré (RIM) : seulement les matières qui le demandent (duvet de moisissure, cire).
@export_range(0.0, 1.0) var rim: float = 0.0

@export_group("Humidité locale")
## Part du gène « humidité » appliquée partout (le reste est localisé).
@export_range(0.0, 1.0) var wet_base: float = 0.3
## Humidité dans les cavités (bouche, orbites, plis : couleur de sommet), sur le sang, dans les creux fins.
@export_range(0.0, 1.0) var wet_cavity: float = 0.6
@export_range(0.0, 1.0) var wet_blood: float = 0.6
@export_range(0.0, 1.0) var wet_crease: float = 0.2

@export_group("Diffusion sous la surface")
@export_range(0.0, 1.0) var sss_strength: float = 0.15
## Part du gène « translucidité » ajoutée à la diffusion.
@export_range(0.0, 1.0) var sss_translucency: float = 0.6
## Transmission (lumière qui traverse la chair, lampe derrière le monstre).
@export_range(0.0, 1.0) var transmission: float = 0.0
@export var transmission_color: Color = Color(1.0, 0.45, 0.4)

@export_group("Cavité")
## Assombrissement de l'albédo dans les cavités (COLOR.a du maillage, 1 = exposé).
@export_range(0.0, 1.0) var cavity_strength: float = 0.7
## Teinte des cavités (multiplicateur de l'albédo).
@export var cavity_color: Color = Color(0.3, 0.2, 0.2)
## Occlusion ambiante tirée de la cavité, et sa part sur la lumière directe.
@export_range(0.0, 1.0) var cavity_ao: float = 0.8
@export_range(0.0, 1.0) var cavity_light_affect: float = 0.25
## Assombrissement des creux du relief fin.
@export_range(0.0, 2.0) var micro_cavity: float = 0.5

@export_group("Relief fin (bruit procédural)")
## Fréquence de base du relief (par mètre de monstre normalisé).
@export_range(0.5, 200.0) var relief_freq: float = 18.0
## Profondeur du relief en mètres pour un monstre d'échelle 1 (multipliée par l'échelle).
@export_range(0.0, 0.02) var relief_depth: float = 0.003
## Poids des couches : bosses / plis (fbm), joints d'écailles (cellules), pores.
@export_range(0.0, 1.0) var relief_bumps: float = 0.5
@export_range(0.0, 1.0) var relief_cells: float = 0.0
@export_range(0.0, 1.0) var relief_pores: float = 0.0
## Fréquence des cellules relative au relief de base, largeur des joints, taille des pores.
@export_range(0.1, 10.0) var cell_freq: float = 1.0
@export_range(0.01, 0.5) var cell_edge_width: float = 0.1
@export_range(0.01, 0.6) var pore_size: float = 0.15
@export_range(0.0, 1.0) var pore_darken: float = 0.2

@export_group("Sillons orientés (stries, écorce, coutures)")
@export_range(0.0, 1.0) var groove_strength: float = 0.0
@export_range(0.5, 300.0) var groove_freq: float = 40.0
## Direction (espace de repos) le long de laquelle les sillons se répètent.
@export var groove_axis: Vector3 = Vector3.UP
@export_range(0.0, 20.0) var groove_warp: float = 0.0
@export_range(0.1, 20.0) var groove_warp_freq: float = 3.0
## Profil : 0 = ondulé, 1 = trait fin et net.
@export_range(0.0, 1.0) var groove_sharpness: float = 0.5
@export_range(0.0, 1.0) var groove_darken: float = 0.4

@export_group("Craquelures")
@export_range(0.0, 1.0) var crack_strength: float = 0.0
@export_range(0.5, 40.0) var crack_freq: float = 5.0
@export_range(0.005, 0.2) var crack_width: float = 0.05
@export_range(0.0, 1.0) var crack_darken: float = 0.5
## Émission dans les craquelures (cendre) ; plafonnée par emission_cap et PMLightTuning.
@export var crack_emission: Color = Color(0.0, 0.0, 0.0)

@export_group("Plaques (moisissure, marbrures)")
@export_range(0.0, 1.0) var patch_strength: float = 0.0
@export var patch_color: Color = Color(0.5, 0.5, 0.5)
@export_range(0.5, 20.0) var patch_freq: float = 4.0
## Relief duveteux des plaques et leur rugosité.
@export_range(0.0, 1.0) var patch_relief: float = 0.0
@export_range(0.0, 1.0) var patch_roughness: float = 0.8

@export_group("Coulures (cire)")
@export_range(0.0, 1.0) var drip_strength: float = 0.0
@export_range(0.5, 40.0) var drip_freq: float = 9.0
@export_range(0.0, 1.0) var drip_lighten: float = 0.15

@export_group("Kératine, os, tissu (masque UV2.y)")
@export var keratin_tint: Color = Color(1.0, 0.97, 0.9)
@export_range(0.0, 1.0) var keratin_roughness: float = 0.45
## Relief des stries de kératine (cornes, griffes, dents).
@export_range(0.0, 1.0) var keratin_relief: float = 0.3
@export_range(0.0, 1.0) var cloth_roughness: float = 0.9

@export_group("Émission")
## Plafond de l'émission propre de la matière (le plafond de PMLightTuning reste prioritaire).
@export_range(0.0, 2.0) var emission_cap: float = 0.0

@export_group("Texture de relief CC0 (facultative)")
## Carte de hauteur en niveaux de gris (canal R), plaquée en triplanaire sur la position de repos.
## Vide = relief 100 % procédural. Emplacement prévu : res://assets/textures/monsters/.
@export var detail_texture: Texture2D = null
@export_range(0.1, 40.0) var detail_tex_scale: float = 4.0
@export_range(0.0, 1.0) var detail_tex_strength: float = 0.5


## Problèmes de réglage (vide = matière valide) ; light = plafonds anti-flash de la phase 1.
func validate(light: PMLightTuning) -> PackedStringArray:
	var bad := PackedStringArray()
	if not PMArchetype.SKIN_IDS.has(String(id)):
		bad.append("id inconnu « %s »" % id)
	if ramp_low > ramp_high:
		bad.append("rampe inversée (%.2f > %.2f)" % [ramp_low, ramp_high])
	if roughness_wet > roughness + 0.001:
		bad.append("plus rugueux mouillé que sec")
	if relief_depth < 0.0 or relief_depth > MAX_RELIEF_DEPTH:
		bad.append("profondeur de relief hors bornes (%.4f)" % relief_depth)
	if groove_strength > 0.0 and groove_axis.length() < 0.01:
		bad.append("axe des sillons nul")
	if emission_cap > light.skin_emission_cap + 0.0001:
		bad.append("plafond d'émission %.2f > plafond anti-flash %.2f" % [emission_cap, light.skin_emission_cap])
	if crack_emission.get_luminance() > 0.0 and emission_cap <= 0.0:
		bad.append("émission de craquelures sans plafond")
	if rim > 0.5:
		bad.append("liseré trop fort (%.2f) : aspect plastique éclairé" % rim)
	for p: String in SHADER_PARAMS:
		var v: Variant = get(p)
		if v is float:
			var x: float = v
			if is_nan(x) or x < 0.0:
				bad.append("%s négatif ou NaN" % p)
	return bad


## Recopie la matière dans un matériau de peau (uniformes de pm_skin.gdshader).
func apply_to(mat: ShaderMaterial, monster_scale: float, light: PMLightTuning) -> void:
	for p: String in SHADER_PARAMS:
		mat.set_shader_parameter(StringName(p), get(p))
	mat.set_shader_parameter(&"relief_depth", relief_depth * maxf(monster_scale, 0.1))
	mat.set_shader_parameter(&"rim", rim)
	# Émission propre de la matière (craquelures) ; l'émission totale reste bornée par
	# « emission_cap » de PMLightTuning, posé par PMMaterials.
	mat.set_shader_parameter(&"material_emission_cap", minf(emission_cap, light.skin_emission_cap))
	mat.set_shader_parameter(&"use_detail_tex", detail_texture != null)
	if detail_texture != null:
		mat.set_shader_parameter(&"detail_tex", detail_texture)
