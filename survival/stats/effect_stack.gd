class_name EffectStack
extends RefCounted
## Effets actifs d'un survivant et résolution des stats (base + Σ ADD, × Π MUL, MAX, bornes).
## Pure logique (sans nœud) : testable seule. Les comportements sont appelés par SurvivorStats.

signal changed

var instances: Array[EffectInstance] = []


## Applique un effet selon son mode d'empilement. Renvoie l'instance touchée (ou null si refusé).
func apply(effect: StatusEffect, count: int = 1) -> EffectInstance:
	if effect == null:
		return null
	var limit: int = maxi(effect.max_stacks, 1)
	var current: EffectInstance = first(effect.id)
	match effect.stack_mode:
		StatusEffect.StackMode.REFRESH:
			if current != null:
				current.restart()
				changed.emit()
				return current
		StatusEffect.StackMode.ADD:
			if current != null:
				current.stacks = mini(current.stacks + maxi(count, 1), limit)
				current.restart()
				changed.emit()
				return current
		StatusEffect.StackMode.INDEPENDENT:
			if count_of(effect.id) >= limit:
				# Plein : on relance la plus ancienne plutôt que d'en ajouter.
				current.restart()
				current.elapsed = 0.0
				changed.emit()
				return current
	var inst := EffectInstance.new(effect, count if effect.stack_mode == StatusEffect.StackMode.ADD else 1)
	instances.append(inst)
	changed.emit()
	return inst


## Retire un effet (toutes ses instances) ; immediate = sans rampe de descente.
func remove(id: StringName, immediate: bool = false) -> void:
	for inst: EffectInstance in instances.duplicate():
		if inst.effect.id == id:
			_remove_instance(inst, immediate)
	changed.emit()


## Retire tous les effets portant ce tag.
func remove_tag(tag: StringName, immediate: bool = false) -> void:
	for inst: EffectInstance in instances.duplicate():
		if inst.effect.tags.has(tag):
			_remove_instance(inst, immediate)
	changed.emit()


func _remove_instance(inst: EffectInstance, immediate: bool) -> void:
	if immediate:
		inst.remaining = 0.0
	else:
		inst.begin_remove()


func clear() -> void:
	instances.clear()
	changed.emit()


func first(id: StringName) -> EffectInstance:
	for inst: EffectInstance in instances:
		if inst.effect.id == id:
			return inst
	return null


func has(id: StringName) -> bool:
	return first(id) != null


func has_tag(tag: StringName) -> bool:
	for inst: EffectInstance in instances:
		if inst.effect.tags.has(tag):
			return true
	return false


## Nombre de piles d'un effet (somme des instances).
func stacks_of(id: StringName) -> int:
	var n: int = 0
	for inst: EffectInstance in instances:
		if inst.effect.id == id:
			n += inst.stacks
	return n


func count_of(id: StringName) -> int:
	var n: int = 0
	for inst: EffectInstance in instances:
		if inst.effect.id == id:
			n += 1
	return n


## Avance le temps ; renvoie les instances expirées (déjà retirées) pour leurs on_remove.
func tick(dt: float) -> Array[EffectInstance]:
	var gone: Array[EffectInstance] = []
	for inst: EffectInstance in instances:
		inst.tick(dt)
		if inst.expired():
			gone.append(inst)
	for inst: EffectInstance in gone:
		instances.erase(inst)
	if not gone.is_empty():
		changed.emit()
	return gone


## Valeur résolue d'une stat.
func resolve_stat(stat: StringName) -> float:
	var add: float = 0.0
	var mul: float = 1.0
	var floor_value: float = -INF
	for inst: EffectInstance in instances:
		var w: float = inst.weight()
		if w <= 0.0:
			continue
		for m: StatModifier in inst.effect.modifiers:
			if m.stat != stat:
				continue
			match m.op:
				StatModifier.Op.ADD:
					add += m.value * inst.stacks * w
				StatModifier.Op.MUL:
					mul *= lerpf(1.0, pow(m.value, inst.stacks), w)
				StatModifier.Op.MAX:
					floor_value = maxf(floor_value, m.value * w)
	var v: float = (float(Stat.BASE.get(stat, 0.0)) + add) * mul
	if floor_value > -INF:
		v = maxf(v, floor_value)
	return Stat.clamp_value(stat, v)


## Toutes les stats résolues.
func resolve() -> Dictionary[StringName, float]:
	var out: Dictionary[StringName, float] = {}
	for stat: StringName in Stat.BASE:
		out[stat] = resolve_stat(stat)
	return out


## Couleur de teinte : moyenne des couleurs des effets pondérée par leur contribution.
func resolve_tint_color() -> Color:
	var sum := Color(0.0, 0.0, 0.0, 0.0)
	var total: float = 0.0
	for inst: EffectInstance in instances:
		var a: float = inst.effect.tint_amount() * inst.stacks * inst.weight()
		if a > 0.0:
			sum += inst.effect.tint_color * a
			total += a
	if total <= 0.0:
		return Color(1.0, 1.0, 1.0)
	var c: Color = sum / total
	c.a = 1.0
	return c


## Profil de perception et de corps (ce que voit / entend / peut faire le joueur).
func resolve_profile() -> PerceptionProfile:
	var p := PerceptionProfile.new()
	for stat: StringName in Stat.PROFILE:
		p.values[stat] = resolve_stat(stat)
	p.tint_color = resolve_tint_color()
	return p
