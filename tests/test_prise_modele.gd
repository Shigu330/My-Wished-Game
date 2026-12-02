extends SceneTree
## Prise des armes en fichier (SUIVI P-12) : avec « prise_modele », le point du modèle tenu en main
## (dans le repère du fichier) arrive pile à l'origine de l'accessoire ; sans, c'est le centre de la boîte.
## La masse (arme_masse) tient la masse d'armes KayKit en bas du manche, tête en haut.
## Lancer : godot --headless --path . -s tests/test_prise_modele.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.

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
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	var Pe = load("res://scripts/monde/personnages.gd")
	var chemin := "res://assets/accessoires/kaykit/hammer_C.gltf"
	var acc := {"nom": "Masse", "prise_modele": [0.0, 0.05, 0.0], "retourner": true}
	var env: Node3D = Pe._ajuster_objet((load(chemin) as PackedScene).instantiate(), Vector3(0.06, 0.7, 0.06), acc)
	var o: Node3D = env.get_child(0).get_child(0)
	var prise_monde: Vector3 = _dans(o, env) * Vector3(0.0, 0.05, 0.0)
	verifier("Avec prise_modele, le point tenu est à l'origine de l'accessoire", prise_monde.length() < 0.001, str(prise_monde))
	var tete_monde: Vector3 = _dans(o, env) * Vector3(0.0, 0.9, 0.0)
	verifier("La tête de la masse est à 0,3 m au moins du point tenu (main en bas du manche)", tete_monde.length() > 0.3, str(tete_monde))
	var env2: Node3D = Pe._ajuster_objet((load(chemin) as PackedScene).instantiate(), Vector3(0.06, 0.7, 0.06), {"nom": "Sans"})
	var o2: Node3D = env2.get_child(0).get_child(0)
	var col: Vector3 = _dans(o2, env2) * Vector3(0.0, 0.498, 0.0)
	verifier("Sans prise_modele, l'origine reste le centre de la boîte (le col de la masse)", col.length() < 0.01, str(col))
	var masse: Array = D.valeur("apparences", "equipement_visible", {}).get("arme_masse", [])
	verifier("arme_masse : la masse d'armes KayKit, avec un point de prise", masse.size() == 1 and str(masse[0].get("objet", "")) == chemin and masse[0].get("prise_modele") is Array,
		str(masse))
	env.free()
	env2.free()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)


## Transformation du modèle dans le repère de l'accessoire (hors de l'arbre : on compose à la main).
func _dans(n: Node3D, haut: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x and x != haut:
		t = (x as Node3D).transform * t
		x = x.get_parent()
	return t
