class_name PMVoiceProfile
extends Resource
## Profil de voix d'un archétype (audio/profiles/<id>.tres) : plages de hauteur, raucité, voyelles,
## couches permises, catégories favorisées. Deux archétypes ne sonnent pas pareil ; les gènes de
## voix du monstre placent ensuite sa voix DANS ces plages.

@export var id: StringName = &"default"
## Multiplie la hauteur issue des gènes, puis la borne (Hz).
@export var pitch_scale: float = 1.0
@export var pitch_range: Vector2 = Vector2(40.0, 600.0)
## Le gène 0..1 est ramené dans ces plages.
@export var rasp_range: Vector2 = Vector2(0.0, 1.0)
@export var chaos_range: Vector2 = Vector2(0.0, 1.0)
## Voyelles permises (0 a, 1 o, 2 u, 3 i, 4 e) ; vide = toutes.
@export var vowels: PackedInt32Array = []
@export var formant_shift: float = 1.0
## Sous-harmonique ajoutée (voix « double »), 0..1.
@export var sub_amount: float = 0.0
## Rythme : > 1 plus rapide (vocalises plus courtes, souffle plus vif).
@export var tempo: float = 1.0
## Couches permises (voir PMVoiceRegistry) ; vide = toutes. La couche principale d'une catégorie
## est toujours permise.
@export var layers: PackedStringArray = []
## Catégories ajoutées même sans le gène / combo correspondant (ex. « chitter », « giggle »).
@export var extra_categories: PackedStringArray = []
## Catégorie -> multiplicateur du poids de tirage (clés texte).
@export var category_bias: Dictionary = {}
