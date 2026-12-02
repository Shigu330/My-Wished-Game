extends SceneTree
## Passifs des autres Voies (SUIVI P-138, vu par l'IA en préparant l'essai E-10) : seuls les passifs des
## rangs atteints de Voies OUVERTES au héros s'équipent (règle du dossier 08). Avant : le passif de Novice
## de toutes les Voies s'équipait dès le niveau 1, Lame vive (Lame-sort, Voie avancée qui demande Lame et
## Évocateur au rang Initié et son Éclat), Vision (Oracle), le passif de l'Arpenteur (Voie du Pacte)…
## Lancer : godot --headless --path . -s tests/test_passifs_ouverts.gd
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
	load("res://scripts/systeme/donnees.gd").assurer()
	P.reinitialiser()
	var V = load("res://scripts/systeme/voies.gd")
	# Nouvelle partie : Kael (Voie Lame), niveau 1.
	var dispo: Array = V.passifs_disponibles("kael")
	verifier("Niveau 1 : le passif de Rempart (Voie de base) s'équipe", "robustesse" in dispo, str(dispo))
	verifier("Niveau 1 : Lame vive (Lame-sort, Voie fermée) ne s'équipe pas", not "attaques_elementaires" in dispo, str(dispo))
	verifier("Niveau 1 : Vision (Oracle, Voie fermée) ne s'équipe pas", not "vision" in dispo, str(dispo))
	verifier("Niveau 1 : le passif de l'Arpenteur (Voie du Pacte) ne s'équipe pas", not "equilibre_parfait" in dispo, str(dispo))
	verifier("Niveau 1 : Évocateur (palier de l'étage 2 pas atteint) ne donne pas son passif", not "maniement_arcanique" in dispo, str(dispo))
	verifier("Niveau 1 : équiper Lame vive est refusé", not V.basculer_passif("kael", "attaques_elementaires"))
	verifier("Le passif de sa propre Voie n'est pas dans la liste (il est gratuit)", not "maniement_armes" in dispo, str(dispo))
	# Lame et Évocateur au rang Initié, et l'Éclat de Voie : Lame-sort s'ouvre, et Lame vive avec.
	P.drapeaux["palier_etage_2"] = true
	verifier("Palier de l'étage 2 passé : le passif d'Évocateur s'équipe", "maniement_arcanique" in V.passifs_disponibles("kael"))
	V.etat("kael").niveau = 10
	V.etat("kael").maitrise = {"lame": 60.0, "evocateur": 60.0}
	verifier("Parents au rang Initié sans l'Éclat : toujours fermé", not "attaques_elementaires" in V.passifs_disponibles("kael"))
	P.ajouter_objet("eclat_voie_lame_sort", 1)
	verifier("Avec l'Éclat de Voie : Lame vive s'équipe", "attaques_elementaires" in V.passifs_disponibles("kael"), str(V.passifs_disponibles("kael")))
	verifier("Équiper Lame vive est accepté", V.basculer_passif("kael", "attaques_elementaires"))
	# Une partie d'avant la correction : le passif porté reste et se retire.
	P.reinitialiser()
	V.etat("lys")["passifs"] = ["vision"]
	verifier("Partie d'avant : le passif porté sans sa Voie se retire", V.basculer_passif("lys", "vision") and V.etat("lys").passifs.is_empty())
	verifier("… et ne se remet plus", not V.basculer_passif("lys", "vision"))
	var menu: String = load("res://scripts/menu/menu_equipe.gd").source_complete()  # toutes les couches (découpage P-47)
	verifier("Menu Équipe : un passif porté hors de la liste reste affiché pour le retirer", menu.contains("for p in e.passifs:\n\t\tif not p in dispo:\n\t\t\tdispo.append(p)"))
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
