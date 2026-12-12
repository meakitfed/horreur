extends SceneTree
## Précalcule la bibliothèque d'animations de chaque personnage (CharacterRoster) :
##   godot --headless --path . -s res://tools/bake_character_anims.gd
## - Animations natives du modèle (Quaternius Ultimate Modular) : idle, walk, run, wave, strike (coup
##   de la main gauche, armes).
## - Animations reciblées depuis la Universal Animation Library (squelette Rigify « DEF-… ») :
##   accroupi, saut, porte, interrupteur. Reciblage par rotations globales : pour chaque os
##   apparié, delta = pose_UAL * repos_UAL⁻¹, appliqué à une pose de référence du modèle dont les
##   membres sont alignés sur le repos UAL (T-pose). Le bassin (Body) suit le déplacement des
##   hanches UAL mis à l'échelle ; les pieds (enfants de Root : rig IK) sont posés au bout du
##   tibia. Les doigts et os non appariés gardent la pose de référence.
## Sortie : res://assets/characters/anims/<id>.res (AnimationLibrary, noms CharacterRoster.ANIMS).

const UAL_PATH := "res://assets/characters/source/ual_standard.glb"
const FPS := 30.0

## Os du modèle <- os UAL.
const MAP: Dictionary[String, String] = {
	"Body": "DEF-hips", "Abdomen": "DEF-spine.001", "Torso": "DEF-spine.002", "Chest": "DEF-spine.003",
	"Neck": "DEF-neck", "Head": "DEF-head",
	"Shoulder.L": "DEF-shoulder.L", "UpperArm.L": "DEF-upper_arm.L", "LowerArm.L": "DEF-forearm.L", "Wrist.L": "DEF-hand.L",
	"Shoulder.R": "DEF-shoulder.R", "UpperArm.R": "DEF-upper_arm.R", "LowerArm.R": "DEF-forearm.R", "Wrist.R": "DEF-hand.R",
	"UpperLeg.L": "DEF-thigh.L", "LowerLeg.L": "DEF-shin.L", "Foot.L": "DEF-foot.L",
	"UpperLeg.R": "DEF-thigh.R", "LowerLeg.R": "DEF-shin.R", "Foot.R": "DEF-foot.R",
}
## Alignement de la pose de référence : [os du modèle, os de bout du modèle, os UAL, bout UAL].
## Bout « @ankle » : point de cheville au bout du tibia.
const ALIGN: Array[Array] = [
	["Shoulder.L", "UpperArm.L", "DEF-shoulder.L", "DEF-upper_arm.L"],
	["UpperArm.L", "LowerArm.L", "DEF-upper_arm.L", "DEF-forearm.L"],
	["LowerArm.L", "Wrist.L", "DEF-forearm.L", "DEF-hand.L"],
	["Wrist.L", "Middle1.L", "DEF-hand.L", "DEF-f_middle.01.L"],
	["Shoulder.R", "UpperArm.R", "DEF-shoulder.R", "DEF-upper_arm.R"],
	["UpperArm.R", "LowerArm.R", "DEF-upper_arm.R", "DEF-forearm.R"],
	["LowerArm.R", "Wrist.R", "DEF-forearm.R", "DEF-hand.R"],
	["Wrist.R", "Middle1.R", "DEF-hand.R", "DEF-f_middle.01.R"],
	["UpperLeg.L", "LowerLeg.L", "DEF-thigh.L", "DEF-shin.L"],
	["LowerLeg.L", "@ankle", "DEF-shin.L", "DEF-foot.L"],
	["UpperLeg.R", "LowerLeg.R", "DEF-thigh.R", "DEF-shin.R"],
	["LowerLeg.R", "@ankle", "DEF-shin.R", "DEF-foot.R"],
]
## Sortie <- [source ("native" ou "ual"), animation source, boucle, début (s, facultatif : l'impulsion
## du saut commence en l'air, sans la flexion d'élan)].
const RECIPES: Dictionary[StringName, Array] = {
	&"idle": ["native", "Idle", true],
	&"walk": ["native", "Walk", true],
	&"run": ["native", "Run", true],
	&"wave": ["native", "Wave", false],
	&"strike": ["native", "Punch_Left", false],
	&"crouch_idle": ["ual", "Crouch_Idle", true],
	&"crouch_walk": ["ual", "Crouch_Fwd", true],
	&"jump_start": ["ual", "Jump_Start", false, 0.45],
	&"fall": ["ual", "Jump", true],
	&"land": ["ual", "Jump_Land", false],
	&"door": ["ual", "Interact", false],
	&"switch": ["ual", "Interact", false],
}

var _done: bool = false


func _process(_delta: float) -> bool:
	if _done:
		return true
	_done = true
	var ual: Node = (load(UAL_PATH) as PackedScene).instantiate()
	var ual_sk: Skeleton3D = ual.find_children("*", "Skeleton3D")[0]
	var ual_ap: AnimationPlayer = ual.find_children("*", "AnimationPlayer")[0]
	for i: int in CharacterRoster.count():
		var def: Dictionary = CharacterRoster.get_def(i)
		var model: Node = (load(def["model"]) as PackedScene).instantiate()
		var lib: AnimationLibrary = bake(model, ual_sk, ual_ap)
		var path: String = CharacterRoster.anim_path(i)
		var err: Error = ResourceSaver.save(lib, path, ResourceSaver.FLAG_COMPRESS)
		print("%s : %d animations -> %s (%s)" % [def["id"], lib.get_animation_list().size(), path, error_string(err)])
		model.free()
	ual.free()
	quit()
	return true


## Bibliothèque complète d'un modèle (scène instanciée, hors arbre).
static func bake(model: Node, ual_sk: Skeleton3D, ual_ap: AnimationPlayer) -> AnimationLibrary:
	var sk: Skeleton3D = model.find_children("*", "Skeleton3D")[0]
	var ap: AnimationPlayer = model.find_children("*", "AnimationPlayer")[0]
	var prefix: String = String(model.get_path_to(sk))
	var lib := AnimationLibrary.new()
	var ref: Dictionary = _reference(sk, ual_sk)
	for out: StringName in RECIPES:
		var r: Array = RECIPES[out]
		var anim: Animation
		if r[0] == "native":
			anim = ap.get_animation(r[1]).duplicate(true)
		else:
			anim = _retarget(ual_ap.get_animation(r[1]), ual_sk, sk, ref, prefix, r[3] if r.size() > 3 else 0.0)
		anim.loop_mode = Animation.LOOP_LINEAR if r[2] else Animation.LOOP_NONE
		lib.add_animation(out, anim)
	return lib


# --- Poses ------------------------------------------------------------------------------------

## Poses globales (espace du squelette) à partir de poses locales.
static func _globals(sk: Skeleton3D, locals: Array[Transform3D]) -> Array[Transform3D]:
	var g: Array[Transform3D] = []
	g.resize(sk.get_bone_count())
	var done: Array[bool] = []
	done.resize(sk.get_bone_count())
	for b: int in sk.get_bone_count():
		_global_of(sk, locals, g, done, b)
	return g


static func _global_of(sk: Skeleton3D, locals: Array[Transform3D], g: Array[Transform3D], done: Array[bool], b: int) -> Transform3D:
	if done[b]:
		return g[b]
	var p: int = sk.get_bone_parent(b)
	g[b] = locals[b] if p < 0 else _global_of(sk, locals, g, done, p) * locals[b]
	done[b] = true
	return g[b]


static func _rest_locals(sk: Skeleton3D) -> Array[Transform3D]:
	var l: Array[Transform3D] = []
	for b: int in sk.get_bone_count():
		l.append(sk.get_bone_rest(b))
	return l


## Hiérarchie dans l'ordre parents d'abord.
static func _order(sk: Skeleton3D) -> Array[int]:
	var out: Array[int] = []
	var stack: Array[int] = []
	for b: int in sk.get_bone_count():
		if sk.get_bone_parent(b) < 0:
			stack.append(b)
	while not stack.is_empty():
		var b: int = stack.pop_back()
		out.append(b)
		for c: int in sk.get_bone_children(b):
			stack.append(c)
	return out


## Pose de référence du modèle : repos avec membres alignés sur le repos UAL.
## Renvoie {locals, globals, ankle (os -> point local), hips_k}.
static func _reference(sk: Skeleton3D, ual_sk: Skeleton3D) -> Dictionary:
	var locals: Array[Transform3D] = _rest_locals(sk)
	var rest_g: Array[Transform3D] = _globals(sk, locals)
	var ankle: Dictionary[int, Vector3] = {}
	for side: String in ["L", "R"]:
		var shin: int = sk.find_bone("LowerLeg." + side)
		ankle[shin] = rest_g[shin].affine_inverse() * rest_g[sk.find_bone("Foot." + side)].origin
	var ug: Array[Transform3D] = _globals(ual_sk, _rest_locals(ual_sk))
	for a: Array in ALIGN:
		var g: Array[Transform3D] = _globals(sk, locals)
		var b: int = sk.find_bone(a[0])
		var tip: Vector3 = g[b] * ankle[b] if a[1] == "@ankle" else g[sk.find_bone(a[1])].origin
		var cur: Vector3 = (tip - g[b].origin).normalized()
		var want: Vector3 = (ug[ual_sk.find_bone(a[3])].origin - ug[ual_sk.find_bone(a[2])].origin).normalized()
		var swing := Quaternion(cur, want)
		var new_g := Transform3D(Basis(swing) * g[b].basis, g[b].origin)
		var p: int = sk.get_bone_parent(b)
		locals[b] = (g[p].affine_inverse() if p >= 0 else Transform3D.IDENTITY) * new_g
	var final_g: Array[Transform3D] = _globals(sk, locals)
	var hips_k: float = final_g[sk.find_bone("Body")].origin.y / maxf(ug[ual_sk.find_bone("DEF-hips")].origin.y, 0.01)
	return {"locals": locals, "globals": final_g, "ankle": ankle, "hips_k": hips_k, "ual_rest": ug}


## Poses locales UAL au temps t.
static func _sample(anim: Animation, sk: Skeleton3D, t: float) -> Array[Transform3D]:
	var locals: Array[Transform3D] = _rest_locals(sk)
	for i: int in anim.get_track_count():
		var b: int = sk.find_bone(anim.track_get_path(i).get_concatenated_subnames())
		if b < 0:
			continue
		var tr: Transform3D = locals[b]
		match anim.track_get_type(i):
			Animation.TYPE_POSITION_3D:
				tr.origin = anim.position_track_interpolate(i, t)
			Animation.TYPE_ROTATION_3D:
				tr.basis = Basis(anim.rotation_track_interpolate(i, t)).scaled(tr.basis.get_scale())
		locals[b] = tr
	return locals


# --- Reciblage --------------------------------------------------------------------------------

static func _retarget(src: Animation, ual_sk: Skeleton3D, sk: Skeleton3D, ref: Dictionary, prefix: String, start: float) -> Animation:
	var anim := Animation.new()
	anim.length = src.length - start
	var order: Array[int] = _order(sk)
	# Les pieds (enfants de Root) se posent au bout du tibia : à traiter après les jambes.
	for side: String in ["L", "R"]:
		var foot: int = sk.find_bone("Foot." + side)
		order.erase(foot)
		order.append(foot)
	var rot_tracks: Dictionary[int, int] = {}
	var pos_tracks: Dictionary[int, int] = {}
	for b: int in order:
		var path := NodePath("%s:%s" % [prefix, sk.get_bone_name(b)])
		var t: int = anim.add_track(Animation.TYPE_ROTATION_3D)
		anim.track_set_path(t, path)
		rot_tracks[b] = t
		if sk.get_bone_name(b) in ["Body", "Foot.L", "Foot.R"]:
			var tp: int = anim.add_track(Animation.TYPE_POSITION_3D)
			anim.track_set_path(tp, path)
			pos_tracks[b] = tp
	var frames: int = maxi(int(ceil(anim.length * FPS)), 1)
	var ref_l: Array[Transform3D] = ref["locals"]
	var ref_g: Array[Transform3D] = ref["globals"]
	var ual_rest: Array[Transform3D] = ref["ual_rest"]
	var ankle: Dictionary[int, Vector3] = ref["ankle"]
	var k: float = ref["hips_k"]
	var ual_hips: int = ual_sk.find_bone("DEF-hips")
	for f: int in frames + 1:
		var time: float = minf(f / FPS, anim.length)
		var ug: Array[Transform3D] = _globals(ual_sk, _sample(src, ual_sk, time + start))
		var g: Array[Transform3D] = []
		g.resize(sk.get_bone_count())
		for b: int in order:
			var p: int = sk.get_bone_parent(b)
			var pg: Transform3D = g[p] if p >= 0 else Transform3D.IDENTITY
			var bname: String = sk.get_bone_name(b)
			var local: Transform3D = ref_l[b]
			if MAP.has(bname):
				var u: int = ual_sk.find_bone(MAP[bname])
				var delta: Basis = ug[u].basis.orthonormalized() * ual_rest[u].basis.orthonormalized().inverse()
				var want := Transform3D(delta * ref_g[b].basis.orthonormalized(), (pg * ref_l[b]).origin)
				if bname == "Body":
					want.origin = ref_g[b].origin + (ug[ual_hips].origin - ual_rest[ual_hips].origin) * k
				elif bname.begins_with("Foot."):
					var shin: int = sk.find_bone("LowerLeg." + bname.substr(5))
					want.origin = g[shin] * ankle[shin]
				local = pg.affine_inverse() * want
				local.basis = local.basis.orthonormalized()
			g[b] = pg * local
			anim.rotation_track_insert_key(rot_tracks[b], time, local.basis.get_rotation_quaternion())
			if pos_tracks.has(b):
				anim.position_track_insert_key(pos_tracks[b], time, local.origin)
	return anim
