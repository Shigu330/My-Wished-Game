## Touche « Marcher » (SUIVI P-91, suite de P-90) : au clavier, le héros peut marcher pour s'approcher d'une bête
## sans que son ouïe porte en entier. Maj physique (manette : clic du stick gauche), maintenir ou basculer.
## Lancer : godot --headless --path . -s tests/test_marche.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (l'option est changée en mémoire seulement).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var C
var O
var D
var heros: CharacterBody3D
var etape := 0
var images := 0


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	C = load("res://scripts/systeme/controles.gd")
	O = load("res://scripts/systeme/options.gd")
	D = load("res://scripts/monde/detection.gd")
	C.installer(true)
	var a: Dictionary = C.ACTIONS.get("marcher", {})
	verifier("L'action « Marcher » existe", not a.is_empty())
	verifier("Marcher : touche physique Maj, une seule", a.get("touches", []) == [KEY_SHIFT])
	verifier("Marcher : clic du stick gauche à la manette", a.get("bouton", -1) == JOY_BUTTON_LEFT_STICK)
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_SHIFT
	verifier("Maj physique déclenche « Marcher »", InputMap.event_is_action(ev, "marcher"))
	var autres := []
	for n in C.ACTIONS:
		if n != "marcher" and KEY_SHIFT in C.ACTIONS[n].touches:
			autres.append(n)
	verifier("Aucune autre action sur Maj", autres.is_empty(), str(autres))
	verifier("Option « maintenir » par défaut", O.DEFAUTS.get("marche_bascule", null) == false)
	verifier("L'option est dans le panneau Options", load("res://scripts/menu/panneau_options.gd").source_code.contains("\"marche_bascule\")"))
	var J = load("res://scripts/joueur/joueur.gd")
	verifier("En marchant, le héros reste sous le seuil de course de la détection",
		J.VITESSE_MARCHE > D.regle("vitesse_immobile", 0.2) and J.VITESSE_MARCHE <= D.regle("vitesse_course", 3.0), str(J.VITESSE_MARCHE))
	var r: Dictionary = D.reglage("sanglier")
	verifier("Sanglier : ouïe 5 m en courant, 2,5 m en marchant",
		is_equal_approx(D.portee_ouie(r, 5.0), 5.0) and is_equal_approx(D.portee_ouie(r, J.VITESSE_MARCHE), 2.5))


func _process(_d: float) -> bool:
	images += 1
	match etape:
		0:
			heros = load("res://scripts/joueur/joueur.gd").new()
			var f := CollisionShape3D.new()
			f.shape = CapsuleShape3D.new()
			heros.add_child(f)
			root.add_child(heros)
			Input.action_press("haut")
			etape = 1
			images = 0
		1:
			if images < 60:
				return false
			verifier("Sans la touche, le héros court (5 m/s)", is_equal_approx(_v(), 5.0), str(_v()))
			Input.action_press("marcher")
			etape = 2
			images = 0
		2:
			if images < 60:
				return false
			verifier("Touche maintenue : le héros marche (2 m/s)", is_equal_approx(_v(), 2.0), str(_v()))
			Input.action_release("marcher")
			etape = 3
			images = 0
		3:
			if images < 60:
				return false
			verifier("Touche relâchée : il court de nouveau", is_equal_approx(_v(), 5.0), str(_v()))
			# Mode bascule, en mémoire seulement (jamais options.json).
			O.valeur("marche_bascule")
			O._valeurs["marche_bascule"] = true
			Input.action_press("marcher")
			etape = 4
			images = 0
		4:
			if images < 3:
				return false
			Input.action_release("marcher")
			etape = 5
			images = 0
		5:
			if images < 60:
				return false
			verifier("Bascule : un appui, puis relâché → il marche toujours", is_equal_approx(_v(), 2.0), str(_v()))
			Input.action_press("marcher")
			etape = 6
			images = 0
		6:
			if images < 3:
				return false
			Input.action_release("marcher")
			etape = 7
			images = 0
		7:
			if images < 60:
				return false
			verifier("Bascule : un second appui → il court", is_equal_approx(_v(), 5.0), str(_v()))
			Input.action_release("haut")
			O._valeurs["marche_bascule"] = false
			_fin()
	return false


## Vitesse à plat du héros.
func _v() -> float:
	return snappedf(Vector2(heros.velocity.x, heros.velocity.z).length(), 0.01)


func _fin() -> void:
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
