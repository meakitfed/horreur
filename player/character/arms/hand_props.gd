class_name HandProps
extends RefCounted
## Ce qu'un personnage tient : la lampe (main droite, ou poitrine quand l'objet occupe les deux
## mains) et l'objet de la barre rapide (main gauche, ou droite s'il est porté à deux mains). Les
## objets sont enfants de l'os de la main : ils ne flottent jamais. Un exemplaire pour le corps, un
## pour la vue subjective, avec les mêmes prises.

const HELD_NAME := &"HeldItem"

var rig: ArmRig
var torch: TorchProp
var held: Node3D
var grip: GripDef
var _model: CharacterModel
var _hands: Dictionary[String, BoneAttachment3D] = {}
var _chest: BoneAttachment3D
var _layers: int = 1
var _shadow := GeometryInstance3D.SHADOW_CASTING_SETTING_ON
var _torch_rest := Transform3D.IDENTITY
var _on_chest: bool = false
var _hidden: float = 0.0


static func create(model: CharacterModel, view: bool, actions: HandActionPlayer, layers: int, shadow: GeometryInstance3D.ShadowCastingSetting) -> HandProps:
	var p := HandProps.new()
	p._model = model
	p._layers = layers
	p._shadow = shadow
	p._hands["L"] = p._attach("LeftHand", "Wrist.L")
	p._hands["R"] = p._attach("RightHand", "Wrist.R")
	p._chest = p._attach("ChestClip", "Chest")
	p.rig = ArmRig.create(model.skeleton, view, actions)
	p.torch = TorchProp.create()
	p.torch.set_render(layers, shadow)
	p._hands["R"].add_child(p.torch)
	p._hold_torch()
	p.torch.transform = p._torch_rest
	return p


func _attach(node_name: String, bone: String) -> BoneAttachment3D:
	var a := BoneAttachment3D.new()
	a.name = node_name
	a.bone_name = bone
	_model.skeleton.add_child(a)
	return a


func hand(is_left: bool) -> BoneAttachment3D:
	return _hands["L" if is_left else "R"]


## Montre def en main (null : plus rien). L'ancien objet est retiré tout de suite.
func hold_item(def: ItemDef) -> void:
	if held != null:
		held.get_parent().remove_child(held)
		held.queue_free()
		held = null
	var old_two: bool = grip != null and grip.two_handed
	grip = GripLibrary.of(def)
	_hidden = 0.0
	var fade: float = ArmRig.TUNING.blend_time
	if grip == null:
		rig.left.hold(ArmChannel.Role.NONE, null, null, fade)
		if old_two:
			_hold_torch()
		return
	var visual: Node3D = def.make_visual()
	var shape: GripShape = GripShape.of(visual, grip.scale)
	var main: ArmChannel = rig.right if grip.two_handed else rig.left
	var r: ResolvedGrip = GripLibrary.resolve(String(def.id), grip, shape, main.frame)
	held = Node3D.new()
	held.name = HELD_NAME
	held.transform = r.item
	visual.scale *= grip.scale
	held.add_child(visual)
	_hands[main.frame.side].add_child(held)
	_set_render(held)
	main.hold(ArmChannel.Role.MAIN, r, grip.carry, fade)
	if grip.two_handed:
		var s: ResolvedGrip = GripLibrary.resolve(String(def.id), grip, shape, rig.left.frame, true)
		rig.left.hold(ArmChannel.Role.SUPPORT, s, null, fade)
		_clip_torch()
	elif old_two:
		_hold_torch()


## Lampe dans la main droite.
func _hold_torch() -> void:
	var d: GripDef = GripLibrary.TORCH
	var r: ResolvedGrip = GripLibrary.resolve("lampe", d, TorchProp.grip_shape(), rig.right.frame)
	_torch_rest = r.item
	_on_chest = false
	if torch.get_parent() != _hands["R"]:
		torch.reparent(_hands["R"], true)
	rig.right.hold(ArmChannel.Role.MAIN, r, d.carry, ArmRig.TUNING.blend_time)


## Lampe accrochée sur la poitrine : les deux mains sont prises.
func _clip_torch() -> void:
	_torch_rest = Transform3D(Basis.IDENTITY, ArmRig.TUNING.chest_clip)
	if not _on_chest:
		torch.reparent(_chest, true)
	_on_chest = true


func torch_on_chest() -> bool:
	return _on_chest


## Masque l'objet tenu un instant (lancé).
func conceal(seconds: float) -> void:
	_hidden = seconds
	if held != null:
		held.visible = false


## aim : repère du regard (monde).
func update(delta: float, aim: Basis) -> void:
	rig.aim = aim
	# Bras et mains après tous les autres modificateurs du squelette.
	var sk: Node = rig.get_parent()
	if rig.get_index() != sk.get_child_count() - 1:
		sk.move_child(rig, -1)
	if _hidden > 0.0:
		_hidden -= delta
		if _hidden <= 0.0 and held != null:
			held.visible = true
	var w: float = 1.0 - exp(-ArmRig.TUNING.settle_rate * delta)
	var xf: Transform3D = torch.transform
	var done: bool = xf.origin.distance_to(_torch_rest.origin) < 0.001
	if _on_chest:
		torch.position = _torch_rest.origin if done else xf.origin.lerp(_torch_rest.origin, w)
		var q: Quaternion = torch.global_basis.get_rotation_quaternion()
		torch.global_basis = Basis(q.slerp(aim.get_rotation_quaternion(), w))
	elif done and xf.basis.get_rotation_quaternion().angle_to(_torch_rest.basis.get_rotation_quaternion()) < 0.01:
		torch.transform = _torch_rest
	else:
		torch.transform = ArmChannel.mix(xf.orthonormalized(), _torch_rest, w)


func _set_render(n: Node) -> void:
	for g: Node in n.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).layers = _layers
		(g as GeometryInstance3D).cast_shadow = _shadow
