extends SceneTree
## Captures des compétences d'une créature (SUIVI P-79) : menu Équipe › Compétences d'une loutre
## niveau 30 (actives, répertoire, liste de l'espèce), puis la fiche de l'espèce dans le Codex.
## Lancer : godot --path . -s res://tests/capture_competences_creature.gd -- <dossier de sortie>
## Prend creature_competences, creature_repertoire, codex_liste (.png). Ne touche pas à la sauvegarde.
var n := 0
var P
var m = null
var sortie := "user://"
var _zone: Node3D


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_1"] = true
	load("res://scripts/systeme/donnees.gd").assurer()
	P.etat_heros("aren").creature = load("res://scripts/creatures/creature.gd").nouvelle("loutre", 30)
	P.bestiaire["loutre"] = {"vu": true, "captures": 1, "lieux": ["Étang"]}
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _defiler(bas: float) -> void:
	for s in m.find_children("*", "ScrollContainer", true, false):
		if (s as ScrollContainer).is_visible_in_tree():
			var v := (s as ScrollContainer).get_v_scroll_bar()
			(s as ScrollContainer).scroll_vertical = int(v.max_value * bas)


func _process(_d):
	n += 1
	if n == 10:
		_zone.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 20:
		for x in _zone.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		if m:
			for cle in m._c:
				if str(cle).begins_with("creature_aren"):
					m._choisir(cle)
			m._choisir_onglet(m.ONGLETS.find("Compétences"))
	if n == 60:
		_photo("creature_competences")
		_defiler(1.0)
		for b in m._contenu.get_children():
			if b is Button and str(b.get_meta("cle", "")) == "comp_grondement":
				b.grab_focus()
	if n == 90:
		_photo("creature_repertoire")
		m._choisir_onglet(m.ONGLETS.find("Codex"))
		m._codex_fiche = "loutre"
		m._codex_vue = "Compétences"
		m._maj_contenu()
	if n == 130:
		_photo("codex_liste")
		print("fin des captures")
		quit()
	return false


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
