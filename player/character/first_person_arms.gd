class_name FirstPersonArms
extends Node3D
## Bras en vue subjective (enfant de la caméra du joueur local) : le modèle du personnage, dont
## seul le buste et les bras restent visibles, placé pour que ses yeux soient sur la caméra.
## Bras droit : tient la lampe devant soi (ArmHoldModifier). Bras gauche : pend hors du champ et
## se tend pour les gestes (pousser une porte, appuyer sur un interrupteur, saluer).
## Balancement de marche/course : update(). Rendu sur la couche du joueur local, sans ombre.

## Décalage du modèle par rapport aux yeux : épaules remontées (lampe dans le champ) et buste en
## arrière du plan de la caméra (jamais visible).
const EYE_OFFSET := Vector3(0.0, 0.13, 0.06)
## Réglage de chaque geste : [part vers le haut du bras tendu, durée de maintien (s)].
const GESTURES: Dictionary[StringName, Array] = {
	&"door": [0.05, 0.25],
	&"switch": [0.35, 0.12],
	&"wave": [1.6, 0.6],
	&"strike": [0.2, 0.08],
}

var model: CharacterModel
var torch: TorchProp
var _hold: ArmHoldModifier
var _free: ArmHoldModifier
var _base := Vector3.ZERO
var _tween: Tween


func set_character(index: int, layers: int) -> void:
	if model != null:
		model.queue_free()
	model = CharacterModel.create(index)
	add_child(model)
	model.keep_parts(["Body"])
	model.set_render(layers, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	var sk: Skeleton3D = model.skeleton
	var head: Vector3 = sk.get_bone_global_rest(sk.find_bone("Head")).origin + Vector3(0.0, 0.09, 0.1)
	_base = -(Basis(Vector3.UP, PI) * head) + EYE_OFFSET
	model.position = _base
	model.anim_player.play(CharacterModel.anim(&"idle"))
	_hold = _arm("R", 1.0)
	_hold.hold_down = 0.05
	_hold.pitch = -0.12
	_free = _arm("L", 0.0)
	_free.reach = 1.0
	var attach := BoneAttachment3D.new()
	attach.bone_name = "Wrist.R"
	sk.add_child(attach)
	torch = TorchProp.create()
	torch.set_render(layers, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	attach.add_child(torch)


func _arm(side: String, influence: float) -> ArmHoldModifier:
	var m := ArmHoldModifier.new()
	m.name = "Arm" + side
	m.side = side
	m.influence = influence
	model.skeleton.add_child(m)
	return m


## Balancement : phase des pas (radians) et vitesse horizontale (m/s).
func update(delta: float, phase: float, speed: float, crouching: bool) -> void:
	var amp: float = clampf(speed / 4.2, 0.0, 1.0) * (0.022 if speed > 3.0 else 0.014)
	if crouching:
		amp *= 0.6
	var target: Vector3 = _base + Vector3(sin(phase) * amp, -absf(cos(phase)) * amp, 0.0)
	model.position = model.position.lerp(target, clampf(12.0 * delta, 0.0, 1.0))
	# La lampe garde l'axe du regard (la caméra), quel que soit le poignet.
	if torch != null:
		torch.global_basis = (get_parent() as Node3D).global_basis


## Geste de la main gauche ; renvoie le délai (s) avant que la main n'atteigne sa cible.
func gesture(kind: StringName) -> float:
	if _free == null or not GESTURES.has(kind):
		return 0.0
	var g: Array = GESTURES[kind]
	_free.reach_lift = g[0]
	if _tween != null:
		_tween.kill()
	_tween = create_tween()
	_tween.tween_property(_free, ^"influence", 1.0, 0.18).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_tween.tween_interval(g[1])
	_tween.tween_property(_free, ^"influence", 0.0, 0.3).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	return 0.18


## Main gauche tendue en ce moment (0..1).
func reach_amount() -> float:
	return _free.influence if _free != null else 0.0


## Bout de la lampe (origine du faisceau).
func torch_tip() -> Node3D:
	return torch.tip if torch != null else null
