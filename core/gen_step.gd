class_name GenStep
extends RefCounted
## Étape de génération. Sous-classer, puis l'enregistrer dans GenPipeline.STEPS.
## Règles : lire/écrire uniquement via le GenContext ; créer ses nœuds uniquement sous `out` ;
## tirer l'aléatoire de ctx.rng(id()) ou ctx.seed_for(...) pour rester déterministe.


## Identifiant court : nom du nœud de sortie et clé de l'aléatoire.
func id() -> String:
	return "step"


## Peut contenir des `await ctx.checkpoint()` pour étaler un travail long.
func run(_ctx: GenContext, _out: Node3D) -> void:
	pass
