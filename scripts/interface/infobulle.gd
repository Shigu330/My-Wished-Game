extends TextureRect
## Une icône avec une infobulle complète (texte BBCode, icônes comprises), pour les menus.
## Tous les chiffres sont dans l'infobulle : rien de caché derrière l'icône.
## Fabriques : Infobulle.icone(texture, bbcode, taille) ; textes : Infobulle.competence(id, id_heros).

const Charte := preload("res://scripts/systeme/charte.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Icones := preload("res://scripts/interface/icones.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const FicheCompetence := preload("res://scripts/systeme/fiche_competence.gd")
const Partie := preload("res://scripts/systeme/partie.gd")

## Texte BBCode affiché au survol.
var bb := ""


## Une icône carrée de « taille » pixels avec son infobulle. Grisée si « eteinte ».
static func icone(tex: Texture2D, texte_bb: String, taille := 26, eteinte := false) -> TextureRect:
	var t := TextureRect.new()
	t.set_script(load("res://scripts/interface/infobulle.gd"))
	t.texture = tex
	t.custom_minimum_size = Vector2(taille, taille)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.mouse_filter = Control.MOUSE_FILTER_PASS
	t.set("bb", texte_bb)
	t.tooltip_text = " " if texte_bb != "" else ""
	if eteinte:
		t.modulate = Color(0.45, 0.48, 0.52, 0.75)
	return t


## L'icône d'une compétence : peinte si elle existe, sinon le symbole de son élément.
static func texture_competence(id: String, taille := 26) -> Texture2D:
	var tex := Icones.competence(id)
	if tex:
		return tex
	var el := str(Donnees.entree("competences", "competences", id).get("element", "neutre"))
	return Icones.element(el, taille, Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire"))


static func _hex(c: Color) -> String:
	return c.to_html(false)


## Fiche complète d'une compétence : élément, nature, portée, cible, puissance, toutes les règles,
## et ses trois faces (Neutre, Bon, Chaos) avec celle que le héros utilise aujourd'hui.
static func competence(id: String, id_heros := "") -> String:
	var comp := Donnees.entree("competences", "competences", id)
	if comp.is_empty():
		return id
	var el := str(comp.get("element", "neutre"))
	var coul := Elements.couleur(el) if el != "neutre" else Charte.couleur("ivoire")
	var t := "%s[b][color=#%s]%s[/color][/b]\n" % [Icones.bb(el, 16, coul), _hex(coul), comp.get("nom", id)]
	var gris := _hex(Charte.couleur("brume"))
	t += "[color=#%s]%s · %s[/color]\n" % [gris, Elements.nom(el), FicheCompetence.genre(comp)]
	if comp.has("portee"):
		t += "[color=#%s]Portée : %s[/color]\n" % [gris, "corps à corps (rangée avant)" if str(comp.portee) == "melee" else "à distance"]
	for regle in FicheCompetence.regles(comp):
		t += "· %s\n" % regle
	if str(comp.get("desc", "")) != "":
		t += "[i][color=#%s]%s[/color][/i]\n" % [gris, comp.desc]
	if comp.get("creature", false) and el != "neutre":
		t += "[color=#%s]Apprise par une créature : +%d point %s pour l'évolution.[/color]\n" % [_hex(Charte.couleur("cristal")), int(comp.get("points", 1)), Elements.nom(el)]
	t += _faces(id, id_heros)
	return t.strip_edges()


## Les faces Bon / Chaos d'une compétence, avec l'alignement requis.
static func _faces(id: String, id_heros: String) -> String:
	var V = load("res://scripts/systeme/voies.gd")
	var base: String = V.base_de_face(id)
	var id_base := base if base != "" else id
	var faces: Dictionary = Donnees.entree("competences", "competences", id_base).get("faces", {})
	if faces.is_empty():
		return ""
	var seuil := int(Partie.SEUIL_ALIGNEMENT)
	var al := Partie.alignement(id_heros) if id_heros != "" else ""
	var lignes := {"neutre": [id_base, "Neutre (entre −%d et +%d)" % [seuil - 1, seuil - 1]],
		"bon": [str(faces.get("bon", "")), "Bon (+%d ou plus)" % seuil],
		"chaos": [str(faces.get("chaos", "")), "Chaos (−%d ou moins)" % seuil]}
	var t := "\n[b]Selon l'alignement[/b]\n"
	for k in ["neutre", "bon", "chaos"]:
		var cid: String = lignes[k][0]
		if cid == "":
			continue
		var c := Donnees.entree("competences", "competences", cid)
		var actif: bool = k == al
		var col := Charte.couleur("or_pale") if actif else Charte.couleur("brume")
		t += "[color=#%s]%s %s : %s%s[/color]\n" % [_hex(col), "▶" if actif else "·", lignes[k][1], c.get("nom", cid),
			"" if not c.has("puissance") else " (×%s)" % str(c.puissance).replace(".", ",")]
	return t


func _make_custom_tooltip(_for_text: String) -> Object:
	if bb == "":
		return null
	var p := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color("0f161d")
	s.border_color = Color(Charte.couleur("or"), 0.6)
	s.set_border_width_all(1)
	s.set_corner_radius_all(6)
	s.set_content_margin_all(10)
	p.add_theme_stylebox_override("panel", s)
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.fit_content = true
	r.scroll_active = false
	r.custom_minimum_size.x = 360
	r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	r.add_theme_font_size_override("normal_font_size", 14)
	r.add_theme_font_size_override("bold_font_size", 16)
	r.text = bb
	p.add_child(r)
	return p
