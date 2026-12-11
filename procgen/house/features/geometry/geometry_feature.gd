extends HouseFeature
## Géométrie : maille la structure (HouseBuilder) d'après les données finales du contexte (murs,
## régions de sol, de plafond et de toit, trous compris) et crée ses collisions.


func id() -> StringName:
	return &"geometry"


func build(ctx: HouseContext, out: Node3D) -> void:
	await HouseBuilder.new(ctx, out).build()
