extends SceneTree
## Chemins continus d'un tronçon à l'autre (SUIVI P-229) : au raccord de deux tronçons à relief, le sol plat de
## l'étage ne laisse plus de bande d'herbe entre eux, un chemin qui touche le bord du tronçon le dépasse (pas de
## fondu avant le bord), et près du bord la terre prend la teinte commune de l'étage. Les chemins d'un relief sont
## calculés à chaque point (shaders/sol.gdshader › part_chemin), plus sur la grille des sommets.
## Lancer : godot --headless --path . -s tests/test_chemins_raccords.gd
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


func _dedans(rects: Array, p: Vector2) -> bool:
	for r in rects:
		if absf(p.x - r.x) < r.z and absf(p.y - r.y) < r.w:
			return true
	return false


func _derouler() -> void:
	var Sol = load("res://scripts/monde/sol.gd")
	var E = load("res://scripts/monde/etages.gd")

	# Bandes d'un relief : un bout au bord du tronçon le dépasse, le reste ne bouge pas.
	var b: PackedVector4Array = Sol.bandes_relief([
		{"pos": Vector3(0, 0, -14), "taille": Vector2(4, 32)},   # touche le bord nord (z = -30)
		{"pos": Vector3(0, 0, 0), "taille": Vector2(10, 10)},    # place, loin des bords
		{"pos": Vector3(0, 0, 0), "taille": Vector2(60, 4)},     # traverse tout le tronçon
	], 30.0)
	verifier("Un chemin qui touche le bord du tronçon le dépasse", b[0].y - b[0].w < -30.0 and is_equal_approx(b[0].y + b[0].w, 2.0), str(b[0]))
	verifier("Sa largeur ne change pas", is_equal_approx(b[0].x, 0.0) and is_equal_approx(b[0].z, 2.0), str(b[0]))
	verifier("Une place loin des bords garde sa taille", b[1].is_equal_approx(Vector4(0, 0, 5, 5)), str(b[1]))
	verifier("Un chemin qui traverse dépasse des deux bords", b[2].x - b[2].z < -30.0 and b[2].x + b[2].z > 30.0, str(b[2]))

	# Trous du sol plat : rien entre deux reliefs voisins, 30 cm sur les côtés libres.
	var seul: Array = Sol.trous_reliefs([{"centre": Vector2(0, 0), "demi": 30.0}])
	verifier("Un relief seul garde 30 cm de sol plat sur chaque côté", seul[0].is_equal_approx(Vector4(0, 0, 29.7, 29.7)), str(seul[0]))
	var deux: Array = Sol.trous_reliefs([{"centre": Vector2(-30, 30), "demi": 30.0}, {"centre": Vector2(-30, -30), "demi": 30.0}])
	verifier("Deux reliefs voisins : le sol plat ne laisse rien à leur raccord", _dedans(deux, Vector2(-30, 0.01)) and _dedans(deux, Vector2(-30, -0.01)), str(deux))
	verifier("Deux reliefs voisins : 30 cm restent sur leurs côtés libres", not _dedans(deux, Vector2(-30, 59.8)) and not _dedans(deux, Vector2(-59.8, 0.5)) and _dedans(deux, Vector2(-59.6, 0.5)), str(deux))
	var carres: Array = []
	for t in E.troncons("etage_1"):
		if not load("res://scripts/monde/relief.gd").donnees_de(str(t.scene).get_file().get_basename()).is_empty():
			carres.append({"centre": Vector2(t.origine.x, t.origine.z), "demi": t.taille / 2.0})
	var trous: Array = Sol.trous_reliefs(carres)
	# Raccords réels de l'étage 1 : Bois / Route (chemin nord-sud à x = -30) et Bois / hameau (chemin est-ouest à z = 30).
	verifier("Étage 1 : aucune bande de sol plat au raccord Bois / Route", _dedans(trous, Vector2(-30, 0.1)) and _dedans(trous, Vector2(-30, -0.1)))
	verifier("Étage 1 : aucune bande de sol plat au raccord Bois / hameau", _dedans(trous, Vector2(0.1, 30)) and _dedans(trous, Vector2(-0.1, 30)))
	verifier("Étage 1 : pas plus de trous que le sol plat n'en prend", trous.size() <= Sol.MAX_TROUS, str(trous.size()))

	# Teinte commune des chemins au bord des tronçons.
	var r: Dictionary = E.etage("etage_1").get("sol_varie", {}).get("chemin", {})
	var t := Color.html(str(r.get("teinte", "#6e5638")))
	var k := float(r.get("clarte", 1.0))
	var commune: Color = Sol.couleur_chemin_commune("etage_1", Color.RED)
	verifier("Étage 1 : la teinte commune des chemins est « teinte » × « clarte »", commune.is_equal_approx(Color(t.r * k, t.g * k, t.b * k)), str(commune))
	verifier("Étage 2 (sans sol varié) : la couleur du chemin du tronçon reste partout", Sol.couleur_chemin_commune("etage_2", Color.RED) == Color.RED)

	# Le matériau d'un relief reçoit ses bandes.
	var m: ShaderMaterial = Sol.materiau_sol([{"centre": Vector2.ZERO, "demi": 30.0, "couleur": Color(0.3, 0.4, 0.25), "feuilles": 0.3}], Color(0.3, 0.38, 0.25))
	Sol.peindre_relief(m, Color(0.5, 0.4, 0.3))
	Sol.chemins_relief(m, [{"pos": Vector3(0, 0, -14), "taille": Vector2(4, 32)}, {"pos": Vector3(0, 0, 0), "taille": Vector2(10, 10)}], 30.0, "etage_1")
	verifier("Le relief calcule ses chemins à chaque point (2 bandes posées)", int(m.get_shader_parameter("nb_bandes")) == 2 and (m.get_shader_parameter("bandes") as PackedVector4Array).size() == 2)
	verifier("Le relief connaît le demi-côté de son tronçon", is_equal_approx(float(m.get_shader_parameter("demi_troncon")), 30.0))
	verifier("Le relief reçoit la teinte commune des chemins de l'étage", (m.get_shader_parameter("chemin_bord") as Color).is_equal_approx(commune))
	# Chemins sinueux (é20, V-4) : l'étage 1 courbe ses chemins, un étage sans réglage les garde droits.
	verifier("Étage 1 : les chemins se courbent (méandres) et leur largeur varie", float(m.get_shader_parameter("chemin_sinueux")) > 0.5
		and float(m.get_shader_parameter("chemin_largeur_varie")) > 0.0, "%s, %s" % [m.get_shader_parameter("chemin_sinueux"), m.get_shader_parameter("chemin_largeur_varie")])
	var m2: ShaderMaterial = Sol.materiau_sol([{"centre": Vector2.ZERO, "demi": 30.0, "couleur": Color(0.3, 0.4, 0.25), "feuilles": 0.3}], Color(0.3, 0.38, 0.25))
	Sol.peindre_relief(m2, Color(0.5, 0.4, 0.3))
	Sol.chemins_relief(m2, [{"pos": Vector3(0, 0, 0), "taille": Vector2(4, 32)}], 30.0, "etage_2")
	verifier("Étage 2 (sans réglage) : les chemins restent droits", is_equal_approx(float(m2.get_shader_parameter("chemin_sinueux")), 0.0))
	verifier("Le shader du sol a ses chemins calculés (part_chemin)", load("res://shaders/sol.gdshader").code.contains("float part_chemin(vec2 q, vec2 p)"))

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
