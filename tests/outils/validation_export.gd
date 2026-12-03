extends SceneTree
## Validation d'un export, dans l'exe lui-même (03/12 ; versée au dépôt avec P-161). Partie de l'EMPLACEMENT 9 d'un
## dossier utilisateur à part (jamais celui du joueur) : menu → Continuer(9), puis des vues avec la caméra du jeu
## (hameau, clairière, étang, Forges). À chaque vue : images/s, triangles et mémoire vidéo.
## P-161 : la mesure part de l'ARRIVÉE du héros (avant : 0,5 s après, ce qui cachait un pic de 140 ms à la
## première vue d'un lieu), et chaque image de plus de 100 ms est listée à part (« pics_100ms » : [image, ms]).
## Lancer (fenêtre), avec APPDATA pointé sur un dossier à part dont le nom contient <bac> :
##   godot --main-pack <exe> -s validation_export.gd -- --dossier=<sortie> --bac=<bac>
## depuis un dossier vide où l'on a copié ce fichier (l'exe n'emporte pas tests/), ou
##   godot --path . -s res://tests/outils/validation_export.gd -- … depuis le dépôt.
## S'arrête si user:// ne contient pas <bac>.

var P
var Cam
var n := 0
var t0 := 0
var i := 0
var dossier := ""
var bac := ""
var etape := "menu"
var mesures: Array = []
var ims: Array = []

const HAMEAU := "res://scenes/zones/souchebrune.tscn"
const ARCHIVE := "res://scenes/zones/vents_archive.tscn"
## [nom, zone, point visé (null = première pierre taillée de la zone), écart du héros]
const VUES := [
	["hameau_charrette", HAMEAU, Vector3(-7.5, 0.0, -2.0), Vector3(6.0, 0.0, 1.5)],
	["hameau_chemin_ouest", HAMEAU, Vector3(-30.0, 0.0, 6.0), Vector3(14.0, 0.0, -3.0)],
	["clairiere_paroi", "res://scenes/zones/clairiere.tscn", Vector3(-8.0, 0.0, 47.0), Vector3(0.0, 0.0, -20.0)],
	["etang_paroi", "res://scenes/zones/etang.tscn", Vector3(0.0, 0.0, 44.0), Vector3(0.0, 0.0, -16.0)],
	["etang_ilot", "res://scenes/zones/etang.tscn", Vector3(2.0, 0.0, 6.0), Vector3(0.0, 0.0, -11.0)],
	["hameau_scierie", HAMEAU, Vector3(13.0, 0.0, 1.0), Vector3(-5.0, 0.0, -4.0)],
	["hameau_hulotte", HAMEAU, Vector3(-0.2, 0.0, 1.7), Vector3(2.5, 0.0, 2.5)],
	["forges_enclume", "res://scenes/zones/fournaises_forges.tscn", Vector3(10.0, 0.0, 8.5), Vector3(-2.5, 0.0, 3.5)],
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
		print("VALID : ARRÊT, user:// n'est pas le bac à sable : %s" % ProjectSettings.globalize_path("user://"))
		quit()
		return
	# Bac à sable (vérifié ci-dessus) : le jeu y lit l'emplacement 9 ; sans_sauvegarde bloquerait la lecture.
	P.sans_sauvegarde = false
	load("res://scripts/systeme/options.gd").sans_ecriture = true
	for ch in ["res://assets/textures/sol/herbe.jpg", "res://assets/textures/sol/herbe_normale.jpg", "res://assets/textures/sol/terre.jpg",
			"res://assets/textures/sol/terre_normale.jpg", "res://assets/textures/decor/paroi_roche_couleur.jpg", "res://assets/textures/decor/paroi_roche_normale.jpg"]:
		var tx = load(ch)
		var im: Image = tx.get_image() if tx else null
		print("VALID : texture %s : %s" % [ch.get_file(), ("absente" if im == null else "%dx%d format %d compressée %s mipmaps %s" % [im.get_width(), im.get_height(), im.get_format(), im.is_compressed(), im.has_mipmaps()])])
	change_scene_to_file("res://scenes/menu/menu_principal.tscn")


func _shot(nom: String) -> void:
	root.get_texture().get_image().save_png(dossier.path_join(nom + ".png"))


func _mesurer(nom: String) -> void:
	var fps := 0.0
	var pire := 9999.0
	for d in ims:
		fps += 1.0 / d
		pire = minf(pire, 1.0 / d)
	var pics: Array = []
	for k in ims.size():
		if ims[k] > 0.1:
			pics.append([k, snappedf(ims[k] * 1000.0, 1)])
	var m := {"vue": nom, "ips": snappedf(fps / maxf(1, ims.size()), 1), "ips_pire": snappedf(pire, 1), "pics_100ms": pics,
		"triangles_M": snappedf(Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME) / 1e6, 0.01),
		"memoire_video_Mo": int(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0),
		"textures_Mo": int(Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0)}
	mesures.append(m)
	print("VALID : capture %s %s" % [nom, JSON.stringify(m)])


func _zone(sc, chemin: String) -> Node3D:
	if str(sc.scene_file_path) == chemin:
		return sc
	for z in sc.find_children("*", "Node3D", true, false):
		if str(z.scene_file_path) == chemin:
			return z
	return null


func _cible(zone: Node3D, v) -> Vector3:
	if v != null:
		return v
	for x in zone.find_children("*", "Node3D", true, false):
		if str(x.get_meta("modele", "")) == "pierre_taillee":
			var p: Vector3 = zone.global_transform.affine_inverse() * x.global_position
			print("VALID : pierre taillée à %s, taille %s" % [str(p), str(x.get_meta("taille", "?"))])
			return Vector3(p.x, 0.0, p.z)
	print("VALID : aucune pierre taillée trouvée")
	return Vector3.ZERO


func _process(d: float) -> bool:
	n += 1
	if n > 30000:
		print("VALID : délai dépassé (%s)" % etape)
		quit()
		return false
	var sc = current_scene
	match etape:
		"menu":
			if n == 180:
				P.continuer(self, 9)
				print("VALID : continuer(9) → %s, zone %s" % [P.fichier(), P.zone])
				etape = "arrivee"
				t0 = n
		"arrivee":
			if n - t0 == 400:
				if P.emplacement != 9:
					print("VALID : ARRÊT, emplacement %d" % P.emplacement)
					quit()
					return false
				_shot("01_continuer_emplacement_9")
				etape = "vues"
				P.sans_rencontres = true
				P.aller(self, VUES[0][1], "")
				t0 = n
		"vues":
			if sc == null or sc.get("heros") == null:
				return false
			var zone := _zone(sc, VUES[i][1])
			if zone == null:
				return false
			var t := n - t0
			if t == 90:
				var ecart: Vector3 = VUES[i][3]
				sc.heros.global_position = zone.global_transform * (_cible(zone, VUES[i][2]) + ecart + Vector3(0, 0.3, 0))
				Cam.inclinaison = 16.0
				Cam.angle = atan2(ecart.x, ecart.z)
				ims.clear()
			if t > 90 and t <= 330:
				ims.append(maxf(d, 0.0001))
			if t == 330:
				_shot("%02d_%s" % [i + 2, VUES[i][0]])
				_mesurer(VUES[i][0])
				i += 1
				if i >= VUES.size():
					etape = "fin"
					var fm := FileAccess.open(dossier.path_join("mesures.json"), FileAccess.WRITE)
					fm.store_string(JSON.stringify(mesures, "	"))
					fm.close()
					print("VALID : FINI")
					quit()
					return false
					var D = load("res://scripts/systeme/donnees.gd")
					D.ajouter("groupes", "groupes", "essai_validation", {"nom": "Essai", "menace": "moderee", "max": 2, "niveau_fixe": true,
						"ennemis": [{"animal": "sanglier", "niveau": 8}, {"animal": "loup_gris", "niveau": 8}]})
					P.lancer_combat(self, HAMEAU, Vector3.ZERO, "sanglier", "essai_validation")
					t0 = n
					ims.clear()
				elif VUES[i][1] == VUES[i - 1][1]:
					t0 = n - 60
				else:
					P.aller(self, VUES[i][1], "")
					t0 = n
		"combat":
			var t := n - t0
			if t > 300 and t <= 480:
				ims.append(maxf(d, 0.0001))
			if t == 480:
				_shot("%02d_combat" % (VUES.size() + 2))
				_mesurer("combat")
			if t == 800:
				_shot("%02d_combat_suite" % (VUES.size() + 3))
				var f := FileAccess.open(dossier.path_join("mesures.json"), FileAccess.WRITE)
				f.store_string(JSON.stringify(mesures, "\t"))
				f.close()
				print("VALID : FINI")
				quit()
	return false
