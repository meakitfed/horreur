class_name PMVoiceParams
extends RefCounted
## Paramètres tirés d'UNE variante (durée, contour de hauteur, voyelles, raucité, rythme, couches).
## Rempli par PMVoiceRecipes.draw, lu par les couches (PMVoiceLayer).

var category: StringName = &""
var index: int = 0
var duration: float = 1.0
## Contour de hauteur (Hz) : début, milieu, fin. Pour un pas : fréquence du choc.
var f_start: float = 110.0
var f_mid: float = 110.0
var f_end: float = 110.0
## Voyelle de départ et d'arrivée (glissement de formants).
var vowel_a: int = 0
var vowel_b: int = 0
var rasp: float = 0.0
## Rythme : nombre d'impulsions / syllabes (0 = continu) et part ouverte de chaque impulsion.
var pulses: int = 0
var duty: float = 0.6
## Bruit texturé : centre et Q du filtre.
var noise_hz: float = 800.0
var noise_q: float = 1.0
## Fréquence des cliquetis (Hz).
var click_hz: float = 2500.0
var attack: float = 0.05
var release: float = 0.3
var voices: int = 1
## Couches : la principale d'abord, puis les secondaires, avec gain et décalage (s) de chacune.
var layer_ids: Array[StringName] = []
var gains: PackedFloat32Array = []
var offsets: PackedFloat32Array = []
## Hauteur de lecture de la variante.
var pitch: float = 1.0
