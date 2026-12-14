extends RefCounted
## Mesure des « flashs » à l'écran (mode audit des captures, phase 0) : chaque image rendue est
## réduite à une grille de luminance (32×18 par défaut, moyenne par case) ; un saut d'une image à
## la suivante au-dessus du seuil, sur une case (flash local : yeux, reflet) ou sur la moyenne
## (flash plein écran : bloom), compte comme un flash. Seuils : tools/audit_settings.tres.

const AuditSettings := preload("res://tools/audit_settings.gd")

var s: AuditSettings
var jumps: int = 0
var frames: int = 0
var worst_cell: float = 0.0
var worst_mean: float = 0.0
var _prev := PackedFloat32Array()
var _prev_mean: float = 0.0


func _init(settings: AuditSettings) -> void:
	s = settings


## Ajoute une image ; counted = false pendant la mise en route de la lampe (rien n'est compté,
## mais l'image sert de référence à la suivante).
func add(img: Image, counted: bool) -> void:
	var lum: PackedFloat32Array = grid_luminance(img, s.flash_grid)
	if lum.is_empty():
		return
	var mean: float = 0.0
	for v: float in lum:
		mean += v
	mean /= float(lum.size())
	if counted and _prev.size() == lum.size():
		var cell_jump: float = 0.0
		for i: int in lum.size():
			cell_jump = maxf(cell_jump, absf(lum[i] - _prev[i]))
		var mean_jump: float = absf(mean - _prev_mean)
		worst_cell = maxf(worst_cell, cell_jump)
		worst_mean = maxf(worst_mean, mean_jump)
		if cell_jump > s.flash_cell_jump or mean_jump > s.flash_mean_jump:
			jumps += 1
		frames += 1
	_prev = lum
	_prev_mean = mean


## Luminance (0..1, Rec. 709 sur les valeurs affichées) moyenne de chaque case de la grille.
static func grid_luminance(img: Image, grid: Vector2i) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	if img == null or img.is_empty() or grid.x <= 0 or grid.y <= 0:
		return out
	var small: Image = img.get_region(Rect2i(Vector2i.ZERO, img.get_size()))
	if small.is_compressed():
		return out
	small.convert(Image.FORMAT_RGBA8)
	# Réductions par 2 (moyenne de 4 pixels) tant que possible, puis bilinéaire jusqu'à la grille.
	while small.get_width() >= grid.x * 2 and small.get_height() >= grid.y * 2:
		small.shrink_x2()
	small.resize(grid.x, grid.y, Image.INTERPOLATE_BILINEAR)
	out.resize(grid.x * grid.y)
	for y: int in grid.y:
		for x: int in grid.x:
			var c: Color = small.get_pixel(x, y)
			out[y * grid.x + x] = 0.2126 * c.r + 0.7152 * c.g + 0.0722 * c.b
	return out


## Ampoules de la visionneuse figées à leur valeur de base : leur grésillement serait compté
## comme flash. Lu par nom (variables internes de PMViewerRoom, identiques sur `main`).
static func freeze_room(viewer: Node) -> void:
	for n: Node in viewer.get_children():
		var room: PMViewerRoom = n as PMViewerRoom
		if room == null:
			continue
		room.set_process(false)
		var bulbs: Variant = room.get(&"_bulbs")
		var base: Variant = room.get(&"_bulb_base")
		if bulbs is Array and base is PackedFloat32Array:
			var arr: Array = bulbs
			var values: PackedFloat32Array = base
			for i: int in mini(arr.size(), values.size()):
				var bulb: OmniLight3D = arr[i] as OmniLight3D
				if bulb != null:
					bulb.light_energy = values[i]
