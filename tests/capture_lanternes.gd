extends SceneTree
## Captures de près au pied d'une lanterne (SUIVI P-27) : étages 1, 3 et 6. Le héros est posé à côté de la
## lumière ponctuelle (OmniLight3D allumée, portée de moins de 30 m, 60 m pour le puits) la plus proche de son arrivée (aux étages 1
## et 6, une lumière posée par l'étage lui-même : puits de lumière) ;
## la capture doit montrer une flaque de lumière visible au sol.
## Lancer (fenêtre, il faut le vrai rendu) : godot --path . -s res://tests/capture_lanternes.gd -- <dossier de sortie> [préfixe]
## Prend <préfixe>lanterne_etage1.png, …etage3, …etage6. Ne touche ni à la sauvegarde ni aux options.

const SCENES := {
	"etage1": "res://scenes/zones/clairiere.tscn",
	"etage3": "res://scenes/zones/fracture_galeries.tscn",
	"etage6": "res://scenes/zones/orage_pompes.tscn",
}
## Étages 1 et 6 : la lanterne de l'étage (puits de lumière, posé par etage.gd sur l'étage lui-même) ;
## étage 3 : les cristaux des Galeries (mine.gd), n'importe quelle lumière ponctuelle proche.
const LANTERNE_D_ETAGE := ["etage1", "etage6"]

var P
var sortie := "user://captures_lanternes/"
var prefixe := ""


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		prefixe = args[1]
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
	_derouler.call_deferred()


func _images(n: int) -> void:
	for i in n:
		await process_frame


func _heros() -> CharacterBody3D:
	for h in get_nodes_in_group("heros"):
		if current_scene and current_scene.is_ancestor_of(h):
			return h as CharacterBody3D
	return null


func _derouler() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	for nom in SCENES:
		P.changer_zone(self, SCENES[nom], "")
		await _images(240)
		var h := _heros()
		if h == null:
			print("LANTERNE %s : pas de héros" % nom)
			continue
		var meilleure: OmniLight3D = null
		for l in current_scene.find_children("*", "OmniLight3D", true, false):
			var o := l as OmniLight3D
			if o.light_energy <= 0.0 or o.omni_range > (60.0 if nom in LANTERNE_D_ETAGE else 30.0) or not o.is_visible_in_tree():
				continue
			if nom in LANTERNE_D_ETAGE and o.get_parent() != current_scene:
				continue
			if meilleure == null or o.global_position.distance_to(h.global_position) < meilleure.global_position.distance_to(h.global_position):
				meilleure = o
		if meilleure == null:
			print("LANTERNE %s : aucune lumière ponctuelle" % nom)
			continue
		var pied := meilleure.global_position * Vector3(1, 0, 1)
		h.global_position = pied + Vector3(2.0, 1.0, 2.0)
		await _images(150)
		print("LANTERNE %s : %s, énergie %.1f, portée %.1f, à %s" % [nom, str(meilleure.get_path()).get_file(), meilleure.light_energy, meilleure.omni_range, str(pied.snapped(Vector3(0.1, 0.1, 0.1)))])
		root.get_texture().get_image().save_png(sortie + prefixe + "lanterne_" + nom + ".png")
	print("LANTERNES OK : " + sortie)
	quit()
