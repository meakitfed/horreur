extends SceneTree
## Planches du regard (rendu réel, fenêtre) : les 4 personnages de près, pour chaque direction de
## regard et chaque posture, plus un clignement. À lancer seulement après accord de l'utilisateur :
##   godot --path . --resolution 1600x900 -s res://tools/screenshots/look_shots.gd -- <dossier_sortie>

## nom -> [lacet (degrés), tangage (degrés), clip, recul de la caméra (m), paupière forcée].
const SHOTS: Dictionary[String, Array] = {
	"face": [0.0, 0.0, &"idle", 1.0, 0.0],
	"clignement": [0.0, 0.0, &"idle", 1.0, 1.0],
	"gauche_15": [15.0, 0.0, &"idle", 1.0, 0.0],
	"gauche_50": [50.0, 0.0, &"idle", 2.6, 0.0],
	"droite_50": [-50.0, 10.0, &"idle", 2.6, 0.0],
	"haut_88": [0.0, 88.0, &"idle", 2.6, 0.0],
	"bas_88": [0.0, -88.0, &"idle", 2.6, 0.0],
	"accroupi_gauche": [40.0, 15.0, &"crouch_idle", 2.6, 0.0],
	"geste": [25.0, 0.0, &"wave", 2.6, 0.0],
}


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var args: PackedStringArray = OS.get_cmdline_user_args()
	var dir: String = args[0] if args.size() > 0 else OS.get_user_data_dir().path_join("shots")
	DirAccess.make_dir_recursive_absolute(dir)
	var stage := Node3D.new()
	root.add_child(stage)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.12, 0.13, 0.15)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.5, 0.55, 0.6)
	stage.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation = Vector3(-0.6, PI + 0.5, 0.0)
	stage.add_child(sun)
	var cam := Camera3D.new()
	cam.fov = 40.0
	stage.add_child(cam)
	for shot: String in SHOTS:
		var def: Array = SHOTS[shot]
		for i: int in CharacterRoster.count():
			var model: CharacterModel = CharacterModel.create(i)
			stage.add_child(model)
			var look: CharacterLook = CharacterLook.attach(model, null, true, i)
			model.anim_player.play(CharacterModel.anim(def[2]))
			for f: int in 60:
				look.aim(1.0 / 60.0, deg_to_rad(def[0]), deg_to_rad(def[1]))
				look.eye_motor.blink = def[4]
				var focus := Vector3(0.0, look.eye_position().y - (0.25 if float(def[3]) > 1.5 else 0.0), 0.0)
				cam.look_at_from_position(focus + Vector3(0.0, 0.0, -float(def[3])), focus)
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(dir.path_join("regard_%s_%s.png" % [shot, CharacterRoster.get_def(i)["id"]]))
			model.free()
	quit(0)
