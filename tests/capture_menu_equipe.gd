extends SceneTree
## Captures du menu Équipe : portrait 3D d'un héros, puis de sa créature.
## Lancer : godot --path . -s res://tests/capture_menu_equipe.gd -- <dossier de sortie>
## Prend equipe_heros.png et equipe_creature.png. Ne touche pas à la sauvegarde.
var n := 0
var P
var m = null
var sortie := "user://"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_1"] = true
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	P.aller(self, "res://scenes/etages/etage_1.tscn", "")


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	if n == 100 and sc.has_method("ouvrir_equipe"):
		sc.ouvrir_equipe()
	if n == 120:
		for x in sc.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		if m:
			m._choisir("kael")
	if n == 200:
		root.get_viewport().get_texture().get_image().save_png(sortie + "equipe_heros.png")
		if m:
			for cle in m._c:
				if str(cle).begins_with("creature_kael") or str(cle) == "creature_kael":
					m._choisir(cle)
	if n == 280:
		root.get_viewport().get_texture().get_image().save_png(sortie + "equipe_creature.png")
		print("CAPTURE OK : ", sortie)
		quit()
	return false
