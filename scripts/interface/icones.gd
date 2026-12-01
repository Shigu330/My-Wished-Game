extends RefCounted
## Symboles des éléments (Charte du Reliquaire), dessinés depuis leur tracé SVG
## à la taille et à la couleur voulues, puis gardés en mémoire.

const Charte := preload("res://scripts/systeme/charte.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

const SVG := {
	"feu": '<path fill="C" d="M12.5 2c.6 3.4 3 5 4.6 7.3A7.2 7.2 0 0 1 12 21.5 7 7 0 0 1 5 14.6c0-2.6 1.2-4.4 2.6-5.9.2 1.7.9 3 2.2 3.6-.4-3.9.8-7.6 2.7-10.3z"/>',
	"eau": '<path fill="C" d="M12 2.2c-3.4 4.8-6.6 8.4-6.6 12.4a6.6 6.6 0 0 0 13.2 0c0-4-3.2-7.6-6.6-12.4z"/>',
	"vent": '<path fill="none" stroke="C" stroke-width="2.2" stroke-linecap="round" d="M3 8.5h10.5a3 3 0 1 0-3-3M3 12.5h15a3 3 0 1 1-3 3M3 16.5h7"/>',
	"foudre": '<path fill="C" d="M14 1.8 4.2 13.6h6.4l-1.4 8.6 10.6-12.6h-6.6z"/>',
	"flore": '<path fill="C" d="M4.5 19.5C4.5 9.6 10.4 4 20 4c0 9.7-5.6 15.5-15.5 15.5z"/><path fill="none" stroke="#0d1218" stroke-width="1.5" stroke-linecap="round" d="M5.5 18.5 14 10"/>',
	"terre": '<path fill="C" d="M1.8 20.5 9 6.5l4.3 7.2 2.3-3.6 6.6 10.4z"/>',
	"faune": '<g fill="C"><ellipse cx="12" cy="16" rx="5" ry="4.4"/><ellipse cx="5.2" cy="10.6" rx="2.1" ry="2.6"/><ellipse cx="9.3" cy="6.4" rx="2.1" ry="2.7"/><ellipse cx="14.7" cy="6.4" rx="2.1" ry="2.7"/><ellipse cx="18.8" cy="10.6" rx="2.1" ry="2.6"/></g>',
	"neutre": '<circle cx="12" cy="12" r="7.5" fill="none" stroke="C" stroke-width="2.4"/>',
}

static var _cache := {}


## Symbole d'un élément ; un élément inconnu (ajouté par un mod) prend le cercle neutre.
static func element(e: String, taille: int, couleur: Color) -> Texture2D:
	var cle := "%s|%d|%s" % [e, taille, couleur.to_html()]
	if _cache.has(cle):
		return _cache[cle]
	var trace: String = SVG.get(e, SVG["neutre"])
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">%s</svg>' % trace.replace('"C"', '"#%s"' % couleur.to_html(false))
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, taille / 24.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_cache[cle] = tex
	return tex


# --- Symboles d'interface (récapitulatif de fin de combat, etc.) ---
# Tracés simples en 24×24, dans la même veine que les éléments.
const SVG_UI := {
	"xp": '<path fill="C" d="M12 2.5l2.8 6 6.5.7-4.9 4.4 1.4 6.4L12 16.8 6.2 20l1.4-6.4L2.7 9.2l6.5-.7z"/>',
	"eclats": '<path fill="C" d="M12 1.8 18.5 8 12 22.2 5.5 8z"/><path fill="none" stroke="#0d1218" stroke-width="1.1" d="M5.5 8h13M12 1.8 9.4 8 12 22.2 14.6 8z"/>',
	"niveau": '<path fill="C" d="M12 3 20 12h-5v9H9v-9H4z"/>',
	"maitrise": '<path fill="C" d="M12 2 20 6v6c0 5-3.4 8.6-8 10-4.6-1.4-8-5-8-10V6z"/><path fill="none" stroke="#0d1218" stroke-width="1.6" d="M8.5 12l2.4 2.4 4.6-4.8"/>',
	"rang": '<path fill="C" d="M3 18h18l-1.5-10-4.5 4-3-7-3 7-4.5-4z"/><rect x="3" y="19.2" width="18" height="2.3" fill="C"/>',
	"butin": '<path fill="C" d="M8 6.5 6 3h12l-2 3.5c3.2 1.6 5 5 5 8.5 0 4-3.5 6.5-9 6.5S3 19 3 15c0-3.5 1.8-6.9 5-8.5z"/>',
	"evolution": '<path fill="C" d="M12 1.5l2 7.2 7.5 1.3-7.5 1.3L12 22.5l-2-11.2L2.5 10l7.5-1.3z"/>',
	"apprendre": '<path fill="C" d="M2.5 5.5c3.5-1 6.6-.6 9 1.3v14c-2.4-1.9-5.5-2.3-9-1.3zM21.5 5.5c-3.5-1-6.6-.6-9 1.3v14c2.4-1.9 5.5-2.3 9-1.3z"/>',
	"destin": '<circle cx="12" cy="12" r="9" fill="none" stroke="C" stroke-width="2.2"/><circle cx="12" cy="12" r="3.6" fill="C"/>',
	"mort": '<path fill="C" d="M12 2.5c-5 0-8.5 3.4-8.5 8 0 2.8 1.3 4.8 3 6v3.5h11V16.5c1.7-1.2 3-3.2 3-6 0-4.6-3.5-8-8.5-8z"/><circle cx="8.6" cy="11" r="2" fill="#0d1218"/><circle cx="15.4" cy="11" r="2" fill="#0d1218"/>',
}


static func symbole(nom: String, taille: int, couleur: Color) -> Texture2D:
	if not SVG_UI.has(nom):
		return element(nom, taille, couleur)
	var cle := "ui|%s|%d|%s" % [nom, taille, couleur.to_html()]
	if _cache.has(cle):
		return _cache[cle]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" width="24" height="24">%s</svg>' % str(SVG_UI[nom]).replace('"C"', '"#%s"' % couleur.to_html(false))
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, taille / 24.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_cache[cle] = tex
	return tex


## Le symbole en BBCode, pour un RichTextLabel : « [img]…[/img] ».
## La texture est rangée dans le cache des ressources sous un chemin virtuel, que [img] sait lire.
static func bb(nom: String, taille: int, couleur: Color) -> String:
	var tex := symbole(nom, taille * 2, couleur)
	if tex == null:
		return ""
	var chemin := "res://__icones/%s_%d_%s.tres" % [nom, taille, couleur.to_html(false)]
	if not ResourceLoader.has_cached(chemin):
		tex.take_over_path(chemin)
	return "[img=%dx%d]%s[/img] " % [taille, taille, chemin]


# --- Icônes d'objets (peintes, res://assets/ui/objets/<id>.webp) ---
# Un objet de mod peut donner la sienne : champ « icone » (chemin res:// ou mod://) dans objets.json.

const DOSSIER_OBJETS := "res://assets/ui/objets/"


## Chemin de l'icône peinte d'un objet, ou "" s'il n'en a pas.
static func chemin_objet(id: String) -> String:
	var cle := "objet_chemin|" + id
	if _cache.has(cle):
		return _cache[cle]
	var chemin := ""
	var propre := str(Donnees.entree("objets", "objets", id).get("icone", ""))
	if propre != "" and ResourceLoader.exists(propre):
		chemin = propre
	else:
		# Une pièce de butin (« base~rarete~n ») prend l'icône de sa pièce de base.
		var base := id.get_slice("~", 0)
		if ResourceLoader.exists(DOSSIER_OBJETS + base + ".webp"):
			chemin = DOSSIER_OBJETS + base + ".webp"
	_cache[cle] = chemin
	return chemin


## L'icône peinte d'un objet, ou null.
static func objet(id: String) -> Texture2D:
	var c := chemin_objet(id)
	return load(c) if c != "" else null


## L'icône d'un objet en BBCode (« [img]…[/img] »), ou "" s'il n'en a pas.
static func bb_objet(id: String, taille: int) -> String:
	var c := chemin_objet(id)
	return ("[img=%dx%d]%s[/img] " % [taille, taille, c]) if c != "" else ""


## Une case d'objet : l'icône dans un cadre de la couleur de sa qualité (donnees/qualites.json), sur un fond
## teinté de cette couleur (vide et discrète s'il n'y a pas d'icône), avec la quantité en petit chiffre dans le
## coin si « quantite » > 0. Avec « texte_bb », survoler la case ouvre cette infobulle encadrée.
static func case_objet(id: String, taille: int, quantite := 0, texte_bb := "") -> Control:
	var Qualite = load("res://scripts/systeme/qualite.gd")
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var qc: Color = Qualite.couleur(id)
	var fond: Color = Charte.couleur("pierre").lerp(qc, 0.16)
	var cadre := Charte.cadre(qc, fond, 2 if Qualite.rang(id) >= 2 else 1, 2)
	p.add_theme_stylebox_override("panel", cadre)
	p.set_meta("qualite", Qualite.de(id))
	var t := TextureRect.new()
	if texte_bb != "":
		t.set_script(load("res://scripts/interface/infobulle.gd"))
		t.set("bb", texte_bb)
		t.set("bordure", qc)
		t.tooltip_text = " "
	t.custom_minimum_size = Vector2(taille, taille)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_PASS if texte_bb != "" else Control.MOUSE_FILTER_IGNORE
	t.texture = objet(id)
	if t.texture == null:
		t.texture = symbole("butin", taille / 2, Color(Charte.couleur("brume"), 0.35))
		t.stretch_mode = TextureRect.STRETCH_KEEP_CENTERED
	p.add_child(t)
	if quantite > 0:
		var l := Label.new()
		l.text = "%d" % quantite
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var fs := maxi(11, int(taille * 0.34))
		l.add_theme_font_override("font", Charte.police("chiffres"))
		l.add_theme_font_size_override("font_size", fs)
		l.add_theme_color_override("font_color", Charte.couleur("ivoire"))
		l.add_theme_color_override("font_outline_color", Charte.couleur("nuit"))
		l.add_theme_constant_override("outline_size", maxi(3, int(fs * 0.4)))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
		l.set_anchors_preset(Control.PRESET_FULL_RECT)
		l.offset_right = 2
		l.offset_bottom = 3
		t.add_child(l)
	return p


# --- Icônes de compétences (peintes, res://assets/ui/competences/<id>.webp, ou champ « icone ») ---

static func competence(id: String) -> Texture2D:
	var cle := "comp_chemin|" + id
	if not _cache.has(cle):
		var chemin := ""
		var propre := str(Donnees.entree("competences", "competences", id).get("icone", ""))
		if propre != "" and ResourceLoader.exists(propre):
			chemin = propre
		elif ResourceLoader.exists("res://assets/ui/competences/%s.webp" % id):
			chemin = "res://assets/ui/competences/%s.webp" % id
		_cache[cle] = chemin
	return load(_cache[cle]) if _cache[cle] != "" else null
