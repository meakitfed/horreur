class_name MineLightRegistry
extends RefCounted
## Archétypes de l'éclairage des mines (procgen/underground/lights/) : luminaires et commandes.
## Les comportements des circuits (démarrage lent, scintillement, ampoule qui claque…) sont ceux
## des maisons (LightingRegistry.BEHAVIOURS). Ajouter un archétype = 1 fichier .tres + 1 ligne ici
## (+ 1 ligne dans docs/CATALOGUE.md, section 6).

const DIR := "res://procgen/underground/lights/"

const FIXTURES: Array[MineLightFixture] = [
	preload("res://procgen/underground/lights/fixtures/mine_caged_lamp.tres"),
	preload("res://procgen/underground/lights/fixtures/mine_industrial_lamp.tres"),
	preload("res://procgen/underground/lights/fixtures/mine_bare_bulb.tres"),
	preload("res://procgen/underground/lights/fixtures/mine_bulb_string.tres"),
	preload("res://procgen/underground/lights/fixtures/mine_wall_lantern.tres"),
]

const SWITCHES: Array[MineLightSwitch] = [
	preload("res://procgen/underground/lights/switches/lever_box.tres"),
	preload("res://procgen/underground/lights/switches/knife_switch.tres"),
	preload("res://procgen/underground/lights/switches/generator.tres"),
]

const TUNING: MineLightTuning = preload("res://procgen/underground/lights/mine_light_tuning.tres")


static func fixture(id: StringName) -> MineLightFixture:
	for f: MineLightFixture in FIXTURES:
		if f.id == id:
			return f
	return null


static func switch_style(id: StringName) -> MineLightSwitch:
	for s: MineLightSwitch in SWITCHES:
		if s.id == id:
			return s
	return null
