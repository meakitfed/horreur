class_name PMCoherence
extends RefCounted
## Contraintes de cohérence : un monstre aberrant, oui ; un monstre cassé, non.
## Appliqué après la traduction des gènes, avant les combos.

const P := PMGeneTable.Plan
const G := PMGeneTable.Gait


static func apply(p: PMPhenotype) -> void:
	# Pas de tête : les yeux et une bouche migrent sur le corps.
	if p.head_count == 0:
		p.eye_place = PMGeneTable.Eyes.BODY
		p.body_mouths = maxi(p.body_mouths, 1)
	# Colonie : les petits corps portent les yeux ; pas de cou ni de bras.
	if p.plan == P.COLONY:
		p.head_count = 0
		p.eye_place = PMGeneTable.Eyes.BODY
		p.eye_count = clampi(p.eye_count, 1, 3)
		p.arm_pairs = 0
		p.tentacles = mini(p.tentacles, 3)
		p.tail_len = 0.0
		p.horns = 0
		p.scale = minf(p.scale, 1.2)
	# Aveugle : il se guide au bruit.
	if p.eye_count == 0:
		p.noise_attraction = maxf(p.noise_attraction, 0.8)
		if p.eye_place == PMGeneTable.Eyes.STALKS:
			p.eye_place = PMGeneTable.Eyes.NORMAL
	# Serpent / mille-pattes : c'est déjà une queue.
	if p.plan == P.SERPENT or p.plan == P.CENTIPEDE:
		p.tail_len = 0.0
		p.girth = minf(p.girth, 0.2 * p.scale)
	# Démarches possibles selon le plan.
	match p.plan:
		P.SERPENT:
			p.gait = _keep(p.gait, [G.WRITHE, G.CRAWL, G.GLIDE])
		P.FLOATER:
			p.gait = G.GLIDE
		P.CRAWLER:
			p.gait = _keep(p.gait, [G.CRAWL, G.DRAG, G.WRITHE])
		P.COLONY:
			p.gait = G.HOP
		P.ARACHNID, P.HEXAPOD, P.CENTIPEDE:
			if p.gait == G.HOP or p.gait == G.DRAG or p.gait == G.CRAWL or p.gait == G.GLIDE:
				p.gait = G.WALK
		_:
			if p.gait == G.GLIDE or p.gait == G.CRAWL or p.gait == G.WRITHE:
				p.gait = G.WALK
	# Gros corps sur pattes fines : on épaissit les pattes.
	if p.has_legs():
		var min_thick: float = p.girth * (0.22 + 0.25 * p.fat) / sqrt(float(p.leg_pairs))
		p.leg_thick = maxf(p.leg_thick, min_thick)
	# Les bipèdes ont des jambes au moins aussi longues que leur tronc (sinon rendu « nain » cassé).
	if p.plan == P.BIPED or p.plan == P.TRIPOD:
		p.leg_len = maxf(p.leg_len, p.spine_len * 0.85)
	# Membre manquant : seulement s'il en reste assez pour tenir debout.
	if p.missing_limb and p.leg_pairs < 2 and p.arm_pairs == 0:
		p.missing_limb = false
	# Galop réservé aux quadrupèdes et plus ; un bipède qui « galope » sautille.
	if p.gait == G.GALLOP and p.leg_pairs < 2:
		p.gait = G.HOP
	# Une hydre a toujours un vrai cou.
	if p.head_count >= 2:
		p.neck_len = maxf(p.neck_len, 0.25 * p.scale)
	# Les yeux restent proportionnés à la tête.
	p.eye_size = minf(p.eye_size, p.head_size * 0.16 if p.head_count > 0 else p.girth * 0.35)
	# Le corps flottant ne pèse rien : pas de vitesse délirante, mais une lente dérive.
	if p.plan == P.FLOATER:
		p.speed = minf(p.speed, 1.4)
	p.rags = p.rags and (p.plan == P.BIPED or p.plan == P.CRAWLER or p.plan == P.TRIPOD or p.plan == P.FLOATER)


## Démarche gardée si elle est permise (choix de l'archétype), sinon ramenée dans la liste.
static func _keep(gait: int, allowed: Array[int]) -> int:
	return gait if allowed.has(gait) else allowed[gait % allowed.size()]
