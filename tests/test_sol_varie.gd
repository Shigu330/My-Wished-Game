extends SceneTree
## Textures de l'étage 1 (plan studio é18, T-1, T-2 et T-4) : le sol varié (etages.json › sol_varie, Sol.varier) est
## posé sur le sol de l'étage et sur celui des reliefs, les chemins prennent la couleur de l'étage
## (Sol.couleur_chemin), et l'écorce du tronc vient de la vraie photo (Racines.texture_ecorce). Un étage sans
## réglage ne change pas.
## Lancer : godot --headless --path . -s tests/test_sol_varie.gd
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
	var Sol = load("res://scripts/monde/sol.gd")
	var E = load("res://scripts/monde/etages.gd")
	var v: Dictionary = E.etage("etage_1").get("sol_varie", {})
	verifier("L'étage 1 a un sol varié", not v.is_empty())

	# Sol varié : posé sur l'étage 1, absent ailleurs.
	var zones := [{"centre": Vector2.ZERO, "demi": 30.0, "couleur": Color(0.34, 0.46, 0.28), "feuilles": 0.3}]
	var m: ShaderMaterial = Sol.materiau_sol(zones, Color(0.3, 0.38, 0.25))
	verifier("Sans réglage, le sol n'est pas varié", m.get_shader_parameter("varie") != true)
	Sol.varier(m, "etage_2")
	verifier("L'étage 2 (sans sol_varie) ne change pas", m.get_shader_parameter("varie") != true)
	Sol.varier(m, "etage_1")
	verifier("L'étage 1 pose le sol varié", m.get_shader_parameter("varie") == true)
	verifier("Le grain des taches de terre est la boue et les feuilles", m.get_shader_parameter("boue") is Texture2D
		and (m.get_shader_parameter("boue") as Texture2D).resource_path.ends_with("boue_feuilles.jpg"))
	verifier("Le pied de la paroi suit le rayon de la paroi de l'étage", is_equal_approx(float(m.get_shader_parameter("rayon_paroi")), float(E.etage("etage_1").get("paroi", -1))))
	var c: Dictionary = E.coeur("etage_1")
	var coeur = m.get_shader_parameter("coeur")
	verifier("Le pied du cœur suit le cœur de l'étage", coeur is Vector3 and is_equal_approx(coeur.z, float(c.rayon)), str(coeur))
	verifier("Les parts de terre et de mousse restent entre 0 et 1", float(m.get_shader_parameter("part_terre")) >= 0.0 and float(m.get_shader_parameter("part_mousse")) <= 1.0)
	var src := FileAccess.get_file_as_string("res://shaders/sol.gdshader")
	verifier("Le shader du sol éteint la variation par défaut", src.contains("uniform bool varie = false;"))
	verifier("Le sol des reliefs reçoit aussi la variation (relief.gd)", FileAccess.get_file_as_string("res://scripts/monde/relief.gd").contains("Sol.varier(m, id_etage)"))

	# Chemins (T-2) : plus sombres et plus bruns à l'étage 1, inchangés ailleurs.
	var clair := Color(0.62, 0.52, 0.36)
	var c1: Color = Sol.couleur_chemin(clair, "etage_1")
	verifier("Un chemin de l'étage 1 est plus sombre", c1.get_luminance() < clair.get_luminance() - 0.05, "%.3f contre %.3f" % [c1.get_luminance(), clair.get_luminance()])
	verifier("Un chemin de l'étage 1 reste brun (rouge > vert > bleu)", c1.r > c1.g and c1.g > c1.b, str(c1))
	verifier("Un chemin de l'étage 2 garde sa couleur", Sol.couleur_chemin(clair, "etage_2").is_equal_approx(clair))
	verifier("Un chemin hors étage garde sa couleur", Sol.couleur_chemin(clair, "").is_equal_approx(clair))

	# Écorce du tronc (T-4) : la vraie photo, ramenée sur la plage de l'ancienne texture.
	var R = load("res://scripts/monde/racines.gd")
	var t: Texture2D = R.texture_ecorce()
	verifier("L'écorce vient de la photo (pas du bruit cellulaire)", t is ImageTexture, str(t))
	if t is ImageTexture:
		var img := t.get_image()
		var petit := img.duplicate() as Image
		petit.resize(1, 1, Image.INTERPOLATE_BILINEAR)
		var moy := petit.get_pixel(0, 0).r
		verifier("L'écorce garde une clarté moyenne proche de l'ancienne (0,7 à 0,9)", moy > 0.7 and moy < 0.9, "%.3f" % moy)
		var mini := 1.0
		for i in 400:
			mini = minf(mini, img.get_pixel(i * 37 % img.get_width(), i * 53 % img.get_height()).r)
		verifier("L'écorce a des sillons sombres (sous 0,45)", mini < 0.45, "%.3f" % mini)
	verifier("L'écorce n'est chargée qu'une fois", R.texture_ecorce() == t)

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
