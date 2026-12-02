## Détection de la faune par espèce (demande de jonathan du 01/12, SUIVI P-90) : vue en cône (rien de dos),
## ouïe selon que le héros court, marche ou s'arrête, odorat tout autour. Les chiffres sont dans
## donnees/detection.json et au Codex. La difficulté ne baisse pas : de face, chaque prédateur voit au moins
## à 7,5 m et chaque autre bête à 6 m (les anciennes portées, qui valaient tout autour).
## Lancer : godot --headless --path . -s tests/test_detection.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var D
var bete: Node3D
var heros: CharacterBody3D
var etape := 0
var images := 0


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	D = load("res://scripts/monde/detection.gd")
	_tests_donnees()
	_tests_sens()


## Chaque espèce a ses chiffres, et ils respectent le plancher de difficulté.
func _tests_donnees() -> void:
	var Donnees = load("res://scripts/systeme/donnees.gd")
	var especes: Dictionary = Donnees.table("detection", "especes")
	var animaux: Dictionary = Donnees.table("animaux", "animaux")
	var manquent: Array = animaux.keys().filter(func(a): return not especes.has(a))
	verifier("Chaque espèce d'animaux.json a ses chiffres de détection", manquent.is_empty(), str(manquent))
	var predateurs := _predateurs()
	verifier("On trouve les prédateurs de la carte (sanglier, renard, loup…)", "sanglier" in predateurs and "loup_gris" in predateurs, str(predateurs))
	var trop_courts := []
	var angles_faux := []
	for a in animaux:
		var r: Dictionary = D.reglage(a)
		var plancher: float = D.regle("plancher_vue_predateur", 7.5) if a in predateurs else D.regle("plancher_vue_autre", 6.0)
		if float(r.vue) < plancher:
			trop_courts.append("%s %.1f < %.1f" % [a, r.vue, plancher])
		if float(r.angle) <= 0.0 or float(r.angle) > 180.0:
			angles_faux.append(a)
	verifier("De face, aucune bête ne voit moins loin qu'avant (prédateurs 7,5 m, autres 6 m)", trop_courts.is_empty(), str(trop_courts))
	verifier("Demi-angles de vue entre 0 et 180°", angles_faux.is_empty(), str(angles_faux))
	verifier("Une espèce inconnue prend les chiffres par défaut", is_equal_approx(float(D.reglage("espece_inconnue").vue), 7.5))


## Espèces placées en prédateur quelque part (listes par défaut de vie.gd et zones_sauvages.json).
func _predateurs() -> Array:
	var l := []
	var re := RegEx.create_from_string("\\[\\s*\"([a-z_]+)\"\\s*,\\s*\"predateur\"")
	var textes := [load("res://scripts/monde/vie.gd").source_code, FileAccess.get_file_as_string("res://donnees/zones_sauvages.json")]
	for t in textes:
		for m in re.search_all(t):
			if not m.get_string(1) in l:
				l.append(m.get_string(1))
	return l


## Les trois sens, sur le sanglier (vue 7,5 m sur 50° de chaque côté, ouïe 5 m, odorat 4 m).
func _tests_sens() -> void:
	var r: Dictionary = D.reglage("sanglier")
	var regard := Vector3(0, 0, 1)
	var devant := Vector3(0, 0, 1)
	var derriere := Vector3(0, 0, -1)
	var cote := Vector3(1, 0, 0)
	verifier("Devant à 7 m, héros immobile : vu", D.sens_repere(r, regard, devant * 7.0, 0.0) == "vue")
	verifier("Devant à 8 m : hors de vue", D.sens_repere(r, regard, devant * 8.0, 5.0) == "")
	verifier("Derrière à 7 m en courant : rien (de dos il ne voit rien, ouïe 5 m)", D.sens_repere(r, regard, derriere * 7.0, 5.0) == "")
	verifier("Derrière à 4,5 m en courant : entendu", D.sens_repere(r, regard, derriere * 4.5, 5.0) == "ouie")
	verifier("Derrière à 4,5 m en marchant : rien (ouïe 2,5 m, odorat 4 m)", D.sens_repere(r, regard, derriere * 4.5, 2.0) == "")
	verifier("Derrière à 3,5 m en marchant : senti", D.sens_repere(r, regard, derriere * 3.5, 2.0) == "odorat")
	verifier("Derrière à 4,5 m, immobile : rien", D.sens_repere(r, regard, derriere * 4.5, 0.0) == "")
	verifier("De côté (90°) à 6 m en courant : rien (cône de 50°)", D.sens_repere(r, regard, cote * 6.0, 5.0) == "")
	verifier("De côté (40°) à 6 m : vu", D.sens_repere(r, regard, (devant + cote * tan(deg_to_rad(40.0))).normalized() * 6.0, 0.0) == "vue")
	var cerf: Dictionary = D.reglage("cerf_elaphe")
	verifier("Une proie voit presque tout autour (cerf, 120° de côté à 6 m : vu)",
		D.sens_repere(cerf, regard, Vector3(sin(deg_to_rad(120.0)), 0, cos(deg_to_rad(120.0))) * 6.0, 0.0) == "vue")
	var t: String = D.texte_codex("sanglier")
	verifier("Codex : les chiffres du sanglier s'affichent", t.contains("vue 7,5 m sur 100°") and t.contains("ouïe 5 m si tu cours, 2,5 m si tu marches") and t.contains("odorat 4 m"), t)
	verifier("Codex : la fiche de l'espèce affiche la détection",
		load("res://scripts/menu/menu_equipe.gd").source_complete().contains("detection.gd\").texte_codex(id)"))
	verifier("La faune reçoit son espèce", load("res://scripts/monde/vie.gd").source_code.contains("b.set(\"espece\", animal)"))


func _process(_d: float) -> bool:
	images += 1
	match etape:
		0:
			# Un sanglier dans l'arbre, qui regarde vers +Z, et un héros qui ne bouge pas.
			var script_heros := GDScript.new()
			script_heros.source_code = "extends CharacterBody3D\nvar bloque := false\nfunc _ready():\n\tadd_to_group(\"heros\")\n"
			script_heros.reload()
			heros = script_heros.new()
			root.add_child(heros)
			bete = Node3D.new()
			bete.set_script(load("res://scripts/monde/faune.gd"))
			bete.set("espece", "sanglier")
			bete.set("temperament", "predateur")
			bete.set("points", [Vector3.ZERO])
			root.add_child(bete)
			bete.set_process(false)
			bete.set("_heros", heros)
			etape = 1
		1:
			# Derrière, à 6 m, immobile : pas repéré.
			heros.global_position = Vector3(0, 0, -6)
			verifier("Faune : le sanglier a les chiffres de son espèce", is_equal_approx(float(bete.get("sens").get("vue", 0.0)), 7.5) and is_equal_approx(float(bete.get("sens").get("angle", 0.0)), 50.0))
			verifier("Faune : héros derrière à 6 m, immobile → pas repéré", not bete.repere(bete.global_position - heros.global_position, 0.1))
			heros.velocity = Vector3(0, 0, 5)
			heros.global_position = Vector3(0, 0, -4.5)
			verifier("Faune : héros derrière à 4,5 m en courant → repéré à l'ouïe", bete.repere(bete.global_position - heros.global_position, 0.1))
			var marque: Label3D = bete.get("_marque")
			verifier("Faune : un « ! » s'affiche quand il est repéré", marque != null and marque.visible)
			# Il s'arrête et sort des sens : la bête reste sur ses gardes 1,5 s, puis l'oublie.
			heros.velocity = Vector3.ZERO
			heros.global_position = Vector3(0, 0, -20)
			verifier("Faune : la bête reste sur ses gardes juste après", bete.repere(bete.global_position - heros.global_position, 1.0))
			verifier("Faune : puis elle l'oublie (1,5 s)", not bete.repere(bete.global_position - heros.global_position, 1.0))
			heros.global_position = Vector3(0, 0, 7)
			verifier("Faune : héros devant à 7 m → vu", bete.repere(bete.global_position - heros.global_position, 0.1))
			verifier("Faune : plus de portée d'alerte tout autour (ALERTE_PROIE, ALERTE_PREDATEUR)",
				not load("res://scripts/monde/faune.gd").source_code.contains("ALERTE_PR"))
			_fin()
	return false


func _fin() -> void:
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
