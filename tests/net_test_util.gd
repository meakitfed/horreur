class_name NetTestUtil
extends RefCounted
## Outils des tests réseau (partagés par test_net_e2e.gd et net_client.gd).


## Première porte mobile du monde, dans l'ordre de l'arbre (le même chez tous les joueurs).
static func first_door(world: Node) -> HouseDoor:
	for n: Node in world.find_children("*", "", true, false):
		var d: HouseDoor = n as HouseDoor
		if d != null and not d.fixed and d.is_inside_tree():
			return d
	return null


## Attend que cond() soit vraie (au plus timeout secondes de temps réel). Rend vrai si atteint.
static func wait_until(tree: SceneTree, cond: Callable, timeout: float) -> bool:
	var t0: int = Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 > int(timeout * 1000.0):
			return false
		await tree.process_frame
	return true
