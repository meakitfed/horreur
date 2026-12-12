class_name HudStyle
extends RefCounted
## Style commun du HUD de survie : sobre, discret, lisible sur la nuit comme sur le plein jour
## (contour noir), mêmes teintes que l'invite d'interaction (InteractionPrompt) et les menus
## (MenuStyle). Aucun fond opaque : les effets de vue (PerceptionFX, couche -1) restent visibles,
## le HUD est dessiné par-dessus sans les annuler.

## Couche des éléments permanents du HUD (comme InteractionPrompt) et de l'inventaire (sous la
## pause, 50, et l'écran de fin, 40).
const LAYER := 5
const LAYER_INVENTORY := 30

const TEXT := InteractionPrompt.TEXT_COLOR
const BRIGHT := InteractionPrompt.KEY_COLOR
const DIM := Color(0.62, 0.61, 0.57)
## Danger (alerte d'aube, valeur basse) et calme (nuit, rappel).
const DANGER := Color(0.92, 0.42, 0.32)
const WARM := Color(0.88, 0.72, 0.45)
const CALM := Color(0.72, 0.78, 0.86)
const SAFE := Color(0.6, 0.78, 0.6)
## Fonds translucides (cases, panneaux) et bordure de la case en main.
const PANEL := Color(0.03, 0.03, 0.035, 0.5)
const PANEL_DARK := Color(0.02, 0.02, 0.025, 0.72)
const BORDER := Color(0.85, 0.8, 0.66, 0.9)


## Texte avec contour (lisible sur fond blanc du jour comme sur la nuit).
static func label(size: int, color: Color = TEXT, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.horizontal_alignment = align
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_size_override(&"font_size", size)
	l.add_theme_color_override(&"font_color", color)
	l.add_theme_color_override(&"font_outline_color", Color(0.0, 0.0, 0.0, 0.85))
	l.add_theme_constant_override(&"outline_size", 4)
	return l


## Fond de case ou de panneau (coins arrondis, bordure facultative).
static func box(bg: Color = PANEL, border: Color = Color(0, 0, 0, 0), width: int = 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(3)
	s.border_color = border
	s.set_border_width_all(width)
	s.set_content_margin_all(6.0)
	return s


## Nom de la touche d'une action (remappage et disposition du clavier compris).
static func key(action: StringName) -> String:
	return InteractionPrompt.key_label(action)


## Durée lisible : « 45 s », « 2:05 ».
static func duration(seconds: float) -> String:
	var s: int = ceili(maxf(seconds, 0.0))
	return "%d s" % s if s < 60 else "%d:%02d" % [s / 60, s % 60]
