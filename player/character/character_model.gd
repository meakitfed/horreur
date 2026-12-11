class_name CharacterModel
extends Node3D
## Modèle d'un personnage jouable (CharacterRoster) : scène glTF instanciée, tournée pour
## regarder vers -Z (avant Godot), pièces superflues masquées, matériaux harmonisés (teintes
## désaturées et assombries : les modèles Quaternius sont en aplats vifs), bibliothèque
## d'animations « b/… » ajoutée à son AnimationPlayer.
## Sert au corps vu par les autres (PlayerAvatar) et aux bras en vue subjective (FirstPersonArms).

## Bibliothèque d'animations dans l'AnimationPlayer du modèle.
const LIB := &"b"

## Matériaux harmonisés, partagés entre instances (clé : matériau d'origine).
static var _harmonized: Dictionary[Material, Material] = {}

var index: int = 0
var skeleton: Skeleton3D
var anim_player: AnimationPlayer
var meshes: Array[MeshInstance3D] = []
var _scene: Node3D


## Nouveau modèle du personnage index.
static func create(p_index: int) -> CharacterModel:
	var m := CharacterModel.new()
	m.name = "Model"
	m._build(p_index)
	return m


func _build(p_index: int) -> void:
	index = clampi(p_index, 0, CharacterRoster.count() - 1)
	var def: Dictionary = CharacterRoster.get_def(index)
	_scene = (load(def["model"]) as PackedScene).instantiate() as Node3D
	_scene.rotation.y = PI  # Les modèles regardent vers +Z.
	add_child(_scene)
	skeleton = _scene.find_children("*", "Skeleton3D", true, false)[0] as Skeleton3D
	anim_player = _scene.find_children("*", "AnimationPlayer", true, false)[0] as AnimationPlayer
	anim_player.add_animation_library(LIB, load(CharacterRoster.anim_path(index)) as AnimationLibrary)
	var hidden: Array = def["hide"]
	for n: Node in skeleton.get_children():
		var mi: MeshInstance3D = n as MeshInstance3D
		if mi == null:
			continue
		if hidden.has(String(mi.name)):
			mi.queue_free()
			continue
		meshes.append(mi)
		_harmonize(mi)


## Nom complet d'une animation de la bibliothèque (pour l'AnimationPlayer / AnimationTree).
static func anim(anim_name: StringName) -> StringName:
	return StringName("%s/%s" % [LIB, anim_name])


## Os du squelette (index, -1 si absent).
func bone(bone_name: String) -> int:
	return skeleton.find_bone(bone_name)


## Position d'un os dans l'espace du monde.
func bone_global_position(bone_name: String) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(bone(bone_name)).origin


## Couches de rendu et ombres de toutes les pièces.
func set_render(layers: int, shadow: GeometryInstance3D.ShadowCastingSetting) -> void:
	for mi: MeshInstance3D in meshes:
		mi.layers = layers
		mi.cast_shadow = shadow


## Ne garde visibles que les pièces dont le nom contient l'un des mots donnés.
func keep_parts(words: Array[String]) -> void:
	for mi: MeshInstance3D in meshes:
		var keep: bool = false
		for w: String in words:
			keep = keep or String(mi.name).contains(w)
		mi.visible = keep


## Pièces dont le nom contient word (« Head » : la tête, à masquer pour le joueur local).
func parts(word: String) -> Array[MeshInstance3D]:
	var out: Array[MeshInstance3D] = []
	for mi: MeshInstance3D in meshes:
		if String(mi.name).contains(word):
			out.append(mi)
	return out


func _harmonize(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s: int in mi.mesh.get_surface_count():
		var src: Material = mi.mesh.surface_get_material(s)
		if src == null:
			continue
		if not _harmonized.has(src):
			_harmonized[src] = _sober(src)
		mi.set_surface_override_material(s, _harmonized[src])


## Version sobre d'un matériau : couleur désaturée et assombrie, surface mate.
static func _sober(src: Material) -> Material:
	var std: StandardMaterial3D = src as StandardMaterial3D
	if std == null:
		return src
	var m: StandardMaterial3D = std.duplicate() as StandardMaterial3D
	var c: Color = std.albedo_color
	var grey: float = c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var tone := Color(grey, grey, grey).lerp(c, 0.55) * 0.8
	tone.a = c.a
	m.albedo_color = tone
	m.roughness = maxf(std.roughness, 0.85)
	m.metallic = 0.0
	m.metallic_specular = 0.3
	return m
