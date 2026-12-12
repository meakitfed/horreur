class_name WorkerTasks
extends Node
## Registre des tâches WorkerThreadPool lancées par la génération (fonctions statiques).
## Une étape asynchrone lance une tâche puis attend sa fin sur plusieurs images ; si le jeu quitte
## entre-temps, la coroutine n'est jamais reprise et la tâche jamais attendue : le pool la garde
## (avec son lambda GDScript) jusqu'à sa propre destruction, après celle du langage -> violation
## d'accès à la fermeture (« Pages in use ... WorkerThreadPool::Group »).
## Instance en autoload « WorkerTaskGuard » (nom distinct de la classe) : à la sortie de l'arbre,
## elle attend toutes les tâches encore suivies. Classe nommée et non simple autoload : un script
## lancé par -s (tests/net_client.gd) compile ses dépendances avant l'enregistrement des autoloads.

static var _groups: Dictionary = {}  # id de groupe -> true
static var _tasks: Dictionary = {}   # id de tâche -> true
static var _loads: Dictionary = {}   # chemin chargé sur un thread -> demandes en cours


## Lance une tâche de groupe suivie (mêmes paramètres que add_group_task, haute priorité).
static func group(action: Callable, elements: int, label: String) -> int:
	var id: int = WorkerThreadPool.add_group_task(action, elements, -1, true, label)
	_groups[id] = true
	return id


## Lance une tâche simple suivie (haute priorité).
static func task(action: Callable, label: String) -> int:
	var id: int = WorkerThreadPool.add_task(action, true, label)
	_tasks[id] = true
	return id


## Attend la fin du groupe et le retire du registre (une seule fois par id).
static func finish_group(id: int) -> void:
	if _groups.erase(id):
		WorkerThreadPool.wait_for_group_task_completion(id)


## Attend la fin de la tâche et la retire du registre (une seule fois par id).
static func finish_task(id: int) -> void:
	if _tasks.erase(id):
		WorkerThreadPool.wait_for_task_completion(id)


## Lance un chargement sur les threads de chargement, suivi (faux si la demande échoue). Chaque
## demande acceptée appelle finish_load une fois (le moteur compte les demandes d'un même chemin).
static func request_load(path: String) -> bool:
	if ResourceLoader.load_threaded_request(path) != OK:
		return false
	_loads[path] = int(_loads.get(path, 0)) + 1
	return true


## Récupère le chargement (attend sa fin) et le retire du registre.
static func finish_load(path: String) -> Resource:
	var n: int = int(_loads.get(path, 0)) - 1
	if n > 0:
		_loads[path] = n
	else:
		_loads.erase(path)
	return ResourceLoader.load_threaded_get(path)


## Nombre de tâches, groupes et chargements encore suivis (diagnostic).
static func pending() -> int:
	return _groups.size() + _tasks.size() + _loads.size()


## Attend toutes les tâches et tous les chargements encore suivis.
static func finish_all() -> void:
	for id: int in _groups.keys():
		finish_group(id)
	for id: int in _tasks.keys():
		finish_task(id)
	for path: String in _loads.keys():
		while _loads.has(path):
			finish_load(path)


func _exit_tree() -> void:
	finish_all()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		finish_all()
