## Inventaire des fichiers d'assets que le jeu n'utilise jamais (SUIVI P-101, audit AU-16 du 01/12).
## Part de tout chemin « res://… » écrit dans le code, les scènes et les données, garde entiers les dossiers lus
## par nom (sons, cartes, icônes d'objets, ornements), puis suit les dépendances de chaque ressource
## (une scène vers ses modèles, un modèle vers ses textures). Ce qui reste n'est jamais chargé.
## Lancer : godot --headless --path . -s tests/outil_assets_inutilises.gd [-- <liste.txt> [<filtre.txt>]]
## Sortie : <liste.txt>, une ligne par fichier inutilisé « taille<TAB>chemin », puis le total ; <filtre.txt>, le
## filtre d'exclusion à recopier dans export_presets.cfg (après « docs/*, tests/*, … »), que
## tests/test_export_allege.gd contrôle. Ne touche ni à la
## sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

const EXTENSIONS := ["glb", "gltf", "fbx", "obj", "vrm", "png", "jpg", "jpeg", "webp", "svg", "exr", "hdr",
	"ogg", "wav", "mp3", "ttf", "otf", "woff", "woff2", "tscn", "tres", "res", "gdshader"]
## Dossiers dont le jeu choisit les fichiers par leur nom, à l'exécution : tout y est gardé.
const DOSSIERS_LUS := ["res://assets/audio/musique/", "res://assets/audio/effets/", "res://assets/cartes/",
	"res://assets/ui/objets/", "res://assets/creatures/ornements/"]
const SOURCES := ["res://scripts", "res://scenes", "res://donnees", "res://shaders", "res://traductions", "res://addons"]

func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var inutiles: Array = inutilises()
	var total := 0
	var lignes: PackedStringArray = []
	for f in inutiles:
		var taille := FileAccess.get_file_as_bytes(f).size()
		total += taille
		lignes.append("%d\t%s" % [taille, f])
	var texte := "\n".join(lignes) + "\nTOTAL\t%d fichiers\t%.1f Mo" % [inutiles.size(), total / 1e6]
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		var f := FileAccess.open(args[0], FileAccess.WRITE)
		f.store_string(texte)
	print("Fichiers d'assets jamais utilisés : %d (%.1f Mo)" % [inutiles.size(), total / 1e6])
	if args.size() > 1:
		var g := FileAccess.open(args[1], FileAccess.WRITE)
		g.store_string(filtre(inutiles))
	print("Filtre d'export : %d motifs" % filtre(inutiles).split(", ").size())
	quit()


## Les fichiers d'assets que le jeu charge (directement ou par dépendance) : {chemin: true}.
static func utilises() -> Dictionary:
	var vus := {}
	var re := RegEx.create_from_string("res://[^\"'\\s)\\]]+")
	var textes: PackedStringArray = [FileAccess.get_file_as_string("res://project.godot")]
	for d in SOURCES:
		_lire_textes(d, textes)
	var racines: Array = []
	var lus: Array = DOSSIERS_LUS.duplicate()
	for t in textes:
		for m in re.search_all(t):
			var c := m.get_string().trim_suffix(",").trim_suffix(".")
			if not c.begins_with("res://assets/"):
				continue
			if c.ends_with("/") or c.contains("%"):
				# Chemin construit à l'exécution (« …/competences/%s.webp ») : tout son dossier est gardé.
				lus.append(c.substr(0, c.rfind("/") + 1))
			else:
				racines.append(c)
	for d in ["res://scenes", "res://scripts", "res://shaders"]:
		_lister(d, racines, false)
	for d in lus:
		if DirAccess.dir_exists_absolute(d):
			_lister(d, racines, true)
	print("Dossiers lus par nom : ", ", ".join(PackedStringArray(lus)))
	for r in racines:
		_suivre(r, vus)
	return vus


## Les fichiers d'assets jamais chargés, triés.
static func inutilises() -> Array:
	var vus := utilises()
	var tous: Array = []
	_lister("res://assets", tous, true)
	# Scènes et ressources Godot (.tscn, .tres…) : petites, et parfois lues à l'import ; on les garde.
	var r := tous.filter(func(f): return not vus.has(f) and not f.get_extension() in ["tscn", "tres", "res", "gdshader"])
	r.sort()
	return r


## Filtre d'exclusion pour export_presets.cfg : un dossier entier (« assets/x/* ») quand rien n'y sert,
## sinon fichier par fichier.
static func filtre(inutiles: Array) -> String:
	var ens := {}
	for f in inutiles:
		ens[f] = true
	var parts: PackedStringArray = []
	var faits := {}
	for f in inutiles:
		# Le plus haut dossier dont tous les fichiers d'assets sont inutilisés.
		var dossier := ""
		var d: String = f.get_base_dir()
		while d.begins_with("res://assets/") and d != "res://assets":
			var contenu: Array = []
			_lister(d, contenu, true)
			if contenu.all(func(x): return ens.has(x)):
				dossier = d
				d = d.get_base_dir()
			else:
				break
		var motif: String = (dossier + "/*") if dossier != "" else f
		motif = motif.trim_prefix("res://")
		if not faits.has(motif):
			faits[motif] = true
			parts.append(motif)
	return ", ".join(parts)


static func _suivre(chemin: String, vus: Dictionary) -> void:
	if vus.has(chemin):
		return
	vus[chemin] = true
	if not ResourceLoader.exists(chemin):
		return
	for dep in ResourceLoader.get_dependencies(chemin):
		var p: String = dep.get_slice("::", 2) if dep.contains("::") else dep
		if p.begins_with("uid://"):
			p = ResourceUID.get_id_path(ResourceUID.text_to_id(p)) if ResourceUID.has_id(ResourceUID.text_to_id(p)) else ""
		if p.begins_with("res://"):
			_suivre(p, vus)


static func _lire_textes(dossier: String, sortie: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dossier):
		if f.get_extension() in ["gd", "tscn", "tres", "json", "gdshader", "gdshaderinc", "cfg"]:
			sortie.append(FileAccess.get_file_as_string(dossier.path_join(f)))
	for d in DirAccess.get_directories_at(dossier):
		_lire_textes(dossier.path_join(d), sortie)


static func _lister(dossier: String, sortie: Array, assets: bool) -> void:
	for f in DirAccess.get_files_at(dossier):
		var ext := f.get_extension().to_lower()
		if (assets and ext in EXTENSIONS) or (not assets and ext in ["tscn", "tres", "gd", "gdshader"]):
			sortie.append(dossier.path_join(f))
	for d in DirAccess.get_directories_at(dossier):
		_lister(dossier.path_join(d), sortie, assets)
