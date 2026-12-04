extends SceneTree
## Jetons de l'ordre des tours (écarts d'interface du 02/12) : chaque jeton de la barre du haut a une
## infobulle riche (nom, place dans l'ordre, PV, Vitesse, rangée, Moral, altérations), comme la fiche
## d'un combattant dans les meilleurs RPG du style, au lieu de « Nom · VIT n ».
## Lancer : godot --headless --path . -s tests/test_jetons_ordre.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

var ok := 0
var echecs: PackedStringArray = []
var P


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.equipe = ["aren", "kael", "lys", "sena"]
	# Garde-fou : jamais plus de 120 s (une erreur dans une coroutine ne doit pas bloquer le lanceur).
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 120 s")
		quit(1))
	_derouler.call_deferred()


## Tout le texte d'une infobulle riche (Label et RichTextLabel).
func _texte(tip: Object) -> String:
	var morceaux: PackedStringArray = []
	for r in (tip as Node).find_children("*", "", true, false):
		if r is Label:
			morceaux.append(str(r.text))
		elif r is RichTextLabel:
			morceaux.append((r as RichTextLabel).get_parsed_text())
	return " ".join(morceaux)


func _derouler() -> void:
	P.combat_groupe = "sangliers_sauvages"
	var arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	for i in 8:
		await process_frame
	arene._dessiner_ordre(arene._actif if arene._actif else arene.combattants[0])
	await process_frame
	var jetons: Array = arene._ordre_box.get_children().filter(func(j): return not j.is_queued_for_deletion())
	verifier("La barre d'ordre a des jetons", jetons.size() >= 2, str(jetons.size()))
	var tous_riches := true
	var detail := ""
	for j in jetons:
		var tip = j._make_custom_tooltip("") if j.has_method("_make_custom_tooltip") else null
		if not (tip is PanelContainer) or not _texte(tip).contains("PV"):
			tous_riches = false
			detail = str(tip)
		if tip:
			tip.free()
	verifier("Chaque jeton a une infobulle riche (avec ses PV)", tous_riches, detail)
	if jetons.size() >= 2:
		var tip0 = jetons[0]._make_custom_tooltip("")
		var t0 := _texte(tip0)
		var actif = arene._actif if arene._actif else arene.combattants[0]
		verifier("Jeton actif : son nom, « maintenant », PV x / y, Vitesse et rangée",
			t0.contains(str(actif.nom)) and t0.contains("maintenant") and t0.contains("%d / %d" % [int(actif.pv), int(actif.stat("pv_max"))])
			and t0.contains("Vitesse") and t0.contains("Rangée"), t0.left(240))
		tip0.free()
		var tip1 = jetons[1]._make_custom_tooltip("")
		var t1 := _texte(tip1)
		verifier("Jeton suivant : sa place (« 2ᵉ ») et « Joue dans 1 tour »", t1.contains("2ᵉ") and t1.contains("Joue dans 1 tour"), t1.left(240))
		tip1.free()
	# P-207 : le visage d'une miniature se cadre sur l'os de la tête, pas sur la boîte du modèle
	# (une arme pendue au repos l'étire vers le bas). Modèle de synthèse : pas besoin des fichiers Meshy.
	var faux := Node3D.new()
	root.add_child(faux)
	var sq := Skeleton3D.new()
	faux.add_child(sq)
	sq.add_bone("Hips")
	sq.add_bone("Head")
	sq.set_bone_parent(1, 0)
	sq.set_bone_rest(0, Transform3D(Basis(), Vector3(0, 0.95, 0)))
	sq.set_bone_rest(1, Transform3D(Basis(), Vector3(0, 0.52, 0)))
	sq.reset_bone_poses()
	var boite := AABB(Vector3(-0.58, -0.46, -0.23), Vector3(1.15, 2.31, 0.38))  # celle d'Aren armé, mesurée
	var v: Array = arene.cadrage_visage(faux, boite)
	var p: Vector3 = v[0]
	verifier("Miniature d'un héros armé : visée sur sa tête (os à 1,47 m), pas au-dessus (P-207)",
		p.y > 1.45 and p.y < 1.62 and absf(p.x) < 0.05 and float(v[1]) > 0.4 and float(v[1]) < 0.9, "%s recul %.2f" % [p, float(v[1])])
	var sans := Node3D.new()
	var v2: Array = arene.cadrage_visage(sans, AABB(Vector3(-0.4, 0, -0.3), Vector3(0.8, 1.7, 0.6)))
	verifier("Sans squelette : le haut de la boîte, comme avant", is_equal_approx((v2[0] as Vector3).y, 1.7 * 0.85), str(v2))
	sans.free()
	faux.queue_free()
	arene.queue_free()
	await process_frame
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
