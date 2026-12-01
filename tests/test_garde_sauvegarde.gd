## Garde de la sauvegarde (SUIVI AU-0, 01/12) : chaque test pose Partie.sans_sauvegarde = true, sinon le
## lanceur refuse de le lancer. Un test qui l'oubliait (test_escalier_montee) a réécrit sauvegarde_1.json
## et ses copies de secours : sur le PC, c'était la partie de jonathan.
## Lancer : godot --headless --path . -s tests/test_garde_sauvegarde.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde) ; un petit fichier d'essai dans
## user:// est écrit puis effacé.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var L = load("res://tests/lancer_tests.gd")
	var sans: PackedStringArray = []
	for f in DirAccess.get_files_at("res://tests"):
		if f.begins_with("test_") and f.ends_with(".gd") and not L.protege_sauvegarde("res://tests/" + f):
			sans.append(f)
	verifier("Chaque tests/test_*.gd pose Partie.sans_sauvegarde = true", sans.is_empty(), ", ".join(sans))
	verifier("test_escalier_montee pose sans_sauvegarde et l'emplacement 9",
		L.protege_sauvegarde("res://tests/test_escalier_montee.gd") and FileAccess.get_file_as_string("res://tests/test_escalier_montee.gd").contains("P.emplacement = 9"))
	var essai := "user://garde_sauvegarde_essai.gd"
	_ecrire(essai, "extends SceneTree\nfunc _initialize():\n\tprint(1)\n")
	verifier("Un test sans la garde est refusé", not L.protege_sauvegarde(essai))
	_ecrire(essai, "extends SceneTree\n# P.sans_sauvegarde = true\nfunc _initialize():\n\tpass\n")
	verifier("Une garde en commentaire ne compte pas", not L.protege_sauvegarde(essai))
	_ecrire(essai, "extends SceneTree\nfunc _initialize():\n\tload(\"res://scripts/systeme/partie.gd\").sans_sauvegarde = true\n")
	verifier("Une vraie garde est acceptée", L.protege_sauvegarde(essai))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(essai))
	# P-120 : sous la garde, Partie.charger() ne lit rien (même forcé) : l'état posé par le test reste.
	var P = load("res://scripts/systeme/partie.gd")
	P.zone = "res://zone_temoin.tscn"
	P.charger(true)
	verifier("P-120 : sous la garde, Partie.charger() ne lit pas la sauvegarde du joueur", P.zone == "res://zone_temoin.tscn", P.zone)
	verifier("P-120 : la garde est vérifiée avant toute lecture dans charger()",
		FileAccess.get_file_as_string("res://scripts/systeme/partie.gd").contains("\tif sans_sauvegarde:\n\t\treturn\n\t_reprendre_ancien_fichier()"))
	verifier("Le lanceur refuse de lancer un test sans garde",
		FileAccess.get_file_as_string("res://tests/lancer_tests.gd").contains("if not protege_sauvegarde(chemin):"))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func _ecrire(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
