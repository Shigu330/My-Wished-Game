extends SceneTree
## Sac à onglets et menu d'actions (SUIVI P-70, lot 2) : catégories (Tout, Combat, Équipement, Matériaux,
## Quête) avec leur nombre, tri par qualité, une ligne par objet, et un menu d'actions au clic (gauche ou
## droit), à Entrée ou au bouton A : besace, soin, essence, équiper (héros ou créature), jeter avec confirmation.
## Lancer : godot --headless --path . -s tests/test_sac.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Qualite := preload("res://scripts/systeme/qualite.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var V
var n := 0
var _zone: Node3D
var m = null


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
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	P.etat_heros("aren").creature = load("res://scripts/creatures/creature.gd").nouvelle("loutre", 10)
	P.inventaire = {"baume": 3, "epee_bucheronne": 1, "pano_braise_bijou": 1, "dague_os": 1, "hache_tobie": 1, "poussiere_cristal": 4,
		"essence_flore": 1, "harnais_cuir": 1}
	P.pv_manquants["aren"] = 60
	var M = load("res://scripts/menu/menu_equipe.gd")
	verifier("Catégorie : un baume va dans Combat", M.categorie_sac("baume") == "Combat")
	verifier("Catégorie : une épée va dans Équipement", M.categorie_sac("epee_bucheronne") == "Équipement")
	verifier("Catégorie : un harnais va dans Équipement", M.categorie_sac("harnais_cuir") == "Équipement")
	verifier("Catégorie : un objet de quête va dans Quête", M.categorie_sac("hache_tobie") == "Quête")
	verifier("Catégorie : la poussière de cristal va dans Matériaux", M.categorie_sac("poussiere_cristal") == "Matériaux")
	verifier("Catégorie : une essence va dans Matériaux", M.categorie_sac("essence_flore") == "Matériaux")
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _lignes() -> Array:
	return m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("objet"))


func _onglets_sac() -> Array:
	return m._contenu.find_children("*", "Button", true, false).filter(func(b): return b.has_meta("sous_sac"))


func _action(id: String, debut: String) -> Dictionary:
	for a in m.actions_objet(id):
		if str(a.texte).begins_with(debut):
			return a
	return {}


func _process(_d: float) -> bool:
	n += 1
	if n == 10:
		_zone.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 20:
		for x in _zone.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		verifier("Le menu Équipe s'ouvre", m != null)
		if m == null:
			quit(1)
			return true
		m._choisir_onglet(m.ONGLETS.find("Sac"))
	if n == 22:
		var ong := _onglets_sac()
		verifier("Le sac a 5 sous-onglets", ong.size() == 5, str(ong.size()))
		var textes: Array = ong.map(func(b): return (b as Button).text)
		verifier("Sous-onglet Tout : 8 objets", "Tout  8" in textes, str(textes))
		verifier("Sous-onglet Équipement : 4 pièces", "Équipement  4" in textes, str(textes))
		verifier("Sous-onglet Matériaux : 2", "Matériaux  2" in textes, str(textes))
		verifier("Sous-onglets Combat et Quête : 1 chacun", "Combat  1" in textes and "Quête  1" in textes, str(textes))
		var l := _lignes()
		verifier("Tout : une ligne par objet", l.size() == 8, str(l.size()))
		var ordre: Array = l.map(func(b): return str(b.get_meta("objet")))
		verifier("Tout : Combat d'abord, Quête en dernier", ordre[0] == "baume" and ordre[-1] == "hache_tobie", str(ordre))
		var pieces := ordre.filter(func(i): return m.categorie_sac(i) == "Équipement")
		var tri_ok := true
		for i in range(1, pieces.size()):
			tri_ok = tri_ok and Qualite.rang(pieces[i - 1]) >= Qualite.rang(pieces[i])
		verifier("Équipement trié de la meilleure qualité à la plus simple", tri_ok and pieces[0] == "pano_braise_bijou", str(pieces))
		verifier("Chaque ligne a son infobulle", l.all(func(b): return str(b.get("bb")) != ""))
		# Filtrer : Équipement seulement.
		for b in ong:
			if b.get_meta("sous_sac") == "Équipement":
				(b as Button).pressed.emit()
	if n == 24:
		var l2: Array = _lignes().map(func(b): return str(b.get_meta("objet")))
		verifier("Sous-onglet Équipement : seulement les pièces", l2.size() == 4 and l2.all(func(i): return m.categorie_sac(i) == "Équipement"), str(l2))
		m._sac_sous = "Tout"
		m._maj_contenu()
	if n == 26:
		# Les actions de chaque objet.
		var a_besace := _action("baume", "Mettre dans la besace")
		if a_besace.is_empty():
			a_besace = _action("baume", "Retirer de la besace")
		verifier("Baume : action de besace", not a_besace.is_empty())
		var a_soin := _action("baume", "Donner à Aren")
		verifier("Baume : donner à Aren blessé, avec le gain en PV", not a_soin.is_empty() and str(a_soin.texte).contains("PV"), str(a_soin.get("texte", "")))
		var pv_avant := int(P.pv_manquants.get("aren", 0))
		m._sac_garder = "baume"
		if not a_soin.is_empty():
			(a_soin.action as Callable).call()
		verifier("Donner le baume soigne Aren et en retire un du sac", int(P.pv_manquants.get("aren", 0)) < pv_avant and int(P.inventaire.get("baume", 0)) == 2)
	if n == 27:
		var f: Control = m.get_viewport().gui_get_focus_owner()
		verifier("Après une action, le curseur reste sur le même objet", f != null and f.has_meta("objet") and f.get_meta("objet") == "baume", str(f.get_meta("objet", "?")) if f else "aucun")
		var a_eq := _action("dague_os", "Équiper sur Aren")
		verifier("Pièce : équiper sur Aren, avec l'emplacement et les écarts", not a_eq.is_empty() and str(a_eq.texte).contains("Arme"), str(a_eq.get("texte", "")))
		verifier("Le texte d'action n'a pas de BBCode", not str(a_eq.get("texte", "")).contains("[color"))
		if not a_eq.is_empty():
			(a_eq.action as Callable).call()
		verifier("Équiper depuis le sac la porte et la retire du sac", str(V.etat("aren").equipement.get("arme", "")) == "dague_os" and int(P.inventaire.get("dague_os", 0)) == 0)
		var a_harn := _action("harnais_cuir", "Équiper sur")
		verifier("Harnais : équiper sur la créature", not a_harn.is_empty() and str(a_harn.texte).contains("Harnais"), str(a_harn.get("texte", "")))
		var a_ess := _action("essence_flore", "Donner à")
		verifier("Essence : donner à la créature, avec ses points avant et après", not a_ess.is_empty() and str(a_ess.texte).contains("→"), str(a_ess.get("texte", "")))
		verifier("Objet de quête : on ne peut pas le jeter", _action("hache_tobie", "Jeter").is_empty())
		verifier("Matériau : on peut le jeter", not _action("poussiere_cristal", "Jeter").is_empty())
		var uniq := ""
		for id in Donnees.table("objets", "objets"):
			if Donnees.entree("objets", "objets", id).get("unique", false) and not Donnees.entree("objets", "objets", id).get("quete", false):
				uniq = str(id)
				break
		P.inventaire[uniq] = 1
		verifier("Pièce unique : on ne peut pas la jeter", _action(uniq, "Jeter").is_empty(), uniq)
		P.inventaire.erase(uniq)
		verifier("Un objet absent du sac n'a aucune action", m.actions_objet("masse_cloutee").is_empty())
	if n == 28:
		# Le menu : un clic ouvre un PopupMenu avec les actions, dans l'ordre.
		var ligne: Button = null
		for b in _lignes():
			if b.get_meta("objet") == "poussiere_cristal":
				ligne = b
		verifier("La ligne de la poussière existe", ligne != null)
		if ligne:
			ligne.pressed.emit()
		var pm: PopupMenu = m._menu_sac
		verifier("Clic sur une ligne : le menu d'actions s'ouvre", pm != null and pm.visible)
		if pm:
			verifier("Le menu montre toutes les actions", pm.item_count == m.actions_objet("poussiere_cristal").size(), "%d" % pm.item_count)
			verifier("La dernière action est « Jeter… »", pm.get_item_text(pm.item_count - 1) == "Jeter…")
			pm.id_pressed.emit(pm.item_count - 1)
		var pj: PopupMenu = m._menu_sac
		verifier("Jeter… : un second menu demande combien", pj != null and pj != pm and pj.visible)
		if pj:
			var t: Array = []
			for i in pj.item_count:
				t.append(pj.get_item_text(i))
			verifier("Jeter : un, tous, ou annuler", t.size() == 3 and str(t[0]).begins_with("Jeter 1") and t[1] == "Jeter les 4" and t[2] == "Annuler", str(t))
			pj.id_pressed.emit(0)
		verifier("Jeter 1 : il en reste 3", int(P.inventaire.get("poussiere_cristal", 0)) == 3)
		m.jeter("poussiere_cristal", 99)
		verifier("Jeter tout : l'objet quitte le sac", not P.inventaire.has("poussiere_cristal") or int(P.inventaire.poussiere_cristal) == 0)
		m.jeter("hache_tobie", 1)
		verifier("jeter() refuse un objet de quête", int(P.inventaire.get("hache_tobie", 0)) == 1)
	if n == 30:
		# Clic droit sur une ligne : le même menu.
		var ligne2: Button = null
		for b in _lignes():
			if b.get_meta("objet") == "baume":
				ligne2 = b
		if m._menu_sac:
			m._menu_sac.queue_free()
			m._menu_sac = null
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_RIGHT
		ev.pressed = true
		if ligne2:
			ligne2.gui_input.emit(ev)
		verifier("Clic droit sur une ligne : le menu d'actions s'ouvre", m._menu_sac != null and m._menu_sac.visible)
		verifier("Le curseur se souvient de l'objet", m._sac_garder == "baume")
		# Jeter le baume quand il est dans la besace : il en sort.
		if not "baume" in V.besace("aren"):
			V.basculer_besace("aren", "baume")
		m.jeter("baume", 99)
		verifier("Jeter le dernier objet de la besace l'en retire", not "baume" in V.besace("aren"))
	if n == 34:
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false
