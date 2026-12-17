class_name PlayerAvatar
extends Node3D
## Corps d'un joueur (enfant de Player, à ses pieds) : modèle du personnage choisi
## (CharacterChoice), arbre d'animation (CharacterAnimator), bras droit qui tient la lampe
## (ArmHoldModifier) avec la lampe dans la main (BoneAttachment3D + TorchProp).
## - Joueur distant : corps visible, faisceau partant de sa main.
## - Joueur local : corps réduit à son ombre (on ne voit ni sa tête ni l'intérieur de son
##   buste) ; bras visibles en vue subjective (FirstPersonArms sous la caméra), faisceau partant
##   de la lampe de ces bras. Ses maillages sont sur LOCAL_LAYER, que sa propre lampe n'éclaire
##   pas (pas d'ombre du bras sur le faisceau).

## Couche de rendu (bit) des maillages du joueur local.
const LOCAL_LAYER := 1 << 10

var index: int = -1
var model: CharacterModel
var animator: CharacterAnimator
## Corps, buste, tête et yeux tournés vers le regard (player/character/look/).
var look: CharacterLook
var torch: TorchProp
var fp_arms: FirstPersonArms
var _hold: ArmHoldModifier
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
	_hold = ArmHoldModifier.new()
	_hold.name = "HoldTorch"
	model.skeleton.add_child(_hold)
	var attach := BoneAttachment3D.new()
	attach.name = "RightHand"
	attach.bone_name = "Wrist.R"
	model.skeleton.add_child(attach)
	torch = TorchProp.create()
	torch.position = Vector3(0.0, 0.08, 0.0)
	attach.add_child(torch)
	if _local:
		model.set_render(LOCAL_LAYER, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		torch.set_render(LOCAL_LAYER, GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		if _camera != null:
			if fp_arms == null:
				fp_arms = FirstPersonArms.new()
				fp_arms.name = "FirstPersonArms"
				_camera.add_child(fp_arms)
			fp_arms.set_character(index, LOCAL_LAYER)


## À chaque image : état (CharacterAnimator.STATE_*), vitesse horizontale, tangage du regard,
## repère du regard (orientation de la lampe), phase des pas (balancement subjectif).
func update(delta: float, state: int, speed: float, pitch: float, aim: Basis, phase: float, lit: bool) -> void:
	if model == null:
		return
	look.update(delta, (get_parent() as Node3D).rotation.y, pitch, speed, state)
	animator.set_state(state, speed, delta)
	_hold.pitch = pitch
	_hold.yaw = look.body_yaw_offset
	torch.global_basis = aim
	torch.set_lit(lit)
	if fp_arms != null:
		fp_arms.update(delta, phase, speed, state == CharacterAnimator.STATE_CROUCH)
		fp_arms.torch.set_lit(lit)


## Geste (wave, door, switch, strike) : corps et bras subjectifs. Renvoie le délai avant le contact.
func gesture(kind: StringName) -> float:
	if model == null:
		return 0.0
	animator.gesture(kind)
	return fp_arms.gesture(kind) if fp_arms != null else 0.0


## Point d'où part le faisceau de la lampe.
func light_origin() -> Vector3:
	if fp_arms != null and fp_arms.torch_tip() != null:
		return fp_arms.torch_tip().global_position
	if torch != null:
		return torch.tip.global_position
	return global_position + Vector3.UP * 1.3
