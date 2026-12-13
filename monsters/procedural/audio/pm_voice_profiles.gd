class_name PMVoiceProfiles
extends RefCounted
## Registre des profils de voix : id d'archétype -> PMVoiceProfile, avec un profil par défaut si
## l'archétype est inconnu (ou pas encore créé).
## Ajouter un profil : audio/profiles/<id>.tres + 1 ligne dans BY_ARCHETYPE (id = celui de l'archétype).

const DEFAULT_RES := preload("res://monsters/procedural/audio/profiles/default.tres")
const BY_ARCHETYPE: Dictionary = {
	&"grand_maigre": preload("res://monsters/procedural/audio/profiles/grand_maigre.tres"),
	&"ecorche": preload("res://monsters/procedural/audio/profiles/ecorche.tres"),
	&"mere_araignee": preload("res://monsters/procedural/audio/profiles/mere_araignee.tres"),
	&"noye": preload("res://monsters/procedural/audio/profiles/noye.tres"),
	&"rampant": preload("res://monsters/procedural/audio/profiles/rampant.tres"),
	&"grappe": preload("res://monsters/procedural/audio/profiles/grappe.tres"),
	&"ver_gueule": preload("res://monsters/procedural/audio/profiles/ver_gueule.tres"),
	&"pantin_cire": preload("res://monsters/procedural/audio/profiles/pantin_cire.tres"),
}


static func default_profile() -> PMVoiceProfile:
	return DEFAULT_RES as PMVoiceProfile


static func for_archetype(archetype_id: StringName) -> PMVoiceProfile:
	var prof: PMVoiceProfile = BY_ARCHETYPE.get(archetype_id) as PMVoiceProfile
	return prof if prof != null else default_profile()


static func ids() -> Array[StringName]:
	var out: Array[StringName] = []
	for k: Variant in BY_ARCHETYPE.keys():
		out.append(StringName(str(k)))
	return out


## Profil d'un phénotype. Lu sans dépendre de la forme exacte de l'archétype (phase 2) :
## 1. p.archetype (PMArchetype) : `voice_profile` (PMVoiceProfile, ou clé de BY_ARCHETYPE) ;
## 2. sinon son `id` (ou le nom de son fichier .tres) -> for_archetype ;
## 3. p.archetype ou p.archetype_id texte -> for_archetype ; sinon le profil par défaut.
static func for_phenotype(p: PMPhenotype) -> PMVoiceProfile:
	var arch: Variant = p.get(&"archetype")
	if arch is Object and arch != null:
		var o: Object = arch
		var vp: Variant = o.get(&"voice_profile")
		if vp is PMVoiceProfile:
			return vp as PMVoiceProfile
		if (vp is StringName or vp is String) and not str(vp).is_empty():
			return for_archetype(StringName(str(vp)))
		var aid: Variant = o.get(&"id")
		if aid is String or aid is StringName:
			return for_archetype(StringName(str(aid)))
		if o is Resource and not (o as Resource).resource_path.is_empty():
			return for_archetype(StringName((o as Resource).resource_path.get_file().get_basename()))
	elif arch is String or arch is StringName:
		return for_archetype(StringName(str(arch)))
	var arch_id: Variant = p.get(&"archetype_id")
	if arch_id is String or arch_id is StringName:
		return for_archetype(StringName(str(arch_id)))
	return default_profile()
