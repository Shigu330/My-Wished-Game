extends SceneTree
## Effet sans durée (audit C-5) : un effet venu d'un mod sans champ « tours » ne fait plus planter
## le combat. Avant : Combattant.fin_tour() faisait « e.tours -= 1 » et s'arrêtait en erreur.
## Il dure maintenant une action, comme le plus court des effets du jeu. Et toutes les compétences
## du jeu (donnees/competences.json) donnent bien une durée à chacun de leurs effets.
## Lancer : godot --headless --path . -s tests/test_effet_sans_duree.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json.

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
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	var C = load("res://scripts/combat/combattant.gd")

	# --- 1. Toutes les compétences du jeu donnent une durée à leurs effets ---
	var table: Dictionary = D.table("competences", "competences")
	var vus := 0
	var sans: PackedStringArray = []
	for cid in table:
		var comp = table[cid]
		if not comp is Dictionary:
			continue
		for liste in ["effets", "effets_cible", "effets_soi", "effets_soin"]:
			var l = comp.get(liste, [])
			if not l is Array:
				continue
			for e in l:
				if not e is Dictionary:
					continue
				vus += 1
				if not e.has("tours") and not e.get("jusqu_au_tour", false):
					sans.append("%s.%s" % [cid, liste])
	verifier("des effets de compétences sont bien lus (%d)" % vus, vus > 50, "%d effets" % vus)
	verifier("chaque effet de competences.json a une durée", sans.is_empty(), ", ".join(sans))

	# --- 2. Un effet sans « tours » (comme dans un mod) ne casse pas le combat ---
	var c = C.creer({"nom": "Essai", "pv_max": 100})
	c.ajouter_effet({"id": "mod_sans_duree", "stat": "attaque", "valeur": 0.2}, false)
	var e: Dictionary = {}
	for x in c.effets:
		if x.id == "mod_sans_duree":
			e = x
	verifier("l'effet sans durée est posé", not e.is_empty())
	verifier("il reçoit une durée d'une action", int(e.get("tours", -1)) == 1, str(e.get("tours", "absent")))
	verifier("son texte s'affiche", C.texte_effet(e) != "", C.texte_effet(e) if not e.is_empty() else "")
	c.fin_tour()
	verifier("il disparaît après une action, sans erreur",
		c.effets.filter(func(x): return x.id == "mod_sans_duree").is_empty())

	# --- 3. Un effet déjà dans la liste sans « tours » (mod qui écrit directement) ---
	c.effets.append({"id": "brut", "stat": "defense", "valeur": 0.1, "neuf": false})
	c.fin_tour()
	verifier("un effet brut sans durée est retiré à la fin du tour, sans erreur",
		c.effets.filter(func(x): return x.id == "brut").is_empty())

	# --- 4. Les effets normaux ne changent pas ---
	c.ajouter_effet({"id": "furie", "stat": "attaque", "valeur": 0.3, "tours": 3}, false)
	c.fin_tour()
	var f: Array = c.effets.filter(func(x): return x.id == "furie")
	verifier("un effet de 3 tours en garde 2 après une action", f.size() == 1 and int(f[0].tours) == 2,
		str(f[0].tours) if f.size() == 1 else "absent")
	c.ajouter_effet({"id": "defendre", "stat": "defense", "valeur": 0.5, "jusqu_au_tour": true}, false)
	verifier("un effet « jusqu'au prochain tour » ne reçoit pas de durée",
		not c.effets.filter(func(x): return x.id == "defendre")[0].has("tours"))

	print("\n%d tests OK, %d échecs" % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
