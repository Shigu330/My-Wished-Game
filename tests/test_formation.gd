extends SceneTree
## Formation (SUIVI P-62) : chaque héros choisit sa rangée (avant ou arrière) dans le menu Équipe ;
## sa créature le suit ; le choix est gardé dans la sauvegarde (état du héros) ; sans choix, la
## rangée de combattants.json. Le Serment « Jamais en arrière » devient tenable pour tous les héros
## (avant : Lys et Sena étaient toujours en arrière, le Serment se rompait à chaque combat).
## Lancer : godot --headless --path . -s tests/test_formation.gd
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
	var M = load("res://scripts/menu/menu_equipe.gd")
	# Par défaut : la rangée des données.
	for id in ["aren", "kael", "lys", "sena"]:
		var attendu := str(D.entree("combattants", "combattants", id).get("rangee", "avant"))
		verifier("%s : rangée par défaut = %s (combattants.json)" % [id, attendu], str(V.fiche(id).rangee) == attendu, str(V.fiche(id).rangee))
	# Lys passe devant, Aren derrière.
	P.etat_heros("lys")["rangee"] = "avant"
	P.etat_heros("aren")["rangee"] = "arriere"
	verifier("Lys passée en rangée avant", str(V.fiche("lys").rangee) == "avant")
	verifier("Aren passé en rangée arrière", str(V.fiche("aren").rangee) == "arriere")
	# La créature du Pacte se place dans la rangée de son héros (combat : composition.gd › equipes, depuis C-1 lot 3).
	var src := FileAccess.get_file_as_string("res://scripts/combat/composition.gd")
	# Depuis le 02/12, la créature a sa propre rangée (test_formation_creatures.gd) ; sans choix, celle de son héros.
	verifier("En combat, la créature prend sa rangée choisie, sinon celle de son héros", src.contains('Creature.fiche_combat(cr_d, d.id, Creature.rangee(cr_d, str(d.get("rangee", "avant"))))'))
	# Le choix vit dans l'état du héros, donc dans la sauvegarde.
	var sauve: Dictionary = P.etat_heros("lys").duplicate(true)
	verifier("Le choix est dans l'état du héros (sauvegardé avec lui)", str(sauve.get("rangee", "")) == "avant")
	# Les effets sont écrits en clair à côté du choix.
	verifier("Arrière : l'effet est expliqué (corps à corps, allonge)", M.texte_formation("arriere").contains("corps à corps") and M.texte_formation("arriere").contains("allonge"))
	verifier("Avant : l'effet est expliqué (protège la rangée arrière)", M.texte_formation("avant").contains("protèges"))
	P.reinitialiser()
	verifier("Nouvelle partie : rangées des données", str(V.fiche("lys").rangee) == "arriere" and str(V.fiche("aren").rangee) == "avant")
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
