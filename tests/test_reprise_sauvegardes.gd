## Dossier des sauvegardes « Pacte de Cendre » et reprise de l'ancien « My Wished Game » (SUIVI P-95, choix de
## jonathan du 01/12) : tout est recopié (parties, copies de secours, options, succès, mods), rien n'est écrasé,
## l'ancien dossier reste intact, et rien ne se fait pendant les tests.
## Lancer : godot --headless --path . -s tests/test_reprise_sauvegardes.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde) : l'essai se fait dans
## user://essai_reprise/, effacé à la fin.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var R = load("res://scripts/systeme/reprise_sauvegardes.gd")
	var projet := FileAccess.get_file_as_string("res://project.godot")
	verifier("Le dossier du joueur s'appelle « Pacte de Cendre »", projet.contains("config/custom_user_dir_name=\"Pacte de Cendre\""))
	verifier("L'ancien dossier visé est « Godot/app_userdata/My Wished Game »", R.ancien_dossier().to_lower().ends_with("godot/app_userdata/my wished game"))
	verifier("Le menu principal lance la reprise avant tout le reste",
		FileAccess.get_file_as_string("res://scripts/menu/menu_principal.gd").contains("func _enter_tree() -> void:\n\tload(\"res://scripts/systeme/reprise_sauvegardes.gd\").reprendre()"))
	var marque_avant := FileAccess.get_file_as_string(R.MARQUE) if FileAccess.file_exists(R.MARQUE) else "(absente)"
	var rendu: int = R.reprendre()
	var marque_apres := FileAccess.get_file_as_string(R.MARQUE) if FileAccess.file_exists(R.MARQUE) else "(absente)"
	verifier("Pendant les tests, aucune reprise (rien de recopié, marque inchangée)", rendu == 0 and marque_avant == marque_apres)

	var base := ProjectSettings.globalize_path("user://essai_reprise")
	_effacer(base)
	var ancien := base.path_join("ancien")
	var nouveau := base.path_join("nouveau")
	DirAccess.make_dir_recursive_absolute(ancien.path_join("mods/mon_mod"))
	DirAccess.make_dir_recursive_absolute(ancien.path_join("logs"))
	for f in ["sauvegarde_1.json", "sauvegarde_1.json.1", "sauvegarde_1.json.2", "sauvegarde_2.json", "options.json", "succes.json", "mods/mon_mod/mod.json", "logs/godot.log"]:
		_ecrire(ancien.path_join(f), "contenu de " + f)
	verifier("Un dossier vide n'a pas de données", not R.a_deja_des_donnees(base))
	verifier("L'ancien dossier a des données", R.a_deja_des_donnees(ancien))
	var n: int = R.copier(ancien, nouveau)
	verifier("Recopie : 7 fichiers (journaux exclus)", n == 7, str(n))
	verifier("Parties et copies de secours reprises", FileAccess.get_file_as_string(nouveau.path_join("sauvegarde_1.json.2")) == "contenu de sauvegarde_1.json.2"
		and FileAccess.file_exists(nouveau.path_join("sauvegarde_2.json")))
	verifier("Options, succès et mods repris", FileAccess.file_exists(nouveau.path_join("options.json")) and FileAccess.file_exists(nouveau.path_join("succes.json"))
		and FileAccess.file_exists(nouveau.path_join("mods/mon_mod/mod.json")))
	verifier("Les journaux ne sont pas recopiés", not FileAccess.file_exists(nouveau.path_join("logs/godot.log")))
	verifier("L'ancien dossier reste intact", FileAccess.get_file_as_string(ancien.path_join("sauvegarde_1.json")) == "contenu de sauvegarde_1.json")
	# Une seconde reprise n'écrase rien.
	_ecrire(nouveau.path_join("options.json"), "options nouvelles")
	var n2: int = R.copier(ancien, nouveau)
	verifier("Une seconde reprise n'écrase rien", n2 == 0 and FileAccess.get_file_as_string(nouveau.path_join("options.json")) == "options nouvelles", str(n2))
	verifier("Le nouveau dossier, rempli, n'appelle plus de reprise", R.a_deja_des_donnees(nouveau))
	_effacer(base)
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func _ecrire(chemin: String, texte: String) -> void:
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(texte)
	f.close()


## Efface le dossier d'essai (seulement sous user://essai_reprise).
func _effacer(d: String) -> void:
	if not d.contains("essai_reprise") or not DirAccess.dir_exists_absolute(d):
		return
	for f in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))
	for s in DirAccess.get_directories_at(d):
		_effacer(d.path_join(s))
	DirAccess.remove_absolute(d)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
