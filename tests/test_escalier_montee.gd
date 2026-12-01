extends SceneTree
## Lancer : godot --headless --path . -s tests/test_escalier_montee.gd
## Monte tout l'escalier du sommet de la Montée en marchant (tourné vers l'ouest, touche « avancer »)
## et vérifie qu'on arrive à l'étage 2, aux Rives du Bas (ou à l'écran de fin si l'étage 2 manque).
## Tourne sans fenêtre (la physique suffit) : le lanceur le passe partout, vérification GitHub comprise.
## Affiche « N tests OK, M échec(s) » ; code de sortie 1 en cas de blocage.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, emplacement 9) : en haut de
## l'escalier, le jeu sauvegarde, et un test ne doit jamais écrire la partie du joueur (SUIVI AU-0).
var n := 0
var P
var max_y := 0.0
var fait := false


func _initialize():
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.equipe = ["kael"]
	P.etat_heros("kael").creature = load("res://scripts/creatures/creature.gd").nouvelle("renard_roux")
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["sort_mere_racine"] = "honore"
	P.ennemis_vaincus.append("montee_mere_racine")
	P.sans_rencontres = true
	P.aller(self, "res://scenes/zones/montee.tscn", "sommet")


func _process(_d):
	if fait:
		return false
	n += 1
	var sc = current_scene
	if sc == null:
		return false
	var chemin: String = sc.scene_file_path
	var bassins: String = load("res://scripts/monde/zones/montee.gd").BASSINS
	# Les Rives du Bas vivent dans la scène de l'étage 2 (étage à zones) : on y arrive, ou à la zone seule.
	if chemin == bassins or chemin.ends_with("etage_2.tscn") or chemin.ends_with("fin_demo.tscn"):
		_fin(true, "ESCALIER OK : %s atteint, zone %s (hauteur max %.2f, image %d)" % [chemin.get_file(), P.zone.get_file(), max_y, n])
		return false
	if not chemin.ends_with("montee.tscn") or sc.heros == null:
		if n > 1200:
			_fin(false, "ESCALIER BLOQUE : scène %s à l'image %d" % [chemin, n])
		return false
	var h = sc.heros
	if n == 30:
		h.global_position = sc.SOMMET + Vector3(-6.0, 1.0, 0.0)
	if n == 40:
		# Caméra et héros tournés vers l'ouest (l'escalier), puis « avancer » : ne dépend pas du sens
		# d'arrivée choisi par la zone (SUIVI P-73).
		h.regarder_vers(Vector3(-1.0, 0.0, 0.0))
		Input.action_press("haut")
	if n > 40:
		max_y = maxf(max_y, h.global_position.y)
	if n >= 400 and not sc.get("_fin_lancee"):
		_fin(false, "ESCALIER BLOQUE : pos %s hauteur max %.2f" % [h.global_position, max_y])
	return false


func _fin(reussi: bool, texte: String) -> void:
	fait = true
	Input.action_release("haut")
	print(texte)
	print("Sauvegarde du joueur jamais écrite (sans_sauvegarde = %s, emplacement %d)" % [P.sans_sauvegarde, P.emplacement])
	print("%d tests OK, %d échec(s)." % [1 if reussi else 0, 0 if reussi else 1])
	quit(0 if reussi else 1)
