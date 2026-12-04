class_name Journal
extends RefCounted
## Journal du jeu : écrit dans user://logs/jeu.log (le précédent est gardé dans
## jeu.precedent.log) et garde les dernières lignes pour la console.
## Sous Windows : %APPDATA%/Pacte de Cendre/logs/.
## Godot écrit aussi ses propres erreurs dans logs/godot.log au même endroit.

const DOSSIER := "user://logs"
const FICHIER := "user://logs/jeu.log"
const MAX_MEMOIRE := 300

static var lignes: PackedStringArray = []
## Fonctions appelées à chaque nouvelle ligne : f(texte: String, niveau: String).
static var ecouteurs: Array[Callable] = []
static var _fichier: FileAccess = null
static var _ouvert := false


static func info(texte: String) -> void:
	_ecrire("INFO", texte)


static func alerte(texte: String) -> void:
	_ecrire("ALERTE", texte)
	push_warning(texte)


static func erreur(texte: String) -> void:
	_ecrire("ERREUR", texte)
	push_error(texte)


static func chemin_complet() -> String:
	return ProjectSettings.globalize_path(FICHIER)


static func _ouvrir() -> void:
	_ouvert = true
	DirAccess.make_dir_recursive_absolute(DOSSIER)
	if FileAccess.file_exists(FICHIER):
		var d := DirAccess.open(DOSSIER)
		if d:
			d.rename("jeu.log", "jeu.precedent.log")
	_fichier = FileAccess.open(FICHIER, FileAccess.WRITE)
	if _fichier:
		_fichier.store_line("=== Session du %s · %s · %s ===" % [
			Time.get_datetime_string_from_system(), OS.get_name(), Engine.get_version_info().string])


static func _ecrire(niveau: String, texte: String) -> void:
	# Une ligne venue d'un autre fil (l'écriture des sauvegardes, S-2) passe par le fil principal : le fichier
	# et les écouteurs (console, interface) ne se touchent que de là.
	if OS.get_thread_caller_id() != OS.get_main_thread_id():
		(func(): _ecrire(niveau, texte)).call_deferred()
		return
	if not _ouvert:
		_ouvrir()
	var ligne := "[%s] %s : %s" % [Time.get_time_string_from_system(), niveau, texte]
	print(ligne)
	lignes.append(ligne)
	if lignes.size() > MAX_MEMOIRE:
		lignes = lignes.slice(lignes.size() - MAX_MEMOIRE)
	if _fichier:
		_fichier.store_line(ligne)
		_fichier.flush()
	for f in ecouteurs:
		if f.is_valid():
			f.call(texte, niveau)
