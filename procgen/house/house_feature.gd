class_name HouseFeature
extends RefCounted
## Une étape de génération d'une maison, enregistrée par une ligne dans HouseFeatures.ORDER.
## Trois passes, chacune dans l'ordre de la liste :
## 1. plan(ctx) : données seulement (décisions, trous, réservations...) ; toutes les maisons du
##    monde, à la génération. Une feature ne voit que ce que les précédentes ont écrit.
## 2. build(ctx, out) : nœuds permanents (maillages de structure, collisions) sous `out`.
##    Toutes les maisons, à la génération : tout ce qui entre en collision est créé ici, pour
##    que le navmesh cuit une fois pour toutes reste juste.
## 3. build_detail(ctx, out) : détail visuel streamé (objets, decals, lumières), sans collision,
##    créé à l'approche du joueur et détruit en s'éloignant. Doit être une fonction pure du
##    contexte (après plan) : même résultat à chaque chargement. État propre au chargement :
##    ctx.detail (remis à zéro avant chaque chargement).
## Règles : communiquer uniquement par le HouseContext ; ne jamais chercher les nœuds d'une autre
## feature ; aléatoire uniquement par ctx.rng("<id>/<clé>") ; rendre la main dans les longues
## boucles avec `await ctx.step()`.


## Identifiant court : nom des nœuds de sortie et préfixe des clés d'aléatoire.
func id() -> StringName:
	return &"feature"


## Vrai pour l'aménagement intérieur (mobilier, décor, éclairage) : sauté si
## ProceduralHouse.furnish est faux.
func furnishing() -> bool:
	return false


func plan(_ctx: HouseContext) -> void:
	pass


func build(_ctx: HouseContext, _out: Node3D) -> void:
	pass


func build_detail(_ctx: HouseContext, _out: Node3D) -> void:
	pass
