class_name SandboxHall
extends RefCounted
## Tableau du joueur, au milieu du hall, face au point d'arrivée ; mode d'emploi au dos.

const GUIDE := "E : appuyer   ·   Origine (Home) : retour ici   ·   Échap : pause, menu\nEntrée ou la voix : parler au chien   ·   B : siffler   ·   Tab : sac   ·   X : lâcher"


static func build(s: Sandbox) -> void:
	var stand := Node3D.new()
	stand.name = &"Stand"
	s.site.add_child(stand)
	s.kit.block(stand, Vector3(4.4, 2.7, 0.2), Vector3(0.0, 1.35, 0.0), s.tuning.wall_color)
	var p: SandboxPanel = SandboxPanel.create(s, "JOUEUR", 8, 2)
	p.position.z = 0.13
	stand.add_child(p)
	p.lever(&"joueur/invincible", "Invincible", true, func(on: bool, _by: Node3D) -> void: s.care.invincible = on)
	p.lever(&"joueur/gele", "Faim et fatigue gelées", true, func(on: bool, _by: Node3D) -> void: s.care.frozen = on)
	p.button(&"joueur/soin", "Soin complet", func(_by: Node3D) -> void: s.care.heal())
	p.lever(&"joueur/nuit_noire", "Nuit noire", false, func(on: bool, _by: Node3D) -> void: s.set_dark(on))
	var t: SurvivalTuning = s.game.tuning
	p.button(&"joueur/affame", "Affamé", func(_by: Node3D) -> void: s.care.set_needs(t.max_satiety * 0.1, s.game.local_stats().fatigue))
	p.button(&"joueur/epuise", "Épuisé", func(_by: Node3D) -> void: s.care.set_needs(s.game.local_stats().satiety, t.max_fatigue))
	p.button(&"joueur/vider", "Vider le sac", func(by: Node3D) -> void: _empty(s, by))
	p.button(&"joueur/hall", "Retour au hall", func(_by: Node3D) -> void: s.go_to_hall())
	s.kit.label(stand, GUIDE, Vector3(0.0, 0.75, 0.12), 0.085, 4.2)
	var back := Node3D.new()
	back.rotation.y = PI
	back.position.z = -0.12
	stand.add_child(back)
	var names := PackedStringArray()
	for r: SandboxRoom in s.site.rooms:
		names.append(r.title())
	s.kit.label(back, "BAC À SABLE\n%s" % "\n".join(names), Vector3(0.0, 1.4, 0.0), 0.19, 4.2)


static func _empty(s: Sandbox, by: Node3D) -> void:
	var peer: int = s.peer_of(by)
	for i: int in s.game.items.inventory_of(peer).size():
		s.game.items.set_slot(peer, i, null)
