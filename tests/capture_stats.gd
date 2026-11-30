extends SceneTree
## Captures de la fiche de stats complète (SUIVI P-69) : menu Équipe › Statistiques d'Aren avec la
## panoplie Écorce des Racines (4 pièces) et un passif, en haut puis en bas de la fiche (par élément,
## effets spéciaux), avec le détail d'une ligne.
## Lancer : godot --path . -s res://tests/capture_stats.gd -- <dossier de sortie>
## Prend stats_haut, stats_elements, stats_speciaux (.png). Ne touche pas à la sauvegarde.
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
	P.etat_heros("aren").creature = load("res://scripts/creatures/creature.gd").nouvelle("loutre")
	var V = load("res://scripts/systeme/voies.gd")
	V.etat("aren").equipement = {"tete": "pano_ecorce_tete", "corps": "pano_ecorce_corps", "main_gauche": "pano_ecorce_bouclier", "accessoire_1": "pano_ecorce_bijou"}
	V.etat("aren")["passifs"] = ["attaques_elementaires"]
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _defiler(bas: float) -> void:
	for s in m.find_children("*", "ScrollContainer", true, false):
		if (s as ScrollContainer).is_visible_in_tree():
			var v := (s as ScrollContainer).get_v_scroll_bar()
			(s as ScrollContainer).scroll_vertical = int(v.max_value * bas)


func _ligne(cle: String) -> Control:
	for b in m.find_children("*", "Button", true, false):
		if str(b.get_meta("stat", "")) == cle:
			return b
	return null


func _process(_d):
	n += 1
	var sc = _zone
	if n == 10:
		sc.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 20:
		for x in sc.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		if m:
			m._choisir("aren")
			m._choisir_onglet(0)
	if n == 60:
		_photo("stats_haut")
		_defiler(0.6)
		var l := _ligne("el:feu")
		if l:
			l.grab_focus()
	if n == 90:
		_photo("stats_elements")
		_defiler(1.0)
		var l2 := _ligne("sp:attaque_elementaire")
		if l2:
			l2.grab_focus()
	if n == 120:
		_photo("stats_speciaux")
		print("fin des captures")
		quit()
	return false


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
		print("capture ", nom)
