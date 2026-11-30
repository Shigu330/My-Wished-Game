extends SceneTree
## Captures du rendu (passe « style anime » P-37) : mêmes points et mêmes angles avant et après,
## pour comparer le shader toon, l'éclairage et les post-effets.
## Lancer : godot --path . -s res://tests/capture_rendu.gd -- <dossier de sortie> [etage_1] [combat]
## Prend rendu_<point>_<angle>.png sur la carte (ou rendu_combat.png avec « combat »).
## Attend en temps de jeu (pas en images) : marche aussi avec un rendu logiciel lent.
## Ne touche ni à la sauvegarde ni aux options.
var P
var Cam
var sortie := "user://"
var etage := "etage_1"
var combat := false
var temps := 0.0
var prise := -1
var debut := 0
var images := 0
# Départ du héros (hameau), sanctuaire du hameau, clairière des cerfs, Poste impérial (hors des rochers et des bêtes).
const POINTS := [Vector3.INF, Vector3(33, 0, 24), Vector3(-30, 0, 70), Vector3(18, 0, -42)]
# [inclinaison, angle en degrés relatif à la direction du centre]
const ANGLES := [[45.0, 0.0], [20.0, 0.0], [32.0, 140.0]]
const ATTENTE := 1.2  # secondes de jeu entre le placement et la capture


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		etage = args[1]
	combat = args.has("combat")
	DirAccess.make_dir_recursive_absolute(sortie)
	debut = Time.get_ticks_msec()
	P = load("res://scripts/systeme/partie.gd")
	Cam = load("res://scripts/joueur/camera_suivi.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_" + etage] = true


func _lancer() -> void:
	if combat:
		var Creature = load("res://scripts/creatures/creature.gd")
		var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
		for h in betes:
			var cr: Dictionary = Creature.nouvelle(betes[h])
			if not cr.is_empty():
				P.etat_heros(h).creature = cr
		P.lancer_combat(self, "res://scenes/etages/%s.tscn" % etage, Vector3.ZERO, "sergent_dabrel", "sergent_dabrel")
	else:
		P.aller(self, "res://scenes/etages/%s.tscn" % etage, "")


func _enregistrer(nom: String) -> void:
	var img := root.get_viewport().get_texture().get_image()
	img.save_png(sortie + nom + ".png")
	print("Capture %s (%.1f s)" % [nom, (Time.get_ticks_msec() - debut) / 1000.0])


func _process(d):
	temps += minf(d, 0.1)
	# On ne lance la partie qu'à la 3e image : lancée dès _initialize, le chargement des modèles
	# en arrière-plan peut se bloquer sur une machine lente (rendu logiciel).
	images += 1
	if images == 3:
		_lancer()
	if images <= 3:
		return false
	if combat:
		if temps > 7.0:
			_enregistrer("rendu_combat")
			print("CAPTURE OK : ", sortie)
			quit()
		return false
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		temps = 0.0
		return false
	if prise == -1:
		if temps < 2.0:
			return false
		prise = 0
		temps = ATTENTE + 1.0
	var total := POINTS.size() * ANGLES.size()
	if temps < ATTENTE:
		return false
	if prise > 0:
		var pp: int = (prise - 1) / ANGLES.size()
		_enregistrer("rendu_%d_%d" % [pp, (prise - 1) % ANGLES.size()])
	if prise >= total:
		print("CAPTURE OK : ", sortie)
		quit()
		return false
	var h = sc.heros
	var p: Vector3 = POINTS[prise / ANGLES.size()]
	var a: Array = ANGLES[prise % ANGLES.size()]
	if p == Vector3.INF:
		p = h.global_position
	else:
		h.global_position = p + Vector3(0, 0.3, 0)
	Cam.inclinaison = a[0]
	var dir := Vector3(p.x, 0, p.z).normalized() if Vector3(p.x, 0, p.z).length() > 1.0 else Vector3(0, 0, 1)
	Cam.angle = atan2(dir.x, dir.z) + deg_to_rad(a[1])
	prise += 1
	temps = 0.0
	return false
