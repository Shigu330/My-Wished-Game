extends SceneTree
## Qualité des objets, ilvl et infobulles encadrées (SUIVI P-70, lot 1) : couleurs à la façon des RPG
## définies une seule fois (donnees/qualites.json), niveau d'objet calculé et expliqué, une stat par ligne
## (base et affixe regroupés), comparaison avec la pièce portée, et les mêmes couleurs dans la case
## d'objet, le menu Équipe (sac, équipement), une boutique et la forge.
## Lancer : godot --headless --path . -s tests/test_qualite.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Qualite := preload("res://scripts/systeme/qualite.gd")
const Infobulle := preload("res://scripts/interface/infobulle.gd")
const Icones := preload("res://scripts/interface/icones.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var V
var n := 0
var _zone: Node3D
var _menu = null
var _boutique = null
var _forge = null


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	Donnees.assurer()
	V = load("res://scripts/systeme/voies.gd")
	_donnees()
	_ilvl()
	_infobulles()
	_cases()
	_boutons()
	# Les écrans : menu Équipe (sac, équipement), boutique, forge, dans une zone chargée.
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	P.inventaire = {"pano_braise_bijou": 1, "epee_fer": 1, "baume": 2, "hache_tobie": 1, "remige_haute_aile": 1}
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _donnees() -> void:
	var qs: Dictionary = Donnees.valeur("qualites", "qualites", {})
	var utilisees := {}
	for id in Donnees.table("objets", "objets"):
		var r := str(Donnees.entree("objets", "objets", id).get("equipement", {}).get("rarete", ""))
		if r != "":
			utilisees[r] = true
	var manquantes: Array = utilisees.keys().filter(func(r): return not qs.has(r))
	verifier("Chaque rareté d'objets.json a sa qualité (couleur, nom)", manquantes.is_empty(), str(manquantes))
	var couleurs := {}
	var valides := true
	for k in qs:
		valides = valides and Color.html_is_valid(str(qs[k].get("couleur", ""))) and str(qs[k].get("nom", "")) != ""
		couleurs[str(qs[k].get("couleur", "")).to_lower()] = true
	verifier("Chaque qualité a une couleur valide et un nom", valides)
	verifier("Les couleurs de qualité sont toutes différentes", couleurs.size() == qs.size(), "%d / %d" % [couleurs.size(), qs.size()])
	var ordre := ["commun", "soigne", "rare", "epique", "relique"]
	var croissant := true
	for i in range(1, ordre.size()):
		croissant = croissant and int(qs[ordre[i]].rang) > int(qs[ordre[i - 1]].rang) and int(qs[ordre[i]].ilvl) > int(qs[ordre[i - 1]].ilvl)
	verifier("Rangs et bonus d'ilvl croissent de Commun à Relique", croissant)
	# Conventions des RPG : vert pour Soigné, bleu pour Rare, violet pour Épique, orange pour Relique.
	var c_s := Qualite.couleur_de("soigne")
	var c_r := Qualite.couleur_de("rare")
	var c_e := Qualite.couleur_de("epique")
	var c_l := Qualite.couleur_de("relique")
	verifier("Soigné est vert", c_s.g > c_s.r and c_s.g > c_s.b)
	verifier("Rare est bleu", c_r.b > c_r.r and c_r.b > c_r.g)
	verifier("Épique est violet", c_e.r > c_e.g and c_e.b > c_e.g)
	verifier("Relique est orange", c_l.r > c_l.g and c_l.g > c_l.b)
	verifier("Une pièce épique est « epique »", Qualite.de("pano_braise_bijou") == "epique")
	verifier("Un objet de quête est « quete »", Qualite.de("hache_tobie") == "quete")
	verifier("Un consommable est « commun »", Qualite.de("baume") == "commun")
	verifier("Un objet inconnu est « commun » sans erreur", Qualite.de("objet_qui_n_existe_pas") == "commun")
	verifier("La couleur d'un objet est celle de sa qualité", Qualite.couleur("pano_braise_bijou") == c_e)
	# Un mod peut changer une couleur : elle change partout.
	var avant := str(qs.rare.couleur)
	qs.rare.couleur = "#123456"
	verifier("Un mod qui change la couleur Rare la change partout", Qualite.couleur_de("rare") == Color("#123456"))
	qs.rare.couleur = avant


func _ilvl() -> void:
	var eq: Dictionary = Donnees.entree("objets", "objets", "pano_braise_bijou").equipement
	var attendu := int(eq.niveau) + int(Qualite.fiche("epique").ilvl)
	verifier("ilvl = niveau + bonus de qualité", Qualite.ilvl("pano_braise_bijou") == attendu, "%d / %d" % [Qualite.ilvl("pano_braise_bijou"), attendu])
	verifier("Un objet qui n'est pas une pièce n'a pas d'ilvl (-1)", Qualite.ilvl("baume") == -1)
	P.artisanat["epee_fer"] = {"forge": 3}
	verifier("La forge ajoute son niveau à l'ilvl", Qualite.ilvl("epee_fer") == int(Donnees.entree("objets", "objets", "epee_fer").equipement.niveau) + 3)
	verifier("Le détail de l'ilvl montre la forge", Qualite.detail_ilvl("epee_fer").contains("forge 3"), Qualite.detail_ilvl("epee_fer"))
	P.artisanat.erase("epee_fer")
	verifier("Le détail de l'ilvl montre niveau et qualité", Qualite.detail_ilvl("pano_braise_bijou") == "niveau %d + Épique %d" % [int(eq.niveau), int(Qualite.fiche("epique").ilvl)], Qualite.detail_ilvl("pano_braise_bijou"))
	var sans := 0
	var mal := 0
	for id in Donnees.table("objets", "objets"):
		var e: Dictionary = Donnees.entree("objets", "objets", id).get("equipement", {})
		if e.is_empty():
			continue
		var il := Qualite.ilvl(str(id))
		if il < 1:
			sans += 1
		if il < int(e.get("niveau", 1)):
			mal += 1
	verifier("Chaque pièce a un ilvl d'au moins 1", sans == 0, str(sans))
	verifier("L'ilvl d'une pièce n'est jamais sous son niveau", mal == 0, str(mal))
	verifier("Une relique a un ilvl plus haut qu'une pièce commune du même niveau",
		Qualite.ilvl("remige_haute_aile") - int(Donnees.entree("objets", "objets", "remige_haute_aile").equipement.niveau) > 0)


func _lignes_avec(t: String, mot: String) -> int:
	var c := 0
	for l in t.split("\n"):
		if l.contains(mot):
			c += 1
	return c


func _infobulles() -> void:
	var t := Infobulle.objet("pano_braise_bijou")
	verifier("Infobulle : nom dans la couleur de la qualité", t.contains("[color=#%s]%s" % [Qualite.hexa("pano_braise_bijou"), V.nom_piece("pano_braise_bijou")]))
	verifier("Infobulle : qualité et ilvl", t.contains("Épique") and t.contains("ilvl %d" % Qualite.ilvl("pano_braise_bijou")))
	verifier("Infobulle : le calcul de l'ilvl est écrit", t.contains(Qualite.detail_ilvl("pano_braise_bijou")))
	verifier("Infobulle : CRIT de base et d'affixe sur une seule ligne", _lignes_avec(t, "[color=#ece6d6]Critique") == 1, str(_lignes_avec(t, "[color=#ece6d6]Critique")))
	verifier("Infobulle : CRIT 3 + 2 donne +5 %", t.contains("Critique +5 %"))
	verifier("Infobulle : la ligne regroupée dit « base + affixe »", t.contains("(base + affixe)"))
	verifier("Infobulle : ATQ +9 et +4 % sur une seule ligne", _lignes_avec(t, "Attaque") == 1 and t.contains("Attaque +9 et +4 % de la stat"))
	verifier("Infobulle : une stat d'affixe seule a sa ligne, sans « base + affixe »", _lignes_avec(t, "Vitesse +1") == 1 and not t.contains("Vitesse +1[/color] [color"))
	verifier("Infobulle : la panoplie est décrite", t.contains("Panoplie"))
	verifier("Infobulle : la description est en italique", t.contains("[i]"))
	var neg := Infobulle.objet("casque_fer")
	verifier("Infobulle : un malus est en rouge", neg.contains("[color=#f29a8f]Vitesse"), neg)
	var q := Infobulle.objet("hache_tobie")
	verifier("Infobulle d'un objet de quête : « Objet de quête », sans ilvl", q.contains("Objet de quête") and not q.contains("ilvl"))
	var c := Infobulle.objet("baume")
	verifier("Infobulle d'un consommable : Commun, utilisable en combat", c.contains("Commun") and c.contains("combat"))
	# Avec un héros : comparaison avec la pièce portée.
	P.equipe = ["aren"]
	var e: Dictionary = V.etat("aren")
	e.equipement["arme"] = "epee_fer"
	var ta := Infobulle.objet("dague_os", "aren")
	verifier("Infobulle avec héros : nomme la pièce portée", ta.contains("porte") and ta.contains(V.nom_piece("epee_fer")))
	verifier("Infobulle avec héros : écarts si on la porte", ta.contains("Si tu la portes"))
	# En colonnes (02/12) : stat · actuel → nouveau (écart), comme les meilleurs RPG du style.
	var d_atq := int(round(float(V.comparer_sur("aren", "dague_os", "arme").get("attaque", 0))))
	var atq := int(round(float(V.fiche("aren").attaque)))
	verifier("Infobulle avec héros : comparaison en colonnes « actuel → nouveau (écart) »",
		ta.contains("[table=4]") and (d_atq == 0 or ta.contains("%d[/right]" % atq) and ta.contains("%d[/b]  (%+d)" % [atq + d_atq, d_atq])), ta.right(300))
	var tp := Infobulle.objet("epee_fer", "aren", "arme")
	verifier("Infobulle de la pièce portée : « la porte », sans écarts", tp.contains("la porte") and not tp.contains("Si tu la portes"))
	e.equipement.erase("arme")
	var pan := Infobulle.panneau(t, Qualite.couleur("pano_braise_bijou"))
	var sb := pan.get_theme_stylebox("panel") as StyleBoxFlat
	verifier("Le cadre de l'infobulle prend la couleur de la qualité", sb != null and sb.border_color == Qualite.couleur("pano_braise_bijou"))
	verifier("Une infobulle vide ne crée pas de cadre", Infobulle.panneau("") == null)
	pan.free()


func _cases() -> void:
	for id in ["epee_fer", "bouclier_cercle", "pano_braise_bijou", "remige_haute_aile", "hache_tobie"]:
		var cse := Icones.case_objet(id, 48, 1)
		var sb := cse.get_theme_stylebox("panel") as StyleBoxFlat
		verifier("Case de %s : bordure de sa qualité (%s)" % [id, Qualite.de(id)], sb.border_color == Qualite.couleur(id))
		cse.free()
	var c2 := Icones.case_objet("pano_braise_bijou", 48, 1, "texte")
	var tr: Control = c2.get_child(0)
	verifier("Case avec infobulle : l'icône porte le texte et laisse passer la souris", str(tr.get("bb")) == "texte" and tr.mouse_filter == Control.MOUSE_FILTER_PASS)
	verifier("Case avec infobulle : le cadre de l'infobulle a la couleur de la qualité", tr.get("bordure") == Qualite.couleur("pano_braise_bijou"))
	c2.free()
	var c3 := Icones.case_objet("epee_fer", 48)
	verifier("Case sans infobulle : la souris la traverse", (c3.get_child(0) as Control).mouse_filter == Control.MOUSE_FILTER_IGNORE)
	c3.free()


func _boutons() -> void:
	var b := Button.new()
	b.text = "Épée"
	var appuye := [false]
	b.pressed.connect(func(): appuye[0] = true)
	Infobulle.sur_bouton(b, "[b]x[/b]", Color.RED)
	verifier("Bouton avec infobulle : garde son texte", b.text == "Épée")
	verifier("Bouton avec infobulle : garde ses signaux", b.pressed.get_connections().size() == 1)
	b.pressed.emit()
	verifier("Bouton avec infobulle : son action marche encore", appuye[0])
	var pan = b._make_custom_tooltip("")
	verifier("Bouton avec infobulle : son infobulle est encadrée", pan is PanelContainer)
	if pan:
		pan.free()
	b.free()


func _trouver(racine: Node, script_fin: String) -> Node:
	for x in racine.get_children():
		if x.get_script() and str(x.get_script().resource_path).ends_with(script_fin):
			return x
	return null


func _boutons_de(n0: Node) -> Array:
	return n0.find_children("*", "Button", true, false)


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		_zone.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 20:
		_menu = _trouver(_zone, "menu_equipe.gd")
		verifier("Le menu Équipe s'ouvre", _menu != null)
		if _menu:
			_menu._choisir_onglet(_menu.ONGLETS.find("Sac"))
	if n == 25 and _menu:
		var labels: Array = _menu._contenu.find_children("*", "Label", true, false)
		var vu := {}
		for l in labels:
			for id in ["pano_braise_bijou", "remige_haute_aile", "hache_tobie"]:
				if (l as Label).text.begins_with(V.nom_piece(id)) and (l as Label).get_theme_color("font_color") == Qualite.couleur(id):
					vu[id] = true
		verifier("Sac : le nom d'une pièce épique a la couleur Épique", vu.has("pano_braise_bijou"))
		verifier("Sac : le nom d'une relique a la couleur Relique", vu.has("remige_haute_aile"))
		verifier("Sac : le nom d'un objet de quête a la couleur de quête", vu.has("hache_tobie"))
		var avec_ilvl := labels.any(func(l): return (l as Label).text.contains("ilvl %d" % Qualite.ilvl("pano_braise_bijou")))
		verifier("Sac : l'ilvl d'une pièce est écrit", avec_ilvl)
		var cases: Array = _menu._contenu.find_children("*", "PanelContainer", true, false).filter(func(p): return p.has_meta("qualite"))
		verifier("Sac : chaque objet a sa case colorée", cases.size() == P.inventaire.size(), "%d / %d" % [cases.size(), P.inventaire.size()])
		# Toute la ligne de l'objet (pas seulement sa case) ouvre l'infobulle, cadre de la couleur de qualité.
		var lignes_sac: Array = _boutons_de(_menu._contenu).filter(func(b): return b.has_meta("objet"))
		var infob := lignes_sac.filter(func(b): return str(b.get("bb")) != "" and b.get("bordure") == Qualite.couleur(str(b.get_meta("objet"))))
		verifier("Sac : chaque ligne ouvre une infobulle de la couleur de sa qualité", infob.size() == P.inventaire.size(), "%d / %d" % [infob.size(), P.inventaire.size()])
		_menu._choisir_onglet(_menu.ONGLETS.find("Équipement"))
		_menu._emplacement_choisi = "accessoire_1"
		_menu._maj_contenu()
	if n == 30 and _menu:
		var bs := _boutons_de(_menu._contenu).filter(func(b): return str(b.get("bb")).contains(V.nom_piece("pano_braise_bijou")))
		verifier("Équipement : la pièce du sac a son infobulle", bs.size() == 1)
		if bs.size() == 1:
			verifier("Équipement : l'infobulle compare avec la pièce portée", str(bs[0].get("bb")).contains("Si tu la portes"))
			verifier("Équipement : le cadre de l'infobulle est Épique", bs[0].get("bordure") == Qualite.couleur("pano_braise_bijou"))
			var lb: Array = (bs[0] as Node).find_children("*", "Label", true, false)
			verifier("Équipement : le nom de la pièce est coloré", lb.any(func(l): return (l as Label).get_theme_color("font_color") == Qualite.couleur("pano_braise_bijou")))
			verifier("Équipement : l'ilvl est à droite", lb.any(func(l): return (l as Label).text.contains("ilvl")))
		_menu.queue_free()
		_menu = null
	if n == 35:
		var B = load("res://scripts/systeme/boutique.gd")
		_boutique = B.new()
		_boutique.id_boutique = "pernelle"
		_zone.add_child(_boutique)
	if n == 40 and _boutique:
		var bs2: Array = _boutons_de(_boutique).filter(func(b): return str(b.get("bb")) != "")
		verifier("Boutique : les objets en vente ont une infobulle", bs2.size() >= 3, str(bs2.size()))
		var bonnes := 0
		for id in _boutique._ids():
			var nom := str(Donnees.entree("objets", "objets", str(id)).get("nom", id))
			for b in bs2:
				if (b as Button).text.begins_with(nom + "  ·") and b.get("bordure") == Qualite.couleur(str(id)) \
						and (b as Button).get_theme_color("font_color").is_equal_approx(Qualite.couleur(str(id))) or (b as Button).text.begins_with(nom + "  ·") and P.argent < _boutique.prix_achat(str(id)):
					bonnes += 1
					break
		verifier("Boutique : chaque objet a le nom et le cadre de la couleur de sa qualité", bonnes == _boutique._ids().size(), "%d / %d" % [bonnes, _boutique._ids().size()])
		var pieces := bs2.filter(func(b): return (b as Button).text.contains("ilvl"))
		verifier("Boutique : l'ilvl des pièces est écrit", not pieces.is_empty())
		_boutique.queue_free()
		_boutique = null
	if n == 45:
		var F = load("res://scripts/systeme/forge.gd")
		_forge = F.new()
		_zone.add_child(_forge)
	if n == 50 and _forge:
		var bs3: Array = _boutons_de(_forge).filter(func(b): return str(b.get("bb")) != "" and b.get("bordure") is Color and (b.get("bordure") as Color).a > 0.0)
		verifier("Forge : les pièces ont une infobulle", bs3.size() >= 2, str(bs3.size()))
		var epique := bs3.filter(func(b): return (b as Button).text.begins_with(V.nom_piece("pano_braise_bijou")))
		verifier("Forge : le nom d'une pièce épique a la couleur Épique", epique.size() == 1 and (epique[0] as Button).get_theme_color("font_color") == Qualite.couleur("pano_braise_bijou"))
		var sans_ilvl := bs3.filter(func(b): return not (b as Button).text.contains("ilvl")).map(func(b): return (b as Button).text)
		verifier("Forge : l'ilvl est écrit", sans_ilvl.is_empty(), str(sans_ilvl))
		_forge.queue_free()
		_forge = null
	if n == 55:
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false
