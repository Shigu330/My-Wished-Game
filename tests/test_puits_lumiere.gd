extends SceneTree
## Puits de lumière (SUIVI P-231, grand lot v30) : quand la caméra entre dans une colonne de lumière, l'écran ne passe
## plus sous un voile laiteux (la colonne s'efface autour de la caméra), et le haut d'une colonne se fond dans la
## voûte au lieu de s'arrêter net. La colonne connaît son pied, ses rayons et sa hauteur.
## Lancer : godot --headless --path . -s tests/test_puits_lumiere.gd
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
	var etage: Node3D = load("res://scripts/monde/etage.gd").new()
	etage.id_etage = "etage_1"
	etage._puits_de_lumiere(Vector3(10.0, 0.0, 5.0), 6.0, Color(0.8, 0.9, 0.9), 40.0)
	var colonnes: Array = etage.get_children().filter(func(c): return c is MeshInstance3D)
	verifier("Un puits pose une colonne de lumière", colonnes.size() == 1, str(colonnes.size()))
	if colonnes.size() == 1:
		var m: ShaderMaterial = (colonnes[0] as MeshInstance3D).mesh.material
		verifier("La colonne connaît son pied", (m.get_shader_parameter("pied") as Vector3).is_equal_approx(Vector3(10.0, 0.0, 5.0)), str(m.get_shader_parameter("pied")))
		verifier("La colonne connaît ses rayons (en bas, en haut)", (m.get_shader_parameter("rayons") as Vector2).is_equal_approx(Vector2(6.0, 7.5)), str(m.get_shader_parameter("rayons")))
		verifier("La colonne connaît sa hauteur", is_equal_approx(float(m.get_shader_parameter("haut")), 40.0))
		var code: String = m.shader.code
		verifier("Caméra dans la colonne : la lumière s'efface autour d'elle", code.contains("CAMERA_POSITION_WORLD") and code.contains("mix(1.0, 0.2, dedans)"))
		verifier("Rien ne s'allume tout près de la caméra", code.contains("smoothstep(1.5, 8.0, distance(cam, pos_monde))"))
		verifier("Le haut de la colonne se fond dans la voûte", code.contains("smoothstep(0.0, 0.1, h)"))
	etage.free()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
