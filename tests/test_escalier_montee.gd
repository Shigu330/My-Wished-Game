extends SceneTree
## Lancer : godot --path . -s res://tests/test_escalier_montee.gd
## Monte tout l'escalier du sommet de la Montée en marchant (touche « gauche », vers l'ouest)
## et vérifie qu'on arrive à l'écran de fin de la démo. Demande une fenêtre : le lanceur
## (tests/lancer_tests.gd) ne le lance qu'avec --fenetre, sur le PC. Code de sortie 1 en cas de blocage.
var n := 0
var P
var max_y := 0.0
func _initialize():
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.equipe = ["kael"]
	P.etat_heros("kael").creature = load("res://scripts/creatures/creature.gd").nouvelle("renard_roux")
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["sort_mere_racine"] = "honore"
	P.ennemis_vaincus.append("montee_mere_racine")
	P.sans_rencontres = true
	P.aller(self, "res://scenes/zones/montee.tscn", "sommet")
func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null: return false
	if sc.scene_file_path.ends_with("fin_demo.tscn"):
		print("ESCALIER OK : fin de la démo atteinte (hauteur max %.2f, image %d)" % [max_y, n])
		print("1 tests OK, 0 échec(s).")
		quit(0)
		return false
	if not sc.scene_file_path.ends_with("montee.tscn") or sc.heros == null: return false
	var h = sc.heros
	if n == 30:
		h.global_position = sc.SOMMET + Vector3(-6.0, 1.0, 0.0)
	if n == 40:
		Input.action_press("gauche")
	if n == 70:
		root.get_viewport().get_texture().get_image().save_png("user://test_escalier.png")
	if n > 40:
		max_y = maxf(max_y, h.global_position.y)
	if n == 400:
		print("ESCALIER BLOQUE : pos ", h.global_position, " hauteur max %.2f" % max_y)
		print("0 tests OK, 1 échec(s).")
		quit(1)
	return false
