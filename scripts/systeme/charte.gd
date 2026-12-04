extends RefCounted
## Charte du Reliquaire : couleurs, polices et cadres communs à tous les écrans.
## Les valeurs viennent de donnees/charte.json (moddable).

const Donnees := preload("res://scripts/systeme/donnees.gd")

static var _polices := {}

## Taille de référence de l'interface (audit I-3) : tous les écrans sont dessinés pour 1280 × 720 et
## s'agrandissent avec la fenêtre. Posée une seule fois au lancement, par Outils.installer.
const TAILLE_ECRAN := Vector2i(1280, 720)


static func regler_ecran(fenetre: Window) -> void:
	fenetre.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	fenetre.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	fenetre.content_scale_size = TAILLE_ECRAN


static func couleur(nom: String) -> Color:
	var c := Donnees.couleur(Donnees.valeur("charte", "couleurs", {}).get(nom), Color.MAGENTA)
	# Contraste élevé : les textes secondaires (brume) s'éclaircissent, les fonds foncent.
	if contraste_eleve():
		match nom:
			"brume":
				c = c.lightened(0.4)
			"pierre", "pierre_claire", "nuit":
				c = c.darkened(0.35)
	return c


## Option « contraste élevé » (options.gd), lue sans créer de dépendance circulaire.
static var _options: GDScript = null


static func contraste_eleve() -> bool:
	if _options == null:
		_options = load("res://scripts/systeme/options.gd")
	return bool(_options.valeur("contraste_eleve", false))


static func police(role: String) -> Font:
	if _polices.has(role):
		return _polices[role]
	var chemin: String = Donnees.valeur("charte", "polices", {}).get(role, "")
	var f: Font = null
	if chemin != "" and ResourceLoader.exists(chemin):
		f = load(chemin)
	if f == null:
		f = ThemeDB.fallback_font
	if role == "texte" and f is FontFile:
		# Source Sans 3 est une police variable : une variante semi-grasse pour les boutons.
		pass
	_polices[role] = f
	return f


## Cadre de pierre à coins biseautés (approché par des coins arrondis courts) et filet coloré.
static func cadre(filet: Color, fond := Color(), epaisseur := 1, marge := 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fond if fond != Color() else Color(couleur("pierre"), 1.0 if contraste_eleve() else float(Donnees.valeur("charte", "opacite_panneau", 0.92)))
	s.border_color = filet
	s.set_border_width_all(epaisseur)
	s.set_corner_radius_all(3)
	s.corner_detail = 1  # coins coupés à 45°, comme un biseau
	s.set_content_margin_all(marge)
	return s


## Style d'une option choisie (mode, héros, emplacement…) : fond doré, filet or épais à gauche.
## Le curseur (anneau cristal) reste visible par-dessus.
static func marquer_choisi(b: Button) -> void:
	var or_ := couleur("or")
	var s := cadre(or_, Color(or_.darkened(0.72), 0.97), 2, 10)
	s.border_width_left = 6
	var survol := s.duplicate() as StyleBoxFlat
	survol.bg_color = Color(or_.darkened(0.6), 0.97)
	b.add_theme_stylebox_override("normal", s)
	b.add_theme_stylebox_override("hover", survol)
	b.add_theme_stylebox_override("pressed", survol)
	for c in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
		b.add_theme_color_override(c, couleur("or_pale"))


## Option non choisie, à côté d'une option choisie : texte plus discret.
static func marquer_autre(b: Button) -> void:
	b.add_theme_color_override("font_color", Color(couleur("ivoire"), 0.72))


## Étiquette simple (police, taille, couleur) : une seule fonction pour tous les écrans (audit I-1).
static func libelle(texte: String, taille: int, coul: Color, role := "texte") -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", police(role))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", coul)
	return l


## Styles de texte communs à plusieurs écrans (audit I-1) : variantes de Label du thème commun.
## Un écran les prend par `theme_type_variation` ; ses réglages uniques restent chez lui.
const VARIANTES := {
	"TitreEcran": {"police": "titre_sc", "taille": 28, "couleur": "or"},
	"TitreFenetre": {"police": "titre_sc", "taille": 26, "couleur": "or"},
	"TitreSection": {"police": "titre", "taille": 20, "couleur": "or_pale"},
	"Note": {"taille": 15, "couleur": "brume"},
	"Aide": {"taille": 14, "couleur": "brume"},
}


## Thème commun : boutons, libellés, curseurs, cases à cocher, et les variantes de texte.
static func theme() -> Theme:
	var t := Theme.new()
	t.default_font = police("texte")
	t.default_font_size = 20
	var ivoire := couleur("ivoire")
	var cristal := couleur("cristal")
	var brume := couleur("brume")
	for type in ["Button", "OptionButton", "CheckButton", "CheckBox"]:
		var normal := cadre(Color(couleur("or"), 0.35), Color(couleur("pierre_claire"), 0.9), 1, 10)
		var survol := cadre(cristal, Color(cristal.darkened(0.75), 0.95), 2, 10)
		var appui := cadre(cristal, Color(cristal.darkened(0.6), 0.95), 2, 10)
		var inactif := cadre(Color(brume, 0.2), Color(couleur("pierre"), 0.6), 1, 10)
		t.set_stylebox("normal", type, normal)
		t.set_stylebox("hover", type, survol)
		# Le curseur (clavier, manette) : un anneau clair autour du bouton, par-dessus son état,
		# pour qu'on le distingue toujours d'une option choisie.
		var anneau := cadre(cristal, Color(0, 0, 0, 0), 2, 10)
		anneau.draw_center = false
		anneau.set_expand_margin_all(3)
		t.set_stylebox("focus", type, anneau)
		t.set_stylebox("pressed", type, appui)
		t.set_stylebox("disabled", type, inactif)
		t.set_color("font_color", type, ivoire)
		t.set_color("font_hover_color", type, ivoire)
		t.set_color("font_focus_color", type, ivoire)
		t.set_color("font_pressed_color", type, cristal)
		t.set_color("font_disabled_color", type, Color(brume, 0.55))
	t.set_color("font_color", "Label", ivoire)
	t.set_color("default_color", "RichTextLabel", ivoire)
	t.set_font("normal_font", "RichTextLabel", police("texte"))
	t.set_font("bold_font", "RichTextLabel", police("texte"))
	t.set_stylebox("panel", "PanelContainer", cadre(couleur("or")))
	t.set_stylebox("panel", "PopupMenu", cadre(couleur("or"), Color(couleur("pierre"), 0.98), 1, 8))
	t.set_color("font_color", "PopupMenu", ivoire)
	t.set_color("font_hover_color", "PopupMenu", cristal)
	t.set_stylebox("hover", "PopupMenu", cadre(cristal, Color(cristal.darkened(0.75), 0.95), 1, 4))
	var rail := StyleBoxFlat.new()
	rail.bg_color = Color(0.04, 0.06, 0.08)
	rail.set_corner_radius_all(3)
	rail.content_margin_top = 4
	rail.content_margin_bottom = 4
	t.set_stylebox("slider", "HSlider", rail)
	var plein := rail.duplicate() as StyleBoxFlat
	plein.bg_color = Color(couleur("or"), 0.8)
	t.set_stylebox("grabber_area", "HSlider", plein)
	var plein_survol := plein.duplicate() as StyleBoxFlat
	plein_survol.bg_color = cristal
	t.set_stylebox("grabber_area_highlight", "HSlider", plein_survol)
	t.set_stylebox("panel", "ScrollContainer", StyleBoxEmpty.new())
	for nom in VARIANTES:
		var v: Dictionary = VARIANTES[nom]
		t.set_type_variation(nom, "Label")
		if v.has("police"):
			t.set_font("font", nom, police(v.police))
		t.set_font_size("font_size", nom, int(v.taille))
		t.set_color("font_color", nom, couleur(v.couleur))
	return t
