extends TestCase
## Voix des monstres procéduraux (phase 7) : banque à variantes déterministe, jamais deux fois la même
## vocalise de suite, assez de variantes entendues en 60 s simulées, archétypes qui sonnent différemment.

const MOODS: Array[StringName] = [PMVoiceMood.CALM, PMVoiceMood.CURIOUS, PMVoiceMood.HUNT,
		PMVoiceMood.ATTACK, PMVoiceMood.FLEE, PMVoiceMood.PAIN]
const VOCAL: Array[StringName] = [&"growl", &"scream", &"rale", &"click"]


func run(tree: SceneTree) -> void:
	await _voice_limit_release(tree)
	_shuffle_bag()
	_profiles()
	_moods()
	_determinism()
	_variety()
	_archetypes()


func _phen(seed_value: int) -> PMPhenotype:
	return PMPhenotypeBuilder.build(PMGenome.from_seed(seed_value))


## Un monstre libéré en pleine vocalise rend sa place dans la limite globale (dans l'arbre ou non).
func _voice_limit_release(tree: SceneTree) -> void:
	var base: int = PMAudio.active_voices
	var a := PMAudio.new()
	a.set_process(false)  # pas de banque à construire ici
	tree.root.add_child(a)
	a._hold_voice(5.0)
	a._hold_voice(5.0)
	check(PMAudio.active_voices == base + 1, "limite de voix : une vocalise comptée deux fois")
	tree.root.remove_child(a)
	check(PMAudio.active_voices == base, "limite de voix : non libérée à la sortie de l'arbre")
	a._release_voice()
	a.free()
	check(PMAudio.active_voices == base, "limite de voix : libération non idempotente")
	var b := PMAudio.new()
	b._hold_voice(5.0)
	b.free()
	check(PMAudio.active_voices == base, "limite de voix : non libérée par free() hors de l'arbre")
	for i: int in 3:
		var c := PMAudio.new()
		c.set_process(false)
		tree.root.add_child(c)
		c._hold_voice(5.0)
		c.queue_free()
	await tree.process_frame
	await tree.process_frame
	check(PMAudio.active_voices == base, "limite de voix : non libérée par queue_free() (%d au lieu de %d)" % [
			PMAudio.active_voices, base])
	check(PMAudio.active_voices >= 0, "limite de voix : compteur négatif")


func _shuffle_bag() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var bag := PMShuffleBag.new(3)
	var last: int = -1
	var seen: Dictionary = {}
	for i: int in 300:
		var d: int = bag.draw(rng)
		check(d != last, "sac mélangé : %d tiré deux fois de suite" % d)
		check(d >= 0 and d < 3, "sac mélangé : indice hors bornes")
		seen[d] = true
		last = d
	check(seen.size() == 3, "sac mélangé : un indice n'est jamais sorti")


func _profiles() -> void:
	check(PMVoiceProfiles.for_archetype(&"archetype_inconnu") == PMVoiceProfiles.default_profile(),
			"archétype inconnu : pas de profil par défaut")
	for id: StringName in PMVoiceProfiles.ids():
		var prof: PMVoiceProfile = PMVoiceProfiles.for_archetype(id)
		check(prof != null and prof.id == id, "profil %s : id incohérent" % id)
	for s: int in [1, 2, 3]:
		check(PMVoiceProfiles.for_phenotype(_phen(s)) != null, "graine %d : pas de profil de voix" % s)


func _moods() -> void:
	check(PMVoiceMood.from_brain_state(PMBrain.State.ATTACK) == PMVoiceMood.ATTACK, "humeur : attaque")
	check(PMVoiceMood.from_brain_state(PMBrain.State.APPROACH) == PMVoiceMood.HUNT, "humeur : chasse")
	check(PMVoiceMood.from_brain_state(PMBrain.State.STUNNED) == PMVoiceMood.PAIN, "humeur : douleur")
	check(PMVoiceMood.from_brain_state(PMBrain.State.WANDER) == PMVoiceMood.CALM, "humeur : calme")
	var tun: PMAudioTuning = PMVoiceBank.tuning()
	for m: StringName in MOODS:
		check(not tun.weights_for(m).is_empty(), "réglage : pas de poids pour l'humeur %s" % m)


func _determinism() -> void:
	var p: PMPhenotype = _phen(31)
	var a: Dictionary = PMVoiceBank.build(p, null, false, 2)
	var b: Dictionary = PMVoiceBank.build(p, null, false, 2)
	check(a.keys() == b.keys(), "banque : catégories non déterministes")
	for k: Variant in a.keys():
		var la: Array = a[k]
		var lb: Array = b[k]
		check(la.size() == lb.size(), "banque %s : nombre de variantes non déterministe" % k)
		for i: int in mini(la.size(), lb.size()):
			var va: PMVoiceVariant = la[i]
			var vb: PMVoiceVariant = lb[i]
			check(va.stems.size() == vb.stems.size(), "banque %s#%d : couches non déterministes" % [k, i])
			for s: int in mini(va.stems.size(), vb.stems.size()):
				check(va.stems[s].data == vb.stems[s].data, "banque %s#%d : son non déterministe" % [k, i])


## 60 s simulées en changeant d'humeur : aucune vocalise identique consécutive, assez de variantes.
func _variety() -> void:
	var tun: PMAudioTuning = PMVoiceBank.tuning()
	var t0: int = Time.get_ticks_usec()
	var bank: Dictionary = PMVoiceBank.build(_phen(5))
	print("  banque complète : %.0f ms" % (float(Time.get_ticks_usec() - t0) / 1000.0))
	for k: Variant in bank.keys():
		var arr: Array = bank[k]
		check(arr.size() >= 2, "catégorie %s : moins de 2 variantes" % k)
		if arr.size() >= 2:
			var v0: PMVoiceVariant = arr[0]
			var v1: PMVoiceVariant = arr[1]
			check(v0.stems[0].data != v1.stems[0].data, "catégorie %s : variantes 0 et 1 identiques" % k)
	var counts: Dictionary = PMVoiceBank.counts(bank)
	var dir := PMVoiceDirector.new()
	dir.setup(1234, tun, {})
	var dt: float = 1.0 / 30.0
	var steps: int = int(tun.test_sim_seconds / dt)
	var per_mood: int = maxi(1, steps / MOODS.size())
	var last: String = ""
	var repeats: int = 0
	var heard: Dictionary = {}
	var total: int = 0
	for i: int in steps:
		dir.set_mood(MOODS[mini(i / per_mood, MOODS.size() - 1)])
		var cat: StringName = dir.tick(dt, 0.3, counts)
		if cat == &"":
			continue
		var key: String = "%s#%d" % [cat, dir.next_index(cat, int(counts[cat]))]
		if key == last:
			repeats += 1
		last = key
		heard[key] = true
		total += 1
	print("  %d vocalises en %.0f s, %d variantes distinctes, %d répétitions consécutives" % [
			total, tun.test_sim_seconds, heard.size(), repeats])
	check(repeats == 0, "%d vocalises identiques consécutives" % repeats)
	check(heard.size() >= tun.test_min_distinct, "seulement %d variantes entendues (min %d)" % [
			heard.size(), tun.test_min_distinct])


## Empreinte spectrale : deux archétypes différents ne sonnent pas pareil (même graine).
func _archetypes() -> void:
	var tun: PMAudioTuning = PMVoiceBank.tuning()
	var p: PMPhenotype = _phen(8)
	var prints: Array[PackedFloat32Array] = []
	var ids: Array[StringName] = PMVoiceProfiles.ids()
	for id: StringName in ids:
		var bank: Dictionary = PMVoiceBank.build(p, PMVoiceProfiles.for_archetype(id), true, 2)
		prints.append(PMVoiceSpectrum.of_bank(bank, VOCAL))
	var sum: float = 0.0
	var pairs: int = 0
	var closest: float = 99.0
	for i: int in prints.size():
		for j: int in range(i + 1, prints.size()):
			var d: float = PMVoiceSpectrum.distance(prints[i], prints[j])
			sum += d
			pairs += 1
			closest = minf(closest, d)
	var mean: float = sum / float(maxi(pairs, 1))
	print("  empreinte spectrale : distance moyenne %.3f, plus proche %.3f (%d archétypes)" % [
			mean, closest, ids.size()])
	check(pairs > 0, "aucun profil d'archétype")
	check(mean > tun.test_spectral_min_distance, "archétypes trop proches : distance moyenne %.3f (min %.3f)" % [
			mean, tun.test_spectral_min_distance])
