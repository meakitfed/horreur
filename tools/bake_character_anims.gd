extends SceneTree
## Précalcule la bibliothèque d'animations de chaque personnage (CharacterRoster) :
##   godot --headless --path . -s res://tools/bake_character_anims.gd
## Sources : animations natives du modèle (« native », Quaternius Ultimate Modular) ou Universal
## Animation Library (« ual », reciblée par tools/character_bake/retarget.gd). Les allures (GAITS)
## sortent en 8 directions (tools/character_bake/gait.gd).
## Sortie : res://assets/characters/anims/<id>.res (AnimationLibrary, noms CharacterRoster.ANIMS).
## Ajouter un clip : une ligne dans RECIPES (ou GAITS) + son nom dans CharacterRoster.

const BakeRig := preload("res://tools/character_bake/bake_rig.gd")
const Retarget := preload("res://tools/character_bake/retarget.gd")
const Gait := preload("res://tools/character_bake/gait.gd")
const UAL_PATH := "res://assets/characters/source/ual_standard.glb"
const FPS := 30.0

## Sortie <- [source, clip, boucle, début (s), fin (s, 0 : celle du clip)]. Le saut commence en
## l'air : l'impulsion est coupée de sa flexion d'élan.
const RECIPES: Dictionary[StringName, Array] = {
	&"wave": ["native", "Wave", false, 0.0, 0.0],
	&"strike": ["native", "Punch_Left", false, 0.0, 0.0],
	&"crouch_idle": ["ual", "Crouch_Idle", true, 0.0, 0.0],
	&"jump_start": ["ual", "Jump_Start", false, 0.45, 0.0],
	&"fall": ["ual", "Jump", true, 0.0, 0.0],
	&"land": ["ual", "Jump_Land", false, 0.0, 0.0],
	&"door": ["ual", "Interact", false, 0.0, 0.0],
	&"switch": ["ual", "Interact", false, 0.0, 0.0],
	&"pickup": ["ual", "PickUp_Table", false, 0.0, 0.0],
}
## Allure <- [source, clip d'avance, part d'appui imposée (0 : mesurée)].
const GAITS: Dictionary[StringName, Array] = {
	&"walk": ["native", "Walk", 0.0],
	&"run": ["native", "Run", 0.0],
	&"crouch_walk": ["ual", "Crouch_Fwd", 0.0],
}
## Repos : mélange du repos décontracté (un pied loin devant) et du repos neutre (pieds joints).
const IDLE_MIX: Array[String] = ["Idle", "Idle_Neutral"]
const IDLE_NEUTRAL := 0.6

var _done: bool = false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var ual: Node = (load(UAL_PATH) as PackedScene).instantiate()
	for i: int in CharacterRoster.count():
		var def: Dictionary = CharacterRoster.get_def(i)
		var model: Node = (load(def["model"]) as PackedScene).instantiate()
		var lib: AnimationLibrary = bake(model, ual)
		var path: String = CharacterRoster.anim_path(i)
		var err: Error = ResourceSaver.save(lib, path, ResourceSaver.FLAG_COMPRESS)
		print("%s : %d animations -> %s (%s)" % [def["id"], lib.get_animation_list().size(), path, error_string(err)])
		model.free()
	ual.free()
	quit()
	return true


## Bibliothèque complète d'un modèle (scène instanciée, hors arbre).
static func bake(model: Node, ual: Node) -> AnimationLibrary:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D")[0]
	var ap: AnimationPlayer = model.find_children("*", "AnimationPlayer")[0]
	var ual_ap: AnimationPlayer = ual.find_children("*", "AnimationPlayer")[0]
	var rig: BakeRig = BakeRig.new(sk, String(model.get_path_to(sk))).with_bind()
	var retarget := Retarget.new(rig, BakeRig.new(ual.find_children("*", "Skeleton3D")[0] as Skeleton3D))
	var lib := AnimationLibrary.new()
	lib.add_animation(&"idle", _idle(rig, ap))
	for out: StringName in RECIPES:
		var r: Array = RECIPES[out]
		var frames: Array
		if r[0] == "native":
			frames = _native(rig, ap.get_animation(r[1]))
		else:
			frames = retarget.frames(ual_ap.get_animation(r[1]), r[3], r[4])
		lib.add_animation(out, rig.write(frames, (frames.size() - 1) / FPS, r[2]))
	for out: StringName in GAITS:
		var r: Array = GAITS[out]
		var gait := Gait.new(rig)
		gait.analyse(_native(rig, ap.get_animation(r[1])) if r[0] == "native" else retarget.frames(ual_ap.get_animation(r[1])), r[2])
		for suffix: String in Gait.DIRS:
			lib.add_animation(StringName(out + suffix), gait.build(Gait.DIRS[suffix]))
		print("  %s : %.2f m par cycle, appui %.0f %%" % [out, gait.stride_length(), gait.stance() * 100.0])
	return lib


## Poses globales d'un clip natif, jambes recollées aux chevilles.
static func _native(rig: BakeRig, anim: Animation) -> Array:
	var n: int = maxi(ceili(anim.length * FPS), 1)
	var frames: Array = []
	for f: int in n + 1:
		frames.append(_fit(rig, rig.to_globals(rig.sample(anim, anim.length * f / n))))
	return frames


static func _idle(rig: BakeRig, ap: AnimationPlayer) -> Animation:
	var a: Animation = ap.get_animation(IDLE_MIX[0])
	var b: Animation = ap.get_animation(IDLE_MIX[1])
	var n: int = ceili(a.length * FPS)
	var frames: Array = []
	for f: int in n + 1:
		var la: Array[Transform3D] = rig.sample(a, a.length * f / n)
		var lb: Array[Transform3D] = rig.sample(b, b.length * f / n)
		for i: int in la.size():
			la[i] = la[i].interpolate_with(lb[i], IDLE_NEUTRAL)
		frames.append(_fit(rig, rig.to_globals(la)))
	return rig.write(frames, a.length, true)


static func _fit(rig: BakeRig, g: Array[Transform3D]) -> Array[Transform3D]:
	var targets: Array[Transform3D] = [g[rig.feet.foot[0]], g[rig.feet.foot[1]]]
	rig.shift_body(g, Vector3.DOWN * maxf(rig.missing_drop(g, targets), 0.0))
	rig.place_feet(g, targets)
	return g
