extends CanvasLayer
## Forge (Voies et arsenal, Artisanat) : forger +1 à +10, remodeler un affixe, graver un élément,
## démonter. Tout est affiché avant de payer, rien n'échoue. Le jeu est en pause.
## Usage : await Forge.ouvrir(self, "Orin, forgeron cavé", 7)

signal ferme

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const Artisanat := preload("res://scripts/systeme/artisanat.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Qualite := preload("res://scripts/systeme/qualite.gd")
const Infobulle := preload("res://scripts/interface/infobulle.gd")

const ONGLETS := ["Forger", "Remodeler", "Graver", "Démonter", "Recettes"]
const RARETES_ORDRE := {"commun": 0, "soigne": 1, "rare": 2, "epique": 3, "relique": 4}

var nom_forgeron := "Forge"
## Niveau de forge le plus haut que ce forgeron sait faire (la rareté limite aussi).
var limite := 10
var _onglet := 0
var _liste: VBoxContainer
var _detail: RichTextLabel
var _bourse: Label
var _boutons_onglets: Array = []
var _sel := ""
## « liste » : les pièces ; « affixes » : choisir l'affixe à remodeler ; « tirages » : garder un tirage ;
## « noyaux » : choisir l'élément à graver.
var _mode := "liste"
var _tirages: Array = []
var _confirmer := ""
var _rng := RandomNumberGenerator.new()


static func ouvrir(parent: Node, nom: String, limite_forge := 10) -> void:
	var f = load("res://scripts/systeme/forge.gd").new()
	f.nom_forgeron = nom
	f.limite = limite_forge
	parent.add_child(f)
	await f.ferme


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Échap ferme l'écran même quand une infobulle ouverte prend la touche (P-132).
	load("res://scripts/interface/garde_echap.gd").ajouter(self)
	get_tree().paused = true
	_rng.randomize()
	Elements.charger()
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	add_child(racine)
	var voile := ColorRect.new()
	voile.color = Color(Charte.couleur("nuit"), 0.6)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.add_child(voile)
	var p := PanelContainer.new()
	p.anchor_left = 0.1
	p.anchor_right = 0.9
	# Haut et bas plus larges : à 1280 × 720, tout l'aperçu de forge (coût compris) tient sans défiler (P-133).
	p.anchor_top = 0.04
	p.anchor_bottom = 0.96
	p.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 18))
	racine.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	p.add_child(col)
	var haut := HBoxContainer.new()
	col.add_child(haut)
	var titre := Label.new()
	titre.text = "Forge · %s" % nom_forgeron
	titre.add_theme_font_override("font", Charte.police("titre_sc"))
	titre.add_theme_font_size_override("font_size", 28)
	titre.add_theme_color_override("font_color", Charte.couleur("or"))
	titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(titre)
	_bourse = Label.new()
	_bourse.add_theme_font_override("font", Charte.police("chiffres"))
	_bourse.add_theme_font_size_override("font_size", 20)
	_bourse.add_theme_color_override("font_color", Charte.couleur("cristal"))
	haut.add_child(_bourse)
	var onglets := HBoxContainer.new()
	onglets.add_theme_constant_override("separation", 10)
	col.add_child(onglets)
	for i in ONGLETS.size():
		var b := Button.new()
		b.text = ONGLETS[i]
		var ii: int = i
		b.pressed.connect(func(): _changer(ii))
		onglets.add_child(b)
		_boutons_onglets.append(b)
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", 18)
	corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(corps)
	var defile := ScrollContainer.new()
	defile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corps.add_child(defile)
	_liste = VBoxContainer.new()
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liste.add_theme_constant_override("separation", 6)
	defile.add_child(_liste)
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.size_flags_stretch_ratio = 1.1
	_detail.add_theme_font_size_override("normal_font_size", 18)
	_detail.add_theme_font_size_override("bold_font_size", 20)
	corps.add_child(_detail)
	var aide := Label.new()
	aide.text = "Entrée : valider · Tab : onglet suivant · Échap : retour / partir"
	aide.add_theme_font_size_override("font_size", 14)
	aide.add_theme_color_override("font_color", Charte.couleur("brume"))
	col.add_child(aide)
	_changer(0)


func _changer(i: int) -> void:
	_onglet = i
	_mode = "liste"
	_confirmer = ""
	for k in _boutons_onglets.size():
		var b: Button = _boutons_onglets[k]
		b.remove_theme_stylebox_override("normal")
		if k == i:
			Charte.marquer_choisi(b)
		else:
			Charte.marquer_autre(b)
	_remplir()


# --- Les pièces ---

## Pièces concernées : [{id, porteur}] (porteur = nom du héros qui la porte, ou "" si elle est dans le sac).
func _pieces() -> Array:
	var l: Array = []
	for h in Partie.equipe:
		var e: Dictionary = Voies.etat(str(h)).get("equipement", {})
		for em in Voies.EMPLACEMENTS:
			var o := str(e.get(em, ""))
			if o == "" or Artisanat.equipement(o).is_empty():
				continue
			l.append({"id": o, "porteur": _nom_heros(str(h))})
	for id in Partie.inventaire:
		var o := str(id)
		if int(Partie.inventaire[id]) > 0 and not Artisanat.equipement(o).is_empty():
			l.append({"id": o, "porteur": ""})
	match _onglet:
		1:
			l = l.filter(func(p): return not Artisanat.affixes(p.id).is_empty())
		2:
			l = l.filter(func(p): return str(Artisanat.equipement(p.id).get("emplacement", "")) == "arme")
		3:
			l = l.filter(func(p): return p.porteur == "" and not Artisanat.objet(p.id).get("unique", false))
	return l


func _nom_heros(h: String) -> String:
	return Partie.nom_heros(str(h))


func _nom_piece(id: String) -> String:
	var n := Artisanat.niveau_forge(id)
	var g := Artisanat.gravure(id)
	return str(Artisanat.objet(id).get("nom", id)) + (" +%d" % n if n > 0 else "") + (" · %s" % Elements.nom(g) if g != "" else "")


func _vider() -> void:
	_bourse.text = "%d Éclats · Poussière %d · Cristal pur %d" % [Partie.argent, int(Partie.inventaire.get("poussiere_cristal", 0)), int(Partie.inventaire.get("cristal_pur", 0))]
	for x in _liste.get_children():
		_liste.remove_child(x)
		x.queue_free()


## Une ligne de la liste. Avec « id_objet », le nom prend la couleur de sa qualité et le survol ouvre son infobulle.
func _ligne(texte: String, focus: Callable, action: Callable, grise := false, id_objet := "") -> Button:
	var b := Button.new()
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.text = texte
	if id_objet != "":
		var equipe: Array = Partie.equipe_active()
		Infobulle.sur_bouton(b, Infobulle.objet(id_objet, str(equipe[0]) if not equipe.is_empty() else ""), Qualite.couleur(id_objet))
		var qc := Qualite.couleur(id_objet)
		b.add_theme_color_override("font_color", qc)
		for etat in ["font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(etat, qc.lightened(0.15))
	else:
		# Les autres lignes (affixes, coûts, choix) : l'infobulle reprend le détail affiché à droite.
		Infobulle.dynamique(b, func(): return _detail.text)
	if grise:
		b.add_theme_color_override("font_color", Color(Charte.couleur("brume"), 0.75))
	b.focus_entered.connect(focus)
	b.mouse_entered.connect(func(): b.grab_focus())
	b.pressed.connect(action)
	_liste.add_child(b)
	return b


func _remplir() -> void:
	_vider()
	match _mode:
		"affixes":
			_remplir_affixes()
			return
		"tirages":
			_remplir_tirages()
			return
		"noyaux":
			_remplir_noyaux()
			return
	if _onglet == 4:
		_remplir_recettes()
		return
	var pieces := _pieces()
	if pieces.is_empty():
		var vide := Label.new()
		vide.text = ["Aucune pièce d'équipement.", "Aucune pièce avec un affixe à remodeler (les pièces communes n'en ont pas).",
			"Aucune arme à graver.", "Rien à démonter dans le sac (une pièce portée se retire d'abord)."][_onglet]
		vide.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vide.add_theme_color_override("font_color", Charte.couleur("brume"))
		_liste.add_child(vide)
		_detail.text = _aide_onglet()
		return
	var premier: Button = null
	var garde: Button = null
	for p in pieces:
		var id: String = p.id
		var droite := ("porté par %s" % p.porteur) if p.porteur != "" else "dans le sac ×%d" % int(Partie.inventaire.get(id, 0))
		var b := _ligne("%s   ·   ilvl %d   ·   %s" % [_nom_piece(id), Qualite.ilvl(id), droite], func():
			_sel = id
			_confirmer = ""
			_montrer(id), func(): _valider(id), false, id)
		if premier == null:
			premier = b
		if id == _sel:
			garde = b
	(garde if garde else premier).grab_focus.call_deferred()


func _aide_onglet() -> String:
	return [
		"[b]Forger[/b]\nChaque niveau ajoute 4 % aux stats de base de la pièce. Le maximum dépend de la rareté : Commun +3, Soigné +5, Rare +7, Épique et Relique +10. Coût du niveau k : 10 % du prix de base × k en Éclats, k Poussières de cristal, et un Cristal pur dès +6.",
		"[b]Remodeler[/b]\nOn choisit un affixe d'une pièce ; ce sera toujours le même pour elle. Le jeu tire 3 nouvelles valeurs ou affixes : on en garde un, ou l'ancien. Coût : 20 % du prix de base, puis ×1,5 à chaque fois.",
		"[b]Graver[/b]\nUn Noyau d'élément (8 % sur les ennemis de cet élément) grave une arme : ses attaques physiques neutres prennent cet élément, avec les multiplicateurs de la Boussole. Une arme porte un seul élément ; regraver coûte un nouveau noyau.",
		"[b]Démonter[/b]\nUne pièce du sac disparaît et rend de la Poussière de cristal : 1 (Commun), 3 (Soigné), 9 (Rare), 27 (Épique, Relique). Le travail de forge est perdu.",
		"[b]Recettes[/b]\nBaume et Sceau simple se font sans rien apprendre. Les autres recettes viennent de parchemins trouvés dans la tour. Un Alchimiste dans l'équipe (Voie principale) double le résultat.",
	][_onglet]


# --- Détail ---

func _stats_texte(id: String, mult: float) -> String:
	var eq := Artisanat.equipement(id)
	var parts: PackedStringArray = []
	for s in eq.get("stats", {}):
		parts.append("%s %d" % [Voies.NOMS_STATS_COURTS.get(s, s), int(round(float(eq.stats[s]) * mult))])
	return ", ".join(parts)


func _affixe_texte(cle: String, v: float) -> String:
	var st := cle.trim_suffix("_pct")
	var nom: String = Voies.NOMS_STATS_COURTS.get(st, str(Artisanat.regles("affixes").get(cle, {}).get("nom", st)))
	if cle.ends_with("_pct"):
		return "%s %+d %%" % [nom, int(round(v * 100.0))]
	return "%s %+d" % [nom, int(round(v))]


## Les ingrédients d'un coût, un par ligne : ✓ en vert si on en a assez, ✗ en rouge sinon, avec ce qu'on possède.
func _lignes_cout(cout: Dictionary) -> String:
	var t := ""
	var vert := "9ee6b0"
	var rouge := "f29a8f"
	if int(cout.get("eclats", 0)) > 0:
		var ok := Partie.argent >= int(cout.eclats)
		t += "[color=#%s]%s %d Éclats[/color] [color=#%s](tu en as %d)[/color]\n" % [vert if ok else rouge, "✓" if ok else "✗", int(cout.eclats),
			Charte.couleur("brume").to_html(false), Partie.argent]
	for m in cout.get("materiaux", {}):
		var a := int(Partie.inventaire.get(m, 0))
		var ok2 := a >= int(cout.materiaux[m])
		t += "[color=#%s]%s %d × %s[/color] [color=#%s](tu en as %d)[/color]\n" % [vert if ok2 else rouge, "✓" if ok2 else "✗", int(cout.materiaux[m]),
			Artisanat.objet(str(m)).get("nom", m), Charte.couleur("brume").to_html(false), a]
	return t


## Avant / après un niveau de forge : ilvl, puis chaque stat de base sur sa ligne, avec l'écart en vert ;
## et, si un héros la porte, ce que sa fiche y gagne.
func _avant_apres(id: String, niveau: int) -> String:
	var eq := Artisanat.equipement(id)
	var m0 := Artisanat.mult_forge(id)
	var m1 := Artisanat.mult_pour(id, niveau)
	var gris := Charte.couleur("brume").to_html(false)
	var t := "[color=#%s]ilvl[/color] %d → [b]%d[/b]\n" % [gris, Qualite.ilvl(id), Qualite.ilvl(id) - Artisanat.niveau_forge(id) + niveau]
	for st in eq.get("stats", {}):
		# Au dixième près : +4 % sur une petite stat se voit quand même (7 → 7,3).
		var a := snappedf(float(eq.stats[st]) * m0, 0.1)
		var b := snappedf(float(eq.stats[st]) * m1, 0.1)
		t += "[color=#%s]%s[/color] %s → [b]%s[/b] %s\n" % [gris, Voies.NOMS_STATS_COURTS.get(st, st), _dixieme(a), _dixieme(b),
			("[color=#9ee6b0](+%s)[/color]" % _dixieme(b - a)) if b > a else ""]
	var porteur := _porteur(id)
	if porteur != "":
		var etat: Dictionary = Artisanat._etat_rw(id)
		var garde := int(etat.get("forge", 0))
		var f0 := Voies.fiche(porteur)
		etat.forge = niveau
		var f1 := Voies.fiche(porteur)
		etat.forge = garde
		if garde == 0:
			etat.erase("forge")
		var deltas := {}
		for s2 in Voies.STATS:
			var dl := float(f1.get(s2, 0.0)) - float(f0.get(s2, 0.0))
			if absf(dl) >= 0.5:
				deltas[s2] = dl
		t += "%s, qui la porte : %s\n" % [Partie.nom_heros(porteur), Voies.texte_deltas(deltas) if not deltas.is_empty() else "moins d'un point sur sa fiche"]
	return t


## « 7 », « 7,3 » : un dixième seulement s'il y en a un.
func _dixieme(v: float) -> String:
	v = snappedf(v, 0.1)
	return ("%d" % int(v)) if is_equal_approx(v, roundf(v)) else ("%.1f" % v).replace(".", ",")


## Le héros qui porte cette pièce, ou "".
func _porteur(id: String) -> String:
	for h in Partie.equipe:
		if Voies.etat(str(h)).get("equipement", {}).values().has(id):
			return str(h)
	return ""


func _cout_texte(cout: Dictionary) -> String:
	var parts: PackedStringArray = []
	if int(cout.get("eclats", 0)) > 0:
		parts.append("%d Éclats (tu en as %d)" % [int(cout.eclats), Partie.argent])
	for m in cout.get("materiaux", {}):
		parts.append("%d × %s (tu en as %d)" % [int(cout.materiaux[m]), Artisanat.objet(str(m)).get("nom", m), int(Partie.inventaire.get(m, 0))])
	return ", ".join(parts)


func _montrer(id: String) -> void:
	var o := Artisanat.objet(id)
	var eq := Artisanat.equipement(id)
	var rar := str(eq.get("rarete", "commun"))
	var t := "[b][color=#%s]%s[/color][/b]\n[color=#%s]%s[/color][color=#%s] · %s · ilvl %d (%s) · forge +%d / +%d[/color]\n" % [Qualite.hexa(id), _nom_piece(id),
		Qualite.hexa(id), Qualite.nom(id), Charte.couleur("brume").to_html(false), str(Voies.RARETES.get(rar, rar)).get_slice(" · ", 1),
		Qualite.ilvl(id), Qualite.detail_ilvl(id), Artisanat.niveau_forge(id), Artisanat.forge_max(id)]
	t += "Stats de base : %s\n" % _stats_texte(id, Artisanat.mult_forge(id))
	var af := Artisanat.affixes(id)
	if not af.is_empty():
		var parts: PackedStringArray = []
		for k in af:
			parts.append("%s (qualité %d %%)" % [_affixe_texte(str(k), float(af[k])), Artisanat.qualite(str(k), float(af[k]), int(eq.get("niveau", 1)))])
		t += "Affixes : %s\n" % ", ".join(parts)
	var pano := str(o.get("panoplie", ""))
	if pano != "":
		var pf := Donnees.entree("artisanat", "panoplies", pano)
		t += "Panoplie : %s\n" % pf.get("nom", pano)
	t += "\n"
	match _onglet:
		0:
			var c := Artisanat.cout_forge(id)
			if c.is_empty():
				t += "[color=#%s]Cette pièce est au maximum de sa rareté.[/color]" % Charte.couleur("or").to_html(false)
			elif not _peut_forger(c):
				if c.get("au_dela", false):
					t += "[color=#f29a8f]Au-delà du rang, seul un maître forgeron (forge +%d) sait encore travailler cette pièce.[/color]" % int(Artisanat.au_dela().get("forgeron_min", 10))
				else:
					t += "[color=#f29a8f]%s ne sait pas forger au-delà de +%d. Un forgeron plus haut dans la tour ira plus loin.[/color]" % [nom_forgeron, limite]
			else:
				if c.get("au_dela", false):
					t += "[color=#%s]Au-delà du rang (+%d sur %d) : gain réduit, coût qui grimpe à chaque niveau.[/color]\n" % [Charte.couleur("cristal").to_html(false),
						int(c.niveau) - Artisanat.forge_max_rang(id), int(Artisanat.au_dela().get("niveaux", 5))]
				t += "[b]Forger +%d[/b]\n%s\n[b]Coût[/b]\n%s" % [int(c.niveau), _avant_apres(id, int(c.niveau)), _lignes_cout(c)]
				var m := Artisanat.manque(c)
				t += "\n" + ("[color=#f29a8f]Il manque : %s.[/color]" % ", ".join(m) if not m.is_empty() else "[color=#9ee6b0]Entrée : forger.[/color]")
		1:
			var fixe := Artisanat.affixe_remodelable(id)
			var c := Artisanat.cout_remodelage(id)
			t += "Affixe remodelable : %s\n[b]Coût[/b]\n%s" % [(_affixe_texte(fixe, float(af.get(fixe, 0.0))) if fixe != "" else "à choisir (ce sera ensuite toujours le même)"), _lignes_cout(c)]
			var m := Artisanat.manque(c)
			t += "[color=#f29a8f]Il manque : %s.[/color]" % ", ".join(m) if not m.is_empty() else "[color=#9ee6b0]Entrée : %s.[/color]" % ("tirer 3 propositions" if fixe != "" else "choisir l'affixe")
		2:
			var g := Artisanat.gravure(id)
			t += "Gravure : %s\n" % (Elements.nom(g) if g != "" else "aucune")
			var dispo := _noyaux_possedes()
			t += "[color=#9ee6b0]Entrée : choisir un noyau.[/color]" if not dispo.is_empty() else "[color=#f29a8f]Aucun Noyau d'élément dans le sac (8 %% de chances sur chaque ennemi d'un élément).[/color]"
		3:
			t += "Démonter rend [b]%d Poussière%s de cristal[/b]." % [Artisanat.poussiere(id), "s" if Artisanat.poussiere(id) > 1 else ""]
			if Artisanat.niveau_forge(id) > 0:
				t += " Le travail de forge (+%d) sera perdu." % Artisanat.niveau_forge(id)
			t += "\n" + ("[color=#f29a8f]Entrée encore une fois pour confirmer.[/color]" if _confirmer == id else "[color=#9ee6b0]Entrée : démonter.[/color]")
	_detail.text = t


# --- Actions ---

func _valider(id: String) -> void:
	match _onglet:
		0:
			var c := Artisanat.cout_forge(id)
			if c.is_empty() or not _peut_forger(c):
				return
			if Artisanat.forger(id):
				Journal.info("Forgé : %s." % _nom_piece(id))
		1:
			var fixe := Artisanat.affixe_remodelable(id)
			if not Artisanat.manque(Artisanat.cout_remodelage(id)).is_empty():
				return
			if fixe == "":
				_mode = "affixes"
			else:
				_lancer_tirages(id, fixe)
				return
		2:
			if _noyaux_possedes().is_empty():
				return
			_mode = "noyaux"
		3:
			if _confirmer != id:
				_confirmer = id
				_montrer(id)
				return
			_confirmer = ""
			var n := Artisanat.demonter(id)
			if n > 0:
				Journal.info("Démonté : %s (+%d Poussière de cristal)." % [Artisanat.objet(id).get("nom", id), n])
	_remplir()


## Ce forgeron sait-il faire ce niveau ? Au-delà du rang, il faut un maître forgeron.
func _peut_forger(c: Dictionary) -> bool:
	if c.get("au_dela", false):
		return limite >= int(Artisanat.au_dela().get("forgeron_min", 10))
	return int(c.niveau) <= limite


func _remplir_recettes() -> void:
	var premier: Button = null
	for r in Artisanat.recettes_connues():
		var id: String = r
		var rec := Artisanat.recette(id)
		var res := str(rec.get("resultat", id))
		var manque := Artisanat.manque(Artisanat.cout_recette(id))
		var b := _ligne("%s ×%d   ·   %s" % [Artisanat.objet(res).get("nom", res), Artisanat.quantite_recette(id),
			"possible" if manque.is_empty() else "il manque %d ingrédient%s" % [manque.size(), "s" if manque.size() > 1 else ""]], func():
			_sel = id
			_montrer_recette(id), func():
			var q := Artisanat.fabriquer(id)
			if q > 0:
				Journal.info("Fabriqué : %s ×%d." % [Artisanat.objet(res).get("nom", res), q])
				_remplir(), manque.size() > 0, res)
		if premier == null or id == _sel:
			premier = b
	if premier:
		premier.grab_focus.call_deferred()
	else:
		_detail.text = _aide_onglet()


func _premier_heros() -> String:
	var eq: Array = Partie.equipe_active()
	return str(eq[0]) if not eq.is_empty() else ""


func _montrer_recette(id: String) -> void:
	var rec := Artisanat.recette(id)
	var res := str(rec.get("resultat", id))
	var o := Artisanat.objet(res)
	var t := "[b][color=#%s]%s[/color] ×%d[/b]\n%s\n\n[b]Ingrédients[/b]\n%s" % [Qualite.hexa(res), o.get("nom", res), Artisanat.quantite_recette(id), o.get("desc", ""), _lignes_cout(Artisanat.cout_recette(id))]
	if o.has("equipement"):
		t += "\n" + Infobulle.objet(res, _premier_heros()) + "\n"
	if Artisanat.quantite_recette(id) > int(rec.get("quantite", 1)):
		t += "\n[color=#%s]L'Alchimiste double le résultat.[/color]" % Charte.couleur("or").to_html(false)
	var g := str(rec.get("parchemin", "base"))
	if g != "base":
		t += "\n[color=#%s]Appris par : %s.[/color]" % [Charte.couleur("brume").to_html(false), Artisanat.objet("parchemin_" + g).get("nom", g)]
	var m := Artisanat.manque(Artisanat.cout_recette(id))
	t += "\n" + ("[color=#f29a8f]Il manque : %s.[/color]" % ", ".join(m) if not m.is_empty() else "[color=#9ee6b0]Entrée : fabriquer.[/color]")
	_detail.text = t


func _remplir_affixes() -> void:
	var af := Artisanat.affixes(_sel)
	var premier: Button = null
	for k in af:
		var cle: String = str(k)
		var b := _ligne("Remodeler %s" % _affixe_texte(cle, float(af[k])), func():
			_detail.text = "[b]%s[/b]\nCet affixe deviendra le seul remodelable de la pièce.\nCoût : %s" % [_affixe_texte(cle, float(af[cle])), _cout_texte(Artisanat.cout_remodelage(_sel))],
			func(): _lancer_tirages(_sel, cle))
		if premier == null:
			premier = b
	_ligne("← Retour", func(): pass, func():
		_mode = "liste"
		_remplir())
	if premier:
		premier.grab_focus.call_deferred()


func _lancer_tirages(id: String, cle: String) -> void:
	if not Artisanat.payer_remodelage(id, cle):
		return
	_tirages = Artisanat.tirer(id, cle, _rng)
	_mode = "tirages"
	_remplir()


func _remplir_tirages() -> void:
	var af := Artisanat.affixes(_sel)
	var fixe := Artisanat.affixe_remodelable(_sel)
	var premier: Button = null
	for t in _tirages:
		var tt: Dictionary = t
		var b := _ligne("%s   ·   qualité %d %%" % [_affixe_texte(str(tt.cle), float(tt.valeur)), int(tt.qualite)], func():
			_detail.text = "[b]Garder : %s[/b]\nQualité %d %% (place dans la fourchette, de 50 %% à 100 %% du plafond de ce niveau d'objet).\nRemplace : %s" % [
				_affixe_texte(str(tt.cle), float(tt.valeur)), int(tt.qualite), _affixe_texte(fixe, float(af.get(fixe, 0.0)))],
			func():
				Artisanat.garder(_sel, tt)
				Journal.info("Remodelé : %s → %s." % [Artisanat.objet(_sel).get("nom", _sel), _affixe_texte(str(tt.cle), float(tt.valeur))])
				_mode = "liste"
				_remplir())
		if premier == null:
			premier = b
	_ligne("Garder l'ancien : %s" % _affixe_texte(fixe, float(af.get(fixe, 0.0))), func():
		_detail.text = "Rien ne change ; le prix payé est perdu, et le prochain remodelage coûtera ×1,5.", func():
			_mode = "liste"
			_remplir())
	if premier:
		premier.grab_focus.call_deferred()


func _noyaux_possedes() -> Array:
	var l: Array = []
	for el in ["feu", "eau", "vent", "foudre", "flore", "terre", "faune"]:
		if int(Partie.inventaire.get(Artisanat.noyau(el), 0)) > 0:
			l.append(el)
	return l


func _remplir_noyaux() -> void:
	var premier: Button = null
	for el in _noyaux_possedes():
		var e: String = el
		var b := _ligne("Graver %s   ·   noyau ×%d" % [Elements.nom(e), int(Partie.inventaire.get(Artisanat.noyau(e), 0))], func():
			_detail.text = "[b]Graver %s sur %s[/b]\nSes attaques physiques neutres prendront l'élément %s, avec les multiplicateurs de la Boussole.%s" % [
				Elements.nom(e), _nom_piece(_sel), Elements.nom(e), ("\nLa gravure %s actuelle sera remplacée." % Elements.nom(Artisanat.gravure(_sel))) if Artisanat.gravure(_sel) != "" else ""],
			func():
				if Artisanat.graver(_sel, e):
					Journal.info("Gravé : %s." % _nom_piece(_sel))
				_mode = "liste"
				_remplir())
		if premier == null:
			premier = b
	_ligne("← Retour", func(): pass, func():
		_mode = "liste"
		_remplir())
	if premier:
		premier.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		if _mode == "affixes" or _mode == "noyaux":
			_mode = "liste"
			_remplir()
			return
		if _mode == "tirages":
			return  # il faut choisir : un tirage ou l'ancien
		get_tree().paused = false
		ferme.emit()
		queue_free()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB and _mode == "liste":
		get_viewport().set_input_as_handled()
		_changer((_onglet + 1) % ONGLETS.size())
