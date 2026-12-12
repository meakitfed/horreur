class_name WeaponFx
extends Node3D
## Ce qui se voit et s'entend d'un coup, chez tous (« Fx » de SurvivalWeapons), d'après la diffusion
## « weapon_fx » [pair, objet, genre, départ, arrivée, touché, vitesse, durée] :
## - geste du personnage (CharacterAnimator) et arme en main qui frappe, pour les AUTRES joueurs
##   (le joueur local les a déjà joués à son clic : WeaponController) ;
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
		play_gesture(player, w)
	if int(args[2]) == WeaponComponent.Kind.THROW:
		_launch(def, w, args[3] as Vector3, args[6] as Vector3, float(args[7]))
	elif bool(args[5]):
		play_sound(w, args[4] as Vector3)


## Geste d'attaque d'un joueur : corps (CharacterAnimator) et objet en main qui frappe.
static func play_gesture(player: Node3D, w: WeaponComponent) -> void:
	var avatar: Variant = player.call(&"avatar") if player.has_method(&"avatar") else null
	if avatar is PlayerAvatar:
		(avatar as PlayerAvatar).gesture(w.gesture)
	swing(HeldItemView.held_on(player), w.kind == WeaponComponent.Kind.THROW)


## Objet en main qui frappe (élan vers l'avant puis retour) ou qui part (lancer : masqué un instant).
static func swing(holder: Node3D, thrown: bool) -> void:
	if holder == null or not holder.is_inside_tree():
		return
	if not holder.has_meta(&"weapon_rest"):  # repos d'origine (un coup peut partir en plein élan)
		holder.set_meta(&"weapon_rest", [holder.position, holder.rotation])
	var rest: Array = holder.get_meta(&"weapon_rest")
	var base_pos: Vector3 = rest[0]
	var base_rot: Vector3 = rest[1]
	var t: Tween = holder.create_tween()
	if thrown:
		t.tween_property(holder, ^"position", base_pos + Vector3(0.0, 0.15, -0.25), 0.12)
		t.tween_callback(func() -> void: holder.visible = false)
		t.tween_interval(0.5)
		t.tween_callback(func() -> void:
			holder.position = base_pos
			holder.visible = true)
		return
	t.tween_property(holder, ^"rotation", base_rot + Vector3(-1.1, 0.5, 0.0), 0.08).set_ease(Tween.EASE_OUT)
	t.parallel().tween_property(holder, ^"position", base_pos + Vector3(-0.12, 0.05, -0.22), 0.08)
	t.tween_property(holder, ^"rotation", base_rot, 0.22).set_trans(Tween.TRANS_SINE)
	t.parallel().tween_property(holder, ^"position", base_pos, 0.22).set_trans(Tween.TRANS_SINE)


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
