extends WeatherEffect
## Son de la pluie : deux boucles (pluie fine, averse) mélangées selon l'intensité, sur le bus
## Ambience (déjà filtré en passe-bas quand le joueur est à l'intérieur : on entend alors la
## pluie étouffée par les murs). Les lecteurs sont en pause sans pluie.
## Le tonnerre est joué par l'effet « lightning », le vent par l'effet « wind ».

const LIGHT_LOOP: AudioStreamWAV = preload("res://weather/audio/rain_light_loop.wav")
const HEAVY_LOOP: AudioStreamWAV = preload("res://weather/audio/rain_heavy_loop.wav")
const SILENT_DB: float = -60.0

var _light := AudioStreamPlayer.new()
var _heavy := AudioStreamPlayer.new()


func id() -> StringName:
	return &"rain_audio"


func setup() -> void:
	for pair: Array in [[_light, LIGHT_LOOP, "RainLight"], [_heavy, HEAVY_LOOP, "RainHeavy"]]:
		var player: AudioStreamPlayer = pair[0]
		var wav: AudioStreamWAV = pair[1]
		_make_loop(wav)
		player.name = pair[2]
		player.stream = wav
		player.bus = &"Ambience"
		player.volume_db = SILENT_DB
		add_child(player)


func apply(state: WeatherPreset, _delta: float) -> void:
	var r: float = state.rain_intensity
	# Pluie fine présente dès la bruine, l'averse prend le relais au-dessus de 0,4.
	var light_gain: float = clampf(r / 0.25, 0.0, 1.0) * (1.0 - 0.6 * smoothstep(0.4, 0.9, r))
	var heavy_gain: float = smoothstep(0.3, 1.0, r)
	_set_gain(_light, light_gain * lerpf(0.5, 1.0, minf(r * 2.0, 1.0)), state.rain_volume_db)
	_set_gain(_heavy, heavy_gain, state.rain_volume_db)


func _set_gain(player: AudioStreamPlayer, gain: float, volume_db: float) -> void:
	if gain < 0.002:
		if player.playing:
			player.stream_paused = true
		return
	player.volume_db = volume_db + linear_to_db(gain)
	if not player.playing:
		player.play()
	player.stream_paused = false


static func _make_loop(wav: AudioStreamWAV) -> void:
	if wav.loop_mode != AudioStreamWAV.LOOP_FORWARD:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_begin = 0
		wav.loop_end = int(wav.get_length() * wav.mix_rate)
