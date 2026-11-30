extends RefCounted
## Backend « local » : aucun store, tout est gratuit et gardé sur l'appareil.
## Un backend Steam ou mobile aura exactement ces fonctions.

const FICHIER_SUCCES := "user://succes.json"

var _succes := {}


func nom() -> String:
	return "local"


func demarrer() -> void:
	if FileAccess.file_exists(FICHIER_SUCCES):
		var d = JSON.parse_string(FileAccess.get_file_as_string(FICHIER_SUCCES))
		if d is Dictionary:
			_succes = d


func nom_joueur() -> String:
	var n := OS.get_environment("USERNAME")
	if n == "":
		n = OS.get_environment("USER")
	return n if n != "" else "Joueur"


func a_succes(id: String) -> bool:
	return _succes.has(id)


func debloquer_succes(id: String) -> void:
	_succes[id] = Time.get_datetime_string_from_system()
	# Outils de test et simulateur : ne jamais écrire les succès du joueur.
	var partie = load("res://scripts/systeme/partie.gd")
	if partie.sans_sauvegarde or partie.simulation:
		return
	var f := FileAccess.open(FICHIER_SUCCES, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_succes, "\t"))


func dossier_sauvegarde() -> String:
	return "user://"


func sauvegarde_ecrite(_chemin: String) -> void:
	pass  # pas de cloud en local


func possede(_contenu: String) -> bool:
	return true  # jeu gratuit : tout est débloqué


func creer_pair(hote: bool, adresse: String, port: int) -> MultiplayerPeer:
	var pair := ENetMultiplayerPeer.new()
	var err := pair.create_server(port, 3) if hote else pair.create_client(adresse, port)
	if err != OK:
		Journal.erreur("Réseau : impossible de %s (%s)." % ["héberger" if hote else "rejoindre", error_string(err)])
		return null
	return pair
