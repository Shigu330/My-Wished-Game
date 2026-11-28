extends Node3D
## Base commune à toutes les zones explorables : contrôles, ambiance, sol, héros,
## caméra, dialogues, passages vers d'autres zones et sauvegarde automatique.
## Chaque zone hérite de ce script et décrit son décor dans _construire_decor().

const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")
const Joueur := preload("res://scripts/joueur/joueur.gd")
const CameraSuivi := preload("res://scripts/joueur/camera_suivi.gd")
const BoiteDialogue := preload("res://scripts/systeme/boite_dialogue.gd")
const Pnj := preload("res://scripts/monde/pnj.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Etages := preload("res://scripts/monde/etages.gd")

## Modèle VRoid du héros. Si le fichier manque, une capsule provisoire le remplace.
const MODELE_HEROS := "res://assets/personnages/AvatarSample_B.vrm"
## Animations humanoïdes (Quaternius, CC0), déjà converties au squelette standard de Godot.
const ANIMATIONS := "res://assets/animations/UAL1_Standard.glb"
const ANIMS_UTILES := ["Idle", "Walk", "Jog_Fwd", "Sprint"]


## Taille du terrain carré, en mètres.
var taille_terrain := 60.0
var couleur_sol := Color(0.36, 0.48, 0.30)
## Points où le héros peut apparaître, par nom. "depart" sert par défaut.
var points_arrivee := {"depart": Vector3(0.0, 1.0, 0.0)}

var heros: CharacterBody3D
static var _demarre := false

## Quand la zone est un tronçon d'un étage (carte d'un seul tenant, voir etage.gd),
## l'étage la pose dans son monde : il fournit le héros, la caméra et l'ambiance,
## et la zone ne construit que son sol, son décor et ses bords.
var etage_parent: Node = null
var id_troncon := ""
## Ouvertures dans les bords vers les tronçons voisins : [{cote, centre, largeur}].
var _ouvertures: Array = []
## Ce que la minimap dessine, rempli par les outils de décor ci-dessous (positions locales
## à la zone, ou « noeud » pour ce qui bouge) : [{type, pos, taille, rayon, couleur, noeud, texte}].
## Types : bande, bati, arbre, roche, pnj, lieu, ennemi, passage. Un mod peut en ajouter.
var carte: Array = []


func _ready() -> void:
	if etage_parent != null:
		_creer_sol()
		_construire_decor()
		_ajouter_bordures()
		return
	Outils.installer(get_tree())
	Partie.charger()
	# Au tout premier lancement, reprendre dans la zone sauvegardée.
	if not _demarre:
		_demarre = true
		if Partie.zone != "" and Partie.zone != scene_file_path and ResourceLoader.exists(Partie.zone):
			get_tree().change_scene_to_file.call_deferred(Partie.zone)
			return
	_creer_controles()
	_creer_ambiance()
	_creer_sol()
	_ajouter_bordures()
	add_child(BoiteDialogue.new())
	_construire_decor()
	heros = _creer_heros()
	heros.global_position = _position_depart()
	_creer_camera(heros)
	_creer_minimap()
	_creer_sauvegarde_auto()


## Menu Équipe (touche « equipe ») en exploration. Un tronçon d'étage laisse l'étage s'en charger.
func _unhandled_input(event: InputEvent) -> void:
	if etage_parent != null or heros == null or get_tree().paused:
		return
	if InputMap.has_action("equipe") and event.is_action_pressed("equipe"):
		get_viewport().set_input_as_handled()
		ouvrir_equipe()


func ouvrir_equipe() -> void:
	if heros.bloque:
		return  # dialogue ou choix en cours
	add_child(preload("res://scripts/menu/menu_equipe.gd").new())


func _creer_minimap() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 4
	calque.name = "Interface"
	add_child(calque)
	var mm := preload("res://scripts/interface/minimap.gd").new()
	mm.source = self
	calque.add_child(mm)


## --- Pour la minimap : ce qui est chargé, le terrain et le nom du lieu ---

func zones_carte() -> Array:
	return [self]


## Terrains à dessiner, en coordonnées du monde (x, z) : [{rect, nom, couleur, charge}].
func terrains_carte() -> Array:
	var demi := taille_terrain / 2.0
	return [{"rect": Rect2(global_position.x - demi, global_position.z - demi, taille_terrain, taille_terrain),
		"nom": nom_lieu(), "couleur": couleur_sol, "charge": true}]


func nom_lieu() -> String:
	return str(Partie.NOMS_ZONES.get(scene_file_path, ""))


## Marque un bâtiment sur la minimap (rectangle, ou disque si « rond »).
func _marquer_bati(pos: Vector3, taille: Vector2, couleur: Color, rond := false) -> void:
	carte.append({"type": "bati", "pos": pos, "taille": taille, "couleur": couleur, "rond": rond})


static func _couleur_de(mat: Material) -> Color:
	if mat is ShaderMaterial:
		var c = mat.get_shader_parameter("couleur")
		if c is Color:
			return c
	elif mat is BaseMaterial3D:
		return mat.albedo_color
	return Color(0.4, 0.5, 0.4)


## Scène à sauvegarder et où revenir (après un combat, un Pacte) : l'étage si la zone
## en est un tronçon, sinon la zone elle-même.
func chemin_scene() -> String:
	return etage_parent.scene_file_path if etage_parent != null else scene_file_path


## Reconstruit la zone (après un choix qui change le décor), sans quitter l'étage.
func recharger() -> void:
	if etage_parent != null:
		etage_parent.recharger_troncon.call_deferred(id_troncon)
	else:
		get_tree().change_scene_to_file.call_deferred(scene_file_path)


## À redéfinir dans chaque zone : arbres, rochers, PNJ, passages.
func _construire_decor() -> void:
	pass


func _position_depart() -> Vector3:
	if Partie.arrivee != "" and points_arrivee.has(Partie.arrivee):
		var p: Vector3 = points_arrivee[Partie.arrivee]
		Partie.arrivee = ""
		return p
	if Partie.zone == scene_file_path and Partie.a_une_position:
		return Partie.position + Vector3(0.0, 0.3, 0.0)
	return points_arrivee["depart"]


func _creer_sauvegarde_auto() -> void:
	Partie.sauver(scene_file_path, heros.global_position)
	var minuterie := Timer.new()
	minuterie.wait_time = 10.0
	minuterie.autostart = true
	minuterie.timeout.connect(_sauver)
	add_child(minuterie)


func _sauver() -> void:
	if heros and heros.is_on_floor():
		Partie.sauver(scene_file_path, heros.global_position)


func _notification(quoi: int) -> void:
	if quoi == NOTIFICATION_WM_CLOSE_REQUEST and heros:
		Partie.sauver(scene_file_path, heros.global_position)


func _creer_controles() -> void:
	# Toutes les actions et leurs touches (remappables) : voir systeme/controles.gd.
	Controles.installer()


func _materiau(couleur: Color, contour := true) -> ShaderMaterial:
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON
	mat.set_shader_parameter("couleur", couleur)
	if contour:
		var contour_mat := ShaderMaterial.new()
		contour_mat.shader = SHADER_CONTOUR
		mat.next_pass = contour_mat
	return mat


func _creer_ambiance() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.45, 0.45, 0.55)
	env.ambient_light_energy = 0.6
	env.fog_enabled = true
	env.fog_light_color = Color(0.55, 0.62, 0.72)
	env.fog_density = 0.01
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)

	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	soleil.light_energy = 1.2
	soleil.shadow_enabled = true
	# Ombres plus nettes : moins de distance couverte, bords adoucis.
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	soleil.directional_shadow_max_distance = 40.0
	soleil.shadow_blur = 1.5
	soleil.shadow_bias = 0.05
	add_child(soleil)


func _creer_sol() -> void:
	var sol := StaticBody3D.new()
	sol.name = "Sol"
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = Vector3(taille_terrain, 1.0, taille_terrain)
	forme.shape = boite
	forme.position.y = -0.5
	sol.add_child(forme)

	var visuel := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(taille_terrain, taille_terrain)
	plan.material = _materiau(couleur_sol, false)
	visuel.mesh = plan
	sol.add_child(visuel)
	add_child(sol)


func _creer_heros() -> CharacterBody3D:
	var nouveau := CharacterBody3D.new()
	nouveau.name = "Heros"
	nouveau.set_script(Joueur)

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	col.shape = capsule
	col.position.y = 0.85
	nouveau.add_child(col)

	var modele := Node3D.new()
	modele.name = "Modele"
	var scene_vrm: PackedScene = null
	if ResourceLoader.exists(MODELE_HEROS):
		scene_vrm = load(MODELE_HEROS) as PackedScene
	if scene_vrm:
		# Le modèle VRoid regarde vers +Z, comme le déplacement du héros.
		var vrm := scene_vrm.instantiate()
		modele.add_child(vrm)
		nouveau.animations = _brancher_animations(vrm)
	else:
		push_warning("Modèle du héros introuvable, capsule provisoire utilisée : " + MODELE_HEROS)
		_ajouter_capsule(modele)
	nouveau.add_child(modele)

	nouveau.modele = modele
	add_child(nouveau)
	return nouveau


func _creer_camera(cible_heros: CharacterBody3D) -> void:
	var cam := Camera3D.new()
	cam.set_script(CameraSuivi)
	cam.fov = 50.0
	cam.cible = cible_heros
	cible_heros.camera = cam
	add_child(cam)
	cam.make_current()


func _ajouter_capsule(modele: Node3D) -> void:
	# Visuel provisoire : une capsule et un "nez" pour voir où il regarde.
	var corps := MeshInstance3D.new()
	var corps_mesh := CapsuleMesh.new()
	corps_mesh.radius = 0.35
	corps_mesh.height = 1.7
	corps_mesh.material = _materiau(Color(0.75, 0.30, 0.28))
	corps.mesh = corps_mesh
	corps.position.y = 0.85
	modele.add_child(corps)
	var nez := MeshInstance3D.new()
	var nez_mesh := BoxMesh.new()
	nez_mesh.size = Vector3(0.2, 0.15, 0.3)
	nez_mesh.material = _materiau(Color(0.95, 0.85, 0.70))
	nez.mesh = nez_mesh
	nez.position = Vector3(0.0, 1.35, 0.35)
	modele.add_child(nez)


func _brancher_animations(racine: Node) -> AnimationPlayer:
	# Copie les animations sur le squelette du héros, en recalant les chemins des pistes.
	var squelettes := racine.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		push_warning("Aucun squelette trouvé dans le modèle du héros.")
		return null
	var squelette: Skeleton3D = squelettes[0]
	if squelette.find_bone("Hips") == -1:
		push_warning("Os du héros non standard (premier os : %s), animations désactivées." % squelette.get_bone_name(0))
		return null
	var source := load(ANIMATIONS) as PackedScene
	if source == null:
		push_warning("Animations introuvables : " + ANIMATIONS)
		return null
	var instance := source.instantiate()
	var lecteur_source := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer

	var lecteur := AnimationPlayer.new()
	lecteur.name = "Animations"
	racine.add_child(lecteur)
	var chemin := str(racine.get_path_to(squelette))
	var bibliotheque := AnimationLibrary.new()
	for nom in ANIMS_UTILES:
		if lecteur_source == null or not lecteur_source.has_animation(nom):
			continue
		var anim: Animation = lecteur_source.get_animation(nom).duplicate(true)
		for i in range(anim.get_track_count() - 1, -1, -1):
			var os := anim.track_get_path(i).get_concatenated_subnames()
			if os == "" or squelette.find_bone(os) == -1:
				anim.remove_track(i)
			else:
				anim.track_set_path(i, NodePath(chemin + ":" + os))
		anim.loop_mode = Animation.LOOP_LINEAR
		bibliotheque.add_animation(nom, anim)
	lecteur.add_animation_library("", bibliotheque)
	instance.free()
	if lecteur.has_animation("Idle"):
		lecteur.play("Idle")
	return lecteur


# --- Outils pour construire le décor des zones ---

func _ajouter_bordures() -> void:
	# Murs invisibles au bord du terrain, coupés là où un tronçon voisin s'ouvre.
	var demi := taille_terrain / 2.0
	for cote in ["nord", "sud", "ouest", "est"]:
		var segments := [[-demi, demi]]
		for o in _ouvertures:
			if o.cote != cote:
				continue
			var reste := []
			for seg in segments:
				var a: float = o.centre - o.largeur / 2.0
				var b: float = o.centre + o.largeur / 2.0
				if b <= seg[0] or a >= seg[1]:
					reste.append(seg)
					continue
				if a > seg[0]:
					reste.append([seg[0], a])
				if b < seg[1]:
					reste.append([b, seg[1]])
			segments = reste
		for seg in segments:
			var longueur: float = seg[1] - seg[0]
			var milieu: float = (seg[0] + seg[1]) / 2.0
			if longueur < 0.05:
				continue
			var mur := StaticBody3D.new()
			var forme := CollisionShape3D.new()
			var boite := BoxShape3D.new()
			match cote:
				"nord", "sud":
					boite.size = Vector3(longueur, 4.0, 1.0)
					mur.position = Vector3(milieu, 2.0, -demi if cote == "nord" else demi)
				_:
					boite.size = Vector3(1.0, 4.0, longueur)
					mur.position = Vector3(-demi if cote == "ouest" else demi, 2.0, milieu)
			forme.shape = boite
			mur.add_child(forme)
			add_child(mur)


func _ajouter_arbre(pos: Vector3, taille: float, tronc_mat: Material, feuille_mat: Material) -> void:
	var arbre := StaticBody3D.new()
	arbre.position = pos
	var tronc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18 * taille
	cyl.bottom_radius = 0.25 * taille
	cyl.height = 1.6 * taille
	cyl.material = tronc_mat
	tronc.mesh = cyl
	tronc.position.y = 0.8 * taille
	arbre.add_child(tronc)
	var feuillage := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 1.1 * taille
	cone.height = 2.6 * taille
	cone.material = feuille_mat
	feuillage.mesh = cone
	feuillage.position.y = 2.6 * taille
	arbre.add_child(feuillage)
	var col := CollisionShape3D.new()
	var cyl_col := CylinderShape3D.new()
	cyl_col.radius = 0.3 * taille
	cyl_col.height = 2.0
	col.shape = cyl_col
	col.position.y = 1.0
	arbre.add_child(col)
	add_child(arbre)
	carte.append({"type": "arbre", "pos": pos, "rayon": 1.1 * taille, "couleur": _couleur_de(feuille_mat)})


func _ajouter_roche(pos: Vector3, rayon: float, mat: Material) -> void:
	var roche := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 1.2
	sphere.material = mat
	roche.mesh = sphere
	roche.position = pos + Vector3(0.0, rayon * 0.3, 0.0)
	add_child(roche)
	carte.append({"type": "roche", "pos": pos, "rayon": rayon, "couleur": _couleur_de(mat)})


func _ajouter_bande(centre: Vector3, taille: Vector2, couleur: Color) -> void:
	# Bande de sol colorée (chemin, route), sans collision.
	var bande := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = taille
	plan.material = _materiau(couleur, false)
	bande.mesh = plan
	bande.position = centre + Vector3(0.0, 0.01, 0.0)
	add_child(bande)
	carte.append({"type": "bande", "pos": centre, "taille": taille, "couleur": couleur})


func _ajouter_lieu(nom: String, lignes: PackedStringArray, pos: Vector3, invite: String, action: Callable) -> Node3D:
	# Lieu avec lequel on interagit (même fonctionnement qu'un PNJ, sans corps).
	var lieu := Node3D.new()
	lieu.set_script(Pnj)
	lieu.nom = nom
	lieu.lignes = lignes
	lieu.invite = invite
	lieu.rayon = 2.5
	lieu.action = action
	lieu.position = pos
	add_child(lieu)
	carte.append({"type": "lieu", "noeud": lieu, "texte": nom})
	return lieu


func _ajouter_pnj(nom: String, lignes: PackedStringArray, pos: Vector3, couleur: Color) -> void:
	# PNJ avec un visuel provisoire (capsule).
	var pnj := Node3D.new()
	pnj.set_script(Pnj)
	pnj.nom = nom
	pnj.lignes = lignes
	pnj.position = pos
	var corps := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.3
	capsule.height = 1.6
	capsule.material = _materiau(couleur)
	corps.mesh = capsule
	corps.position.y = 0.8
	pnj.add_child(corps)
	var obstacle := StaticBody3D.new()
	var col := CollisionShape3D.new()
	var forme := CapsuleShape3D.new()
	forme.radius = 0.3
	forme.height = 1.6
	col.shape = forme
	col.position.y = 0.8
	obstacle.add_child(col)
	pnj.add_child(obstacle)
	add_child(pnj)
	carte.append({"type": "pnj", "noeud": pnj, "texte": nom, "couleur": couleur})


func _ajouter_passage(centre: Vector3, taille: Vector3, zone_cible: String, arrivee: String, texte: String) -> void:
	# Zone invisible : y entrer charge la zone cible, le héros apparaît au point « arrivee ».
	# Dans un étage, un passage vers un tronçon du même étage devient une ouverture dans le bord :
	# on y marche sans écran de chargement.
	if etage_parent != null and zone_cible != "":
		var voisin := Etages.troncon_de_scene(zone_cible)
		if not voisin.is_empty() and voisin.etage == etage_parent.id_etage:
			var demi := taille_terrain / 2.0
			var cote := ("nord" if centre.z < 0.0 else "sud") if absf(centre.z) >= absf(centre.x) else ("ouest" if centre.x < 0.0 else "est")
			var nord_sud := cote == "nord" or cote == "sud"
			_ouvertures.append({"cote": cote, "centre": centre.x if nord_sud else centre.z,
				"largeur": maxf(taille.x if nord_sud else taille.z, 4.0) + 1.0})
			var borne := Label3D.new()
			borne.text = texte
			borne.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			borne.position = Vector3(centre.x, 2.5, centre.z)
			if nord_sud:
				borne.position.z = signf(centre.z) * (demi - 3.0)
			else:
				borne.position.x = signf(centre.x) * (demi - 3.0)
			borne.font_size = 56
			borne.outline_size = 14
			borne.pixel_size = 0.008
			borne.modulate = Color(0.95, 0.80, 0.50)
			add_child(borne)
			carte.append({"type": "passage", "pos": centre, "texte": texte})
			return
	var passage := Area3D.new()
	passage.position = centre
	var forme := CollisionShape3D.new()
	var boite := BoxShape3D.new()
	boite.size = taille
	forme.shape = boite
	passage.add_child(forme)
	add_child(passage)
	carte.append({"type": "passage", "pos": centre, "texte": texte, "ouvert": zone_cible != "" and ResourceLoader.exists(zone_cible)})
	var panneau := Label3D.new()
	panneau.text = texte
	panneau.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	panneau.position = centre + Vector3(0.0, 1.5, 0.0)
	panneau.font_size = 56
	panneau.outline_size = 14
	panneau.pixel_size = 0.008
	panneau.modulate = Color(0.95, 0.80, 0.50)
	add_child(panneau)
	passage.body_entered.connect(func(corps: Node3D) -> void:
		if corps.is_in_group("heros"):
			Partie.changer_zone(get_tree(), zone_cible, arrivee))


func _ajouter_ennemi(id: String, pos: Vector3, groupe: String) -> void:
	# Ennemi visible sur la carte : le toucher lance le combat contre son groupe
	# (donnees/groupes.json). Il fait une petite ronde.
	if id in Partie.ennemis_vaincus or id in Partie.sauvages_partis:
		return
	var infos := Donnees.entree("groupes", "groupes", groupe)
	var nom: String = infos.get("nom", "Ennemis")
	var couleur := Donnees.couleur(infos.get("couleur"), Color(0.55, 0.18, 0.20))
	var ennemi := Node3D.new()
	ennemi.position = pos
	var corps := MeshInstance3D.new()
	var capsule := CapsuleMesh.new()
	capsule.radius = 0.35
	capsule.height = 1.5
	capsule.material = _materiau(couleur)
	corps.mesh = capsule
	corps.position.y = 0.75
	ennemi.add_child(corps)
	var etiquette := Label3D.new()
	etiquette.text = nom
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.position.y = 2.0
	etiquette.font_size = 44
	etiquette.outline_size = 12
	etiquette.pixel_size = 0.006
	etiquette.modulate = Color(1.0, 0.6, 0.55)
	ennemi.add_child(etiquette)
	var zone_contact := Area3D.new()
	var forme := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = 1.0
	forme.shape = sphere
	forme.position.y = 0.8
	zone_contact.add_child(forme)
	ennemi.add_child(zone_contact)
	add_child(ennemi)
	carte.append({"type": "ennemi", "noeud": ennemi, "texte": nom, "sauvage": bool(infos.get("sauvage", false))})
	var ronde := create_tween().set_loops()
	ronde.tween_property(ennemi, "position:x", pos.x + 3.0, 2.0).set_trans(Tween.TRANS_SINE)
	ronde.tween_property(ennemi, "position:x", pos.x - 3.0, 4.0).set_trans(Tween.TRANS_SINE)
	ronde.tween_property(ennemi, "position:x", pos.x, 2.0).set_trans(Tween.TRANS_SINE)
	zone_contact.body_entered.connect(func(corps_touche: Node3D) -> void:
		if corps_touche.is_in_group("heros") and heros and not Partie.sans_rencontres:
			ronde.kill()
			zone_contact.set_deferred("monitoring", false)
			heros.bloque = true
			Partie.lancer_combat(get_tree(), chemin_scene(), heros.global_position, id, groupe))
