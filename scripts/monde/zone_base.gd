extends "res://scripts/monde/zone_reveil.gd"
## Zone, couche 7 (le haut) : création de la zone (héros, caméra, minimap, contrôles, sauvegarde automatique),
## entrées et rechargement. Les scripts des zones étendent ce fichier. Voir zone_socle.gd pour les couches.


## Correction P-161 : construction d'un tronçon sur plusieurs images. L'étage met construction_etalee avant de
## l'ajouter (chargement en marchant). construction_pressee (le héros approche à 12 m) l'accélère : 12 ms de
## travail par image au lieu de 4, toujours caché et sans jeu. construction_urgente (le héros est dedans) le
## fait finir d'un coup à l'image suivante, comme avant.
const BUDGET_IMAGE_US := 4000
const BUDGET_PRESSE_US := 12000
var construction_etalee := false
var construction_pressee := false
var construction_urgente := false
var _souffle_debut := 0
var _souffle_attente := 0
var _souffle_images := 0
## Images sur lesquelles le décor (_construire_decor) s'est posé, en construction étalée (P-169, test).
var images_decor := 0


## Laisse passer une image si le budget de l'image est épuisé (ou toujours, « entre_phases »), seulement pour un
## tronçon en construction étalée et pas pressé. Rend false si le tronçon n'est pas dans l'arbre.
func souffler(entre_phases := false) -> bool:
	if not is_inside_tree():
		return false
	if not construction_etalee or construction_urgente:
		return true
	var budget := BUDGET_PRESSE_US if construction_pressee else BUDGET_IMAGE_US
	if (not entre_phases or construction_pressee) and Time.get_ticks_usec() - _souffle_debut < budget:
		return true
	var t := Time.get_ticks_usec()
	var arbre := get_tree()
	await arbre.process_frame
	# Étage mis de côté (combat) : la construction reprend à son retour.
	while not is_inside_tree():
		await arbre.process_frame
	_souffle_attente += Time.get_ticks_usec() - t
	_souffle_images += 1
	_souffle_debut = Time.get_ticks_usec()
	return true


func _ready() -> void:
	if etage_parent != null:
		var c := Etages.coeur(etage_parent.id_etage)
		if not c.is_empty():
			coeur_local = c.pos - position
			rayon_coeur = c.rayon
			# Sur la minimap et pour la vie (herbes, bêtes) : la place du tronc est prise.
			_marquer_bati(coeur_local, Vector2.ONE * rayon_coeur * 2.0, Color(0.42, 0.30, 0.20), true)
		# Correction P-161 (03/12) : un tronçon chargé en marchant (construction_etalee) se bâtit sur plusieurs
		# images, environ BUDGET_IMAGE_US de travail par image, caché et sans jeu tant qu'il n'est pas fini (voir
		# etage.gd). Avant : tout en une image, 140 à 320 ms dès que le héros arrivait à 32 m. Même ordre, mêmes
		# graines : le tronçon fini est le même. Pressé (héros à 12 m), il accélère ; héros dedans, il finit d'un coup.
		_souffle_debut = Time.get_ticks_usec()
		var travail := [0, 0, 0, 0, 0]
		var t := Time.get_ticks_usec()
		_creer_sol()
		travail[0] = Time.get_ticks_usec() - t
		if not await souffler(true):
			return
		t = Time.get_ticks_usec()
		var attente_decor := _souffle_attente
		var images_avant := _souffle_images
		# Un décor lourd (la Route) peut souffler lui-même entre ses morceaux (souffler()) : on ne compte que le travail.
		await _construire_decor()
		if not is_inside_tree():
			return
		travail[1] = Time.get_ticks_usec() - t - (_souffle_attente - attente_decor)
		images_decor = _souffle_images - images_avant + 1
		if not await souffler(true):
			return
		# Disposition : elle souffle elle-même entre deux objets posés ; on ne compte que le travail.
		t = Time.get_ticks_usec()
		var attente_avant := _souffle_attente
		await Disposition.appliquer(self)
		if not is_inside_tree():
			return
		_chasses_zone()
		travail[2] = Time.get_ticks_usec() - t - (_souffle_attente - attente_avant)
		if not await souffler(true):
			return
		# Le relief sculpté (donnees/relief.json) pose ensuite tout ce décor sur le sol.
		t = Time.get_ticks_usec()
		attente_avant = _souffle_attente
		await Relief.appliquer(self)
		travail[3] = Time.get_ticks_usec() - t - (_souffle_attente - attente_avant)
		if not await souffler(true):
			return
		t = Time.get_ticks_usec()
		_ajouter_bordures()
		travail[4] = Time.get_ticks_usec() - t
		Journal.info("Mesure %s : sol %.1f ms, décor %.1f ms, disposition %.1f ms, relief %.1f ms, bordures %.1f ms (%d images)." % [id_troncon,
			travail[0] / 1000.0, travail[1] / 1000.0, travail[2] / 1000.0, travail[3] / 1000.0, travail[4] / 1000.0, _souffle_images + 1])
		# P-169 : les bordures et l'apparition du tronçon (premier affichage) ne tombent plus dans la même image.
		if not await souffler(true):
			return
		if etage_parent.has_method("troncon_construit"):
			etage_parent.troncon_construit(self)
		# La vie (herbes, fleurs, bêtes) vient ensuite, étalée sur plusieurs images.
		await get_tree().process_frame
		if is_inside_tree():
			await Vie.peupler(self, hash(id_troncon), true)
		return
	Outils.installer(get_tree())
	Partie.charger()
	var lieux := Donnees.table("sons", "lieux")
	if lieux.has(scene_file_path):
		Sons.musique(str(lieux[scene_file_path]))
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
	Disposition.appliquer(self)
	_chasses_zone()
	Relief.appliquer(self)
	Vie.peupler(self, hash(scene_file_path))
	heros = _creer_heros()
	var arrivee_nommee := Partie.arrivee != "" and points_arrivee.has(Partie.arrivee)
	heros.global_position = _position_depart()
	if arrivee_nommee:
		heros.regarder_vers(sens_arrivee(heros.global_position - global_position))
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


## Refait le modèle du héros joué sur la carte (apparence changée au menu Équipe).
func rafraichir_apparence_heros() -> void:
	if heros == null or heros.modele == null:
		return
	var eq := Partie.equipe_active()
	if eq.is_empty():
		return
	var perso: Node3D = Personnages.creer(Personnages.apparence_combattant(str(eq[0])), true, str(eq[0]))
	if perso == null:
		return
	for x in heros.modele.get_children():
		x.queue_free()
	heros.modele.add_child(perso)
	heros.animations = Personnages.animations_de(perso)
	EvolutionVisuel.marque_chaos(perso, str(eq[0]))


func ouvrir_equipe() -> void:
	if heros.bloque:
		return  # dialogue ou choix en cours
	add_child(preload("res://scripts/menu/menu_equipe.gd").new())


func _creer_minimap() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 4
	calque.name = "Interface"
	add_child(calque)
	var hud := preload("res://scripts/interface/hud.gd").new()
	hud.source = self
	calque.add_child(hud)
	var mm := preload("res://scripts/interface/minimap.gd").new()
	mm.source = self
	calque.add_child(mm)


## --- Pour la minimap : ce qui est chargé, le terrain et le nom du lieu ---


## Reconstruit la zone (après un choix qui change le décor), sans quitter l'étage.
func recharger() -> void:
	if etage_parent != null:
		etage_parent.recharger_troncon.call_deferred(id_troncon)
	else:
		get_tree().change_scene_to_file.call_deferred(scene_file_path)


## À redéfinir dans chaque zone : arbres, rochers, PNJ, passages.
func _construire_decor() -> void:
	pass


## Sens du regard à l'arrivée en « p » (repère de la zone), SUIVI P-73 : dos au passage le plus
## proche (porte, montée, bord ouvert) à moins de 10 m, sinon vers le centre de la zone.
func sens_arrivee(p: Vector3) -> Vector3:
	p.y = 0.0
	var demi := taille_terrain / 2.0
	var proches: Array = []
	for x in carte:
		if x is Dictionary and str(x.get("type", "")) == "passage" and x.get("pos") is Vector3:
			proches.append(x.pos as Vector3)
	for o in _ouvertures:
		var c := float(o.centre)
		proches.append({"nord": Vector3(c, 0.0, -demi), "sud": Vector3(c, 0.0, demi), "ouest": Vector3(-demi, 0.0, c), "est": Vector3(demi, 0.0, c)}.get(str(o.cote), Vector3.ZERO))
	var meilleur := 10.0
	var dir := Vector3.ZERO
	for q in proches:
		var d: Vector3 = p - Vector3(q.x, 0.0, q.z)
		if d.length() < meilleur and d.length() > 0.01:
			meilleur = d.length()
			dir = d
	if dir == Vector3.ZERO and p.length() > 3.0:
		dir = -p
	return dir.normalized() if dir != Vector3.ZERO else Vector3.ZERO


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


func _creer_heros() -> CharacterBody3D:
	var nouveau := CharacterBody3D.new()
	nouveau.name = "Heros"
	nouveau.set_script(Joueur)
	# Le héros marche sur le relief (sa couche de collision à lui) et le suit en descente.
	nouveau.collision_mask |= Relief.COUCHE
	nouveau.floor_snap_length = 0.5

	var col := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	col.shape = capsule
	col.position.y = 0.85
	nouveau.add_child(col)

	var modele := Node3D.new()
	modele.name = "Modele"
	# Le modèle VRoid de l'Appelé joué (donnees/apparences.json) ; il regarde vers +Z,
	# comme le déplacement du héros. Sans fichier, une capsule provisoire le remplace.
	var eq := Partie.equipe_active()
	var perso: Node3D = Personnages.creer(Personnages.apparence_combattant(str(eq[0])), true, str(eq[0])) if not eq.is_empty() else null
	if perso:
		modele.add_child(perso)
		nouveau.animations = Personnages.animations_de(perso)
		# La Marque du Chaos se voit aussi en explorant.
		EvolutionVisuel.marque_chaos(perso, str(eq[0]))
	else:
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


# --- Outils pour construire le décor des zones ---
