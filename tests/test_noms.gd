## Tests des noms donnés par le joueur : héros et créatures renommés (menu Équipe › Renommer).
## Lancer : godot --headless --path . -s tests/test_noms.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde = true).
extends SceneTree

var D; var Cr; var P; var V; var B
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	D = load("res://scripts/systeme/donnees.gd")
	Cr = load("res://scripts/creatures/creature.gd")
	P = load("res://scripts/systeme/partie.gd")
	V = load("res://scripts/systeme/voies.gd")
	B = load("res://scripts/systeme/boite_dialogue.gd")
	P.sans_sauvegarde = true
	load("res://scripts/combat/elements.gd").charger()
	D.assurer()
	P.reinitialiser()
	_nettoyage()
	_heros()
	_refus()
	_textes()
	_creatures()
	_sauvegarde()
	await _menu()
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append("%s %s" % [nom, detail])
		print("ÉCHEC  ", nom, " ", detail)


## Ce que le joueur tape est rendu sûr : pas de BBCode, pas de retour à la ligne, longueur bornée.
func _nettoyage() -> void:
	verifier("Espaces en trop retirés", P.nettoyer_nom("  Brin   d'herbe ") == "Brin d'herbe", P.nettoyer_nom("  Brin   d'herbe "))
	verifier("Crochets (BBCode) retirés", P.nettoyer_nom("[b]Kael[/b]") == "bKael/b", P.nettoyer_nom("[b]Kael[/b]"))
	verifier("Retour à la ligne retiré", P.nettoyer_nom("Ky\nra") == "Kyra")
	verifier("16 caractères au plus", P.nettoyer_nom("Abcdefghijklmnopqrstuvwxyz").length() == P.NOM_MAX)
	verifier("Accents gardés", P.nettoyer_nom("Éléonore") == "Éléonore")


func _heros() -> void:
	verifier("Nom d'origine sans renommage", P.nom_heros("lys") == "Lys", P.nom_heros("lys"))
	verifier("Renommer Lys en Brindille", P.renommer_heros("lys", "Brindille"))
	verifier("Le nom donné s'affiche", P.nom_heros("lys") == "Brindille", P.nom_heros("lys"))
	verifier("Le nom d'origine reste connu", P.nom_origine("lys") == "Lys")
	verifier("La fiche de combat (menu, arène) prend le nom donné", str(V.fiche("lys").get("nom", "")) == "Brindille", str(V.fiche("lys").get("nom", "")))
	verifier("Un ennemi garde son nom", P.nom_heros("mere_racine") == str(D.entree("combattants", "combattants", "mere_racine").get("nom", "")))
	P.renommer_heros("lys", "")
	verifier("Un nom vide rend le nom d'origine", P.nom_heros("lys") == "Lys" and not P.etat_heros("lys").has("nom"))
	P.renommer_heros("lys", "Lys")
	verifier("Le nom d'origine tapé n'est pas gardé comme nom donné", not P.etat_heros("lys").has("nom"))


func _refus() -> void:
	verifier("Refus : le nom d'un autre Appelé", P.nom_refuse("lys", "kael") != "")
	verifier("Refus : le nom d'un personnage qui parle", P.nom_refuse("lys", "Bastien") != "" or not D.valeur("sons", "voix", {}).has("Bastien"))
	verifier("Refus : le nom d'un ennemi nommé", P.nom_refuse("lys", str(D.entree("combattants", "combattants", "mere_racine").get("nom", ""))) != "")
	verifier("Accepté : un nom libre", P.nom_refuse("lys", "Brindille") == "")
	verifier("Un nom refusé ne change rien", not P.renommer_heros("lys", "Kael") and P.nom_heros("lys") == "Lys")
	P.renommer_heros("kael", "Tison")
	verifier("Refus : le nom donné à un autre Appelé", P.nom_refuse("lys", "tison") != "")
	P.renommer_heros("kael", "")


## Les dialogues et le journal suivent le nom donné, sans toucher aux mots qui contiennent le nom.
func _textes() -> void:
	P.renommer_heros("lys", "Brindille")
	verifier("Dialogue : le nom est remplacé", P.remplacer_noms("Lys, attends-moi !") == "Brindille, attends-moi !", P.remplacer_noms("Lys, attends-moi !"))
	verifier("Dialogue : un mot plus long reste intact", P.remplacer_noms("Les Lysiens et Lys.") == "Les Lysiens et Brindille.", P.remplacer_noms("Les Lysiens et Lys."))
	verifier("Dialogue : les autres Appelés gardent leur nom", P.remplacer_noms("Kael et Lys") == "Kael et Brindille")
	verifier("Boîte de dialogue : le nom donné renvoie au personnage d'origine (voix, couleur)", B.nom_origine("Brindille") == "Lys" and B.nom_origine("Ysolde") == "Ysolde")
	P.renommer_heros("kael", "Tison")
	verifier("Dialogue : deux Appelés renommés", P.remplacer_noms("Kael et Lys") == "Tison et Brindille", P.remplacer_noms("Kael et Lys"))
	P.renommer_heros("kael", "")
	verifier("Le remplacement suit un nouveau renommage", P.remplacer_noms("Kael et Lys") == "Kael et Brindille", P.remplacer_noms("Kael et Lys"))
	P.renommer_heros("lys", "")
	verifier("Sans renommage, le texte ne change pas", P.remplacer_noms("Lys, attends-moi !") == "Lys, attends-moi !")


## Le nom d'une créature tient à travers l'Éveil et la Forme ; l'espèce reste lisible.
func _creatures() -> void:
	var c: Dictionary = Cr.nouvelle("renard_roux")
	var espece: String = Cr.nom(c)
	Cr.renommer(c, "Roussette")
	verifier("Créature renommée", Cr.nom(c) == "Roussette", Cr.nom(c))
	verifier("L'espèce reste lisible", Cr.nom_espece(c) == espece, Cr.nom_espece(c))
	c.niveau = 35
	var ev: Array = Cr.verifier_evolution(c)
	verifier("Le nom tient après l'Éveil et la Forme", Cr.nom(c) == "Roussette" and Cr.stade(c) == 3, "%s stade %d" % [Cr.nom(c), Cr.stade(c)])
	verifier("Le message d'évolution donne la nouvelle espèce", ev.size() == 2 and str(ev[1].nom) == Cr.nom_espece(c) and str(ev[1].nom) != "Roussette", str(ev))
	verifier("La fiche de combat prend le nom donné", str(Cr.fiche_combat(c, "", "avant").get("nom", "")) == "Roussette")
	Cr.renommer(c, "")
	verifier("Un nom vide rend le nom de l'espèce", Cr.nom(c) == Cr.nom_espece(c) and not c.has("nom_donne"))
	var loup: Dictionary = Cr.nouvelle("loup_gris") if not Cr.animal("loup_gris").is_empty() else Cr.nouvelle("renard_roux")
	loup.surnom = "Loup de cendre"
	Cr.renommer(loup, "Fumée")
	verifier("Le nom donné passe devant le surnom de l'histoire", Cr.nom(loup) == "Fumée")


## Le nom donné est gardé tel quel dans la sauvegarde (aller-retour JSON des données sauvegardées).
func _sauvegarde() -> void:
	P.renommer_heros("sena", "Plume")
	var c: Dictionary = Cr.nouvelle("renard_roux")
	Cr.renommer(c, "Roussette")
	P.etat_heros("sena").creature = c
	P.reserve = [Cr.nouvelle("renard_roux")]
	Cr.renommer(P.reserve[0], "Braise")
	var texte := JSON.stringify({"heros": P.heros, "reserve": P.reserve})
	var relu: Dictionary = JSON.parse_string(texte)
	P.heros = relu.heros
	P.reserve = relu.reserve
	verifier("Sauvegarde : nom du héros relu", P.nom_heros("sena") == "Plume", P.nom_heros("sena"))
	verifier("Sauvegarde : nom de sa créature relu", Cr.nom(P.creature("sena")) == "Roussette")
	verifier("Sauvegarde : nom d'une créature en réserve relu", Cr.nom(P.reserve[0]) == "Braise")
	P.reinitialiser()
	verifier("Nouvelle partie : plus aucun nom donné", P.nom_heros("sena") == "Sena" and P.remplacer_noms("Sena") == "Sena")


## Le vrai menu Équipe : bouton Renommer, saisie, Entrée, puis le menu rouvert montre le nom.
func _menu() -> void:
	P.reinitialiser()
	P.equipe = ["aren"]
	var c: Dictionary = Cr.nouvelle("renard_roux")
	P.etat_heros("aren").creature = c
	var racine := Node.new()
	root.add_child(racine)
	var menu = load("res://scripts/menu/menu_equipe.gd").new()
	racine.add_child(menu)
	await process_frame
	var bt: Button = menu.find_child("Renommer", true, false)
	verifier("Menu : bouton Renommer sur la fiche du héros", bt != null)
	if bt == null:
		racine.queue_free()
		return
	bt.pressed.emit()
	await process_frame
	var champ: LineEdit = menu.find_child("Champ", true, false)
	verifier("Menu : le champ de saisie s'ouvre", champ != null)
	if champ == null:
		racine.queue_free()
		return
	champ.text_submitted.emit("Roc")
	await process_frame
	await process_frame
	verifier("Menu : le héros porte le nom saisi", P.nom_heros("aren") == "Roc")
	var neuf = racine.get_child(racine.get_child_count() - 1)
	var labels: Array = neuf.find_children("*", "Label", true, false).filter(func(l): return l.text == "Roc")
	verifier("Menu : le menu rouvert affiche le nom", not labels.is_empty())
	# La créature liée, dans le même menu.
	neuf._choisir("creature_aren")
	await process_frame
	var bt2: Button = neuf.find_child("Renommer", true, false)
	bt2.pressed.emit()
	await process_frame
	var champ2: LineEdit = neuf.find_child("Champ", true, false)
	champ2.text_submitted.emit("Roussette")
	await process_frame
	verifier("Menu : la créature porte le nom saisi", Cr.nom(P.creature("aren")) == "Roussette")
	# Un nom refusé laisse le champ ouvert et explique pourquoi.
	var menu3 = racine.get_child(racine.get_child_count() - 1)
	menu3._choisir("aren")
	await process_frame
	menu3.find_child("Renommer", true, false).pressed.emit()
	await process_frame
	menu3.find_child("Champ", true, false).text_submitted.emit("Kael")
	await process_frame
	verifier("Menu : nom refusé, le héros garde son nom", P.nom_heros("aren") == "Roc")
	verifier("Menu : nom refusé, la raison s'affiche", "Appelé" in str(menu3._detail.text), str(menu3._detail.text))
	paused = false
	racine.queue_free()
	await process_frame
