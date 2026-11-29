extends SceneTree
## Génère l'image de la carte de chaque étage (et des zones à part, comme la Montée) :
## tous les tronçons chargés d'un coup, vus de dessus en projection orthographique, nord en haut.
## Les images vont dans res://assets/cartes/<nom de la scène>.jpg ; la minimap les affiche
## sous ses repères, si bien que la carte est complète même loin du héros.
##
## Usage (avec une fenêtre, pas en --headless : il faut un rendu) :
##   godot --path . -s tests/generer_cartes.gd
## Optionnel : -- etage_3 montee   (seulement ces étages ou zones)
## À relancer quand le décor d'un étage change.

const Etages := preload("res://scripts/monde/etages.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const DOSSIER := "res://assets/cartes/"
## Pixels par mètre de l'image.
const RESOLUTION := 8.0
## Zones qui ne font partie d'aucun étage.
const ZONES_A_PART := ["res://scenes/zones/montee.tscn"]


## Un étage qui charge tous ses tronçons d'un coup, sans héros ni interface.
class EtageCarte extends "res://scripts/monde/etage.gd":
	var scenes_a_part: Array = []
	func _ready() -> void:
		_demarre = true
		# Les modèles 3D (arbres, maisons…) doivent être prêts avant de bâtir les tronçons.
		for m in ["res://scripts/monde/modeles.gd", "res://scripts/monde/personnages.gd"]:
			load(m).prechauffer()
			load(m).terminer()
		_creer_ambiance()
		# Une carte nette : pas de brume, pas d'ombres portées.
		for e in find_children("*", "WorldEnvironment", true, false):
			e.environment.fog_enabled = false
			e.environment.volumetric_fog_enabled = false
		for l in find_children("*", "DirectionalLight3D", true, false):
			l.shadow_enabled = false
		if scenes_a_part.is_empty():
			_creer_tour()
			_troncons = Etages.troncons(id_etage)
		else:
			for s in scenes_a_part:
				var n: Node3D = load(s).instantiate()
				_troncons.append({"id": "seule", "nom": "", "scene": s, "origine": Vector3.ZERO,
					"taille": float(n.get("taille_terrain")), "ordre": 1})
				n.free()
		for t in _troncons:
			_charger_maintenant(t.id)
	func _process(_d: float) -> void:
		pass


func _init() -> void:
	Partie.sans_sauvegarde = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DOSSIER))
	var filtre := Array(OS.get_cmdline_user_args())
	var travaux: Array = []
	for id in Etages.etages():
		travaux.append({"id": id, "scene": str(Etages.etage(id).get("scene", ""))})
	for s in ZONES_A_PART:
		travaux.append({"id": s.get_file().get_basename(), "scene": s, "a_part": true})
	await process_frame
	for w in travaux:
		if not filtre.is_empty() and not w.id in filtre:
			continue
		await _generer(w)
	quit()


func _generer(w: Dictionary) -> void:
	var monde := EtageCarte.new()
	if w.get("a_part", false):
		monde.id_etage = ""
		monde.scenes_a_part = [w.scene]
	else:
		monde.id_etage = w.id
	root.add_child(monde)
	# La vie (herbes, bêtes) se pose sur plusieurs images.
	for k in 90:
		await process_frame
	var rect := Rect2()
	var premier := true
	for t in monde._troncons:
		var demi: float = float(t.taille) / 2.0
		var r := Rect2(t.origine.x - demi, t.origine.z - demi, t.taille, t.taille)
		rect = r if premier else rect.merge(r)
		premier = false
	# Les créatures et habitants bougent : on ne garde que le décor.
	for n in monde.find_children("*", "CharacterBody3D", true, false):
		n.visible = false
	var vue := SubViewport.new()
	vue.size = Vector2i(int(rect.size.x * RESOLUTION), int(rect.size.y * RESOLUTION))
	vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vue.own_world_3d = false
	vue.world_3d = root.world_3d
	root.add_child(vue)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = rect.size.y
	cam.near = 0.5
	cam.far = 400.0
	cam.position = Vector3(rect.get_center().x, 200.0, rect.get_center().y)
	cam.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	vue.add_child(cam)
	cam.current = true
	for k in 6:
		await process_frame
	await RenderingServer.frame_post_draw
	var img := vue.get_texture().get_image()
	var chemin := DOSSIER + str(w.scene).get_file().get_basename() + ".jpg"
	img.save_jpg(ProjectSettings.globalize_path(chemin), 0.82)
	# Le rectangle couvert (mètres, x/z du monde) : la minimap y pose l'image.
	var f := FileAccess.open(chemin.get_basename() + ".json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"x": rect.position.x, "z": rect.position.y, "largeur": rect.size.x, "hauteur": rect.size.y}) + "\n")
	f.close()
	print("Carte : %s (%d × %d px, %s)" % [chemin, img.get_width(), img.get_height(), str(rect)])
	vue.queue_free()
	monde.queue_free()
	await process_frame
	await process_frame
