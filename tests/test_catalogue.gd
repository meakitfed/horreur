extends TestCase
## Catalogues éditables (docs/CATALOGUE.md, docs/CATALOGUE_MONSTRES.md) : chaque id enregistré dans
## un registre y apparaît sous la forme `id`, pour que le catalogue ne dérive pas du code.
## Le sens inverse n'est pas vérifié : une ligne « 🆕 à faire » peut ne pas encore exister.

const CATALOGUE := "res://docs/CATALOGUE.md"
const CATALOGUE_MONSTRES := "res://docs/CATALOGUE_MONSTRES.md"


func run(_tree: SceneTree) -> void:
	var survie: String = _read(CATALOGUE)
	var monstres: String = _read(CATALOGUE_MONSTRES)
	if survie.is_empty() or monstres.is_empty():
		return
	for e: StatusEffect in SurvivalRegistry.EFFECTS:
		_expect(survie, CATALOGUE, "effet", e.id)
	for it: ItemDef in SurvivalRegistry.ITEMS:
		_expect(survie, CATALOGUE, "objet", it.id)
		if it.component(WeaponComponent) != null:
			_expect(survie, CATALOGUE, "arme", it.id)
	for d: DiseaseDef in SurvivalRegistry.DISEASES:
		_expect(survie, CATALOGUE, "maladie", d.id)
	for r: ItemRecipe in SurvivalRegistry.RECIPES:
		_expect(survie, CATALOGUE, "recette", r.id)
	for t: LootTable in SurvivalRegistry.LOOT:
		_expect(survie, CATALOGUE, "table de butin", t.id)
	for c: ShelterCriterion in SurvivalRegistry.CRITERIA:
		_expect(survie, CATALOGUE, "critère d'abri", c.id)
	for mod: UndergroundModule in UndergroundModules.LIST:
		_expect(survie, CATALOGUE, "module souterrain", mod.id)
	for rt: UndergroundRoomType in UndergroundRoomTypes.LIST:
		_expect(survie, CATALOGUE, "salle souterraine", rt.id)
	for et: UndergroundEntranceType in UndergroundEntranceTypes.LIST:
		_expect(survie, CATALOGUE, "entrée souterraine", et.id)
	for dt: UndergroundDecorType in UndergroundDecorTypes.list():
		_expect(survie, CATALOGUE, "décor souterrain", dt.id)
	for st: UndergroundSoundType in UndergroundSoundTypes.list():
		_expect(survie, CATALOGUE, "son souterrain", st.id)
	for ev: DirectorEvent in SurvivalRegistry.EVENTS:
		_expect(monstres, CATALOGUE_MONSTRES, "événement", ev.id)
	for m: MonsterDef in MonsterRegistry.DEFS:
		_expect(monstres, CATALOGUE_MONSTRES, "monstre", m.id)
	for a: PMArchetype in PMArchetypeRegistry.LIST:
		_expect(monstres, CATALOGUE_MONSTRES, "archétype", a.id)
	for s: PMSkinPreset in PMSkinRegistry.LIST:
		_expect(monstres, CATALOGUE_MONSTRES, "matériau", s.id)
	for p: PMPart in PMPartRegistry.make_all():
		_expect(monstres, CATALOGUE_MONSTRES, "partie", p.id())


func _read(path: String) -> String:
	var text: String = FileAccess.get_file_as_string(path)
	check(not text.is_empty(), "catalogue introuvable ou vide : " + path)
	return text


func _expect(text: String, path: String, kind: String, id: StringName) -> void:
	check(text.contains("`%s`" % id), "%s `%s` absent de %s (ajouter sa ligne)" % [kind, id, path.get_file()])
