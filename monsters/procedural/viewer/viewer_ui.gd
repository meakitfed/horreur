class_name PMViewerUI
extends CanvasLayer
## Interface de la visionneuse : barre de boutons, champ de graine, panneau de fiche du monstre.

signal command(name: StringName)
signal seed_entered(value: int)

var info: RichTextLabel
var status: Label
var seed_edit: LineEdit
var _flash: Label
var _flash_time: float = 0.0

const BUTTONS: Array = [
	[&"prev", "◀ Précédent"], [&"next", "Suivant ▶"], [&"mutate", "Muter (M)"], [&"cross", "Croiser (C)"],
	[&"group", "Groupe ×3 (G)"], [&"lamp", "Lampe (F)"], [&"noise", "Bruit (B)"], [&"attack", "Attaque (A)"],
	[&"sound", "Son (S)"],
]


func _ready() -> void:
	layer = 50
	var bar := HBoxContainer.new()
	bar.position = Vector2(12.0, 10.0)
	bar.add_theme_constant_override(&"separation", 6)
	add_child(bar)
	for b: Array in BUTTONS:
		var button := Button.new()
		button.text = String(b[1])
		button.focus_mode = Control.FOCUS_NONE
		var id: StringName = b[0]
		button.pressed.connect(func() -> void: command.emit(id))
		bar.add_child(button)
	var label := Label.new()
	label.text = "  Graine :"
	bar.add_child(label)
	seed_edit = LineEdit.new()
	seed_edit.custom_minimum_size = Vector2(120.0, 0.0)
	seed_edit.text_submitted.connect(_on_seed)
	bar.add_child(seed_edit)
	var go := Button.new()
	go.text = "Aller"
	go.focus_mode = Control.FOCUS_NONE
	go.pressed.connect(func() -> void: _on_seed(seed_edit.text))
	bar.add_child(go)

	var panel := PanelContainer.new()
	panel.anchor_left = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = -430.0
	panel.offset_right = -10.0
	panel.offset_top = 52.0
	panel.anchor_bottom = 1.0
	panel.offset_bottom = -40.0
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.02, 0.025, 0.78)
	style.set_corner_radius_all(4)
	style.set_content_margin_all(10)
	panel.add_theme_stylebox_override(&"panel", style)
	add_child(panel)
	info = RichTextLabel.new()
	info.bbcode_enabled = true
	info.scroll_active = true
	info.add_theme_font_size_override(&"normal_font_size", 14)
	panel.add_child(info)

	status = Label.new()
	status.anchor_top = 1.0
	status.anchor_bottom = 1.0
	status.offset_top = -30.0
	status.offset_left = 12.0
	status.modulate = Color(1.0, 1.0, 1.0, 0.7)
	status.text = "Glisser : tourner · Molette : zoom · ←/→ ou Espace : précédent / suivant · F lampe · B bruit"
	add_child(status)

	_flash = Label.new()
	_flash.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_flash.offset_top = 70.0
	_flash.add_theme_font_size_override(&"font_size", 30)
	_flash.add_theme_color_override(&"font_color", Color(0.9, 0.2, 0.15))
	add_child(_flash)


func flash(text: String) -> void:
	_flash.text = text
	_flash_time = 1.4


func _process(delta: float) -> void:
	_flash_time -= delta
	_flash.visible = _flash_time > 0.0


func _on_seed(text: String) -> void:
	var t: String = text.strip_edges()
	if t.is_valid_int():
		seed_entered.emit(t.to_int())
	elif not t.is_empty():
		seed_entered.emit(hash(t) & 0x7fffffff)  # un mot donne aussi une graine


## Fiche complète : nom, rareté, traits, combos, état, relations, gènes.
static func describe(monsters: Array[ProcMonster], build_ms: float) -> String:
	if monsters.is_empty():
		return ""
	var m: ProcMonster = monsters[0]
	var p: PMPhenotype = m.phen
	var col: String = PMPhenotype.RARITY_COLORS[p.rarity].to_html(false)
	var t: String = "[font_size=24][b]%s[/b][/font_size]\n[i]%s[/i]\n" % [p.name, p.title]
	t += "[color=#%s][b]%s[/b][/color]  (%.1f pts)   graine [b]%d[/b]\n" % [col, p.rarity_name(), p.rarity_score, p.genome.seed_id]
	t += "[color=#888888]%s · %d os · construit en %.0f ms[/color]\n" % [p.genome.lineage.left(90), m.spec.bone_count(), build_ms]
	t += _archetype_line(p)
	if not p.combo_titles.is_empty():
		t += "\n[b]Combos[/b] : [color=#ffb347]%s[/color]\n" % " · ".join(p.combo_titles)
	t += "\n[b]Traits[/b]\n" + " · ".join(p.traits) + "\n"
	for i: int in monsters.size():
		var mi: ProcMonster = monsters[i]
		var state: String = mi.brain.state_name() if mi.brain != null else "-"
		t += "\n[b]%s[/b] : %s" % [mi.phen.name, state]
	if monsters.size() > 1 and monsters.size() <= 4:
		t += "\n\n[b]Relations[/b]"
		for a: ProcMonster in monsters:
			for b: ProcMonster in monsters:
				if a != b:
					t += "\n%s %s %s" % [a.phen.name, PMSocial.describe(a.phen, b.phen), b.phen.name]
	t += "\n\n[b]Gènes[/b] [color=#888888](0..1)[/color]"
	var fam: int = -1
	for i: int in PMGeneTable.count():
		if PMGeneTable.family_of(i) != fam:
			fam = PMGeneTable.family_of(i)
			t += "\n[color=#9ab]%s[/color] " % PMGeneTable.FAMILY_NAMES[fam]
		t += "%s %.2f  " % [PMGeneTable.gene_name(i), p.genome.genes[i]]
	return t


## Archétype (phase 2) : nom, idée, détail signature et détails gardés par le budget.
static func _archetype_line(p: PMPhenotype) -> String:
	var t: String = "\n[b]Archétype[/b] : [color=#c9a26b]%s[/color]\n" % p.archetype_name()
	if p.archetype != null:
		t += "[i]%s[/i]\n" % p.archetype.idea
	if not p.details.is_empty():
		var names: PackedStringArray = []
		for d: StringName in p.details:
			names.append(String(d))
		t += "Signature : [b]%s[/b] · détails : %s\n" % [p.signature_detail, ", ".join(names)]
	return t
