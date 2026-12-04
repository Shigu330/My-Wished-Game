extends SceneTree
## Grain de matière des murs, des toits et des parois (P-154 lot 4) : textures CC0 de assets/textures/decor,
## choisies dans donnees/modeles.json (« grain ») et donnees/etages.json (« grain_paroi »).
## Lancer : godot --headless --path . -s tests/test_grain_matiere.gd
## Affiche chaque test « OK », « ÉCHEC » ou « SAUTÉ », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

const DOSSIER := "res://assets/textures/decor/"

var ok := 0
var echecs: PackedStringArray = []
var sautes := 0


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	load("res://scripts/systeme/donnees.gd").assurer()
	_derouler.call_deferred()


func _derouler() -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var M = load("res://scripts/monde/modeles.gd")
	# 1. Chaque texture citée existe.
	var cites: Dictionary = {}
	var modeles: Dictionary = D.table("modeles", "modeles")
	var avec_grain: Array = []
	for cle in modeles:
		var e = modeles[cle]
		if e is Dictionary and e.has("grain"):
			avec_grain.append(cle)
			for champ in ["mur", "toit"]:
				if (e.grain as Dictionary).has(champ):
					cites[str(e.grain[champ])] = "modele " + str(cle)
	var etages: Dictionary = D.table("etages", "etages")
	var parois := 0
	for id in etages:
		var g: Dictionary = etages[id].get("grain_paroi", {})
		if not g.is_empty():
			parois += 1
			cites[str(g.get("texture", ""))] = "étage " + str(id)
	verifier("Des modèles ont un grain de matière (%d)" % avec_grain.size(), avec_grain.size() >= 10, str(avec_grain))
	verifier("Chaque étage a le grain de ses parois (%d/%d)" % [parois, etages.size()], parois == etages.size())
	var manquants: Array = cites.keys().filter(func(c): return not ResourceLoader.exists(c))
	verifier("Chaque texture de grain citée existe (%d)" % cites.size(), manquants.is_empty(), str(manquants))
	# 2. Chaque fichier du dossier a sa ligne dans SOURCES.txt (licence, règle du projet).
	var sources := FileAccess.get_file_as_string(DOSSIER + "SOURCES.txt")
	var sans_ligne: Array = []
	var fichiers := 0
	for f in DirAccess.get_files_at(DOSSIER):
		if f.ends_with(".jpg"):
			fichiers += 1
			if not sources.contains("\n" + f + " |"):
				sans_ligne.append(f)
	verifier("Chaque texture de décor a sa ligne dans SOURCES.txt (%d)" % fichiers, fichiers >= 30 and sans_ligne.is_empty(), str(sans_ligne))
	# 3. Le grain passe dans le matériau du modèle : variante « GRAIN » du shader toon, textures du mur et du toit.
	var n: Node3D = M.instancier("maison")
	if n == null:
		sautes += 1
		print("SAUTÉ  La maison prend le grain de ses murs et de son toit  (modèle Git LFS absent)")
	else:
		var bons := 0
		var total := 0
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for s in m.mesh.get_surface_count():
				var mat := m.get_surface_override_material(s) as ShaderMaterial
				if mat == null:
					continue
				total += 1
				var mur = mat.get_shader_parameter("grain_mur")
				var toit = mat.get_shader_parameter("grain_toit")
				if mat.shader.code.contains("#define GRAIN") and mur is Texture2D and toit is Texture2D \
						and (mur as Texture2D).resource_path.ends_with("crepi.jpg") and (toit as Texture2D).resource_path.ends_with("chaume.jpg"):
					bons += 1
		verifier("La maison prend le grain de ses murs (crépi) et de son toit (chaume) (%d/%d matières)" % [bons, total], total > 0 and bons == total)
		n.free()
	# 4. Sans grain, le shader reste le même qu'avant (pas de variante, pas de coût en plus).
	var sans: Node3D = M.instancier("rocher") if M.existe("rocher") else null
	if sans == null:
		sautes += 1
		print("SAUTÉ  Un modèle sans grain garde le shader toon ordinaire  (modèle absent)")
	else:
		var avec_define := false
		for mi in sans.find_children("*", "MeshInstance3D", true, false):
			var mat := (mi as MeshInstance3D).get_surface_override_material(0) as ShaderMaterial
			if mat and mat.shader.code.contains("#define GRAIN"):
				avec_define = true
		verifier("Un modèle sans grain garde le shader toon ordinaire", not avec_define)
		sans.free()
	# 5. Lave des coulées : shader animé avec les textures ambientCG (gardées dans git, pas LFS).
	var Mine = load("res://scripts/monde/mine.gd")
	var lave: ShaderMaterial = Mine.materiau_lave(Color(1.0, 0.38, 0.08), 7)
	verifier("La lave des coulées est animée (shader lave, couleur et lueur ambientCG)",
		lave != null and lave.get_shader_parameter("couleur_lave") is Texture2D and lave.get_shader_parameter("lueur_lave") is Texture2D)
	# 6. Cristaux : la forme du pack LowPoly Crystals (fichier Git LFS : sauté sans lui).
	var f := FileAccess.open(Mine.FORME_CRISTAL, FileAccess.READ)
	var pointeur: bool = f == null or f.get_buffer(24).get_string_from_ascii().begins_with("version https://git-lfs")
	if f:
		f.close()
	if pointeur:
		sautes += 1
		print("SAUTÉ  Les cristaux prennent la forme du pack LowPoly Crystals  (modèle Git LFS absent)")
	else:
		var forme: Mesh = Mine.forme_cristal()
		verifier("Les cristaux prennent la forme du pack LowPoly Crystals", forme != null and forme.get_aabb().size.y > 0.0)
	# 7. Packs ajoutés : chaque modèle du catalogue qui y puise a son fichier, et chaque dossier son SOURCES.txt.
	var dossiers := ["res://assets/decors/ressources_kk/", "res://assets/decors/outils_kk/", "res://assets/decors/meubles_kk/",
		"res://assets/decors/cristaux_oga/", "res://assets/textures/lave/"]
	var sans_sources: Array = dossiers.filter(func(d): return not FileAccess.file_exists(d + "SOURCES.txt"))
	var absents: Array = []
	for cle in modeles:
		var e = modeles[cle]
		if not e is Dictionary:
			continue
		for fic in e.get("fichiers", []):
			if dossiers.any(func(d): return str(fic).begins_with(d)) and not ResourceLoader.exists(str(fic)):
				absents.append(str(fic))
	verifier("Packs KayKit, cristaux et lave : fichiers présents et SOURCES.txt dans chaque dossier",
		sans_sources.is_empty() and absents.is_empty(), str(sans_sources) + str(absents))
	# Textures du sol et de la paroi en couleur (03/12, « le sol est un aplat » : jonathan).
	var Sol = load("res://scripts/monde/sol.gd")
	var ms: ShaderMaterial = Sol.materiau_sol([], Color(0.3, 0.4, 0.25))
	var fc = ms.get_shader_parameter("force_couleur")
	verifier("Sol de l'étage 1 : nuances de couleur de la texture et cartes de relief",
		(fc == null or float(fc) > 0.5) and ms.get_shader_parameter("avec_normales") == true and ms.get_shader_parameter("herbe_normale") != null,
		"force_couleur %s, normales %s" % [str(fc), str(ms.get_shader_parameter("avec_normales"))])
	var mc: ShaderMaterial = Sol.materiau_chemin(Color(0.55, 0.46, 0.33), Vector2(3.0, 12.0))
	verifier("Chemins : carte de relief et bord fondu", mc.get_shader_parameter("avec_normales") == true
		and "ALPHA_HASH_SCALE" in mc.shader.code)
	# Chemins peints dans le relief (hameau, 03/12 : « bords en polygones nets ») : bord ondulé et tramé.
	# P-229 (04/12) : la trame en cases de 11 cm se voyait en petits carrés ; elle est devenue un bruit doux.
	verifier("Chemins peints du relief : bord ondulé par le bruit et tramé", "bruit_valeur(p / 5.0)" in ms.shader.code
		and "float trame = bruit_valeur(p * 7.0" in ms.shader.code)
	var rp: Dictionary = D.table("etages", "etages").get("etage_1", {}).get("roche_paroi", {})
	verifier("Paroi de l'étage 1 : roche en couleur et carte de relief présentes", ResourceLoader.exists(str(rp.get("couleur", "")))
		and ResourceLoader.exists(str(rp.get("normale", ""))), str(rp))
	# Réglages d'import suivis par Git : mipmaps (le shader lit la couleur moyenne au dernier niveau), compression
	# en mémoire vidéo, 1024 au plus, et le drapeau « carte normale » pour les cartes de relief.
	var mal_importees: Array = []
	var importes := 0
	for fi in DirAccess.get_files_at("res://assets/textures/sol"):
		if fi.ends_with(".jpg.import"):
			importes += 1
			var c := ConfigFile.new()
			c.load("res://assets/textures/sol/" + fi)
			var lim := int(c.get_value("params", "process/size_limit", 0))
			var attendu := 1 if fi.contains("_normale") else 0
			if not c.get_value("params", "mipmaps/generate", false) or int(c.get_value("params", "compress/mode", 0)) != 2 \
					or lim <= 0 or lim > 1024 or int(c.get_value("params", "compress/normal_map", 0)) != attendu:
				mal_importees.append(fi)
	verifier("Textures du sol importées avec mipmaps, compressées, 1024 au plus (%d)" % importes, importes >= 10 and mal_importees.is_empty(), str(mal_importees))
	await process_frame
	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)
