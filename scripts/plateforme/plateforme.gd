extends RefCounted
## Couche plateforme : tout ce qui dépend du store ou de l'appareil passe par ici,
## jamais d'appel Steam, Google Play ou App Store ailleurs dans le code.
##
## Aujourd'hui tout est gratuit : un seul « backend » local (itch.io, démo, PC, Android).
## Plus tard, brancher Steam ou un store mobile = écrire un backend avec les mêmes fonctions
## (voir backend_local.gd) et l'ajouter à BACKENDS. Le reste du jeu ne change pas.
##
## Services :
## - identité : nom du joueur sur la plateforme ;
## - succès : définis dans donnees/succes.json (moddables) ;
## - sauvegarde : dossier, et synchronisation cloud après chaque écriture ;
## - boutique : contenus possédés (tout est possédé tant que le jeu est gratuit) ;
## - réseau : fabrique le « pair » multijoueur (ENet en pair-à-pair aujourd'hui,
##   relais Steam ou serveur dédié demain), sans toucher au code du combat ;
## - appareil : mobile, tactile, réglages graphiques (donnees/plateforme.json).

const Donnees := preload("res://scripts/systeme/donnees.gd")

## Backends connus. À ajouter plus tard : "steam", "google_play", "app_store".
const BACKENDS := {
	"local": "res://scripts/plateforme/backend_local.gd",
}

static var _backend = null


static func backend():
	if _backend == null:
		var id := choisir_backend()
		_backend = load(BACKENDS.get(id, BACKENDS.local)).new()
		_backend.demarrer()
		Journal.info("Plateforme : %s (%s, %s)." % [id, OS.get_name(), "mobile" if est_mobile() else "ordinateur"])
	return _backend


## Le backend vient de donnees/plateforme.json, ou d'une étiquette d'export (ex. « steam »).
static func choisir_backend() -> String:
	for id in BACKENDS:
		if id != "local" and OS.has_feature(id):
			return id
	return str(Donnees.valeur("plateforme", "backend", "local"))


static func nom_backend() -> String:
	return backend().nom()


# --- Identité ---

static func nom_joueur() -> String:
	return backend().nom_joueur()


# --- Succès ---

static func succes_definis() -> Dictionary:
	return Donnees.table("succes", "succes")


static func debloquer_succes(id: String) -> void:
	if not succes_definis().has(id) or backend().a_succes(id):
		return
	backend().debloquer_succes(id)
	Journal.info("Succès débloqué : " + str(succes_definis()[id].get("nom", id)))


static func a_succes(id: String) -> bool:
	return backend().a_succes(id)


# --- Sauvegarde ---

static func dossier_sauvegarde() -> String:
	return backend().dossier_sauvegarde()


## À appeler après chaque écriture de sauvegarde : le backend peut l'envoyer dans le cloud.
static func sauvegarde_ecrite(chemin: String) -> void:
	backend().sauvegarde_ecrite(chemin)


# --- Boutique (rien de payant pour l'instant) ---

static func possede(contenu: String) -> bool:
	return backend().possede(contenu)


# --- Réseau ---

## Pair multijoueur pour héberger (hote = true) ou rejoindre une partie.
static func creer_pair(hote: bool, adresse := "127.0.0.1", port := 0) -> MultiplayerPeer:
	return backend().creer_pair(hote, adresse, port if port > 0 else int(Donnees.valeur("plateforme", "port", 24780)))


# --- Appareil ---

static func est_mobile() -> bool:
	return OS.has_feature("mobile") or OS.has_feature("android") or OS.has_feature("ios")


static func tactile() -> bool:
	return DisplayServer.is_touchscreen_available()


## Réglages graphiques de départ selon l'appareil (donnees/plateforme.json › qualite).
static func appliquer_reglages(fenetre: Window) -> void:
	var q: Dictionary = Donnees.valeur("plateforme", "qualite", {}).get("mobile" if est_mobile() else "ordinateur", {})
	if q.has("echelle_3d"):
		fenetre.scaling_3d_scale = float(q.echelle_3d)
	if q.has("msaa"):
		fenetre.msaa_3d = int(q.msaa) as Viewport.MSAA
	if q.has("fps_max"):
		Engine.max_fps = int(q.fps_max)
