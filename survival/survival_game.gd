class_name SurvivalGame
extends Node
## Boucle de survie : assemble le module (seul contact avec main.gd, nœud « Survival »).
## - ajoute un SurvivorStats sous chaque Players/<id> (chez tous ; l'hôte en est l'autorité) ;
## - rendu local du joueur local : PerceptionFX (vue), AudioFX (ouïe), BodyFX (vitesse, course) ;
## - réseau : SurvivalSync (« Sync »). main.gd appelle send_all_to(peer) quand un monde est prêt ;
## - objets : SurvivalItems (« Items » : inventaires, ramassage, lâcher, butin des maisons), barre
##   rapide (Hotbar). Le butin suit chaque monde généré par le nœud frère « World » (World.generated) ;
## - nourriture et maladies : SurvivalFood (« Food ») ; recettes (cuire au réchaud) : SurvivalRecipes ;
## - maisons sûres et barricade de la porte d'entrée : SurvivalShelter (« Shelter », is_protected).
## Les phases suivantes ajoutent leurs systèmes ici (enfants), jamais dans main.gd.

const NODE_NAME: StringName = &"Survival"

var tuning: SurvivalTuning
## Nœud parent des joueurs (Players de main.tscn).
var players: Node
var sync: SurvivalSync
var perception_fx: PerceptionFX
var audio_fx: AudioFX
var body_fx: BodyFX
var items: SurvivalItems
var hotbar: Hotbar
var food: SurvivalFood
var recipes: SurvivalRecipes
var shelter: SurvivalShelter


## Crée le module pour ce nœud de joueurs (à ajouter comme enfant de la scène de partie).
static func create(players_node: Node, t: SurvivalTuning = null) -> SurvivalGame:
	var g := SurvivalGame.new()
	g.name = NODE_NAME
	g.players = players_node
	g.tuning = t if t != null else SurvivalRegistry.tuning()
	return g


func _ready() -> void:
	if tuning == null:
		tuning = SurvivalRegistry.tuning()
	sync = SurvivalSync.new()
	sync.game = self
	add_child(sync)
	perception_fx = PerceptionFX.new(tuning)
	add_child(perception_fx)
	audio_fx = AudioFX.new(tuning)
	add_child(audio_fx)
	body_fx = BodyFX.new()
	add_child(body_fx)
	items = SurvivalItems.new()
	items.game = self
	add_child(items)
	hotbar = Hotbar.new(items)
	add_child(hotbar)
	food = SurvivalFood.new()
	food.game = self
	add_child(food)
	recipes = SurvivalRecipes.new()
	recipes.game = self
	add_child(recipes)
	shelter = SurvivalShelter.new()
	shelter.game = self
	add_child(shelter)
	var world: Node = get_parent().get_node_or_null(^"World") if get_parent() != null else null
	if world != null and world.has_signal(&"generated"):
		world.connect(&"generated", func(_ctx: Variant) -> void: bind_world(world))
		if world.get(&"ctx") != null:
			bind_world(world)
	if players != null:
		for p: Node in players.get_children():
			_attach(p)
		players.child_entered_tree.connect(func(p: Node) -> void: _attach.call_deferred(p))


## Nouveau monde (racine de sa génération) : butin, maisons sûres.
func bind_world(world_root: Node) -> void:
	items.bind_world(world_root)
	shelter.bind_world(world_root)


## Ajoute ses stats à un joueur (une fois) ; branche le rendu local sur le joueur local.
func _attach(p: Node) -> void:
	if not is_instance_valid(p) or not (p is CharacterBody3D) or not p.has_method(&"is_local_player"):
		return
	var stats: SurvivorStats = SurvivorStats.of(p)
	if stats == null:
		stats = SurvivorStats.new(tuning)
		p.add_child(stats)
	if bool(p.call(&"is_local_player")):
		perception_fx.stats = stats
		audio_fx.stats = stats
		body_fx.player = p as CharacterBody3D
		body_fx.stats = stats


## Stats d'un joueur (nœud joueur).
func stats_of(player: Node) -> SurvivorStats:
	return SurvivorStats.of(player)


## Stats du joueur d'un pair (Players/<id>).
func stats_of_peer(peer: int) -> SurvivorStats:
	if players == null:
		return null
	return SurvivorStats.of(players.get_node_or_null(NodePath(str(peer))))


func local_stats() -> SurvivorStats:
	return body_fx.stats if body_fx != null else null


func all_stats() -> Array[SurvivorStats]:
	var out: Array[SurvivorStats] = []
	if players == null:
		return out
	for p: Node in players.get_children():
		var s: SurvivorStats = SurvivorStats.of(p)
		if s != null:
			out.append(s)
	return out


## Hôte : applique un effet (id du registre) au joueur d'un pair.
func apply_effect(peer: int, effect_id: StringName, count: int = 1) -> EffectInstance:
	var s: SurvivorStats = stats_of_peer(peer)
	return s.apply_effect(effect_id, count) if s != null else null


## Hôte : état complet pour un pair dont le monde vient d'être prêt.
func send_all_to(peer: int) -> void:
	sync.send_all_to(peer)
