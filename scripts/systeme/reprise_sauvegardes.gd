extends RefCounted
## Reprise des anciennes sauvegardes (SUIVI P-95, choix de jonathan du 01/12) : le dossier du joueur s'appelait
## « Godot/app_userdata/My Wished Game » (ancien nom du projet) ; il s'appelle maintenant « Pacte de Cendre »
## (project.godot › config/custom_user_dir_name). Au premier lancement, on y recopie tout l'ancien dossier :
## parties et leurs copies de secours, options, succès, mods. L'ancien dossier reste intact (copie de secours).
## Rien n'est fait si le nouveau dossier a déjà une partie ou des options, ni pendant les tests.

const ANCIEN := "Godot/app_userdata/My Wished Game"
## Marque écrite dans le nouveau dossier une fois la reprise faite (ou jugée inutile).
const MARQUE := "user://reprise_sauvegardes.txt"
## Dossiers qu'on ne recopie pas : journaux et caches du moteur.
const IGNORES := ["logs", "shader_cache", "vulkan", ".godot"]


## Le chemin de l'ancien dossier sur cette machine (sous Windows : %APPDATA%\Godot\app_userdata\My Wished Game).
## Sous Linux, Godot l'écrit en minuscules (« godot/app_userdata »).
static func ancien_dossier() -> String:
	var d := OS.get_data_dir().path_join(ANCIEN)
	var minuscule := OS.get_data_dir().path_join(ANCIEN.replace("Godot/", "godot/"))
	if not DirAccess.dir_exists_absolute(d) and DirAccess.dir_exists_absolute(minuscule):
		return minuscule
	return d


## Lance la reprise si elle est utile. Rend le nombre de fichiers recopiés.
static func reprendre() -> int:
	if load("res://scripts/systeme/partie.gd").sans_sauvegarde:
		return 0
	var nouveau := ProjectSettings.globalize_path("user://")
	if FileAccess.file_exists(MARQUE) or nouveau.simplify_path() == ancien_dossier().simplify_path():
		return 0
	var n := 0
	if DirAccess.dir_exists_absolute(ancien_dossier()) and not a_deja_des_donnees(nouveau):
		n = copier(ancien_dossier(), nouveau)
	var f := FileAccess.open(MARQUE, FileAccess.WRITE)
	if f:
		f.store_string("Reprise du %s : %d fichier(s) recopié(s) depuis %s\n" % [Time.get_datetime_string_from_system(), n, ancien_dossier()])
	if n > 0:
		print("Sauvegardes reprises : %d fichier(s) depuis %s" % [n, ancien_dossier()])
	return n


## Le dossier a-t-il déjà une partie, des options ou des succès ? (On n'écrase jamais rien.)
static func a_deja_des_donnees(dossier: String) -> bool:
	for f in DirAccess.get_files_at(dossier):
		if f.begins_with("sauvegarde") or f == "options.json" or f == "succes.json":
			return true
	return false


## Recopie « source » dans « cible » (sous-dossiers compris, sauf IGNORES), sans écraser un fichier existant.
## Rend le nombre de fichiers recopiés.
static func copier(source: String, cible: String) -> int:
	DirAccess.make_dir_recursive_absolute(cible)
	var n := 0
	for f in DirAccess.get_files_at(source):
		var vers := cible.path_join(f)
		if FileAccess.file_exists(vers):
			continue
		if DirAccess.copy_absolute(source.path_join(f), vers) == OK:
			n += 1
	for d in DirAccess.get_directories_at(source):
		if d in IGNORES:
			continue
		n += copier(source.path_join(d), cible.path_join(d))
	return n
