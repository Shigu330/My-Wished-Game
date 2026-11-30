extends SceneTree
## Effets appliqués ET affichés (SUIVI P-67, P-68) : ce qui change l'élément, une stat ou un
## comportement d'un héros (passifs, panoplies…) doit être dans sa fiche (Voies.fiche), que lisent
## le menu Équipe, les infobulles et le combat. Avant : la panoplie « Écorce des Racines » à
## 4 pièces rendait Aren Flore en combat seulement ; sa fiche disait toujours « Terre » (vu en jeu
## par jonathan le 30/11).
## Lancer : godot --headless --path . -s tests/test_effets_affiches.gd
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
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	var V = load("res://scripts/systeme/voies.gd")
	var C = load("res://scripts/combat/combattant.gd")
	var A = load("res://scripts/systeme/artisanat.gd")
	# --- Panoplies à 4 pièces qui changent l'élément : toutes celles de artisanat.json ---
	var table: Dictionary = A.regles("panoplies")
	var vues := 0
	for pid in table:
		var q: Dictionary = table[pid].get("quatre", {})
		var pieces: Array = table[pid].get("pieces", [])
		if pieces.size() < 4:
			continue
		var eq := {}
		var places := {"tete": "tete", "corps": "corps", "main_gauche": "main_gauche", "arme": "arme"}
		var acc := 1
		for o in pieces:
			var em := str(A.objet(str(o)).get("equipement", {}).get("emplacement", ""))
			if em == "accessoire":
				em = "accessoire_%d" % acc
				acc += 1
			eq[em] = str(o)
		V.etat("aren").equipement = eq
		var f: Dictionary = V.fiche("aren")
		var c = C.creer(f)
		var nom := str(table[pid].get("nom", pid))
		if q.has("element"):
			vues += 1
			verifier("%s (4 pièces) : la fiche d'Aren prend l'élément %s" % [nom, q.element], str(c.element_principal()) == str(q.element), str(c.element_principal()))
		for k in q.get("speciaux", {}):
			verifier("%s (4 pièces) : l'effet « %s » est dans la fiche" % [nom, k], float(c.speciaux.get(k, 0.0)) >= float(q.speciaux[k]), str(c.speciaux.get(k, 0.0)))
		# Une pièce en moins : rien des 4 pièces.
		eq.erase(eq.keys()[0])
		V.etat("aren").equipement = eq
		var c3 = C.creer(V.fiche("aren"))
		if q.has("element"):
			verifier("%s (3 pièces) : Aren reste Terre" % nom, str(c3.element_principal()) == "terre", str(c3.element_principal()))
	verifier("Des panoplies qui changent l'élément ont été vues", vues >= 1, str(vues))
	V.etat("aren").equipement = {}
	# En combat, l'élément et les effets spéciaux ne sont pas posés une deuxième fois.
	var src := FileAccess.get_file_as_string("res://scripts/combat/arene_visuels.gd")
	verifier("En combat, la panoplie n'ajoute pas ses effets spéciaux une deuxième fois", not src.contains("c.speciaux[k] = float(c.speciaux.get(k, 0.0)) + float(pe.speciaux[k])"))
	# --- Passif Lame vive : voir aussi test_lame_vive.gd ---
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
