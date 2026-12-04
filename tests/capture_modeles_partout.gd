extends SceneTree
## Captures des modèles Meshy partout (SUIVI P-173), dans le vrai jeu : le hameau en grand,
## le coffre et l'étagère du Foyer, les torches de la place, l'enclume ; les barrières et le coffre de la route
## (fermé, ouvert, de côté) ; la cage, la palissade, la bannière et le feu du Poste ; le feu de camp de la Montée ;
## le coffre de l'étang. Mesure les images/s.
## Partie de l'EMPLACEMENT 9 d'un dossier utilisateur à part (jamais celui du joueur), comme validation_export.gd.
## Lancer (fenêtre, modèles Meshy présents), APPDATA pointé sur un dossier dont le nom contient <bac> :
##   godot --path . -s res://tests/capture_modeles_partout.gd -- --dossier=<sortie> --bac=<bac>
## S'arrête si user:// ne contient pas <bac>.

var P
var n := 0
var t0 := 0
var i := 0
var dossier := ""
var bac := ""
var etape := "menu"
var ims: Array = []
var mesures: Array = []
var cam: Camera3D = null

const HAMEAU := "res://scenes/zones/souchebrune.tscn"
const ROUTE := "res://scenes/zones/route.tscn"
const CLAIRIERE := "res://scenes/zones/clairiere.tscn"
const POSTE := "res://scenes/zones/poste.tscn"
const MONTEE := "res://scenes/zones/montee.tscn"
const ETANG := "res://scenes/zones/etang.tscn"
## [nom, zone, distance à l'objet visé, angle caméra, objet visé, inclinaison caméra, coffre « ouvert »/« ferme »/""]
## Objet visé : "" centre de la zone ; « coffre » le premier coffre ; « modele:<clé> » le premier modèle du catalogue de
## cette clé ; sinon le début du nom d'un lieu (« Enclume », « Coffre du Foyer »…).
## La vue est prise par une caméra posée à part, qui vise l'objet ; le héros est caché et mis à côté.
const VUES := [
	["hameau_large", HAMEAU, 22.0, 0.7, "", 32.0, ""],
	["hameau_coffre_foyer", HAMEAU, 2.8, 0.5, "Coffre du Foyer", 24.0, "ferme"],
	["hameau_coffre_foyer_ouvert", HAMEAU, 2.4, 0.2, "Coffre du Foyer", 38.0, "ouvert"],
	["hameau_etagere_reliques", HAMEAU, 3.4, 0.3, "Étagère des Reliques", 12.0, ""],
	["hameau_torche", HAMEAU, 4.0, 0.9, "modele:torche", 12.0, ""],
	["hameau_enclume", HAMEAU, 2.6, 0.4, "Enclume", 20.0, ""],
	["route_barrieres", ROUTE, 8.0, 0.6, "modele:barriere", 18.0, ""],
	["route_coffre_ferme", ROUTE, 2.4, 0.4, "coffre", 24.0, "ferme"],
	["route_coffre_ouvert", ROUTE, 2.2, 0.4, "coffre", 40.0, "ouvert"],
	["route_coffre_ouvert_cote", ROUTE, 2.6, 1.6, "coffre", 22.0, "ouvert"],
	["clairiere_coffre", CLAIRIERE, 2.6, 2.4, "coffre", 24.0, "ferme"],
	["poste_cage", POSTE, 4.5, 0.5, "modele:cage", 16.0, ""],
	["poste_cage_2", POSTE, 4.5, 2.8, "modele:cage", 24.0, ""],
	["poste_palissade", POSTE, 26.0, 0.4, "", 34.0, ""],
	["poste_banniere", POSTE, 7.0, 0.9, "modele:banniere", 12.0, ""],
	["poste_feu", POSTE, 3.2, 2.0, "modele:feu", 26.0, ""],
	["montee_feu_de_camp", MONTEE, 3.2, 0.6, "Feu de camp", 26.0, ""],
	["etang_coffre_ferme", ETANG, 2.4, 0.5, "coffre", 24.0, "ferme"],
	["etang_coffre_ouvert", ETANG, 2.2, 2.2, "coffre", 40.0, "ouvert"],
]

func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dossier="): dossier = a.substr(10)
		if a.begins_with("--bac="): bac = a.substr(6)
	DirAccess.make_dir_recursive_absolute(dossier)
	root.size = Vector2i(1280, 720)
	P = load("res://scripts/systeme/partie.gd")
	if bac == "" or not ProjectSettings.globalize_path("user://").contains(bac):
		print("MODELES : ARRÊT, user:// n'est pas le bac à sable : %s" % ProjectSettings.globalize_path("user://"))
		quit()
		return
	P.sans_sauvegarde = false
	load("res://scripts/systeme/options.gd").sans_ecriture = true
	change_scene_to_file("res://scenes/menu/menu_principal.tscn")


func _shot(nom: String) -> void:
	root.get_texture().get_image().save_png(dossier.path_join(nom + ".png"))
	print("MODELES : capture %s" % nom)


func _zone(sc, chemin: String) -> Node3D:
	if str(sc.scene_file_path) == chemin:
		return sc
	for z in sc.find_children("*", "Node3D", true, false):
		if str(z.scene_file_path) == chemin:
			return z
	return null


## Un objet de la zone : le premier coffre, ou le premier nœud dont le nom (de nœud ou de lieu) commence par « debut ».
func _objet(zone: Node3D, debut: String) -> Node3D:
	for c in zone.find_children("*", "Node3D", true, false):
		if debut == "coffre":
			if c.has_meta("coffre"):
				return c
		elif debut.begins_with("modele:"):
			if c.has_meta("modele") and str(c.get_meta("modele")) == debut.substr(7):
				return c
		elif str(c.name).begins_with(debut) or (c.get("se_tourne") == false and str(c.get("nom")).begins_with(debut)):
			return c
	return null


func _mesurer(nom: String) -> void:
	var fps := 0.0
	var pire := 0.0
	for d in ims:
		fps += 1.0 / d
		pire = maxf(pire, d)
	var m := {"vue": nom, "ips": snappedf(fps / maxf(1, ims.size()), 1), "pire_ms": snappedf(pire * 1000.0, 0.1)}
	mesures.append(m)
	print("MODELES : mesure %s" % JSON.stringify(m))


func _process(d: float) -> bool:
	n += 1
	if n > 40000:
		print("MODELES : délai dépassé (%s)" % etape)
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
					print("MODELES : ARRÊT, emplacement %d" % P.emplacement)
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
			if t == 90:
				sc.heros.bloque = true
				var quoi: String = VUES[i][4]
				var cible := zone.global_position
				if quoi != "":
					var o := _objet(zone, quoi)
					if o == null:
						print("MODELES : %s introuvable dans %s" % [quoi, VUES[i][1]])
					else:
						cible = o.global_position
						# Le couvercle d'un coffre : ouvert ou fermé pour la vue.
						# Chaque palier de distance du modèle a sa propre charnière : on les tourne toutes
						# (P-212 : seule la première l'était, le coffre de la route restait fermé à l'image).
						var charnieres := o.find_children("Charniere", "", true, false)
						var ch: Node3D = charnieres[0] if not charnieres.is_empty() else null
						for c in charnieres:
							if VUES[i][6] != "":
								(c as Node3D).rotation.x = -1.9 if VUES[i][6] == "ouvert" else 0.0
						print("MODELES : %s → %s (%s)" % [VUES[i][0], str(o.name), "charnière" if ch else "sans charnière"])
				var ang: float = VUES[i][3]
				var dist := float(VUES[i][2])
				var incl := deg_to_rad(float(VUES[i][5]))
				# P-210/P-212 : un coffre de terrain est au fond de sa niche de pierre (dalle à 2 m, obstacle
				# devant). Vu sous un angle fixe du monde, la caméra entrait dans les murs. On le regarde par
				# l'ouverture, dans son axe, assez bas pour passer sous la dalle ; ouvert, l'obstacle est levé.
				var o_niche := _objet(zone, quoi) if quoi == "coffre" else null
				if o_niche and str(o_niche.get_meta("coffre", "")).begins_with("terrain_"):
					# La vue « de côté » reste dans l'ouverture : un léger biais, plus bas.
					var cote: bool = str(VUES[i][0]).ends_with("_cote")
					ang = o_niche.global_rotation.y + (0.35 if cote else 0.0)
					dist = 3.4
					incl = deg_to_rad(18.0 if cote else 30.0)
					var devant: Vector3 = o_niche.global_position + o_niche.global_transform.basis.z * 1.35
					for x in zone.get_children():
						if x is StaticBody3D and x != o_niche and (x as Node3D).global_position.distance_to(devant) < 0.3:
							(x as Node3D).visible = VUES[i][6] != "ouvert"
				var vise := cible + Vector3(0, 0.5 if dist < 10.0 else 0.0, 0)
				# Le héros reste près (pour que le lieu reste chargé) mais caché, derrière la caméra.
				sc.heros.global_position = cible + Vector3(sin(ang), 0.0, cos(ang)) * (dist + 2.0) + Vector3(0, 0.3, 0)
				sc.heros.visible = false
				if cam == null or not is_instance_valid(cam):
					cam = Camera3D.new()
					cam.fov = 60.0
				if cam.get_parent() != sc:
					if cam.get_parent():
						cam.get_parent().remove_child(cam)
					sc.add_child(cam)
				cam.global_position = vise + Vector3(sin(ang) * cos(incl), sin(incl), cos(ang) * cos(incl)) * dist
				cam.look_at(vise)
				cam.make_current()
				ims.clear()
			if t > 90 and t <= 330:
				ims.append(maxf(d, 0.0001))
			if t == 330:
				_shot("%02d_%s" % [i + 1, VUES[i][0]])
				_mesurer(VUES[i][0])
				i += 1
				if i >= VUES.size():
					var f := FileAccess.open(dossier.path_join("mesures.json"), FileAccess.WRITE)
					f.store_string(JSON.stringify(mesures, "	"))
					f.close()
					print("MODELES : FINI")
					quit()
				elif VUES[i][1] == VUES[i - 1][1]:
					t0 = n - 60
				else:
					P.aller(self, VUES[i][1], "")
					t0 = n
	return false
