class_name GaitRing
extends RefCounted
## Une allure (marche, course, accroupi) en 8 directions : pour une direction quelconque, les deux
## clips voisins et leurs parts, choisies pour que les pieds reculent exactement dans l'axe du trajet.
## Foulées et part d'appui viennent des metas écrites par la cuisson (tools/character_bake/gait.gd).

## Directions de 45° en 45°, de l'avant vers la gauche.
const SUFFIXES: Array[String] = ["", "_fl", "_l", "_bl", "_b", "_br", "_r", "_fr"]

## Vitesse (m/s) à laquelle l'allure est jouée pure.
var speed: float = 1.0
var stance: float = 0.5
var clips: Array[StringName] = []
var _strides: Array[Vector2] = []
## Résultat de aim().
var a: int = 0
var b: int = 1
var mix: float = 0.0
## Mètres parcourus par cycle dans la direction demandée.
var stride: float = 1.0


static func create(lib: AnimationLibrary, gait: StringName, p_speed: float) -> GaitRing:
	var r := GaitRing.new()
	r.speed = p_speed
	for s: String in SUFFIXES:
		var clip := StringName(gait + s)
		var anim: Animation = lib.get_animation(clip)
		r.clips.append(CharacterModel.anim(clip))
		r._strides.append(anim.get_meta(&"stride"))
		r.stance = anim.get_meta(&"stance")
	return r


## dir : direction unitaire (x vers la gauche, y vers l'avant).
func aim(dir: Vector2) -> void:
	var sector: float = fposmod(atan2(dir.x, dir.y), TAU) / (PI * 0.25)
	a = int(sector) % 8
	b = (a + 1) % 8
	var ca: float = _strides[a].cross(dir)
	var cb: float = _strides[b].cross(dir)
	mix = clampf(ca / (ca - cb), 0.0, 1.0) if absf(ca - cb) > 1e-6 else 0.0
	stride = _strides[a].lerp(_strides[b], mix).dot(dir)
