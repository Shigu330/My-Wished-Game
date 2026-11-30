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
	# --- Fiche complète (P-69) : chaque effet spécial des données a son nom et son sens à l'écran ---
	var Es = load("res://scripts/systeme/effets_speciaux.gd")
	var cles := {}
	for t in ["voies", "artisanat", "objets", "familles", "alignement"]:
		_cles_speciales(_json(t), cles)
	var sans_texte: PackedStringArray = []
	for k in cles:
		if k in ["focus_element", "fichier"]:
			continue  # le focus devient un bonus d'élément ; « fichier » n'est pas un effet de combat
		if not Es.TEXTES.has(k):
			sans_texte.append(k)
	verifier("Chaque effet spécial des données (%d) a son nom et son sens dans la fiche" % cles.size(), sans_texte.is_empty() and cles.size() >= 30, ", ".join(sans_texte))
	# Les sources : d'où vient chaque effet et chaque bonus d'élément.
	P.reinitialiser()
	V.etat("kael")["passifs"] = ["attaques_elementaires"]
	var fk: Dictionary = V.fiche("kael")
	verifier("Source d'un effet : le passif Lame vive est nommé", str(fk.get("_sources", {}).get("attaque_elementaire", [])).contains("Lame vive"), str(fk.get("_sources", {})))
	# La créature liée donne +10 % dans son élément : la source est notée.
	var a_bonus := false
	for k2 in fk.get("_sources", {}):
		if str(k2).begins_with("el_"):
			a_bonus = true
	verifier("Bonus d'élément : la source est notée (créature liée)", a_bonus == not fk.get("bonus_elements", {}).is_empty(), str(fk.get("bonus_elements", {})))
	# Le menu Équipe montre les 7 éléments et les effets spéciaux.
	var menu := FileAccess.get_file_as_string("res://scripts/menu/menu_equipe.gd")
	verifier("Menu Équipe › Stats : section « Par élément » (dégâts infligés et reçus)", menu.contains("func _stats_par_element()") and menu.contains("_stats_par_element()\n"))
	verifier("Menu Équipe › Stats : section « Effets spéciaux »", menu.contains("func _stats_speciales()") and menu.contains("_stats_speciales()\n"))
	verifier("Effet affiché en clair : Perforation 15 %", Es.valeur("perforation", 0.15) == "+15 %" and Es.nom("perforation") == "Perforation", Es.valeur("perforation", 0.15))
	# --- Maîtrise au-dessus du seuil sans le niveau (« 462 / 240 », vu par jonathan le 30/11) ---
	P.reinitialiser()
	var ev: Dictionary = V.etat("aren")
	ev.niveau = 20
	ev.maitrise["lame"] = 462.0
	verifier("Lame 462 de Maîtrise au niveau 20 : rang Initié (Maître demande le niveau 25)", V.nom_rang(V.rang("aren", "lame")) == "Initié", V.nom_rang(V.rang("aren", "lame")))
	verifier("Le niveau qui manque est donné (25)", V.attente_niveau("aren", "lame") == 25, str(V.attente_niveau("aren", "lame")))
	verifier("Menu Équipe › Voies : « niveau N requis » affiché", menu.contains("niveau %d requis") and menu.contains("Voies.attente_niveau("))
	ev.niveau = 25
	verifier("Au niveau 25 : Maître, plus rien en attente", V.nom_rang(V.rang("aren", "lame")) == "Maître" and V.attente_niveau("aren", "lame") == 0)
	# --- Passif Lame vive : voir aussi test_lame_vive.gd ---
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)


func _json(nom: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://donnees/%s.json" % nom))


## Les clés des blocs « combat » et « speciaux » des données.
func _cles_speciales(o: Variant, cles: Dictionary) -> void:
	if o is Dictionary:
		for k in o:
			if str(k) in ["combat", "speciaux"] and o[k] is Dictionary:
				for kk in o[k]:
					cles[str(kk)] = true
			_cles_speciales(o[k], cles)
	elif o is Array:
		for x in o:
			_cles_speciales(x, cles)
