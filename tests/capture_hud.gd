extends SceneTree
## Captures de l'interface d'exploration (HUD), pour comparer avant et après.
## Lancer : godot --path . -s res://tests/capture_hud.gd -- <dossier de sortie>
## Arrive sur l'étage 1, se place près d'un habitant, blesse un peu l'équipe, suit une quête,
## puis prend hud_pres_pnj.png, hud_toast.png (une notification d'objet), hud_horizon.png, journal.png
## et carte_grande.png (la grande carte et ses icônes de repères).
## Ne touche pas à la sauvegarde du joueur.
var n := 0
var P
var sortie := "user://"
var pnj_vise: Node3D = null


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	# Pas d'illustration plein écran d'arrivée sur l'étage : elle cacherait le HUD.
	P.drapeaux["vu_etage_1"] = true
	P.drapeaux["quete_remede_dabrel"] = "en_cours"
	P.drapeaux["quete_suivie"] = "remede_dabrel"
	P.pv_manquants = {"kael": 46, "sena": 70}
	P.aller(self, "res://scenes/etages/etage_1.tscn", "")


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	var h = sc.heros
	if n == 120:
		# L'habitant le plus proche qui porte un nom.
		var meilleur := INF
		for p in get_nodes_in_group("interactif"):
			if p.get("hauteur_nom") == null or float(p.hauteur_nom) <= 0.0 or str(p.invite) == "":
				continue
			var d: float = p.global_position.distance_to(h.global_position)
			if d < meilleur:
				meilleur = d
				pnj_vise = p
		if pnj_vise:
			var dir: Vector3 = (h.global_position - pnj_vise.global_position)
			dir.y = 0.0
			dir = dir.normalized() if dir.length() > 0.1 else Vector3(0, 0, 1)
			h.global_position = pnj_vise.global_position + dir * 1.6 + Vector3(0, 0.3, 0)
			print("CAPTURE : près de ", pnj_vise.nom)
	if n == 200:
		root.get_viewport().get_texture().get_image().save_png(sortie + "hud_pres_pnj.png")
	if n == 210 and ResourceLoader.exists("res://scripts/interface/hud.gd"):
		var Hud = load("res://scripts/interface/hud.gd")
		Hud.notifier(self, "Reçu : Écorce de saule × 1", "Tu détaches une lanière d'écorce, sans blesser l'arbre. Elle sent l'eau et la terre.")
		Hud.notifier(self, "Noté dans le journal : La fièvre du prisonnier")
	if n == 240:
		root.get_viewport().get_texture().get_image().save_png(sortie + "hud_toast.png")
	# Caméra basse (20°) : l'horizon et les repères lointains (s'il y a la version réglable).
	if n == 250:
		var Cam = load("res://scripts/joueur/camera_suivi.gd")
		if "inclinaison" in Cam:
			Cam.inclinaison = 20.0
	if n == 330:
		root.get_viewport().get_texture().get_image().save_png(sortie + "hud_horizon.png")
		var Cam = load("res://scripts/joueur/camera_suivi.gd")
		if "inclinaison" in Cam:
			Cam.inclinaison = 45.0
		# Le journal, onglet Quêtes, avec un peu d'historique de dialogues.
		P.drapeaux["quete_baies_pernelle"] = "finie"
		if sc.has_method("ouvrir_equipe"):
			sc.ouvrir_equipe()
	if n == 360:
		var m = null
		for x in sc.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		if m and m.has_method("_choisir_onglet"):
			m._choisir_onglet(m.ONGLETS.find("Journal"))
	if n == 400:
		root.get_viewport().get_texture().get_image().save_png(sortie + "journal.png")
		for x in sc.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				x.fermer()
	if n == 410:
		# La grande carte (touche « carte ») : icônes des lieux, passages, habitants et ennemis.
		var mm = _trouver(root, "minimap.gd")
		if mm:
			mm.grande = true
			mm._disposer()
	if n == 450:
		root.get_viewport().get_texture().get_image().save_png(sortie + "carte_grande.png")
		print("CAPTURE OK : ", sortie)
		quit()
	return false


func _trouver(noeud: Node, script: String) -> Node:
	if noeud.get_script() and str(noeud.get_script().resource_path).ends_with(script):
		return noeud
	for c in noeud.get_children():
		var r := _trouver(c, script)
		if r:
			return r
	return null
