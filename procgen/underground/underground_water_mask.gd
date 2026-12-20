class_name UndergroundWaterMask
extends RefCounted
## Masque du plan d'eau du monde (env/water.gdshader, paramètres globaux underground_water_mask
## et underground_mask_size) : texture de la carte, noire au-dessus des souterrains là où le
## terrain est plus haut que l'eau. Le plan d'eau couvre toute la carte : vu par une bouche de
## galerie ou un puits, il traverserait les galeries creusées sous son niveau. Là où le terrain
## est au-dessus de l'eau, aucune vraie eau n'est visible : la masquer ne cache rien d'autre.
## Blanche ailleurs (sans masque, texture blanche par défaut : rien n'est masqué).

## Taille d'un texel (m).
const TEXEL := 1.0
## Terrain au moins à cette hauteur au-dessus de l'eau pour masquer (m).
const ABOVE := 0.2
## Marge autour de chaque case (m) : parois irrégulières, puits, raccords.
const MARGIN := 1.5


static func build(ctx: GenContext, networks: Array[UndergroundNetwork]) -> ImageTexture:
	var res: int = ceili(ctx.map_size / TEXEL)
	var img := Image.create(res, res, false, Image.FORMAT_L8)
	img.fill(Color.WHITE)
	var half_map: float = ctx.map_size * 0.5
	for n: UndergroundNetwork in networks:
		var reach: float = n.cell * 0.5 + MARGIN
		for at: Vector2i in n.cells:
			var center: Vector2 = n.to_world(n.cell_center(at))
			var r: float = reach * 1.42
			var i0: int = clampi(floori((center.x - r + half_map) / TEXEL), 0, res - 1)
			var i1: int = clampi(ceili((center.x + r + half_map) / TEXEL), 0, res - 1)
			var j0: int = clampi(floori((center.y - r + half_map) / TEXEL), 0, res - 1)
			var j1: int = clampi(ceili((center.y + r + half_map) / TEXEL), 0, res - 1)
			for i: int in range(i0, i1 + 1):
				for j: int in range(j0, j1 + 1):
					var w := Vector2((i + 0.5) * TEXEL - half_map, (j + 0.5) * TEXEL - half_map)
					var l: Vector2 = n.to_local(w) - n.cell_center(at)
					if absf(l.x) > reach or absf(l.y) > reach:
						continue
					if ctx.height.sample(w) > ctx.water_level + ABOVE:
						img.set_pixel(i, j, Color.BLACK)
	return ImageTexture.create_from_image(img)
