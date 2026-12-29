class_name WorldMemo
extends RefCounted
## Résultats des calculs lourds d'un monde (données pures : nombres, tableaux, chaînes), rangés par
## clé. Trois usages, sans rien changer aux étapes :
## - vide (défaut) : rien n'est gardé, chaque étape calcule ;
## - enregistrement (recording) : l'outil tools/mondes note ce que les étapes calculent ;
## - relecture : les étapes reprennent les données et ne font plus que poser la 3D.
## Règle : une valeur ne dépend que de la graine (et du code de génération), et ne contient ni nœud,
## ni ressource. Une valeur relue ne doit pas être modifiée sur place.

var recording: bool = false
var _data: Dictionary = {}


static func from_data(data: Dictionary) -> WorldMemo:
	var m := WorldMemo.new()
	m._data = data
	return m


func has(key: String) -> bool:
	return not recording and _data.has(key)


func fetch(key: String) -> Variant:
	return _data[key]


## Note une valeur (sans effet hors enregistrement).
func put(key: String, value: Variant) -> void:
	if recording:
		_data[key] = value


func data() -> Dictionary:
	return _data


## Champs d'objets simples (variables de script, sans objet dedans) en tableaux, un par objet.
static func pack(list: Array) -> Array[Array]:
	var out: Array[Array] = []
	if list.is_empty():
		return out
	var names: PackedStringArray = _fields(list[0])
	for o: Object in list:
		var row: Array = []
		for n: String in names:
			row.append(o.get(n))
		out.append(row)
	return out


## Objets de la classe script refaits à partir de pack().
static func unpack(rows: Array, script: GDScript) -> Array[Object]:
	var out: Array[Object] = []
	if rows.is_empty():
		return out
	var names := PackedStringArray()
	for row: Array in rows:
		var o: Object = script.new()
		if names.is_empty():
			names = _fields(o)
		for k: int in names.size():
			o.set(names[k], row[k])
		out.append(o)
	return out


static func _fields(o: Object) -> PackedStringArray:
	var out := PackedStringArray()
	for p: Dictionary in o.get_property_list():
		if int(p["usage"]) & PROPERTY_USAGE_SCRIPT_VARIABLE:
			assert(int(p["type"]) != TYPE_OBJECT, "WorldMemo : champ objet « %s »" % p["name"])
			out.append(p["name"])
	return out
