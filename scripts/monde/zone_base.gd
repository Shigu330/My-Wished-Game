extends Node3D
## Base commune à toutes les zones explorables : contrôles, ambiance, sol, héros,
## caméra, dialogues, passages vers d'autres zones et sauvegarde automatique.
## Chaque zone hérite de ce script et décrit son décor dans _construire_decor().

const EvolutionVisuel := preload("res://scripts/combat/evolution_visuel.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")
const Joueur := preload("res://scripts/joueur/joueur.gd")
const CameraSuivi := preload("res://scripts/joueur/camera_suivi.gd")
const BoiteDialogue := preload("res://scripts/systeme/boite_dialogue.gd")
const Pnj := preload("res://scripts/monde/pnj.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Pas := preload("res://scripts/monde/pas.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Etages := preload("res://scripts/monde/etages.gd")
const Sons := preload("res://scripts/systeme/sons.gd")

const Personnages := preload("res://scripts/monde/personnages.gd")
const Vie := preload("res://scripts/monde/vie.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Chasses := preload("res://scripts/systeme/chasses.gd")
const Empire := preload("res://scripts/systeme/empire.gd")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const Rendu := preload("res://scripts/monde/rendu.gd")
const Terrain := preload("res://scripts/monde/terrain.gd")
const Relief := preload("res://scripts/monde/relief.gd")
const Rencontres := preload("res://scripts/combat/rencontres.gd")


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
## Bords collés à un voisin mais fermés quand même (ex. la palissade du Poste côté hameau).
var bords_fermes: Array = []
## Le cœur de la tour (racine maîtresse), en coordonnées de la zone ; INF s'il n'est pas là.
var coeur_local := Vector3.INF
var rayon_coeur := 0.0
## Réglages de la vie de la zone (herbes, oiseaux, bêtes, lisière…), voir vie.gd.
var vie := {}


func _ready() -> void:
	if etage_parent != null:
		var c := Etages.coeur(etage_parent.id_etage)
		if not c.is_empty():
			coeur_local = c.pos - position
			rayon_coeur = c.rayon
			# Sur la minimap et pour la vie (herbes, bêtes) : la place du tronc est prise.
			_marquer_bati(coeur_local, Vector2.ONE * rayon_coeur * 2.0, Color(0.42, 0.30, 0.20), true)
		var t0 := Time.get_ticks_usec()
		_creer_sol()
		var t1 := Time.get_ticks_usec()
		_construire_decor()
		_chasses_zone()
		var t_relief := Time.get_ticks_usec()
		# Le relief sculpté (donnees/relief.json) pose ensuite tout ce décor sur le sol.
		Relief.appliquer(self)
		var t2 := Time.get_ticks_usec()
		_ajouter_bordures()
		var t3 := Time.get_ticks_usec()
		Journal.info("Mesure %s : sol %.1f ms, décor %.1f ms, relief %.1f ms, bordures %.1f ms." % [id_troncon, (t1 - t0) / 1000.0, (t_relief - t1) / 1000.0, (t2 - t_relief) / 1000.0, (t3 - t2) / 1000.0])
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


func _materiau(couleur: Color, contour := true, estompable := false) -> ShaderMaterial:
	# Seul le décor que la caméra peut estomper garde la trame par objet (tampon limité).
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON if estompable else Silhouettes.fixe(SHADER_TOON)
	mat.set_shader_parameter("couleur", couleur)
	if contour:
		var contour_mat := ShaderMaterial.new()
		contour_mat.shader = SHADER_CONTOUR if estompable else Silhouettes.fixe(SHADER_CONTOUR)
		Silhouettes.teinter_contour(contour_mat, couleur)
		mat.next_pass = contour_mat
	return mat


var _versions_estompables := {}

## La même matière, en version que la caméra peut estomper (pour les arbres).
func _estompable(mat: Material) -> Material:
	if not mat is ShaderMaterial:
		return mat
	if not _versions_estompables.has(mat):
		var m := (mat as ShaderMaterial).duplicate() as ShaderMaterial
		m.shader = SHADER_TOON
		if m.next_pass is ShaderMaterial:
			m.next_pass = m.next_pass.duplicate()
			m.next_pass.shader = SHADER_CONTOUR
		_versions_estompables[mat] = m
	return _versions_estompables[mat]


func _creer_ambiance() -> void:
	var env := Environment.new()
	# Voûte de cristal de l'étage (la tour est enterrée : ce « ciel » est son plafond lumineux) ; la lumière ambiante en vient.
	# Chaque étage peut avoir sa lumière (etages.json › ambiance).
	var amb: Dictionary = {}
	if get("id_etage") != null:
		amb = Etages.etage(str(get("id_etage"))).get("ambiance", {})
	# Ciel de cristal à facettes, qui pâlit quand la tour souffre (voir ciel.gd).
	var ciel = load("res://scripts/monde/ciel.gd").materiau(amb, str(get("id_etage")) if get("id_etage") != null else "")
	var sky := Sky.new()
	sky.sky_material = ciel
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.45, 0.45, 0.55)
	env.ambient_light_energy = 0.5
	env.ambient_light_sky_contribution = 0.7
	# Tons, éclat, occlusion et brume : réglages communs avec l'arène (P-37).
	Rendu.regler(env, amb)
	load("res://scripts/systeme/options.gd").regler_environnement(env)
	var monde := WorldEnvironment.new()
	monde.environment = env
	add_child(monde)

	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-50.0, -35.0, 0.0)
	Rendu.regler_soleil(soleil, amb)
	# Ombres nettes près du héros, encore présentes plus loin.
	soleil.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	soleil.directional_shadow_max_distance = 60.0
	soleil.directional_shadow_blend_splits = true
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

	add_child(sol)
	# Dans un étage, le sol visible est celui de l'étage (continu d'une zone à l'autre).
	if etage_parent != null:
		return
	var visuel := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = Vector2(taille_terrain + 28.0, taille_terrain + 28.0)
	plan.subdivide_width = 4
	plan.subdivide_depth = 4
	plan.material = load("res://scripts/monde/sol.gd").materiau_sol(
		[{"centre": Vector2.ZERO, "demi": taille_terrain / 2.0, "couleur": couleur_sol, "feuilles": 0.3}], couleur_sol.darkened(0.12))
	visuel.mesh = plan
	sol.add_child(visuel)


## Hauteur du sol en un point de la zone (coordonnées locales) : 0 sans relief.
func hauteur_locale(p: Vector3) -> float:
	var r := get_node_or_null("Relief")
	return r.hauteur_locale(p) if r else 0.0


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

func _ajouter_bordures() -> void:
	# Murs invisibles au bord du terrain, coupés là où un tronçon voisin s'ouvre.
	var demi := taille_terrain / 2.0
	var ouvertures: Array = _ouvertures.duplicate()
	ouvertures.append_array(_bords_partages())
	# Dans un étage, un côté sans lisière (un tronçon voisin derrière) mais fermé : on voit le mur.
	var sans_lisiere: Array = []
	if etage_parent != null:
		var ext := cotes_exterieurs()
		for cote in ["nord", "sud", "ouest", "est"]:
			if not cote in ext:
				sans_lisiere.append(cote)
	var murets: Array = []
	for cote in ["nord", "sud", "ouest", "est"]:
		var segments := [[-demi, demi]]
		for o in ouvertures:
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
			if cote in sans_lisiere:
				murets.append([cote, seg[0], seg[1]])
	Vie.murets(self, murets)


## Taille des arbres par rapport aux personnages (1 = l'ancienne taille, pensée pour des capsules).
const ECHELLE_ARBRES := 0.7


## Dans un étage, les bords collés à un autre tronçon restent ouverts sur toute leur longueur :
## on passe d'une zone à l'autre partout, pas seulement par le chemin.
func _bords_partages() -> Array:
	var liste: Array = []
	if etage_parent == null:
		return liste
	var demi := taille_terrain / 2.0
	for cote in ["nord", "sud", "ouest", "est"]:
		if cote in bords_fermes:
			continue
		var debut := INF
		var k := -demi
		while k <= demi + 0.01:
			var local := Vector3(k, 0.0, -demi - 0.6) if cote == "nord" else (Vector3(k, 0.0, demi + 0.6) if cote == "sud" \
				else (Vector3(-demi - 0.6, 0.0, k) if cote == "ouest" else Vector3(demi + 0.6, 0.0, k)))
			var voisin := Etages.troncon_a(etage_parent.id_etage, position + local)
			var libre: bool = not voisin.is_empty() and str(voisin.get("id", "")) != id_troncon
			if libre and debut == INF:
				debut = k
			if (not libre or k + 1.0 > demi + 0.01) and debut != INF:
				var fin := k if libre else k - 1.0
				liste.append({"cote": cote, "centre": (debut + fin) / 2.0, "largeur": fin - debut + 1.2})
				debut = INF
			k += 1.0
	return liste


## Les côtés qui donnent sur le vide (aucun tronçon voisin en leur milieu) : la lisière y pousse.
func cotes_exterieurs() -> Array:
	var liste: Array = []
	var demi := taille_terrain / 2.0
	for cote in ["nord", "sud", "ouest", "est"]:
		if etage_parent == null:
			liste.append(cote)
			continue
		var local := Vector3(0.0, 0.0, -demi - 0.6) if cote == "nord" else (Vector3(0.0, 0.0, demi + 0.6) if cote == "sud" \
			else (Vector3(-demi - 0.6, 0.0, 0.0) if cote == "ouest" else Vector3(demi + 0.6, 0.0, 0.0)))
		var voisin := Etages.troncon_a(etage_parent.id_etage, position + local)
		if voisin.is_empty() or str(voisin.get("id", "")) == id_troncon:
			liste.append(cote)
	return liste


## Vrai si ce point est sur un chemin (une « bande » de la carte), à « marge » près.
func sur_chemin(pos: Vector3, marge := 1.0) -> bool:
	for e in carte:
		if e.type == "bande" and e.has("pos"):
			var t: Vector2 = e.taille
			if absf(pos.x - e.pos.x) < t.x / 2.0 + marge and absf(pos.z - e.pos.z) < t.y / 2.0 + marge:
				return true
	return false


## Vrai si ce point est trop près du cœur de la tour pour y poser un décor.
func pres_du_coeur(pos: Vector3, marge := 3.0) -> bool:
	return coeur_local.x != INF and Vector2(pos.x - coeur_local.x, pos.z - coeur_local.z).length() < rayon_coeur + marge


func _ajouter_arbre(pos: Vector3, taille: float, tronc_mat: Material, feuille_mat: Material) -> void:
	if pres_du_coeur(pos, 4.0):
		return
	taille *= ECHELLE_ARBRES
	var arbre := StaticBody3D.new()
	arbre.position = pos
	# Vrai arbre du catalogue : feuillu ou pin, bois mort ou tordu quand le feuillage est cendre.
	var feuilles := _couleur_de(feuille_mat)
	var gris := clampf((0.32 - feuilles.s) / 0.22, 0.0, 0.9)
	var graine := hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))
	var sorte := ("arbre_mort" if graine % 3 != 0 else "arbre_tordu") if gris > 0.4 else ("arbre" if graine % 3 != 0 else "pin")
	var hauteur := 5.6 * taille * (1.15 if sorte == "pin" else 1.0)
	var modele := Modeles.instancier(sorte, graine / 3, {"hauteur": hauteur, "gris": gris})
	if modele:
		modele.rotation.y = float(graine % 628) / 100.0
		arbre.add_child(modele)
		var col_m := CollisionShape3D.new()
		var forme_m := CylinderShape3D.new()
		forme_m.radius = maxf(0.22 * taille, 0.25)
		forme_m.height = 2.0
		col_m.shape = forme_m
		col_m.position.y = 1.0
		arbre.add_child(col_m)
		arbre.add_to_group("estompable")
		var t: Vector3 = modele.get_meta("taille")
		arbre.set_meta("rayon_estompe", maxf(t.x, t.z) * 0.45)
		arbre.set_meta("hauteur_estompe", t.y)
		add_child(arbre)
		carte.append({"type": "arbre", "pos": pos, "rayon": maxf(t.x, t.z) * 0.4, "couleur": feuilles})
		return
	var tronc := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 0.18 * taille
	cyl.bottom_radius = 0.25 * taille
	cyl.height = 1.6 * taille
	cyl.material = _estompable(tronc_mat)
	tronc.mesh = cyl
	tronc.position.y = 0.8 * taille
	arbre.add_child(tronc)
	var feuillage := MeshInstance3D.new()
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.95 * taille
	cone.height = 2.6 * taille
	cone.material = _estompable(feuille_mat)
	feuillage.mesh = cone
	feuillage.position.y = 2.6 * taille
	arbre.add_child(feuillage)
	var col := CollisionShape3D.new()
	var cyl_col := CylinderShape3D.new()
	cyl_col.radius = maxf(0.3 * taille, 0.25)
	cyl_col.height = 2.0
	col.shape = cyl_col
	col.position.y = 1.0
	arbre.add_child(col)
	# La caméra l'estompe s'il passe entre elle et le héros (voir camera_suivi.gd).
	arbre.add_to_group("estompable")
	arbre.set_meta("rayon_estompe", 0.95 * taille)
	arbre.set_meta("hauteur_estompe", 3.9 * taille)
	add_child(arbre)
	carte.append({"type": "arbre", "pos": pos, "rayon": 0.95 * taille, "couleur": _couleur_de(feuille_mat)})


## Un rocher se contourne : on ne le traverse pas (SUIVI P-75). Les petits cailloux restent franchissables.
func _corps_roche(pos: Vector3, rayon: float) -> void:
	if rayon < 0.5:
		return
	var corps := StaticBody3D.new()
	var forme := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = rayon * 0.7
	cyl.height = maxf(rayon * 1.2, 0.8)
	forme.shape = cyl
	forme.position.y = cyl.height / 2.0
	corps.add_child(forme)
	corps.position = pos
	add_child(corps)


func _ajouter_roche(pos: Vector3, rayon: float, mat: Material) -> void:
	if pres_du_coeur(pos, 2.0):
		return
	var graine := hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0)))
	var modele := Modeles.instancier("rocher", graine, {"hauteur": rayon * 1.3})
	_corps_roche(pos, rayon)
	if modele:
		modele.position = pos + Vector3(0.0, -0.08, 0.0)
		modele.rotation.y = float(graine % 628) / 100.0
		add_child(modele)
		carte.append({"type": "roche", "pos": pos, "rayon": rayon, "couleur": _couleur_de(mat)})
		return
	var roche := MeshInstance3D.new()
	var sphere := SphereMesh.new()
	sphere.radius = rayon
	sphere.height = rayon * 1.2
	sphere.material = mat
	roche.mesh = sphere
	roche.position = pos + Vector3(0.0, rayon * 0.3, 0.0)
	add_child(roche)
	carte.append({"type": "roche", "pos": pos, "rayon": rayon, "couleur": _couleur_de(mat)})


## Pose un modèle du catalogue (donnees/modeles.json) à « pos », tourné de « angle » (radians).
## « solide » : on ne passe pas au travers. Rend le nœud, ou null si le modèle manque.
func _poser(nom: String, pos: Vector3, angle := 0.0, reglages := {}, solide := false) -> Node3D:
	var modele := Modeles.instancier(nom, hash(Vector2i(roundi(pos.x * 10.0), roundi(pos.z * 10.0))), reglages)
	if modele == null:
		return null
	var t: Vector3 = modele.get_meta("taille")
	var noeud: Node3D = modele
	if solide or bool(Modeles.entree(nom).get("estompable", false)):
		var corps := StaticBody3D.new()
		corps.add_child(modele)
		noeud = corps
		if solide:
			var col := CollisionShape3D.new()
			var boite := BoxShape3D.new()
			boite.size = Vector3(t.x * 0.9, maxf(t.y, 1.5), t.z * 0.9)
			col.shape = boite
			col.position.y = boite.size.y / 2.0
			corps.add_child(col)
		if bool(Modeles.entree(nom).get("estompable", false)) or bool(reglages.get("estompable", false)):
			corps.add_to_group("estompable")
			corps.set_meta("rayon_estompe", maxf(t.x, t.z) * 0.55)
			corps.set_meta("hauteur_estompe", t.y)
	noeud.position = pos
	noeud.rotation.y = angle
	add_child(noeud)
	return noeud


## Un bâtiment du catalogue : solide, estompable, marqué sur la carte.
func _batiment(nom: String, pos: Vector3, angle: float, couleur: Color, reglages := {}) -> Node3D:
	var n := _poser(nom, pos, angle, reglages, true)
	if n:
		# La caméra ne passe pas dedans : elle avance devant (on verrait l'intérieur des murs).
		n.set_meta("bloque_camera", true)
		var t: Vector3 = (n.get_child(0) as Node3D).get_meta("taille")
		var r := Basis(Vector3.UP, angle)
		var dx := absf((r * Vector3(t.x, 0, 0)).x) + absf((r * Vector3(0, 0, t.z)).x)
		var dz := absf((r * Vector3(t.x, 0, 0)).z) + absf((r * Vector3(0, 0, t.z)).z)
		_marquer_bati(pos, Vector2(dx, dz), couleur)
	return n


func _ajouter_bande(centre: Vector3, taille: Vector2, couleur: Color) -> void:
	# Bande de sol colorée (chemin, route), sans collision.
	var bande := MeshInstance3D.new()
	var plan := PlaneMesh.new()
	plan.size = taille
	plan.material = load("res://scripts/monde/sol.gd").materiau_chemin(couleur, taille)
	bande.mesh = plan
	bande.position = centre + Vector3(0.0, 0.01, 0.0)
	# Sur un relief, le chemin est peint dans le sol à la place (relief.gd).
	bande.set_meta("bande", true)
	add_child(bande)
	carte.append({"type": "bande", "pos": centre, "taille": taille, "couleur": couleur})


## Lieu ou objet avec lequel on interagit (même fonctionnement qu'un PNJ, sans corps).
## hauteur_nom : où son nom flotte (0 : pas de nom, quand un PNJ au même endroit l'affiche déjà).
func _ajouter_lieu(nom: String, lignes: PackedStringArray, pos: Vector3, invite: String, action: Callable, hauteur_nom := 1.6) -> Node3D:
	var lieu := Node3D.new()
	lieu.set_script(Pnj)
	lieu.nom = nom
	lieu.hauteur_nom = hauteur_nom
	lieu.lignes = lignes
	lieu.invite = invite
	lieu.rayon = 2.5
	lieu.se_tourne = false
	lieu.action = action
	lieu.position = pos
	add_child(lieu)
	carte.append({"type": "lieu", "noeud": lieu, "texte": nom})
	return lieu


## Un objet qu'on lit ou qu'on examine, pour qu'un lieu ait un corps :
## "stele" (pierre gravée aux runes de cristal), "table" (table, lettre et bougie),
## "panneau" (poteau indicateur), "pupitre" (livre ouvert). tourne : angle autour de Y.
func _objet_a_lire(type: String, pos: Vector3, tourne := 0.0) -> Node3D:
	var corps := StaticBody3D.new()
	corps.position = pos
	corps.rotation.y = tourne
	var bois := _materiau(Color(0.42, 0.30, 0.19))
	var bois_sombre := _materiau(Color(0.28, 0.20, 0.13))
	var pierre := _materiau(Color(0.55, 0.55, 0.58))
	var papier := _materiau(Color(0.93, 0.89, 0.78), false)
	var runes := StandardMaterial3D.new()
	runes.albedo_color = Color(0.62, 0.89, 0.88)
	runes.emission_enabled = true
	runes.emission = Color(0.62, 0.89, 0.88)
	runes.emission_energy_multiplier = 1.4
	var rayon_col := 0.5
	match type:
		"stele":
			_piece(corps, BoxMesh, Vector3(0.9, 1.5, 0.3), Vector3(0.0, 0.75, 0.0), pierre)
			_piece(corps, PrismMesh, Vector3(0.9, 0.35, 0.3), Vector3(0.0, 1.67, 0.0), pierre)
			_piece(corps, BoxMesh, Vector3(1.2, 0.2, 0.5), Vector3(0.0, 0.1, 0.0), pierre)
			for k in 4:
				_piece(corps, BoxMesh, Vector3(0.5 - (k % 2) * 0.18, 0.06, 0.02), Vector3(0.0, 0.6 + k * 0.22, 0.16), runes)
		"table":
			_piece(corps, BoxMesh, Vector3(1.6, 0.08, 0.9), Vector3(0.0, 0.78, 0.0), bois)
			for x in [-0.7, 0.7]:
				for z in [-0.36, 0.36]:
					_piece(corps, BoxMesh, Vector3(0.08, 0.76, 0.08), Vector3(x, 0.38, z), bois_sombre)
			var lettre := _piece(corps, BoxMesh, Vector3(0.32, 0.01, 0.24), Vector3(-0.2, 0.83, 0.05), papier)
			lettre.rotation.y = 0.3
			_piece(corps, CylinderMesh, Vector3(0.04, 0.03, 0.04), Vector3(-0.12, 0.845, 0.08), _materiau(Color(0.62, 0.12, 0.14), false))
			_piece(corps, CylinderMesh, Vector3(0.05, 0.18, 0.05), Vector3(0.5, 0.91, -0.2), papier)
			var flamme := StandardMaterial3D.new()
			flamme.albedo_color = Color(1.0, 0.8, 0.4)
			flamme.emission_enabled = true
			flamme.emission = Color(1.0, 0.7, 0.3)
			flamme.emission_energy_multiplier = 2.5
			_piece(corps, SphereMesh, Vector3(0.04, 0.07, 0.04), Vector3(0.5, 1.04, -0.2), flamme)
			rayon_col = 0.8
		"panneau":
			_piece(corps, CylinderMesh, Vector3(0.08, 1.8, 0.08), Vector3(0.0, 0.9, 0.0), bois_sombre)
			_piece(corps, BoxMesh, Vector3(1.0, 0.35, 0.06), Vector3(0.2, 1.5, 0.0), bois)
			rayon_col = 0.2
		"pupitre":
			_piece(corps, CylinderMesh, Vector3(0.1, 1.0, 0.1), Vector3(0.0, 0.5, 0.0), bois_sombre)
			var dessus := _piece(corps, BoxMesh, Vector3(0.6, 0.05, 0.45), Vector3(0.0, 1.05, 0.0), bois)
			dessus.rotation.x = -0.4
			var livre := _piece(corps, BoxMesh, Vector3(0.5, 0.04, 0.36), Vector3(0.0, 1.1, 0.02), papier)
			livre.rotation.x = -0.4
			rayon_col = 0.35
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = rayon_col
	f.height = 1.2
	col.shape = f
	col.position.y = 0.6
	corps.add_child(col)
	add_child(corps)
	_marquer_bati(pos, Vector2.ONE * rayon_col * 2.0, Color(0.55, 0.55, 0.58), true)
	return corps


## Un morceau de forme simple (BoxMesh, CylinderMesh, PrismMesh, SphereMesh) de taille « t ».
func _piece(parent: Node3D, genre, t: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var mesh: PrimitiveMesh = genre.new()
	if mesh is CylinderMesh:
		mesh.top_radius = t.x
		mesh.bottom_radius = t.z
		mesh.height = t.y
	elif mesh is SphereMesh:
		mesh.radius = t.x
		mesh.height = t.y * 2.0
	else:
		mesh.size = t
	mesh.material = mat
	m.mesh = mesh
	m.position = pos
	parent.add_child(m)
	return m


## « invite » et « action » : un PNJ qui sert aussi de lieu (décider d'un sort, ouvrir sa cage),
## pour n'avoir qu'une seule interaction à cet endroit.
## Marché noir (Voies et arsenal › Marchands selon l'alignement) : objets Maudits,
## vendus seulement si le héros de tête est Chaos ; les autres sont éconduits, poliment.
func _marche_noir(pos: Vector3) -> void:
	var Al := load("res://scripts/systeme/alignement.gd")
	_ajouter_pnj("Varn, intendant du Marché noir", PackedStringArray(), pos, Color(0.32, 0.10, 0.14), 0.0, "soldat",
		"E : parler", func():
			if Al.alignement_chef() == "chaos":
				await _dire("Varn", ["Tu as l'air de quelqu'un qui sait ce que valent les choses. Regarde, mais ne touche qu'avec tes Éclats."])
				await load("res://scripts/systeme/boutique.gd").ouvrir(self, "marche_noir")
			else:
				await _dire("Varn", ["Je vends des restes de ravitaillement. Rien d'intéressant pour des gens comme toi.",
					"(Il ne parle franchement qu'à un héros de tête Chaos, alignement −40 ou moins.)"]))


func _ajouter_pnj(nom: String, lignes: PackedStringArray, pos: Vector3, couleur: Color, errance := 0.0, modele := "", invite := "", action := Callable()) -> Node3D:
	# « modele » : une apparence humaine (apparences.json) ou un modèle du catalogue (modeles.json).
	# Sans fichier, une capsule de la couleur donnée le remplace.
	var pnj := Node3D.new()
	pnj.set_script(Pnj)
	pnj.nom = nom
	pnj.lignes = lignes
	pnj.position = pos
	pnj.errance = errance
	if invite != "":
		pnj.invite = invite
	pnj.action = action
	var visuel: Node3D = null
	if modele != "":
		if not Personnages.apparence(modele).is_empty():
			visuel = Personnages.creer(modele, true)
		else:
			visuel = Modeles.instancier(modele, hash(nom))
	if visuel:
		pnj.add_child(visuel)
		pnj.visuel = visuel
		if visuel.has_meta("taille"):
			pnj.hauteur_nom = maxf((visuel.get_meta("taille") as Vector3).y + 0.4, 2.0)
	else:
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
	# Ses postes de travail (donnees/routines.json) : ni herbes hautes ni fleurs n'y poussent,
	# sinon elles traversent ses jambes quand il s'accroupit.
	for etape in Pnj.routine(nom) + [{"vers": [pos.x, pos.z]}]:
		var v = etape.get("vers") if etape is Dictionary else null
		if v is Array and v.size() >= 2:
			carte.append({"type": "poste", "pos": Vector3(float(v[0]), 0.0, float(v[1])), "rayon": 1.3})
	return pnj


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
	passage.body_entered.connect(func(corps: Node3D) -> void:
		if corps.is_in_group("heros"):
			Partie.changer_zone(get_tree(), zone_cible, arrivee))


## Ennemis dont la défaite change le décor de la zone : elle est reconstruite au retour du combat.
var rebatir_apres: Array = []


## Après un combat gagné : les ennemis vaincus (ou bêtes parties) quittent la carte.
func retirer_vaincus() -> void:
	for n in get_children():
		if n.has_meta("id_ennemi"):
			var id := str(n.get_meta("id_ennemi"))
			if id in Partie.ennemis_vaincus or id in Partie.sauvages_partis:
				carte = carte.filter(func(e): return e.get("noeud") != n)
				n.queue_free()


## Le groupe peut-il frapper le premier contre cet ennemi ? (infiltration réussie). Une zone le redéfinit.
func surprise_contre(_id: String) -> bool:
	return false


## Une bête de la faune touche le héros : combat contre elle (false si impossible pour l'instant).
func lancer_rencontre(id: String, groupe: String) -> bool:
	if not rencontre_possible():
		return false
	var h: Node = heros if heros != null else get_tree().get_first_node_in_group("heros")
	h.bloque = true
	Partie.combat_surprise = false
	Partie.lancer_combat(get_tree(), chemin_scene(), h.global_position, id, groupe)
	return true


func _ajouter_ennemi(id: String, pos: Vector3, groupe: String, visuel: Node3D = null, rayon_contact := 1.0) -> void:
	# Ennemi visible sur la carte : le toucher lance le combat contre son groupe
	# (donnees/groupes.json). Il fait une petite ronde.
	if id in Partie.ennemis_vaincus or id in Partie.sauvages_partis:
		return
	var infos := Donnees.entree("groupes", "groupes", groupe)
	var nom: String = infos.get("nom", "Ennemis")
	var couleur := Donnees.couleur(infos.get("couleur"), Color(0.55, 0.18, 0.20))
	var ennemi := Node3D.new()
	ennemi.position = pos
	ennemi.set_meta("id_ennemi", id)
	ennemi.set_meta("groupe", groupe)  # lu par les outils (tests/inventaire_xp.gd)
	# Le chef du groupe montre le visage du groupe : modèle VRoid s'il a une apparence, sinon capsule.
	var membres: Array = infos.get("ennemis", [])
	var perso: Node3D = null
	var immobile := visuel != null
	if visuel:
		ennemi.add_child(visuel)
		membres = []
	var bete := false
	for m in membres:
		var idm: String = str(m.get("id", "")) if m is Dictionary else str(m)
		var ap := Personnages.apparence_combattant(idm) if idm != "" else ""
		if ap != "":
			perso = Personnages.creer(ap, true)
			break
		# Une bête ou un monstre : son modèle animé (donnees/modeles.json).
		var nom_modele := str(m.get("animal", "")) if m is Dictionary else ""
		if nom_modele == "" and idm != "":
			nom_modele = str(Donnees.entree("combattants", "combattants", idm).get("modele", ""))
		if nom_modele != "":
			perso = Modeles.instancier(nom_modele, hash(id))
			if perso:
				bete = true
				if bool(Modeles.entree(nom_modele).get("vole", false)):
					perso.position.y = 1.2
				break
	var anims: AnimationPlayer = null
	if perso:
		ennemi.add_child(perso)
		if bete:
			Modeles.jouer(perso, "Walk")
		else:
			anims = Personnages.animations_de(perso)
			if anims and anims.has_animation("Walk"):
				anims.play("Walk")
	elif not immobile:
		var corps := MeshInstance3D.new()
		var capsule := CapsuleMesh.new()
		capsule.radius = 0.35
		capsule.height = 1.5
		capsule.material = _materiau(couleur)
		corps.mesh = capsule
		corps.position.y = 0.75
		ennemi.add_child(corps)
	# Un corps solide (SUIVI P-118) : pendant le répit ou un dialogue, le héros ne traverse plus le
	# modèle ; il reste au bord, dans la zone de contact, et le combat part dès que c'est permis.
	var rayon_corps := _rayon_corps(perso if perso else visuel, ennemi)
	var corps_solide := AnimatableBody3D.new()
	corps_solide.name = "Corps"
	var forme_corps := CollisionShape3D.new()
	var cylindre := CylinderShape3D.new()
	cylindre.radius = rayon_corps
	cylindre.height = 1.6
	forme_corps.shape = cylindre
	forme_corps.position.y = 0.8
	corps_solide.add_child(forme_corps)
	ennemi.add_child(corps_solide)
	rayon_contact = maxf(rayon_contact, rayon_corps + RAYON_CONTACT_MARGE)
	var zone_contact := Area3D.new()
	var forme := CollisionShape3D.new()
	var sphere := SphereShape3D.new()
	sphere.radius = rayon_contact
	forme.shape = sphere
	forme.position.y = 0.8
	zone_contact.add_child(forme)
	ennemi.add_child(zone_contact)
	add_child(ennemi)
	carte.append({"type": "ennemi", "noeud": ennemi, "texte": nom, "sauvage": bool(infos.get("sauvage", false))})
	if immobile:
		# Un gardien ne fait pas de ronde : il respire, lentement.
		var souffle := create_tween().set_loops()
		souffle.tween_property(visuel, "scale", Vector3(1.0, 1.02, 1.0), 2.5).set_trans(Tween.TRANS_SINE)
		souffle.tween_property(visuel, "scale", Vector3.ONE, 2.5).set_trans(Tween.TRANS_SINE)
		ennemi.set_meta("ronde", souffle)
	else:
		_ronde_ennemi(ennemi, perso, pos)
	zone_contact.body_entered.connect(func(corps_touche: Node3D) -> void:
		if corps_touche.is_in_group("heros"):
			_contact_ennemi(ennemi, zone_contact, id, groupe))


## Rayon du corps solide d'un ennemi de la carte : la moitié de la largeur de son modèle, entre 0,35 et 0,8 m.
const RAYON_CONTACT_MARGE := 0.6
static func _rayon_corps(modele: Node3D, repere: Node3D) -> float:
	if modele == null:
		return 0.35
	var demi: float = load("res://scripts/monde/faune.gd").demi_longueur(modele, repere)
	return clampf(demi * 0.6, 0.35, 0.8)


## Le héros touche un ennemi de la carte : le contact lance toujours le combat (SUIVI P-89).
## Si une rencontre est impossible pour l'instant (répit d'après combat, dialogue, pause, rencontres
## coupées), on attend : le combat part dès que c'est permis, si le héros touche toujours l'ennemi.
## Avant, le contact était perdu : le héros restait collé à l'ennemi sans combat (body_entered ne se
## redéclenche pas tant qu'on ne ressort pas de la zone).
func _contact_ennemi(ennemi: Node3D, zone_contact: Area3D, id: String, groupe: String) -> void:
	if zone_contact.has_meta("contact_en_attente"):
		return
	zone_contact.set_meta("contact_en_attente", true)
	while not rencontre_possible():
		if not is_inside_tree() or not is_instance_valid(zone_contact) or not zone_contact.is_inside_tree():
			if is_instance_valid(zone_contact):
				zone_contact.remove_meta("contact_en_attente")
			return
		await get_tree().physics_frame
	if not is_instance_valid(zone_contact):
		return
	zone_contact.remove_meta("contact_en_attente")
	if not zone_contact.is_inside_tree() or not zone_contact.monitoring or not zone_contact.overlaps_body(heros):
		return
	if is_instance_valid(ennemi) and ennemi.has_meta("ronde"):
		var ronde: Tween = ennemi.get_meta("ronde")
		if ronde:
			ronde.kill()
	zone_contact.set_deferred("monitoring", false)
	heros.bloque = true
	Partie.combat_surprise = surprise_contre(id)
	Partie.lancer_combat(get_tree(), chemin_scene(), heros.global_position, id, groupe)


## Une rencontre peut-elle se lancer maintenant ? (même règle pour la faune, les rondes et les ennemis de la carte)
func rencontre_possible() -> bool:
	if not is_inside_tree():
		return false
	var h: Node = heros if heros != null else get_tree().get_first_node_in_group("heros")
	return h != null and not Partie.sans_rencontres and not Partie.en_repit() and not h.bloque and not get_tree().paused


## Ronde d'un ennemi de la carte : un aller-retour de 3 m de chaque côté, raccourci pour ne pas
## traverser un mur, une maison ou un rocher (SUIVI P-25). Le monde physique ne voit les solides
## qu'après une image de physique : on attend avant de mesurer.
func _ronde_ennemi(ennemi: Node3D, perso: Node3D, pos: Vector3) -> void:
	await get_tree().physics_frame
	if not is_instance_valid(ennemi) or not ennemi.is_inside_tree() or ennemi.has_meta("ronde"):
		return
	# Posé contre un tronc ou un mur : on le décale vers la place libre la plus proche.
	var libre := Pas.place_libre(ennemi, ennemi.global_position)
	if not libre.is_equal_approx(ennemi.global_position):
		ennemi.global_position = libre
		pos = ennemi.position
	var axe := global_transform.basis * Vector3.RIGHT
	var droite := Pas.portee(ennemi, ennemi.global_position, axe, 3.0)
	var gauche := Pas.portee(ennemi, ennemi.global_position, -axe, 3.0)
	ennemi.set_meta("ronde_portee", [gauche, droite])
	if droite + gauche < 0.5:
		return
	var ronde := create_tween().set_loops()
	ennemi.set_meta("ronde", ronde)
	if perso:
		# Le modèle se tourne dans le sens de sa ronde.
		ronde.tween_callback(func(): perso.rotation.y = PI / 2.0)
	ronde.tween_property(ennemi, "position:x", pos.x + droite, maxf(0.3, 2.0 * droite / 3.0)).set_trans(Tween.TRANS_SINE)
	if perso:
		ronde.tween_callback(func(): perso.rotation.y = -PI / 2.0)
	ronde.tween_property(ennemi, "position:x", pos.x - gauche, maxf(0.3, 2.0 * (droite + gauche) / 3.0)).set_trans(Tween.TRANS_SINE)
	if perso:
		ronde.tween_callback(func(): perso.rotation.y = PI / 2.0)
	ronde.tween_property(ennemi, "position:x", pos.x, maxf(0.3, 2.0 * gauche / 3.0)).set_trans(Tween.TRANS_SINE)


# --- Secrets : gravures des bâtisseurs et coffres ---

## Une gravure des bâtisseurs (donnees/gravures.json) : se lit, et se note dans le journal.
func _gravure(id: String, pos: Vector3, tourne := 0.0) -> void:
	var g := Donnees.entree("gravures", "gravures", id)
	if g.is_empty():
		return
	_objet_a_lire("stele", pos, tourne)
	var deja: bool = Partie.drapeaux.get("gravure_" + id, false)
	_ajouter_lieu(str(g.get("nom", "Gravure")), PackedStringArray(g.get("lignes", [])), pos + Vector3(0.0, 0.0, 0.4),
		"E : relire" if deja else "E : lire", func():
			if not Partie.drapeaux.get("gravure_" + id, false):
				Partie.drapeaux["gravure_" + id] = true
				Journal.info("Gravure trouvée : %s." % g.get("nom", id)), 2.3)


## Un coffre : s'ouvre une fois (drapeau coffre_<id>). contenu : {objet: quantité, "eclats": n}.
## « enferme » : le coffre est derrière un obstacle (niche des pouvoirs de terrain) ; on ne peut
## l'ouvrir qu'une fois l'obstacle levé (appeler alors corps.get_meta("liberer")). SUIVI P-59.
func _coffre(id: String, pos: Vector3, contenu: Dictionary, angle := 0.0, enferme := false) -> StaticBody3D:
	var ouvert: bool = Partie.drapeaux.get("coffre_" + id, false)
	# Les pièces de panoplie ne sont plus dans les coffres : chacune est gardée par une bête de chasse (Chasses).
	var sans_pano := {}
	for o in contenu:
		if not str(o).begins_with("pano_"):
			sans_pano[o] = contenu[o]
	contenu = sans_pano
	var corps := StaticBody3D.new()
	corps.position = pos
	corps.rotation.y = angle
	corps.set_meta("coffre", id)
	# Carte du sergent (Dabrel interrogé) : les coffres non ouverts des étages 1 et 2 sont sur la carte.
	if not ouvert and Partie.inventaire.has("carte_dabrel") and load("res://scripts/systeme/butin.gd").numero_etage(Partie.zone) <= 2:
		carte.append({"type": "lieu", "noeud": corps, "texte": "Coffre (carte du sergent)"})
	var charniere := _caisse_coffre(corps, ouvert)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.1, 0.8, 0.7)
	col.shape = f
	col.position.y = 0.4
	corps.add_child(col)
	add_child(corps)
	if ouvert:
		return corps
	var ref := {}
	var rendre_ouvrable := func() -> void:
		if ref.has("lieu"):
			return
		ref.lieu = _lieu_du_coffre(id, pos, contenu, charniere, ref, corps)
	if enferme:
		corps.set_meta("liberer", rendre_ouvrable)
	else:
		rendre_ouvrable.call()
	return corps


func _lieu_du_coffre(id: String, pos: Vector3, contenu: Dictionary, charniere: Node3D, ref: Dictionary, corps_coffre: Node3D) -> Node:
	return _ajouter_lieu("Coffre", PackedStringArray(), pos + Vector3(0.0, 0.0, 0.0), "E : ouvrir", func():
		Partie.drapeaux["coffre_" + id] = true
		Sons.jouer("coffre")
		# Coffre vidé : il quitte la carte et la boussole (repère de la carte du sergent compris), SUIVI P-63.
		for i in range(carte.size() - 1, -1, -1):
			var x = carte[i]
			if x is Dictionary and (x.get("noeud") == corps_coffre or x.get("noeud") == ref.get("lieu")):
				carte.remove_at(i)
		create_tween().tween_property(charniere, "rotation:x", -1.9, 0.5).set_trans(Tween.TRANS_BACK)
		var gains: PackedStringArray = []
		for o in contenu:
			if o == "eclats":
				Partie.ajouter_argent(int(contenu[o]))
				gains.append("%d Éclats" % int(contenu[o]))
			else:
				Partie.ajouter_objet(str(o), int(contenu[o]))
				if str(o).begins_with("pano_"):
					var r: Array = Partie.drapeaux.get("panoplie_recues", [])
					r.append(str(o))
					Partie.drapeaux["panoplie_recues"] = r
				gains.append("%s × %d" % [Donnees.entree("objets", "objets", str(o)).get("nom", o), int(contenu[o])])
		Journal.info("Coffre %s : %s." % [id, ", ".join(gains)])
		var Hud = load("res://scripts/interface/hud.gd")
		if get_tree().get_first_node_in_group("hud") != null:
			Hud.notifier(get_tree(), "Coffre : %s" % ", ".join(gains))
		else:
			var boite = get_tree().get_first_node_in_group("boite_dialogue")
			if boite:
				boite.ouvrir("Coffre", PackedStringArray(["Le couvercle grince.", "Reçu : %s." % ", ".join(gains)]))
				await boite.termine
		ref.lieu.queue_free(), 1.2)


## Caisse faite de boîtes. Rend la charnière du couvercle.
func _caisse_coffre(corps: Node3D, ouvert: bool) -> Node3D:
	var bois := _materiau(Color(0.45, 0.30, 0.18))
	var fer := _materiau(Color(0.36, 0.36, 0.38))
	var caisse := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(1.1, 0.6, 0.7)
	b.material = bois
	caisse.mesh = b
	caisse.position.y = 0.3
	corps.add_child(caisse)
	for x in [-0.42, 0.42]:
		var bande := MeshInstance3D.new()
		var bb := BoxMesh.new()
		bb.size = Vector3(0.08, 0.64, 0.74)
		bb.material = fer
		bande.mesh = bb
		bande.position = Vector3(x, 0.3, 0.0)
		corps.add_child(bande)
	# Le couvercle, pivoté autour de son bord arrière.
	var charniere := Node3D.new()
	charniere.position = Vector3(0.0, 0.6, -0.35)
	corps.add_child(charniere)
	var couvercle := MeshInstance3D.new()
	var bc := BoxMesh.new()
	bc.size = Vector3(1.14, 0.16, 0.74)
	bc.material = bois
	couvercle.mesh = bc
	couvercle.position = Vector3(0.0, 0.08, 0.35)
	charniere.add_child(couvercle)
	var serrure := MeshInstance3D.new()
	var bs := BoxMesh.new()
	bs.size = Vector3(0.16, 0.18, 0.05)
	bs.material = _materiau(Color(0.78, 0.64, 0.32))
	serrure.mesh = bs
	serrure.position = Vector3(0.0, 0.0, 0.73)
	couvercle.add_child(serrure)
	if ouvert:
		charniere.rotation.x = -1.9
	return charniere


## Cristal de palier : posé à l'arrivée de chaque étage. Le toucher ouvre ce palier pour toujours,
## et permet de rejoindre en quelques secondes n'importe quel autre palier déjà ouvert.
func _cristal_palier(pos: Vector3) -> void:
	var id_etage := Etages.etage_de_scene(chemin_scene())
	if id_etage == "":
		return
	Partie.drapeaux["palier_" + id_etage] = true
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var socle := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.7
	c.bottom_radius = 0.9
	c.height = 0.4
	c.material = _materiau(Color(0.62, 0.62, 0.60))
	socle.mesh = c
	socle.position.y = 0.2
	corps.add_child(socle)
	var cristal := MeshInstance3D.new()
	var pr := PrismMesh.new()
	pr.size = Vector3(0.7, 1.8, 0.7)
	pr.material = Silhouettes.lumineux(Color(0.62, 0.89, 0.88), 1.6)
	cristal.mesh = pr
	cristal.position.y = 1.4
	corps.add_child(cristal)
	var col := CollisionShape3D.new()
	var f := CylinderShape3D.new()
	f.radius = 0.8
	f.height = 2.4
	col.shape = f
	col.position.y = 1.2
	corps.add_child(col)
	var l := OmniLight3D.new()
	l.light_color = Color(0.62, 0.89, 0.88)
	l.light_energy = 1.2
	l.omni_range = 6.0
	l.position.y = 1.6
	corps.add_child(l)
	var tw := create_tween().set_loops()
	tw.tween_property(cristal, "rotation:y", TAU, 6.0).from(0.0)
	carte.append({"type": "passage", "pos": pos, "texte": "Palier", "ouvert": true})
	_ajouter_lieu("Cristal de palier", PackedStringArray(), pos, "E : voyager", func(): await _voyager(id_etage), 2.6)
	# Après le reste de la zone (feu de camp compris) : la scène à écouter se pose à l'écart (SUIVI P-82).
	_appeles_palier.call_deferred(id_etage, pos)


## Les autres Appelés au palier (donnees/paliers.json). En Solitaire, ceux qu'on a délivrés attendent là
## et racontent leur route ; en Compagnie, une petite scène entre deux Appelés de l'équipe, une fois.
func _appeles_palier(id_etage: String, pos: Vector3) -> void:
	if Partie.mode_solo == "seul":
		var eq := Partie.equipe_active()
		var absents: Array = []
		for id in Donnees.valeur("groupes", "equipe_depart", []):
			if not str(id) in eq:
				absents.append(str(id))
		var rencontres := ["appele_delivre", "appele_bassins", "appele_fracture"]
		var k := 0
		for i in mini(absents.size(), rencontres.size()):
			if not Partie.drapeaux.get(rencontres[i], false):
				continue
			var id: String = absents[i]
			var lignes := _replique_palier(Donnees.valeur("paliers", "solitaire", {}).get(id, {}).get(id_etage, []))
			if lignes.is_empty():
				continue
			var nom := Partie.nom_heros(str(id))
			var p := _place_libre(pos + Vector3(-2.4 + 2.4 * k, 0.0, 2.6), 1.2)
			_ajouter_pnj(nom, PackedStringArray(lignes), p, Color(0.62, 0.89, 0.88), 0.0, Personnages.apparence_combattant(id))
			k += 1
		return
	var cle := "scene_palier_" + id_etage
	if Partie.drapeaux.get(cle, false):
		return
	var eq2 := Partie.equipe_active()
	for sc in Donnees.valeur("paliers", "compagnie", {}).get(id_etage, []):
		var paire: Array = sc.get("paire", [])
		if paire.all(func(x): return str(x) in eq2):
			var noms := paire.map(func(x): return Partie.nom_heros(str(x)))
			var scene: Dictionary = sc
			# Un lambda garde la valeur d'une variable locale au moment où il est créé : le lieu passe
			# donc par un dictionnaire, rempli après coup.
			var ici := {}
			ici.lieu = _scene_a_ecouter(paire, "%s et %s" % noms, _place_libre(pos + Vector3(0.0, 0.0, 3.2), 3.5, true), func():
				if Partie.drapeaux.get(cle, false):
					await _dire("Palier", ["Ils se taisent. Tout a été dit pour cette fois."])
					return
				Partie.drapeaux[cle] = true
				_dissiper_spectres(ici.get("lieu"))
				var bloc: Array = []
				var qui := ""
				for l in scene.get("lignes", []):
					if str(l[0]) != qui and not bloc.is_empty():
						await _dire(qui, bloc)
						bloc = []
					qui = str(l[0])
					bloc.append(str(l[1]))
				if not bloc.is_empty():
					await _dire(qui, bloc))
			return


## Une scène à écouter (SUIVI P-82) : tant qu'elle n'a pas été vue, les héros qui la jouent sont là en
## formes spectrales (silhouettes lumineuses qui se font face), sous un titre lisible. Écouter les dissipe.
func _scene_a_ecouter(ids: Array, titre: String, pos: Vector3, action: Callable) -> Node3D:
	var lieu := _ajouter_lieu(titre, PackedStringArray(), pos, "E : écouter", action, 0.0)
	lieu.add_to_group("scene_a_ecouter")
	var spectre := ShaderMaterial.new()
	spectre.shader = load("res://shaders/spectre.gdshader")
	var n := ids.size()
	for i in n:
		var corps: Node3D = Personnages.creer(Personnages.apparence_combattant(str(ids[i])), true)
		# Sans modèle (fichier absent) : une silhouette simple, pour que la scène se voie quand même.
		if corps == null or corps.find_children("*", "GeometryInstance3D", true, false).is_empty():
			if corps:
				corps.free()
			corps = Node3D.new()
			var forme := MeshInstance3D.new()
			var capsule := CapsuleMesh.new()
			capsule.radius = 0.3
			capsule.height = 1.7
			forme.mesh = capsule
			forme.position.y = 0.85
			corps.add_child(forme)
		corps.name = "Spectre_%s" % str(ids[i])
		corps.add_to_group("spectre")
		# En demi-cercle, tournés l'un vers l'autre.
		var a := (float(i) - (n - 1) / 2.0) * 1.1
		corps.position = Vector3(a, 0.0, 0.0)
		corps.rotation.y = -PI / 2.0 if a < 0.0 else PI / 2.0
		for m in corps.find_children("*", "GeometryInstance3D", true, false):
			(m as GeometryInstance3D).material_override = spectre
			(m as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lieu.add_child(corps)
	var lueur := OmniLight3D.new()
	lueur.name = "Lueur"
	lueur.light_color = Color(0.62, 0.89, 0.88)
	lueur.light_energy = 0.9
	lueur.omni_range = 4.0
	lueur.shadow_enabled = false
	lueur.position.y = 1.2
	lueur.add_to_group("spectre")
	lieu.add_child(lueur)
	# Le titre, lisible même près d'un feu : grand, cerné, au-dessus des têtes.
	var t := Label3D.new()
	t.name = "TitreScene"
	t.text = titre
	t.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	t.font = load("res://scripts/systeme/charte.gd").police("titre_sc")
	t.font_size = 46
	t.outline_size = 16
	t.fixed_size = true
	t.pixel_size = Pnj.PIXEL_FIXE * 1.15
	t.modulate = Color(0.80, 0.97, 0.96)
	t.outline_modulate = Color(0.04, 0.06, 0.09, 0.95)
	t.position.y = 2.45
	t.no_depth_test = true
	t.render_priority = 10
	t.outline_render_priority = 9
	t.visibility_range_end = 12.0
	t.visibility_range_end_margin = 2.0
	t.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	t.add_to_group("spectre")
	lieu.add_child(t)
	return lieu


## La scène est écoutée : les formes spectrales s'effacent.
func _dissiper_spectres(lieu: Node3D) -> void:
	if lieu == null or not is_instance_valid(lieu):
		return
	for s in lieu.get_children():
		if s.is_in_group("spectre"):
			if s is Node3D and not s is Light3D:
				var tw := create_tween()
				tw.tween_property(s, "scale", Vector3(1.0, 1.15, 1.0), 0.6)
				tw.tween_callback(s.queue_free)
			else:
				s.queue_free()


## Alignement moyen de l'équipe : bon, neutre ou chaos.
func _alignement_equipe() -> String:
	var eq := Partie.equipe_active()
	if eq.is_empty():
		return "neutre"
	var t := 0
	for h in eq:
		t += Partie.jauge_alignement(str(h))
	var m := float(t) / eq.size()
	return "bon" if m >= Partie.SEUIL_ALIGNEMENT else ("chaos" if m <= -Partie.SEUIL_ALIGNEMENT else "neutre")


## Première variante dont la condition tient : si (drapeau vrai), si_non (drapeau faux), si_valeur [drapeau, valeur].
func _replique_palier(variantes: Array) -> Array:
	for v in variantes:
		if v.has("si") and not Partie.drapeaux.get(str(v.si), false):
			continue
		if v.has("si_non") and Partie.drapeaux.get(str(v.si_non), false):
			continue
		if v.has("si_valeur") and str(Partie.drapeaux.get(str(v.si_valeur[0]), "")) != str(v.si_valeur[1]):
			continue
		if v.has("alignement") and _alignement_equipe() != str(v.alignement):
			continue
		if v.has("au_moins_sorts") and Partie.compter_sorts(str(v.au_moins_sorts[0])) < int(v.au_moins_sorts[1]):
			continue
		return v.get("lignes", [])
	return []


## Habitant d'un hameau dont la réplique suit les choix (donnees/rumeurs.json › hameaux › cle).
func _rumeur(cle: String) -> void:
	var h: Dictionary = Donnees.valeur("rumeurs", "hameaux", {}).get(cle, {})
	if h.is_empty():
		return
	var lignes := _replique_palier(h.get("variantes", []))
	if lignes.is_empty():
		return
	var p: Array = h.get("pos", [0, 0, 0])
	var nom_r := str(h.get("nom", "Habitant"))
	var lieu_r := nom_lieu() if has_method("nom_lieu") else ""
	# Ce qu'on a entendu est rangé dans le journal (onglet Rumeurs), sous l'habitant qui l'a dit.
	var noter := func():
		var r: Dictionary = Partie.drapeaux.get("rumeurs", {})
		var cle_r := str(hash(lignes))
		if r.has(cle_r):
			return
		r[cle_r] = {"nom": nom_r, "lieu": lieu_r, "lignes": lignes, "ordre": Time.get_unix_time_from_system()}
		Partie.drapeaux["rumeurs"] = r
		load("res://scripts/interface/hud.gd").notifier(get_tree(), "Noté dans le journal : ce qu'a dit %s" % nom_r)
	_ajouter_pnj(nom_r, PackedStringArray(lignes), Vector3(float(p[0]), float(p[1]), float(p[2])),
		Color(0.55, 0.50, 0.42), 1.5, str(h.get("modele", "pnj_cave")), "", noter)


func _voyager(ici: String) -> void:
	var options := []
	var cibles := []
	for id in Etages.etages():
		if id == ici or not Partie.drapeaux.get("palier_" + str(id), false):
			continue
		var t: Array = Etages.troncons(str(id))
		if t.is_empty():
			continue
		options.append({"texte": str(Etages.etage(str(id)).get("nom", id)), "detail": "Arriver au palier, près de l'escalier."})
		cibles.append(str(t[0].get("scene", "")))
	if options.is_empty():
		await _dire("Cristal de palier", ["Le cristal bourdonne doucement. Il attend d'autres paliers pour leur répondre."])
		return
	options.append({"texte": "Rester ici", "detail": ""})
	var i := await _demander_choix("Cristal de palier", "Le cristal répond aux autres paliers que tu as déjà touchés.", options, true)
	if i < 0 or i >= cibles.size():
		return
	Partie.sauver(chemin_scene(), heros.global_position)
	Partie.changer_zone(get_tree(), cibles[i], "depart")


func _demander_choix(t: String, txt: String, opts: Array, peut_annuler := false) -> int:
	return await load("res://scripts/systeme/boite_choix.gd").demander(self, t, txt, opts, peut_annuler)


## Feu de camp : on s'y repose (tout le groupe retrouve ses PV) et la partie est sauvegardée.
## Les bêtes et patrouilles battues reviennent d'elles-mêmes après un moment (Partie.reapparitions).
func _feu_de_camp(pos: Vector3) -> void:
	var feu := StaticBody3D.new()
	feu.position = pos
	var forme := CollisionShape3D.new()
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.55
	cyl.height = 0.5
	forme.shape = cyl
	forme.position.y = 0.25
	feu.add_child(forme)
	var pierre := _materiau(Color(0.42, 0.41, 0.40))
	var bois := _materiau(Color(0.30, 0.20, 0.13))
	for i in 8:
		var a := TAU * i / 8.0
		var p := MeshInstance3D.new()
		var sp := SphereMesh.new()
		sp.radius = 0.16
		sp.height = 0.22
		sp.material = pierre
		p.mesh = sp
		p.position = Vector3(cos(a) * 0.55, 0.08, sin(a) * 0.55)
		feu.add_child(p)
	for i in 3:
		var buche := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.07
		c.bottom_radius = 0.08
		c.height = 0.8
		c.material = bois
		buche.mesh = c
		buche.rotation = Vector3(deg_to_rad(70.0), TAU * i / 3.0, 0.0)
		buche.position.y = 0.15
		feu.add_child(buche)
	var flamme := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.38, 0.6, 0.38)
	var mf := StandardMaterial3D.new()
	mf.albedo_color = Color(1.0, 0.62, 0.22)
	mf.emission_enabled = true
	mf.emission = Color(1.0, 0.5, 0.15)
	mf.emission_energy_multiplier = 2.5
	mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	pm.material = mf
	flamme.mesh = pm
	flamme.position.y = 0.42
	feu.add_child(flamme)
	var t := flamme.create_tween().set_loops()
	t.tween_property(flamme, "scale", Vector3(1.1, 1.25, 1.1), 0.35).set_trans(Tween.TRANS_SINE)
	t.tween_property(flamme, "scale", Vector3(0.9, 0.85, 0.9), 0.4).set_trans(Tween.TRANS_SINE)
	var lum := OmniLight3D.new()
	lum.light_color = Color(1.0, 0.65, 0.35)
	lum.light_energy = 1.6
	lum.omni_range = 6.0
	lum.position.y = 0.9
	feu.add_child(lum)
	add_child(feu)
	_ajouter_lieu("Feu de camp", PackedStringArray([
		"Des braises tenues vivantes par d'autres passants. Il reste du bois sec à côté.",
		"Le groupe souffle un moment. Les blessures se referment. La partie est sauvegardée.",
	]), pos + Vector3(0.0, 0.0, 0.9), "E : se reposer", func():
		Partie.reposer()
		Partie.sauver(chemin_scene(), heros.global_position), 1.4)


## Lance l'action d'un PNJ ou d'un lieu et rend la main au héros à la fin, même si l'action
## a retiré le lieu entre-temps (objet ramassé, pierre soulevée).
func executer_action(action: Callable, h: Node, lieu: Node) -> void:
	await action.call()
	if is_instance_valid(h) and h.is_inside_tree():
		h.bloque = false
	if is_instance_valid(lieu) and lieu.is_inside_tree():
		lieu.fin_action()


## Un endroit libre près de « voulu » : hors des chemins, loin du cœur et des objets déjà posés.
## Enclume où un forgeron travaille les pièces (scripts/systeme/forge.gd) : forge jusqu'à « limite »,
## remodelage, gravure, démontage. « condition » peut la fermer (rend un texte de refus, ou "").
func _enclume_forge(forgeron: String, voulu: Vector3, limite: int, condition := Callable()) -> void:
	var pos := _place_libre(voulu, 1.6)
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var socle := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.6, 0.6, 0.6)
	b.material = _materiau(Color(0.36, 0.27, 0.18))
	socle.mesh = b
	socle.position.y = 0.3
	corps.add_child(socle)
	var e := MeshInstance3D.new()
	var be := PrismMesh.new()
	be.size = Vector3(1.1, 0.32, 0.42)
	be.left_to_right = 0.15
	be.material = _materiau(Color(0.20, 0.20, 0.22))
	e.mesh = be
	e.position.y = 0.76
	corps.add_child(e)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.1, 0.9, 0.6)
	col.shape = f
	col.position.y = 0.45
	corps.add_child(col)
	_ajouter_lieu("Enclume de %s" % forgeron.get_slice(",", 0), PackedStringArray(), pos, "E : forger", func():
		if condition.is_valid():
			var refus: String = await condition.call()
			if refus != "":
				await _dire(forgeron.get_slice(",", 0), [refus])
				return
		await load("res://scripts/systeme/forge.gd").ouvrir(self, forgeron, limite), 1.2)
	# Le tableau de chasse de l'étage se tient près de l'enclume.
	_tableau_chasse(_place_libre(pos + Vector3(2.6, 0.0, 0.8), 1.6))


# --- Chasses (donnees/chasses.json) : bêtes de chasse qui gardent les pièces de panoplie ---

func _nom_zone() -> String:
	var sc: Script = get_script()
	return sc.resource_path.get_file().get_basename() if sc else ""


## Tableau de chasse : les 4 bêtes de l'étage, avec l'indice de chacune. Lire une chasse l'accepte.
func _tableau_chasse(pos: Vector3) -> void:
	var id_etage := Etages.etage_de_scene(chemin_scene())
	if id_etage == "":
		var t := Etages.troncon_de_scene(scene_file_path)
		if not t.is_empty():
			id_etage = Etages.etage_de_scene(str(t.scene_etage))
	if id_etage == "" or Chasses.de_l_etage(id_etage).is_empty():
		return
	var corps := StaticBody3D.new()
	corps.position = pos
	corps.rotation.y = randf_range(-0.3, 0.3)
	add_child(corps)
	var bois := _materiau(Color(0.42, 0.29, 0.17))
	for x in [-0.7, 0.7]:
		var poteau := MeshInstance3D.new()
		var bp := BoxMesh.new()
		bp.size = Vector3(0.12, 1.8, 0.12)
		bp.material = bois
		poteau.mesh = bp
		poteau.position = Vector3(x, 0.9, 0.0)
		corps.add_child(poteau)
	var planche := MeshInstance3D.new()
	var bpl := BoxMesh.new()
	bpl.size = Vector3(1.6, 0.9, 0.06)
	bpl.material = bois
	planche.mesh = bpl
	planche.position = Vector3(0.0, 1.35, 0.0)
	corps.add_child(planche)
	var papier := _materiau(Color(0.86, 0.80, 0.64))
	var k := 0
	for id in Chasses.de_l_etage(id_etage):
		var feuille := MeshInstance3D.new()
		var bf := BoxMesh.new()
		bf.size = Vector3(0.3, 0.36, 0.02)
		bf.material = papier if Chasses.etat(str(id)) != "finie" else _materiau(Color(0.45, 0.20, 0.18))
		feuille.mesh = bf
		feuille.position = Vector3(-0.54 + k * 0.36, 1.35 + (0.06 if k % 2 == 0 else -0.06), 0.045)
		feuille.rotation.z = (k % 3 - 1) * 0.08
		corps.add_child(feuille)
		k += 1
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(1.6, 1.8, 0.3)
	col.shape = f
	col.position.y = 0.9
	corps.add_child(col)
	_ajouter_lieu("Tableau de chasse", PackedStringArray(), pos, "E : lire", func(): await _lire_tableau(id_etage), 1.9)


func _lire_tableau(id_etage: String) -> void:
	while true:
		var ids := Chasses.de_l_etage(id_etage)
		var opts: Array = []
		for id in ids:
			var c := Chasses.chasse(str(id))
			var e := Chasses.etat(str(id))
			var piece := ""
			for r in c.get("recompense", {}):
				if str(r).begins_with("pano_"):
					piece = str(Donnees.entree("objets", "objets", str(r)).get("nom", r))
			var etat_txt: String = {"en_cours": "En cours : suis ses traces.", "finie": "Chassée."}.get(e, "Lire l'avis pour accepter la chasse.")
			opts.append({"texte": "%s%s" % [c.get("nom", id), {"en_cours": "  · en cours", "finie": "  · chassée"}.get(e, "")],
				"detail": ("Garde : %s · " % piece if piece != "" else "") + etat_txt})
		opts.append({"texte": "Partir", "detail": "Laisser les avis où ils sont."})
		var i := await _demander_choix("Tableau de chasse", "Des avis cloués à la hâte. Chaque bête garde une pièce d'équipement qu'on ne trouve nulle part ailleurs.", opts, true)
		if i < 0 or i >= ids.size():
			return
		var id := str(ids[i])
		var c := Chasses.chasse(id)
		match Chasses.etat(id):
			"finie":
				await _dire("Tableau de chasse", ["%s : l'avis est barré d'une croix rouge. Elle est tombée." % c.get("nom", id)])
			"en_cours":
				await _dire("Tableau de chasse", [str(c.get("indice", ""))])
			_:
				Chasses.accepter(id)
				Journal.info("Chasse acceptée : %s." % id)
				await _dire("Tableau de chasse", [str(c.get("indice", "")), "Tu arraches l'avis. La bête t'attend désormais là-bas : suis ses traces."])


## Les bêtes de chasse en cours dans cette zone : la bête, plus grande que nature, et sa piste.
## Une bête battue : la récompense arrive au retour du combat.
func _chasses_zone() -> void:
	_eclats_voie_zone()
	_empire_zone()
	_terrain_zone()
	_reveil_zone()
	_foyer_zone()
	_rodeur_zone()
	for id in Chasses.de_la_zone(_nom_zone()):
		if Chasses.etat(id) != "en_cours":
			continue
		var c := Chasses.chasse(id)
		if ("chasse_" + id) in Partie.ennemis_vaincus:
			_recompense_chasse.call_deferred(id)
			continue
		var p0: Array = c.get("pos", [0, 0])
		var p := _place_libre(Vector3(float(p0[0]), 0.0, float(p0[1])), 2.6)
		_ajouter_ennemi("chasse_" + id, p, str(c.get("groupe", "")), null, 1.4)
		var coul := Elements.couleur(str(c.get("element", "neutre")))
		for n in get_children():
			if n.has_meta("id_ennemi") and str(n.get_meta("id_ennemi")) == "chasse_" + id:
				for m in n.get_children():
					if m is Node3D and not m is Area3D:
						(m as Node3D).scale *= 1.45
				EvolutionVisuel._particules(n, Vector3(0.0, 0.9, 0.0), 14, 1.4, [Color(coul, 0.9), Color(1.0, 0.85, 0.45, 0.6)], 0.09, 0.9, Vector2(0.2, 0.5))
		_piste(p, coul)


## L'Empire réagit aux choix (donnees/empire.json) : relève au haut de l'escalier d'un gardien libéré,
## escalier des soldats fermé par un gardien honoré, chasseurs d'Appelés après un gardien absorbé,
## représailles à l'étage 4 après la révolte des Cavés.
func _empire_zone() -> void:
	var zone := _nom_zone()
	var e := Empire.etage_escalier(zone)
	if e != "":
		var info: Dictionary = Empire.etages().get(e, {})
		var nom_g := str(info.get("nom_gardien", "le gardien"))
		var pt: Vector3 = points_arrivee.get("escalier", points_arrivee.get("depart", Vector3.ZERO))
		pt.y = 0.0
		var cote := Vector3(5.0, 0.0, -5.0) if pt.x <= 0.0 else Vector3(-5.0, 0.0, -5.0)
		match Empire.sort_dessous(e):
			"libere":
				_ajouter_ennemi("releve_" + e, _place_libre(pt + cote * 1.4, 3.0), str(info.get("releve", "")))
				_avis_imperial(_place_libre(pt + cote * 0.6, 1.6), "Marches piétinées", PackedStringArray([
					"Des traces de bottes toutes fraîches dans les marches. Depuis que %s est libre, plus rien ne garde cet escalier." % nom_g,
					"L'Empire en a profité : une relève est montée par ici, et elle tient le haut des marches."]))
			"honore":
				_avis_imperial(_place_libre(pt + cote * 0.6, 1.6), "Escalier des soldats", PackedStringArray([
					"Le passage que prenaient les soldats est fermé. En dessous, %s veille toujours à son poste." % nom_g,
					"Aucune relève impériale n'est montée par ici, et aucun chasseur non plus."]))
		if Empire.chasseurs_actifs(e):
			_avis_imperial(_place_libre(pt - cote * 0.6, 1.6), "Avis de prime", PackedStringArray([
				"« Prime de l'Empire des Cendres pour tout Appelé ramené au Faîte. Vivant de préférence. »",
				"Le sceau est frais. Ce que tu as absorbé leur fait peur : des chasseurs rôdent à cet étage."]))
	var ec := Empire.etage_chasseurs(zone)
	if ec != "" and Empire.chasseurs_actifs(ec):
		var ch: Dictionary = Empire.etages()[ec].get("chasseurs", {})
		var p0: Array = ch.get("pos", [0, 0])
		_ajouter_ennemi("chasseurs_" + ec, _place_libre(Vector3(float(p0[0]), 0.0, float(p0[1])), 3.0), str(ch.get("groupe", "")))
	if Empire.represailles_actives():
		var r := Empire.represailles()
		var zones: Dictionary = r.get("zones", {})
		if zones.has(zone):
			var p1: Array = zones[zone]
			_ajouter_ennemi("represailles_" + zone, _place_libre(Vector3(float(p1[0]), 0.0, float(p1[1])), 3.0), str(r.get("groupe", "")))
		if str(r.get("avis", "")) == zone:
			var pt2: Vector3 = points_arrivee.get("escalier", points_arrivee.get("depart", Vector3.ZERO))
			pt2.y = 0.0
			_avis_imperial(_place_libre(pt2 + Vector3(0.0, 0.0, -4.0), 1.6), "Avis de représailles", PackedStringArray([
				"« Les Cavés de la Fracture se sont soulevés. En représailles, la garnison des Fournaises est doublée. »",
				"Les patrouilles sont plus nombreuses, et elles ont ordre de ne laisser passer personne."]))


## Une bannière impériale plantée dans le sol, avec son texte à lire.
func _avis_imperial(pos: Vector3, titre: String, lignes: PackedStringArray) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var mat_mat := _materiau(Color(0.22, 0.2, 0.2))
	var hampe := MeshInstance3D.new()
	var cy := CylinderMesh.new()
	cy.top_radius = 0.05
	cy.bottom_radius = 0.06
	cy.height = 2.4
	cy.material = mat_mat
	hampe.mesh = cy
	hampe.position = Vector3(0.0, 1.2, 0.0)
	corps.add_child(hampe)
	var traverse := MeshInstance3D.new()
	var bt := BoxMesh.new()
	bt.size = Vector3(0.9, 0.06, 0.06)
	bt.material = mat_mat
	traverse.mesh = bt
	traverse.position = Vector3(0.0, 2.3, 0.0)
	corps.add_child(traverse)
	var toile := MeshInstance3D.new()
	var bx := BoxMesh.new()
	bx.size = Vector3(0.8, 1.2, 0.03)
	bx.material = _materiau(Color(0.36, 0.07, 0.09))
	toile.mesh = bx
	toile.position = Vector3(0.0, 1.66, 0.04)
	corps.add_child(toile)
	# L'emblème : un losange de cendre au centre de la bannière.
	var embleme := MeshInstance3D.new()
	var be := BoxMesh.new()
	be.size = Vector3(0.28, 0.28, 0.02)
	be.material = _materiau(Color(0.12, 0.1, 0.1), false)
	embleme.mesh = be
	embleme.rotation.z = PI / 4.0
	embleme.position = Vector3(0.0, 1.75, 0.065)
	corps.add_child(embleme)
	var col := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = 0.25
	sh.height = 2.4
	col.shape = sh
	col.position = Vector3(0.0, 1.2, 0.0)
	corps.add_child(col)
	_ajouter_lieu(titre, lignes, pos + Vector3(0.0, 0.0, 0.6), "E : lire", Callable(), 2.6)


## Éclats de Voie (chasses.json › eclats_voie) : un éclat de cristal discret, qui ouvre une Voie avancée.
func _eclats_voie_zone() -> void:
	var table: Dictionary = Donnees.valeur("chasses", "eclats_voie", {})
	for id in table:
		var ec: Dictionary = table[id]
		if str(ec.get("zone", "")) != _nom_zone() or Partie.drapeaux.get("eclat_voie_" + str(id), false):
			continue
		var p0: Array = ec.get("pos", [0, 0])
		var pos := _place_libre(Vector3(float(p0[0]), 0.0, float(p0[1])), 2.0)
		var cristal := MeshInstance3D.new()
		var pr := PrismMesh.new()
		pr.size = Vector3(0.22, 0.55, 0.22)
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.62, 0.89, 0.88, 0.85)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.emission_enabled = true
		m.emission = Color(0.62, 0.89, 0.88)
		m.emission_energy_multiplier = 1.4
		pr.material = m
		cristal.mesh = pr
		cristal.position = pos + Vector3(0.0, 0.45, 0.0)
		add_child(cristal)
		var tw := cristal.create_tween().set_loops()
		tw.tween_property(cristal, "rotation:y", TAU, 4.0).as_relative()
		var idv := str(id)
		var ref := {}
		ref.lieu = _lieu_discret("Éclat de cristal", PackedStringArray(), pos, "E : ramasser", func():
			Partie.drapeaux["eclat_voie_" + idv] = true
			Partie.ajouter_objet("eclat_voie_" + idv, 1)
			Sons.jouer("coffre")
			cristal.queue_free()
			var o := Donnees.entree("objets", "objets", "eclat_voie_" + idv)
			Journal.info("Éclat de Voie trouvé : %s." % idv)
			await _dire("Éclat de cristal", ["Reçu : %s." % o.get("nom", idv), str(o.get("desc", ""))])
			if ref.lieu:
				ref.lieu.queue_free(), 1.4)


## Traces de pas qui partent vers le centre de la zone et mènent à la bête.
func _piste(lieu: Vector3, coul: Color) -> void:
	var dir := (-lieu).normalized() if lieu.length() > 1.0 else Vector3(1.0, 0.0, 0.0)
	var cote := Vector3(-dir.z, 0.0, dir.x)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(coul.darkened(0.55), 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.emission_enabled = true
	mat.emission = coul
	mat.emission_energy_multiplier = 0.9
	var demi: float = taille_terrain / 2.0 - 1.0
	for k in 12:
		var d := 3.0 + k * 1.8
		var p := lieu + dir * d + cote * (0.35 if k % 2 == 0 else -0.35) + cote * sin(k * 0.7) * 0.9
		if absf(p.x) > demi or absf(p.z) > demi:
			break
		# Une empreinte fendue (deux onglons), tournée vers la bête.
		for doigt: float in [-1.0, 1.0]:
			var trace := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.07
			cyl.bottom_radius = 0.07
			cyl.height = 0.02
			cyl.radial_segments = 8
			cyl.material = mat
			trace.mesh = cyl
			trace.scale = Vector3(1.0, 1.0, 2.0)
			trace.position = p + cote * doigt * 0.08 + Vector3(0.0, 0.025, 0.0)
			trace.rotation.y = atan2(dir.x, dir.z) + doigt * 0.12
			trace.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(trace)


func _recompense_chasse(id: String) -> void:
	if Chasses.etat(id) != "en_cours":
		return
	var gains := Chasses.recompenser(id)
	Partie.Plateforme.debloquer_succes("premiere_chasse")
	if Chasses.toutes().keys().all(func(k): return Chasses.etat(str(k)) == "finie"):
		Partie.Plateforme.debloquer_succes("tableau_complet")
	Journal.info("Chasse %s finie : %s." % [id, ", ".join(gains)])
	await get_tree().create_timer(0.8).timeout
	Sons.jouer("coffre")
	await _dire("Chasse", ["%s ne rôdera plus. Le trophée est à toi." % Chasses.chasse(id).get("nom", id), "Reçu : %s." % ", ".join(gains)])


func _place_libre(voulu: Vector3, rayon := 3.0, hors_solides := false) -> Vector3:
	var demi: float = taille_terrain / 2.0 - 3.0
	for anneau in 8:
		for k in maxi(1, anneau * 6):
			var a := TAU * k / maxf(1.0, anneau * 6.0)
			var p := voulu + Vector3(cos(a), 0.0, sin(a)) * anneau * 2.0
			if absf(p.x) > demi or absf(p.z) > demi or sur_chemin(p, 1.5) or pres_du_coeur(p, 3.0):
				continue
			var libre := true
			for n in get_children():
				if n is Node3D and not n is MultiMeshInstance3D and not n is Light3D and n.name != "Sol" \
						and Vector2(n.position.x - p.x, n.position.z - p.z).length() < rayon:
					libre = false
					break
			if libre and hors_solides and _dans_un_solide(p, rayon * 0.5):
				libre = false
			if libre:
				return p
	return voulu


## Le point est-il dans l'emprise d'un objet solide de la zone (maison, étal, enclume…), à « marge » près ?
## Lit les boîtes de collision posées par _poser(…, solide = true).
func _dans_un_solide(p: Vector3, marge := 0.5) -> bool:
	for corps in get_children():
		if not corps is StaticBody3D:
			continue
		for cs in corps.get_children():
			if not cs is CollisionShape3D or not cs.shape is BoxShape3D:
				continue
			var demi: Vector3 = (cs.shape as BoxShape3D).size / 2.0
			# Le sol (et tout ce qui ne dépasse pas du sol) n'est pas un obstacle.
			if corps.position.y + cs.position.y + demi.y <= 0.05:
				continue
			var local: Vector3 = (corps.transform * cs.transform).affine_inverse() * p
			if absf(local.x) <= demi.x + marge and absf(local.z) <= demi.z + marge:
				return true
	return false


## Le passage caché de l'étage (gardiens.json) : une porte scellée des bâtisseurs, qui s'ouvre avec
## un fragment de sceau (un gardien honoré) ou une créature éveillée à l'élément de l'étage.
## Derrière : une bête rare, éveillée, qu'on peut apprivoiser, et un objet venu du Dehors.
func _passage_cache(id: String, voulu: Vector3, element: String, rare: Dictionary, objet_dehors: String) -> void:
	var pos := _place_libre(voulu, 3.2)
	var ouvert: bool = Partie.drapeaux.get("passage_" + id, false)
	var pierre := _materiau(Color(0.30, 0.30, 0.33))
	var runes := StandardMaterial3D.new()
	runes.albedo_color = Elements.couleur(element)
	runes.emission_enabled = true
	runes.emission = Elements.couleur(element)
	runes.emission_energy_multiplier = 1.5
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	# Deux piliers et un linteau ; la dalle de cristal bouche l'arche tant qu'elle est scellée.
	for x in [-1.3, 1.3]:
		_piece(corps, BoxMesh, Vector3(0.5, 2.6, 0.6), Vector3(x, 1.3, 0.0), pierre)
	_piece(corps, BoxMesh, Vector3(3.1, 0.45, 0.7), Vector3(0.0, 2.8, 0.0), pierre)
	_piece(corps, BoxMesh, Vector3(0.9, 0.08, 0.02), Vector3(0.0, 2.8, 0.36), runes)
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = Vector3(3.1, 3.0, 0.7) if not ouvert else Vector3(0.5, 3.0, 0.6)
	col.shape = f
	col.position = Vector3(0.0, 1.5, 0.0) if not ouvert else Vector3(-1.3, 1.5, 0.0)
	corps.add_child(col)
	if not ouvert:
		var dalle := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(2.1, 2.55, 0.2)
		var verre := StandardMaterial3D.new()
		verre.albedo_color = Color(Elements.couleur(element), 0.55)
		verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		verre.emission_enabled = true
		verre.emission = Elements.couleur(element) * 0.5
		b.material = verre
		dalle.mesh = b
		dalle.position = Vector3(0.0, 1.28, 0.0)
		corps.add_child(dalle)
		_marquer_bati(pos, Vector2(3.0, 1.0), Color(0.5, 0.5, 0.54))
		_lieu_discret("Porte scellée", PackedStringArray(), pos + Vector3(0.0, 0.0, 1.4), "E : examiner", func():
			var cle := Partie.ouvre_sceau(element)
			if cle == "":
				await _dire("Porte scellée", ["Une arche des bâtisseurs, bouchée par une dalle de cristal. Le même sceau que celui des gardiens.",
					"Rien ne bouge quand tu la pousses. Il faudrait la clé d'un gardien… ou une bête qui parle la langue de cet étage."])
				return
			Partie.drapeaux["passage_" + id] = true
			if cle == "fragment":
				await _dire("Porte scellée", ["Le fragment de sceau s'allume dans ta main. La dalle répond, se fend, et tombe en poussière de cristal."])
			else:
				await _dire("Porte scellée", ["%s pose le museau contre le cristal. La dalle reconnaît l'élément de l'étage, et s'efface." % cle])
			recharger(), 1.8, 1.4)
		return
	# Ouvert : la bête rare garde ce qu'il y a derrière.
	var groupe := "rare_" + id
	if Donnees.entree("groupes", "groupes", groupe).is_empty():
		var fiche := Donnees.entree("animaux", "animaux", str(rare.animal))
		var nom := str(fiche.get("eveils", {}).get(element, fiche.get("nom", rare.animal)))
		Donnees.ajouter("groupes", "groupes", groupe, {
			"nom": "%s, bête rare" % nom, "couleur": "#%s" % Elements.couleur(element).to_html(false), "sauvage": true, "niveau_fixe": true,
			"xp": int((10 + 6 * int(rare.niveau)) * 1.5), "menace": "moderee", "max": 1,
			"ennemis": [{"animal": rare.animal, "niveau": int(rare.niveau), "eveil": element}],
		})
	var visuel := Modeles.instancier(str(rare.animal), hash(id))
	_ajouter_ennemi("rare_" + id, pos + Vector3(0.0, 0.0, -2.2), groupe, visuel, 1.2)
	_coffre("passage_" + id, pos + Vector3(1.6, 0.0, -3.2), {objet_dehors: 1, "grand_baume": 1}, PI)
	_stele_voie_secrete("passage_" + id, pos + Vector3(-1.8, 0.0, -3.4))


## Voie secrète (voies.json › condition.lieu) : une stèle des bâtisseurs, derrière la porte scellée.
## La lire donne l'objet qui ouvre la Voie à tous les héros.
func _stele_voie_secrete(lieu: String, pos: Vector3) -> void:
	for k in Donnees.table("voies", "voies"):
		var v: Dictionary = Donnees.entree("voies", "voies", str(k))
		var cond: Dictionary = v.get("condition", {})
		if str(cond.get("lieu", "")) != lieu:
			continue
		var obj := str(cond.get("objet", ""))
		var corps := StaticBody3D.new()
		corps.position = pos
		add_child(corps)
		var cristal := StandardMaterial3D.new()
		cristal.albedo_color = Color(0.62, 0.89, 0.88, 0.8)
		cristal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		cristal.emission_enabled = true
		cristal.emission = Color(0.62, 0.89, 0.88)
		cristal.emission_energy_multiplier = 0.9 if int(Partie.inventaire.get(obj, 0)) > 0 else 1.8
		_piece(corps, BoxMesh, Vector3(1.0, 1.7, 0.25), Vector3(0.0, 0.85, 0.0), cristal)
		_piece(corps, BoxMesh, Vector3(1.3, 0.2, 0.5), Vector3(0.0, 0.1, 0.0), _materiau(Color(0.30, 0.30, 0.33)))
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(1.3, 1.8, 0.5)
		col.shape = f
		col.position = Vector3(0.0, 0.9, 0.0)
		corps.add_child(col)
		var nom_v := str(v.get("nom", k))
		_lieu_discret("Stèle des bâtisseurs", PackedStringArray(), pos + Vector3(0.0, 0.0, 1.0), "E : lire", func():
			if int(Partie.inventaire.get(obj, 0)) > 0:
				await _dire("Stèle des bâtisseurs", ["Les gravures sont éteintes. Tu en portes la copie : la Voie du %s est à toi." % nom_v])
				return
			Partie.ajouter_objet(obj, 1)
			Partie.drapeaux["voie_secrete_" + str(k)] = true
			Partie.Plateforme.debloquer_succes("voie_secrete")
			Sons.jouer("coffre")
			Journal.info("Voie secrète trouvée : %s." % k)
			await _dire("Stèle des bâtisseurs", ["Une plaque de cristal gravée de gestes : des mains qui parlent à la pierre, et la pierre qui se lève.",
				"Les gravures passent dans ta paume. Une Voie oubliée s'ouvre : le %s. N'importe quel héros peut la prendre (Équipe › Voies)." % nom_v]), 1.6)


## Un lieu discret : pas d'icône sur la carte, on ne le trouve qu'en passant tout près (traces, secrets).
func _lieu_discret(nom: String, lignes: PackedStringArray, pos: Vector3, invite: String, action: Callable, rayon := 1.6, hauteur_nom := 1.0) -> Node3D:
	var lieu := Node3D.new()
	lieu.set_script(Pnj)
	lieu.nom = nom
	lieu.hauteur_nom = hauteur_nom
	lieu.lignes = lignes
	lieu.invite = invite
	lieu.rayon = rayon
	lieu.se_tourne = false
	lieu.action = action
	lieu.position = pos
	add_child(lieu)
	return lieu


## Une bête éveillée (combat unique, plus fort, qu'on ne peut pas apprivoiser) : une fois vaincue,
## son repaire livre un butin (un coffre, à sa place).
func _elite(id: String, pos: Vector3, groupe: String, butin: Dictionary) -> void:
	if id in Partie.ennemis_vaincus:
		_coffre("elite_" + id, pos, butin)
	else:
		_ajouter_ennemi(id, pos, groupe)


## Dit quelques lignes dans la boîte de dialogue et attend qu'on les ferme.
func _dire(nom: String, lignes: Array) -> void:
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	if boite == null or lignes.is_empty():
		return
	boite.ouvrir(nom, PackedStringArray(lignes))
	await boite.termine


## Un choix qui engage chaque Appelé de l'équipe (alignement) : delta > 0 vers Bon, < 0 vers Chaos.
func _choix_equipe(nom: String, valeur, delta: int) -> void:
	for id in Partie.equipe_active():
		Partie.choix_heros(str(id), nom, valeur, delta)


# --- Pouvoirs de terrain et énigmes des éléments (donnees/terrain.json) ---

## Obstacles et énigme de la zone, d'après terrain.json (zone = nom du script de zone).
func _terrain_zone() -> void:
	var zone := _nom_zone()
	for id in Terrain.obstacles_de(zone):
		var o: Dictionary = Donnees.entree("terrain", "obstacles", id)
		var p0: Array = o.get("pos", [0, 0])
		_obstacle_element(id, Vector3(float(p0[0]), 0.0, float(p0[1])), str(o.get("element", "feu")), o.get("contenu", {}))
	for id in Terrain.enigmes_de(zone):
		_enigme_vasques(id, Donnees.entree("terrain", "enigmes", id))


## Comme _place_libre, mais loin aussi de tout ce qui est marqué sur la carte (eau, bâtiments, escaliers) :
## une niche ou des vasques ne doivent ni tomber dans une mare ni couper un bâtiment.
func _place_terrain(voulu: Vector3, rayon: float) -> Vector3:
	var demi: float = taille_terrain / 2.0 - rayon - 1.0
	for anneau in 12:
		for k in maxi(1, anneau * 6):
			var a := TAU * k / maxf(1.0, anneau * 6.0)
			var p := voulu + Vector3(cos(a), 0.0, sin(a)) * anneau * 2.0
			if absf(p.x) > demi or absf(p.z) > demi or sur_chemin(p, rayon * 0.6) or pres_du_coeur(p, rayon + 2.0):
				continue
			if _pres_du_bati(p, rayon):
				continue
			var libre := true
			for n in get_children():
				if n is Node3D and not n is MultiMeshInstance3D and not n is Light3D and n.name != "Sol" \
						and Vector2(n.position.x - p.x, n.position.z - p.z).length() < rayon:
					libre = false
					break
			if libre:
				return p
	return _place_libre(voulu, rayon)


func _pres_du_bati(p: Vector3, marge: float) -> bool:
	for b in carte:
		if str(b.get("type", "")) != "bati":
			continue
		var c: Vector3 = b.pos
		var t: Vector2 = b.taille / 2.0 + Vector2(marge, marge)
		if b.get("rond", false):
			if Vector2((p.x - c.x) / t.x, (p.z - c.z) / t.y).length() < 1.0:
				return true
		elif absf(p.x - c.x) < t.x and absf(p.z - c.z) < t.y:
			return true
	return false


## L'angle qui tourne l'ouverture d'une niche (son +Z) vers le centre de la zone.
func _angle_vers_centre(pos: Vector3) -> float:
	var d := -Vector3(pos.x, 0.0, pos.z)
	return atan2(d.x, d.z) if d.length() > 0.1 else 0.0


## Un obstacle élémentaire : une niche de pierre fermée par un obstacle (ronces, rocher, grille…)
## qu'une créature de l'équipe qui parle l'élément ouvre. Le coffre est dedans. La Faune, elle,
## suit une piste : le coffre est enterré et n'apparaît qu'une fois trouvé.
func _obstacle_element(id: String, voulu: Vector3, element: String, contenu: Dictionary) -> void:
	var pos := _place_terrain(voulu, 2.4)
	var angle := _angle_vers_centre(pos)
	var base := Basis(Vector3.UP, angle)
	var ouvert: bool = Partie.drapeaux.get("terrain_" + id, false)
	var pv := Terrain.pouvoir(element)
	var coul := Elements.couleur(element)
	var coffre: StaticBody3D = null
	if element != "faune":
		var niche := StaticBody3D.new()
		niche.position = pos
		niche.rotation.y = angle
		add_child(niche)
		var pierre := _materiau(Color(0.33, 0.31, 0.30))
		_piece(niche, BoxMesh, Vector3(3.0, 1.9, 0.5), Vector3(0.0, 0.95, -1.0), pierre)
		for x in [-1.3, 1.3]:
			_piece(niche, BoxMesh, Vector3(0.5, 1.9, 2.2), Vector3(x, 0.95, 0.0), pierre)
		_piece(niche, BoxMesh, Vector3(3.1, 0.25, 2.4), Vector3(0.0, 2.0, 0.0), pierre)
		for d in [[Vector3(3.0, 1.9, 0.5), Vector3(0.0, 0.95, -1.0)], [Vector3(0.5, 1.9, 2.2), Vector3(-1.3, 0.95, 0.0)], [Vector3(0.5, 1.9, 2.2), Vector3(1.3, 0.95, 0.0)]]:
			var col := CollisionShape3D.new()
			var f := BoxShape3D.new()
			f.size = d[0]
			col.shape = f
			col.position = d[1]
			niche.add_child(col)
		_marquer_bati(pos, Vector2(3.0, 2.4), Color(0.45, 0.43, 0.42))
		coffre = _coffre("terrain_" + id, pos + base * Vector3(0.0, 0.0, -0.35), contenu, angle, not ouvert)
	elif ouvert:
		_coffre("terrain_" + id, pos, contenu, angle)
	if ouvert:
		return
	var obstacle := StaticBody3D.new()
	obstacle.position = pos + base * Vector3(0.0, 0.0, 1.0 if element != "faune" else 0.0)
	obstacle.rotation.y = angle
	add_child(obstacle)
	_visuel_obstacle(obstacle, element, coul)
	if element != "faune":
		var col := CollisionShape3D.new()
		var f := BoxShape3D.new()
		f.size = Vector3(2.2, 1.9, 0.5)
		col.shape = f
		col.position = Vector3(0.0, 0.95, 0.0)
		obstacle.add_child(col)
	var ref := {}
	ref.lieu = _lieu_discret(str(pv.get("obstacle", "Obstacle")), PackedStringArray(), pos + base * Vector3(0.0, 0.0, 1.9 if element != "faune" else 1.2),
			"E : examiner", func():
		var c := Terrain.porte_parole(element)
		if c.is_empty():
			await _dire(str(pv.get("obstacle", "")), [str(pv.get("examen", "")), str(pv.get("indice", ""))])
			return
		Partie.drapeaux["terrain_" + id] = true
		Sons.jouer("coffre")
		var nom: String = load("res://scripts/creatures/creature.gd").nom(c)
		var parts := EvolutionVisuel._particules(self, obstacle.position + Vector3(0.0, 0.9, 0.0), 40, 1.2, [Color(coul, 0.95), Color(1.0, 0.9, 0.6, 0.6)], 0.14, 1.0, Vector2(1.0, 2.5))
		parts.one_shot = true
		parts.emitting = true
		create_tween().tween_property(obstacle, "scale", Vector3(1.0, 0.02, 1.0), 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		Journal.info("Pouvoir de terrain : %s ouvre %s (%s)." % [nom, id, element])
		ref.lieu.queue_free()
		await _dire(str(pv.get("obstacle", "")), [str(pv.get("reussite", "%s")) % nom])
		if is_instance_valid(obstacle):
			obstacle.queue_free()
		# L'obstacle levé, le coffre de la niche s'ouvre enfin.
		if coffre and is_instance_valid(coffre) and coffre.has_meta("liberer"):
			(coffre.get_meta("liberer") as Callable).call()
		if element == "faune":
			_coffre("terrain_" + id, pos, contenu, angle)
		if Terrain.obstacles_ouverts() >= Donnees.table("terrain", "obstacles").size():
			Partie.Plateforme.debloquer_succes("tous_obstacles"), 1.5, 1.2)


## L'allure de chaque obstacle (formes simples, couleurs de l'élément), dans le repère de la niche.
func _visuel_obstacle(o: Node3D, element: String, coul: Color) -> void:
	match element:
		"feu":
			var ronce := _materiau(Color(0.20, 0.17, 0.12))
			var pointe := _materiau(Color(0.48, 0.16, 0.10))
			for i in 9:
				var b := _piece(o, BoxMesh, Vector3(0.09, 2.2, 0.09), Vector3(-0.9 + i * 0.22, 0.95, sin(i * 1.7) * 0.15), ronce)
				b.rotation.z = (0.55 if i % 2 == 0 else -0.55) + sin(i) * 0.2
			for i in 12:
				_piece(o, BoxMesh, Vector3(0.05, 0.18, 0.05), Vector3(-1.0 + i * 0.18, 0.3 + fmod(i * 0.61, 1.4), 0.12), pointe)
		"eau":
			var verre := StandardMaterial3D.new()
			verre.albedo_color = Color(coul.darkened(0.15), 0.8)
			verre.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			verre.emission_enabled = true
			verre.emission = coul * 0.2
			_piece(o, BoxMesh, Vector3(2.15, 1.95, 0.25), Vector3(0.0, 0.98, 0.0), verre)
			var ecume := _materiau(Color(0.85, 0.92, 1.0))
			_piece(o, BoxMesh, Vector3(2.2, 0.15, 0.6), Vector3(0.0, 0.07, 0.15), ecume)
		"terre":
			var roc := _materiau(Color(0.46, 0.38, 0.30))
			var _m1 := _piece(o, SphereMesh, Vector3(1.15, 0.95, 0.0), Vector3(0.0, 0.95, 0.0), roc)
			_m1.scale = Vector3(1.0, 1.0, 0.45)
			_piece(o, BoxMesh, Vector3(0.06, 1.7, 0.6), Vector3(0.05, 0.95, 0.0), _materiau(Color(0.10, 0.08, 0.07), false))
		"vent":
			var cendre := _materiau(Color(0.62, 0.60, 0.58))
			var _m2 := _piece(o, SphereMesh, Vector3(1.2, 0.9, 0.0), Vector3(0.0, 0.35, 0.0), cendre)
			_m2.scale = Vector3(1.0, 1.0, 0.5)
			var _m3 := _piece(o, SphereMesh, Vector3(0.7, 0.6, 0.0), Vector3(0.35, 1.15, -0.05), cendre)
			_m3.scale = Vector3(1.0, 1.0, 0.5)
			var _m4 := _piece(o, SphereMesh, Vector3(0.6, 0.5, 0.0), Vector3(-0.5, 1.0, 0.0), cendre)
			_m4.scale = Vector3(1.0, 1.0, 0.5)
		"foudre":
			var fer := _materiau(Color(0.30, 0.30, 0.33))
			for i in 7:
				_piece(o, CylinderMesh, Vector3(0.05, 1.9, 0.05), Vector3(-0.9 + i * 0.3, 0.95, 0.0), fer)
			for y in [0.35, 1.55]:
				_piece(o, BoxMesh, Vector3(2.1, 0.1, 0.1), Vector3(0.0, y, 0.0), fer)
			var eteint := _materiau(Color(coul.darkened(0.6)))
			_piece(o, SphereMesh, Vector3(0.18, 0.22, 0.0), Vector3(0.0, 2.35, 0.1), eteint)
			_piece(o, BoxMesh, Vector3(0.04, 0.5, 0.04), Vector3(0.0, 2.05, 0.1), _materiau(Color(0.72, 0.45, 0.25)))
		"flore":
			var morte := _materiau(Color(0.42, 0.40, 0.37))
			for i in 11:
				var r := _piece(o, CylinderMesh, Vector3(0.06, 2.1, 0.1), Vector3(-0.95 + i * 0.19, 0.95, sin(i * 2.3) * 0.12), morte)
				r.rotation.z = sin(i * 1.3) * 0.5
				r.rotation.x = cos(i * 0.9) * 0.2
		"faune":
			var terre := _materiau(Color(0.36, 0.27, 0.19))
			var _m5 := _piece(o, SphereMesh, Vector3(1.0, 0.25, 0.0), Vector3(0.0, 0.0, 0.0), terre)
			_m5.scale = Vector3(1.0, 1.0, 0.8)
			var trace := _materiau(Color(0.22, 0.16, 0.11), false)
			for i in 10:
				var a := TAU * i / 10.0
				var _m6 := _piece(o, BoxMesh, Vector3(0.12, 0.03, 0.18), Vector3(cos(a) * 1.5, 0.02, sin(a) * 1.5), trace)
				_m6.rotation.y = -a


## Énigme de l'étage : des vasques marquées d'un élément, chacune avec sa loi (maître, proie, nourricier,
## ce qu'elle nourrit, ce qu'elle ne peut entamer). On y verse l'élément d'une créature de l'équipe.
## Une erreur éteint toutes les vasques. Toutes allumées : le coffre de l'énigme s'ouvre au centre.
func _enigme_vasques(id: String, e: Dictionary) -> void:
	var p0: Array = e.get("pos", [0, 0])
	var centre := _place_terrain(Vector3(float(p0[0]), 0.0, float(p0[1])), 3.8)
	var resolue: bool = Partie.drapeaux.get("enigme_" + id, false)
	var vasques: Array = e.get("vasques", [])
	var n := vasques.size()
	var pierre := _materiau(Color(0.36, 0.35, 0.36))
	var regles: Dictionary = Donnees.table("terrain", "regles_vasques")
	var allumees: Array = []
	var flammes: Array = []
	allumees.resize(n)
	allumees.fill(resolue)
	_marquer_bati(centre, Vector2(5.0, 5.0), Color(0.48, 0.47, 0.50), true)
	# La gravure, au centre ; le coffre prend sa place une fois l'énigme résolue.
	var socle := StaticBody3D.new()
	socle.position = centre
	add_child(socle)
	_piece(socle, CylinderMesh, Vector3(0.7, 0.25, 0.8), Vector3(0.0, 0.12, 0.0), pierre)
	if resolue:
		_coffre("enigme_" + id, centre + Vector3(0.0, 0.25, 0.0), e.get("contenu", {}))
	else:
		_piece(socle, BoxMesh, Vector3(0.9, 1.1, 0.2), Vector3(0.0, 0.8, 0.0), pierre)
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 0.8
		f.height = 1.4
		col.shape = f
		col.position.y = 0.7
		socle.add_child(col)
		var lignes: Array = e.get("gravure", []).duplicate()
		_lieu_discret("Gravure des bâtisseurs", PackedStringArray(), centre + Vector3(0.0, 0.0, 1.2), "E : lire", func():
			await _dire("Gravure des bâtisseurs", lignes), 1.4, 1.5)
	for i in n:
		var v: Dictionary = vasques[i]
		var marque := str(v.get("marque", "feu"))
		var regle := str(v.get("regle", "maitre"))
		var a := TAU * i / float(n) + PI / float(n)
		var pos := centre + Vector3(cos(a), 0.0, sin(a)) * 2.6
		var corps := StaticBody3D.new()
		corps.position = pos
		add_child(corps)
		_piece(corps, CylinderMesh, Vector3(0.28, 0.8, 0.36), Vector3(0.0, 0.4, 0.0), pierre)
		_piece(corps, CylinderMesh, Vector3(0.55, 0.22, 0.35), Vector3(0.0, 0.9, 0.0), pierre)
		var rune := StandardMaterial3D.new()
		rune.albedo_color = Elements.couleur(marque)
		rune.emission_enabled = true
		rune.emission = Elements.couleur(marque)
		rune.emission_energy_multiplier = 1.2
		var _m7 := _piece(corps, BoxMesh, Vector3(0.22, 0.22, 0.03), Vector3(0.0, 0.5, 0.37), rune)
		_m7.rotation.z = PI / 4.0
		var col := CollisionShape3D.new()
		var f := CylinderShape3D.new()
		f.radius = 0.55
		f.height = 1.0
		col.shape = f
		col.position.y = 0.5
		corps.add_child(col)
		var feu := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.32
		sm.height = 0.5
		var mat := StandardMaterial3D.new()
		mat.emission_enabled = true
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		sm.material = mat
		feu.mesh = sm
		feu.position = Vector3(0.0, 1.15, 0.0)
		feu.visible = resolue
		mat.albedo_color = Color(0.95, 0.9, 0.7)
		corps.add_child(feu)
		flammes.append(feu)
		if resolue:
			continue
		var nom_marque := Elements.nom(marque)
		var loi := str(regles.get(regle, regle))
		var ref := {}
		ref.lieu = _lieu_discret("Vasque : %s" % nom_marque, PackedStringArray(), pos + Vector3(cos(a), 0.0, sin(a)) * 0.9, "E : verser", func():
			if allumees[i]:
				await _dire("Vasque : %s" % nom_marque, ["La vasque brûle déjà."])
				return
			var parles := Terrain.elements_parles()
			if parles.is_empty():
				await _dire("Vasque : %s" % nom_marque, ["Sous la marque %s, une seule ligne : « %s ». La vasque est sèche." % [nom_marque, loi],
					"Aucune de tes bêtes ne parle un élément. Il faudrait qu'elle en connaisse au moins un."])
				return
			var opts: Array = []
			for pe in parles:
				opts.append("%s (%s)" % [Elements.nom(str(pe[0])), str(pe[1])])
			var k := await _demander_choix("Vasque : %s" % nom_marque, "Sous la marque %s : « %s ». Que verser ?" % [nom_marque, loi], opts, true)
			if k < 0 or k >= parles.size():
				return
			var el := str(parles[k][0])
			if el in Terrain.reponses(marque, regle):
				allumees[i] = true
				var fm: StandardMaterial3D = flammes[i].mesh.material
				fm.albedo_color = Elements.couleur(el)
				fm.emission = Elements.couleur(el)
				flammes[i].visible = true
				Sons.jouer("coffre")
				if not allumees.has(false):
					Partie.drapeaux["enigme_" + id] = true
					Journal.info("Énigme %s résolue." % id)
					if Terrain.enigmes_resolues() >= Donnees.table("terrain", "enigmes").size():
						Partie.Plateforme.debloquer_succes("enigmes_tour")
					await _dire("Gravure des bâtisseurs", ["Les vasques flambent ensemble. La gravure s'enfonce dans le sol, et un coffre remonte à sa place."])
					recharger()
			else:
				for j in n:
					allumees[j] = false
					flammes[j].visible = false
				await _dire("Vasque : %s" % nom_marque, ["La vasque crache une fumée noire. Toutes les vasques s'éteignent."]), 1.3, 1.4)


# --- Tour réveillée (donnees/reveil.json), une fois une fin vue ---

func _reveil_zone() -> void:
	if not Rencontres.reveil_actif():
		return
	var zone := _nom_zone()
	var echos: Dictionary = Donnees.valeur("reveil", "echos", {})
	for g in echos:
		var e: Dictionary = echos[g]
		if str(e.get("zone", "")) != zone:
			continue
		var p0: Array = e.get("pos", [0, 0])
		var voulu := Vector3(float(p0[0]), float(e.get("y", 0.0)), float(p0[1]))
		_echo_gardien(str(g), voulu if e.get("exact", false) else _place_terrain(voulu, 2.0))
	var fo: Dictionary = Donnees.valeur("reveil", "fosse", {})
	if str(fo.get("zone", "")) == zone:
		var pf: Array = fo.get("pos", [0, 0])
		_fosse_sans_fond(_place_terrain(Vector3(float(pf[0]), 0.0, float(pf[1])), 2.0))
	# Cœur des racines : dans le tronçon de l'étage le plus proche de la racine maîtresse.
	var ra: Dictionary = Donnees.valeur("reveil", "racines", {})
	if etage_parent != null and str(etage_parent.id_etage) == str(ra.get("etage", "etage_1")):
		var c := Etages.coeur(str(etage_parent.id_etage))
		var proche := ""
		var d_min := INF
		for t in Etages.troncons(str(etage_parent.id_etage)):
			var d := Vector2(t.origine.x - c.pos.x, t.origine.z - c.pos.z).length() if not c.is_empty() else INF
			if d < d_min:
				d_min = d
				proche = str(t.id)
		if proche == id_troncon:
			_coeur_des_racines(int(ra.get("elements", 7)))


## Une colonne de lumière pâle, aux couleurs d'un élément (Écho, Fosse sans fond, Cœur des racines).
func _colonne_echo(pos: Vector3, coul: Color, hauteur := 3.2) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	add_child(n)
	var lum := StandardMaterial3D.new()
	lum.albedo_color = Color(coul.lightened(0.3), 0.35)
	lum.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	lum.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lum.cull_mode = BaseMaterial3D.CULL_DISABLED
	_piece(n, CylinderMesh, Vector3(0.7, hauteur, 0.9), Vector3(0.0, hauteur / 2.0, 0.0), lum)
	var coeur := StandardMaterial3D.new()
	coeur.albedo_color = coul
	coeur.emission_enabled = true
	coeur.emission = coul
	coeur.emission_energy_multiplier = 1.6
	var cristal := _piece(n, SphereMesh, Vector3(0.3, 0.45, 0.0), Vector3(0.0, 1.5, 0.0), coeur)
	cristal.scale = Vector3(1.0, 1.5, 1.0)
	var t := create_tween().set_loops()
	t.tween_property(cristal, "position:y", 1.8, 1.6).set_trans(Tween.TRANS_SINE)
	t.tween_property(cristal, "position:y", 1.5, 1.6).set_trans(Tween.TRANS_SINE)
	var parts := EvolutionVisuel._particules(n, Vector3(0.0, 0.6, 0.0), 16, 2.0, [Color(coul, 0.8), Color(1.0, 1.0, 1.0, 0.4)], 0.07, 0.7, Vector2(0.2, 0.6))
	parts.emitting = true
	return n


## Écho d'un gardien : on choisit de l'affronter ; sa condition est dite avant le combat.
func _echo_gardien(g: String, pos: Vector3) -> void:
	var groupe := Donnees.entree("groupes", "groupes", "echo_" + g)
	if groupe.is_empty():
		return
	var apaise := str(Partie.drapeaux.get("echo_" + g, "")) == "apaise"
	var elt := str(Donnees.entree("gardiens", "gardiens", "sort_" + g).get("element", "neutre"))
	_colonne_echo(pos, Elements.couleur(elt).lerp(Color(0.85, 0.95, 1.0), 0.6 if apaise else 0.2))
	_marquer_bati(pos, Vector2(1.6, 1.6), Color(0.62, 0.89, 0.88), true)
	var nom := str(groupe.get("nom", "Écho"))
	var cond := str(groupe.get("echo", {}).get("condition", {}).get("texte", ""))
	_ajouter_lieu(nom, PackedStringArray(), pos + Vector3(0.0, 0.0, 1.2), "E : approcher", func():
		if apaise or str(Partie.drapeaux.get("echo_" + g, "")) == "apaise":
			await _dire(nom, ["L'Écho est apaisé. Il passe à travers toi comme un souvenir, sans colère."])
			return
		await _dire(nom, ["Une forme de lumière reprend les gestes du gardien, plus vite, plus fort. Elle ne t'a pas oublié.",
			"Pour l'apaiser, il faut la vaincre %s. Sinon, elle se dissipe et reviendra." % cond])
		var k := await _demander_choix(nom, "Affronter l'Écho ? Il est d'un rang au-dessus de ton équipe.", ["Affronter l'Écho", "Plus tard"], true)
		if k == 0:
			lancer_rencontre("echo_" + g, "echo_" + g), 1.8)


## Fosse sans fond : des manches enchaînées, les blessures gardées ; se reposer arrête la série.
func _fosse_sans_fond(pos: Vector3) -> void:
	_colonne_echo(pos, Color(0.82, 0.30, 0.20), 2.6)
	_marquer_bati(pos, Vector2(1.6, 1.6), Color(0.64, 0.23, 0.16), true)
	_ajouter_lieu("La Fosse sans fond", PackedStringArray(), pos + Vector3(0.0, 0.0, 1.2), "E : descendre", func():
		var m := int(Partie.drapeaux.get("fosse_sf_manche", 0))
		var record := int(Partie.drapeaux.get("fosse_sf_record", 0))
		await _dire("La Fosse sans fond", ["Sous l'arène, un puits de combat que l'Empire avait muré. La foule y descend encore, plus bas à chaque manche.",
			"Les blessures restent d'une manche à l'autre. Se reposer met fin à la série. Manche suivante : %d. Record : %d." % [m + 1, record]])
		var k := await _demander_choix("La Fosse sans fond", "Descendre pour la manche %d ?" % (m + 1), ["Descendre", "Remonter"], true)
		if k == 0:
			lancer_rencontre("fosse_sans_fond", "fosse_sans_fond"), 1.8)


## Cœur des racines : sous la racine maîtresse de l'étage 1. Il ne s'ouvre qu'à une équipe
## dont les bêtes parlent les 7 éléments (pouvoirs de terrain).
func _coeur_des_racines(besoin: int) -> void:
	if coeur_local == Vector3.INF:
		return
	if "coeur_des_racines" in Partie.ennemis_vaincus:
		return
	var dir := -Vector3(coeur_local.x, 0.0, coeur_local.z).normalized()
	var pos := coeur_local + dir * (rayon_coeur + 2.5)
	pos.y = 0.0
	if absf(pos.x) > taille_terrain / 2.0 - 2.0 or absf(pos.z) > taille_terrain / 2.0 - 2.0:
		return
	_colonne_echo(pos, Color(0.36, 0.78, 0.45), 4.0)
	_ajouter_lieu("Racine maîtresse", PackedStringArray(), pos + Vector3(0.0, 0.0, 0.0), "E : poser la main", func():
		var parles := Terrain.elements_parles()
		if parles.size() < besoin:
			await _dire("Racine maîtresse", ["L'écorce bat sous ta paume, très lentement. Quelque chose écoute, tout au fond.",
				"Tes bêtes parlent %d élément(s) sur %d. La racine attend qu'on lui parle toutes les langues de la tour." % [parles.size(), besoin]])
			return
		await _dire("Racine maîtresse", ["Tes bêtes parlent, chacune dans sa langue. La racine répond, et s'ouvre.",
			"Ce qui dort sous la tour depuis les bâtisseurs se lève. Rien ne t'oblige à descendre."])
		var k := await _demander_choix("Racine maîtresse", "Affronter le Cœur des racines ?", ["Descendre", "Plus tard"], true)
		if k == 0:
			lancer_rencontre("coeur_des_racines", "coeur_des_racines"), 1.8)


# --- Le Foyer (donnees/foyer.json) : la Maison des Appelés qui se remplit toute seule ---

func _foyer_zone() -> void:
	var f: Dictionary = Donnees.table("foyer", "lieux")
	if f.is_empty() or str(Donnees.valeur("foyer", "zone", "")) != _nom_zone():
		return
	var m: Array = Donnees.valeur("foyer", "maison", [0, 0])
	var maison := Vector3(float(m[0]), 0.0, float(m[1]))
	var at := func(cle: String, rayon: float) -> Vector3:
		var p: Array = f.get(cle, [0, 0])
		return _place_libre(maison + Vector3(float(p[0]), 0.0, float(p[1])), rayon)
	_foyer_trophees(at.call("trophees", 1.4))
	_foyer_reliques(at.call("reliques", 1.4))
	_foyer_lit(at.call("lit", 1.2))
	_foyer_coffre(at.call("coffre", 1.2))
	_foyer_cour(maison + Vector3(float(f.get("cour", [0, -9])[0]), 0.0, float(f.get("cour", [0, -9])[1])))
	var rescapes: Dictionary = Donnees.valeur("foyer", "rescapes", {})
	for id in rescapes:
		var r: Dictionary = rescapes[id]
		if r.has("si") and not bool(Partie.drapeaux.get(str(r.si), false)):
			continue
		if r.has("sauf") and bool(Partie.drapeaux.get(str(r.sauf), false)):
			continue
		if r.has("egal") and str(Partie.drapeaux.get(str(r.egal[0]), "")) != str(r.egal[1]):
			continue
		var p: Array = r.get("pos", [0, 0])
		_ajouter_pnj(str(r.get("nom", id)), PackedStringArray(r.get("lignes", [])), _place_libre(maison + Vector3(float(p[0]), 0.0, float(p[1])), 1.4, true),
			Donnees.couleur(str(r.get("couleur", "#888888"))), 1.5, str(r.get("modele", "")))


## État du Foyer dans la sauvegarde : {coffre: {objet: n}, poses: [], ameliorations: {}}.
static func etat_foyer() -> Dictionary:
	var e = Partie.drapeaux.get("foyer", {})
	if not e is Dictionary:
		e = {}
	for k in ["coffre", "ameliorations"]:
		if not e.get(k) is Dictionary:
			e[k] = {}
	if not e.get("poses") is Array:
		e["poses"] = []
	Partie.drapeaux["foyer"] = e
	return e


## Le mur des trophées : une plaque par bête de chasse rapportée (donnees/chasses.json).
func _foyer_trophees(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var bois := _materiau(Color(0.40, 0.28, 0.17))
	_piece(corps, BoxMesh, Vector3(2.6, 1.8, 0.15), Vector3(0.0, 1.3, 0.0), bois)
	for x in [-1.1, 1.1]:
		_piece(corps, BoxMesh, Vector3(0.15, 2.2, 0.15), Vector3(x, 1.1, 0.05), bois)
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(2.6, 2.2, 0.3)
	col.shape = bf
	col.position.y = 1.1
	corps.add_child(col)
	var finies: Array = []
	for id in Chasses.toutes():
		if Chasses.etat(str(id)) == "finie":
			finies.append(str(id))
	finies.sort()
	for i in mini(finies.size(), 28):
		var c := Chasses.chasse(finies[i])
		var mat := _materiau(Elements.couleur(str(c.get("element", "neutre"))))
		_piece(corps, BoxMesh, Vector3(0.24, 0.24, 0.05), Vector3(-1.05 + (i % 7) * 0.35, 2.0 - (i / 7) * 0.4, -0.1), mat)
	var noms: PackedStringArray = []
	for id in finies:
		noms.append(str(Chasses.chasse(id).get("nom", id)))
	_ajouter_lieu("Mur des trophées", PackedStringArray(), pos + Vector3(0.0, 0.0, -1.0), "E : regarder", func():
		if noms.is_empty():
			await _dire("Mur des trophées", ["Une planche vide, avec des clous qui attendent. Les tableaux de chasse des étages diront quoi y pendre."])
		else:
			await _dire("Mur des trophées", ["%d trophée(s) sur %d : %s." % [noms.size(), Chasses.toutes().size(), ", ".join(noms)]]), 1.6)


## L'étagère des Reliques : celles des gardiens et des Échos que l'équipe possède.
func _foyer_reliques(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	var bois := _materiau(Color(0.36, 0.25, 0.16))
	for y in [0.5, 1.1, 1.7]:
		_piece(corps, BoxMesh, Vector3(2.0, 0.08, 0.5), Vector3(0.0, y, 0.0), bois)
	for x in [-0.95, 0.95]:
		_piece(corps, BoxMesh, Vector3(0.1, 1.9, 0.5), Vector3(x, 0.95, 0.0), bois)
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(2.0, 1.9, 0.5)
	col.shape = bf
	col.position.y = 0.95
	corps.add_child(col)
	var reliques: Array = []
	var V = load("res://scripts/systeme/voies.gd")
	for id in Donnees.table("objets", "objets"):
		var o: Dictionary = Donnees.entree("objets", "objets", str(id))
		if not (o.has("relique_de") or o.get("relique_echo", false)):
			continue
		var a := int(Partie.inventaire.get(str(id), 0)) > 0
		for h in Partie.equipe_active():
			if str(id) in (V.etat(str(h)).get("equipement", {}) as Dictionary).values():
				a = true
		if a:
			reliques.append(o)
	for i in mini(reliques.size(), 15):
		var lum := StandardMaterial3D.new()
		var c := Color(0.62, 0.89, 0.88) if reliques[i].get("relique_echo", false) else Color(0.94, 0.78, 0.42)
		lum.albedo_color = c
		lum.emission_enabled = true
		lum.emission = c
		lum.emission_energy_multiplier = 1.2
		_piece(corps, SphereMesh, Vector3(0.09, 0.12, 0.0), Vector3(-0.75 + (i % 5) * 0.37, 0.66 + (i / 5) * 0.6, 0.0), lum)
	var noms: PackedStringArray = []
	for o in reliques:
		noms.append(str(o.get("nom", "?")))
	_ajouter_lieu("Étagère des Reliques", PackedStringArray(), pos + Vector3(0.0, 0.0, -1.0), "E : regarder", func():
		if noms.is_empty():
			await _dire("Étagère des Reliques", ["Trois planches vides. Ce que les gardiens laissent derrière eux trouvera sa place ici."])
		else:
			await _dire("Étagère des Reliques", ["%d Relique(s) : %s." % [noms.size(), ", ".join(noms)]]), 1.6)


## Le lit : on s'y repose comme au refuge, et la partie est sauvegardée.
func _foyer_lit(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	_piece(corps, BoxMesh, Vector3(1.0, 0.35, 2.0), Vector3(0.0, 0.18, 0.0), _materiau(Color(0.42, 0.30, 0.19)))
	_piece(corps, BoxMesh, Vector3(0.9, 0.12, 1.85), Vector3(0.0, 0.41, 0.0), _materiau(Color(0.78, 0.70, 0.50)))
	_piece(corps, BoxMesh, Vector3(0.6, 0.12, 0.35), Vector3(0.0, 0.52, 0.7), _materiau(Color(0.88, 0.85, 0.76)))
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(1.0, 0.6, 2.0)
	col.shape = bf
	col.position.y = 0.3
	corps.add_child(col)
	_ajouter_lieu("Lit de paille", PackedStringArray([
		"De la paille fraîche, une couverture qui sent la fumée. Chez toi.",
		"Le groupe dort quelques heures. Les blessures se referment. La partie est sauvegardée.",
	]), pos + Vector3(0.0, 0.0, -1.4), "E : dormir", func():
		Partie.drapeaux["a_dormi_foyer"] = true
		Partie.reposer()
		Partie.sauver(chemin_scene(), heros.global_position), 1.0)


## Le coffre de rangement : déposer ou reprendre des objets (rangés dans drapeaux.foyer.coffre).
func _foyer_coffre(pos: Vector3) -> void:
	var corps := StaticBody3D.new()
	corps.position = pos
	add_child(corps)
	_piece(corps, BoxMesh, Vector3(1.2, 0.7, 0.75), Vector3(0.0, 0.35, 0.0), _materiau(Color(0.34, 0.24, 0.15)))
	_piece(corps, BoxMesh, Vector3(1.24, 0.08, 0.79), Vector3(0.0, 0.66, 0.0), _materiau(Color(0.30, 0.30, 0.32)))
	var col := CollisionShape3D.new()
	var bf := BoxShape3D.new()
	bf.size = Vector3(1.2, 0.8, 0.75)
	col.shape = bf
	col.position.y = 0.4
	corps.add_child(col)
	_ajouter_lieu("Coffre du Foyer", PackedStringArray(), pos + Vector3(0.0, 0.0, -1.0), "E : ouvrir", func():
		var e := etat_foyer()
		var k := await _demander_choix("Coffre du Foyer", "%d objet(s) rangé(s)." % (e.coffre as Dictionary).size(), ["Déposer un objet", "Reprendre un objet"], true)
		if k < 0:
			return
		var source: Dictionary = Partie.inventaire if k == 0 else e.coffre
		# Les objets de quête (sans prix ni équipement) restent dans le sac : une quête en a besoin.
		var ids: Array = source.keys().filter(func(x): return int(source[x]) > 0 and (k == 1 or Donnees.entree("objets", "objets", str(x)).has("prix") or Donnees.entree("objets", "objets", str(x)).has("equipement")))
		ids.sort()
		if ids.is_empty():
			await _dire("Coffre du Foyer", ["Rien à déposer." if k == 0 else "Le coffre est vide."])
			return
		ids = ids.slice(0, 12)
		var opts: Array = ids.map(func(x): return "%s × %d" % [Donnees.entree("objets", "objets", str(x)).get("nom", x), int(source[x])])
		var j := await _demander_choix("Coffre du Foyer", "Déposer (toute la pile) :" if k == 0 else "Reprendre (toute la pile) :", opts, true)
		if j < 0 or j >= ids.size():
			return
		var id := str(ids[j])
		var n := int(source[id])
		if k == 0:
			Partie.ajouter_objet(id, -n)
			e.coffre[id] = int(e.coffre.get(id, 0)) + n
		else:
			e.coffre.erase(id)
			Partie.ajouter_objet(id, n)
		Sons.jouer("coffre"), 1.0)


## La cour : les créatures de la réserve y dorment (6 au plus).
func _foyer_cour(centre: Vector3) -> void:
	var n := 0
	for c in Partie.reserve:
		if not c is Dictionary or c.is_empty() or n >= 6:
			continue
		var a := TAU * n / 6.0
		var p := _place_libre(centre + Vector3(cos(a), 0.0, sin(a)) * 3.0, 1.2, true)
		var reglages := {}
		if str(c.get("variante", "")) != "":
			var Cr = load("res://scripts/creatures/creature.gd")
			reglages = Cr.reglages_variante(str(c.variante), Modeles.entree(str(c.animal)).get("teinte", [1.0, 1.0, 1.0]))
		var bete := Modeles.instancier(str(c.animal), hash(str(c.animal) + str(n)), reglages)
		if bete == null:
			continue
		bete.position = p
		bete.rotation.y = a + PI
		add_child(bete)
		Modeles.jouer(bete, "Idle")
		var nom: String = load("res://scripts/creatures/creature.gd").nom(c)
		_lieu_discret(nom, PackedStringArray(["%s dort en boule dans la cour, une oreille tournée vers la porte." % nom]), p + Vector3(0.0, 0.0, 0.0), "E : regarder", Callable(), 1.6, 1.2)
		n += 1


## Rôdeur de l'étage (donnees/rodeurs.json) : une bête éveillée deux rangs au-dessus, qui erre à découvert.
## Visible et évitable ; vaincue, son repaire livre un butin (coffre à sa place).
func _rodeur_zone() -> void:
	var t: Dictionary = Donnees.table("rodeurs", "rodeurs")
	for id in t:
		var r: Dictionary = t[id]
		if str(r.get("zone", "")) != _nom_zone():
			continue
		var p0: Array = r.get("pos", [0, 0])
		_elite("rodeur_" + str(id), _place_terrain(Vector3(float(p0[0]), 0.0, float(p0[1])), 2.0), str(r.get("groupe", "")), r.get("butin", {}))
		# Plus grand que ses semblables : on le reconnaît de loin.
		for n in get_children():
			if n.has_meta("id_ennemi") and str(n.get_meta("id_ennemi")) == "rodeur_" + str(id):
				for m in n.get_children():
					if m is Node3D and not m is Area3D:
						(m as Node3D).scale *= 1.4
				_marque_rodeur(n, str(Donnees.entree("groupes", "groupes", str(r.get("groupe", ""))).get("nom", "Rôdeur")))


## Un rôdeur se repère de loin : une aura de braise au sol, une lueur et son nom au-dessus de lui.
func _marque_rodeur(n: Node, nom: String) -> void:
	var braise := Color(0.95, 0.32, 0.18)
	var aura := MeshInstance3D.new()
	var disque := CylinderMesh.new()
	disque.top_radius = 1.8
	disque.bottom_radius = 1.8
	disque.height = 0.04
	aura.mesh = disque
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(braise, 0.28)
	mat.emission_enabled = true
	mat.emission = braise
	aura.material_override = mat
	aura.position.y = 0.05
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.add_child(aura)
	var lueur := OmniLight3D.new()
	lueur.light_color = braise
	lueur.light_energy = 1.6
	lueur.omni_range = 4.5
	lueur.position.y = 1.2
	n.add_child(lueur)
	var etiquette := Label3D.new()
	etiquette.text = nom
	etiquette.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	etiquette.position.y = 3.2
	etiquette.font = load("res://scripts/systeme/charte.gd").police("titre_sc")
	etiquette.font_size = 44
	etiquette.outline_size = 12
	etiquette.pixel_size = 0.006
	etiquette.modulate = Color(1.0, 0.62, 0.45)
	etiquette.outline_modulate = Color(0.08, 0.05, 0.05, 0.9)
	etiquette.visibility_range_end = 30.0
	n.add_child(etiquette)
