extends SandboxRoom
## Un exemplaire de chaque objet du jeu, une table par catégorie (dossier de survival/items/defs).

## Largeur de tables par rangée et pas des rangées (m).
const ROW_WIDTH := 8.0
const ROW_STEP := 2.0
const TABLE_GAP := 1.2


func id() -> StringName:
	return &"objets"


func title() -> String:
	return "Objets"


func room_size() -> Vector2:
	return Vector2(ROW_WIDTH + 2.6, 1.6 + _rows().size() * ROW_STEP)


func build() -> void:
	_each_table(func(_category: String, defs: Array[ItemDef], center: Vector3) -> void: table(center, _width(defs)))


func populate() -> void:
	_each_table(func(category: String, defs: Array[ItemDef], center: Vector3) -> void:
		shelve(defs, center, "objet")
		var text: String = tuning.category_names.get(category, category.capitalize())
		kit.label(self, text, center + Vector3(0.0, 1.55, -0.2), 0.16))


## Catégorie -> objets, dans l'ordre du registre.
static func categories() -> Dictionary[String, Array]:
	var out: Dictionary[String, Array] = {}
	for d: ItemDef in SurvivalRegistry.ITEMS:
		var category: String = d.resource_path.get_base_dir().get_file()
		if not out.has(category):
			var fresh: Array[ItemDef] = []
			out[category] = fresh
		out[category].append(d)
	return out


func _width(defs: Array[ItemDef]) -> float:
	return defs.size() * tuning.item_spacing + 0.1


## Rangées de catégories tenant dans ROW_WIDTH.
func _rows() -> Array[PackedStringArray]:
	var out: Array[PackedStringArray] = []
	var used: float = INF
	var all: Dictionary[String, Array] = categories()
	for category: String in all:
		var w: float = _width(all[category])
		if used + TABLE_GAP + w > ROW_WIDTH:
			out.append(PackedStringArray())
			used = -TABLE_GAP
		out[-1].append(category)
		used += TABLE_GAP + w
	return out


## Appelle place(catégorie, objets, centre au sol) pour chaque table.
func _each_table(place: Callable) -> void:
	var all: Dictionary[String, Array] = categories()
	var rows: Array[PackedStringArray] = _rows()
	for i: int in rows.size():
		var total: float = -TABLE_GAP
		for category: String in rows[i]:
			total += _width(all[category]) + TABLE_GAP
		var x: float = -total * 0.5
		for category: String in rows[i]:
			var w: float = _width(all[category])
			place.call(category, all[category], Vector3(x + w * 0.5, 0.0, -size.y + 0.5 + (rows.size() - 1 - i) * ROW_STEP))
			x += w + TABLE_GAP
