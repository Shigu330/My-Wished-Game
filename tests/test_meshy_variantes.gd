extends SceneTree
## Variantes des remplaçants Meshy (plan studio é19, P-240, 05/12) : une entrée de donnees/meshy.json › modeles peut
## lister des « variantes » (les modèles refaits, plusieurs formes d'une même essence). Le catalogue prend celles qui
## sont sur la machine et en choisit une par objet posé ; sans aucune variante présente, l'ancien modèle reste.
## Les fichiers Meshy ne sont que sur le PC (licence privée, assets/meshy/ ignoré par Git) : la logique est vérifiée
## ici avec des fichiers du dépôt ; les tests sur les vrais arbres sont « SAUTÉS » sans eux.
## Lancer : godot --headless --path . -s tests/test_meshy_variantes.gd
## Affiche chaque test « OK », « ÉCHEC » ou « SAUTÉ », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

var ok := 0
var echecs: PackedStringArray = []
var sautes := 0
var Meshy

## Deux fichiers du dépôt, toujours présents, qui tiennent lieu de variantes ; et un chemin absent.
const A := "res://shaders/sol.gdshader"
const B := "res://shaders/paroi.gdshader"
const ABSENT := "res://assets/meshy/nature/variante_absente.glb"
const ESSENCES := ["arbre", "pin", "arbre_mort", "arbre_tordu", "fleurs_violettes"]


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func sauter(nom: String) -> void:
	sautes += 1
	print("SAUTÉ  %s  (fichier Meshy absent : licence privée, seulement sur le PC)" % nom)


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	load("res://scripts/systeme/donnees.gd").assurer()
	Meshy = load("res://scripts/monde/meshy.gd")
	_derouler.call_deferred()


func _derouler() -> void:
	var f: Array = Meshy.fichiers_variantes({"fichier": "res://ancien.glb"})
	verifier("Sans variantes : le fichier d'origine reste seul", f == ["res://ancien.glb"], str(f))
	f = Meshy.fichiers_variantes({"fichier": "res://ancien.glb", "variantes": [ABSENT]})
	verifier("Variante absente de la machine : l'ancien modèle reste", f == ["res://ancien.glb"], str(f))
	f = Meshy.fichiers_variantes({"fichier": "res://ancien.glb", "variantes": [A, ABSENT, B]})
	verifier("Variantes présentes : elles remplacent l'ancien modèle, les absentes sont ignorées", f == [A, B], str(f))
	f = Meshy.fichiers_variantes({"fichier": "res://ancien.glb", "variantes": [A, A]})
	verifier("Une variante listée deux fois ne compte qu'une fois", f == [A], str(f))

	# Données : chaque essence refaite liste ses variantes dans le magasin Meshy, sans doublon.
	var table: Dictionary = load("res://scripts/systeme/donnees.gd").table("meshy", "modeles")
	var mauvaises: Array = []
	for nom in ESSENCES:
		var v = (table.get(nom, {}) as Dictionary).get("variantes", [])
		if not v is Array or v.size() < 2 or v.size() != _uniques(v).size():
			mauvaises.append(nom)
			continue
		for chemin in v:
			if not str(chemin).begins_with("res://assets/meshy/") or str(chemin).get_extension() != "glb":
				mauvaises.append("%s : %s" % [nom, chemin])
	verifier("meshy.json : arbre, pin, arbre mort, arbre tordu et fleurs violettes ont 2 ou 3 variantes .glb du magasin Meshy",
		mauvaises.is_empty(), str(mauvaises))

	# Sur le PC (fichiers présents) : le catalogue donne bien plusieurs formes pour un arbre.
	var e: Dictionary = load("res://scripts/monde/modeles.gd").entree("arbre")
	var presentes: Array = Meshy.fichiers_variantes(table.get("arbre", {}))
	if presentes.size() < 2:
		sauter("Catalogue : l'arbre a plusieurs formes")
	else:
		verifier("Catalogue : l'arbre a plusieurs formes, sans palier d'une autre forme",
			(e.get("fichiers", []) as Array).size() >= 2 and not e.has("paliers"), str(e.get("fichiers", [])))

	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)


func _uniques(v: Array) -> Array:
	var r: Array = []
	for x in v:
		if not x in r:
			r.append(x)
	return r
