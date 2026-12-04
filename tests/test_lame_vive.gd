extends SceneTree
## Lame vive (SUIVI P-65) : le passif de Lame-sort donne l'élément du héros à son attaque de base,
## en combat comme dans le menu Équipe (avant : le menu affichait toujours « Dégâts physiques »
## sans élément, vu en jeu par jonathan le 30/11). Combat et menu passent par la même règle
## (FicheCompetence.pour_lanceur), et la liste des compétences nomme l'élément.
## Lancer : godot --headless --path . -s tests/test_lame_vive.gd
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
	var F = load("res://scripts/systeme/fiche_competence.gd")
	var attaque: Dictionary = D.entree("competences", "competences", "attaque")
	# Sans le passif : attaque neutre.
	var sans = C.creer(V.fiche("kael"))
	verifier("Sans Lame vive : l'attaque de Kael reste neutre", str(F.pour_lanceur(sans, "attaque", attaque).get("element", "neutre")) == "neutre")
	# Avec le passif : l'élément du héros (Kael = feu, Lys = eau).
	for h in [["kael", "feu"], ["lys", "eau"]]:
		V.etat(h[0])["passifs"] = ["attaques_elementaires"]
		var c = C.creer(V.fiche(h[0]))
		verifier("%s : Lame vive donne le passif au combattant" % h[0], float(c.speciaux.get("attaque_elementaire", 0.0)) > 0.0, str(c.speciaux))
		var comp: Dictionary = F.pour_lanceur(c, "attaque", attaque)
		verifier("%s : avec Lame vive, l'attaque de base est %s" % [h[0], h[1]], str(comp.get("element", "")) == h[1], str(comp.get("element", "")))
		verifier("%s : la donnée de base n'est pas modifiée" % h[0], str(attaque.get("element", "neutre")) == "neutre")
	# Les autres compétences ne changent pas avec Lame vive.
	var c2 = C.creer(V.fiche("kael"))
	var taille: Dictionary = D.entree("competences", "competences", "taille")
	if not taille.is_empty():
		verifier("Lame vive ne change que l'attaque de base", str(F.pour_lanceur(c2, "taille", taille).get("element", "neutre")) == str(taille.get("element", "neutre")))
	# « heros » : l'élément du lanceur.
	var lc: Dictionary = D.entree("competences", "competences", "lame_chargee")
	verifier("Lame chargée (élément du héros) : feu pour Kael", str(F.pour_lanceur(c2, "lame_chargee", lc).get("element", "")) == "feu")
	# Combat et menu Équipe utilisent la même règle.
	# Depuis C-1 lot 2e, la règle vit dans le moteur de combat ; l'arène l'appelle (_comp_de → moteur.comp_de).
	var moteur_src := FileAccess.get_file_as_string("res://scripts/combat/moteur_combat.gd")
	var arene := FileAccess.get_file_as_string("res://scripts/combat/arene_gardiens.gd")
	verifier("En combat, la compétence passe par FicheCompetence.pour_lanceur", moteur_src.contains("FicheCompetence.pour_lanceur(acteur, id, competences[id])")
		and arene.contains("return moteur.comp_de(acteur, id)"))
	var menu: String = load("res://scripts/menu/menu_equipe.gd").source_complete()  # toutes les couches (découpage P-47)
	verifier("Menu Équipe : la liste passe par FicheCompetence.pour_lanceur", menu.contains("FicheCompetence.pour_lanceur(_c[_sel].c, cid, brute)"))
	var M = load("res://scripts/menu/menu_equipe.gd").new()
	var comp_feu: Dictionary = F.pour_lanceur(c2, "attaque", attaque)
	verifier("Menu Équipe : la ligne de l'attaque nomme l'élément (Feu)", M._genre_competence(comp_feu).contains("Feu"), M._genre_competence(comp_feu))
	verifier("Menu Équipe : une attaque neutre ne nomme pas d'élément", not M._genre_competence(attaque).contains("·  "), M._genre_competence(attaque))
	M.free()
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
