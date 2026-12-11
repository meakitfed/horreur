extends TestCase
## Météo : presets valides, nuit claire par défaut (rendu de base inchangé), changement de
## preset immédiat et interpolé, paramètres shader globaux publiés, effets activés/coupés,
## éclair + signal, HUD instanciable et branché, sauvegarde d'un preset, nœud dans main.tscn.

const ENV: Environment = preload("res://env/environment.tres")


func run(tree: SceneTree) -> void:
	_check_presets()
	_check_shaders()
	_check_main_scene()

	var root := Node3D.new()
	var world_env := WorldEnvironment.new()
	world_env.environment = ENV
	root.add_child(world_env)
	var moon := DirectionalLight3D.new()
	moon.light_energy = 0.18
	root.add_child(moon)
	var wind := AudioStreamPlayer.new()
	root.add_child(wind)
	var cam := Camera3D.new()
	cam.position = Vector3(3.0, 1.7, -2.0)
	root.add_child(cam)
	var weather := WeatherController.new()
	weather.world_environment = world_env
	weather.moon = moon
	weather.wind_audio = wind
	root.add_child(weather)
	tree.root.add_child(root)
	cam.make_current()
	await tree.process_frame
	await tree.process_frame

	# Défaut : nuit claire, identique au rendu de base.
	check(WeatherController.active == weather, "WeatherController.active non renseigné")
	check(weather.state.display_name == "Nuit claire", "preset par défaut : " + weather.state.display_name)
	var env: Environment = world_env.environment
	check(env != ENV, "l'Environment du .tres est modifié directement (pas de copie)")
	check(is_equal_approx(env.fog_density, ENV.fog_density), "nuit claire : fog_density changé")
	check(is_equal_approx(env.volumetric_fog_density, ENV.volumetric_fog_density), "nuit claire : brouillard volumétrique changé")
	check(is_equal_approx(env.ambient_light_energy, ENV.ambient_light_energy), "nuit claire : ambiance changée")
	check(is_equal_approx(moon.light_energy, 0.18), "nuit claire : lune %.3f" % moon.light_energy)
	check(is_equal_approx(_float(weather, &"weather_rain"), 0.0), "nuit claire : weather_rain non nul")
	check(is_equal_approx(_float(weather, &"weather_wetness"), 0.0), "nuit claire : sol mouillé")
	var wind_dir: Variant = weather.get_global(&"weather_wind_dir")
	check(wind_dir is Vector2 and is_equal_approx((wind_dir as Vector2).length(), 1.0), "weather_wind_dir non publié")
	var rain_fx: WeatherEffect = weather.effect(&"rain")
	var occ_fx: WeatherEffect = weather.effect(&"occlusion")
	check(rain_fx != null and occ_fx != null and weather.effect(&"splash") != null, "effets manquants")
	for id: StringName in [&"wind", &"lightning", &"sky", &"fog", &"rain_curtain", &"snow", &"wetness", &"rain_audio"]:
		check(weather.effect(id) != null, "effet « %s » manquant" % id)
	var rain_particles: GPUParticles3D = rain_fx.get(&"particles")
	var heightfield: GPUParticlesCollisionHeightField3D = occ_fx.get(&"heightfield")
	check(not rain_particles.visible and not rain_particles.emitting, "pluie active par nuit claire (coût inutile)")
	check(not heightfield.visible, "champ de hauteur actif par nuit claire")
	check(rain_particles.sub_emitter != NodePath(), "éclaboussures non branchées en sous-émetteur")

	# Changement immédiat : pluie.
	var rain: WeatherPreset = load("res://weather/presets/rain.tres")
	weather.set_preset(rain, 0.0)
	await tree.process_frame
	check(is_equal_approx(weather.state.rain_intensity, rain.rain_intensity), "pluie : intensité %.2f" % weather.state.rain_intensity)
	check(is_equal_approx(_float(weather, &"weather_rain"), rain.rain_intensity), "pluie : weather_rain non publié")
	check(is_equal_approx(_float(weather, &"weather_wetness"), rain.wetness), "pluie : humidité non appliquée (%.2f)" % _float(weather, &"weather_wetness"))
	check(is_equal_approx(env.fog_density, rain.fog_density), "pluie : fog_density %.3f" % env.fog_density)
	check(rain_particles.visible and rain_particles.emitting, "pluie : particules inactives")
	check(heightfield.visible, "pluie : occlusion par les toits inactive")
	var expected_ratio: float = pow(rain.rain_intensity, 1.4)
	check(absf(rain_particles.amount_ratio - expected_ratio) < 0.01, "pluie : amount_ratio %.3f" % rain_particles.amount_ratio)
	check(rain_particles.global_position.y > cam.global_position.y + 2.0, "pluie : émetteur pas au-dessus de la caméra")
	var rs_rain: Variant = RenderingServer.global_shader_parameter_get(&"weather_rain")
	if rs_rain != null:
		check(is_equal_approx(float(rs_rain), rain.rain_intensity), "RenderingServer : weather_rain = %s" % rs_rain)

	# Interpolation vers l'averse en 1 s.
	var downpour: WeatherPreset = load("res://weather/presets/downpour.tres")
	var signaled: Array[WeatherPreset] = []
	weather.preset_changed.connect(func(p: WeatherPreset) -> void: signaled.append(p))
	weather.set_preset(downpour, 1.0)
	check(signaled.size() == 1, "signal preset_changed non émis")
	await _seconds(tree, 0.5)
	var mid: float = weather.state.rain_intensity
	check(weather.is_transitioning(), "pas de transition en cours")
	check(mid > rain.rain_intensity + 0.02 and mid < downpour.rain_intensity - 0.02, "interpolation : %.3f à mi-chemin" % mid)
	check(_float(weather, &"weather_rain") == mid, "weather_rain ne suit pas l'interpolation")
	await _seconds(tree, 0.7)
	check(not weather.is_transitioning(), "transition non terminée")
	check(is_equal_approx(weather.state.rain_intensity, downpour.rain_intensity), "fin d'interpolation : %.3f" % weather.state.rain_intensity)
	check(downpour.rain_intensity == 0.9, "le preset source a été modifié")
	# Humidité : monte lentement (pas de saut sans changement immédiat).
	var wet: float = _float(weather, &"weather_wetness")
	check(wet > rain.wetness and wet < downpour.wetness, "humidité : %.3f (montée progressive attendue)" % wet)

	# Éclair à la demande : flash, globaux, signal.
	var strikes: Array[float] = []
	weather.lightning_struck.connect(func(d: float, _dir: Vector3) -> void: strikes.append(d))
	weather.strike_lightning()
	await tree.process_frame
	await tree.process_frame
	check(strikes.size() == 1, "lightning_struck non émis")
	check(weather.flash > 0.0 and _float(weather, &"weather_lightning") > 0.0, "pas de flash après un éclair")
	check(env.ambient_light_energy > downpour.ambient_energy, "le flash n'éclaire pas l'ambiance")
	await _seconds(tree, 1.5)
	check(weather.flash == 0.0, "flash qui ne s'éteint pas")

	# Orage : des éclairs arrivent tout seuls.
	weather.set_preset_by_name("thunderstorm", 0.0)
	weather.target.lightning_per_minute = 60.0
	strikes.clear()
	await _seconds(tree, 6.0)
	check(strikes.size() >= 1, "orage : aucun éclair en 6 s à 60/min")

	# Neige : flocons actifs, pluie coupée.
	check(weather.set_preset_by_name("Neige légère", 0.0), "preset « Neige légère » introuvable par nom")
	await tree.process_frame
	var snow: GPUParticles3D = weather.effect(&"snow").get(&"particles")
	check(snow.visible and snow.emitting, "neige : flocons inactifs")
	check(not rain_particles.emitting, "neige : la pluie émet encore")
	check(heightfield.visible, "neige : occlusion inactive")

	# HUD : instancié, généré depuis le preset, branché sur le preset visé.
	var hud: WeatherHUD = weather.hud
	check(hud != null and hud.is_inside_tree(), "HUD non instancié")
	if hud != null:
		check(not hud.visible, "HUD visible au lancement")
		var ev := InputEventAction.new()
		ev.action = &"weather_hud"
		ev.pressed = true
		hud.call(&"_input", ev)
		check(hud.visible, "F1 n'ouvre pas le HUD")
		var editors: Dictionary = hud.get(&"_editors")
		check(editors.size() == WeatherPreset.new().tunable_names().size(), "HUD : %d réglages pour %d variables" % [editors.size(), WeatherPreset.new().tunable_names().size()])
		var slider: HSlider = editors.get(&"rain_intensity")
		check(slider != null, "HUD : pas de réglage rain_intensity")
		if slider != null:
			slider.value = 0.33
			check(is_equal_approx(weather.target.rain_intensity, 0.33), "HUD : le réglage ne modifie pas le preset visé")
		hud.call(&"_input", ev)
		check(not hud.visible, "F1 ne ferme pas le HUD")
		await tree.process_frame
		check(is_equal_approx(weather.state.rain_intensity, 0.33), "réglage HUD non appliqué en direct")

	# Sauvegarde d'un preset utilisateur, rechargé dans la liste.
	weather.target.display_name = "test météo"
	var path: String = weather.save_target("zz_test_weather")
	check(not path.is_empty(), "sauvegarde impossible")
	if not path.is_empty():
		var saved: WeatherPreset = load(path)
		check(saved != null and is_equal_approx(saved.rain_intensity, 0.33), "preset sauvegardé illisible")
		var found: bool = false
		for p: WeatherPreset in weather.presets():
			found = found or p.resource_path == path
		check(found, "preset sauvegardé absent de la liste")
		DirAccess.remove_absolute(path)

	# Retour à la nuit claire : plus rien ne tourne une fois les gouttes tombées.
	weather.set_preset(WeatherRegistry.PRESETS[0], 0.0)
	await _seconds(tree, 10.0)
	check(not rain_particles.visible and not snow.visible and not heightfield.visible, "effets encore actifs après retour à la nuit claire")
	check(is_equal_approx(env.fog_density, ENV.fog_density), "nuit claire : brouillard non restauré")

	root.queue_free()
	# Laisse le serveur audio relâcher les lectures en cours (sinon « resources still in use »).
	for i: int in 10:
		await tree.process_frame
	check(WeatherController.active == null, "WeatherController.active pointe sur une météo libérée")


func _check_presets() -> void:
	var names: Dictionary[String, bool] = {}
	check(WeatherRegistry.PRESETS[0].display_name == "Nuit claire", "le premier preset n'est pas la nuit claire")
	var base := WeatherPreset.new()
	for p: WeatherPreset in WeatherRegistry.PRESETS:
		check(not names.has(p.display_name), "nom de preset en double : " + p.display_name)
		names[p.display_name] = true
		for prop: Dictionary in p.tunable_properties():
			if prop["type"] == TYPE_FLOAT and prop["hint"] == PROPERTY_HINT_RANGE:
				var h: PackedStringArray = String(prop["hint_string"]).split(",")
				var v: float = p.get(prop["name"])
				check(v >= float(h[0]) - 0.0001 and v <= float(h[1]) + 0.0001, "%s : %s = %f hors bornes" % [p.display_name, prop["name"], v])
	# La nuit claire reprend exactement les valeurs du rendu de base.
	check(is_equal_approx(base.fog_density, ENV.fog_density) and is_equal_approx(base.volumetric_density, ENV.volumetric_fog_density)
			and is_equal_approx(base.ambient_energy, ENV.ambient_light_energy) and base.fog_light_color.is_equal_approx(ENV.fog_light_color)
			and is_equal_approx(base.fog_depth_end, ENV.fog_depth_end) and is_equal_approx(base.volumetric_length, ENV.volumetric_fog_length),
			"les valeurs par défaut de WeatherPreset ne sont plus celles de env/environment.tres")
	var a: WeatherPreset = WeatherRegistry.PRESETS[0]
	var b: WeatherPreset = WeatherRegistry.PRESETS[4]
	var out := WeatherPreset.new()
	WeatherPreset.blend(out, a, b, 0.25)
	check(is_equal_approx(out.rain_intensity, lerpf(a.rain_intensity, b.rain_intensity, 0.25)), "blend : float mal interpolé")
	check(out.fog_light_color.is_equal_approx(a.fog_light_color.lerp(b.fog_light_color, 0.25)), "blend : couleur mal interpolée")
	check(out.display_name == a.display_name, "blend : texte basculé trop tôt")
	check(a.to_text().contains("rain_intensity = "), "to_text incomplet")


## Les shaders se compilent (le renderer factice du headless les analyse : une erreur donne
## une liste de paramètres vide).
func _check_shaders() -> void:
	for path: String in ["res://weather/shaders/rain_drop.gdshader", "res://weather/shaders/rain_splash.gdshader",
			"res://weather/shaders/rain_curtain.gdshader", "res://weather/shaders/snow_flake.gdshader",
			"res://procgen/terrain/terrain.gdshader"]:
		var shader: Shader = load(path)
		check(shader != null and not shader.get_shader_uniform_list().is_empty(), "shader non compilable : " + path)


func _check_main_scene() -> void:
	var main: Node = (load("res://main.tscn") as PackedScene).instantiate()
	var weather: WeatherController = main.get_node_or_null("Weather") as WeatherController
	check(weather != null, "main.tscn : nœud Weather absent")
	if weather != null:
		check(weather.world_environment != null and weather.moon != null and weather.wind_audio != null, "main.tscn : Weather mal branché")
	main.free()
	check(InputMap.has_action(&"weather_hud"), "action weather_hud absente de project.godot")


func _float(weather: WeatherController, param: StringName) -> float:
	var v: Variant = weather.get_global(param)
	return float(v) if v != null else -1.0


static func _seconds(tree: SceneTree, s: float) -> void:
	var end: float = s
	while end > 0.0:
		await tree.process_frame
		end -= 1.0 / 120.0
