class_name VoicePlayback
extends AudioStreamPlayer3D
## Voix d'un joueur distant : son 3D placé à sa tête (vocal de proximité, bus « Voice »).
## Reçoit des paquets Steam compressés (push_compressed) ou du PCM 16 bits mono (push_pcm16).

## Fréquence de décodage demandée à Steam (le décodeur accepte 11025..48000).
const SAMPLE_RATE: int = 24000
const DECODE_BUFFER: int = 20480

## Volume de la voix reçue (0..1), retombe dans le silence : mouvement de tête (CharacterLook).
var level: float = 0.0
var _playback: AudioStreamGeneratorPlayback


## Crée la voix sous la tête du joueur (une seule fois).
static func attach(player: Node3D) -> VoicePlayback:
	var head: Node3D = player.get_node_or_null(^"Head") as Node3D
	var parent: Node3D = head if head != null else player
	var existing: VoicePlayback = parent.get_node_or_null(^"Voice") as VoicePlayback
	if existing != null:
		return existing
	var v := VoicePlayback.new()
	v.name = &"Voice"
	parent.add_child(v)
	return v


func _ready() -> void:
	var gen := AudioStreamGenerator.new()
	gen.mix_rate = SAMPLE_RATE
	gen.buffer_length = 0.4
	stream = gen
	bus = &"Voice" if AudioServer.get_bus_index(&"Voice") >= 0 else &"Master"
	# Proximité : pleine voix à quelques mètres, presque inaudible vers 30 m.
	unit_size = 4.0
	max_distance = 32.0
	attenuation_filter_cutoff_hz = 6000.0
	attenuation_filter_db = -12.0
	play()
	_playback = get_stream_playback() as AudioStreamGeneratorPlayback


func _process(delta: float) -> void:
	level = move_toward(level, 0.0, delta * 3.0)


func _exit_tree() -> void:
	AudioQuiesce.retire(self)  # Générateur gardé le temps que le fil audio lâche la lecture.
	_playback = null


## Paquet compressé par Steam (Steam.getVoice chez l'émetteur).
func push_compressed(data: PackedByteArray) -> void:
	if not ClassDB.class_exists(&"Steam"):
		return
	var r: Dictionary = Steam.decompressVoice(data, SAMPLE_RATE, DECODE_BUFFER)
	if r.is_empty() or int(r.get("result", -1)) != 0:
		return
	var size: int = int(r.get("size", 0))
	var pcm: PackedByteArray = r.get("uncompressed", PackedByteArray())
	push_pcm16(pcm.slice(0, size))


## PCM signé 16 bits petit-boutiste, mono, à SAMPLE_RATE.
func push_pcm16(pcm: PackedByteArray) -> int:
	if _playback == null:
		return 0
	var count: int = mini(pcm.size() / 2, _playback.get_frames_available())
	if count <= 0:
		return 0
	var frames := PackedVector2Array()
	frames.resize(count)
	var power: float = 0.0
	for i: int in count:
		var s: float = pcm.decode_s16(i * 2) / 32768.0
		frames[i] = Vector2(s, s)
		power += s * s
	level = maxf(level, clampf(sqrt(power / count) * 6.0, 0.0, 1.0))
	_playback.push_buffer(frames)
	return count
