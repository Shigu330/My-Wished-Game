extends RefCounted
## Altérations de combat (buffs, débuffs, statuts), à la manière des meilleurs RPG :
## une icône par effet, un petit chiffre dessus (tours restants, ou ce qui reste d'un bouclier
## ou d'une charge), un nombre « ×2 » quand plusieurs effets touchent la même chose, et une
## infobulle avec tous les chiffres. Rien n'est caché derrière l'icône.
##
## Les fiches (nom, icône, nature, règle, cumul) sont dans donnees/alterations.json (moddable),
## les tracés des icônes dans donnees/icones.json (game-icons.net, CC BY 3.0).
##
## Fabriques : Alterations.groupes(effets, moral) ; Alterations.case(groupe, taille) ;
## Alterations.rangee(effets, taille, moral) ; Alterations.bb(effet, taille) ; Alterations.texture(cle, sens, element, taille).

const Charte := preload("res://scripts/systeme/charte.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Icones := preload("res://scripts/interface/icones.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")

## Stats « simples » : un bonus ou un malus chiffré, avec une flèche montante ou descendante.
const STATS := ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse", "precision", "esquive",
	"critique", "degats_crit", "parade", "volonte", "soins_recus"]

static var _cache := {}


## Clé de la fiche d'un effet dans alterations.json.
static func cle(e: Dictionary) -> String:
	if str(e.get("blessure", "")) != "":
		return "blessure"
	var s := str(e.get("stat", ""))
	if s == "brulure":
		if e.get("saignement", false):
			return "saignement"
		if str(e.get("id", "")) == "poison":
			return "poison"
	return s


static func fiche(c: String) -> Dictionary:
	var f: Dictionary = Donnees.entree("alterations", "alterations", c)
	if f.is_empty():
		return {"nom": Combattant.NOMS_STATS.get(c, c.capitalize()), "icone": "", "nature": "special", "chiffre": "tours", "effet": "", "cumul": ""}
	return f


## Élément lié à un effet (trace, marque, absorption, charge), ou "".
static func element_de(e: Dictionary) -> String:
	var el := str(e.get("element", ""))
	if el == "" and str(e.get("nom_element", "")) != "":
		for k in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
			if Elements.nom(k) == str(e.nom_element):
				return k
	return el


## Sens d'un effet : 1 bénéfique, −1 néfaste (même règle que le combat), 0 neutre.
static func sens(e: Dictionary) -> int:
	var c := cle(e)
	if c in ["ebranle", "panique"]:
		return -1
	if c in ["provoque", "fusion", "trace", "charge"]:
		return 0
	return -1 if Combattant.negatif(e) else 1


## Nature affichée : benefique, nefaste, statut ou special.
static func nature(e: Dictionary) -> String:
	var n := str(fiche(cle(e)).get("nature", "special"))
	if n == "stat":
		return "benefique" if sens(e) > 0 else "nefaste"
	return n


static func couleur_nature(n: String) -> Color:
	return Donnees.couleur(Donnees.valeur("alterations", "natures", {}).get(n, {}).get("couleur", ""), Charte.couleur("cristal"))


## Couleur du bord et du symbole : celle de l'élément, celle donnée par la fiche, ou celle de la nature.
static func couleur(e: Dictionary) -> Color:
	var f := fiche(cle(e))
	var c := str(f.get("couleur", ""))
	if c == "element":
		var el := element_de(e)
		if el != "" and el != "neutre":
			return Elements.couleur(el)
		return couleur_nature(nature(e))
	if c != "":
		if c.begins_with("#"):
			return Color(c)
		if c in ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]:
			return Elements.couleur(c)
		return Charte.couleur(c)
	return couleur_nature(nature(e))


## Tracé SVG (512 × 512) d'une icône de donnees/icones.json, couleur « C » à remplacer.
static func trace(nom: String) -> String:
	return str(Donnees.entree("icones", "icones", nom).get("svg", ""))


## Icône d'une altération : cadre arrondi teinté, symbole clair au centre, flèche dans le coin
## pour une stat (montante si bonus, descendante si malus).
static func texture(c: String, s: int, el: String, coul: Color, taille: int) -> Texture2D:
	var k := "%s|%d|%s|%s|%d" % [c, s, el, coul.to_html(), taille]
	if _cache.has(k):
		return _cache[k]
	var f := fiche(c)
	var nom_icone := str(f.get("icone", ""))
	var fond := coul.darkened(0.78)
	var clair := coul.lerp(Color.WHITE, 0.35)
	var corps := ""
	if nom_icone == "element" or nom_icone == "":
		# Le symbole de l'élément (tracé 24 × 24 de la charte).
		var t24 := str(Icones.SVG.get(el, Icones.SVG["neutre"]))
		corps = '<g transform="translate(76 76) scale(15)">%s</g>' % t24.replace('"C"', '"#%s"' % clair.to_html(false))
	else:
		corps = '<g transform="translate(52 52) scale(0.797)">%s</g>' % trace(nom_icone).replace('"C"', '"#%s"' % clair.to_html(false))
	var fleche := ""
	if str(f.get("nature", "")) == "stat" and s != 0:
		# Flèche franche dans le coin haut droit : verte qui monte (bonus), rouge qui descend (malus).
		var pts := "400,8 508,168 292,168" if s > 0 else "292,8 508,8 400,168"
		var c_f := Color("7ff0a0") if s > 0 else Color("ff6f61")
		fleche = '<polygon points="%s" fill="#%s" stroke="#0d1218" stroke-width="30" stroke-linejoin="round" paint-order="stroke"/>' % [pts, c_f.to_html(false)]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">' \
		+ '<rect x="14" y="14" width="484" height="484" rx="84" fill="#%s" stroke="#%s" stroke-width="24"/>' % [fond.to_html(false), coul.to_html(false)] \
		+ corps + fleche + '</svg>'
	var img := Image.new()
	var tex: Texture2D = null
	if img.load_svg_from_string(svg, taille / 512.0) == OK:
		tex = ImageTexture.create_from_image(img)
	_cache[k] = tex
	return tex


## Icône d'un effet actif.
static func texture_effet(e: Dictionary, taille: int) -> Texture2D:
	return texture(cle(e), sens(e), element_de(e), couleur(e), taille)


## Une icône simple de donnees/icones.json (repères de la carte, stats…), d'une seule couleur.
static func glyphe(nom: String, taille: int, coul: Color) -> Texture2D:
	var k := "g|%s|%d|%s" % [nom, taille, coul.to_html()]
	if _cache.has(k):
		return _cache[k]
	var t := trace(nom)
	var tex: Texture2D = null
	if t != "":
		var svg := '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 512 512" width="512" height="512">%s</svg>' % t.replace('"C"', '"#%s"' % coul.to_html(false))
		var img := Image.new()
		if img.load_svg_from_string(svg, taille / 512.0) == OK:
			tex = ImageTexture.create_from_image(img)
	_cache[k] = tex
	return tex


## Une texture en BBCode pour un RichTextLabel (même procédé que Icones.bb).
static func bb_texture(tex: Texture2D, nom: String, taille: int) -> String:
	if tex == null:
		return ""
	var chemin := "res://__alterations/%s_%d.tres" % [nom.md5_text().substr(0, 12), taille]
	if not ResourceLoader.has_cached(chemin):
		tex.take_over_path(chemin)
	return "[img=%dx%d]%s[/img] " % [taille, taille, chemin]


static func bb(e: Dictionary, taille: int) -> String:
	var coul := couleur(e)
	return bb_texture(texture_effet(e, taille * 2), "%s|%d|%s|%s" % [cle(e), sens(e), element_de(e), coul.to_html()], taille)


# --- Regroupement : une icône par altération ---

## Les effets regroupés par icône : [{cle, sens, element, effets: [...]}], dans l'ordre d'arrivée.
## « moral » (normal, ebranle, panique) ajoute l'état du Moral en tête.
static func groupes(effets: Array, moral := "normal") -> Array:
	var liste: Array = []
	var index := {}
	if moral in ["ebranle", "panique"]:
		liste.append({"cle": moral, "sens": -1, "element": "", "effets": [{"stat": moral, "valeur": -1.0, "tours": 99}]})
	for e in effets:
		var c := cle(e)
		var el := element_de(e)
		var k := "%s|%d|%s" % [c, sens(e), el]
		# Blessures et effets particuliers : chacun son icône.
		if c in ["blessure", "fusion", "charge"]:
			k += "|%d" % liste.size()
		if index.has(k):
			liste[index[k]].effets.append(e)
		else:
			index[k] = liste.size()
			liste.append({"cle": c, "sens": sens(e), "element": el, "effets": [e]})
	return liste


## Le petit chiffre d'un groupe : tours restants (le plus long), PV d'un bouclier, dégâts qui manquent
## pour briser une charge. "" si l'effet dure tout le combat ou jusqu'au prochain tour.
static func chiffre(g: Dictionary) -> String:
	var f := fiche(str(g.cle))
	var mode := str(f.get("chiffre", "tours"))
	var e0: Dictionary = g.effets[0]
	if mode == "aucun":
		return ""
	if mode == "reste":
		if str(g.cle) == "charge":
			if element_de(e0) == "":
				return ""
			return str(maxi(0, int(e0.get("seuil", 0)) - int(e0.get("cumul", 0))))
		var total := 0
		for e in g.effets:
			total += int(e.get("valeur", 0))
		return str(total)
	var t := 0
	for e in g.effets:
		if e.get("jusqu_au_tour", false) or int(e.get("tours", 0)) >= 99:
			continue
		t = maxi(t, int(e.get("tours", 0)))
	return str(t) if t > 0 else ""


## Infobulle complète d'un groupe : nom, nature, chaque effet chiffré, total, durée, règle et cumul.
static func infobulle(g: Dictionary) -> String:
	var f := fiche(str(g.cle))
	var e0: Dictionary = g.effets[0]
	var coul := couleur(e0)
	var gris := Charte.couleur("brume").to_html(false)
	var nat := nature(e0)
	var nom_nat := str(Donnees.valeur("alterations", "natures", {}).get(nat, {}).get("nom", nat))
	var titre := str(f.get("nom", g.cle))
	if str(g.cle) == "trace":
		titre = "Mouillé" if str(g.element) == "eau" else "Imprégné de %s" % Elements.nom(str(g.element))
	var t := "%s[b][color=#%s]%s[/color][/b]  [color=#%s]%s[/color]\n" % [bb(e0, 18), coul.to_html(false), titre, gris, nom_nat]
	for e in g.effets:
		var ligne := Combattant.texte_effet(e) if not str(g.cle) in ["ebranle", "panique"] else str(f.get("effet", ""))
		if str(e.get("blessure", "")) != "":
			ligne = "%s : %s" % [Donnees.entree("blessures", "blessures", str(e.blessure)).get("nom", e.blessure), ligne]
		var source := str(e.get("source", e.get("nom", "")))
		if source != "" and str(g.cle) != "fusion":
			ligne += "  [color=#%s]· %s[/color]" % [gris, source]
		t += "• %s\n" % ligne
	if g.effets.size() > 1 and str(g.cle) in STATS:
		var total := 0.0
		for e in g.effets:
			total += float(e.get("valeur", 0.0))
		var nom_s: String = Combattant.NOMS_STATS.get(str(g.cle), str(g.cle))
		var txt := ("%+d pts" % int(total)) if str(g.cle) in Combattant.STATS_PLATES else ("%+d %%" % int(round(total * 100.0)))
		t += "[b]Total : %s %s[/b] (%d effets qui s'additionnent)\n" % [nom_s, txt, g.effets.size()]
	var ch := chiffre(g)
	if ch != "" and str(f.get("chiffre", "tours")) == "tours":
		t += "[color=#%s]Reste %s action%s du porteur.[/color]\n" % [Charte.couleur("or_pale").to_html(false), ch, "" if ch == "1" else "s"]
	if str(f.get("effet", "")) != "" and not str(g.cle) in ["ebranle", "panique"]:
		t += "\n[color=#%s]%s[/color]\n" % [gris, f.effet]
	if str(f.get("cumul", "")) != "":
		t += "[color=#%s]Cumul : %s[/color]" % [gris, f.cumul]
	return t.strip_edges()


# --- Contrôles ---

## Une case d'altération : l'icône, le chiffre en bas à droite, « ×n » en haut à gauche, l'infobulle.
static func case(g: Dictionary, taille := 26) -> Control:
	var e0: Dictionary = g.effets[0]
	var ic: TextureRect = load("res://scripts/interface/infobulle.gd").icone(texture_effet(e0, taille * 2), infobulle(g), taille)
	ic.name = "Alteration_%s" % str(g.cle)
	var ch := chiffre(g)
	if ch != "":
		ic.add_child(_pastille(ch, taille, true))
	if g.effets.size() > 1:
		ic.add_child(_pastille("×%d" % g.effets.size(), taille, false))
	return ic


## Petite pastille sombre posée dans un coin de l'icône (en bas à droite : le chiffre ; en haut à gauche : « ×n »).
static func _pastille(texte: String, taille: int, bas: bool) -> Label:
	var l := Label.new()
	l.text = texte
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.add_theme_font_override("font", Charte.police("chiffres"))
	var fs := maxi(10, int(round(taille * (0.46 if bas else 0.38))))
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", Charte.couleur("ivoire") if bas else Charte.couleur("or_pale"))
	var st := StyleBoxFlat.new()
	st.bg_color = Color(Charte.couleur("nuit"), 0.9)
	st.set_corner_radius_all(3)
	st.content_margin_left = 2
	st.content_margin_right = 2
	st.content_margin_top = -1
	st.content_margin_bottom = -1
	l.add_theme_stylebox_override("normal", st)
	l.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT if bas else Control.PRESET_TOP_LEFT)
	l.grow_horizontal = Control.GROW_DIRECTION_BEGIN if bas else Control.GROW_DIRECTION_END
	l.grow_vertical = Control.GROW_DIRECTION_BEGIN if bas else Control.GROW_DIRECTION_END
	var dec := int(taille * 0.12)
	if bas:
		l.offset_left = dec
		l.offset_top = dec
		l.offset_right = dec
		l.offset_bottom = dec
	else:
		l.offset_left = -dec
		l.offset_top = -dec
		l.offset_right = -dec
		l.offset_bottom = -dec
	return l


## Une rangée d'altérations (HFlow : passe à la ligne s'il en faut).
static func rangee(effets: Array, taille := 26, moral := "normal", a_droite := false) -> HFlowContainer:
	var h := HFlowContainer.new()
	h.add_theme_constant_override("h_separation", 3)
	h.add_theme_constant_override("v_separation", 3)
	h.mouse_filter = Control.MOUSE_FILTER_PASS
	if a_droite:
		h.alignment = FlowContainer.ALIGNMENT_END
	for g in groupes(effets, moral):
		h.add_child(case(g, taille))
	return h


## Signature d'une liste d'effets, pour ne refaire les icônes que si quelque chose a changé.
static func signature(effets: Array, moral := "normal") -> String:
	var t := moral
	for g in groupes(effets, moral):
		t += "|%s%d%s:%s:%d" % [g.cle, g.sens, g.element, chiffre(g), g.effets.size()]
		for e in g.effets:
			t += ",%s" % str(e.get("valeur", ""))
	return t


# --- Lexique du Codex ---

## Un effet type pour montrer l'icône d'une fiche hors combat (bonus pour une stat).
static func exemple(c: String, malus := false) -> Dictionary:
	match c:
		"poison":
			return {"id": "poison", "stat": "brulure", "valeur": 0.05, "tours": 3}
		"saignement":
			return {"stat": "brulure", "valeur": 0.05, "tours": 3, "saignement": true}
		"blessure":
			return {"stat": "defense", "valeur": -0.2, "tours": 3, "blessure": "exemple"}
		"trace":
			return {"stat": "trace", "valeur": 1.0, "tours": 2, "element": "eau"}
	var neg := Combattant.negatif({"stat": c, "valeur": 1.0})
	return {"stat": c, "valeur": -0.2 if (malus or neg) else 0.2, "tours": 3}


## Les clés du lexique, dans l'ordre : stats, puis bénéfiques, néfastes, pertes de contrôle, particuliers.
static func cles_lexique() -> Array:
	var table := Donnees.table("alterations", "alterations")
	var ordre := {"stat": 0, "benefique": 1, "nefaste": 2, "statut": 3, "special": 4}
	var cles: Array = table.keys()
	var pos := {}
	for i in cles.size():
		pos[cles[i]] = i
	cles.sort_custom(func(a, b):
		var na: int = ordre.get(str(table[a].get("nature", "special")), 5)
		var nb: int = ordre.get(str(table[b].get("nature", "special")), 5)
		return na < nb if na != nb else pos[a] < pos[b])
	return cles


## Fiche du lexique : icône (bonus et malus pour une stat), nature, règle chiffrée, durée, cumul, lecture du chiffre.
static func fiche_lexique(c: String) -> String:
	var f := fiche(c)
	var gris := Charte.couleur("brume").to_html(false)
	var e := exemple(c)
	var t := bb(e, 32)
	if str(f.get("nature", "")) == "stat":
		t += bb(exemple(c, true), 32)
	var nat := nature(e) if str(f.get("nature", "")) != "stat" else "stat"
	var nom_nat: String = "Bonus ou malus de stat" if nat == "stat" else str(Donnees.valeur("alterations", "natures", {}).get(nat, {}).get("nom", nat))
	t += " [b][color=#%s]%s[/color][/b]\n[color=#%s]%s[/color]\n\n" % [couleur(e).to_html(false), f.get("nom", c), gris, nom_nat]
	t += "%s\n\n" % str(f.get("effet", ""))
	var mode := str(f.get("chiffre", "tours"))
	var lecture: String = {"tours": "Le chiffre : actions qu'il reste au porteur avant la fin de l'effet.",
		"reste": "Le chiffre : ce qui reste (PV du bouclier, dégâts qui manquent pour briser la charge).",
		"aucun": "Pas de chiffre : l'effet tient tant que sa condition dure."}.get(mode, "")
	t += "[color=#%s]%s[/color]\n" % [Charte.couleur("or_pale").to_html(false), lecture]
	if str(f.get("cumul", "")) != "":
		t += "[color=#%s]Cumul : %s[/color]\n" % [gris, f.cumul]
	var regles: Dictionary = Donnees.valeur("alterations", "regles", {})
	t += "\n[color=#%s]%s %s[/color]" % [gris, str(regles.get("duree", "")), str(regles.get("cumul", ""))]
	return t.strip_edges()
