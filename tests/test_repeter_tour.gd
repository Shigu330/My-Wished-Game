extends SceneTree
## « Répéter le tour » (SUIVI P-14) : la touche (physique, affichée) ou le bouton rejoue l'ordre précédent de
## chaque personnage ; une cible tombée est remplacée par la plus proche du même camp ; un ordre impossible
## n'est pas rejoué et le menu reste ouvert sur ce personnage. Confort seulement : l'ordre passe par la même
## validation qu'un ordre donné à la main.
## Lancer : godot --headless --path . -s tests/test_repeter_tour.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

var ok := 0
var echecs: PackedStringArray = []
var P
var arene


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	# Options par défaut, en mémoire (le combat automatique du joueur ne doit pas jouer à sa place).
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.equipe = ["kael"]
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 150 s")
		quit(1))
	_derouler.call_deferred()


## Attend que le menu s'ouvre sur un héros (au plus « s » secondes).
func _menu_heros(s := 20.0):
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame
		if arene._fini:
			return null
		if arene._c_au_menu != null and arene._c_au_menu.camp == "heros" and not arene._c_au_menu.creature:
			return arene._c_au_menu
		# La créature de Kael joue aussi : elle se défend (le test ne porte que sur Kael).
		if arene._c_au_menu != null and arene._c_au_menu.creature:
			var cr = arene._c_au_menu
			arene.soumettre_action(arene._action(cr, "defendre", cr))
	return null


func _derouler() -> void:
	var C = load("res://scripts/systeme/controles.gd")
	verifier("La touche « Répéter le tour » existe et s'affiche selon la disposition (%s)" % C.touche("repeter_tour"), C.touche("repeter_tour") != "")
	P.combat_groupe = "patrouille_imperiale"  # plusieurs ennemis : une cible tombée a une remplaçante
	P.combat_graine = 3
	arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	Engine.time_scale = 8.0
	var kael = await _menu_heros()
	verifier("Le menu s'ouvre sur Kael", kael != null)
	if kael == null:
		_fin()
		return
	verifier("L'aide du combat nomme la touche « répéter le tour »", arene._aide.text.contains("%s : répéter le tour" % C.touche("repeter_tour")), arene._aide.text.right(60))
	verifier("Au premier tour, pas de bouton « Répéter » (rien à rejouer)", arene.find_children("*", "Button", true, false).filter(func(b): return str(b.get_meta("cle", "")) == "repeter_tour").is_empty())
	# 1er tour : Kael attaque le premier ennemi.
	var ennemis: Array = arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant())
	var attaque := "attaque" if "attaque" in kael.competences else str(kael.competences[0])
	verifier("Ordre donné à la main accepté", arene.soumettre_action(arene._action(kael, attaque, ennemis[0])))
	kael = await _menu_heros()
	if kael == null:
		verifier("Le combat dure au moins deux tours de Kael", false)
		_fin()
		return
	var i_kael: int = arene.combattants.find(kael)
	verifier("L'ordre du tour précédent est retenu", arene._derniers_ordres.has(i_kael) and str(arene._derniers_ordres[i_kael].competence) == attaque, str(arene._derniers_ordres))
	verifier("Le bouton « Répéter le tour » est dans le menu", not arene.find_children("*", "Button", true, false).filter(func(b): return str(b.get_meta("cle", "")) == "repeter_tour").is_empty())
	# Cible tombée : la plus proche du même camp la remplace.
	var ancienne: int = int(arene._derniers_ordres[i_kael].cible)
	var cible_morte = arene.combattants[ancienne]
	var pv_avant: int = cible_morte.pv
	cible_morte.pv = 0
	var rejoue: Dictionary = arene.ordre_rejoue(kael)
	var nouvelle = arene.combattants[int(rejoue.get("cible", -1))] if int(rejoue.get("cible", -1)) >= 0 else null
	verifier("Cible tombée : l'ordre vise un autre ennemi debout", nouvelle != null and nouvelle != cible_morte and nouvelle.camp == "ennemis" and nouvelle.vivant(),
		"%s ; ancienne %d (%s), nouvelle %s ; combattants %s" % [str(rejoue), ancienne, cible_morte.nom, nouvelle.nom if nouvelle else "-",
			str(arene.combattants.map(func(x): return "%s/%s/%d" % [x.nom, x.camp, x.pv]))])
	cible_morte.pv = pv_avant
	# Ordre impossible : un objet qui n'est plus dans la besace → pas rejoué, le menu reste sur Kael.
	var vrai_ordre: Dictionary = arene._derniers_ordres[i_kael]
	arene._derniers_ordres[i_kael] = {"acteur": i_kael, "competence": "objet_objet_inexistant", "cible": i_kael}
	arene._repeter = true
	arene._repetes = {}
	var parti: bool = arene.essayer_repeter(kael)
	verifier("Ordre impossible : pas rejoué, le mode s'arrête et le menu reste sur Kael", not parti and not arene._repeter and arene._c_au_menu == kael)
	# Répéter pour de bon : l'attaque du tour précédent repart, par la même validation.
	arene._derniers_ordres[i_kael] = vrai_ordre
	var avant: int = arene.historique.size()
	arene.lancer_repeter()
	for k in 30:
		await process_frame
	var derniere: Dictionary = arene.historique[avant] if arene.historique.size() > avant else {}
	verifier("Répéter le tour : Kael rejoue son attaque", str(derniere.get("competence", "")) == attaque and int(derniere.get("acteur", -1)) == i_kael, str(derniere))
	_fin()


func _fin() -> void:
	Engine.time_scale = 1.0
	if arene:
		arene.queue_free()
	await process_frame
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
