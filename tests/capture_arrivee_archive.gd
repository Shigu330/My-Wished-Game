extends SceneTree
## Capture de l'arrivée à l'Archive des bâtisseurs (étage 5) depuis le Sanctuaire des Veilleurs (SUIVI P-34) :
## le héros doit avoir de la place devant lui (avant : collé contre un grand bâtiment blanc).
## Mesure aussi la distance entre le héros et l'obstacle le plus proche devant lui (rayon horizontal).
## Lancer (fenêtre, il faut le vrai rendu) : godot --path . -s res://tests/capture_arrivee_archive.gd -- <dossier de sortie>
## Prend arrivee_archive.png (vraie arrivée) et centre_archive.png (centre du tronçon, où le parcours E-1 posait le héros). Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, options en mémoire).

var P
var sortie := "user://captures_arrivee/"
var n := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.mode_solo = "seul"
	P.equipe = ["kael"]
	P.drapeaux = {"pacte_fait": true}
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	root.size = Vector2i(1280, 720)
	P.changer_zone.call_deferred(self, "res://scenes/zones/vents_archive.tscn", "depuis_veilleurs")


func _heros() -> CharacterBody3D:
	for h in get_nodes_in_group("heros"):
		if current_scene and current_scene.is_ancestor_of(h):
			return h as CharacterBody3D
	return null


## Distance libre devant le héros (là où il regarde), jusqu'au premier obstacle, sur 12 m.
func _libre_devant(h: CharacterBody3D) -> float:
	var regard: Vector3 = h.modele.global_transform.basis.z if h.get("modele") else -h.global_transform.basis.z
	regard.y = 0.0
	regard = regard.normalized()
	var espace := h.get_world_3d().direct_space_state
	var depart := h.global_position + Vector3(0.0, 1.0, 0.0)
	var q := PhysicsRayQueryParameters3D.create(depart, depart + regard * 12.0)
	q.exclude = [h.get_rid()]
	var r := espace.intersect_ray(q)
	return depart.distance_to(r.position) if not r.is_empty() else 12.0


func _process(_d: float) -> bool:
	n += 1
	if n == 2:
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	if n == 360:
		var h := _heros()
		if h == null:
			print("ARRIVEE pas de héros")
			quit(1)
			return false
		print("ARRIVEE héros en %s, libre devant : %.1f m" % [str(h.global_position.snapped(Vector3(0.1, 0.1, 0.1))), _libre_devant(h)])
		root.get_texture().get_image().save_png(sortie + "arrivee_archive.png")
		# Là où le parcours E-1 posait le héros : le centre du tronçon (origine -30, 0, -30).
		h.global_position = Vector3(-30.0, 1.0, -30.0)
	if n == 480:
		var h2 := _heros()
		print("ARRIVEE centre du tronçon (ancien parcours) : héros en %s, libre devant : %.1f m" % [str(h2.global_position.snapped(Vector3(0.1, 0.1, 0.1))), _libre_devant(h2)])
		root.get_texture().get_image().save_png(sortie + "centre_archive.png")
		print("ARRIVEE OK : " + sortie)
		quit()
	return false
