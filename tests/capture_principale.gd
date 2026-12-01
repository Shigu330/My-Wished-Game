extends SceneTree
## Captures du fil principal (SUIVI P-72) : le journal avec la section « Fil principal » en tête, puis
## l'exploration avec la notification d'une étape faite et l'étape suivie sous la carte.
## Lancer : godot --path . -s res://tests/capture_principale.gd -- <dossier de sortie>
## Prend principale_journal, principale_hud (.png). Ne touche pas à la sauvegarde.
var n := 0
var P
var m = null
var sortie := "user://"
var _zone: Node3D
var _attente := false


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
	# Deux étapes faites, la troisième en cours.
	P.bestiaire = {"cerf": {"vu": true, "captures": 1}}
	P.etat_heros("aren")["besace"] = ["baume"]
	P.inventaire = {"baume": 2}
	load("res://scripts/systeme/principale.gd").avancer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _process(_d):
	n += 1
	if n == 10:
		_zone.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 20:
		for x in _zone.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		m._choisir_onglet(m.ONGLETS.find("Journal"))
	if n == 50:
		_photo("principale_journal")
		m.fermer()
		_attente = true
		P.drapeaux["quete_suivie"] = "principale"
		# La rangée choisie : le HUD valide l'étape et l'annonce.
		P.etat_heros("aren")["rangee"] = "avant"
	# La photo, une fois l'étape validée et sa notification bien visible.
	if _attente and load("res://scripts/systeme/principale.gd").nb_faites() == 3:
		_attente = false
		n = 130
	if n == 150:
		_photo("principale_hud")
		print("fin des captures")
		quit()
	return false


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
