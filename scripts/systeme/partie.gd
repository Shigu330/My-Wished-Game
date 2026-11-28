extends RefCounted
## État de la partie partagé entre les zones, et sauvegarde sur disque.
## Le fichier est dans le dossier utilisateur de Godot (user://).

const FICHIER := "user://sauvegarde.json"

static var zone := ""
static var position := Vector3.ZERO
static var a_une_position := false
## Point d'arrivée demandé par le dernier passage emprunté.
static var arrivee := ""
static var _charge := false


static func charger() -> void:
	if _charge:
		return
	_charge = true
	if not FileAccess.file_exists(FICHIER):
		return
	var donnees = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	if donnees is Dictionary:
		zone = str(donnees.get("zone", ""))
		var p = donnees.get("position", [])
		if p is Array and p.size() == 3:
			position = Vector3(p[0], p[1], p[2])
			a_une_position = true


static func sauver(zone_actuelle: String, pos: Vector3) -> void:
	zone = zone_actuelle
	position = pos
	a_une_position = true
	var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
	if fichier == null:
		push_warning("Sauvegarde impossible : " + error_string(FileAccess.get_open_error()))
		return
	fichier.store_string(JSON.stringify({
		"zone": zone,
		"position": [pos.x, pos.y, pos.z],
		"date": Time.get_datetime_string_from_system(),
	}, "\t"))


static func changer_zone(arbre: SceneTree, zone_cible: String, point: String) -> void:
	if zone_cible == "" or not ResourceLoader.exists(zone_cible):
		return  # passage pas encore ouvert
	arrivee = point
	a_une_position = false
	arbre.change_scene_to_file.call_deferred(zone_cible)
