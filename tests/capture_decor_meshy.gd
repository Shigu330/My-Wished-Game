extends SceneTree
## Captures du décor Meshy posé en jeu (moulin, tronc creux, kiosque, auberge, clocher) : pour chaque vue,
## on charge la zone, on place le héros devant le bâtiment et la caméra le regarde.
## Lancer : godot --path . -s res://tests/capture_decor_meshy.gd -- <dossier de sortie> [noms,séparés]
## Prend decor_<nom>.png. Ne touche ni à la sauvegarde ni aux options. Sans les fichiers Meshy, on voit
## le modèle de repli du catalogue.
var n := 0
var P
var Cam
var sortie := "user://"
var i := 0
var t0 := 0
## [nom, zone, bâtiment visé, place du héros par rapport à lui] (coordonnées de la zone). La caméra suit
## le héros de dos et regarde le bâtiment. Le bâtiment visé peut être un nom de modèle : celui que
## Zone._modele_ajuste a posé (méta « habille ») ; absent (repli sans le fichier Meshy), on vise le centre.
## La table habillée (é19) se voit dans « refuge_table ».
const VUES := [
	# Lots 1 à 4 (validation pilotée) : Tobie à son poste de bûcheron, après 15 s pour qu'il y joue son geste.
	# Lot 5a (03/12) : grands décors Meshy là où le jeu les pose.
	["l5a_scierie", "res://scenes/zones/souchebrune.tscn", Vector3(18.0, 0.0, 2.0), Vector3(-9.0, 0.0, 5.0)],
	["l5a_scierie_cour", "res://scenes/zones/souchebrune.tscn", Vector3(13.0, 0.0, 1.0), Vector3(-5.0, 0.0, -4.0)],
	["l5a_poulailler", "res://scenes/zones/souchebrune.tscn", Vector3(17.0, 0.0, 17.0), Vector3(-7.0, 0.0, -5.0)],
	["l5a_maison_faite", "res://scenes/zones/faite_village.tscn", Vector3(0.0, 0.0, -11.0), Vector3(4.0, 0.0, 9.0)],
	["l5a_maison_mareuil", "res://scenes/zones/mareuil.tscn", Vector3(-8.0, 0.0, 16.0), Vector3(3.0, 0.0, -9.0)],
	["l5a_gravats_refuge", "res://scenes/zones/fracture_refuge.tscn", Vector3(-17.0, 0.0, -10.0), Vector3(5.0, 0.0, 6.0)],
	["l5a_piliers_bobines", "res://scenes/zones/sauvage/etage_6_bobines.tscn", Vector3(0.0, 0.0, 0.0), Vector3(0.0, 0.0, 14.0)],
	# Lot 5b (03/12) : feu de la place, faune posée par la disposition (règle 7), nature du bois.
	["l5b_foyer", "res://scenes/zones/souchebrune.tscn", Vector3(-0.7, 0.0, -1.3), Vector3(4.5, 0.0, 1.0)],
	["l5b_biches_est", "res://scenes/zones/clairiere.tscn", Vector3(11.0, 0.0, -7.0), Vector3(-5.0, 0.0, 4.0)],
	["l5b_biche_ouest", "res://scenes/zones/clairiere.tscn", Vector3(-12.0, 0.0, 9.0), Vector3(5.0, 0.0, -3.0)],
	["l5b_lapins_lisiere", "res://scenes/zones/clairiere.tscn", Vector3(-7.0, 0.0, -15.0), Vector3(3.0, 0.0, 3.0)],
	["l5b_lapins_pre", "res://scenes/zones/etang.tscn", Vector3(-15.5, 0.0, -15.5), Vector3(2.5, 0.0, 2.5)],
	["l5b_lapins_talus", "res://scenes/zones/route.tscn", Vector3(11.0, 0.0, -11.0), Vector3(-3.0, 0.0, 3.0)],
	["l5b_biche_bois", "res://scenes/test/scene_test.tscn", Vector3(-13.7, 0.0, 1.2), Vector3(3.5, 0.0, 2.5)],
	# Textures du sol et de la paroi (03/12) : la paroi de la tour vue de près, derrière l'étang.
	["paroi_etang", "res://scenes/zones/etang.tscn", Vector3(0.0, 0.0, 44.0), Vector3(0.0, 0.0, -16.0)],
	["paroi_clairiere", "res://scenes/zones/clairiere.tscn", Vector3(-8.0, 0.0, 47.0), Vector3(0.0, 0.0, -20.0)],
	["tobie_poste", "res://scenes/zones/souchebrune.tscn", Vector3(7.7, 0.0, 2.4), Vector3(-3.5, 0.0, 4.5), 900],
	# P-154 lot 4 : stock des forges (KayKit), coulée de lave animée, table du refuge, cristaux des galeries.
	["forges_stock", "res://scenes/zones/fournaises_forges.tscn", Vector3(12.0, 0.0, -0.5), Vector3(-1.0, 0.0, 8.0)],
	["forges_coulee", "res://scenes/zones/fournaises_forges.tscn", Vector3(-10.0, 0.0, 11.0), Vector3(6.0, 0.0, -5.0)],
	["refuge_table", "res://scenes/zones/fracture_refuge.tscn", Vector3(-8.0, 0.0, -4.6), Vector3(5.0, 0.0, 4.0)],
	["galeries_cristaux", "res://scenes/zones/fracture_galeries.tscn", Vector3(0.0, 0.0, 0.0), Vector3(6.0, 0.0, 6.0)],
	["moulin", "res://scenes/zones/etang.tscn", Vector3(-9.3, 0.0, 14.2), Vector3(8.0, 0.0, -6.0)],
	["moulin_dos", "res://scenes/zones/etang.tscn", Vector3(-9.3, 0.0, 14.2), Vector3(-6.0, 0.0, 6.0)],
	["tronc_creux", "res://scenes/zones/souchebrune.tscn", Vector3(-12.0, 0.0, -9.0), Vector3(6.0, 0.0, 5.0)],
	["auberge_hameau", "res://scenes/zones/souchebrune.tscn", Vector3(0.0, 0.0, 14.0), Vector3(0.0, 0.0, -9.0)],
	["kiosque", "res://scenes/zones/faite_village.tscn", Vector3(1.5, 0.0, -3.5), Vector3(5.0, 0.0, 4.0)],
	["auberge_faite", "res://scenes/zones/faite_village.tscn", Vector3(7.0, 0.0, -14.0), Vector3(0.0, 0.0, 9.0)],
	["clocher", "res://scenes/zones/vents_veilleurs.tscn", Vector3(3.0, 0.0, -6.0), Vector3(7.0, 0.0, 7.0)],
	["maison_souche", "res://scenes/zones/souchebrune.tscn", Vector3(-11.0, 0.0, 6.0), Vector3(6.0, 0.0, -3.0)],
	["maison_pierre", "res://scenes/zones/souchebrune.tscn", Vector3(11.0, 0.0, 7.0), Vector3(-6.0, 0.0, -3.0)],
	["caserne", "res://scenes/zones/faite_qg.tscn", Vector3(-2.0, 0.0, -22.0), Vector3(0.0, 0.0, 9.0)],
	["caserne_biais", "res://scenes/zones/faite_qg.tscn", Vector3(-2.0, 0.0, -22.0), Vector3(-7.0, 0.0, 7.0)],
	["ecurie", "res://scenes/zones/faite_enclos.tscn", Vector3(20.0, 0.0, -16.0), Vector3(0.0, 0.0, 9.0)],
	["ecurie_biais", "res://scenes/zones/faite_enclos.tscn", Vector3(20.0, 0.0, -16.0), Vector3(-7.0, 0.0, 6.0)],
	["tentes_enclos", "res://scenes/zones/faite_enclos.tscn", Vector3(0.2, 0.0, -14.5), Vector3(0.0, 0.0, 8.0)],
	["tentes_poste", "res://scenes/zones/poste.tscn", Vector3(0.0, 0.0, -4.0), Vector3(0.0, 0.0, 10.0)],
	["puits_hameau", "res://scenes/zones/souchebrune.tscn", Vector3(-3.0, 0.0, -2.6), Vector3(4.0, 0.0, 5.0)],
	["puits_faite", "res://scenes/zones/faite_village.tscn", Vector3(10.0, 0.0, -1.0), Vector3(4.0, 0.0, 5.0)],
	["etal_faite", "res://scenes/zones/faite_village.tscn", Vector3(14.0, 0.0, -5.5), Vector3(-2.0, 0.0, 5.5)],
	["etal_hameau", "res://scenes/zones/souchebrune.tscn", Vector3(5.4, 0.0, -3.8), Vector3(-4.0, 0.0, 4.0)],
	["charrette_hameau", "res://scenes/zones/souchebrune.tscn", Vector3(-7.5, 0.0, -2.0), Vector3(6.0, 0.0, 1.5)],
	["charrette_route", "res://scenes/zones/route.tscn", Vector3(-4.2, 0.0, 7.2), Vector3(4.0, 0.0, 4.0)],
	["barque_mareuil", "res://scenes/zones/mareuil.tscn", Vector3(-15.0, 0.0, -17.2), Vector3(7.0, 0.0, 0.0)],
	["barque_gouffre", "res://scenes/zones/gouffre.tscn", Vector3(20.5, 0.0, 15.5), Vector3(5.0, 0.0, -2.0)],
	["barque_nid", "res://scenes/zones/vents_nid.tscn", Vector3(21.0, 0.0, 22.0), Vector3(-7.0, 0.0, -1.0)],
	["torches_poste", "res://scenes/zones/poste.tscn", Vector3(0.0, 0.0, 4.6), Vector3(0.0, 0.0, 6.0)],
	["tonneaux_poste", "res://scenes/zones/poste.tscn", Vector3(-7.6, 0.0, -5.0), Vector3(3.0, 0.0, 4.0)],
	["bastien_route", "res://scenes/zones/route.tscn", Vector3(-3.2, 0.0, 7.0), Vector3(4.5, 0.0, -2.5)],
	["bancs_hameau", "res://scenes/zones/souchebrune.tscn", Vector3(0.0, 0.0, 3.6), Vector3(0.0, 0.0, 6.0)],
	["bancs_refuge", "res://scenes/zones/fracture_refuge.tscn", Vector3(-6.0, 0.0, -1.0), Vector3(0.0, 0.0, 7.0)],
	["barrieres_village", "res://scenes/zones/faite_village.tscn", Vector3(22.0, 0.0, -4.0), Vector3(0.0, 0.0, -7.0)],
	["charrette_caravane", "res://scenes/zones/route.tscn", Vector3(2.2, 0.0, 12.6), Vector3(4.0, 0.0, -4.0)],
	# é19 (05/12, P-240) : modèles Meshy du lot de la nuit, là où le jeu les pose (sans eux, on voit la forme simple).
	["e19_porte_chaines", "res://scenes/zones/poste.tscn", Vector3(-17.3, 0.0, 24.1), Vector3(6.3, 0.0, -2.9)],
	["e19_porte_biais", "res://scenes/zones/poste.tscn", Vector3(-17.3, 0.0, 24.1), Vector3(3.0, 0.0, -6.0)],
	["e19_pilier_palier", "res://scenes/zones/montee.tscn", Vector3(-14.0, 0.0, -13.0), Vector3(7.0, 0.0, 7.0)],
	["e19_rideau_noeuds", "res://scenes/zones/montee.tscn", Vector3(-9.1, 4.0, -13.0), Vector3(-4.5, 0.0, 2.0)],
	["e19_oeil_seve", "res://scenes/zones/montee.tscn", Vector3(10.0, 8.0, -8.4), Vector3(0.0, 0.0, -4.5)],
	["e19_escalier", "res://scenes/zones/montee.tscn", Vector3(-9.0, 12.0, 12.0), Vector3(5.0, 0.0, -3.4)],
	["e19_gue_nenuphar", "res://scenes/zones/etang.tscn", Vector3(2.0, 0.0, 1.0), Vector3(6.0, 0.0, -6.0)],
	["e19_roseaux", "res://scenes/zones/etang.tscn", Vector3(13.0, 0.0, 6.0), Vector3(3.0, 0.0, -6.0)],
	["e19_racine_sceau", "res://scenes/zones/etang.tscn", Vector3(19.0, 0.0, 19.0), Vector3(-9.0, 0.0, 0.0)],
	["e19_racine_dos", "res://scenes/zones/etang.tscn", Vector3(19.0, 0.0, 19.0), Vector3(-5.0, 0.0, -8.0)],
	["e19_sanctuaire", "res://scenes/zones/souchebrune.tscn", Vector3(0.0, 0.0, -14.0), Vector3(0.0, 0.0, 7.0)],
	["e19_cristal_socle", "res://scenes/zones/souchebrune.tscn", Vector3(4.5, 0.0, -12.0), Vector3(5.0, 0.0, 4.0)],
	["e19_panneau", "res://scenes/zones/souchebrune.tscn", Vector3(-24.0, 0.0, 3.0), Vector3(1.0, 0.0, -5.0)],
	# Le tableau de chasse est posé sur une place libre près de l'enclume : la vue le cherche par son nom (« habillé »).
	["e19_tableau_chasse", "res://scenes/zones/faite_village.tscn", "tableau_chasse", Vector3(0.0, 0.0, 5.0)],
	["e19_sureau", "res://scenes/test/scene_test.tscn", Vector3(-5.5, 0.0, 6.0), Vector3(3.0, 0.0, 3.0)],
]
var vues: Array = VUES.duplicate()
const Aide := preload("res://tests/aide_capture.gd")
const Pas := preload("res://scripts/monde/pas.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		var noms := args[1].split(",")
		vues = VUES.filter(func(v): return str(v[0]) in noms)
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	for k in range(1, 8):
		P.drapeaux["vu_etage_%d" % k] = true
	_aller()


func _aller() -> void:
	t0 = n
	P.aller(self, vues[i][1], "")


## P-212 : à l'écart prévu, la caméra (8,4 m derrière le héros, 3 m plus haut) était parfois dans un
## feuillage ou derrière un arbre. On essaie l'écart prévu, tourné et rapproché, et on garde la vue la moins
## gênée (solides et arbres sur la ligne de vue, héros sur une place libre) ; à égalité, la plus proche du plan.
func _ecart_degage(sc: Node3D, zone: Node3D, vise: Vector3, ecart: Vector3) -> Vector3:
	var monde: World3D = sc.get_world_3d()
	var ex: Array[RID] = [(sc.heros as CollisionObject3D).get_rid()]
	var cible: Vector3 = zone.global_transform * vise + Vector3(0.0, 1.5, 0.0)
	var meilleur := ecart
	var score_min := INF
	for echelle in [1.0, 0.8]:
		for tour in [0.0, 25.0, -25.0, 50.0, -50.0, 75.0, -75.0]:
			var e: Vector3 = ecart.rotated(Vector3.UP, deg_to_rad(tour)) * echelle
			var pied: Vector3 = zone.global_transform * (vise + e)
			var dos := e.normalized()
			var oeil: Vector3 = pied + dos * 8.4 + Vector3(0.0, 3.0, 0.0)
			var score := float(Aide.gene(monde, sc.get_tree(), oeil, cible, ex)) * 2.0
			if Pas.dans_un_solide(monde, Aide.sol(monde, pied, ex), Pas.RAYON, ex):
				score += 3.0
			if not Aide.a_du_sol(monde, pied, ex):
				score += 100.0  # hors de la tour (derrière la paroi) : jamais
			score += absf(tour) / 100.0 + (0.0 if echelle == 1.0 else 0.2)
			if score < score_min:
				score_min = score
				meilleur = e
	if not meilleur.is_equal_approx(ecart):
		print("DECOR %s : écart %s au lieu de %s (vue dégagée)" % [vues[i][0], str(meilleur.snapped(Vector3(0.1, 0.1, 0.1))), str(ecart)])
	return meilleur


## Le point visé par une vue : une position, ou le modèle de ce nom posé par Zone._modele_ajuste.
func _vise(zone: Node3D, v) -> Vector3:
	if v is Vector3:
		return v
	for c in zone.find_children("*", "Node3D", true, false):
		if str(c.get_meta("habille", "")) == str(v):
			var p: Vector3 = zone.global_transform.affine_inverse() * (c as Node3D).global_position
			return Vector3(p.x, 0.0, p.z)
	print("DECOR %s : modèle « %s » absent (repli), vue au centre de la zone" % [vues[i][0], str(v)])
	return Vector3.ZERO


## Pose le héros sur le premier sol sous « p » (de 2 m au-dessus à 3 m en dessous), sans chercher ailleurs.
func _poser_en_hauteur(h: CharacterBody3D, p: Vector3) -> void:
	var q := PhysicsRayQueryParameters3D.create(p + Vector3(0.0, 2.0, 0.0), p - Vector3(0.0, 3.0, 0.0))
	q.exclude = [h.get_rid()]
	var r := h.get_world_3d().direct_space_state.intersect_ray(q)
	h.global_position = (r.position if not r.is_empty() else p) + Vector3(0.0, 0.05, 0.0)
	h.velocity = Vector3.ZERO


func _process(_d: float) -> bool:
	n += 1
	if n > 6000:
		print("CAPTURE DECOR : délai dépassé à la vue ", i)
		quit()
		return false
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	# Les zones sont des tronçons d'un étage : on cherche la zone chargée pour placer le héros chez elle.
	var zone: Node3D = sc if str(sc.scene_file_path) == vues[i][1] else null
	if zone == null:
		for z in sc.find_children("*", "Node3D", true, false):
			if str(z.scene_file_path) == vues[i][1]:
				zone = z
				break
	if zone == null:
		return false
	var t := n - t0
	if t == 60:
		var vise := _vise(zone, vues[i][2])
		var ecart: Vector3 = vues[i][3]
		if vise.y > 0.5:
			# é19 : une vue en hauteur (paliers de la Montée). Aide.sol passe à travers les corps hauts (pris pour des
			# toits) : on pose le héros sur ce qui est juste sous sa place, à la hauteur donnée.
			_poser_en_hauteur(sc.heros, zone.global_transform * (vise + ecart))
		else:
			ecart = _ecart_degage(sc, zone, vise, vues[i][3])
			Aide.poser_heros(sc.heros, zone.global_transform * (vise + ecart), 0.8)
		Cam.inclinaison = 18.0
		Cam.angle = atan2(ecart.x, ecart.z)
	# 5e champ facultatif d'une vue : attente en images avant la capture (un habitant qui rejoint son poste).
	if t == (int(vues[i][4]) if vues[i].size() > 4 else 200):
		root.get_viewport().get_texture().get_image().save_png(sortie + "decor_%s.png" % vues[i][0])
		i += 1
		if i >= vues.size() or n > 6000:
			print("CAPTURE DECOR OK : ", sortie)
			quit()
		elif vues[i][1] == vues[i - 1][1]:
			t0 = n - 30
		else:
			_aller()
	return false
