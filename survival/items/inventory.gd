class_name Inventory
extends RefCounted
## Inventaire d'un joueur : emplacements (null = vide) de piles, emplacement en main (selected).
## Tenu par l'hôte ; le propriétaire en reçoit une copie (to_array / apply_array). Pas de poids.

signal changed

var slots: Array[ItemStack] = []
var selected: int = 0


func _init(size: int = 8) -> void:
	slots.resize(maxi(size, 1))


func size() -> int:
	return slots.size()


func get_slot(i: int) -> ItemStack:
	return slots[i] if i >= 0 and i < slots.size() else null


func selected_stack() -> ItemStack:
	return get_slot(selected)


func select(i: int) -> void:
	var s: int = posmod(i, slots.size())
	if s != selected:
		selected = s
		changed.emit()


## Nombre d'exemplaires de stack qui tiennent encore (piles compatibles, puis emplacements vides).
func space_for(stack: ItemStack) -> int:
	var room: int = 0
	var max_n: int = stack.max_stack()
	for s: ItemStack in slots:
		if s == null:
			room += max_n
		elif s.can_merge(stack):
			room += maxi(max_n - s.count, 0)
	return room


func can_add(stack: ItemStack) -> bool:
	return stack != null and stack.count > 0 and space_for(stack) >= stack.count


## Ajoute la pile (complète d'abord les piles compatibles) ; rend le nombre qui n'a pas tenu.
func add(stack: ItemStack) -> int:
	if stack == null or stack.count <= 0:
		return 0
	var left: int = stack.count
	var max_n: int = stack.max_stack()
	for s: ItemStack in slots:
		if left > 0 and s != null and s.can_merge(stack) and s.count < max_n:
			var n: int = mini(max_n - s.count, left)
			s.count += n
			left -= n
	for i: int in slots.size():
		if left > 0 and slots[i] == null:
			var n: int = mini(max_n, left)
			slots[i] = ItemStack.new(stack.id, n, stack.state.duplicate(true))
			left -= n
	if left != stack.count:
		changed.emit()
	return left


## Retire count exemplaires de l'emplacement (count < 0 : toute la pile) ; rend ce qui a été retiré.
func remove(slot: int, count: int = -1) -> ItemStack:
	var s: ItemStack = get_slot(slot)
	if s == null:
		return null
	var n: int = s.count if count < 0 else mini(count, s.count)
	if n <= 0:
		return null
	var out := ItemStack.new(s.id, n, s.state.duplicate(true))
	s.count -= n
	if s.count <= 0:
		slots[slot] = null
	changed.emit()
	return out


## Déplace la pile d'un emplacement vers un autre : vers une case vide, complète une pile
## compatible (le reste reste en place), sinon échange les deux. Vrai si quelque chose a bougé.
func move(from: int, to: int) -> bool:
	var a: ItemStack = get_slot(from)
	if a == null or from == to or to < 0 or to >= slots.size():
		return false
	var b: ItemStack = slots[to]
	if b != null and b.can_merge(a) and b.count < b.max_stack():
		var n: int = mini(b.max_stack() - b.count, a.count)
		b.count += n
		a.count -= n
		if a.count <= 0:
			slots[from] = null
	else:
		slots[to] = a
		slots[from] = b
	changed.emit()
	return true


func count_of(id: StringName) -> int:
	var n: int = 0
	for s: ItemStack in slots:
		if s != null and s.id == id:
			n += s.count
	return n


func is_full() -> bool:
	return not slots.has(null)


func is_empty() -> bool:
	for s: ItemStack in slots:
		if s != null:
			return false
	return true


## Forme réseau : [selected, [pile ou [] par emplacement]].
func to_array() -> Array:
	var data: Array = []
	for s: ItemStack in slots:
		data.append(s.to_array() if s != null else [])
	return [selected, data]


func apply_array(a: Array) -> void:
	if a.size() < 2:
		return
	var data: Array = a[1]
	slots.resize(maxi(data.size(), 1))
	for i: int in data.size():
		slots[i] = ItemStack.from_array(data[i] as Array)
	selected = clampi(int(a[0]), 0, slots.size() - 1)
	changed.emit()
