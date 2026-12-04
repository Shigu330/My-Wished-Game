extends RefCounted
## État de la partie, unique et partagé entre toutes les scènes, et sauvegarde sur disque.
## Tout ce qui doit survivre à une fermeture du jeu vit ici : position, argent,
## inventaire, équipe, modifications de stats, choix d'histoire, ennemis battus…
## Le fichier est dans le dossier utilisateur de Godot (user://).

const VERSION_JEU := "0.3.0"
## Format du fichier de sauvegarde. À augmenter quand il change, avec une
## conversion dans _migrer() pour que les anciennes sauvegardes restent lisibles.
const VERSION_FORMAT := 5
## Ancien fichier unique (avant les emplacements), repris dans l'emplacement 1.
const FICHIER := "user://sauvegarde.json"
const NB_EMPLACEMENTS := 3
## Emplacement de sauvegarde utilisé (1 à 3), choisi au menu principal.
static var emplacement := 1

const ARENE := "res://scenes/combat/arene.tscn"
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")
const Etages := preload("res://scripts/monde/etages.gd")
## Le hameau de Souchebrune : départ d'une nouvelle partie, et refuge après une défaite.
const REFUGE := "res://scenes/zones/souchebrune.tscn"
## Nom affiché de chaque zone (menu Charger).
const NOMS_ZONES := {
	"res://scenes/zones/souchebrune.tscn": "Hameau de Souchebrune",
	"res://scenes/test/scene_test.tscn": "Bois de Cendre",
	"res://scenes/zones/route.tscn": "Route marchande",
	"res://scenes/zones/poste.tscn": "Poste impérial",
	"res://scenes/zones/montee.tscn": "La Montée",
	"res://scenes/zones/clairiere.tscn": "Clairière des cerfs",
	"res://scenes/zones/etang.tscn": "Étang aux rainettes",
	"res://scenes/etages/etage_1.tscn": "Étage 1 · Les Racines",
	"res://scenes/etages/etage_2.tscn": "Étage 2 · Les Bassins",
	"res://scenes/zones/bassins_rives.tscn": "Rives du Bas",
	"res://scenes/zones/mareuil.tscn": "Mareuil",
	"res://scenes/zones/bassins_lacs.tscn": "Lacs en escalier",
	"res://scenes/zones/gouffre.tscn": "Gouffre d'Ondoire",
	"res://scenes/etages/etage_3.tscn": "Étage 3 · La Fracture",
	"res://scenes/zones/fracture_carreau.tscn": "Carreau de la mine",
	"res://scenes/zones/fracture_galeries.tscn": "Galeries de cristal",
	"res://scenes/zones/fracture_refuge.tscn": "Refuge des Cavés",
	"res://scenes/zones/fracture_antre.tscn": "Antre du Mur",
	"res://scenes/etages/etage_4.tscn": "Étage 4 · Les Fournaises",
	"res://scenes/zones/fournaises_forges.tscn": "Forges des Braisiers",
	"res://scenes/zones/fournaises_coulees.tscn": "Coulées ardentes",
	"res://scenes/zones/fournaises_fosse.tscn": "La Fosse",
	"res://scenes/zones/fournaises_cheminee.tscn": "Grande Cheminée",
	"res://scenes/etages/etage_5.tscn": "Étage 5 · Les Hauts-Vents",
	"res://scenes/zones/vents_quai.tscn": "Quai des nuées",
	"res://scenes/zones/vents_veilleurs.tscn": "Sanctuaire des Veilleurs",
	"res://scenes/zones/vents_archive.tscn": "Archive des bâtisseurs",
	"res://scenes/zones/vents_nid.tscn": "Nid de Haute-Aile",
	"res://scenes/etages/etage_6.tscn": "Étage 6 · Le Ciel captif",
	"res://scenes/zones/orage_passerelles.tscn": "Passerelles de l'orage",
	"res://scenes/zones/orage_station.tscn": "Station de Hesk",
	"res://scenes/zones/orage_pompes.tscn": "Les Pompes",
	"res://scenes/zones/orage_coeur.tscn": "Cœur de l'orage",
	"res://scenes/etages/etage_7.tscn": "Étage 7 · Le Faîte",
	"res://scenes/zones/faite_village.tscn": "Village du Faîte",
	"res://scenes/zones/faite_enclos.tscn": "Les Enclos",
	"res://scenes/zones/faite_qg.tscn": "Quartier de la Légate",
	"res://scenes/zones/faite_porte.tscn": "La Porte",
}
## Zones connues, pour la console (« zone route »).
const ZONES := {
	"hameau": "res://scenes/zones/souchebrune.tscn",
	"foret": "res://scenes/test/scene_test.tscn",
	"route": "res://scenes/zones/route.tscn",
	"poste": "res://scenes/zones/poste.tscn",
	"montee": "res://scenes/zones/montee.tscn",
	"clairiere": "res://scenes/zones/clairiere.tscn",
	"etang": "res://scenes/zones/etang.tscn",
	"rives": "res://scenes/zones/bassins_rives.tscn",
	"mareuil": "res://scenes/zones/mareuil.tscn",
	"lacs": "res://scenes/zones/bassins_lacs.tscn",
	"gouffre": "res://scenes/zones/gouffre.tscn",
	"carreau": "res://scenes/zones/fracture_carreau.tscn",
	"galeries": "res://scenes/zones/fracture_galeries.tscn",
	"refuge": "res://scenes/zones/fracture_refuge.tscn",
	"antre": "res://scenes/zones/fracture_antre.tscn",
	"forges": "res://scenes/zones/fournaises_forges.tscn",
	"coulees": "res://scenes/zones/fournaises_coulees.tscn",
	"fosse": "res://scenes/zones/fournaises_fosse.tscn",
	"cheminee": "res://scenes/zones/fournaises_cheminee.tscn",
	"quai": "res://scenes/zones/vents_quai.tscn",
	"veilleurs": "res://scenes/zones/vents_veilleurs.tscn",
	"archive": "res://scenes/zones/vents_archive.tscn",
	"nid": "res://scenes/zones/vents_nid.tscn",
	"passerelles": "res://scenes/zones/orage_passerelles.tscn",
	"station": "res://scenes/zones/orage_station.tscn",
	"pompes": "res://scenes/zones/orage_pompes.tscn",
	"coeur_orage": "res://scenes/zones/orage_coeur.tscn",
	"village_faite": "res://scenes/zones/faite_village.tscn",
	"enclos": "res://scenes/zones/faite_enclos.tscn",
	"qg": "res://scenes/zones/faite_qg.tscn",
	"porte": "res://scenes/zones/faite_porte.tscn",
}

# --- Monde ---
static var zone := ""
static var position := Vector3.ZERO
static var a_une_position := false
## Point d'arrivée demandé par le dernier passage emprunté.
static var arrivee := ""
## Zone où revenir après un Pacte lancé hors du Cercle (Appelé délivré en route). Vide = le Cercle.
static var retour_pacte := ""
## Ennemis de la carte déjà battus.
static var ennemis_vaincus: Array = []
## Bêtes sauvages battues ou capturées : elles reviennent au prochain lancement (non sauvegardé).
static var sauvages_partis: Array = []
## Monstres ordinaires battus qui reviendront : id -> temps de jeu de leur défaite (donnees/chasses.json › reapparition_s).
static var retours: Dictionary = {}
## Créatures capturées, en réserve (même format que la créature d'un héros).
static var reserve: Array = []
## Créatures portées (en plus de celle de chaque héros) : on en garde peu sur soi, le reste part en réserve.
static var portees: Array = []
## Travail d'artisanat sur les pièces (forge, gravure, remodelage) : voir scripts/systeme/artisanat.gd.
static var artisanat: Dictionary = {}
## Mode Exigeant (Règles du Pacte) : choisi au début seulement. Un héros à terre en fin de combat meurt
## pour de bon, sauf si un point de Destin le retient ; une défaite sans Destin rompt le Pacte (fin de la partie).
static var exigeant := false
## Contraintes du Pacte cochées en début de partie (donnees/contraintes.json), ex. ["cendre", "sans_repli"].
static var contraintes: Array = []
static var destin := 0
const DESTIN_DEPART := 3
const DESTIN_MAX := 5
const MAX_PORTEES := 4
## Bestiaire : animal -> {vu: bool, captures: n}.
static var bestiaire := {}

# --- Progression ---
static var argent := 0
## objet -> quantité
static var inventaire := {}
## Héros joués : identifiants de donnees/combattants.json. Vide = les premiers héros
## de equipe_depart (groupes.json), un par joueur. Voir equipe_active().
static var equipe: Array = []
## Nombre de joueurs de la partie (1 à 4). En solo : un seul héros et sa créature.
## Les combats s'équilibrent sur le nombre de héros présents (groupes.json › equilibrage).
static var nb_joueurs := 1
## Solo, choisi en début de partie : « recrutement » (les autres héros rejoignent en route)
## ou « seul » (un héros et sa créature tout le jeu).
static var mode_solo := "recrutement"
## Stats changées pour un combattant : id -> {stat: valeur}. Utilisé par la triche et l'éditeur.
static var modifs_combattants := {}
## Événements du monde, communs à toute l'équipe : nom -> valeur.
static var drapeaux := {}

# --- Joueurs et héros (prévu pour la coop à 4 : un joueur par héros) ---
## joueur -> {nom}. « local » = la personne devant l'écran.
static var joueurs := {"local": {"nom": "Joueur"}}
## héros -> {joueur, choix: {nom: valeur}, alignement: -100 (Chaos) … +100 (Bon), creature: {} }.
## Chaque héros garde ses propres choix, son alignement et sa créature, même en solo.
static var heros := {}
## Temps de jeu en secondes.
static var temps_jeu := 0.0
## Secondes passées par section (lieu, ou « Combats ») : la mesure de la démo.
static var temps_sections := {}
## PV perdus qui restent d'un combat à l'autre : id du combattant (héros ou « creature_<héros> ») → PV manquants.
## On les retrouve avec des soins, des objets, au repos (sanctuaire, feu de camp) ou en se repliant au refuge.
static var pv_manquants := {}

# --- Triche (voir la console) ---
static var triche_active := OS.is_debug_build()
static var dieu := false  # les héros ne perdent pas de PV
static var sans_rencontres := false  # toucher un ennemi ne lance pas de combat
## Répit à la sortie d'un combat (SUIVI P-38) : jusqu'à cet instant (ms), aucune rencontre ne se
## lance ; le temps de voir où l'on est avant qu'une bête ou une ronde ne réengage.
static var repit_jusqu := 0
const REPIT_MS := 3000


static func en_repit() -> bool:
	return Time.get_ticks_msec() < repit_jusqu
static var sans_sauvegarde := false  # outils de mesure et tests : ne jamais écrire la sauvegarde du joueur

# --- Combat en cours ---
static var combat_retour_zone := ""
static var combat_retour_position := Vector3.ZERO
static var combat_ennemi := ""
## Outil de test (console « xp_x ») : multiplie l'expérience des combats. Jamais sauvegardé.
static var multiplicateur_xp := 1.0
## Groupe d'ennemis à affronter (identifiant de donnees/groupes.json).
static var combat_groupe := ""
## Graine du hasard du prochain combat (0 = au hasard). En ligne, l'hôte la choisit.
static var combat_graine := 0

static var _charge := false
## S-6 : la partie de l'emplacement vient d'une version plus récente du jeu. Elle n'est ni ouverte ni réécrite.
static var trop_recente := false
## S-7 : résumés des emplacements déjà lus par le menu, gardés tant que leurs fichiers ne changent pas.
static var _resumes := {}
## S-5 : type attendu de chaque champ d'une sauvegarde. Un champ d'un autre type (fichier retouché à la main ou
## par un mod) reprend cette valeur par défaut au lieu d'arrêter le chargement en erreur. Les nombres entiers et
## à virgule se valent (le JSON ne les distingue pas).
const TYPES_SAUVEGARDE := {
	"version_format": 1, "numero_ecriture": 0, "date": "", "version_jeu": "", "zone": "", "lieu": "",
	"position": [], "ennemis_vaincus": [], "retours": {}, "argent": 0, "inventaire": {}, "equipe": [],
	"nb_joueurs": 1, "mode_solo": "recrutement", "modifs_combattants": {}, "drapeaux": {},
	"joueurs": {"local": {"nom": "Joueur"}}, "reserve": [], "portees": [], "artisanat": {}, "exigeant": false,
	"contraintes": [], "destin": 0, "pacte_rompu": false, "bestiaire": {}, "heros": {}, "temps_jeu": 0.0,
	"temps_sections": {}, "pv_manquants": {}, "triche_active": false,
}


static func fichier(n := 0) -> String:
	return "user://sauvegarde_%d.json" % (n if n > 0 else emplacement)


## Résumé d'un emplacement pour le menu : {} s'il est vide.
static func resume(n: int) -> Dictionary:
	_reprendre_ancien_fichier()
	return resume_fichier(fichier(n))


## Résumé d'un fichier d'emplacement : {} s'il n'y a rien, {"illisible": true} si rien ne se lit,
## {"plus_recente": true, "date", "version_jeu"} si la partie vient d'une version plus récente du jeu (S-6),
## sinon la partie convertie au format actuel, chaque champ au bon type (S-5). S-7 : le résumé est gardé tant
## que les fichiers de l'emplacement ne changent pas (le menu ne relit plus 5 fichiers à chaque affichage), et
## la lecture pour le menu n'écrit rien au journal : c'est le chargement qui note une reprise de copie.
static func resume_fichier(chemin: String) -> Dictionary:
	attendre_ecritures()  # S-2 : une écriture en cours finit avant qu'on prenne l'empreinte des fichiers.
	var signature := _signature(chemin)
	if signature == "":
		_resumes.erase(chemin)
		return {}
	var garde: Dictionary = _resumes.get(chemin, {})
	if str(garde.get("signature", "")) == signature:
		return garde.resume
	var d = _lire_sauvegarde(chemin, false)
	var r: Dictionary
	if not d is Dictionary:
		r = {"illisible": true}
	elif est_trop_recente(d):
		r = {"plus_recente": true, "date": str(d.get("date", "")), "version_jeu": str(d.get("version_jeu", "?"))}
	else:
		r = _migrer(normaliser(d))
	_resumes[chemin] = {"signature": signature, "resume": r}
	return r


## Empreinte des fichiers d'un emplacement (nom, date de modification, taille) : "" s'il n'y en a aucun.
static func _signature(chemin: String) -> String:
	var t := ""
	for c in fichiers_emplacement(chemin):
		var f := FileAccess.open(c, FileAccess.READ) if FileAccess.file_exists(c) else null
		if f:
			t += "%s:%d:%d;" % [c.get_file(), FileAccess.get_modified_time(c), f.get_length()]
	return t


## S-6 : la sauvegarde a-t-elle un format plus récent que celui que ce jeu sait lire ?
static func est_trop_recente(d: Dictionary) -> bool:
	return int(_nombre(d.get("version_format", 1), 1)) > VERSION_FORMAT


static func _nombre(v, defaut: float) -> float:
	return float(v) if v is int or v is float else defaut


## S-5 : remet au type attendu chaque champ connu de la sauvegarde (TYPES_SAUVEGARDE). Un champ absent le reste
## (le chargement prend alors sa valeur par défaut) ; un héros qui n'est pas une fiche est écarté ; une position
## qui n'est pas trois nombres est oubliée. Rend la même sauvegarde, corrigée sur place.
static func normaliser(d: Dictionary) -> Dictionary:
	for cle in TYPES_SAUVEGARDE:
		if not d.has(cle):
			continue
		var defaut = TYPES_SAUVEGARDE[cle]
		var v = d[cle]
		var bon: bool
		if defaut is int or defaut is float:
			bon = v is int or v is float
		else:
			bon = typeof(v) == typeof(defaut)
		if not bon:
			d[cle] = defaut.duplicate(true) if defaut is Array or defaut is Dictionary else defaut
	var p: Array = d.get("position", [])
	if not (p.size() == 3 and p.all(func(x): return x is int or x is float)):
		d.erase("position")
	var hs: Dictionary = d.get("heros", {})
	for id in hs.keys():
		if not hs[id] is Dictionary:
			hs.erase(id)
	return d


## L'emplacement a-t-il une partie : son principal, un .tmp resté là ou une copie de secours.
static func existe(n := 0) -> bool:
	return fichiers_emplacement(fichier(n)).any(func(c): return FileAccess.file_exists(c))


## L'emplacement sauvegardé le plus récemment (0 s'il n'y en a aucun).
static func dernier_emplacement() -> int:
	var meilleur := 0
	var date := ""
	for n in range(1, NB_EMPLACEMENTS + 1):
		var r := resume(n)
		if not r.is_empty() and not r.has("illisible") and not r.has("plus_recente") and str(r.get("date", "")) > date:
			date = str(r.get("date", ""))
			meilleur = n
	return meilleur


static func effacer_emplacement(n: int) -> void:
	_numeros.erase(fichier(n))
	_resumes.erase(fichier(n))
	for c in fichiers_emplacement(fichier(n)):
		if FileAccess.file_exists(c):
			DirAccess.remove_absolute(c)


static func _reprendre_ancien_fichier() -> void:
	if FileAccess.file_exists(FICHIER) and not FileAccess.file_exists(fichier(1)):
		DirAccess.rename_absolute(FICHIER, fichier(1))


## Remet tout l'état de la partie à zéro (nouvelle partie).
static func reinitialiser() -> void:
	zone = ""
	position = Vector3.ZERO
	a_une_position = false
	arrivee = ""
	ennemis_vaincus = []
	sauvages_partis = []
	retours = {}
	reserve = []
	portees = []
	artisanat = {}
	exigeant = false
	contraintes = []
	destin = 0
	bestiaire = {}
	argent = 0
	inventaire = {}
	equipe = []
	nb_joueurs = 1
	mode_solo = "recrutement"
	modifs_combattants = {}
	drapeaux = {}
	joueurs = {"local": {"nom": Plateforme.nom_joueur()}}
	heros = {}
	temps_jeu = 0.0
	temps_sections = {}
	pv_manquants = {}
	dieu = false
	sans_rencontres = false


## Nouvelle partie dans l'emplacement n : « seul » ou « recrutement » (Solitaire / Compagnie).
static func nouvelle_partie(arbre: SceneTree, n: int, mode: String, id_heros := "", mode_exigeant := false, liste_contraintes: Array = []) -> void:
	_oublier_monde()  # S-4 : jamais le monde gardé d'une autre partie (coffres, PNJ, ennemis).
	reinitialiser()
	emplacement = n
	trop_recente = false  # S-6 : le joueur a choisi d'écraser l'emplacement (le menu demande de confirmer).
	mode_solo = mode
	exigeant = mode_exigeant
	contraintes = liste_contraintes.duplicate()
	destin = DESTIN_DEPART if mode_exigeant else 0
	if id_heros != "":
		equipe = [id_heros]
	_charge = true
	Journal.info("Nouvelle partie : emplacement %d, mode %s." % [n, mode])
	aller(arbre, REFUGE, "depart")


## Charge l'emplacement n et y emmène le joueur.
static func continuer(arbre: SceneTree, n: int) -> void:
	_oublier_monde()  # S-4 : le monde gardé appartient à la partie quittée, pas à celle qu'on reprend.
	emplacement = n
	charger(true)
	if trop_recente:
		return  # S-6 : partie d'une version plus récente du jeu, ni ouverte ni réécrite (le menu le dit).
	if drapeaux.get("pacte_rompu", false):
		return  # Exigeant : cette partie est finie (le menu le dit).
	var cible := zone if zone != "" and ResourceLoader.exists(zone) else REFUGE
	# « Précédemment… » : un court rappel, posé sur la racine pour survivre au changement de scène.
	if not simulation and arbre.root:
		var Prec = load("res://scripts/interface/precedemment.gd")
		var lieu := Etages.nom_lieu(zone, position, NOMS_ZONES) if a_une_position else str(NOMS_ZONES.get(zone, ""))
		arbre.root.add_child.call_deferred(Prec.new(Prec.rappel(lieu)))
	aller(arbre, cible, "" if a_une_position else "depart")


static func charger(forcer := false) -> void:
	if _charge and not forcer:
		return
	_charge = true
	trop_recente = false
	# Tests et outils de mesure (SUIVI P-120) : ils ne lisent jamais la sauvegarde du joueur. Avant, une
	# zone créée par un test suivait sa sauvegarde (sur le PC, la partie de jonathan) et changeait de scène.
	if sans_sauvegarde:
		return
	_reprendre_ancien_fichier()
	if not existe():
		return
	reinitialiser()
	var d = _lire_sauvegarde(fichier())
	if not d is Dictionary:
		Journal.erreur("Sauvegarde illisible : " + fichier())
		return
	if est_trop_recente(d):
		# S-6 : avant, elle était chargée puis réécrite dans l'ancien format, et perdait ce qu'il ne connaît pas.
		trop_recente = true
		Journal.erreur("Sauvegarde %s faite avec une version plus récente du jeu (format %d, ce jeu lit jusqu'au %d) : ni ouverte ni réécrite." % [
			fichier().get_file(), int(_nombre(d.get("version_format"), 0)), VERSION_FORMAT])
		return
	appliquer(d)
	Journal.info("Sauvegarde chargée (format %d, zone %s)." % [int(_nombre(d.get("version_format", 1), 1)), zone])


## Range le contenu d'une sauvegarde dans l'état de la partie, après l'avoir remis aux bons types (S-5) et
## converti au format actuel.
static func appliquer(d: Dictionary) -> void:
	d = _migrer(normaliser(d))
	zone = str(d.get("zone", ""))
	var p = d.get("position", [])
	a_une_position = p is Array and p.size() == 3
	if a_une_position:
		position = Vector3(p[0], p[1], p[2])
	_vers_etage()
	ennemis_vaincus = d.get("ennemis_vaincus", [])
	retours = d.get("retours", {})
	argent = int(d.get("argent", 0))
	inventaire = d.get("inventaire", {})
	equipe = d.get("equipe", [])
	nb_joueurs = clampi(int(d.get("nb_joueurs", 1)), 1, 4)
	mode_solo = str(d.get("mode_solo", "recrutement"))
	modifs_combattants = d.get("modifs_combattants", {})
	drapeaux = d.get("drapeaux", {})
	temps_jeu = float(d.get("temps_jeu", 0.0))
	temps_sections = d.get("temps_sections", {})
	pv_manquants = d.get("pv_manquants", {})
	joueurs = d.get("joueurs", joueurs)
	reserve = d.get("reserve", [])
	portees = d.get("portees", [])
	artisanat = d.get("artisanat", {})
	exigeant = bool(d.get("exigeant", false))
	contraintes = d.get("contraintes", [])
	destin = int(d.get("destin", 0))
	bestiaire = d.get("bestiaire", {})
	heros = d.get("heros", {})
	_traits_anciennes_creatures()
	# Pièces trouvées en combat : réinscrites dans la table des objets.
	load("res://scripts/systeme/butin.gd").enregistrer_tous()
	_migrer_recompenses()
	if d.has("triche_active"):
		triche_active = bool(d.triche_active)


static func sauver(zone_actuelle: String, pos: Vector3) -> void:
	zone = zone_actuelle
	position = pos
	a_une_position = true
	if sans_sauvegarde or trop_recente:
		return  # S-6 : jamais réécrire dans l'ancien format une partie d'une version plus récente du jeu.
	var cible := fichier()
	var texte := JSON.stringify({
		"version_format": VERSION_FORMAT,
		"version_jeu": VERSION_JEU,
		"date": Time.get_datetime_string_from_system(),
		"numero_ecriture": _numero_suivant(cible),
		"zone": zone,
		"lieu": Etages.nom_lieu(zone, pos, NOMS_ZONES),
		"position": [pos.x, pos.y, pos.z],
		"ennemis_vaincus": ennemis_vaincus,
		"retours": retours,
		"argent": argent,
		"inventaire": inventaire,
		"equipe": equipe,
		"nb_joueurs": nb_joueurs,
		"mode_solo": mode_solo,
		"modifs_combattants": modifs_combattants,
		"drapeaux": drapeaux,
		"joueurs": joueurs,
		"reserve": reserve,
		"portees": portees,
		"artisanat": artisanat,
		"exigeant": exigeant,
		"contraintes": contraintes,
		"destin": destin,
		"pacte_rompu": bool(drapeaux.get("pacte_rompu", false)),
		"bestiaire": bestiaire,
		"heros": heros,
		"temps_jeu": temps_jeu,
		"temps_sections": temps_sections,
		"pv_manquants": pv_manquants,
		"triche_active": triche_active,
	}, "\t")
	lancer_ecriture(cible, texte, emplacement, zone, temps_jeu)


## Écriture hors du fil principal (S-2, 04/12) : le texte est figé ici, au moment de sauver ; les fichiers
## (.tmp, copies, remplacement, journal) s'écrivent sur un fil à part, pour ne pas figer l'image. Une seule
## écriture à la fois ; si l'on sauve encore pendant qu'elle tourne, seule la plus récente attend son tour.
## « asynchrone » = false : tout se fait tout de suite (outils, tests qui relisent aussitôt).
static var asynchrone := true
static var _verrou := Mutex.new()
static var _attente: Array = []
static var _actif := false
static var _tache := -1


static func lancer_ecriture(cible: String, texte: String, n: int, z: String, t: float) -> void:
	var travail := [cible, texte, n, z, t]
	_resumes.erase(cible)  # S-7 : le résumé gardé pour le menu est périmé (fil principal : pas de partage).
	if not asynchrone:
		_ecrire_et_noter(travail)
		return
	_verrou.lock()
	_attente = travail
	var demarrer := not _actif
	_actif = true
	_verrou.unlock()
	if demarrer:
		if _tache != -1:
			WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = WorkerThreadPool.add_task(_boucle_ecriture, false, "Sauvegarde")


static func _boucle_ecriture() -> void:
	while true:
		_verrou.lock()
		var travail := _attente
		_attente = []
		if travail.is_empty():
			_actif = false
			_verrou.unlock()
			return
		_verrou.unlock()
		_ecrire_et_noter(travail)


static func _ecrire_et_noter(travail: Array) -> void:
	var resultat := ecrire_sauvegarde(travail[0], travail[1])
	noter_sauvegarde(travail[2], travail[3], travail[4], resultat)
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		Plateforme.sauvegarde_ecrite(travail[0])
	else:
		Plateforme.sauvegarde_ecrite.call_deferred(travail[0])


## Attend la fin de l'écriture en cours (avant de relire un emplacement, et en quittant le jeu).
static func attendre_ecritures() -> void:
	if _tache != -1:
		WorkerThreadPool.wait_for_task_completion(_tache)
		_tache = -1
	# Une sauvegarde arrivée juste après la fin de la boucle : écrite ici.
	_verrou.lock()
	var reste := _attente
	_attente = []
	_actif = false
	_verrou.unlock()
	if not reste.is_empty():
		_ecrire_et_noter(reste)


## Numéro d'écriture (S-3) : +1 à chaque sauvegarde d'un emplacement, toujours au-dessus de tous ses fichiers
## (principal, .tmp, copies), même pour une nouvelle partie posée sur un emplacement occupé. C'est lui qui dit
## quel fichier est le plus récent : l'heure locale peut reculer (changement d'heure, horloge remise).
static var _numeros := {}


static func _numero_suivant(chemin: String) -> int:
	if not _numeros.has(chemin):
		var plus_haut := 0
		for c in fichiers_emplacement(chemin):
			if FileAccess.file_exists(c):
				var d = JSON.parse_string(FileAccess.get_file_as_string(c))
				if d is Dictionary:
					plus_haut = maxi(plus_haut, int(d.get("numero_ecriture", 0)))
		_numeros[chemin] = plus_haut
	_numeros[chemin] = int(_numeros[chemin]) + 1
	return _numeros[chemin]


## Journal des sauvegardes (03/12, après des copies de secours de l'emplacement 2 inexpliquées faute de
## journal) : une ligne par écriture (heure, emplacement, zone, temps de jeu, résultat), à part des journaux
## du moteur que Godot fait tourner vite. On garde les 2 000 dernières lignes (le fichier peut monter au double
## avant d'être coupé, S-2).
static var journal_sauvegardes := "user://journal_sauvegardes.txt"
static var lignes_journal := 2000


static func noter_sauvegarde(n: int, z: String, t: float, resultat: String) -> void:
	var ligne := "%s | emplacement %d | %s | %.1f s | %s" % [Time.get_datetime_string_from_system(), n, z, t, resultat]
	# S-2 (04/12) : la ligne s'ajoute au bout du fichier ; il n'est réécrit (les « lignes_journal » dernières
	# gardées) que lorsqu'il dépasse le double de la limite, pas à chaque sauvegarde.
	var existe := FileAccess.file_exists(journal_sauvegardes)
	if not _compte_journal.has(journal_sauvegardes):
		var nb_lu := 0
		if existe:
			nb_lu = FileAccess.get_file_as_string(journal_sauvegardes).split("\n", false).size()
		_compte_journal[journal_sauvegardes] = nb_lu
	var f := FileAccess.open(journal_sauvegardes, FileAccess.READ_WRITE if existe else FileAccess.WRITE)
	if f == null:
		return
	f.seek_end()
	f.store_string(ligne + "\n")
	f.close()
	var nb := int(_compte_journal[journal_sauvegardes]) + 1
	if nb > 2 * lignes_journal:
		var lignes: PackedStringArray = FileAccess.get_file_as_string(journal_sauvegardes).split("\n", false)
		lignes = lignes.slice(maxi(0, lignes.size() - lignes_journal))
		var g := FileAccess.open(journal_sauvegardes, FileAccess.WRITE)
		if g:
			g.store_string("\n".join(lignes) + "\n")
			g.close()
		nb = lignes.size()
	_compte_journal[journal_sauvegardes] = nb


## Lignes du journal des sauvegardes, comptées une fois par session (par chemin) puis tenues à jour.
static var _compte_journal := {}


## Nombre d'essais pour remplacer le principal par le .tmp (un antivirus ou un indexeur peut le tenir ouvert
## un instant), avec une courte pause entre deux.
const ESSAIS_REMPLACEMENT := 3


## Écrit une sauvegarde sans jamais perdre la partie (03/12) : d'abord dans <cible>.tmp (une coupure en
## pleine écriture ne casse rien), rotation des copies de secours, puis le .tmp remplace le principal.
## Chaque opération sur les fichiers est vérifiée et chaque échec va au journal. Si le principal ne se
## remplace pas (fichier tenu ouvert…), on réessaie, puis on l'écrit directement ; si même cela échoue,
## la partie reste dans le .tmp, que le chargement sait reprendre. Rend « ok… » ou « échec… ».
static func ecrire_sauvegarde(cible: String, texte: String) -> String:
	var tmp := cible + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		var e := error_string(FileAccess.get_open_error())
		Journal.erreur("Sauvegarde impossible (%s) : %s" % [tmp.get_file(), e])
		return "échec : .tmp non écrit (%s)" % e
	f.store_string(texte)
	f.close()
	var notes: PackedStringArray = _tourner_copies(cible)
	var err := OK
	for essai in ESSAIS_REMPLACEMENT:
		err = OK
		if FileAccess.file_exists(cible):
			err = DirAccess.remove_absolute(cible)
		if err == OK:
			err = DirAccess.rename_absolute(tmp, cible)
		if err == OK:
			return "ok" if notes.is_empty() else "ok (%s)" % ", ".join(notes)
		OS.delay_msec(60)
	Journal.erreur("Sauvegarde : %s ne se remplace pas (%s) ; écriture directe." % [cible.get_file(), error_string(err)])
	var g := FileAccess.open(cible, FileAccess.WRITE)
	if g:
		g.store_string(texte)
		g.close()
		if FileAccess.get_file_as_string(cible) == texte:
			if DirAccess.remove_absolute(tmp) != OK:
				Journal.erreur("Sauvegarde : %s reste en place (sans danger)." % tmp.get_file())
			return "ok, écrite directement (remplacement impossible : %s)" % error_string(err)
	Journal.erreur("Sauvegarde : %s non écrit ; la partie est gardée dans %s." % [cible.get_file(), tmp.get_file()])
	return "échec : partie gardée dans %s (%s)" % [tmp.get_file(), error_string(err)]


## Trois copies de secours (.1 la plus récente, .3 la plus ancienne), espacées d'au moins 5 minutes de jeu
## (S-1). Elles ne servent qu'à relire
## une sauvegarde abîmée : on ne choisit pas d'y revenir (le mode Exigeant reste sans retour).
const NB_COPIES := 3


## Décale les copies (.2 → .3, .1 → .2) et copie le principal en .1. Chaque échec va au journal et dans la
## liste rendue ; il n'arrête pas la sauvegarde (les copies ne sont qu'un filet).
static func _tourner_copies(chemin: String) -> PackedStringArray:
	var notes: PackedStringArray = []
	if not FileAccess.file_exists(chemin):
		return notes
	# S-1 (04/12) : les copies sont espacées d'au moins « ecart_copies » secondes de jeu. Si le principal qu'on
	# va remplacer n'a pas ce temps de plus que la copie .1, les copies restent telles quelles : trois
	# sauvegardes rapprochées (porte, combat, porte) ne chassent plus les copies d'il y a une heure.
	if FileAccess.file_exists(chemin + ".1"):
		var t_principal = _temps_de(chemin)
		var t_copie = _temps_de(chemin + ".1")
		if t_principal != null and t_copie != null and t_principal >= t_copie and t_principal - t_copie < ecart_copies:
			return notes
	for i in range(NB_COPIES, 1, -1):
		var avant := "%s.%d" % [chemin, i - 1]
		var apres := "%s.%d" % [chemin, i]
		if FileAccess.file_exists(avant):
			if FileAccess.file_exists(apres) and DirAccess.remove_absolute(apres) != OK:
				notes.append("%s non effacé" % apres.get_file())
			var e := DirAccess.rename_absolute(avant, apres)
			if e != OK:
				notes.append("%s → %s : %s" % [avant.get_file(), apres.get_file(), error_string(e)])
	var e2 := DirAccess.copy_absolute(chemin, chemin + ".1")
	if e2 != OK:
		notes.append("copie .1 : %s" % error_string(e2))
	for n in notes:
		Journal.erreur("Copies de secours : " + n)
	return notes


## Écart minimal entre deux copies de secours, en secondes de temps de jeu (S-1 : 5 minutes).
static var ecart_copies := 300.0


## Temps de jeu d'un fichier de sauvegarde, null s'il ne se lit pas.
static func _temps_de(c: String):
	var d = JSON.parse_string(FileAccess.get_file_as_string(c))
	if d is Dictionary and d.has("temps_jeu"):
		return float(d.temps_jeu)
	return null


## Les fichiers d'un emplacement : le principal, le .tmp d'une écriture inachevée, puis les copies de secours.
static func fichiers_emplacement(chemin: String) -> Array:
	return [chemin, chemin + ".tmp"] + range(1, NB_COPIES + 1).map(func(i): return "%s.%d" % [chemin, i])


## Contenu d'une sauvegarde : le fichier lisible le PLUS RÉCENT (champ « date », puis temps de jeu) parmi le
## principal, un .tmp resté là (remplacement du principal raté) et les copies de secours. D'habitude c'est le
## principal (les copies sont plus anciennes : on ne revient jamais en arrière, le mode Exigeant reste sans
## retour). Si c'est un autre fichier, le journal le dit. null si rien ne se lit.
static func _lire_sauvegarde(chemin: String, noter := true):
	attendre_ecritures()
	var meilleur = null
	var source := ""
	for c in fichiers_emplacement(chemin):
		if not FileAccess.file_exists(c):
			continue
		var d = JSON.parse_string(FileAccess.get_file_as_string(c))
		if not d is Dictionary:
			continue
		if meilleur == null or _plus_recente(d, meilleur):
			meilleur = d
			source = c
	if noter and meilleur != null and source != chemin:
		var pourquoi := "principal illisible ou absent" if not _lisible(chemin) else "plus récente que le principal"
		Journal.erreur("Sauvegarde : reprise depuis %s (%s)." % [source.get_file(), pourquoi])
	return meilleur


static func _lisible(c: String) -> bool:
	return FileAccess.file_exists(c) and JSON.parse_string(FileAccess.get_file_as_string(c)) is Dictionary


## a est-elle strictement plus récente que b ? Le numéro d'écriture d'abord (S-3 : il ne recule jamais, l'heure
## locale si). Un fichier sans numéro date d'avant ce numéro : il est plus ancien qu'un fichier qui en a un.
## Entre deux fichiers sans numéro : la date d'écriture, puis le temps de jeu à date égale. La date ne sert
## plus qu'à l'affichage pour les nouveaux fichiers.
static func _plus_recente(a: Dictionary, b: Dictionary) -> bool:
	var na = a.get("numero_ecriture")
	var nb = b.get("numero_ecriture")
	na = na if na is int or na is float else null  # S-5 : un numéro abîmé compte comme absent.
	nb = nb if nb is int or nb is float else null
	if na != null and nb != null and int(na) != int(nb):
		return int(na) > int(nb)
	if (na == null) != (nb == null):
		return na != null
	var da := str(a.get("date", ""))
	var db := str(b.get("date", ""))
	if da != db:
		return da > db
	return float(a.get("temps_jeu", 0.0)) > float(b.get("temps_jeu", 0.0))


## Convertit une ancienne sauvegarde vers le format actuel.
static func _migrer(d: Dictionary) -> Dictionary:
	var v := int(_nombre(d.get("version_format", 1), 1))
	if v < 2:
		# Format 1 : seulement zone, position, date.
		d.version_format = 2
	if int(d.version_format) < 3:
		# Format 2 → 3 : ajout des joueurs et de l'état par héros.
		d.joueurs = {"local": {"nom": "Joueur"}}
		d.heros = {}
		d.version_format = 3
	if int(d.version_format) < 4:
		# Format 3 → 4 : alignement en jauge (-100 à +100) au lieu de trois compteurs.
		for id in d.get("heros", {}):
			var h: Dictionary = d.heros[id]
			if h.get("alignement") is Dictionary:
				var a: Dictionary = h.alignement
				h.alignement = clampi(int(a.get("bon", 0)) - int(a.get("chaos", 0)), -100, 100)
		d.version_format = 4
	if int(d.version_format) < 5:
		# Format 4 → 5 : réserve de créatures capturées et bestiaire.
		d.reserve = []
		d.bestiaire = {}
		d.version_format = 5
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


## Récompense permanente d'un héros (gardien, quête) : des points qui s'AJOUTENT à ses stats
## (etat_heros(id).bonus_stats), au lieu de remplacer la stat comme la console.
static func renforcer(id_heros: String, bonus: Dictionary) -> void:
	var e := etat_heros(id_heros)
	var bs: Dictionary = e.get("bonus_stats", {})
	for st in bonus:
		bs[st] = float(bs.get(st, 0.0)) + float(bonus[st])
	e.bonus_stats = bs


## Anciennes sauvegardes : les récompenses étaient écrites comme une stat fixe (base + bonus), ce qui
## écrasait la croissance du héros. On les convertit en points ajoutés.
static func _migrer_recompenses() -> void:
	for id in Donnees.table("voies", "heros"):
		if not modifs_combattants.has(id):
			continue
		var base := Donnees.entree("combattants", "combattants", str(id))
		var m: Dictionary = modifs_combattants[id]
		for st in m.keys():
			var diff := float(m[st]) - float(base.get(st, 0.0))
			if diff > 0.0 and diff <= 40.0:
				renforcer(str(id), {st: diff})
				m.erase(st)
		if m.is_empty():
			modifs_combattants.erase(id)


static func modifier_stat(id_combattant: String, stat: String, valeur) -> void:
	if not modifs_combattants.has(id_combattant):
		modifs_combattants[id_combattant] = {}
	modifs_combattants[id_combattant][stat] = valeur


# --- Héros et joueurs ---

## Les héros présents dans l'équipe : la liste choisie, sinon un héros par joueur.
static func equipe_active() -> Array:
	if not equipe.is_empty():
		return equipe
	var depart: Array = Donnees.valeur("groupes", "equipe_depart", [])
	return depart.slice(0, clampi(nb_joueurs, 1, maxi(1, depart.size())))


## Repos complet (sanctuaire, feu de camp, repli au refuge) : tout le monde retrouve ses PV.
static func reposer() -> void:
	pv_manquants.clear()
	# Fosse sans fond : se reposer met fin à la série de manches.
	drapeaux.erase("fosse_sf_manche")
	# Les créatures portées et celles de la réserve gardent leurs blessures dans leur fiche (Relais).
	for liste in [portees, reserve]:
		for cr in liste:
			if cr is Dictionary:
				cr.erase("pv_manquants")
	for id in heros:
		var cr = heros[id].get("creature", {})
		if cr is Dictionary:
			cr.erase("pv_manquants")


## PV actuels d'un combattant du groupe hors combat, d'après ses PV max.
static func pv_actuels(id: String, pv_max: int) -> int:
	return clampi(pv_max - int(pv_manquants.get(id, 0)), 0, pv_max)


static func etat_heros(id: String) -> Dictionary:
	if not heros.has(id):
		heros[id] = {"joueur": "local", "choix": {}, "alignement": 0, "creature": {}}
	return heros[id]


## Longueur maximale d'un nom donné par le joueur (héros ou créature).
const NOM_MAX := 16


## Nom d'un combattant : celui que le joueur a donné à son héros (menu Équipe › Renommer),
## sinon celui des données. Marche pour n'importe quel identifiant de combattants.json.
static func nom_heros(id: String) -> String:
	var donne := str(heros.get(id, {}).get("nom", ""))
	if donne != "":
		return donne
	return nom_origine(id)


## Nom d'origine (données) d'un combattant, même s'il a été renommé.
static func nom_origine(id: String) -> String:
	return str(Donnees.entree("combattants", "combattants", id).get("nom", id))


## Raison de refuser un nom pour ce héros (« » s'il convient) : deux Appelés ne portent
## jamais le même nom, sinon les dialogues ne sauraient plus qui parle.
static func nom_refuse(id: String, nom: String) -> String:
	nom = nettoyer_nom(nom)
	if nom == "":
		return ""
	for autre in Donnees.table("voies", "heros"):
		autre = str(autre)
		if autre != id and (nom.to_lower() == nom_heros(autre).to_lower() or nom.to_lower() == nom_origine(autre).to_lower()):
			return "Ce nom est déjà celui d'un autre Appelé."
	# Ni celui d'un personnage qui parle (PNJ, ennemi nommé) : on ne saurait plus qui parle.
	var connus: Array = Donnees.valeur("sons", "voix", {}).keys()
	for c in Donnees.table("combattants", "combattants"):
		if str(c) != id:
			connus.append(str(Donnees.entree("combattants", "combattants", str(c)).get("nom", "")))
	for n in connus:
		if str(n).to_lower() == nom.to_lower():
			return "Ce nom est déjà celui d'un personnage du Reliquaire."
	return ""


## Donne un nom à un héros ; un nom vide (ou égal à l'origine) rend le nom d'origine.
## Renvoie false si le nom est refusé (voir nom_refuse).
static func renommer_heros(id: String, nom: String) -> bool:
	if nom_refuse(id, nom) != "":
		return false
	nom = nettoyer_nom(nom)
	var e := etat_heros(id)
	if nom == "" or nom == nom_origine(id):
		e.erase("nom")
	else:
		e["nom"] = nom
	_regex_noms = null
	return true


## Nom saisi par le joueur, rendu sûr : espaces en trop, caractères de contrôle et crochets
## (BBCode) retirés, NOM_MAX caractères au plus.
static func nettoyer_nom(nom: String) -> String:
	var t := ""
	for i in nom.length():
		var ch := nom.substr(i, 1)
		if ch.unicode_at(0) < 32 or ch in ["[", "]", "{", "}", "<", ">", "|"]:
			continue
		t += ch
	t = " ".join(t.split(" ", false)).strip_edges()
	return t.substr(0, NOM_MAX).strip_edges()


static var _regex_noms: RegEx = null
static var _noms_remplaces := {}


## Remplace, dans un texte (dialogue, journal…), le nom d'origine de chaque héros renommé
## par le nom que le joueur lui a donné. Mots entiers seulement (« Lys » mais pas « Lyset »).
static func remplacer_noms(texte: String) -> String:
	var table := {}
	for id in heros:
		var donne := str(heros[id].get("nom", "")) if heros[id] is Dictionary else ""
		if donne != "":
			table[nom_origine(str(id))] = donne
	if table.is_empty():
		return texte
	if _regex_noms == null or _noms_remplaces != table:
		var motifs: Array = table.keys().map(func(n): return _echapper_regex(str(n)))
		_regex_noms = RegEx.create_from_string("(?<![\\p{L}\\p{N}])(%s)(?![\\p{L}\\p{N}])" % "|".join(motifs))
		_noms_remplaces = table
	var r := ""
	var debut := 0
	for m in _regex_noms.search_all(texte):
		r += texte.substr(debut, m.get_start() - debut) + str(table.get(m.get_string(1), m.get_string(1)))
		debut = m.get_end()
	return r + texte.substr(debut)


static func _echapper_regex(t: String) -> String:
	var r := ""
	for i in t.length():
		var ch := t.substr(i, 1)
		if ch in ["\\", ".", "+", "*", "?", "(", ")", "[", "]", "{", "}", "^", "$", "|", "-"]:
			r += "\\"
		r += ch
	return r


## Apparence choisie pour un héros (menu Équipe › Apparence) : {partie: id de couleur, casque: false}.
## Vide = l'apparence d'origine. Voir apparences.json › personnalisation et Personnages.teindre().
static func apparence_heros(id: String) -> Dictionary:
	var a = heros.get(id, {}).get("apparence", {}) if heros.get(id) is Dictionary else {}
	return a if a is Dictionary else {}


## Change une partie de l'apparence ; valeur « » (ou null) rend celle d'origine.
static func changer_apparence(id: String, partie: String, valeur) -> void:
	var e := etat_heros(id)
	var a: Dictionary = e.get("apparence", {})
	if valeur == null or str(valeur) == "" or (partie == "casque" and valeur == true):
		a.erase(partie)
	else:
		a[partie] = valeur
	if a.is_empty():
		e.erase("apparence")
	else:
		e["apparence"] = a


## Qui contrôle ce héros : « local » ou l'identifiant d'un joueur en ligne.
static func controleur(id_heros: String) -> String:
	return str(heros.get(id_heros, {}).get("joueur", "local"))


static func nom_joueur(id_joueur: String) -> String:
	return str(joueurs.get(id_joueur, {}).get("nom", id_joueur))


## Seuils de la jauge d'alignement (Règles du Pacte) : Chaos ≤ -40, Bon ≥ +40.
const SEUIL_ALIGNEMENT := 40


## Enregistre un choix fait par un héros, et de combien il déplace son alignement.
## ex. choix_heros("kael", "epargner_deserteur", true, 10)  (+ vers Bon, - vers Chaos)
static func choix_heros(id_heros: String, nom: String, valeur, delta := 0) -> void:
	var e := etat_heros(id_heros)
	e.choix[nom] = valeur
	e.alignement = clampi(int(e.alignement) + delta, -100, 100)


static func jauge_alignement(id_heros: String) -> int:
	return int(etat_heros(id_heros).alignement)


## Les sept gardiens de la tour, dans l'ordre des étages : le drapeau qui garde leur sort.
const SORTS_GARDIENS := ["sort_mere_racine", "sort_ondoire", "sort_mur", "sort_molosse", "sort_haute_aile", "sort_coeur_orage", "sort_ainee"]


## Combien de gardiens ont reçu ce sort (« libere », « honore » ou « absorbe »).
static func compter_sorts(sort: String) -> int:
	var n := 0
	for d in SORTS_GARDIENS:
		if str(drapeaux.get(d, "")) == sort:
			n += 1
	return n


## Qui peut ouvrir une porte scellée des bâtisseurs : "fragment" (un gardien honoré a laissé
## un fragment de sceau), le nom d'une créature éveillée à l'élément de l'étage, ou "".
static func ouvre_sceau(element: String) -> String:
	if compter_sorts("honore") > 0 or int(inventaire.get("fragment_de_sceau", 0)) > 0:
		return "fragment"
	for id in equipe_active():
		var c := creature(str(id))
		if not c.is_empty() and str(c.get("eveil", "")) == element:
			return load("res://scripts/creatures/creature.gd").nom(c)
	return ""


## Alliés invités d'un groupe (groupes.json › allies) dont la condition est remplie :
## {id, niveau, drapeau (vrai ou égal à « valeur »), ou sort + au_moins (gardiens ayant ce sort)}.
static func allies_du_combat(groupe: Dictionary) -> Array:
	var liste: Array = []
	for a in groupe.get("allies", []):
		var ok := true
		if a.has("drapeau"):
			var v = drapeaux.get(str(a.drapeau), false)
			ok = str(v) == str(a.valeur) if a.has("valeur") else bool(v)
		if a.has("sort"):
			ok = ok and compter_sorts(str(a.sort)) >= int(a.get("au_moins", 1))
		if ok:
			liste.append({"id": str(a.id), "niveau": int(a.get("niveau", 0))})
	return liste


## Alignement d'un héros : « bon », « neutre » ou « chaos ».
static func alignement(id_heros: String) -> String:
	var j := jauge_alignement(id_heros)
	return "bon" if j >= SEUIL_ALIGNEMENT else ("chaos" if j <= -SEUIL_ALIGNEMENT else "neutre")


static func creature(id_heros: String) -> Dictionary:
	return etat_heros(id_heros).get("creature", {})


static func a_une_creature(id_heros: String) -> bool:
	return not creature(id_heros).is_empty()


static func voir_animal(id: String) -> void:
	if not bestiaire.has(id):
		bestiaire[id] = {"vu": true, "captures": 0}
	# Le Codex note où on l'a vu (les lieux du monde, pas l'arène).
	var arbre := Engine.get_main_loop() as SceneTree
	var sc: Node = arbre.current_scene if arbre else null
	var lieu := ""
	if sc and sc.has_method("nom_lieu"):
		lieu = str(sc.nom_lieu())
	elif combat_retour_zone != "":
		lieu = str(load("res://scripts/monde/etages.gd").nom_lieu(combat_retour_zone, combat_retour_position))
	if lieu != "":
		var l: Array = bestiaire[id].get("lieux", [])
		if not lieu in l:
			l.append(lieu)
			bestiaire[id]["lieux"] = l


## Contrainte du Pacte active dans cette partie ?
static func contrainte(id: String) -> bool:
	return id in contraintes


## Pacte de sang : une seule bête apprivoisée par étage. Renvoie le texte du refus, ou "".
static func capture_refusee() -> String:
	if contrainte("pacte_de_sang") and bool(drapeaux.get("capture_etage_%d" % _etage_actuel(), false)):
		return "Pacte de sang : une bête a déjà été apprivoisée à cet étage."
	return ""


static func _etage_actuel() -> int:
	var z := combat_retour_zone if combat_retour_zone != "" else zone
	var id := Etages.etage_de_scene(z)
	if id == "":
		id = str(Etages.troncon_de_scene(z).get("etage", ""))
	return maxi(1, int(id.get_slice("_", 1))) if id != "" else 1


## Une capture va avec les créatures portées s'il reste une place, sinon dans la réserve.
## Rend « portees » ou « reserve ».
static func capturer(creature_capturee: Dictionary) -> String:
	creature_capturee["apprivoisee"] = true
	drapeaux["capture_etage_%d" % _etage_actuel()] = true
	var ou := "portees" if portees.size() < MAX_PORTEES else "reserve"
	if ou == "portees":
		portees.append(creature_capturee)
	else:
		reserve.append(creature_capturee)
	voir_animal(creature_capturee.animal)
	bestiaire[creature_capturee.animal].captures = int(bestiaire[creature_capturee.animal].get("captures", 0)) + 1
	Plateforme.debloquer_succes("premiere_capture")
	if portees.filter(func(x): return x is Dictionary and bool(x.get("apprivoisee", false))).size() + reserve.filter(func(x): return x is Dictionary and bool(x.get("apprivoisee", false))).size() >= 8:
		Plateforme.debloquer_succes("menagerie")
	return ou


# --- Scènes ---

static func changer_zone(arbre: SceneTree, zone_cible: String, point: String) -> void:
	if zone_cible == "" or not ResourceLoader.exists(zone_cible):
		return  # passage pas encore ouvert
	a_une_position = false
	aller(arbre, zone_cible, point)


## Va dans une scène. Une zone qui est un tronçon d'étage ouvre l'étage entier (carte d'un
## seul tenant), au point d'arrivée demandé (« point ») ou à la position gardée.
## Un monstre battu reviendra-t-il ? Oui pour la patrouille ordinaire et la faune ; jamais pour un boss,
## une élite (groupe eveille_…), une bête de chasse, une bête rare ou un groupe marqué « unique » (histoire).
static func revient(id_ennemi: String, groupe: String) -> bool:
	var g := Donnees.entree("groupes", "groupes", groupe)
	if g.get("boss", false) or g.get("unique", false) or g.get("trophee", false):
		return false
	if groupe.begins_with("eveille_") or id_ennemi.begins_with("rare_") or id_ennemi.begins_with("chasse_"):
		return false
	return true


## Les monstres battus depuis assez longtemps (temps de jeu) reviennent sur la carte.
static func reapparitions() -> void:
	var delai := float(Donnees.valeur("chasses", "reapparition_s", 600))
	for id in retours.keys():
		if temps_jeu - float(retours[id]) >= delai:
			retours.erase(id)
			ennemis_vaincus.erase(id)
			sauvages_partis.erase(id)


static func aller(arbre: SceneTree, cible: String, point := "") -> void:
	reapparitions()
	var t := Etages.troncon_de_scene(cible)
	if not t.is_empty() and ResourceLoader.exists(t.scene_etage):
		if point != "":
			arrivee = "%s/%s" % [t.troncon.id, point]
		elif zone == cible and a_une_position:
			_vers_etage()
		else:
			arrivee = "%s/depart" % t.troncon.id
		cible = t.scene_etage
	elif point != "":
		arrivee = point
	if _monde_garde != null:
		var c := cible
		_fondu(arbre, func():
			if not _reprendre_monde(arbre, c):
				arbre.change_scene_to_file(c))
		return
	var c2 := cible
	_fondu(arbre, func(): arbre.change_scene_to_file(c2))


## Fondu au noir entre deux lieux (refonte, lot 6) : l'écran s'assombrit, la scène change,
## puis l'image revient. Plus court avec « animations réduites » ; sans fondu au tout premier lancement.
static func _fondu(arbre: SceneTree, changer: Callable) -> void:
	var Options = load("res://scripts/systeme/options.gd")
	var court := bool(Options.valeur("animations_reduites", false))
	if arbre.current_scene == null or sans_sauvegarde and OS.get_cmdline_user_args().size() > 0:
		# Démarrage, ou outils de capture : pas de fondu (les images comptent les trames).
		changer.call_deferred()
		return
	var couche := CanvasLayer.new()
	couche.layer = 120
	couche.process_mode = Node.PROCESS_MODE_ALWAYS
	var noir := ColorRect.new()
	noir.color = Color(0.03, 0.04, 0.06, 0.0)
	noir.set_anchors_preset(Control.PRESET_FULL_RECT)
	noir.mouse_filter = Control.MOUSE_FILTER_STOP
	couche.add_child(noir)
	arbre.root.add_child.call_deferred(couche)
	var aller_noir := func():
		var t := couche.create_tween()
		t.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t.tween_property(noir, "color:a", 1.0, 0.08 if court else 0.2)
		await t.finished
		var ancienne := arbre.current_scene
		changer.call()
		# On attend que la nouvelle scène soit en place, puis qu'elle ait vécu quelques trames
		# (héros animé, HUD posé, herbe et habitants chargés) avant de rendre l'image.
		var n := 0
		while n < 300 and (arbre.current_scene == null or arbre.current_scene == ancienne):
			await arbre.process_frame
			n += 1
		var debut := Time.get_ticks_msec()
		n = 0
		while n < 10 or Time.get_ticks_msec() - debut < 300:
			await arbre.process_frame
			n += 1
		var t2 := couche.create_tween()
		t2.set_pause_mode(Tween.TWEEN_PAUSE_PROCESS)
		t2.tween_property(noir, "color:a", 0.0, 0.12 if court else 0.35)
		t2.tween_callback(couche.queue_free)
	couche.ready.connect(aller_noir)


## Une position gardée dans une zone devenue tronçon d'étage (anciennes sauvegardes)
## devient une position dans le monde de l'étage.
static func _vers_etage() -> void:
	var t := Etages.troncon_de_scene(zone)
	if t.is_empty() or not ResourceLoader.exists(t.scene_etage):
		return
	zone = t.scene_etage
	if a_une_position:
		position += t.troncon.origine
	else:
		arrivee = "%s/depart" % t.troncon.id


static func lancer_combat(arbre: SceneTree, zone_actuelle: String, pos: Vector3, id_ennemi: String, groupe := "") -> void:
	combat_groupe = groupe
	combat_retour_zone = zone_actuelle
	combat_retour_position = pos
	combat_ennemi = id_ennemi
	Journal.info("Combat : groupe « %s » (ennemi %s)." % [groupe, id_ennemi])
	# Dans l'ordre, en fin d'image : on met l'étage de côté, puis on ouvre l'arène.
	(func(): _garder_monde(arbre)).call_deferred()
	arbre.change_scene_to_file.call_deferred(ARENE)


## Le monde mis de côté pendant un combat (un étage) : on le retrouve tel quel au retour,
## sans tout reconstruire.
static var _monde_garde: Node = null
## Le prochain combat commence par une attaque surprise du groupe (infiltration réussie).
static var combat_surprise := false
## Outil d'équilibrage : l'arène s'arrête net à la fin du combat (ni expérience, ni retour au monde).
static var simulation := false


static func _garder_monde(arbre: SceneTree) -> void:
	_oublier_monde()
	var sc := arbre.current_scene
	if sc == null or not sc.has_method("reprendre_apres_combat"):
		return
	arbre.root.remove_child(sc)
	arbre.current_scene = null
	_monde_garde = sc


static func _oublier_monde() -> void:
	if _monde_garde and is_instance_valid(_monde_garde):
		_monde_garde.queue_free()
	_monde_garde = null


## Remet en place le monde gardé (s'il s'agit bien de « cible ») au lieu de le recharger.
static func _reprendre_monde(arbre: SceneTree, cible: String) -> bool:
	if _monde_garde == null or not is_instance_valid(_monde_garde) or _monde_garde.scene_file_path != cible:
		_oublier_monde()
		return false
	var monde := _monde_garde
	_monde_garde = null
	var ancien := arbre.current_scene
	if ancien:
		arbre.root.remove_child(ancien)
		ancien.queue_free()
	arbre.root.add_child(monde)
	arbre.current_scene = monde
	monde.reprendre_apres_combat()
	return true


## Exigeant : un héros meurt pour de bon. Il quitte l'équipe ; sa créature part avec les portées.
static func mourir(id_heros: String) -> void:
	equipe.erase(id_heros)
	drapeaux["mort_" + id_heros] = true
	var c := creature(id_heros)
	if not c.is_empty():
		c.erase("pv_manquants")
		if portees.size() < MAX_PORTEES:
			portees.append(c)
		else:
			reserve.append(c)
		etat_heros(id_heros).creature = {}
	pv_manquants.erase(id_heros)
	Journal.info("Exigeant : %s est mort." % id_heros)


## Exigeant : le Pacte est rompu. La partie est sauvegardée comme finie, puis retour au menu.
static func rompre_pacte(arbre: SceneTree) -> void:
	_oublier_monde()  # S-4 : la partie est finie ; son monde gardé (combat perdu) ne doit servir à aucune autre.
	drapeaux["pacte_rompu"] = true
	sauver(REFUGE, Vector3.ZERO)
	Journal.info("Exigeant : le Pacte est rompu.")
	arbre.paused = false
	arbre.change_scene_to_file("res://scenes/menu/menu_principal.tscn")


static func terminer_combat(arbre: SceneTree, victoire: bool) -> void:
	Journal.info("Fin de combat : %s." % ("victoire" if victoire else "défaite"))
	if victoire:
		Plateforme.debloquer_succes("premiere_victoire")
	if victoire and combat_retour_zone != "":
		var sauvage: bool = Donnees.entree("groupes", "groupes", combat_groupe).get("sauvage", false)
		if sauvage:
			sauvages_partis.append(combat_ennemi)
		elif combat_ennemi != "" and not combat_ennemi in ennemis_vaincus:
			ennemis_vaincus.append(combat_ennemi)
		if combat_ennemi != "" and revient(combat_ennemi, combat_groupe):
			retours[combat_ennemi] = temps_jeu
		zone = combat_retour_zone
		position = combat_retour_position
		a_une_position = true
		aller(arbre, zone)
	else:
		# Défaite (ou arène lancée seule) : retour au dernier refuge, dans un monde neuf, soigné.
		reposer()
		_oublier_monde()
		zone = REFUGE
		a_une_position = false
		aller(arbre, REFUGE, "depart")


## Sauvegardes d'avant les traits (lot 5) : chaque créature sans traits en reçoit une fois, de façon
## déterministe (graine tirée de l'animal, du niveau et de sa place), pour que recharger ne change rien.
## Une compétence apprise sans place libre : au répertoire seulement (avec ses points d'élément).
static func _au_repertoire(Cr, c: Dictionary, id: String) -> void:
	var actives: Array = c.competences
	c.competences = []
	Cr.apprendre(c, id)
	c.competences = actives


static func _traits_anciennes_creatures() -> void:
	var Cr = load("res://scripts/creatures/creature.gd")
	var liste: Array = []
	for id in heros:
		var c = heros[id].get("creature", {})
		if c is Dictionary and not c.is_empty():
			liste.append(["heros_" + str(id), c])
	for nom in ["portees", "reserve"]:
		var l: Array = portees if nom == "portees" else reserve
		for i in l.size():
			if l[i] is Dictionary and not l[i].is_empty():
				liste.append(["%s_%d" % [nom, i], l[i]])
	# Compétences (P-79) : les créatures d'avant les listes par espèce apprennent ce que leur liste
	# leur aurait appris jusqu'à leur niveau (rien ne se perd, l'actif ne change que s'il reste de la place).
	for e in liste:
		var c0: Dictionary = e[1]
		if c0.has("animal") and not c0.has("repertoire"):
			Cr.repertoire(c0)
			var maxi := int(Cr.reglages().get("max_competences", 6))
			for x in Cr.liste_apprentissage(str(c0.animal)):
				if int(x[0]) <= int(c0.get("niveau", 1)) and not x[1] in c0.repertoire:
					if c0.competences.size() < maxi:
						Cr.apprendre(c0, x[1])
					else:
						_au_repertoire(Cr, c0, x[1])
	for e in liste:
		var c: Dictionary = e[1]
		if c.has("traits") or not c.has("animal"):
			continue
		var de := RandomNumberGenerator.new()
		de.seed = hash("%s|%s|%d" % [e[0], c.animal, int(c.get("niveau", 1))])
		Cr.tirer_traits(c, de)


## Temps par lieu, du plus long au plus court : « Bois de Cendre 9 min · Combats 12 min · … ».
static func texte_temps_sections() -> String:
	var cles: Array = temps_sections.keys()
	cles.sort_custom(func(a, b): return float(temps_sections[a]) > float(temps_sections[b]))
	var parts: PackedStringArray = []
	for k in cles:
		var s := int(temps_sections[k])
		if s >= 30:
			parts.append("%s %d min" % [k, int(round(s / 60.0))])
	return " · ".join(parts)
