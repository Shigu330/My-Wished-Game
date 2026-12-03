## Licences des ressources (SUIVI P-94, audit AU-5 du 01/12) : chaque dossier d'assets/ qui contient des fichiers
## a sa source écrite, soit un SOURCES.txt dans le dossier ou un dossier parent, soit une ligne de LICENCES.md
## qui nomme le dossier ou un parent. Les liens de LICENCES.md mènent à des fichiers qui existent.
## Lancer : godot --headless --path . -s tests/test_licences.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
## Fichiers qui ne sont pas des ressources (fichiers du moteur, textes de licence).
const IGNORES := ["SOURCES.txt", ".gitkeep", "OFL.txt"]

var licences := ""


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	licences = FileAccess.get_file_as_string("res://LICENCES.md")
	verifier("LICENCES.md se lit", licences.length() > 1000)
	var sans: PackedStringArray = []
	var vus := 0
	for d in _dossiers("res://assets"):
		if _a_des_fichiers(d):
			vus += 1
			if not _couvert(d):
				sans.append(d.trim_prefix("res://"))
	verifier("On trouve les dossiers d'assets (plus de 20)", vus > 20, str(vus))
	verifier("Chaque dossier d'assets a sa source (SOURCES.txt ou ligne de LICENCES.md)", sans.is_empty(), ", ".join(sans))
	for d in ["assets/ui/competences", "assets/cartes", "assets/ui/marque", "assets/animations"]:
		verifier("%s : SOURCES.txt rempli et ligne dans LICENCES.md" % d,
			FileAccess.get_file_as_string("res://%s/SOURCES.txt" % d).length() > 80 and licences.contains("| %s/ |" % d))
	# P-94 : chaque icône de compétence a sa ligne dans le SOURCES.txt de son dossier (fichier | auteur | licence…),
	# et chaque ligne nomme un fichier présent (pas de source pour une icône disparue).
	var sources_c := FileAccess.get_file_as_string("res://assets/ui/competences/SOURCES.txt")
	var lignes_c := {}
	for l in sources_c.split("\n"):
		if l.contains(".webp | "):
			lignes_c[l.get_slice(" | ", 0).strip_edges()] = l
	var sans_ligne: PackedStringArray = []
	var nb_icones := 0
	for f in DirAccess.get_files_at("res://assets/ui/competences"):
		if f.ends_with(".webp"):
			nb_icones += 1
			if not lignes_c.has(f) or not str(lignes_c[f]).contains("Apache 2.0"):
				sans_ligne.append(f)
	verifier("assets/ui/competences : chaque icône (%d) a sa ligne (auteur, licence) dans SOURCES.txt" % nb_icones,
		nb_icones > 200 and sans_ligne.is_empty(), ", ".join(sans_ligne.slice(0, 8)))
	var orphelines: PackedStringArray = []
	for f in lignes_c:
		if not FileAccess.file_exists("res://assets/ui/competences/" + str(f)):
			orphelines.append(str(f))
	verifier("assets/ui/competences : chaque ligne de SOURCES.txt nomme une icône présente", orphelines.is_empty(), ", ".join(orphelines.slice(0, 8)))
	# Les liens [texte](chemin) de LICENCES.md mènent à des fichiers qui existent.
	var morts: PackedStringArray = []
	var re := RegEx.create_from_string("\\]\\(([^)#:]+)\\)")
	for m in re.search_all(licences):
		var chemin := m.get_string(1)
		if not FileAccess.file_exists("res://" + chemin):
			morts.append(chemin)
	verifier("Les liens de LICENCES.md mènent à des fichiers présents", morts.is_empty(), ", ".join(morts))
	# P-157 (03/12) : les textures d'origine des packs KayKit (lot 4) étaient ignorées par Git (.gitignore
	# « /assets/decors/*/*.png ») : piles de bois, meubles et outils blancs dans l'export. Chaque image qu'un .gltf
	# d'assets/ cite doit être présente (un pointeur Git LFS compte : le fichier existe aussi sans LFS).
	var manquantes: PackedStringArray = []
	var nb_gltf := 0
	for d in _dossiers("res://assets"):
		for f in DirAccess.get_files_at(d):
			if not f.ends_with(".gltf"):
				continue
			nb_gltf += 1
			var g = JSON.parse_string(FileAccess.get_file_as_string(d.path_join(f)))
			if not g is Dictionary:
				continue
			for im in g.get("images", []):
				var uri := str(im.get("uri", ""))
				if uri != "" and not uri.begins_with("data:") and not FileAccess.file_exists(d.path_join(uri.uri_decode())):
					var c := d.path_join(uri).trim_prefix("res://")
					if not c in manquantes:
						manquantes.append(c)
	verifier("Chaque texture citée par un .gltf d'assets/ (%d fichiers) est présente" % nb_gltf,
		nb_gltf > 100 and manquantes.is_empty(), ", ".join(manquantes))
	verifier("Les icônes de compétences sont créditées dans le jeu",
		FileAccess.get_file_as_string("res://donnees/credits.json").contains("Icônes des compétences"))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


## Tous les dossiers sous « racine », elle comprise.
func _dossiers(racine: String) -> PackedStringArray:
	var l: PackedStringArray = [racine]
	for s in DirAccess.get_directories_at(racine):
		if s.begins_with("."):
			continue
		l.append_array(_dossiers(racine.path_join(s)))
	return l


## Le dossier contient-il au moins une ressource (pas un .import, un .uid ni un texte de licence) ?
func _a_des_fichiers(d: String) -> bool:
	for f in DirAccess.get_files_at(d):
		if f.ends_with(".import") or f.ends_with(".uid") or f in IGNORES or f.to_lower().begins_with("licen"):
			continue
		return true
	return false


## Un SOURCES.txt dans le dossier ou un parent (sous assets/), ou une ligne de LICENCES.md qui le nomme.
func _couvert(d: String) -> bool:
	var p := d
	while p.begins_with("res://assets"):
		if FileAccess.file_exists(p.path_join("SOURCES.txt")) or licences.contains(p.trim_prefix("res://") + "/"):
			return true
		p = p.get_base_dir()
	return false


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
