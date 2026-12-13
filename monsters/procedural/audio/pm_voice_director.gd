class_name PMVoiceDirector
extends RefCounted
## Choix des vocalises (pur, sans nœud : testable en temps simulé) : la catégorie dépend de l'humeur
## (PMVoiceMood, tirée de l'état du cerveau) et du profil ; la variante sort d'un sac mélangé par
## catégorie (jamais deux fois la même de suite).

var tuning: PMAudioTuning
var mood: StringName = PMVoiceMood.CALM
var rng := RandomNumberGenerator.new()
## Catégorie -> multiplicateur (profil d'archétype, clés texte).
var bias: Dictionary = {}
var _bags: Dictionary = {}
var _timer: float = 2.0


func setup(seed_value: int, tun: PMAudioTuning, category_bias: Dictionary) -> void:
	rng.seed = seed_value
	tuning = tun
	bias = category_bias
	var iv: Vector2 = tuning.interval_for(mood)
	_timer = rng.randf_range(iv.x * 0.5, iv.y)


## Vrai si l'humeur change ; la prochaine vocalise arrive alors plus tôt (réaction).
func set_mood(m: StringName) -> bool:
	if m == mood:
		return false
	mood = m
	var iv: Vector2 = tuning.interval_for(mood)
	_timer = minf(_timer, rng.randf_range(iv.x * 0.3, iv.x))
	return true


## Avance le temps ; renvoie la catégorie à jouer maintenant, ou &"" (counts : catégorie -> nombre).
func tick(delta: float, excitement: float, counts: Dictionary) -> StringName:
	_timer -= delta * (1.0 + excitement * tuning.excitement_speedup)
	if _timer > 0.0:
		return &""
	var iv: Vector2 = tuning.interval_for(mood)
	_timer = rng.randf_range(iv.x, iv.y)
	return pick_category(counts)


func pick_category(counts: Dictionary) -> StringName:
	var weights: Dictionary = tuning.weights_for(mood)
	var cats: Array[StringName] = []
	var ws := PackedFloat32Array()
	var total: float = 0.0
	for key: Variant in weights.keys():
		var cat := StringName(str(key))
		if int(counts.get(cat, 0)) <= 0:
			continue
		var w: float = float(weights[key]) * float(bias.get(String(cat), 1.0))
		if w <= 0.0:
			continue
		cats.append(cat)
		ws.append(w)
		total += w
	if total <= 0.0:
		return &"growl" if int(counts.get(&"growl", 0)) > 0 else &""
	var roll: float = rng.randf() * total
	for i: int in cats.size():
		roll -= ws[i]
		if roll <= 0.0:
			return cats[i]
	return cats[cats.size() - 1]


## Variante suivante de la catégorie (sac mélangé).
func next_index(cat: StringName, count: int) -> int:
	var bag: PMShuffleBag = _bags.get(cat) as PMShuffleBag
	if bag == null or bag.size != count:
		bag = PMShuffleBag.new(count)
		_bags[cat] = bag
	return bag.draw(rng)
