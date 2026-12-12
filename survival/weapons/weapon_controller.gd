class_name WeaponController
extends Node
## Attaque du joueur local (« Controller » de SurvivalWeapons) : clic gauche (use_item) avec une arme
## en main -> geste joué tout de suite chez soi (corps, bras subjectifs, arme qui frappe), puis demande
## « attack » à l'hôte avec la visée de la caméra. Lu dans _input (avant la barre rapide, qui
## enverrait sinon un « use » sans visée). Cadence locale = celle de l'arme (l'hôte revérifie).

var weapons: SurvivalWeapons
## Horloge (s), recopiée par SurvivalWeapons.tick.
var clock: float = 0.0
var _ready_at: float = -INF


func _init() -> void:
	name = &"Controller"


func _input(event: InputEvent) -> void:
	if not event.is_action_pressed(&"use_item") or event.is_echo() or not _active():
		return
	if try_attack():
		get_viewport().set_input_as_handled()


## Arme en main : geste local et demande à l'hôte (vrai : clic pris en charge, même pendant la
## cadence) ; faux sans arme (le clic garde son sens habituel : manger, utiliser...).
func try_attack() -> bool:
	var items: SurvivalItems = weapons.game.items
	var inv: Inventory = items.local_inventory()
	var w: WeaponComponent = WeaponComponent.of(inv.selected_stack())
	var player: Node3D = weapons.game.body_fx.player if weapons.game.body_fx != null else null
	if w == null or player == null or not is_instance_valid(player):
		return false
	if clock < _ready_at:
		return true
	_ready_at = clock + w.cooldown
	var cam: Node3D = player.get_node_or_null(^"Head/Camera3D") as Node3D
	var origin: Vector3 = cam.global_position if cam != null else player.global_position + Vector3.UP * 1.6
	var dir: Vector3 = -(cam.global_basis.z if cam != null else player.global_basis.z)
	WeaponFx.play_gesture(player, w)
	weapons.request_attack(inv.selected, origin, dir)
	return true


## Joueur local présent et actif, souris capturée (pas de menu), vivant.
func _active() -> bool:
	if Input.mouse_mode != Input.MOUSE_MODE_CAPTURED:
		return false
	var game: SurvivalGame = weapons.game
	if game.run != null and game.run.local_dead():
		return false
	var p: CharacterBody3D = game.body_fx.player if game.body_fx != null else null
	return p != null and is_instance_valid(p) and bool(p.get(&"input_enabled"))
