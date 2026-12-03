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
## Couleur du cadre de l'infobulle (or par défaut ; la couleur de qualité pour un objet).
var bordure := Color(0, 0, 0, 0)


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
	return panneau(bb, bordure)


## Le cadre d'une infobulle : fond sombre, filet de couleur (or si « filet » est transparent), texte BBCode.
static func panneau(texte_bb: String, filet := Color(0, 0, 0, 0)) -> Control:
	if texte_bb == "":
		return null
	var p := PanelContainer.new()
	# Repère pour le garde d'Échap (garde_echap.gd) : cette fenêtre est une infobulle.
	p.set_meta("infobulle", true)
	var s := StyleBoxFlat.new()
	s.bg_color = Color("0f161d")
	s.border_color = Color(Charte.couleur("or"), 0.6) if filet.a == 0.0 else filet
	s.set_border_width_all(1 if filet.a == 0.0 else 2)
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
	# L'italique (description d'un objet) prenait la taille par défaut du thème, plus grande que le texte :
	# un cran plus petite que le texte normal, comme une note.
	r.add_theme_font_size_override("italics_font_size", 13)
	r.add_theme_font_size_override("bold_italics_font_size", 14)
	r.text = texte_bb
	p.add_child(r)
	return _sans_fond(p)


## Godot pose nos infobulles dans sa fenêtre d'infobulle (TooltipPanel), qui dessine son propre fond
## rectangulaire sombre : il dépassait autour de notre cadre arrondi (double cadre). On retire ce fond pour
## cette fenêtre seulement, dès qu'elle reçoit le panneau : seul notre cadre reste. Les infobulles simples
## (tooltip_text sans panneau) gardent le fond de Godot, sinon leur texte serait sans fond.
static func _sans_fond(p: Control) -> Control:
	p.tree_entered.connect(func():
		var w := p.get_parent()
		if w is Window:
			(w as Window).add_theme_stylebox_override("panel", StyleBoxEmpty.new())
			(w as Window).transparent_bg = true, CONNECT_ONE_SHOT)
	return p


## Donne une infobulle encadrée à un bouton (avant de l'ajouter à l'arbre) : le bouton prend le script
## bouton_infobulle.gd, qui garde son texte, son icône et ses signaux.
static func sur_bouton(b: Button, texte_bb: String, filet := Color(0, 0, 0, 0)) -> Button:
	if texte_bb == "":
		return b
	if b.get_script() == null:
		b.set_script(load("res://scripts/interface/bouton_infobulle.gd"))
	b.set("bb", texte_bb)
	b.set("bordure", filet)
	b.tooltip_text = " "
	return b


## Infobulle dont le texte est calculé à l'ouverture (« fournisseur » rend du BBCode, vide = pas d'infobulle).
## Ne remplace pas une infobulle fixe déjà posée par sur_bouton().
static func dynamique(b: Button, fournisseur: Callable, filet := Color(0, 0, 0, 0)) -> Button:
	if b.get_script() == null:
		b.set_script(load("res://scripts/interface/bouton_infobulle.gd"))
	elif str(b.get("bb")) != "":
		return b
	b.set("fournisseur", fournisseur)
	b.set("bordure", filet)
	b.tooltip_text = " "
	return b


## Infobulle riche (02/12, « à la manière des meilleurs RPG du style ») : une hiérarchie nette au lieu d'un
## paragraphe. « d » : titre, couleur (famille), icone (Texture2D, facultative), valeur (en grand, à droite),
## sous_titre (petit, sous le titre), lignes ([libellé, valeur, Color] alignées en deux colonnes ; un libellé
## vide fait une ligne de séparation), effet (BBCode : l'effet en jeu chiffré), note (BBCode : amélioration,
## sources…). Largeur fixe (380), marges régulières (12), rien de coupé (le texte passe à la ligne).
static func riche(d: Dictionary) -> Control:
	var coul: Color = d.get("couleur", Charte.couleur("or"))
	var p := PanelContainer.new()
	p.set_meta("infobulle", true)
	var s := StyleBoxFlat.new()
	s.bg_color = Color("0f161d")
	s.border_color = Color(coul, 0.7)
	s.set_border_width_all(1)
	s.border_width_top = 3
	s.set_corner_radius_all(6)
	s.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", s)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.custom_minimum_size.x = 380
	p.add_child(v)
	# Titre : icône, nom à la couleur de sa famille, valeur en grand à droite.
	var tete := HBoxContainer.new()
	tete.add_theme_constant_override("separation", 8)
	v.add_child(tete)
	var tex = d.get("icone", null)
	if tex is Texture2D:
		var ic := TextureRect.new()
		ic.texture = tex
		ic.custom_minimum_size = Vector2(26, 26)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tete.add_child(ic)
	var bloc := VBoxContainer.new()
	bloc.add_theme_constant_override("separation", 0)
	bloc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tete.add_child(bloc)
	bloc.add_child(_lbl(str(d.get("titre", "")), 17, coul.lightened(0.15), "titre"))
	if str(d.get("sous_titre", "")) != "":
		bloc.add_child(_lbl(str(d.sous_titre), 12, Charte.couleur("brume"), "chiffres"))
	if str(d.get("valeur", "")) != "":
		var val := _lbl(str(d.valeur), 26, Charte.couleur("ivoire"), "chiffres")
		val.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		tete.add_child(val)
	# Calcul ligne par ligne, en deux colonnes alignées.
	var lignes: Array = d.get("lignes", [])
	if not lignes.is_empty():
		v.add_child(_filet(coul))
		var g := GridContainer.new()
		g.columns = 2
		g.add_theme_constant_override("h_separation", 16)
		g.add_theme_constant_override("v_separation", 3)
		v.add_child(g)
		for l in lignes:
			var lib := str(l[0])
			var gauche := _lbl(lib, 13, Charte.couleur("brume") if lib != "Total" else Charte.couleur("ivoire"), "texte")
			gauche.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			gauche.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			gauche.custom_minimum_size.x = 250
			g.add_child(gauche)
			var droite := _lbl(str(l[1]), 13 if lib != "Total" else 15, l[2] if l.size() > 2 else Charte.couleur("ivoire"), "chiffres")
			droite.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			g.add_child(droite)
	for cle in ["effet", "note"]:
		var txt := str(d.get(cle, ""))
		if txt == "":
			continue
		v.add_child(_filet(coul))
		var r := RichTextLabel.new()
		r.bbcode_enabled = true
		r.fit_content = true
		r.scroll_active = false
		r.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		r.custom_minimum_size.x = 380
		r.add_theme_font_size_override("normal_font_size", 13 if cle == "effet" else 12)
		r.add_theme_font_size_override("bold_font_size", 13)
		r.add_theme_color_override("default_color", Charte.couleur("ivoire") if cle == "effet" else Charte.couleur("brume"))
		r.text = txt
		v.add_child(r)
	return _sans_fond(p)


static func _lbl(texte: String, taille: int, couleur: Color, police: String) -> Label:
	var l := Label.new()
	l.text = texte
	l.add_theme_font_override("font", Charte.police(police))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


static func _filet(coul: Color) -> Control:
	var f := ColorRect.new()
	f.color = Color(coul, 0.25)
	f.custom_minimum_size.y = 1
	return f


# --- Objets ---

const NOMS_STATS := {"pv_max": "PV", "attaque": "Attaque", "defense": "Défense", "magie": "Magie", "resistance": "Résistance",
	"vitesse": "Vitesse", "precision": "Précision", "esquive": "Esquive", "critique": "Critique", "degats_crit": "Dégâts critiques",
	"parade": "Garde", "volonte": "Volonté"}


## Comparaison d'objet en colonnes (02/12, comme les meilleurs RPG du style) : stat · actuel → avec la pièce,
## le nouveau total en vert s'il monte, en rouge s'il baisse, l'écart entre parenthèses.
static func _comparaison(id_heros: String, deltas: Dictionary, V) -> String:
	if deltas.is_empty():
		return "Si tu la portes : [color=#%s]aucun changement[/color]\n" % _hex(Charte.couleur("brume"))
	var f: Dictionary = V.fiche(id_heros)
	var gris := _hex(Charte.couleur("brume"))
	var t := "Si tu la portes :\n[table=4]"
	for st in deltas:
		var pc := " %" if st in ["precision", "esquive", "critique", "degats_crit"] else ""
		var avant := int(round(float(f.get(st, 0))))
		var d := int(round(float(deltas[st])))
		var col := "9ee6b0" if d > 0 else "f29a8f"
		t += "[cell][color=#%s]%s[/color]   [/cell][cell][right]%d%s[/right][/cell][cell][color=#%s]  →  [/color][/cell][cell][color=#%s][b]%d%s[/b]  (%+d)[/color][/cell]" % [
			gris, str(V.NOMS_STATS_COURTS.get(st, st)), avant, pc, gris, col, avant + d, pc, d]
	return t + "[/table]\n"


## Fiche complète d'un objet en BBCode : nom de la couleur de sa qualité, qualité et ilvl (avec le calcul),
## type, une stat par ligne (base, forge et affixe de la même stat regroupés), propriété, panoplie,
## comparaison avec la pièce portée par le héros « id_heros » (dans l'emplacement « em » s'il est donné), description.
static func objet(id: String, id_heros := "", em := "") -> String:
	var Qualite = load("res://scripts/systeme/qualite.gd")
	var V = load("res://scripts/systeme/voies.gd")
	var A = load("res://scripts/systeme/artisanat.gd")
	var o: Dictionary = Donnees.entree("objets", "objets", id)
	if o.is_empty():
		return id
	var q: String = Qualite.hexa(id)
	var gris := _hex(Charte.couleur("brume"))
	var vert := "9ee6b0"
	var rouge := "f29a8f"
	var eq: Dictionary = o.get("equipement", {})
	var nom: String = V.nom_piece(id) if not eq.is_empty() else str(o.get("nom", id))
	var t := Icones.bb_objet(id, 56) + "[b][color=#%s]%s[/color][/b]\n" % [q, nom]
	if eq.is_empty():
		var genre := "Objet de quête" if o.get("quete", false) else ("Utilisable en combat (prend le tour)" if o.get("combat", false) else "Objet")
		t += "[color=#%s]%s[/color] · [color=#%s]%s[/color]\n" % [q, Qualite.nom(id), gris, genre]
	else:
		t += "[color=#%s]%s[/color] · [b]ilvl %d[/b] [color=#%s](%s)[/color]\n" % [q, Qualite.nom(id), Qualite.ilvl(id), gris, Qualite.detail_ilvl(id)]
		var genre2 := str(V.NOMS_FAMILLES.get(str(eq.get("famille", eq.get("poids", ""))), ""))
		var place := str(V.NOMS_EMPLACEMENTS.get(str(eq.get("emplacement", "")), str(eq.get("emplacement", "")).capitalize()))
		if str(eq.get("emplacement", "")) == "accessoire":
			place = "Accessoire"
		var morceaux: PackedStringArray = []
		for x in [place, genre2, "2 mains" if int(eq.get("mains", 1)) == 2 else "", str(eq.get("element", "")).capitalize()]:
			if x != "" and not x in morceaux:
				morceaux.append(x)
		t += "[color=#%s]%s[/color]\n" % [gris, " · ".join(morceaux)]
		t += _lignes_stats(id, eq, A, V)
		var nf: int = A.niveau_forge(id)
		if nf > 0:
			t += "[color=#%s]Forgée +%d : stats de base ×%s[/color]\n" % [gris, nf, str(snappedf(A.mult_forge(id), 0.01)).replace(".", ",")]
	if str(o.get("propriete", "")) != "":
		t += "[color=#%s]Propriété : %s[/color]\n" % [_hex(Charte.couleur("cristal")), o.propriete]
	if o.get("maudit", false):
		t += "[color=#d9505e]Maudit : un bonus très fort et un défaut.[/color]\n"
	var pano := str(o.get("panoplie", ""))
	if pano != "":
		var n := 0
		if id_heros != "":
			for e2 in V.EMPLACEMENTS:
				if str(V.objet(str(V.etat(id_heros).equipement.get(e2, ""))).get("panoplie", "")) == pano:
					n += 1
		t += "\n" + V.texte_panoplie(pano, n) + "\n"
	if not eq.is_empty() and id_heros != "" and id_heros in Partie.equipe_active():
		var ems: Array = V.emplacements_de(id)
		if not ems.is_empty():
			var e3: String = em if em in ems else str(V.comparer(id_heros, id).get("emplacement", ems[0]))
			var porte := str(V.etat(id_heros).equipement.get(e3, ""))
			t += "\n[b]%s[/b]" % Partie.nom_heros(id_heros)
			if porte == id:
				t += " [color=#%s]la porte.[/color]\n" % gris
			else:
				var ancien: String = ("[color=#%s]%s[/color]" % [Qualite.hexa(porte), V.nom_piece(porte)]) if porte != "" else "rien"
				t += " [color=#%s]porte %s[/color]\n" % [gris, ancien]
				t += _comparaison(id_heros, V.comparer_sur(id_heros, id, e3), V)
			if not V.manie(id_heros, id):
				t += "[color=#%s]Hors de sa Voie principale : −15 %% des stats de base.[/color]\n" % rouge
	if str(o.get("desc", "")) != "":
		t += "\n[i][color=#%s]%s[/color][/i]" % [gris, o.desc]
	return t.strip_edges()


## Une ligne par stat : la base (forgée), les mods et les affixes de la même stat sur la même ligne.
static func _lignes_stats(id: String, eq: Dictionary, A, V) -> String:
	var plates := {}
	var pct := {}
	var detail := {}
	var mult: float = A.mult_forge(id)
	for s in eq.get("stats", {}):
		plates[s] = float(plates.get(s, 0.0)) + float(eq.stats[s]) * mult
		(detail.get_or_add(s, []) as Array).append("base")
	var affixes: Dictionary = A.affixes(id)
	var speciales := {}
	for src_nom in ["mods", "affixes"]:
		var src: Dictionary = eq.get("mods", {}) if src_nom == "mods" else affixes
		for k in src:
			var cle := str(k)
			if V.AFFIXES_SPECIAUX.has(cle) or V.element_affixe(cle) != "":
				speciales[cle] = float(src[k])
				continue
			var st := cle.trim_suffix("_pct")
			if cle.ends_with("_pct"):
				pct[st] = float(pct.get(st, 0.0)) + float(src[k])
			else:
				plates[st] = float(plates.get(st, 0.0)) + float(src[k])
			if src_nom == "affixes":
				(detail.get_or_add(st, []) as Array).append("affixe")
	var t := ""
	for st in V.STATS:
		if not plates.has(st) and not pct.has(st):
			continue
		var morceaux: PackedStringArray = []
		if plates.has(st):
			morceaux.append(V._fmt(st, float(plates[st]), true))
		if pct.has(st):
			morceaux.append("%+d %% de la stat" % int(round(float(pct[st]) * 100.0)))
		var neg := float(plates.get(st, 0.0)) < 0.0 or float(pct.get(st, 0.0)) < 0.0
		var origine := ""
		var d: Array = detail.get(st, [])
		if d.has("base") and d.has("affixe"):
			origine = " [color=#%s](base + affixe)[/color]" % _hex(Charte.couleur("brume"))
		t += "[color=#%s]%s %s[/color]%s\n" % ["f29a8f" if neg else "ece6d6", NOMS_STATS.get(st, st), " et ".join(morceaux), origine]
	for cle in speciales:
		var nom_a := str(A.regles("affixes").get(cle, {}).get("nom", cle.trim_suffix("_pct").capitalize()))
		var v := float(speciales[cle])
		t += "[color=#ece6d6]%s %s[/color]\n" % [nom_a, ("%+d %%" % int(round(v * 100.0))) if cle.ends_with("_pct") else ("%+d" % int(round(v)))]
	return t
