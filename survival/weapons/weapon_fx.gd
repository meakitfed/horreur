class_name WeaponFx
extends Node3D
## Ce qui se voit et s'entend d'un coup, chez tous (« Fx » de SurvivalWeapons), d'après la diffusion
## « weapon_fx » [pair, objet, genre, départ, arrivée, touché, vitesse, durée] :
## - geste (HandAction de la prise : frappe, estoc, lancer) : déjà parti au clic du joueur
##   (WeaponController, begin_gesture) ; rejoué ici seulement s'il manque (coup décidé par l'hôte) ;
## - corps à corps : son d'impact au point touché (si touché) ;
## - lancer : l'objet vole sur la même cloche que celle de l'hôte (WeaponThrow), son à l'arrivée.

## Objets en vol affichés : [visuel, départ, vitesse, durée, temps écoulé, son, volume, hauteur].
var _flying: Array[Array] = []
var weapons: SurvivalWeapons


func _init() -> void:
	name = &"Fx"


func apply(args: Array) -> void:
	if args.size() < 8:
		return
	var peer: int = int(args[0])
	var def: ItemDef = SurvivalRegistry.item(StringName(args[1]))
	var w: WeaponComponent = WeaponComponent.of(ItemStack.new(def.id)) if def != null else null
	if w == null:
		return
	var player: Node3D = weapons._player(peer) if weapons != null else null
	var local: bool = player != null and player.has_method(&"is_local_player") and bool(player.call(&"is_local_player"))
	if player != null and not local:
		var avatar: PlayerAvatar = player.call(&"avatar") as PlayerAvatar if player.has_method(&"avatar") else null
		if avatar != null and not avatar.actions.is_playing(action_of(def)):
			avatar.act(action_of(def))
	if int(args[2]) == WeaponComponent.Kind.THROW:
		_launch(def, w, args[3] as Vector3, args[6] as Vector3, float(args[7]))
	elif bool(args[5]):
		play_sound(w, args[4] as Vector3)


## Action d'attaque d'un objet : lancer pour une arme de lancer, sinon celle de sa prise.
static func action_of(def: ItemDef) -> StringName:
	var w: WeaponComponent = def.component(WeaponComponent) as WeaponComponent if def != null else null
	if w != null and w.kind == WeaponComponent.Kind.THROW:
		return &"throw"
	var g: GripDef = GripLibrary.of(def)
	return g.attack_action if g != null else &"strike"


## Son d'impact positionné.
func play_sound(w: WeaponComponent, at: Vector3) -> void:
	if w.impact_sound == null or not is_inside_tree():
		return
	var p := AudioStreamPlayer3D.new()
	p.stream = w.impact_sound
	p.volume_db = w.impact_volume_db
	p.pitch_scale = maxf(w.impact_pitch, 0.05)
	p.max_distance = maxf(w.noise * 2.0, 20.0)
	if AudioServer.get_bus_index(&"SFX") >= 0:
		p.bus = &"SFX"
	add_child(p)
	p.global_position = at
	p.finished.connect(p.queue_free)
	p.play()


func _launch(def: ItemDef, w: WeaponComponent, origin: Vector3, vel: Vector3, time: float) -> void:
	var v: Node3D = def.make_visual()
	add_child(v)
	v.global_position = origin
	_flying.append([v, origin, vel, time, 0.0, w])


func _process(dt: float) -> void:
	for i: int in range(_flying.size() - 1, -1, -1):
		var f: Array = _flying[i]
		var v: Node3D = f[0]
		f[4] = float(f[4]) + dt
		var t: float = minf(float(f[4]), float(f[3]))
		if is_instance_valid(v):
			v.global_position = WeaponThrow.position_at(f[1] as Vector3, f[2] as Vector3, t)
			v.rotate_object_local(Vector3.RIGHT, dt * 12.0)
		if float(f[4]) >= float(f[3]):
			_flying.remove_at(i)
			if is_instance_valid(v):
				play_sound(f[5] as WeaponComponent, v.global_position)
				v.queue_free()


## Objets en vol affichés (tests).
func flying_count() -> int:
	return _flying.size()
