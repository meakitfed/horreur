class_name PlaySound3DAction
extends EventAction
## Son positionné, joué chez tous : sur la porte d'entrée de la maison du joueur visé (`at_door`,
## à défaut sur lui), décalé de `offset` ; répété `repeats` fois toutes les `interval` s.

@export var stream: AudioStream
@export var at_door: bool = true
@export var offset: Vector3 = Vector3.ZERO
@export var repeats: int = 1
@export var interval: float = 0.5
@export var volume_db: float = 0.0
@export var pitch: float = 1.0


func run(ctx: DirectorContext, who: Node3D) -> void:
	if stream == null or who == null:
		return
	var pos: Vector3 = who.global_position
	if at_door and ctx.doors.has(who):
		pos = ctx.doors[who]
	ctx.director.play_sound(stream, pos + offset, maxi(repeats, 1), interval, volume_db, pitch)
