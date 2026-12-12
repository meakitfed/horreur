class_name PMBrainSocial
extends RefCounted
## Comportements entre monstres (état SOCIAL de PMBrain) : suivre, meute, combat, fuite, imitation,
## monter sur le dos, danse, chasse, colosse peureux.

const R := PMSocial.Rel


## Cherche un partenaire proche avec qui interagir ; vrai si l'état SOCIAL commence.
static func try_start(b: PMBrain) -> bool:
	var best: ProcMonster = null
	var best_d: float = 1e9
	var best_rel: int = R.IGNORE
	for node: Node3D in b.w.monsters:
		var other: ProcMonster = node as ProcMonster
		if other == null or other == b.m or not is_instance_valid(other) or other.carried_by == b.m:
			continue
		var rel: int = PMSocial.relation(b.p, other.phen)
		if rel == R.IGNORE:
			continue
		var d: float = b.m.global_position.distance_to(other.global_position)
		if d < best_d:
			best_d = d
			best = other
			best_rel = rel
	if best == null:
		return false
	# Les plus sociables (ou les plus hargneux) s'y mettent plus souvent.
	var drive: float = maxf(b.p.sociability, maxf(b.p.aggression, b.p.mimicry))
	if b.rng.randf() > 0.25 + drive * 0.6:
		return false
	if b.partner != null and b.partner.action_started.is_connected(b.echo_action):
		b.partner.action_started.disconnect(b.echo_action)
	b.partner = best
	b.relation = best_rel
	b._enter(PMBrain.State.SOCIAL)
	if best_rel == R.MIMIC:
		if not best.action_started.is_connected(b.echo_action):
			best.action_started.connect(b.echo_action)
		if not best.audio.vocalized.is_connected(b.echo_voice):
			best.audio.vocalized.connect(b.echo_voice)
	return true


static func should_stop(b: PMBrain) -> bool:
	if b.partner == null or not is_instance_valid(b.partner):
		return true
	if b.relation == R.RIDE and b.m.carried_by != null:
		return b.state_time > 40.0
	return b.state_time > (14.0 if b.relation != R.PACK else 25.0)


## Pilote le monstre pendant l'interaction ; retourne l'excitation voulue.
static func act(b: PMBrain, delta: float) -> float:
	var m: ProcMonster = b.m
	var o: ProcMonster = b.partner
	if o == null or not is_instance_valid(o):
		m.desired_velocity = Vector3.ZERO
		return 0.0
	var me: Vector3 = PMBrain._flat(m.global_position)
	var them: Vector3 = PMBrain._flat(o.global_position)
	var d: float = me.distance_to(them)
	var gap: float = m.radius() + o.radius()
	m.look_at_point(o.head_world(), 1.0)
	match b.relation:
		R.FOLLOW:
			m.desired_velocity = b.seek(them - o.forward() * (gap + 0.6), b.p.speed, 0.4)
			return 0.2
		R.PACK:
			var side: Vector3 = o.global_transform.basis.x.normalized() * (gap + 0.4) * (1.0 if b.p.genome.seed_id % 2 == 0 else -1.0)
			m.desired_velocity = b.seek(them + side, maxf(b.p.speed, o.phen.speed), 0.3) + o.velocity * 0.5
			m.look_at_point(b.w.eye_for(m.global_position), b.awareness)
			return 0.3
		R.FIGHT, R.HUNT:
			b.orbit += delta * (0.9 if b.relation == R.FIGHT else 0.3)
			var ring: float = gap + 0.4
			var spot: Vector3 = them + Vector3(cos(b.orbit), 0.0, sin(b.orbit)) * ring
			if b.relation == R.HUNT:
				spot = them
			m.desired_velocity = b.seek(spot, b.p.speed * 1.3, 0.2)
			m.face_point = them
			m.has_face_point = true
			if d < gap + 0.6 and b.attack_cooldown <= 0.0:
				m.play_action(&"attack")
				b.attack_cooldown = b.rng.randf_range(1.6, 3.5)
				if o.brain != null and o.brain.state != PMBrain.State.FROZEN:
					o.play_action(&"flinch")
			return 0.9
		R.FLEE, R.SHY:
			var away: Vector3 = (me - them).normalized() if d > 0.01 else Vector3.BACK
			m.desired_velocity = b.seek(m.global_position + away * 3.0, b.p.speed * 1.5) if d < 5.0 else Vector3.ZERO
			if b.relation == R.SHY and d < 2.5 and not m.animator.actions.is_busy() and b.rng.randf() < delta * 0.8:
				m.play_action(&"scream")
			m.animator.hide_face = 1.0 if d < 3.0 else 0.0
			return 0.8
		R.MIMIC:
			# Même vitesse, même cap, à côté de lui ; ses gestes et sa voix reviennent en écho.
			m.desired_velocity = b.seek(them + o.global_transform.basis.x.normalized() * (gap + 0.5), b.p.speed, 0.3) * 0.5 + o.velocity
			m.face_point = m.global_position + o.forward() * 3.0
			m.has_face_point = o.velocity.length() < 0.1
			return 0.3
		R.RIDE:
			if m.carried_by == null:
				m.desired_velocity = b.seek(them, b.p.speed * 1.2, 0.1)
				if d < gap * 0.7 + 0.3:
					m.carried_by = o
			else:
				m.desired_velocity = Vector3.ZERO
				m.look_at_point(b.w.eye_for(m.global_position), 0.6)
			return 0.2
		R.DANCE:
			b.orbit += delta * 1.6
			var mid: Vector3 = (me + them) * 0.5
			var r: float = gap * 0.6 + 0.3
			var spot2: Vector3 = mid + Vector3(cos(b.orbit), 0.0, sin(b.orbit)) * r
			m.desired_velocity = b.seek(spot2, b.p.speed * 1.2, 0.1)
			m.face_point = them
			m.has_face_point = true
			if not m.animator.actions.is_busy() and b.rng.randf() < delta * 0.3:
				m.play_action(&"sway")
			return 0.5
	m.desired_velocity = Vector3.ZERO
	return 0.0
