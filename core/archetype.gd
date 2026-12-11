class_name Archetype
extends Resource
## Archétype data-driven générique (style de maison, type de pièce, événement d'histoire...) :
## un identifiant, un poids de tirage, des étiquettes libres et des paramètres libres.
## Les sous-classes ajoutent leurs champs typés ; un registre (liste de preload) les rassemble.
## Ajouter un archétype = 1 fichier .tres + 1 ligne dans le registre de son domaine.

@export var id: StringName
## Poids relatif de tirage (0 = jamais tiré).
@export var weight: float = 1.0
## Étiquettes libres (filtrage), par exemple « style:rural ».
@export var tags: PackedStringArray = PackedStringArray()
## Paramètres libres lus par les systèmes qui les connaissent : clé « <système>/<nom> »
## (ex. « lighting/ceiling_chance »). Permet d'ajouter un réglage sans changer le schéma.
@export var params: Dictionary = {}


func param(key: String, default: Variant = null) -> Variant:
	return params.get(key, default)


## Tirage pondéré déterministe parmi candidates (un seul rng.randf() consommé, même si la
## liste est vide). weight_of(archetype) -> float remplace le poids si elle est donnée.
static func pick(rng: RandomNumberGenerator, candidates: Array, weight_of: Callable = Callable()) -> Archetype:
	var r: float = rng.randf()
	var weights := PackedFloat64Array()
	var total: float = 0.0
	for a: Archetype in candidates:
		var w: float = maxf(weight_of.call(a) if weight_of.is_valid() else a.weight, 0.0)
		weights.append(w)
		total += w
	if candidates.is_empty() or total <= 0.0:
		return null
	var target: float = r * total
	var acc: float = 0.0
	for i: int in candidates.size():
		acc += weights[i]
		if target < acc:
			return candidates[i]
	return candidates[candidates.size() - 1]


## Indice tiré selon des poids (un seul rng.randf()).
static func pick_index(rng: RandomNumberGenerator, weights: PackedFloat32Array) -> int:
	var r: float = rng.randf()
	var total: float = 0.0
	for w: float in weights:
		total += maxf(w, 0.0)
	if weights.is_empty():
		return -1
	var target: float = r * total
	for i: int in weights.size():
		target -= maxf(weights[i], 0.0)
		if target < 0.0:
			return i
	return weights.size() - 1
