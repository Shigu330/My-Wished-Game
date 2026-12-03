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
	await process_frame
	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)
