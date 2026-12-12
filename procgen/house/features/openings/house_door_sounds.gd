class_name HouseDoorSounds
extends RefCounted
## Sons d'un battant de porte (HouseDoor) : grincement variable par porte (choisi, hauteur, force
## tirés de la graine de la porte), loquet, claquement à la fermeture, bruit sourd contre un obstacle.

const CREAKS: Array[AudioStream] = [
	preload("res://procgen/house/features/openings/audio/creak_0.wav"),
	preload("res://procgen/house/features/openings/audio/creak_1.wav"),
	preload("res://procgen/house/features/openings/audio/creak_2.wav"),
	preload("res://procgen/house/features/openings/audio/creak_3.wav"),
]
const LATCH := preload("res://procgen/house/features/openings/audio/latch.wav")
const SHUT := preload("res://procgen/house/features/openings/audio/close.wav")
const BUMP := preload("res://procgen/house/features/openings/audio/bump.wav")

var _door: Node3D
var _at := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _creakiness: float = 1.0
var _pitch: float = 1.0
var _creak: AudioStreamPlayer3D
var _fx: AudioStreamPlayer3D


## Tire le caractère sonore de la porte ; renvoie son ouverture habituelle (radians), tirée ensuite.
func setup(door: Node3D, sound_seed: int, at: Vector3) -> float:
	_door = door
	_at = at
	_rng.seed = sound_seed
	_creakiness = 0.0 if _rng.randf() < 0.15 else _rng.randf_range(0.35, 1.0)
	_pitch = _rng.randf_range(0.8, 1.2)
	return deg_to_rad(_rng.randf_range(80.0, 92.0))


func start_creak() -> void:
	if _creakiness <= 0.0 or not _door.is_inside_tree():
		return
	if _creak == null:
		_creak = _player("Creak")
	_creak.stream = CREAKS[_rng.randi() % CREAKS.size()]
	_creak.pitch_scale = _pitch * _rng.randf_range(0.92, 1.08)
	_creak.volume_db = -30.0
	_creak.play(_rng.randf_range(0.0, 0.25))


## Volume du grincement selon la vitesse angulaire (rad/s).
func update_creak(speed: float) -> void:
	if _creak == null or not _creak.playing:
		return
	var k: float = clampf(absf(speed) / 2.2, 0.08, 1.0) * _creakiness
	_creak.volume_db = linear_to_db(k) - 4.0


func stop_creak() -> void:
	if _creak != null:
		_creak.stop()


func play_fx(stream: AudioStream, gain: float) -> void:
	if _door == null or not _door.is_inside_tree():
		return
	if _fx == null:
		_fx = _player("Fx")
	_fx.stream = stream
	_fx.pitch_scale = _pitch * _rng.randf_range(0.95, 1.05)
	_fx.volume_db = linear_to_db(gain) - 2.0
	_fx.play()


func _player(node_name: String) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.name = node_name
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	p.unit_size = 3.0
	p.max_distance = 30.0
	p.position = _at
	_door.add_child(p)
	return p
