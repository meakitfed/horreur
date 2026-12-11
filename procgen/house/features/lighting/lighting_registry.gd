class_name LightingRegistry
extends RefCounted
## Archétypes de l'éclairage (procgen/house/archetypes/lighting/) : luminaires, comportements des
## circuits, styles d'interrupteurs. Ajouter un archétype = 1 fichier .tres + 1 ligne ici.

const DIR := "res://procgen/house/archetypes/lighting/"

const FIXTURES: PackedStringArray = [
	DIR + "fixtures/bare_bulb.tres",
	DIR + "fixtures/pull_chain_socket.tres",
	DIR + "fixtures/bowl_flush.tres",
	DIR + "fixtures/enamel_pendant.tres",
	DIR + "fixtures/tube_batten.tres",
	DIR + "fixtures/caged_hanging_light.tres",
	DIR + "fixtures/hanging_industrial_lamp.tres",
	DIR + "fixtures/chandelier_01.tres",
	DIR + "fixtures/chandelier_02.tres",
	DIR + "fixtures/chandelier_03.tres",
	DIR + "fixtures/lantern_chandelier.tres",
	DIR + "fixtures/industrial_wall_lamp.tres",
	DIR + "fixtures/industrial_wall_sconce.tres",
	DIR + "fixtures/tulip_sconce.tres",
	DIR + "fixtures/table_lamp.tres",
	DIR + "fixtures/desk_lamp_arm.tres",
	DIR + "fixtures/floor_lamp.tres",
]

const BEHAVIOURS: PackedStringArray = [
	DIR + "behaviours/perfect.tres",
	DIR + "behaviours/slow_start.tres",
	DIR + "behaviours/flicker_start.tres",
	DIR + "behaviours/buzzing.tres",
	DIR + "behaviours/irregular_flicker.tres",
	DIR + "behaviours/burnout.tres",
	DIR + "behaviours/dim_yellow.tres",
	DIR + "behaviours/neon_strikes.tres",
	DIR + "behaviours/dead.tres",
	DIR + "behaviours/auto_off.tres",
]

const SWITCHES: PackedStringArray = [
	DIR + "switches/porcelain_rotary.tres",
	DIR + "switches/brass_toggle.tres",
	DIR + "switches/bakelite_toggle.tres",
	DIR + "switches/bakelite_rocker.tres",
]

static var _cache: Dictionary = {}


static func fixtures() -> Array[LightFixture]:
	var out: Array[LightFixture] = []
	for r: Resource in _load(FIXTURES):
		out.append(r as LightFixture)
	return out


static func behaviours() -> Array[LightBehaviour]:
	var out: Array[LightBehaviour] = []
	for r: Resource in _load(BEHAVIOURS):
		out.append(r as LightBehaviour)
	return out


static func switches() -> Array[LightSwitchStyle]:
	var out: Array[LightSwitchStyle] = []
	for r: Resource in _load(SWITCHES):
		out.append(r as LightSwitchStyle)
	return out


static func behaviour(id: StringName) -> LightBehaviour:
	for b: LightBehaviour in behaviours():
		if b.id == id:
			return b
	return null


static func _load(paths: PackedStringArray) -> Array[Resource]:
	var out: Array[Resource] = []
	for p: String in paths:
		if not _cache.has(p):
			_cache[p] = load(p)
		out.append(_cache[p] as Resource)
	return out
