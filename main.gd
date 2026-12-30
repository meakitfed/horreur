extends Node3D
## Scène de partie : ambiance, génération du monde, joueurs, régénération (touche G, hôte seulement).
## Capture par un monstre : comportement par défaut du module (Attack.auto_release) :
## écran noir, puis la vue revient au joueur et le monstre s'éloigne.
## Réseau (autoload Net, facultatif : sans lui, partie solo) :
## - chaque machine crée tous les joueurs de la liste (Players/<id de pair>) et ne pilote que le sien ;
## - l'hôte choisit la graine et l'envoie ; chaque machine génère le même monde chez elle, puis le
##   signale (NetPeers.world_ready) : l'hôte lui envoie alors l'état des monstres et la météo ;
## - les interactions passent par NetInteract (rejouées chez tous) ; la voix par VoiceCapture / VoicePlayback.
## Début de partie : chacun attend dans la camionnette (intro/van, VanIntro) pendant la génération.
## L'hôte donne le départ (_rpc_leave_van) quand son monde est prêt, celui de chaque client aussi
## (NetPeers.world_ready) et que le message radio est fini ; chaque machine part quand elle a reçu le
## départ et fini son propre monde : fondu au noir, puis point d'apparition.
## Monstres procéduraux : PMSpawner (« ProcMonsters ») en fait apparaître pendant la partie, à
## partir de la sortie de la camionnette (décision de l'hôte, construits chez chacun).
## Survie : SurvivalGame (« Survival », survival/) ; état envoyé à chaque monde prêt.
## Chien : CompanionGame (« Companions », companions/) ; paroles des joueurs : SpeechBus (« Speech », npc/).
## Solo (debug) : graine réutilisée au lancement suivant (WorldCache) ; F6 : visite des caves (CellarTour).
## Option « Voix vers texte » : écoute permanente du joueur local (net/voice/text/).

const PLAYER_SCENE: PackedScene = preload("res://player/player.tscn")
const PAUSE_SCENE: PackedScene = preload("res://menu/pause_menu.tscn")
## Écart latéral entre les joueurs au point d'apparition (m).
const SPAWN_SPACING: float = 1.3
## Hôte : attente maximale des autres joueurs après son propre monde prêt (s), puis départ quand même
## (un client en retard quitte la camionnette dès que son monde est prêt).
const VAN_WAIT_MAX: float = 60.0

@export var world_seed: int = 1

## Joueur de cette machine.
var local_player: CharacterBody3D

var _net: Node
var _net_interact: NetInteract
var _voice: VoiceCapture
var _roster_ids: Array[int] = []
## Client : graine en attente ou en cours de génération (-1 : aucune).
var _pending_seed: int = -1
## Camionnette du début de partie (null une fois descendu).
var _van: VanIntro
## Monde local prêt pendant l'intro ; client : départ reçu de l'hôte ; hôte : départ donné / délai écoulé.
var _van_world_ready: bool = false
var _van_go: bool = false
var _van_wait_over: bool = false
## Apparitions de monstres procéduraux pendant la partie.
var _pm_spawner: PMSpawner
var _survival: SurvivalGame
var _companions: CompanionGame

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
	_pm_spawner = PMSpawner.new()
	_pm_spawner.name = &"ProcMonsters"
	add_child(_pm_spawner)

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
	_survival = SurvivalGame.create(_players)
	add_child(_survival)
	_companions = CompanionGame.create(_players, _survival)
	add_child(_companions)
	add_child(SpeechBus.create(_players))
	_board_van()
	add_child(PAUSE_SCENE.instantiate())
	if OS.is_debug_build():
		var tour := CellarTour.new()
		tour.name = &"CellarTour"
		tour.source = func() -> Array:
			return [] if _world.busy or _van != null else [_world.ctx, local_player]
		add_child(tour)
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
	if SpeechEngine.available() and DisplayServer.get_name() != "headless":
		var voice_text := VoiceTextOverlay.new()
		voice_text.name = &"VoiceText"
		voice_text.capture = _voice
		add_child(voice_text)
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
	if event.is_action_pressed(&"regenerate_world") and not event.is_echo() and get_viewport().gui_get_focus_owner() == null and not _world.busy and _van == null and multiplayer.is_server():
		_regenerate(WorldLibrary.pick())


func _is_online() -> bool:
	return _net != null and bool(_net.call(&"is_online"))


## Partie solo lancée depuis le menu (ni scène lancée seule, ni réseau).
func _is_solo_session() -> bool:
	return _net != null and bool(_net.get(&"in_game")) and not _is_online()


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
	_pm_spawner.send_all_to(id)
	_companions.send_all_to(id)  # Avant la survie : une balle peut être dans sa gueule.
	_survival.send_all_to(id)
	if WeatherController.active != null and WeatherController.active.target != null:
		_rpc_weather.rpc_id(id, WeatherController.active.target.display_name)
	_try_leave_van()


## Hôte : un client vient de charger la scène de partie, on lui donne la graine courante
## (même si l'hôte est encore en train de générer : chacun génère de son côté).
func _on_peer_scene_loaded(id: int) -> void:
	if multiplayer.is_server():
		_rpc_generate.rpc_id(id, world_seed)
		if _van_go:
			_rpc_leave_van.rpc_id(id)  # Arrivé après le départ : il descend dès son monde prêt.


## Génère le monde (étalé sur plusieurs images) puis place le joueur local au point d'apparition
## (pendant l'intro : quand la camionnette s'arrête).
func _generate_local(new_seed: int) -> void:
	world_seed = new_seed
	_van_world_ready = false
	_seed_label.text = "graine %d  ·  génération…" % new_seed
	# Nouveau monde pendant une capture : le monstre va disparaître avec l'ancien monde, on rend
	# d'abord la vue et le contrôle au joueur (sinon caméra du monstre libérée, joueur figé).
	if _world.ctx != null:
		for monster: Monster in _world.ctx.monsters:
			if is_instance_valid(monster) and monster.attack.active:
				monster.attack.release()
	if _van == null:
		local_player.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		# La camionnette s'affiche d'abord ; la génération (et son préchargement) vient ensuite.
		await get_tree().process_frame
		await get_tree().process_frame
	_pm_spawner.clear()
	_companions.clear()
	await _world.generate(new_seed)
	if _is_solo_session():
		WorldCache.remember(new_seed)  # Réutilisé au prochain lancement solo (debug).
	_pm_spawner.bind_world(_world.ctx)
	# player_caught : on garde le comportement par défaut du module (vue rendue au joueur).
	for monster: Monster in _world.ctx.monsters:
		monster.attack.auto_release = true
	if multiplayer.is_server():
		_seed_label.text = "graine %d  ·  G : nouveau monde" % new_seed
	else:
		_seed_label.text = "graine %d" % new_seed
	if _van != null:
		_van_world_ready = true
		if multiplayer.is_server():
			get_tree().create_timer(VAN_WAIT_MAX).timeout.connect(func() -> void:
				_van_wait_over = true
				_try_leave_van())
		_try_leave_van()
	else:
		_place_at_spawn()


## Place le joueur local au point d'apparition du monde courant et lui rend le contrôle.
func _place_at_spawn() -> void:
	var spawn: Transform3D = _world.ctx.spawn
	var index: int = maxi(_roster_ids.find(multiplayer.get_unique_id()), 0)
	var lateral: float = (index - (_roster_ids.size() - 1) * 0.5) * SPAWN_SPACING
	local_player.global_position = spawn.origin + spawn.basis.x.normalized() * lateral
	local_player.rotation = Vector3(0.0, spawn.basis.get_euler().y, 0.0)
	local_player.velocity = Vector3.ZERO
	# L'ancienne zone intérieure a disparu avec l'ancien monde : ambiance extérieure.
	IndoorAudio.set_player_indoor(local_player, false)
	local_player.process_mode = Node.PROCESS_MODE_INHERIT
	_pm_spawner.start()
	_companions.start(_world.ctx)


# --------------------------------------------------------------------------- camionnette (intro)

func _board_van() -> void:
	_van = VanIntro.new()
	_van.name = &"VanIntro"
	add_child(_van)
	_van.board(local_player, maxi(_roster_ids.find(multiplayer.get_unique_id()), 0))
	_van.radio_finished.connect(_try_leave_van)


## Vrai tant que les joueurs sont dans la camionnette du début de partie.
func in_van() -> bool:
	return _van != null


## Départ de la camionnette si tout est prêt (appelé à chaque événement qui peut le débloquer).
func _try_leave_van() -> void:
	if _van == null or _van.leaving or not _van_world_ready or not _van.radio_done:
		return
	if multiplayer.is_server():
		if not _van_wait_over:
			for id: int in _roster_ids:
				if id != multiplayer.get_unique_id() and not NetPeers.world_ready.has(id):
					return
		_van_go = true
		NetPeers.send(self, NetPeers.loaded, &"_rpc_leave_van")
	elif not _van_go:
		return
	var van: VanIntro = _van
	await van.leave(_place_at_spawn)
	if _van == van:
		_van = null


## Hôte -> clients : la camionnette s'arrête (chacun descend quand son monde est prêt).
@rpc("authority", "reliable")
func _rpc_leave_van() -> void:
	_van_go = true
	_try_leave_van()


# --------------------------------------------------------------------------- joueurs, voix, météo

func _on_peer_left(id: int) -> void:
	var p: Node = _players.get_node_or_null(str(id))
	if p != null:
		p.queue_free()
	_roster_ids.erase(id)
	_try_leave_van()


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
