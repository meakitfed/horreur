class_name IndoorAudio
extends RefCounted
## Ambiance sonore intérieur/extérieur : bus des pas du joueur et filtre passe-bas du vent.


## Bascule l'état intérieur du joueur (appelé par les zones intérieures des maisons).
static func set_player_indoor(player: Node, inside: bool) -> void:
	if player.has_method(&"set_indoor"):
		player.call(&"set_indoor", inside)
	var bus: int = AudioServer.get_bus_index(&"Ambience")
	if bus >= 0:
		AudioServer.set_bus_effect_enabled(bus, 0, inside)
