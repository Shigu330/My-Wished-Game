## Export allégé (SUIVI P-101, audit AU-16 du 01/12) : les modèles, textures et sons que le jeu ne charge jamais
## sont exclus de l'export (filtre « exclude_filter » de export_presets.cfg, produit par
## tests/outil_assets_inutilises.gd). Garde-fou : aucun fichier que le jeu utilise n'est exclu. Si un fichier
## exclu se met à servir, ce test échoue : relancer l'outil et recopier son filtre.
## Lancer : godot --headless --path . -s tests/test_export_allege.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

const DE_BASE := ["docs/*", "tests/*", "scripts/test/mesure_chargement.gd"]
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var O = load("res://tests/outil_assets_inutilises.gd")
	var presets := ConfigFile.new()
	verifier("export_presets.cfg se lit", presets.load("res://export_presets.cfg") == OK)
	var filtre := ""
	for s in presets.get_sections():
		if presets.has_section_key(s, "exclude_filter"):
			filtre = str(presets.get_value(s, "exclude_filter", ""))
	var motifs: PackedStringArray = []
	for m in filtre.split(",", false):
		motifs.append(m.strip_edges())
	for b in DE_BASE:
		verifier("Le filtre garde « %s »" % b, b in motifs)
	var assets := Array(motifs).filter(func(m): return m.begins_with("assets/"))
	verifier("Des assets inutilisés sont exclus de l'export", assets.size() > 0, str(assets.size()))
	# Une texture qu'un import extrait d'un modèle exclu (« blaireau_ia_Image_0.png ») n'existe qu'après
	# l'import des modèles Git LFS : elle compte si son modèle est exclu lui aussi.
	var modeles_exclus: Array = []
	for m in assets:
		if m.get_extension() in ["glb", "gltf"]:
			modeles_exclus.append(m.get_basename())
	var faux: Array = []
	for m in assets:
		if "*" in m or FileAccess.file_exists("res://" + m):
			continue
		var extraite := false
		for b in modeles_exclus:
			if m.get_basename().begins_with(b + "_"):
				extraite = true
		if not extraite:
			faux.append(m)
	verifier("Chaque fichier exclu existe (pas de motif périmé)", faux.is_empty(), ", ".join(PackedStringArray(faux.slice(0, 5))))
	var utilises: Dictionary = O.utilises()
	verifier("L'inventaire trouve les assets utilisés", utilises.size() > 100, str(utilises.size()))
	var exclus_a_tort: Array = []
	for f in utilises:
		var rel := str(f).trim_prefix("res://")
		for m in assets:
			if rel.matchn(m):
				exclus_a_tort.append(rel)
				break
	verifier("Aucun fichier utilisé par le jeu n'est exclu de l'export", exclus_a_tort.is_empty(),
		", ".join(PackedStringArray(exclus_a_tort.slice(0, 8))))
	# Les scripts, scènes et données ne sont jamais exclus.
	var touche_code: Array = assets.filter(func(m): return m.get_extension() in ["gd", "tscn", "tres", "json"])
	verifier("Aucune scène, ressource, script ni donnée exclue", touche_code.is_empty(), str(touche_code))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
