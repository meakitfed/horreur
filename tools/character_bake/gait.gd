extends RefCounted
## Fabrique les 8 directions d'une allure (marche, course, accroupi) à partir d'un seul clip « vers
## l'avant ». Pour chaque direction : le bassin et les jambes se tournent en partie vers le trajet
## (le buste se redresse vers l'avant), la trajectoire des pieds est tournée exactement dans l'axe du
## trajet, et l'arrière se lit à l'envers. Les jambes sont repliées par IK.
## Toutes les allures sortent sur un cycle d'une seconde, calé de la même façon : appui du pied gauche
## à la phase 0, du pied droit à 0,5. Deux clips mélangés à la même phase posent donc le même pied.
## Nettoyage : pendant l'appui le point de contact recule en ligne droite à vitesse constante, semelle
## au sol ; l'écart au clip d'origine est fondu pendant le vol.
## Le résultat porte deux metas : « stride » (Vector2 : mètres parcourus par cycle, gauche et avant) et
## « stance » (part du cycle où un pied est posé).

const BakeRig := preload("res://tools/character_bake/bake_rig.gd")

const SAMPLES := 32
## Suffixe du clip et direction (radians, positif vers la gauche du personnage).
const DIRS: Dictionary[String, float] = {
	"": 0.0, "_fl": PI * 0.25, "_l": PI * 0.5, "_bl": PI * 0.75,
	"_b": PI, "_br": -PI * 0.75, "_r": -PI * 0.5, "_fr": -PI * 0.25,
}
## Lacet du bassin par rapport à l'axe du trajet (part de l'angle) : 45° et 90°.
const HIP_TURN: Array[float] = [0.0, 0.72, 0.5]
## Foulée : avant, diagonale avant, côté, diagonale arrière, arrière.
const STRIDE: Array[float] = [1.0, 0.95, 0.72, 0.8, 0.8]
## Levée du pied en vol, mêmes cases.
const LIFT: Array[float] = [1.0, 0.95, 0.6, 0.7, 0.75]
## Écartement des pieds ajouté en pas de côté (m), pour que les jambes se croisent sans se toucher.
const SIDE_GAP := 0.035
## Garde au sol minimale de la semelle en plein vol (m) : la pointe ne frotte pas.
const CLEARANCE := 0.035
## Vitesse du pied au décollage et à la pose, en part de celle de l'appui (le pied ne dérape pas).
const SWING_EASE := 1.0
## Redressement du buste : part du lacet du bassin gardée par l'abdomen et le torse.
const SPINE_KEEP: Dictionary[String, float] = {"Abdomen": 0.6, "Torso": 0.28}

var _rig: BakeRig
var _poses: Array = []
var _feet: Array = [] ## par image : [FootRig.Foot gauche, droit], phase déjà calée
var _stance: float = 0.5
var _travel: float = 1.0 ## mètres par cycle vers l'avant
var _center: Array[Vector2] = [Vector2.ZERO, Vector2.ZERO]


func _init(rig: BakeRig) -> void:
	_rig = rig


## Analyse le clip d'avance donné par ses poses globales (cycle complet, dernière = première).
## Si stance est donné, la part d'appui est imposée (clips d'origine mal marqués).
func analyse(frames: Array, stance: float = 0.0) -> void:
	var n: int = SAMPLES
	_poses.clear()
	var raw: Array = []
	for i: int in n:
		var g: Array[Transform3D] = _blend(frames, float(i) / n)
		raw.append(_feet_of(g))
	var starts: Array[float] = [0.0, 0.0]
	var lens: Array[float] = [0.0, 0.0]
	for s: int in 2:
		var w: Vector2 = _window(raw, s)
		starts[s] = w.x
		lens[s] = w.y
	_stance = stance if stance > 0.0 else clampf((lens[0] + lens[1]) * 0.5, 0.25, 0.62)
	# Origine des phases : appui gauche à 0 ; l'appui droit tombe à 0,5 (moyenne des deux écarts).
	var skew: float = wrapf(starts[1] - starts[0] - 0.5, -0.5, 0.5)
	var origin: float = starts[0] + skew * 0.5
	for i: int in n:
		_poses.append(_blend(frames, fposmod(origin + float(i) / n, 1.0)))
	_feet = _poses.map(func(g: Array[Transform3D]) -> Array: return _feet_of(g))
	_clean()


func stride_length() -> float:
	return _travel


func stance() -> float:
	return _stance


## Clip de l'allure dans la direction dir.
func build(dir: float) -> Animation:
	var back: bool = absf(dir) > PI * 0.6
	var axis: float = wrapf(dir - PI, -PI, PI) if back else dir
	var slot: int = roundi(absf(dir) / (PI * 0.25))
	var turn: float = axis * HIP_TURN[roundi(absf(axis) / (PI * 0.25))]
	var frames: Array = []
	var drop: float = 0.0
	var all_targets: Array = []
	for i: int in SAMPLES + 1:
		var q: float = fposmod(_stance - float(i) / SAMPLES, 1.0) if back else fposmod(float(i) / SAMPLES, 1.0)
		var g: Array[Transform3D] = _blend_loop(q)
		_turn_body(g, turn)
		var feet: Array = _feet_at(q)
		var targets: Array[Transform3D] = []
		for s: int in 2:
			targets.append(_foot_target(s, feet[s], axis, turn, slot))
		drop = maxf(drop, _rig.missing_drop(g, targets))
		frames.append(g)
		all_targets.append(targets)
	for i: int in frames.size():
		var g: Array[Transform3D] = frames[i]
		_rig.shift_body(g, Vector3.DOWN * drop)
		_rig.place_feet(g, all_targets[i])
	var anim: Animation = _rig.write(frames, 1.0, true)
	anim.set_meta(&"stride", Vector2(sin(dir), cos(dir)) * _travel * STRIDE[slot])
	anim.set_meta(&"stance", _stance)
	return anim


# --- Analyse ----------------------------------------------------------------------------------

func _feet_of(g: Array[Transform3D]) -> Array:
	var out: Array = []
	for s: int in 2:
		var f := FootRig.Foot.new()
		_rig.feet.decompose(s, g[_rig.feet.foot[s]], f)
		out.append(f)
	return out


## Fenêtre d'appui d'un pied (début, durée) : la plus longue plage où il est bas et recule.
func _window(raw: Array, s: int) -> Vector2:
	var n: int = raw.size()
	var floor_y: float = INF
	for i: int in n:
		floor_y = minf(floor_y, (raw[i][s] as FootRig.Foot).lift)
	var on: Array[bool] = []
	for i: int in n:
		var a: FootRig.Foot = raw[i][s]
		var b: FootRig.Foot = raw[(i + 1) % n][s]
		on.append(a.lift < floor_y + 0.045 and b.anchor.z < a.anchor.z)
	var best := Vector2.ZERO
	for i: int in n:
		if not on[i] or on[posmod(i - 1, n)]:
			continue
		var l: int = 0
		while l < n and on[(i + l) % n]:
			l += 1
		if l > int(best.y):
			best = Vector2(i, l)
	return best / n


## Rend l'appui exact (droite à vitesse constante, semelle au sol) et fond l'écart pendant le vol.
func _clean() -> void:
	var n: int = SAMPLES
	var k: int = roundi(_stance * n)
	_stance = float(k) / n
	var slopes: Array[float] = [0.0, 0.0]
	for s: int in 2:
		var first: int = s * n / 2
		for i: int in k + 1:
			_center[s] += Vector2(_foot(first + i, s).anchor.x, _foot(first + i, s).anchor.z) / (k + 1)
		var num: float = 0.0
		var den: float = 0.0
		for i: int in k + 1:
			var t: float = float(i) / n - _stance * 0.5
			num += t * _foot(first + i, s).anchor.z
			den += t * t
		slopes[s] = -num / den
	_travel = (slopes[0] + slopes[1]) * 0.5
	for s: int in 2:
		var first: int = s * n / 2
		var fixes: Array[Vector3] = []
		for i: int in k + 1:
			var f: FootRig.Foot = _foot(first + i, s)
			var want := Vector3(_center[s].x, 0.0, _center[s].y - _travel * (float(i) / n - _stance * 0.5))
			fixes.append(want - Vector3(f.anchor.x, f.lift, f.anchor.z))
		for i: int in n:
			var f: FootRig.Foot = _foot(first + i, s)
			var fix: Vector3 = fixes[mini(i, k)]
			if i <= k:
				f.anchor += Vector3(fix.x, 0.0, fix.z)
				f.lift = maxf(f.lift + fix.y, 0.0)
				continue
			# Vol : trajectoire refaite (Hermite) qui part et arrive à la vitesse de l'appui.
			var u: float = float(i - k) / (n - k)
			fix = fixes[k].lerp(fixes[0], smoothstep(0.0, 1.0, u))
			var z0: float = _center[s].y - _travel * _stance * 0.5
			var z1: float = _center[s].y + _travel * _stance * 0.5
			var m: float = -_travel * (1.0 - _stance) * SWING_EASE
			f.anchor = Vector3(_center[s].x + (f.anchor.x + fix.x - _center[s].x) * 0.5, 0.0, _hermite(z0, m, z1, m, u))
			f.lift = maxf(f.lift + fix.y, 0.0) + CLEARANCE * sin(PI * u)


static func _hermite(p0: float, m0: float, p1: float, m1: float, u: float) -> float:
	var u2: float = u * u
	var u3: float = u2 * u
	return (2.0 * u3 - 3.0 * u2 + 1.0) * p0 + (u3 - 2.0 * u2 + u) * m0 + (3.0 * u2 - 2.0 * u3) * p1 + (u3 - u2) * m1


func _foot(i: int, s: int) -> FootRig.Foot:
	return _feet[posmod(i, _feet.size())][s]


# --- Construction -----------------------------------------------------------------------------

func _blend(frames: Array, p: float) -> Array[Transform3D]:
	var x: float = p * (frames.size() - 1)
	var i: int = mini(int(x), frames.size() - 2)
	return _mix(frames[i], frames[i + 1], x - i)


func _blend_loop(p: float) -> Array[Transform3D]:
	var x: float = p * _poses.size()
	var i: int = int(x) % _poses.size()
	return _mix(_poses[i], _poses[(i + 1) % _poses.size()], x - floorf(x))


## Mélange de deux poses globales proches (images voisines).
func _mix(a: Array[Transform3D], b: Array[Transform3D], t: float) -> Array[Transform3D]:
	var la: Array[Transform3D] = _rig.to_locals(a)
	if t > 0.0001:
		var lb: Array[Transform3D] = _rig.to_locals(b)
		for i: int in la.size():
			la[i] = la[i].interpolate_with(lb[i], t)
	return _rig.to_globals(la)


func _feet_at(p: float) -> Array:
	var x: float = p * SAMPLES
	var i: int = int(x) % SAMPLES
	var t: float = x - floorf(x)
	var out: Array = []
	for s: int in 2:
		var a: FootRig.Foot = _foot(i, s)
		var b: FootRig.Foot = _foot(i + 1, s)
		var f := FootRig.Foot.new()
		f.anchor = a.anchor.lerp(b.anchor, t)
		f.yaw = lerp_angle(a.yaw, b.yaw, t)
		f.lift = lerpf(a.lift, b.lift, t)
		f.tilt = Basis(a.tilt.get_rotation_quaternion().slerp(b.tilt.get_rotation_quaternion(), t))
		out.append(f)
	return out


## Tourne le bassin de turn autour de la verticale ; le buste garde son orientation.
func _turn_body(g: Array[Transform3D], turn: float) -> void:
	if is_zero_approx(turn):
		return
	var upright: Dictionary[int, Basis] = {}
	var chest: int = _rig.bone("Chest")
	upright[chest] = g[chest].basis
	for bone_name: String in SPINE_KEEP:
		var b: int = _rig.bone(bone_name)
		upright[b] = Basis(Vector3.UP, turn * SPINE_KEEP[bone_name]) * g[b].basis
	var l: Array[Transform3D] = _rig.to_locals(g)
	for b: int in _rig.order:
		var p: int = _rig.sk.get_bone_parent(b)
		if b == _rig.feet.body:
			g[b] = Transform3D(Basis(Vector3.UP, turn) * g[b].basis, Basis(Vector3.UP, turn) * g[b].origin)
		elif p >= 0:
			g[b] = g[p] * l[b]
			if upright.has(b):
				g[b].basis = upright[b]


func _foot_target(s: int, f: FootRig.Foot, axis: float, turn: float, slot: int) -> Transform3D:
	var side: float = absf(sin(axis))
	var gap: float = SIDE_GAP * side * (1.0 if s == 0 else -1.0)
	var neutral: Vector3 = Basis(Vector3.UP, turn) * Vector3(_center[s].x + gap, 0.0, _center[s].y)
	var along: float = (f.anchor.z - _center[s].y) * STRIDE[slot]
	var sway: float = (f.anchor.x - _center[s].x) * (1.0 - side)
	var ground: Vector3 = neutral + Basis(Vector3.UP, axis) * Vector3(sway, 0.0, along)
	# Déroulé du pied : réduit quand le pied n'est pas dans l'axe du trajet.
	var roll: float = cos(axis - turn)
	var tilt := Basis(Quaternion.IDENTITY.slerp(f.tilt.get_rotation_quaternion(), roll))
	return _rig.feet.compose(s, ground, f.yaw * (1.0 - side * 0.5) + turn, tilt, f.lift * LIFT[slot])
