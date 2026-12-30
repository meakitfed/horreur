class_name SurvivalWeapons
extends Node
## Armes (nœud « Weapons » de SurvivalGame, même chemin chez tous). Hôte = autorité.
## - Demande « attack [emplacement, origine, direction] » (WeaponController au clic gauche ; la
##   demande « use » d'une arme y mène aussi, visée de l'hôte) : arme en main, joueur vivant, cadence
##   (WeaponComponent.cooldown) ; visée du client acceptée si elle part de sa tête (weapon_aim_slack).
## - Corps à corps : monstre visé (MonsterTargets.pick_melee) -> MonsterHit (étourdi, recul, fuite)
##   via apply_hit, communs aux monstres de base et procéduraux ; bruit d'impact perçu par les
##   monstres ; usure (state « wear », l'arme casse à `durability`).
## - Lancer : un exemplaire part (WeaponThrow), à l'arrivée coup sur le monstre touché et bruit (diversion).
## - Diffusion « weapon_fx » à tous (geste des autres joueurs, arme qui frappe, objet en vol, son :
##   WeaponFx) ; « monster_down [chemin] » si tuning.monsters_killable et PV à 0.

## Hôte : un coup vient d'être porté (cible null : dans le vide / pas encore arrivé).
signal attacked(peer: int, item_id: StringName, target: Node3D)
## Hôte : un monstre a été touché.
signal monster_hit(peer: int, target: Node3D, hit: MonsterHit)
## Hôte : un choc violent à cet endroit (coup qui porte, objet lancé qui arrive) ; target : l'être touché, ou null.
signal impact(at: Vector3, target: Node3D)

const NODE_NAME := &"Weapons"
const FX := &"weapon_fx"
const DOWN := &"monster_down"
const MSG_BROKEN := "%s s'est brisé"

var game: SurvivalGame
var fx: WeaponFx
var controller: WeaponController
## Horloge de jeu (s), avancée par tick().
var clock: float = 0.0
## Hôte : instant à partir duquel chaque pair peut frapper de nouveau.
var ready_at: Dictionary[int, float] = {}
## Hôte : objets en vol [arrivée (horloge), pair, id de l'objet, point d'arrivée, monstre, origine, sens].
var flying: Array[Array] = []
## Hôte : PV des monstres (id d'instance), seulement si monsters_killable.
var health: Dictionary[int, float] = {}


func _init() -> void:
	name = NODE_NAME


func _ready() -> void:
	fx = WeaponFx.new()
	fx.weapons = self
	add_child(fx)
	controller = WeaponController.new()
	controller.weapons = self
	add_child(controller)
	game.sync.on_request(&"attack", _on_attack)
	game.sync.on_public(FX, fx.apply)
	game.sync.on_public(DOWN, _apply_down)


func is_host() -> bool:
	return game.sync.is_host()


func _process(dt: float) -> void:
	tick(dt)


## Avance l'horloge ; hôte : résout les objets arrivés.
func tick(dt: float) -> void:
	clock += dt
	controller.clock = clock
	if not is_host():
		return
	for i: int in range(flying.size() - 1, -1, -1):
		var f: Array = flying[i]
		if float(f[0]) <= clock:
			flying.remove_at(i)
			_land(f)


## Client : demande un coup avec l'arme de l'emplacement slot, visée depuis origin vers dir.
func request_attack(slot: int, origin: Vector3, dir: Vector3) -> void:
	game.sync.request(&"attack", [slot, origin, dir])


func _on_attack(peer: int, args: Array) -> void:
	if not args.is_empty():
		attack(peer, int(args[0]), args.slice(1))


## Hôte : coup du joueur peer avec l'arme de l'emplacement slot ; aim = [origine, direction] (vide :
## visée de l'hôte). Vrai si le coup est parti.
func attack(peer: int, slot: int, aim: Array) -> bool:
	if not is_host() or (game.run != null and game.run.is_dead(peer)):
		return false
	var stack: ItemStack = game.items.inventory_of(peer).get_slot(slot)
	var w: WeaponComponent = WeaponComponent.of(stack)
	var player: Node3D = _player(peer)
	if w == null or player == null or clock < float(ready_at.get(peer, -INF)):
		return false
	ready_at[peer] = clock + w.cooldown
	var ray: Array = aim_of(player, aim)
	if w.kind == WeaponComponent.Kind.THROW:
		_throw(peer, slot, stack, w, player, ray[0], ray[1])
	else:
		_melee(peer, slot, stack, w, player, ray[0], ray[1])
	return true


## Visée validée [origine, direction] : celle du client si elle part près de sa tête, sinon la
## caméra (ou la tête) du joueur vue par l'hôte.
func aim_of(player: Node3D, aim: Array) -> Array:
	var eye: Node3D = player.get_node_or_null(^"Head/Camera3D") as Node3D
	if eye == null:
		eye = player.get_node_or_null(^"Head") as Node3D
	var origin: Vector3 = eye.global_position if eye != null else player.global_position + Vector3.UP * 1.6
	var dir: Vector3 = -(eye.global_basis.z if eye != null else player.global_basis.z)
	if aim.size() >= 2 and aim[0] is Vector3 and aim[1] is Vector3:
		var o: Vector3 = aim[0]
		var d: Vector3 = aim[1]
		if o.distance_to(origin) <= game.tuning.weapon_aim_slack and d.length() > 0.01:
			origin = o
			dir = d
	return [origin, dir.normalized()]


func _melee(peer: int, slot: int, stack: ItemStack, w: WeaponComponent, player: Node3D, origin: Vector3, dir: Vector3) -> void:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var target: Node3D = MonsterTargets.pick_melee(get_tree(), space, origin, dir, w.reach, w.cone_degrees, _exclude(player))
	var at: Vector3 = MonsterTargets.center_of(target) if target != null else origin + dir * w.reach
	if target != null:
		_hit(peer, target, player, origin, dir, w)
	MonsterTargets.noise(get_tree(), at, w.noise if target != null else w.miss_noise)
	if target != null:
		impact.emit(at, target)
	_wear(peer, slot, stack, w)
	game.sync.broadcast(FX, [peer, stack.id, w.kind, origin, at, target != null, Vector3.ZERO, 0.0])
	attacked.emit(peer, stack.id, target)


func _throw(peer: int, slot: int, stack: ItemStack, w: WeaponComponent, player: Node3D, origin: Vector3, dir: Vector3) -> void:
	var start: Vector3 = origin + dir * 0.4
	var vel: Vector3 = dir * w.throw_speed + Vector3.UP * w.throw_lift
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var path: WeaponThrow = WeaponThrow.simulate(space, start, vel, _exclude(player),
			MonsterTargets.all(get_tree()) + MonsterTargets.others(get_tree()))
	game.items.inventory_of(peer).remove(slot, 1)
	game.items.inventory_changed(peer)
	flying.append([clock + path.time, peer, stack.id, path.landing, path.monster, origin, dir])
	game.sync.broadcast(FX, [peer, stack.id, w.kind, start, path.landing, path.monster != null, vel, path.time])
	attacked.emit(peer, stack.id, null)


## Hôte : un objet lancé arrive (coup sur le monstre touché, bruit de l'impact).
func _land(f: Array) -> void:
	var w: WeaponComponent = WeaponComponent.of(ItemStack.new(f[2] as StringName))
	if w == null:
		return
	var target: Node3D = f[4] as Node3D if is_instance_valid(f[4]) else null
	if target != null:
		_hit(int(f[1]), target, _player(int(f[1])), f[5] as Vector3, f[6] as Vector3, w)
	MonsterTargets.noise(get_tree(), f[3] as Vector3, w.noise)
	impact.emit(f[3] as Vector3, target)


func _hit(peer: int, target: Node3D, player: Node3D, origin: Vector3, dir: Vector3, w: WeaponComponent) -> void:
	var hit := MonsterHit.create(origin, dir, w.stun, w.flee, w.knockback)
	hit.damage = w.damage
	hit.attacker = player
	if not bool(target.call(&"apply_hit", hit)) or not target.is_in_group(MonsterHit.GROUP):
		return
	monster_hit.emit(peer, target, hit)
	if not game.tuning.monsters_killable:
		return
	var key: int = target.get_instance_id()
	health[key] = float(health.get(key, game.tuning.monster_health)) - w.damage
	if health[key] <= 0.0:
		health.erase(key)
		_kill(target)


## Hôte : monstre à 0 PV (monsters_killable) : un procédural disparaît par son PMSpawner, un monstre
## de base est retiré chez tous par son chemin (identique partout).
func _kill(target: Node3D) -> void:
	var spawner: PMSpawner = game.get_parent().get_node_or_null(^"ProcMonsters") as PMSpawner if game.get_parent() != null else null
	if target is ProcMonster and spawner != null:
		for id: int in spawner.monsters:
			if spawner.monsters[id] == target:
				spawner.despawn(id)
				return
	var base: Node = game.get_parent() if game.get_parent() != null else get_tree().root
	game.sync.broadcast(DOWN, [String(base.get_path_to(target))])


func _apply_down(args: Array) -> void:
	var base: Node = game.get_parent() if game.get_parent() != null else get_tree().root
	var n: Node = base.get_node_or_null(NodePath(String(args[0]))) if not args.is_empty() else null
	if n != null:
		n.queue_free()


## Usure d'une arme de corps à corps : un coup de plus ; cassée (retirée) à sa durabilité.
func _wear(peer: int, slot: int, stack: ItemStack, w: WeaponComponent) -> void:
	if w.durability <= 0:
		return
	stack.state[WeaponComponent.WEAR] = WeaponComponent.wear_of(stack) + 1
	if WeaponComponent.wear_of(stack) >= w.durability:
		var d: ItemDef = stack.def()
		game.items.inventory_of(peer).remove(slot, 1)
		game.items.tell(peer, MSG_BROKEN % (d.name if d != null else "L'arme"))
	game.items.inventory_changed(peer)


func _player(peer: int) -> Node3D:
	return game.players.get_node_or_null(NodePath(str(peer))) as Node3D if game.players != null else null


func _exclude(player: Node3D) -> Array[RID]:
	var out: Array[RID] = []
	if player is CollisionObject3D:
		out.append((player as CollisionObject3D).get_rid())
	return out
