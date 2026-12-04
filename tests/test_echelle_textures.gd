## Échelle des textures (plan studio, temps 1b, étape é11 ; bible de style, section 5b) : « une pierre de 20 cm
## fait 20 cm partout ». La règle vit dans donnees/echelle.json › textures : matières fines 2 m, moyennes 3 m,
## roches 6 m mêlées à une seconde échelle de 1,5 m. Le test compare à cette règle ce que le jeu applique vraiment :
## le sol (shaders/sol.gdshader), les chemins (même shader), les parois de chaque étage (donnees/etages.json et
## scripts/monde/etage.gd) et le grain de chaque modèle (donnees/modeles.json et scripts/monde/modeles.gd).
## Les écarts déjà notés au plan (« ecarts_a_corriger ») sont tolérés et doivent disparaître de la liste une fois
## corrigés ; tout nouvel écart fait échouer le test.
## Lancer : godot --headless --path . -s tests/test_echelle_textures.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne lit que des fichiers : ni sauvegarde ni options (Partie.sans_sauvegarde posé par principe).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
## Défauts du code quand les données ne donnent pas de taille (lus dans les scripts, vérifiés plus bas).
const DEFAUT_ROCHE_PAROI := 4.0  # etage.gd › _roche_paroi : r.get("taille", 4.0)
const DEFAUT_GRAIN_PAROI := 3.0  # etage.gd › _grain_paroi : g.get("taille", 3.0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _json(chemin: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return d if d is Dictionary else {}


## Tous les nombres N de « motif N » dans un texte (ex. « texture(terre, p / 2.5) »).
static func nombres_apres(texte: String, motif: String) -> Array:
	var re := RegEx.create_from_string(motif + "\\s*([0-9.]+)")
	var l := []
	for m in re.search_all(texte):
		l.append(float(m.get_string(1)))
	return l


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var tx: Dictionary = _json("res://donnees/echelle.json").get("textures", {})
	var classes: Dictionary = tx.get("classes", {})
	var usages: Dictionary = tx.get("usages", {})
	verifier("La règle se lit (classes fines, moyennes, roches)", classes.has("fines") and classes.has("moyennes") and classes.has("roches"))
	verifier("Les chiffres de la bible : fines 2 m, moyennes 3 m, roches 6 m + 1,5 m",
		float(classes.fines.repetition) == 2.0 and float(classes.moyennes.repetition) == 3.0
		and float(classes.roches.repetition) == 6.0 and float(classes.roches.get("seconde", 0)) == 1.5)
	var usages_ok := true
	for u in ["sol", "chemin", "paroi"]:
		usages_ok = usages_ok and classes.has(str(usages.get(u, "")))
	verifier("Sol, chemin et paroi ont chacun une classe", usages_ok, str(usages))
	var rep := func(usage: String) -> float: return float(classes[usages[usage]].repetition)
	var ecarts := {}

	# Défauts du code : le test les suppose ; s'ils changent, il doit suivre.
	var src_modeles := FileAccess.get_file_as_string("res://scripts/monde/modeles.gd")
	var src_etage := FileAccess.get_file_as_string("res://scripts/monde/etage.gd")
	verifier("Défauts du code connus du test (roche des parois 4, grain des parois 3)",
		src_etage.contains("float(r.get(\"taille\", 4.0))") and src_etage.contains("float(g.get(\"taille\", 3.0))"))
	# P-200 : le grain des modèles suit la classe de son image, mur et toit à part (Modeles.repetition_grain).
	var toon := FileAccess.get_file_as_string("res://shaders/toon.gdshader")
	verifier("Le grain des modèles prend sa taille de la classe de l'image, mur et toit à part",
		src_modeles.contains("t.set_shader_parameter(\"taille_grain\", repetition_grain(grain, chemin_mur))")
		and src_modeles.contains("t.set_shader_parameter(\"taille_grain_toit\", repetition_grain(grain,")
		and toon.contains("lum_grain(grain_toit, pos_grain / taille_grain_toit, n_g)") and toon.contains("lum_grain(grain_mur, pos_grain / taille_grain, n_g)"))
	var Modeles = load("res://scripts/monde/modeles.gd")

	# Sol et chemins : shaders/sol.gdshader.
	var sol := FileAccess.get_file_as_string("res://shaders/sol.gdshader")
	var e_sol := nombres_apres(sol, "uniform float echelle_grain\\s*=")
	verifier("Le shader du sol donne sa répétition (echelle_grain)", e_sol.size() == 1)
	if e_sol.size() == 1 and e_sol[0] != rep.call("sol"):
		ecarts["sol"] = "%.2f m au lieu de %.2f" % [e_sol[0], rep.call("sol")]
	var e_chemin := nombres_apres(sol, "uniform float echelle_chemin\\s*=")
	verifier("Le shader du sol donne la répétition des chemins (echelle_chemin), et la terre la suit partout",
		e_chemin.size() == 1 and sol.count("terre, p / echelle_chemin") + sol.count("terre_normale, p / echelle_chemin") >= 3
		and not RegEx.create_from_string("terre(?:_normale)?,\\s*p\\s*/\\s*[0-9]").search(sol), str(e_chemin))
	for x in e_chemin:
		if x != rep.call("chemin"):
			ecarts["chemin"] = "%.2f m au lieu de %.2f" % [x, rep.call("chemin")]

	# Parois : roche_paroi (prioritaire) sinon grain_paroi, par étage ; et la seconde échelle.
	var et = _json("res://donnees/etages.json").get("etages", {})
	var ids: Array = et.keys() if et is Dictionary else range(et.size())
	var liste: Array = et.values() if et is Dictionary else et
	verifier("Les 7 étages se lisent", liste.size() >= 7, str(liste.size()))
	var avec_seconde := 0
	for i in liste.size():
		var e: Dictionary = liste[i]
		var id := str(e.get("id", ids[i]))
		var taille := -1.0
		if e.get("roche_paroi") is Dictionary and str(e.roche_paroi.get("couleur", "")) != "":
			taille = float(e.roche_paroi.get("taille", DEFAUT_ROCHE_PAROI))
			avec_seconde += 1 if e.roche_paroi.has("seconde") else 0
		elif e.get("grain_paroi") is Dictionary:
			taille = float(e.grain_paroi.get("taille", DEFAUT_GRAIN_PAROI))
			avec_seconde += 1 if e.grain_paroi.has("seconde") else 0
		if taille >= 0.0 and taille != rep.call("paroi"):
			ecarts["paroi:" + id] = "%.2f m au lieu de %.2f" % [taille, rep.call("paroi")]
	if avec_seconde < liste.size():
		ecarts["paroi_seconde"] = "%d étage(s) sur %d sans seconde échelle de %.1f m" % [liste.size() - avec_seconde, liste.size(), float(classes.roches.seconde)]

	# Grain des modèles : chaque image a une classe ; la taille appliquée suit la classe de l'image.
	var classe_image := {}
	var im: Dictionary = tx.get("images_modeles", {})
	for c in im:
		for f in im[c]:
			classe_image[str(f)] = str(c)
	var modeles: Dictionary = _json("res://donnees/modeles.json").get("modeles", {})
	var sans_classe: PackedStringArray = []
	var nb := 0
	for k in modeles:
		var g = modeles[k].get("grain") if modeles[k] is Dictionary else null
		if not g is Dictionary:
			continue
		for surface in ["mur", "toit"]:
			if not g.has(surface):
				continue
			nb += 1
			var image := str(g[surface]).get_file()
			if not classe_image.has(image):
				sans_classe.append("%s (%s)" % [image, k])
				continue
			var attendu := float(classes[classe_image[image]].repetition)
			var applique: float = Modeles.repetition_grain(g, str(g[surface]))
			if applique != attendu:
				ecarts["modele:%s:%s" % [k, surface]] = "%s : %.2f m au lieu de %.2f (%s)" % [image, applique, attendu, classe_image[image]]
	print("   %d surfaces de modèles avec un grain." % nb)
	verifier("Chaque image de grain des modèles a une classe (fines ou moyennes)", sans_classe.is_empty(), ", ".join(sans_classe))

	var connus: Dictionary = tx.get("ecarts_a_corriger", {})
	var nouveaux: PackedStringArray = []
	for k in ecarts:
		if not connus.has(k):
			nouveaux.append("%s : %s" % [k, ecarts[k]])
	verifier("Chaque texture à l'échelle de sa classe (hors écarts notés au plan)", nouveaux.is_empty(), " ; ".join(nouveaux))
	var corriges: PackedStringArray = []
	for k in connus:
		if not str(k).begins_with("_") and not ecarts.has(k):
			corriges.append(k)
	verifier("Aucun écart noté n'est déjà corrigé (sinon l'enlever de la liste)", corriges.is_empty(), ", ".join(corriges))
	print("   %d écart(s) noté(s) au plan, à corriger." % (connus.size() - (1 if connus.has("_doc") else 0)))

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
