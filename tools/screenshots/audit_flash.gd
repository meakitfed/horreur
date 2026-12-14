extends RefCounted
## Mesure des « flashs » à l'écran (mode audit des captures, phase 0) : chaque image rendue est
## réduite à une grille de luminance (32×18 par défaut, moyenne par case) ; un saut d'une image à
## la suivante au-dessus du seuil, sur une case (flash local : yeux, reflet) ou sur la moyenne
## (flash plein écran : bloom), compte comme un flash. Seuils : tools/audit_settings.tres.

const AuditSettings := preload("res://tools/audit_settings.gd")

var s: AuditSettings
var jumps: int = 0
var raw_jumps: int = 0
var _prev_ref := PackedFloat32Array()
var frames: int = 0
var worst_cell: float = 0.0
var worst_mean: float = 0.0
var _prev := PackedFloat32Array()
var _prev_mean: float = 0.0
## Diagnostic : si non vide, les premières paires d'images d'un saut y sont enregistrées
## (préfixe + n° d'image), avec la case fautive ; cases des sauts dans jump_cells.
var dump_prefix: String = ""
var dump_max: int = 3
var jump_cells := PackedStringArray()
var _dumps: int = 0
var _prev_img: Image


func _init(settings: AuditSettings) -> void:
	s = settings


## Ajoute une image ; counted = false pendant la mise en route de la lampe (rien n'est compté,
## mais l'image sert de référence à la suivante). ref : même image rendue avec les monstres en
## matière mate neutre (sans émission ni reflet). Si elle est fournie, un saut n'est attribué aux
## monstres que s'il s'écarte de ce que la lumière seule explique : la valeur attendue d'une case
## est sa valeur précédente × (variation de la même case dans le rendu mat). Le bord du faisceau
## qui balaie un corps (ou un mur) n'est donc pas compté ; un reflet, une émission ou un œil
## qui s'allume, si. raw_jumps garde le compte brut (comme sur `main`).
func add(img: Image, counted: bool, ref: Image = null) -> void:
	var lum: PackedFloat32Array = grid_luminance(img, s.flash_grid)
	if lum.is_empty():
		return
	var rl: PackedFloat32Array = grid_luminance(ref, s.flash_grid) if ref != null else PackedFloat32Array()
	var mean: float = 0.0
	for v: float in lum:
		mean += v
	mean /= float(lum.size())
	if counted and _prev.size() == lum.size():
		var cell_jump: float = 0.0
		var raw_cell: float = 0.0
		var worst_i: int = 0
		var pred_mean: float = 0.0
		var use_ref: bool = rl.size() == lum.size() and _prev_ref.size() == lum.size()
		for i: int in lum.size():
			var raw: float = absf(lum[i] - _prev[i])
			raw_cell = maxf(raw_cell, raw)
			var pred: float = _prev[i]
			if use_ref:
				pred = clampf(_prev[i] * (rl[i] + 0.01) / (_prev_ref[i] + 0.01), 0.0, 1.0)
			pred_mean += pred
			var dj: float = absf(lum[i] - pred)
			if dj > cell_jump:
				cell_jump = dj
				worst_i = i
		pred_mean /= float(lum.size())
		var mean_jump: float = absf(mean - (pred_mean if use_ref else _prev_mean))
		worst_cell = maxf(worst_cell, cell_jump)
		worst_mean = maxf(worst_mean, mean_jump)
		if raw_cell > s.flash_cell_jump or absf(mean - _prev_mean) > s.flash_mean_jump:
			raw_jumps += 1
		if cell_jump > s.flash_cell_jump or mean_jump > s.flash_mean_jump:
			jumps += 1
			var cx: int = worst_i % s.flash_grid.x
			var cy: int = worst_i / s.flash_grid.x
			jump_cells.append("i%d:(%d,%d)%+.2f" % [frames, cx, cy, lum[worst_i] - _prev[worst_i]])
			if not dump_prefix.is_empty() and _dumps < dump_max and _prev_img != null:
				_dumps += 1
				_prev_img.save_png("%s_%03d_a.png" % [dump_prefix, frames])
				img.save_png("%s_%03d_b.png" % [dump_prefix, frames])
		frames += 1
	_prev = lum
	_prev_ref = rl
	_prev_mean = mean
	if not dump_prefix.is_empty():
		_prev_img = img


## Monstres en matière mate neutre (rendu de référence) ou matières d'origine (on = false).
## Particules (spores) figées pendant la mesure : leur mouvement n'est pas un flash.
static func set_matte(viewer: Node, monsters: Array, on: bool) -> void:
	var mat: StandardMaterial3D = null
	if on:
		mat = StandardMaterial3D.new()
		mat.albedo_color = Color(0.5, 0.5, 0.5)
		mat.roughness = 1.0
		mat.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	for x: Variant in monsters:
		var n: Node = x as Node
		if n == null or not is_instance_valid(n):
			continue
		for mi: Node in n.find_children("*", "GeometryInstance3D", true, false):
			if mi is CPUParticles3D:
				(mi as CPUParticles3D).speed_scale = 0.0
				(mi as CPUParticles3D).material_override = mat
			elif mi is MeshInstance3D:
				(mi as MeshInstance3D).material_override = mat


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
