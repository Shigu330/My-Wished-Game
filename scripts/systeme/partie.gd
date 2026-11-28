extends RefCounted
## État de la partie, unique et partagé entre toutes les scènes, et sauvegarde sur disque.
## Tout ce qui doit survivre à une fermeture du jeu vit ici : position, argent,
## inventaire, équipe, modifications de stats, choix d'histoire, ennemis battus…
## Le fichier est dans le dossier utilisateur de Godot (user://).

const VERSION_JEU := "0.3.0"
## Format du fichier de sauvegarde. À augmenter quand il change, avec une
## conversion dans _migrer() pour que les anciennes sauvegardes restent lisibles.
const VERSION_FORMAT := 2
const FICHIER := "user://sauvegarde.json"

const ARENE := "res://scenes/combat/arene.tscn"
const REFUGE := "res://scenes/test/scene_test.tscn"
## Zones connues, pour la console (« zone route »).
const ZONES := {
	"foret": "res://scenes/test/scene_test.tscn",
	"route": "res://scenes/zones/route.tscn",
}

# --- Monde ---
static var zone := ""
static var position := Vector3.ZERO
static var a_une_position := false
## Point d'arrivée demandé par le dernier passage emprunté.
static var arrivee := ""
## Ennemis de la carte déjà battus.
static var ennemis_vaincus: Array = []

# --- Progression ---
static var argent := 0
## objet -> quantité
static var inventaire := {}
## Identifiants de donnees/combattants.json. Vide = équipe de départ de groupes.json.
static var equipe: Array = []
## Stats changées pour un combattant : id -> {stat: valeur}. Utilisé par la triche et l'éditeur.
static var modifs_combattants := {}
## Choix et événements d'histoire : nom -> valeur.
static var drapeaux := {}
## Temps de jeu en secondes.
static var temps_jeu := 0.0

# --- Triche (voir la console) ---
static var triche_active := OS.is_debug_build()
static var dieu := false  # les héros ne perdent pas de PV
static var sans_rencontres := false  # toucher un ennemi ne lance pas de combat

# --- Combat en cours ---
static var combat_retour_zone := ""
static var combat_retour_position := Vector3.ZERO
static var combat_ennemi := ""
## Groupe d'ennemis à affronter (identifiant de donnees/groupes.json).
static var combat_groupe := ""

static var _charge := false


static func charger(forcer := false) -> void:
	if _charge and not forcer:
		return
	_charge = true
	if not FileAccess.file_exists(FICHIER):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(FICHIER))
	if not d is Dictionary:
		Journal.erreur("Sauvegarde illisible : " + FICHIER)
		return
	d = _migrer(d)
	zone = str(d.get("zone", ""))
	var p = d.get("position", [])
	a_une_position = p is Array and p.size() == 3
	if a_une_position:
		position = Vector3(p[0], p[1], p[2])
	ennemis_vaincus = d.get("ennemis_vaincus", [])
	argent = int(d.get("argent", 0))
	inventaire = d.get("inventaire", {})
	equipe = d.get("equipe", [])
	modifs_combattants = d.get("modifs_combattants", {})
	drapeaux = d.get("drapeaux", {})
	temps_jeu = float(d.get("temps_jeu", 0.0))
	if d.has("triche_active"):
		triche_active = bool(d.triche_active)
	Journal.info("Sauvegarde chargée (format %d, zone %s)." % [int(d.get("version_format", 1)), zone])


static func sauver(zone_actuelle: String, pos: Vector3) -> void:
	zone = zone_actuelle
	position = pos
	a_une_position = true
	var fichier := FileAccess.open(FICHIER, FileAccess.WRITE)
	if fichier == null:
		Journal.erreur("Sauvegarde impossible : " + error_string(FileAccess.get_open_error()))
		return
	fichier.store_string(JSON.stringify({
		"version_format": VERSION_FORMAT,
		"version_jeu": VERSION_JEU,
		"date": Time.get_datetime_string_from_system(),
		"zone": zone,
		"position": [pos.x, pos.y, pos.z],
		"ennemis_vaincus": ennemis_vaincus,
		"argent": argent,
		"inventaire": inventaire,
		"equipe": equipe,
		"modifs_combattants": modifs_combattants,
		"drapeaux": drapeaux,
		"temps_jeu": temps_jeu,
		"triche_active": triche_active,
	}, "\t"))


## Convertit une ancienne sauvegarde vers le format actuel.
static func _migrer(d: Dictionary) -> Dictionary:
	var v := int(d.get("version_format", 1))
	if v < 2:
		# Format 1 : seulement zone, position, date.
		d.version_format = 2
	return d


# --- Progression ---

static func ajouter_argent(n: int) -> void:
	argent = maxi(0, argent + n)


static func ajouter_objet(objet: String, n := 1) -> void:
	var q: int = int(inventaire.get(objet, 0)) + n
	if q <= 0:
		inventaire.erase(objet)
	else:
		inventaire[objet] = q


static func modifier_stat(id_combattant: String, stat: String, valeur) -> void:
	if not modifs_combattants.has(id_combattant):
		modifs_combattants[id_combattant] = {}
	modifs_combattants[id_combattant][stat] = valeur


# --- Scènes ---

static func changer_zone(arbre: SceneTree, zone_cible: String, point: String) -> void:
	if zone_cible == "" or not ResourceLoader.exists(zone_cible):
		return  # passage pas encore ouvert
	arrivee = point
	a_une_position = false
	arbre.change_scene_to_file.call_deferred(zone_cible)


static func lancer_combat(arbre: SceneTree, zone_actuelle: String, pos: Vector3, id_ennemi: String, groupe := "") -> void:
	combat_groupe = groupe
	combat_retour_zone = zone_actuelle
	combat_retour_position = pos
	combat_ennemi = id_ennemi
	Journal.info("Combat : groupe « %s » (ennemi %s)." % [groupe, id_ennemi])
	arbre.change_scene_to_file.call_deferred(ARENE)


static func terminer_combat(arbre: SceneTree, victoire: bool) -> void:
	Journal.info("Fin de combat : %s." % ("victoire" if victoire else "défaite"))
	if victoire and combat_retour_zone != "":
		if combat_ennemi != "" and not combat_ennemi in ennemis_vaincus:
			ennemis_vaincus.append(combat_ennemi)
		zone = combat_retour_zone
		position = combat_retour_position
		a_une_position = true
	else:
		# Défaite (ou arène lancée seule) : retour au dernier refuge.
		zone = REFUGE
		arrivee = "depart"
		a_une_position = false
	arbre.change_scene_to_file.call_deferred(zone)
