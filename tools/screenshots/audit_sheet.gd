extends RefCounted
## Planches-contacts du mode audit (phase 0) : vignettes recadrées au format de la case, posées en
## grille avec leur légende (graine, archétype, vue), rendues dans la fenêtre puis lues en image.

## Légendes : taille, contour, marge (pixels de la planche).
const FONT_SIZE: int = 15
const OUTLINE: int = 5
const LABEL_MARGIN := Vector2(6.0, 4.0)
## Au-dessus de toute l'interface du jeu et de la visionneuse.
const LAYER: int = 120


## Découpe centrale au rapport de la case puis réduction à sa taille.
static func fit(img: Image, cell: Vector2i) -> Image:
	var w: int = img.get_width()
	var h: int = img.get_height()
	var aspect: float = float(cell.x) / float(cell.y)
	var cw: int = mini(w, roundi(float(h) * aspect))
	var ch: int = mini(h, roundi(float(cw) / aspect))
	var out: Image = img.get_region(Rect2i((w - cw) / 2, (h - ch) / 2, cw, ch))
	out.resize(cell.x, cell.y, Image.INTERPOLATE_LANCZOS)
	return out


## Taille d'une case pour une planche de size découpée en grid.
static func cell_size(size: Vector2i, grid: Vector2i) -> Vector2i:
	return Vector2i(size.x / maxi(grid.x, 1), size.y / maxi(grid.y, 1))


## Pages « une colonne par graine, une ligne par vue » : [[cells, labels], …] pour render().
## cells_by_seed : graine -> Array d'images (une par vue) ; labels : graine -> légende.
static func view_pages(seeds: PackedInt32Array, cells_by_seed: Dictionary, labels: Dictionary,
		views: Array[String], grid: Vector2i) -> Array[Array]:
	var done: Array[int] = []
	for sd: int in seeds:
		if cells_by_seed.has(sd):
			done.append(sd)
	var pages: Array[Array] = []
	for start: int in range(0, done.size(), grid.x):
		var cells: Array[Image] = []
		var texts := PackedStringArray()
		cells.resize(grid.x * grid.y)
		texts.resize(grid.x * grid.y)
		for col: int in mini(grid.x, done.size() - start):
			var sd: int = done[start + col]
			var imgs: Array = cells_by_seed[sd]
			for row: int in mini(mini(grid.y, imgs.size()), views.size()):
				cells[row * grid.x + col] = imgs[row] as Image
				if row == 0:
					texts[row * grid.x + col] = "%s\n%s" % [labels.get(sd, str(sd)), views[row]]
				else:
					texts[row * grid.x + col] = "%d · %s" % [sd, views[row]]
		pages.append([cells, texts])
	return pages


## Pages d'une seule vue par graine, en grille (gros plans) : [[cells, labels], …].
static func single_pages(seeds: PackedInt32Array, image_by_seed: Dictionary, labels: Dictionary,
		view: String, grid: Vector2i) -> Array[Array]:
	var done: Array[int] = []
	for sd: int in seeds:
		if image_by_seed.has(sd):
			done.append(sd)
	var per: int = maxi(grid.x * grid.y, 1)
	var pages: Array[Array] = []
	for start: int in range(0, done.size(), per):
		var cells: Array[Image] = []
		var texts := PackedStringArray()
		for k: int in mini(per, done.size() - start):
			var sd: int = done[start + k]
			cells.append(image_by_seed[sd] as Image)
			texts.append("%s\n%s" % [labels.get(sd, str(sd)), view])
		pages.append([cells, texts])
	return pages


## Rend la planche (cells[i] null = case vide) et renvoie l'image affichée (size).
static func render(tree: SceneTree, size: Vector2i, grid: Vector2i, cells: Array[Image], labels: PackedStringArray) -> Image:
	var layer := CanvasLayer.new()
	layer.layer = LAYER
	tree.root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color.BLACK
	bg.position = Vector2.ZERO
	bg.size = Vector2(size)
	layer.add_child(bg)
	var cell: Vector2i = cell_size(size, grid)
	for i: int in mini(cells.size(), grid.x * grid.y):
		var pos := Vector2(float((i % grid.x) * cell.x), float((i / grid.x) * cell.y))
		if cells[i] != null:
			var tr := TextureRect.new()
			tr.texture = ImageTexture.create_from_image(cells[i])
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.position = pos
			tr.size = Vector2(cell)
			layer.add_child(tr)
		var lb := Label.new()
		lb.text = labels[i] if i < labels.size() else ""
		lb.position = pos + LABEL_MARGIN
		lb.size = Vector2(cell) - LABEL_MARGIN * 2.0
		lb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		lb.add_theme_font_size_override(&"font_size", FONT_SIZE)
		lb.add_theme_color_override(&"font_color", Color.WHITE)
		lb.add_theme_color_override(&"font_outline_color", Color.BLACK)
		lb.add_theme_constant_override(&"outline_size", OUTLINE)
		layer.add_child(lb)
	# Deux images : mise en page des contrôles, puis rendu complet.
	await tree.process_frame
	await tree.process_frame
	await RenderingServer.frame_post_draw
	var img: Image = tree.root.get_texture().get_image()
	if img.get_width() >= size.x and img.get_height() >= size.y and img.get_size() != size:
		img.crop(size.x, size.y)  # La fenêtre gagne parfois 1 px de haut.
	layer.queue_free()
	return img
