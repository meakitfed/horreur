class_name PMVoiceRecipes
extends RefCounted
## Recettes des catégories (table de données) et tirage des paramètres d'une variante.
## base : d'où vient la hauteur (voice = f0 du monstre, weight = masse pour les pas, click = cliquetis).
## Ajouter une catégorie : 1 entrée ici + ses poids par humeur dans tuning/pm_audio_tuning.tres.

const CONTOURS: Dictionary = {
	&"flat": Vector3(1.0, 1.02, 0.98),
	&"fall": Vector3(1.15, 1.0, 0.7),
	&"rise": Vector3(0.75, 1.0, 1.25),
	&"arch": Vector3(0.85, 1.2, 0.8),
	&"dip": Vector3(1.1, 0.75, 1.0),
	&"wobble": Vector3(1.0, 1.15, 0.9),
}

const RECIPES: Dictionary = {
	&"growl": {&"dur": Vector2(0.6, 1.8), &"f0": Vector2(0.55, 0.9), &"base": &"voice",
		&"contours": [&"fall", &"arch", &"flat", &"wobble"], &"pulses": Vector2i(0, 3), &"duty": Vector2(0.5, 0.85),
		&"main": &"voiced", &"extras": [&"noise", &"gurgle", &"grain", &"transient"],
		&"attack": Vector2(0.05, 0.15), &"release": Vector2(0.3, 0.5), &"noise_hz": Vector2(200.0, 700.0)},
	&"scream": {&"dur": Vector2(0.8, 1.6), &"f0": Vector2(1.6, 2.8), &"base": &"voice",
		&"contours": [&"rise", &"arch", &"fall"], &"pulses": Vector2i(0, 0), &"duty": Vector2(0.6, 0.6),
		&"main": &"voiced", &"extras": [&"noise", &"grain", &"transient"],
		&"attack": Vector2(0.02, 0.1), &"release": Vector2(0.3, 0.6), &"noise_hz": Vector2(1500.0, 4000.0)},
	&"rale": {&"dur": Vector2(1.0, 2.4), &"f0": Vector2(0.35, 0.6), &"base": &"voice",
		&"contours": [&"fall", &"dip", &"flat"], &"pulses": Vector2i(3, 9), &"duty": Vector2(0.4, 0.8),
		&"main": &"voiced", &"extras": [&"gurgle", &"noise", &"grain"],
		&"attack": Vector2(0.1, 0.3), &"release": Vector2(0.4, 0.8), &"noise_hz": Vector2(300.0, 900.0)},
	&"click": {&"dur": Vector2(0.25, 0.9), &"f0": Vector2(0.85, 1.15), &"base": &"click",
		&"contours": [&"flat"], &"pulses": Vector2i(3, 10), &"duty": Vector2(0.3, 0.6),
		&"main": &"click", &"extras": [&"transient", &"noise", &"grain"],
		&"attack": Vector2(0.0, 0.01), &"release": Vector2(0.05, 0.1), &"noise_hz": Vector2(2000.0, 5000.0)},
	&"chitter": {&"dur": Vector2(0.3, 0.7), &"f0": Vector2(0.9, 1.3), &"base": &"click",
		&"contours": [&"flat"], &"pulses": Vector2i(10, 18), &"duty": Vector2(0.3, 0.5),
		&"main": &"click", &"extras": [&"transient", &"grain"],
		&"attack": Vector2(0.0, 0.01), &"release": Vector2(0.05, 0.1), &"noise_hz": Vector2(3000.0, 6000.0)},
	&"whisper": {&"dur": Vector2(1.2, 2.2), &"f0": Vector2(0.9, 1.2), &"base": &"voice",
		&"contours": [&"flat", &"fall"], &"pulses": Vector2i(5, 10), &"duty": Vector2(0.5, 0.9),
		&"main": &"noise", &"extras": [&"grain", &"click"],
		&"attack": Vector2(0.02, 0.05), &"release": Vector2(0.05, 0.2), &"noise_hz": Vector2(2500.0, 5000.0)},
	&"giggle": {&"dur": Vector2(0.8, 1.3), &"f0": Vector2(2.0, 2.8), &"base": &"voice",
		&"contours": [&"fall", &"wobble"], &"pulses": Vector2i(4, 8), &"duty": Vector2(0.4, 0.7),
		&"main": &"voiced", &"extras": [&"noise", &"grain"],
		&"attack": Vector2(0.01, 0.03), &"release": Vector2(0.1, 0.3), &"noise_hz": Vector2(1500.0, 3000.0)},
	&"breath": {&"dur": Vector2(0.85, 1.15), &"f0": Vector2(0.25, 0.25), &"base": &"voice",
		&"contours": [&"flat"], &"pulses": Vector2i(0, 0), &"duty": Vector2(0.6, 0.6),
		&"main": &"noise", &"extras": [&"gurgle"],
		&"attack": Vector2(0.0, 0.0), &"release": Vector2(0.0, 0.0), &"noise_hz": Vector2(500.0, 1100.0)},
	&"step": {&"dur": Vector2(0.25, 0.4), &"f0": Vector2(0.85, 1.15), &"base": &"weight",
		&"contours": [&"flat"], &"pulses": Vector2i(0, 0), &"duty": Vector2(0.6, 0.6),
		&"main": &"transient", &"extras": [&"noise", &"click"],
		&"attack": Vector2(0.0, 0.0), &"release": Vector2(0.05, 0.1), &"noise_hz": Vector2(600.0, 1200.0)},
	&"slither": {&"dur": Vector2(0.9, 1.5), &"f0": Vector2(1.0, 1.0), &"base": &"voice",
		&"contours": [&"flat"], &"pulses": Vector2i(0, 0), &"duty": Vector2(0.6, 0.6),
		&"main": &"noise", &"extras": [&"gurgle"],
		&"attack": Vector2(0.1, 0.2), &"release": Vector2(0.2, 0.4), &"noise_hz": Vector2(500.0, 900.0)},
}

## Gain des couches secondaires (la principale est à 1).
const EXTRA_GAIN := Vector2(0.25, 0.6)
## Décalage max d'une couche secondaire, en part de la durée.
const EXTRA_OFFSET: float = 0.3


static func has(category: StringName) -> bool:
	return RECIPES.has(category)


static func draw(cat: StringName, index: int, t: PMVoiceTraits, rng: RandomNumberGenerator,
		tun: PMAudioTuning) -> PMVoiceParams:
	var r: Dictionary = RECIPES[cat]
	var v := PMVoiceParams.new()
	v.category = cat
	v.index = index
	var dur: Vector2 = r[&"dur"]
	v.duration = rng.randf_range(dur.x, dur.y) / sqrt(t.tempo)
	if cat == &"breath":
		v.duration = clampf(1.0 / maxf(t.breath_rate, 0.05), 1.2, 5.0) * rng.randf_range(dur.x, dur.y)
	var fr: Vector2 = r[&"f0"]
	var f: float = _base_freq(r[&"base"], t) * rng.randf_range(fr.x, fr.y)
	var contours: Array = r[&"contours"]
	var c: Vector3 = CONTOURS[contours[rng.randi_range(0, contours.size() - 1)]]
	v.f_start = f * c.x * rng.randf_range(0.95, 1.05)
	v.f_mid = f * c.y * rng.randf_range(0.95, 1.05)
	v.f_end = f * c.z * rng.randf_range(0.95, 1.05)
	v.click_hz = _base_freq(&"click", t) * rng.randf_range(0.85, 1.15)
	v.vowel_a = t.vowel_home if rng.randf() < 0.5 else t.vowels[rng.randi_range(0, t.vowels.size() - 1)]
	v.vowel_b = t.vowels[rng.randi_range(0, t.vowels.size() - 1)]
	v.rasp = clampf(t.rasp * rng.randf_range(0.7, 1.3), 0.0, 1.0)
	var pr: Vector2i = r[&"pulses"]
	v.pulses = rng.randi_range(pr.x, pr.y)
	var dr: Vector2 = r[&"duty"]
	v.duty = rng.randf_range(dr.x, dr.y)
	var nh: Vector2 = r[&"noise_hz"]
	v.noise_hz = rng.randf_range(nh.x, nh.y)
	v.noise_q = rng.randf_range(0.8, 2.0)
	var at: Vector2 = r[&"attack"]
	v.attack = rng.randf_range(at.x, at.y)
	var rl: Vector2 = r[&"release"]
	v.release = minf(rng.randf_range(rl.x, rl.y), v.duration * 0.6)
	v.voices = t.chorus if cat == &"scream" or cat == &"growl" else 1
	_pick_layers(v, r, t, rng, tun)
	return v


static func _base_freq(base: StringName, t: PMVoiceTraits) -> float:
	if base == &"weight":
		return lerpf(130.0, 42.0, clampf(t.size / 2.0, 0.0, 1.0))
	if base == &"click":
		if t.creak:
			return lerpf(350.0, 800.0, t.click)
		return lerpf(1500.0, 4200.0, t.click) / sqrt(t.size)
	return t.f0


## Couche principale + 1-2 secondaires permises par le profil, mélangées par la graine.
static func _pick_layers(v: PMVoiceParams, r: Dictionary, t: PMVoiceTraits, rng: RandomNumberGenerator,
		tun: PMAudioTuning) -> void:
	v.layer_ids.append(r[&"main"])
	v.gains.append(1.0)
	v.offsets.append(0.0)
	var pool: Array[StringName] = []
	for e: Variant in r[&"extras"]:
		var id := StringName(str(e))
		if not t.allows(id):
			continue
		if id == &"gurgle" and t.wet < 0.35:
			continue
		if id == &"click" and v.category == &"step" and t.claws < 0.5:
			continue
		pool.append(id)
	for i: int in range(pool.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp: StringName = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var want: int = rng.randi_range(maxi(tun.layers_min, 1), maxi(tun.layers_max, 1)) - 1
	for k: int in mini(want, pool.size()):
		v.layer_ids.append(pool[k])
		v.gains.append(rng.randf_range(EXTRA_GAIN.x, EXTRA_GAIN.y))
		var onset: bool = pool[k] == &"transient"
		v.offsets.append(rng.randf_range(0.0, 0.05) if onset else rng.randf_range(0.0, v.duration * EXTRA_OFFSET))
