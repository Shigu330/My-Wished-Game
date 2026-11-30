extends SceneTree
## Zones sauvages (SUIVI P-30) : chaque zone de donnees/zones_sauvages.json a un tronçon dans
## etages.json, un plan connexe (toute cellule atteignable), au moins 2 impasses avec une
## récompense et au moins 1 boucle ; ses groupes, modèles et objets existent ; les bêtes de sa
## vie sont de l'élément de son étage (D-4).
## Lancer : godot --headless --path . -s tests/test_zones_sauvages.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const ELEMENT_ETAGE := {"etage_1": "flore", "etage_2": "eau", "etage_3": "terre", "etage_4": "feu",
	"etage_5": "vent", "etage_6": "foudre", "etage_7": "faune"}

var echecs: PackedStringArray = []
var nb := 0


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	var L = load("res://scripts/monde/labyrinthe.gd")
	var Et = load("res://scripts/monde/etages.gd")
	D.assurer()
	# Le labyrinthe seul : même graine, même plan ; arbre couvrant + boucles.
	var p1: Dictionary = L.generer(5, 42, 2)
	var p2: Dictionary = L.generer(5, 42, 2)
	verifier("Même graine, même plan", str(p1.ouverts) == str(p2.ouverts))
	verifier("Arbre couvrant + 2 boucles = 26 passages", p1.ouverts.size() == 26, str(p1.ouverts.size()))
	var zones: Dictionary = D.table("zones_sauvages", "zones")
	verifier("Des zones sauvages existent", zones.size() >= 6, str(zones.size()))
	var groupes: Dictionary = D.table("groupes", "groupes")
	var modeles: Dictionary = D.table("modeles", "modeles")
	var objets: Dictionary = D.table("objets", "objets")
	var animaux: Dictionary = D.table("animaux", "animaux")
	for cle in zones:
		var z: Dictionary = zones[cle]
		var id_etage := str(cle).get_slice("/", 0)
		var id_t := str(cle).get_slice("/", 1)
		var t := {}
		for x in Et.troncons(id_etage):
			if x.id == id_t:
				t = x
		verifier("%s : tronçon dans etages.json" % cle, not t.is_empty() and ResourceLoader.exists(str(t.get("scene", ""))))
		var n := int(z.get("cellules", 5))
		var plan: Dictionary = L.generer(n, int(z.get("graine", 1)), int(z.get("boucles", 2)))
		var vu: Dictionary = L.atteignables(Vector2i(0, 0), plan.ouverts)
		verifier("%s : toutes les cellules sont atteignables" % cle, vu.size() == n * n, "%d / %d" % [vu.size(), n * n])
		verifier("%s : au moins 1 boucle" % cle, plan.ouverts.size() >= n * n, "%d passages" % plan.ouverts.size())
		var recompenses: Array = z.get("recompenses", [])
		verifier("%s : au moins 2 impasses récompensées" % cle, mini(plan.impasses.size(), recompenses.size()) >= 2,
			"%d impasses, %d récompenses" % [plan.impasses.size(), recompenses.size()])
		var manquants: PackedStringArray = []
		for g in z.get("groupes", []):
			if not groupes.has(g):
				manquants.append("groupe " + str(g))
			else:
				for e in groupes[g].get("ennemis", []):
					var a := str(e.get("animal", "")) if e is Dictionary else ""
					if a != "" and str(animaux.get(a, {}).get("affinite", "")) != ELEMENT_ETAGE.get(id_etage, ""):
						manquants.append("%s hors élément (%s)" % [a, g])
		for m in z.get("murs", []) + z.get("decor", []):
			if not modeles.has(m) and m != "arbre":
				manquants.append("modèle " + str(m))
		for r in recompenses:
			for o in r:
				if o != "eclats" and not objets.has(o):
					manquants.append("objet " + str(o))
		for b in z.get("vie", {}).get("faune_sol", []) + z.get("vie", {}).get("faune_air", []):
			if str(animaux.get(str(b[0]), {}).get("affinite", "")) != ELEMENT_ETAGE.get(id_etage, ""):
				manquants.append("bête %s hors élément" % b[0])
		verifier("%s : groupes, modèles, objets et bêtes valides" % cle, manquants.is_empty(), ", ".join(manquants))
	print("%d tests, %d échec(s)" % [nb, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
