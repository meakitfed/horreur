class_name PlayerAvatar
extends Node3D
## Corps d'un joueur (enfant de Player, à ses pieds) : modèle du personnage choisi
## (CharacterChoice), arbre d'animation (CharacterAnimator), mains (HandProps + ArmRig : lampe et
## objet de la barre rapide tenus dans les mains, actions qui visent un point).
## - Joueur distant : corps visible, faisceau partant de sa lampe.
## - Joueur local : corps réduit à son ombre (on ne voit ni sa tête ni l'intérieur de son
##   buste) ; bras visibles en vue subjective (FirstPersonArms sous la caméra), faisceau partant
##   de la lampe de ces bras. Ses maillages sont sur LOCAL_LAYER, que sa propre lampe n'éclaire
##   pas (pas d'ombre du bras sur le faisceau).
## Corps et vue subjective partagent la même action (actions) et les mêmes prises.

## Couche de rendu (bit) des maillages du joueur local.
const LOCAL_LAYER := 1 << 10

var index: int = -1
var model: CharacterModel
var animator: CharacterAnimator
var torch: TorchProp
var fp_arms: FirstPersonArms
var props: HandProps
var actions := HandActionPlayer.new()
## Corps, buste, tête et yeux tournés vers le regard (player/character/look/).
var look: CharacterLook
## Objet en main (id du registre, vide : aucun) ; gardé si le personnage change.
var item_id: StringName = &""
var _local: bool = false
var _camera: Camera3D
var _speeds: Vector3 = Vector3(2.4, 4.2, 1.3)


## local : joueur de cette machine ; camera : sa caméra (bras subjectifs) ; speeds : marche,
## course, accroupi (points des mélanges d'animation).
func setup(local: bool, camera: Camera3D, speeds: Vector3) -> void:
	_local = local
	_camera = camera
	_speeds = speeds


## (Re)construit le corps pour le personnage p_index (sans effet s'il est déjà affiché).
func set_character(p_index: int) -> void:
	p_index = clampi(p_index, 0, CharacterRoster.count() - 1)
	if p_index == index and model != null:
		return
	index = p_index
	if model != null:
		model.queue_free()
	model = CharacterModel.create(index)
	add_child(model)
	animator = CharacterAnimator.create(model, _speeds.x, _speeds.y, _speeds.z)
	look = CharacterLook.attach(model, get_parent() as Node3D, not _local, hash(get_parent().name) if get_parent() != null else 0)
	var shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if _local else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	props = HandProps.create(model, false, actions, LOCAL_LAYER if _local else 1, shadow)
	torch = props.torch
	if _local:
		model.set_render(LOCAL_LAYER, shadow)
		if _camera != null:
			if fp_arms == null:
				fp_arms = FirstPersonArms.new()
				fp_arms.name = "FirstPersonArms"
				_camera.add_child(fp_arms)
			fp_arms.set_character(index, LOCAL_LAYER, actions)
	_show_item()


## À chaque image : état (CharacterAnimator.STATE_*), vitesse horizontale, tangage du regard,
## repère du regard (orientation de la lampe), phase des pas (balancement), lampe allumée.
func update(delta: float, state: int, speed: float, pitch: float, aim: Basis, phase: float, lit: bool) -> void:
	if model == null:
		return
	look.update(delta, (get_parent() as Node3D).rotation.y, pitch, speed, state)
	animator.set_state(state, speed, delta)
	# Genoux pliés vers un objet bas : bassin abaissé (CharacterAnimator.body, LegModifier pose les pieds).
	# Accès par nom : ce fichier ne dépend pas de la version de l'animateur (agent locomotion).
	var body: Object = animator.get(&"body")
	if body != null and props.rig.drop > 0.0:
		body.set(&"offset", (body.get(&"offset") as Vector3) - Vector3(0.0, props.rig.drop, 0.0))
	var crouching: bool = state == CharacterAnimator.STATE_CROUCH
	var releases: float = actions.action.release_item if actions.action != null else 0.0
	if actions.update(delta, global_position + Vector3.UP * (1.0 if crouching else 1.4)) and releases > 0.0:
		props.conceal(releases)
		if fp_arms != null:
			fp_arms.props.conceal(releases)
	props.rig.sway.update(delta, aim, phase, speed, crouching, ArmRig.TUNING)
	props.update(delta, aim)
	torch.set_lit(lit)
	if fp_arms != null:
		fp_arms.update(delta, aim, phase, speed, crouching, lit)


## Objet en main (id du registre des objets, vide : main libre).
func hold_item(id: StringName) -> void:
	if id == item_id:
		return
	item_id = id
	_show_item()


func _show_item() -> void:
	var def: ItemDef = SurvivalRegistry.item(item_id) if item_id != &"" else null
	if props != null:
		props.hold_item(def)
	if fp_arms != null:
		fp_arms.props.hold_item(def)


## Objet visible en main : celui de la vue subjective pour le joueur local, sinon celui du corps.
func held_node() -> Node3D:
	var p: HandProps = fp_arms.props if fp_arms != null else props
	return p.held if p != null else null


## Action (HandActionLibrary) vers un point du monde (INF : sans cible) ; corps et bras subjectifs.
## eye : d'où le joueur vise. Renvoie le délai (s) avant le contact.
func act(id: StringName, point: Vector3 = Vector3.INF, eye: Vector3 = Vector3.INF, exclude: Array[RID] = []) -> float:
	var a: HandAction = HandActionLibrary.of(id)
	if a == null or model == null:
		return 0.0
	var target: ActionTarget = null
	if a.uses_target() and point.is_finite():
		target = ActionTarget.at(get_world_3d(), eye if eye.is_finite() else global_position + Vector3.UP * 1.6, point, exclude)
	# Un clip relancé en cours de lecture repartirait sans fondu : l'IK porte seule la nouvelle action.
	if a.clip != &"" and not animator.is_gesture_playing():
		animator.gesture(a.clip)
	return actions.play(a, target)


func stop_action() -> void:
	actions.stop()


## Geste sans cible (wave, door, switch, strike…). Renvoie le délai avant le contact.
func gesture(kind: StringName) -> float:
	return act(kind)


## Point d'où part le faisceau de la lampe.
func light_origin() -> Vector3:
	if fp_arms != null and fp_arms.torch_tip() != null:
		return fp_arms.torch_tip().global_position
	if torch != null:
		return torch.tip.global_position
	return global_position + Vector3.UP * 1.3
