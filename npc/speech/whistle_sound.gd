class_name WhistleSound
extends RefCounted
## Coup de sifflet de rappel fabriqué par le code : deux notes glissées (monte, puis haut-bas), souffle
## léger. Mono 16 bits, généré une fois. Purement sonore : graine fixe, sans lien avec le monde.

const RATE: int = 22050
const SECONDS: float = 0.75

static var _stream: AudioStreamWAV


static func stream() -> AudioStreamWAV:
	if _stream == null:
		_stream = _build()
	return _stream


## Joue le sifflet à la bouche d'un joueur, porté loin ; le lecteur s'efface à la fin.
static func play_on(player: Node3D, mouth: Vector3, tuning: SpeechTuning) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.stream = stream()
	p.bus = &"SFX" if AudioServer.get_bus_index(&"SFX") >= 0 else &"Master"
	p.volume_db = tuning.whistle_volume_db
	p.unit_size = tuning.whistle_unit_size
	p.max_distance = tuning.whistle_radius
	player.add_child(p)
	p.global_position = mouth
	p.finished.connect(p.queue_free)
	p.play()
	return p


static func _build() -> AudioStreamWAV:
	var n: int = int(SECONDS * RATE)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1954
	var data := PackedByteArray()
	data.resize(n * 2)
	var phase: float = 0.0
	var breath: float = 0.0
	for i: int in n:
		var t: float = float(i) / RATE
		var first: bool = t < 0.26
		var k: float = t / 0.26 if first else (t - 0.32) / 0.43
		var env: float = smoothstep(0.0, 0.12, k) * (1.0 - smoothstep(0.75, 1.0, k))
		var freq: float = lerpf(1500.0, 2300.0, smoothstep(0.0, 1.0, k)) if first else 1750.0 + 1000.0 * sin(PI * clampf(k, 0.0, 1.0))
		phase += TAU * (freq + 14.0 * sin(TAU * 7.0 * t)) / RATE
		breath += (rng.randf_range(-1.0, 1.0) - breath) * 0.5
		var v: float = (sin(phase) * 0.62 + sin(phase * 2.0) * 0.06 + breath * 0.09) * env
		data.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 32767.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
