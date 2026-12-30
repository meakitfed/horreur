class_name SandboxPanel
extends Node3D
## Tableau de commandes tourné vers +Z : titre, puis boutons et leviers rangés en lignes. Chaque commande a un
## identifiant unique dans Sandbox.controls (« effet/ivresse »), pour la retrouver par code.

const CELL := Vector2(1.02, 0.44)
const TOP := 1.95
## Rangées au plus : au-delà, le bas est trop près du sol.
const MAX_ROWS := 4

var _sandbox: Sandbox
var _columns: int = 1
var _count: int = 0


## count : nombre de commandes prévu, dont dépend la largeur ; rows : hauteur en rangées.
static func create(sandbox: Sandbox, title: String, count: int, rows: int = MAX_ROWS) -> SandboxPanel:
	var p := SandboxPanel.new()
	p._sandbox = sandbox
	p._columns = columns_for(count, rows)
	var used: int = ceili(float(maxi(count, 1)) / p._columns)
	var size := Vector3(width_for(count, rows), used * CELL.y + 0.08, 0.04)
	p.add_child(sandbox.kit.slab(size, Vector3(0.0, TOP + CELL.y * 0.5 - size.y * 0.5 + 0.04, -0.01), Color(0.07, 0.08, 0.1)))
	sandbox.kit.label(p, title, Vector3(0.0, TOP + 0.42, 0.02), 0.13, maxf(size.x, 2.0))
	return p


static func columns_for(count: int, rows: int = MAX_ROWS) -> int:
	return maxi(ceili(float(count) / rows), 1)


static func width_for(count: int, rows: int = MAX_ROWS) -> float:
	return columns_for(count, rows) * CELL.x + 0.1


func button(id: StringName, text: String, action: Callable) -> SandboxControl:
	return _add(id, SandboxControl.create(_sandbox.kit, text, action))


func lever(id: StringName, text: String, on: bool, action: Callable) -> SandboxControl:
	return _add(id, SandboxControl.create(_sandbox.kit, text, action, true, on))


func _add(id: StringName, control: SandboxControl) -> SandboxControl:
	assert(not _sandbox.controls.has(id), "Commande en double : %s" % id)
	_sandbox.controls[id] = control
	control.name = String(id).validate_node_name()
	control.position = Vector3((_count % _columns - (_columns - 1) * 0.5) * CELL.x, TOP - (_count / _columns) * CELL.y, 0.035)
	_count += 1
	add_child(control)
	return control
