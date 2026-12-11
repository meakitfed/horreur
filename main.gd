extends Node3D
## Scène de partie : ambiance, génération du monde, joueurs, régénération (touche G, hôte seulement).
## Capture par un monstre : comportement par défaut du module (Attack.auto_release) :
## écran noir, puis la vue revient au joueur et le monstre s'éloigne.
## Réseau (autoload Net, facultatif : sans lui, partie solo) :
## - chaque machine crée tous les joueurs de la liste (Players/<id de pair>) et ne pilote que le sien ;
## - l'hôte choisit la graine et l'envoie ; chaque machine génère le même monde chez elle, puis le
##   signale (NetPeers.world_ready) : l'hôte lui envoie alors l'état des monstres et la météo ;
## - les interactions passent par NetInteract (rejouées chez tous) ; la voix par VoiceCapture / VoicePlayback.

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const PAUSE_SCENE: PackedScene = preload("res://menu/pause_menu.tscn")
## Écart latéral entre les joueurs au point d'apparition (m).
const SPAWN_SPACING: float = 1.3

@export var world_seed: int = 1

## Joueur de cette machine.
var local_player: CharacterBody3D

var _net: Node
var _net_interact: NetInteract
var _voice: VoiceCapture
var _roster_ids: Array[int] = []
## Client : graine en attente ou en cours de génération (-1 : aucune).
var _pending_seed: int = -1

@onready var _wind: AudioStreamPlayer = $Wind
@onready var _world: World = $World
@onready var _players: Node3D = $Players
@onready var _seed_label: Label = $HUD/SeedLabel
@onready var _talk_label: Label = $HUD/TalkLabel


func _ready() -> void:
	# Le vent est une boucle sans couture : on la relance si l'import n'a pas activé le loop.
	if not _wind.finished.is_connected(_wind.play):
		_wind.finished.connect(_wind.play)
	Settings.ensure_loaded()
	_net = get_node_or_null(^"/root/Net")
	_net_interact = NetInteract.new()
	_net_interact.name = &"NetInteract"
	_net_interact.root = self
	_net_interact.players = _players
	add_child(_net_interact)
	Interactable.router = _net_interact.route

	_roster_ids = [multiplayer.get_unique_id()]
	if _net != null and bool(_net.get(&"in_game")):
		world_seed = int(_net.get(&"session_seed"))
		var roster: Dictionary = _net.get(&"roster")
		if not roster.is_empty():
			_roster_ids.clear()
			for id: Variant in roster:
				_roster_ids.append(int(id))
			_roster_ids.sort()
	for id: int in _roster_ids:
		_spawn_player(id)
	add_child(PAUSE_SCENE.instantiate())
	_talk_label.visible = false

	if _is_online():
		_net.connect(&"peer_left", _on_peer_left)
		_net.connect(&"voice_received", _on_voice_received)
		_net.connect(&"peer_scene_loaded", _on_peer_scene_loaded)
		_voice = VoiceCapture.new()
		_voice.name = &"VoiceCapture"
		_voice.sender = Callable(_net, &"send_voice")
		_voice.speaking_changed.connect(func(on: bool) -> void: _talk_label.visible = on)
		add_child(_voice)
		if WeatherController.active != null and multiplayer.is_server():
			WeatherController.active.preset_changed.connect(_on_weather_changed)
	if multiplayer.is_server():
		_regenerate(world_seed)
	else:
		_seed_label.text = "en attente de l'hôte…"
		_net.call(&"notify_scene_loaded")


func _exit_tree() -> void:
	if Interactable.router.is_valid() and Interactable.router.get_object() == _net_interact:
		Interactable.router = Callable()
	NetPeers.world_ready = PackedInt32Array()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"regenerate_world") and not event.is_echo() and not _world.busy and multiplayer.is_server():
		_regenerate(randi() % 1000000)


func _is_online() -> bool:
	return _net != null and bool(_net.call(&"is_online"))


func _spawn_player(id: int) -> void:
	var p: CharacterBody3D = PLAYER_SCENE.instantiate()
	p.name = str(id)
	p.set_multiplayer_authority(id)
	if id != multiplayer.get_unique_id():
		p.position = Vector3(0.0, -500.0, 0.0)  # Caché jusqu'à son premier état reçu.
	_players.add_child(p)
	if p.call(&"is_local_player"):
		local_player = p
	else:
		VoicePlayback.attach(p)


# --------------------------------------------------------------------------- génération partagée

## Hôte : nouveau monde pour tout le monde.
func _regenerate(new_seed: int) -> void:
	NetPeers.world_ready = PackedInt32Array()
	NetPeers.send(self, NetPeers.loaded, &"_rpc_generate", [new_seed])
	_generate_local(new_seed)


@rpc("authority", "reliable")
func _rpc_generate(new_seed: int) -> void:
	# La même graine peut arriver deux fois (chargement de la scène et lancement) : une seule génération.
	if _pending_seed == new_seed:
		return
	if not _world.busy and _world.ctx != null and _world.ctx.world_seed == new_seed:
		_rpc_world_ready.rpc_id(1, new_seed)
		return
	_pending_seed = new_seed
	while _world.busy:
		await get_tree().process_frame
	if _pending_seed != new_seed:
		return  # Une graine plus récente est arrivée entre-temps.
	await _generate_local(new_seed)
	if _pending_seed == new_seed:
		_pending_seed = -1
	if _world.ctx != null and _world.ctx.world_seed == new_seed:
		_rpc_world_ready.rpc_id(1, new_seed)


## Client -> hôte : mon monde (graine) est prêt.
@rpc("any_peer", "reliable")
func _rpc_world_ready(seed_value: int) -> void:
	var id: int = multiplayer.get_remote_sender_id()
	if seed_value != world_seed or NetPeers.world_ready.has(id):
		return
	NetPeers.world_ready.append(id)
	if WeatherController.active != null and WeatherController.active.target != null:
		_rpc_weather.rpc_id(id, WeatherController.active.target.display_name)


## Hôte : un client vient de charger la scène de partie, on lui donne la graine courante
## (même si l'hôte est encore en train de générer : chacun génère de son côté).
func _on_peer_scene_loaded(id: int) -> void:
	if multiplayer.is_server():
		_rpc_generate.rpc_id(id, world_seed)


## Génère le monde (étalé sur plusieurs images) puis place le joueur local au point d'apparition.
func _generate_local(new_seed: int) -> void:
	world_seed = new_seed
	_seed_label.text = "graine %d  ·  génération…" % new_seed
	# Nouveau monde pendant une capture : le monstre va disparaître avec l'ancien monde, on rend
	# d'abord la vue et le contrôle au joueur (sinon caméra du monstre libérée, joueur figé).
	if _world.ctx != null:
		for monster: Monster in _world.ctx.monsters:
			if is_instance_valid(monster) and monster.attack.active:
				monster.attack.release()
	local_player.process_mode = Node.PROCESS_MODE_DISABLED
	await _world.generate(new_seed)
	var spawn: Transform3D = _world.ctx.spawn
	var index: int = maxi(_roster_ids.find(multiplayer.get_unique_id()), 0)
	var lateral: float = (index - (_roster_ids.size() - 1) * 0.5) * SPAWN_SPACING
	local_player.global_position = spawn.origin + spawn.basis.x.normalized() * lateral
	local_player.rotation = Vector3(0.0, spawn.basis.get_euler().y, 0.0)
	local_player.velocity = Vector3.ZERO
	# L'ancienne zone intérieure a disparu avec l'ancien monde : ambiance extérieure.
	IndoorAudio.set_player_indoor(local_player, false)
	local_player.process_mode = Node.PROCESS_MODE_INHERIT
	# player_caught : on garde le comportement par défaut du module (vue rendue au joueur).
	for monster: Monster in _world.ctx.monsters:
		monster.attack.auto_release = true
	if multiplayer.is_server():
		_seed_label.text = "graine %d  ·  G : nouveau monde" % new_seed
	else:
		_seed_label.text = "graine %d" % new_seed


# --------------------------------------------------------------------------- joueurs, voix, météo

func _on_peer_left(id: int) -> void:
	var p: Node = _players.get_node_or_null(str(id))
	if p != null:
		p.queue_free()
	_roster_ids.erase(id)


func _on_voice_received(peer_id: int, data: PackedByteArray) -> void:
	var p: Node = _players.get_node_or_null(str(peer_id))
	if p == null:
		return
	var v: VoicePlayback = VoicePlayback.attach(p as Node3D)
	v.push_compressed(data)


func _on_weather_changed(preset: WeatherPreset) -> void:
	NetPeers.send(self, NetPeers.world_ready, &"_rpc_weather", [preset.display_name])


@rpc("authority", "reliable")
func _rpc_weather(preset_name: String) -> void:
	if WeatherController.active != null:
		WeatherController.active.set_preset_by_name(preset_name)
