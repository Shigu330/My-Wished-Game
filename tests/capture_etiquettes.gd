extends SceneTree
## Captures des noms flottants du monde (SUIVI P-171), dans le vrai jeu, avec la caméra du jeu : un ennemi de
## près, à distance moyenne, de loin et à 40 m ; un groupe de 4 ennemis serrés ; deux ennemis à côté d'un habitant
## (Mère Hulotte) ; les sureaux du Bois, l'enclume du hameau, le coffre et le nénuphar de l'étang ; un combat à
## 4 ennemis. Mesure les images/s, et compte les noms qui sortiraient de l'écran ou couvriraient l'invite.
## Partie de l'EMPLACEMENT 9 d'un dossier utilisateur à part (jamais celui du joueur), comme validation_export.gd.
## Lancer (fenêtre), APPDATA pointé sur un dossier dont le nom contient <bac> :
##   godot --path . -s res://tests/capture_etiquettes.gd -- --dossier=<sortie> --bac=<bac>
## S'arrête si user:// ne contient pas <bac>.

var P
var Cam
var n := 0
var t0 := 0
var i := 0
var dossier := ""
var bac := ""
var etape := "menu"
var ims: Array = []
var mesures: Array = []

const HAMEAU := "res://scenes/zones/souchebrune.tscn"
const BOIS := "res://scenes/test/scene_test.tscn"
const ETANG := "res://scenes/zones/etang.tscn"
## [nom, zone, distance (au premier ennemi, ou à l'objet visé), angle caméra, objet visé]
## Objet visé : "" premier ennemi ; "groupe" 4 ennemis posés ; "hulotte" 2 ennemis près de Mère Hulotte ;
## sinon le début du nom d'un nœud (Recoltable_…) ou d'un lieu (« Enclume »), ou « coffre ».
const VUES := [
	["bois_proche", BOIS, 4.0, 0.6, ""],
	["bois_moyen", BOIS, 12.0, 0.6, ""],
	["bois_loin", BOIS, 24.0, 0.6, ""],
	["bois_40m", BOIS, 40.0, 0.6, ""],
	["bois_groupe_4", BOIS, 6.0, 0.3, "groupe"],
	["bois_groupe_4_cote", BOIS, 6.0, 1.4, "groupe"],
	["bois_sureau", BOIS, 2.0, 2.2, "Recoltable_"],
	["hameau_hulotte_2_ennemis", HAMEAU, 5.0, 0.8, "hulotte"],
	["hameau_enclume", HAMEAU, 2.2, 0.4, "Enclume"],
	["etang_coffre", ETANG, 2.2, 0.5, "coffre"],
	["etang_nenuphar", ETANG, 7.0, 3.0, "Recoltable_etang_nenuphar"],
]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dossier="): dossier = a.substr(10)
		if a.begins_with("--bac="): bac = a.substr(6)
	DirAccess.make_dir_recursive_absolute(dossier)
	root.size = Vector2i(1280, 720)
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	if bac == "" or not ProjectSettings.globalize_path("user://").contains(bac):
		print("ETIQ : ARRÊT, user:// n'est pas le bac à sable : %s" % ProjectSettings.globalize_path("user://"))
		quit()
		return
	P.sans_sauvegarde = false
	load("res://scripts/systeme/options.gd").sans_ecriture = true
	change_scene_to_file("res://scenes/menu/menu_principal.tscn")


func _shot(nom: String) -> void:
	root.get_texture().get_image().save_png(dossier.path_join(nom + ".png"))
	print("ETIQ : capture %s" % nom)


func _zone(sc, chemin: String) -> Node3D:
	if str(sc.scene_file_path) == chemin:
		return sc
	for z in sc.find_children("*", "Node3D", true, false):
		if str(z.scene_file_path) == chemin:
			return z
	return null


## Le premier ennemi de la zone qui a une étiquette, le plus proche de son centre.
func _ennemi(zone: Node3D) -> Node3D:
	var meilleur: Node3D = null
	for e in get_nodes_in_group("etiquettes_monstres"):
		var c := (e as Node).get_parent() as Node3D
		if c == null or not zone.is_ancestor_of(c) or c.has_meta("essai_etiquettes"):
			continue
		if meilleur == null or c.position.length() < meilleur.position.length():
			meilleur = c
	return meilleur


## Un objet de la zone : le premier coffre, ou le premier nœud dont le nom (de nœud ou de lieu) commence par « debut ».
func _objet(zone: Node3D, debut: String) -> Node3D:
	for c in zone.find_children("*", "Node3D", true, false):
		if debut == "coffre":
			if c.has_meta("coffre"):
				return c
		elif str(c.name).begins_with(debut) or (c.get("se_tourne") == false and str(c.get("nom")).begins_with(debut)):
			return c
	return null


## Compte les noms affichés qui sortent de l'écran ou couvrent l'invite d'action.
func _hors_cadre(vue: String) -> void:
	var cam := root.get_camera_3d()
	if cam == null:
		return
	var ecran := Rect2(Vector2.ZERO, Vector2(root.size))
	var invites: Array = []
	for c in get_nodes_in_group("invite_action"):
		if (c as Control).is_visible_in_tree():
			invites.append((c as Control).get_global_rect())
	var E = load("res://scripts/monde/etiquettes_monstres.gd")
	var dehors: Array = []
	var sur_invite := 0
	var nb := 0
	for gr in ["etiquettes_monstres", "etiquettes_objets"]:
		for l in get_nodes_in_group(gr):
			var e := l as Label3D
			if not e.is_visible_in_tree() or cam.is_position_behind(e.global_position):
				continue
			if gr == "etiquettes_objets" and not E.objet_affiche_a(e, cam.global_position.distance_to(e.global_position)):
				continue
			var r: Rect2 = E.rect_ecran(cam, e, e.offset)
			if not ecran.intersects(r):
				continue  # hors du champ de la caméra : rien d'affiché
			nb += 1
			if not ecran.encloses(r):
				dehors.append(e.text)
			if invites.any(func(x): return x.intersects(r)):
				sur_invite += 1
	print("ETIQ : cadre %s %s" % [vue, JSON.stringify({"noms_a_l_ecran": nb, "coupes_par_le_bord": dehors, "sur_l_invite": sur_invite, "invite_visible": not invites.is_empty()})])


func _poser_groupe(zone: Node3D, centre: Vector3, groupes: Array) -> void:
	for k in groupes.size():
		var p := centre + Vector3(1.3 * (k % 2) - 0.6, 0.0, 1.1 * (k / 2) - 0.5)
		zone._ajouter_ennemi("essai_etiq_%d_%d" % [n, k], p, str(groupes[k]))
	for c in zone.get_children():
		if str(c.get_meta("id_ennemi", "")).begins_with("essai_etiq_"):
			c.set_meta("essai_etiquettes", true)
			var r = c.get_meta("ronde", null)
			if r is Tween:
				(r as Tween).kill()


func _mesurer(nom: String) -> void:
	var fps := 0.0
	var pire := 0.0
	for d in ims:
		fps += 1.0 / d
		pire = maxf(pire, d)
	var m := {"vue": nom, "ips": snappedf(fps / maxf(1, ims.size()), 1), "pire_ms": snappedf(pire * 1000.0, 0.1),
		"etiquettes": get_nodes_in_group("etiquettes_monstres").size()}
	mesures.append(m)
	print("ETIQ : mesure %s" % JSON.stringify(m))


func _process(d: float) -> bool:
	n += 1
	if n > 40000:
		print("ETIQ : délai dépassé (%s)" % etape)
		quit()
		return false
	var sc = current_scene
	match etape:
		"menu":
			if n == 180:
				P.continuer(self, 9)
				etape = "arrivee"
				t0 = n
		"arrivee":
			if n - t0 == 400:
				if P.emplacement != 9:
					print("ETIQ : ARRÊT, emplacement %d" % P.emplacement)
					quit()
					return false
				P.sans_rencontres = true
				P.aller(self, VUES[0][1], "")
				etape = "vues"
				t0 = n
		"vues":
			if sc == null or sc.get("heros") == null:
				return false
			var zone := _zone(sc, VUES[i][1])
			if zone == null:
				return false
			var t := n - t0
			var dist: float = VUES[i][2]
			var ang: float = VUES[i][3]
			if t == 90:
				sc.heros.bloque = true
				var cible := Vector3.ZERO
				var quoi: String = VUES[i][4]
				if quoi == "":
					var e := _ennemi(zone)
					if e == null:
						print("ETIQ : aucun ennemi étiqueté dans %s" % VUES[i][1])
						cible = zone.global_position
					else:
						cible = e.global_position
						print("ETIQ : %s → %s" % [VUES[i][0], (e.get_node("NomNiveau") as Label3D).text])
				elif quoi == "groupe":
					if i == 0 or VUES[i - 1][4] != "groupe":
						var c0: Vector3 = zone.global_transform.affine_inverse() * sc.heros.global_position
						_poser_groupe(zone, c0 + Vector3(0, 0, -6.0), ["patrouille_imperiale", "faune_loups", "renard_sauvage", "sangliers_sauvages"])
					var essais: Array = zone.get_children().filter(func(c): return c.has_meta("essai_etiquettes"))
					cible = essais[0].global_position if not essais.is_empty() else sc.heros.global_position
				elif quoi == "hulotte":
					# Deux ennemis à côté de Mère Hulotte.
					cible = zone.global_transform * Vector3(-0.2, 0.0, 1.7)
					var loc: Vector3 = zone.global_transform.affine_inverse() * cible
					_poser_groupe(zone, loc + Vector3(1.2, 0.0, 0.4), ["patrouille_imperiale", "ronde_poste"])
				else:
					var o := _objet(zone, quoi)
					if o == null:
						print("ETIQ : %s introuvable dans %s" % [quoi, VUES[i][1]])
						cible = zone.global_position
					else:
						cible = o.global_position
						var l := o.get_node_or_null("NomObjet") as Label3D
						print("ETIQ : %s → %s" % [VUES[i][0], l.text if l else str(o.get("nom"))])
				var ecart := Vector3(sin(ang), 0.0, cos(ang)) * dist
				sc.heros.global_position = cible + ecart + Vector3(0, 0.3, 0)
				Cam.inclinaison = 16.0
				Cam.angle = atan2(ecart.x, ecart.z)
				ims.clear()
			if t == 200:
				sc.heros.bloque = false  # l'invite d'action s'affiche près d'un objet (on vérifie qu'aucun nom ne la couvre)
			if t > 90 and t <= 330:
				ims.append(maxf(d, 0.0001))
			if t == 330:
				_shot("%02d_%s" % [i + 1, VUES[i][0]])
				_mesurer(VUES[i][0])
				_hors_cadre(VUES[i][0])
				print("ETIQ : lieu %s : héros à %s, tronçon « %s », cartouche « %s »" % [VUES[i][0], str(sc.heros.global_position.snapped(Vector3.ONE * 0.1)),
					str(sc.get("troncon_actuel")), sc.nom_lieu() if sc.has_method("nom_lieu") else ""])
				i += 1
				if i >= VUES.size():
					var D = load("res://scripts/systeme/donnees.gd")
					# Autour du niveau de l'équipe de l'emplacement 9 (22-23) : les quatre couleurs d'écart, et pas de fuite.
					var nv := maxi(4, load("res://scripts/combat/rencontres.gd").niveau_equipe())
					D.ajouter("groupes", "groupes", "essai_etiquettes", {"nom": "Meute d'essai", "menace": "severe", "max": 4, "niveau_fixe": true,
						"ennemis": [{"animal": "loup_gris", "niveau": nv + 7}, {"animal": "loup_gris", "niveau": nv + 3}, {"animal": "sanglier", "niveau": nv}, {"animal": "renard_roux", "niveau": nv - 3}]})
					P.lancer_combat(self, HAMEAU, Vector3.ZERO, "loup_gris", "essai_etiquettes")
					etape = "combat"
					t0 = n
				elif VUES[i][1] == VUES[i - 1][1]:
					t0 = n - 60
				else:
					P.aller(self, VUES[i][1], "")
					t0 = n
		"combat":
			var t := n - t0
			if t == 480:
				_shot("%02d_combat_ennemis" % (VUES.size() + 1))
			if t == 700:
				_shot("%02d_combat_suite" % (VUES.size() + 2))
				var f := FileAccess.open(dossier.path_join("mesures.json"), FileAccess.WRITE)
				f.store_string(JSON.stringify(mesures, "\t"))
				f.close()
				print("ETIQ : FINI")
				quit()
	return false
