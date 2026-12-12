class_name CardPlantMesh
extends RefCounted
## Petites plantes en cartes croisées, pied à l'origine : jeune conifère (vues de côté debout,
## plus une vue de dessus à mi-hauteur), buisson (cartes inclinées en étoile, plus un dessus),
## touffe d'herbe haute (trois cartes à 60°). Déterministe pour une même graine.


## Jeune sapin / pin d'environ `height` m : ligne `row` (0..2) de l'atlas.
static func sapling(atlas: int, row: int, height: float, plant_seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = plant_seed
	var cards := CardBuilder.new()
	var yaw: float = rng.randf() * PI
	var center := Vector3(0.0, height * 0.4, 0.0)
	for k: int in 3:
		var cell: int = row * 3 + (k % 2)
		var side := Vector3(cos(yaw + k * PI / 3.0), 0.0, sin(yaw + k * PI / 3.0))
		var h: float = height * rng.randf_range(0.9, 1.05)
		cards.add_card(Vector3(0.0, -0.05, 0.0), Vector3.UP, side, h * FoliageAtlas.aspect(atlas, cell), h,
				FoliageAtlas.rect(atlas, cell), Vector2(0.0, 1.0), center, Vector2(0.55, 1.0))
	var top: int = row * 3 + 2
	var w: float = height * 0.55
	var d := Vector3(cos(yaw), 0.0, sin(yaw))
	cards.add_card(Vector3(0.0, height * 0.3, 0.0) - d * w * 0.5, d, d.rotated(Vector3.UP, PI * 0.5),
			w * FoliageAtlas.aspect(atlas, top), w, FoliageAtlas.rect(atlas, top), Vector2(0.5, 0.8),
			Vector3(0.0, -0.5, 0.0), Vector2(0.7, 0.7), 0.0, false)
	var mesh := ArrayMesh.new()
	cards.commit(mesh, FoliageAtlas.foliage(atlas))
	return mesh


## Buisson d'environ `height` m : cartes des vues de côté autour du centre, penchées vers
## l'extérieur, et une vue de dessus.
static func bush(atlas: int, row: int, height: float, plant_seed: int, look: StringName = &"") -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = plant_seed
	var cards := CardBuilder.new()
	var n: int = 5
	var yaw: float = rng.randf() * TAU
	var center := Vector3(0.0, height * 0.35, 0.0)
	for k: int in n:
		var cell: int = FoliageAtlas.SIDE_CELLS[(row * 2 + k) % FoliageAtlas.SIDE_CELLS.size()]
		var a: float = yaw + TAU * float(k) / n + rng.randf_range(-0.3, 0.3)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side: Vector3 = out.rotated(Vector3.UP, PI * 0.5)
		var tilt: float = rng.randf_range(0.15, 0.4)
		var up: Vector3 = (Vector3.UP * cos(tilt) + out * sin(tilt)).normalized()
		var h: float = height * rng.randf_range(0.8, 1.05)
		cards.add_card(out * height * 0.12 - Vector3.UP * 0.05, up, side, h * FoliageAtlas.aspect(atlas, cell), h,
				FoliageAtlas.rect(atlas, cell), Vector2(0.0, 1.0), center, Vector2(0.5, 1.0))
	var top: int = FoliageAtlas.TOP_CELLS[row % 3]
	var w: float = height * 0.9
	var d := Vector3(cos(yaw), 0.0, sin(yaw))
	cards.add_card(Vector3(0.0, height * 0.55, 0.0) - d * w * 0.5, d, d.rotated(Vector3.UP, PI * 0.5),
			w * FoliageAtlas.aspect(atlas, top), w, FoliageAtlas.rect(atlas, top), Vector2(0.6, 0.9),
			Vector3(0.0, -0.4, 0.0), Vector2(0.8, 0.8), 0.0, false)
	var mesh := ArrayMesh.new()
	cards.commit(mesh, FoliageAtlas.foliage(atlas, look))
	return mesh


## Touffe d'herbe haute large d'environ `width` m : trois cartes à 60°, touffes différentes.
static func grass(width: float, plant_seed: int) -> ArrayMesh:
	var atlas: int = FoliageAtlas.Atlas.GRASS
	var rng := RandomNumberGenerator.new()
	rng.seed = plant_seed
	var cards := CardBuilder.new()
	var yaw: float = rng.randf() * PI
	var first: int = rng.randi() % 4
	for k: int in 3:
		var cell: int = (first + k) % 4
		var side := Vector3(cos(yaw + k * PI / 3.0), 0.0, sin(yaw + k * PI / 3.0))
		var w: float = width * rng.randf_range(0.8, 1.1)
		var h: float = w / FoliageAtlas.aspect(atlas, cell) * 1.25
		cards.add_card(Vector3(0.0, -0.04, 0.0), Vector3.UP, side, w, h, FoliageAtlas.rect(atlas, cell),
				Vector2(0.0, 1.0), Vector3(0.0, -0.3, 0.0), Vector2(0.45, 1.0), 0.0, false)
	var mesh := ArrayMesh.new()
	cards.commit(mesh, FoliageAtlas.foliage(atlas))
	return mesh
