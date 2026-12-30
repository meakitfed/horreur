extends SandboxRoom
## Heure, soleil, météo et événements du directeur. Sans toit ni mur du fond : on voit le ciel et la cour.


func id() -> StringName:
	return &"ciel"


func title() -> String:
	return "Ciel et événements"


func side() -> HallSide:
	return HallSide.SOUTH


func room_size() -> Vector2:
	var left: float = SandboxPanel.width_for(_time_count()) + SandboxPanel.width_for(SurvivalRegistry.EVENTS.size() + 1)
	return Vector2(9.0, maxf(maxf(left, SandboxPanel.width_for(WeatherRegistry.PRESETS.size() + 1)) + 1.6, 7.0))


func has_roof() -> bool:
	return false


func has_back_wall() -> bool:
	return false


func populate() -> void:
	var time_width: float = SandboxPanel.width_for(_time_count())
	var time: SandboxPanel = panel("Heure (le soleil tue dehors)", _time_count(), Wall.LEFT, 0.6 + time_width * 0.5)
	for phase: int in DayCycle.PHASE_NAMES.size():
		time.button(StringName("heure/%d" % phase), DayCycle.PHASE_NAMES[phase], func(_by: Node3D) -> void: set_phase(phase))
	time.lever(&"heure/passe", "Le temps passe", false, func(on: bool, _by: Node3D) -> void: sandbox.set_time_flowing(on))

	var events: Array[DirectorEvent] = SurvivalRegistry.EVENTS
	var event_width: float = SandboxPanel.width_for(events.size() + 2)
	var director: SandboxPanel = panel("Événements", events.size() + 2, Wall.LEFT, 1.0 + time_width + event_width * 0.5)
	for e: DirectorEvent in events:
		director.button(StringName("evenement/%s" % e.id), e.name, func(by: Node3D) -> void:
			sandbox.say("Événement : %s" % e.name)
			sandbox.game.director.fire(e, sandbox.game.director.snapshot(), by))
	director.lever(&"evenement/auto", "Directeur automatique", false, func(on: bool, _by: Node3D) -> void: sandbox.set_director_running(on))
	director.button(&"evenement/retirer", "Retirer leurs monstres", func(_by: Node3D) -> void: _clear_monsters())

	var presets: Array[WeatherPreset] = WeatherRegistry.PRESETS
	var sky: SandboxPanel = panel("Météo", presets.size() + 1, Wall.RIGHT, 0.6 + SandboxPanel.width_for(presets.size() + 1) * 0.5)
	for p: WeatherPreset in presets:
		var key: String = p.resource_path.get_file().get_basename()
		sky.button(StringName("meteo/%s" % key), p.display_name, func(_by: Node3D) -> void:
			WeatherController.active.set_preset(p, tuning.weather_transition))
	sky.button(&"meteo/eclair", "Éclair", func(_by: Node3D) -> void: WeatherController.active.strike_lightning())


func _time_count() -> int:
	return DayCycle.PHASE_NAMES.size() + 1


## Place l'horloge au début de cette phase.
func set_phase(phase: int) -> void:
	var cycle: DayCycle = sandbox.game.cycle
	for t: int in ceili(cycle.cycle_length()):
		if cycle.phase_at(t) == phase:
			cycle.set_clock(cycle.day, t)
			return


func _clear_monsters() -> void:
	sandbox.game.director.reset()
	sandbox.spawner.clear_events()
