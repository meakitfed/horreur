extends WeatherEffect
## Éclairs et tonnerre. Les éclairs suivent un processus de Poisson (lightning_per_minute).
## Un éclair : flash d'une DirectionalLight3D orientée vers l'impact (ombres nettes, plusieurs
## pulsations), `weather.flash` pour les autres effets (ciel, brouillard, pluie), global
## weather_lightning, signal lightning_struck ; puis le tonnerre, retardé de distance / 343 s,
## plus fort et plus sec quand l'impact est proche.

const SPEED_OF_SOUND: float = 343.0
const THUNDER_CLOSE: Array[AudioStream] = [
	preload("res://weather/audio/thunder_close_0.wav"),
	preload("res://weather/audio/thunder_close_1.wav"),
]
const THUNDER_FAR: Array[AudioStream] = [
	preload("res://weather/audio/thunder_far_0.wav"),
	preload("res://weather/audio/thunder_far_1.wav"),
]
## Distance sous laquelle le tonnerre est un claquement proche.
const CLOSE_DISTANCE: float = 1200.0

var _light := DirectionalLight3D.new()
var _until_next: float = -1.0
## Courbe du flash en cours : temps écoulé et instants/forces des pulsations.
var _flash_time: float = -1.0
var _pulses: PackedVector2Array = []
var _strength: float = 0.0
## Tonnerres en attente : [délai restant, distance].
var _pending: Array[Vector2] = []
var _players: Array[AudioStreamPlayer] = []


func id() -> StringName:
	return &"lightning"


func setup() -> void:
	_light.name = "Flash"
	_light.light_color = Color(0.78, 0.84, 1.0)
	_light.light_energy = 0.0
	_light.light_volumetric_fog_energy = 2.0
	_light.shadow_enabled = true
	_light.directional_shadow_max_distance = 80.0
	_light.visible = false
	add_child(_light)
	for i: int in 3:
		var p := AudioStreamPlayer.new()
		p.bus = &"Ambience"
		add_child(p)
		_players.append(p)


func apply(state: WeatherPreset, delta: float) -> void:
	if state.lightning_per_minute > 0.001:
		if _until_next < 0.0:
			_until_next = _next_interval(state.lightning_per_minute)
		_until_next -= delta
		if _until_next <= 0.0:
			_until_next = _next_interval(state.lightning_per_minute)
			_strike(state)
	else:
		_until_next = -1.0
	_update_flash(state, delta)
	_update_thunder(state, delta)


## Éclair immédiat (bouton du HUD, scripts).
func strike() -> void:
	_strike(weather.state)


func _next_interval(per_minute: float) -> float:
	return -log(1.0 - weather.rng.randf() * 0.999) * 60.0 / per_minute


func _strike(state: WeatherPreset) -> void:
	var rng: RandomNumberGenerator = weather.rng
	var lo: float = minf(state.lightning_min_distance, state.lightning_max_distance)
	var hi: float = maxf(state.lightning_min_distance, state.lightning_max_distance)
	# Plus d'impacts lointains que proches (aire croissante avec la distance).
	var distance: float = sqrt(lerpf(lo * lo, hi * hi, rng.randf()))
	var azimuth: float = rng.randf() * TAU
	var dir := Vector3(cos(azimuth), 0.0, sin(azimuth))
	var elevation: float = deg_to_rad(rng.randf_range(25.0, 65.0))
	# La lumière vient de l'impact : elle pointe de l'impact vers le joueur.
	var from: Vector3 = (dir * cos(elevation) + Vector3.UP * sin(elevation)).normalized()
	_light.basis = Basis.looking_at(-from, Vector3.UP if absf(from.y) < 0.99 else Vector3.FORWARD)
	# Flash plus fort de près : 1 à 300 m, environ 0,3 à 5 km.
	_strength = clampf(pow(300.0 / distance, 0.45), 0.15, 1.0)
	_pulses.clear()
	var t: float = 0.0
	for i: int in rng.randi_range(2, 4):
		_pulses.append(Vector2(t, rng.randf_range(0.55, 1.0) if i > 0 else 1.0))
		t += rng.randf_range(0.06, 0.22)
	_flash_time = 0.0
	_pending.append(Vector2(distance / SPEED_OF_SOUND, distance))
	weather.lightning_struck.emit(distance, dir)


func _update_flash(state: WeatherPreset, delta: float) -> void:
	var f: float = 0.0
	if _flash_time >= 0.0:
		_flash_time += delta
		var alive: bool = false
		for p: Vector2 in _pulses:
			var dt: float = _flash_time - p.x
			if dt < 0.0:
				alive = true
			elif dt < 0.35:
				alive = true
				# Montée en 15 ms, décroissance rapide avec un peu de scintillement.
				var pulse: float = minf(dt / 0.015, 1.0) * exp(-dt * 14.0)
				f = maxf(f, pulse * p.y)
		if not alive:
			_flash_time = -1.0
	f *= _strength
	weather.flash = f
	weather.set_global(&"weather_lightning", f)
	_light.visible = f > 0.002
	_light.light_energy = f * state.lightning_brightness


func _update_thunder(state: WeatherPreset, delta: float) -> void:
	var i: int = _pending.size() - 1
	while i >= 0:
		var item: Vector2 = _pending[i]
		item.x -= delta
		if item.x <= 0.0:
			_play_thunder(state, item.y)
			_pending.remove_at(i)
		else:
			_pending[i] = item
		i -= 1


func _play_thunder(state: WeatherPreset, distance: float) -> void:
	var rng: RandomNumberGenerator = weather.rng
	var player: AudioStreamPlayer = _players[0]
	for p: AudioStreamPlayer in _players:
		if not p.playing:
			player = p
			break
	var pool: Array[AudioStream] = THUNDER_CLOSE if distance < CLOSE_DISTANCE else THUNDER_FAR
	player.stream = pool[rng.randi() % pool.size()]
	# -6 dB par doublement de distance au-delà de 300 m, plus grave au loin.
	player.volume_db = state.thunder_volume_db - 6.0 * log(maxf(distance, 300.0) / 300.0) / log(2.0)
	player.pitch_scale = clampf(1.05 - distance / 20000.0, 0.7, 1.1) * rng.randf_range(0.93, 1.05)
	player.play()
