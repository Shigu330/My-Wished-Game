extends SceneTree
## Paroi en vraie roche de l'étage 1 (plan studio é18 b, T-3 ; SUIVI P-202) : « roche_paroi » donne une seconde
## échelle, la paroi prend alors le shader à deux échelles (shaders/paroi.gdshader, etage.gd › _materiau_falaise), aux
## répétitions de la règle unique (donnees/echelle.json › textures › roches : 6 m et 1,5 m). Les étages sans seconde
## échelle gardent l'ancien matériau.
## Lancer : godot --headless --path . -s tests/test_paroi_falaise.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, Options.sans_ecriture).

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	_derouler.call_deferred()


func _derouler() -> void:
	var E = load("res://scripts/monde/etages.gd")
	var roches: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://donnees/echelle.json")).textures.classes.roches
	var rp: Dictionary = E.etage("etage_1").get("roche_paroi", {})
	verifier("La paroi de l'étage 1 a une seconde échelle", rp.has("seconde"))
	verifier("Ses deux échelles suivent la règle des roches (6 m et 1,5 m)", float(rp.get("taille", 0)) == float(roches.repetition) and float(rp.get("seconde", 0)) == float(roches.seconde), str(rp))
	verifier("Sa roche est une texture du dépôt", ResourceLoader.exists(str(rp.get("couleur", ""))))
	var et: Node3D = load("res://scripts/monde/etage.gd").new()
	et.id_etage = "etage_1"
	var m = et._materiau_falaise(0.0)
	verifier("L'étage 1 prend le shader de paroi", m is ShaderMaterial and (m as ShaderMaterial).shader.resource_path.ends_with("paroi.gdshader"))
	if m is ShaderMaterial:
		verifier("Le shader reçoit les deux échelles", is_equal_approx(float(m.get_shader_parameter("taille")), 6.0) and is_equal_approx(float(m.get_shader_parameter("seconde")), 1.5))
		verifier("La roche en niveaux de gris est signalée", m.get_shader_parameter("gris") == bool(rp.get("gris", false)))
		verifier("Les strates sont posées", m.get_shader_parameter("strates") is NoiseTexture2D)
		var c: Color = m.get_shader_parameter("teinte")
		verifier("La teinte n'est pas noire", c.get_luminance() > 0.05, str(c))
		verifier("Le bas moussu monte de quelques mètres (2 à 15 m)", float(m.get_shader_parameter("hauteur_mousse")) >= 2.0 and float(m.get_shader_parameter("hauteur_mousse")) <= 15.0)
	var et2: Node3D = load("res://scripts/monde/etage.gd").new()
	et2.id_etage = "etage_2"
	verifier("L'étage 2 (sans seconde échelle) garde l'ancien matériau", et2._materiau_falaise(0.0) == null)
	et.free()
	et2.free()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
