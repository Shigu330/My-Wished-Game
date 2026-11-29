extends RefCounted
## Données du jeu chargées depuis des fichiers JSON, avec prise en charge des mods.
##
## 1. Le jeu lit res://donnees/*.json (les données de base).
## 2. Puis chaque mod trouvé dans les dossiers de mods, dans l'ordre de « priorite »
##    (puis par nom). Un mod peut ajouter des entrées ou en modifier : les champs
##    qu'il donne remplacent ceux du jeu, les autres sont gardés.
##    Il peut aussi retirer des entrées avec "_supprimer": ["id", ...].
##
## Dossiers de mods :
##   - « mods » à côté de l'exécutable du jeu ;
##   - user://mods (sous Windows : %APPDATA%/Godot/app_userdata/<projet>/mods).
## Structure d'un mod : mods/<nom>/mod.json et mods/<nom>/donnees/*.json.
## Voir docs/MODDING.md.

const DOSSIER_BASE := "res://donnees"

## fichier (sans .json) -> contenu fusionné.
static var _tables := {}
static var mods_charges: Array = []  # [{id, nom, version, auteur, dossier}]
## Deux mods qui changent la même valeur : [{fichier, chemin, mods: [a, b]}]. Le dernier gagne.
static var conflits: Array = []
## chemin d'une valeur (« competences/competences/taille_ardente/puissance ») -> id du mod qui l'a posée.
static var _origine := {}
static var _pret := false


static func assurer() -> void:
	if not _pret:
		recharger()


static func recharger() -> void:
	_tables = {}
	mods_charges = []
	conflits = []
	_origine = {}
	_lire_dossier(DOSSIER_BASE)
	for mod in _trouver_mods():
		_lire_dossier(mod.dossier.path_join("donnees"), mod)
		mods_charges.append(mod)
		print("Mod chargé : %s %s" % [mod.nom, mod.version])
	for c in conflits:
		push_warning("Mods en conflit sur %s : %s (le dernier gagne)." % [c.chemin, " puis ".join(c.mods)])
	_pret = true
	_charger_traductions()


## Une section d'un fichier, ex. table("competences", "competences").
static func table(fichier: String, section: String) -> Dictionary:
	assurer()
	var t: Dictionary = _tables.get(fichier, {})
	var v = t.get(section, {})
	return v if v is Dictionary else {}


## Une valeur simple d'un fichier (tableau, nombre…), ex. valeur("groupes", "equipe_depart").
static func valeur(fichier: String, cle: String, defaut = null):
	assurer()
	return _tables.get(fichier, {}).get(cle, defaut)


## Ajoute (ou remplace) une entrée en mémoire, ex. un groupe de faune créé par le monde.
static func ajouter(fichier: String, section: String, id: String, valeur: Dictionary) -> void:
	assurer()
	if not _tables.has(fichier):
		_tables[fichier] = {}
	if not (_tables[fichier].get(section) is Dictionary):
		_tables[fichier][section] = {}
	_tables[fichier][section][id] = valeur


static func entree(fichier: String, section: String, id: String) -> Dictionary:
	return table(fichier, section).get(id, {})


static func couleur(texte, defaut := Color.WHITE) -> Color:
	if texte is String and Color.html_is_valid(texte):
		return Color.html(texte)
	return defaut


# --- Lecture ---

static func _lire_dossier(dossier: String, mod := {}) -> void:
	var d := DirAccess.open(dossier)
	if d == null:
		return
	var fichiers := Array(d.get_files())
	fichiers.sort()
	for f in fichiers:
		# Dans un jeu exporté, Godot peut lister « x.json.remap » ; on garde le vrai nom.
		var nom: String = f.trim_suffix(".remap")
		if not nom.ends_with(".json"):
			continue
		var contenu = _lire_json(dossier.path_join(nom))
		if contenu is Dictionary:
			var cle := nom.get_basename()
			if not mod.is_empty():
				_noter_origines(cle, contenu, str(mod.get("nom", mod.get("id", "?"))), str(mod.get("dossier", "")))
			_tables[cle] = _fusionner(_tables.get(cle, {}), contenu)


static func _lire_json(chemin: String):
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null:
		push_warning("Données : impossible de lire " + chemin)
		return null
	var json := JSON.new()
	if json.parse(f.get_as_text()) != OK:
		push_error("Données : erreur dans %s, ligne %d : %s" % [chemin, json.get_error_line(), json.get_error_message()])
		return null
	return json.data


## Note quel mod pose chaque valeur, et relève les conflits entre deux mods différents.
## Les chemins « mod://… » des modèles sont résolus vers le dossier du mod.
static func _noter_origines(chemin: String, contenu: Dictionary, nom_mod: String, dossier_mod: String) -> void:
	for k in contenu.keys():
		if str(k).begins_with("_"):
			continue
		var v = contenu[k]
		var c := "%s/%s" % [chemin, k]
		if v is Dictionary:
			_noter_origines(c, v, nom_mod, dossier_mod)
			continue
		if v is String and str(v).begins_with("mod://"):
			contenu[k] = dossier_mod.path_join(str(v).trim_prefix("mod://"))
		elif v is Array:
			for i in (v as Array).size():
				if v[i] is String and str(v[i]).begins_with("mod://"):
					v[i] = dossier_mod.path_join(str(v[i]).trim_prefix("mod://"))
		var avant := str(_origine.get(c, ""))
		if avant != "" and avant != nom_mod:
			conflits.append({"fichier": chemin.get_slice("/", 0), "chemin": c, "mods": [avant, nom_mod]})
		_origine[c] = nom_mod


# --- Traductions ---

## Langues disponibles : res://traductions/<langue>.json et <mod>/traductions/<langue>.json.
## Chaque fichier : {"Texte français exact": "traduction", …}. Les textes des écrans
## (Label, Button…) sont traduits tout seuls ; le français reste la langue source.
static var langues_traduites: Array = []
static var _traductions := {}


static func _charger_traductions() -> void:
	var dossiers := ["res://traductions"]
	for mod in mods_charges:
		dossiers.append(str(mod.dossier).path_join("traductions"))
	var par_langue := {}
	for dossier in dossiers:
		var d := DirAccess.open(dossier)
		if d == null:
			continue
		for f in d.get_files():
			var nom: String = f.trim_suffix(".remap")
			if not nom.ends_with(".json"):
				continue
			var contenu = _lire_json(dossier.path_join(nom))
			if not contenu is Dictionary:
				continue
			var langue := nom.get_basename()
			if not par_langue.has(langue):
				par_langue[langue] = {}
			for k in contenu:
				if not str(k).begins_with("_") and str(contenu[k]) != "":
					par_langue[langue][k] = contenu[k]
	langues_traduites = []
	for t_ancienne in _traductions.values():
		TranslationServer.remove_translation(t_ancienne)
	_traductions = {}
	for langue in par_langue:
		if (par_langue[langue] as Dictionary).is_empty():
			continue
		var t := Translation.new()
		t.locale = langue
		for k in par_langue[langue]:
			t.add_message(str(k), str(par_langue[langue][k]))
		_traductions[langue] = t
		langues_traduites.append(langue)
	activer_langue(TranslationServer.get_locale())


## Seule la traduction de la langue choisie est branchée. Sinon Godot, qui n'a pas de
## traduction « fr » (le français est la langue source), prendrait l'anglais en secours.
static func activer_langue(langue: String) -> void:
	for l in _traductions:
		TranslationServer.remove_translation(_traductions[l])
	var code := langue.get_slice("_", 0)
	if _traductions.has(code) and code != "fr":
		TranslationServer.add_translation(_traductions[code])


## Fusion profonde : les dictionnaires se combinent, le reste est remplacé.
## "_supprimer": [ids] retire des entrées du dictionnaire où il se trouve.
static func _fusionner(base: Dictionary, ajout: Dictionary) -> Dictionary:
	var r := base.duplicate(true)
	for cle in ajout:
		if cle == "_supprimer":
			for id in ajout[cle]:
				r.erase(id)
			continue
		var v = ajout[cle]
		if v is Dictionary and r.get(cle) is Dictionary:
			r[cle] = _fusionner(r[cle], v)
		else:
			r[cle] = v
	return r


## Tous les mods installés, actifs ou non (pour le menu Mods).
static func tous_les_mods() -> Array:
	return _trouver_mods(true)


## Active ou désactive un mod (écrit « actif » dans son mod.json). Effet après rechargement.
static func activer_mod(dossier: String, actif: bool) -> void:
	var chemin := dossier.path_join("mod.json")
	var info = _lire_json(chemin) if FileAccess.file_exists(chemin) else {}
	if not info is Dictionary:
		info = {}
	info["actif"] = actif
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(info, "\t"))


static func _trouver_mods(inclure_inactifs := false) -> Array:
	var mods: Array = []
	var racines := [OS.get_executable_path().get_base_dir().path_join("mods"), "user://mods"]
	for racine in racines:
		var d := DirAccess.open(racine)
		if d == null:
			continue
		for sous in d.get_directories():
			var dossier: String = racine.path_join(sous)
			var info = _lire_json(dossier.path_join("mod.json")) if FileAccess.file_exists(dossier.path_join("mod.json")) else {}
			if not info is Dictionary:
				continue
			if info.get("actif", true) == false and not inclure_inactifs:
				continue
			mods.append({
				"id": sous, "dossier": dossier,
				"nom": info.get("nom", sous), "version": str(info.get("version", "")),
				"auteur": info.get("auteur", ""), "priorite": float(info.get("priorite", 0)),
				"description": info.get("description", ""), "actif": info.get("actif", true) != false,
			})
	mods.sort_custom(func(a, b): return a.priorite < b.priorite or (a.priorite == b.priorite and a.id < b.id))
	return mods
