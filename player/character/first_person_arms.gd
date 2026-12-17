class_name FirstPersonArms
extends Node3D
## Bras en vue subjective (enfant de la caméra du joueur local) : le modèle du personnage, dont
## seul le buste et les bras restent visibles, placé pour que ses yeux soient sur la caméra.
## Mêmes mains que le corps (HandProps, ArmRig, HandActionPlayer partagé) ; seuls changent les
## décalages de port (CarryPose.view_offset) et le balancement, plus fort (HandSway).
## La lampe du joueur n'éclaire pas ses propres bras (couche LOCAL_LAYER) : une petite lumière
## d'appoint, réservée à cette couche, rend la lueur renvoyée par le décor (sinon : silhouette noire).

## Décalage du modèle par rapport aux yeux : épaules remontées (lampe dans le champ) et buste en
## arrière du plan de la caméra (jamais visible).
const EYE_OFFSET := Vector3(0.0, 0.13, 0.06)
## Lumière d'appoint : place (repère de la caméra), portée, énergie lampe allumée / éteinte.
const FILL_POSITION := Vector3(-0.05, 0.22, 0.05)
const FILL_RANGE := 1.4
const FILL_LIT := 0.5
const FILL_DARK := 0.06

var model: CharacterModel
var torch: TorchProp
var props: HandProps
var _fill: OmniLight3D
var _base := Vector3.ZERO
var _shift := Vector3.ZERO


func set_character(index: int, layers: int, actions: HandActionPlayer) -> void:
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
	props = HandProps.create(model, true, actions, layers, GeometryInstance3D.SHADOW_CASTING_SETTING_OFF)
	torch = props.torch
	if _fill == null:
		_fill = OmniLight3D.new()
		_fill.name = "FillLight"
		_fill.position = FILL_POSITION
		_fill.omni_range = FILL_RANGE
		_fill.light_color = Color(1.0, 0.94, 0.84)
		_fill.light_specular = 0.15
		_fill.light_volumetric_fog_energy = 0.0
		_fill.shadow_enabled = false
		_fill.light_energy = FILL_DARK
		add_child(_fill)
	_fill.light_cull_mask = layers


## Repère du regard, phase des pas (radians), vitesse horizontale (m/s), lampe allumée.
func update(delta: float, aim: Basis, phase: float, speed: float, crouching: bool, lit: bool) -> void:
	if props == null:
		return
	props.rig.sway.update(delta, aim, phase, speed, crouching, ArmRig.TUNING)
	props.update(delta, aim)
	# Le buste (caché) avance pour que la main atteigne un point visé un peu loin.
	_shift = _shift.lerp(props.rig.reach_shift, 1.0 - exp(-ArmRig.TUNING.settle_rate * delta))
	model.position = _base + Basis(Vector3.UP, PI) * _shift  # Repère du squelette (tourné d'un demi-tour).
	props.rig.view_shift = _shift
	torch.set_lit(lit)
	_fill.light_energy = lerpf(_fill.light_energy, FILL_LIT if lit else FILL_DARK, 1.0 - exp(-12.0 * delta))


## Part de l'action dans la pose de la main agissante (0..1).
func reach_amount() -> float:
	return maxf(props.rig.left.act, props.rig.right.act) if props != null else 0.0


## Bout de la lampe (origine du faisceau).
func torch_tip() -> Node3D:
	return torch.tip if torch != null else null
