extends SceneTree
## Formation propre aux créatures (demande de jonathan du 02/12, « pas de formation pour les créatures ») :
## chaque créature (liée ou portée) choisit sa rangée dans le menu Équipe ; sans choix elle suit son
## héros (comportement d'avant) ; le choix vit dans l'état de la créature, donc dans la sauvegarde ;
## en combat, elle se place dans sa rangée, y compris quand elle entre en relais.
## Lancer : godot --headless --path . -s tests/test_formation_creatures.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

var ok := 0
var echecs: PackedStringArray = []
var P
var C
var V


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	C = load("res://scripts/creatures/creature.gd")
	V = load("res://scripts/systeme/voies.gd")
	# Garde-fou : jamais plus de 120 s (une erreur dans une coroutine ne doit pas bloquer le lanceur).
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 120 s")
		quit(1))
	_derouler.call_deferred()


func _equipe() -> void:
	P.reinitialiser()
	P.sans_rencontres = true
	P.mode_solo = "seul"
	P.simulation = true
	P.equipe = ["aren", "lys"]
	P.etat_heros("aren").creature = C.nouvelle("renard_roux")
	P.etat_heros("lys").creature = C.nouvelle("rainette")


func _derouler() -> void:
	_equipe()
	var lys_r := str(V.fiche("lys").rangee)
	var cr: Dictionary = P.creature("lys")
	# 1. Par défaut : la rangée du héros (comportement d'avant).
	verifier("Sans choix, la créature suit son héros (%s)" % lys_r, C.rangee(cr, lys_r) == lys_r and not C.rangee_choisie(cr))
	# 2. Le choix est dans l'état de la créature.
	var autre := "avant" if lys_r == "arriere" else "arriere"
	cr["rangee"] = autre
	verifier("Choix « %s » : la créature prend cette rangée, plus celle du héros" % autre, C.rangee(cr, lys_r) == autre and C.rangee_choisie(cr))
	verifier("Une valeur inconnue est ignorée (retour à la rangée du héros)", C.rangee({"rangee": "milieu"}, lys_r) == lys_r)
	# 3. Gardé dans la sauvegarde : la créature est dans l'état du héros, écrit tel quel (Partie.sauver › « heros »).
	var relu = JSON.parse_string(JSON.stringify({"heros": P.heros}))
	var cr_relue: Dictionary = relu.heros.lys.creature
	verifier("Sauvegarde : le champ « rangee » de la créature est écrit et relu", str(cr_relue.get("rangee", "")) == autre)
	# 4. Ancienne sauvegarde, sans le champ : elle suit son héros.
	var ancienne: Dictionary = cr_relue.duplicate(true)
	ancienne.erase("rangee")
	verifier("Ancienne sauvegarde (sans le champ) : la créature suit son héros", C.rangee(ancienne, lys_r) == lys_r)
	# 5. Le menu : texte et ligne de formation pour la créature.
	var M = load("res://scripts/menu/menu_equipe.gd")
	verifier("Le texte du héros ne dit plus « Ta créature te suit »", not M.texte_formation("avant").contains("te suit") and not M.texte_formation("arriere").contains("te suit"))
	verifier("Le texte de la créature parle d'elle (l'atteignent / elle protège)", M.texte_formation("arriere", true).contains("l'atteignent") and M.texte_formation("avant", true).contains("elle protège"))
	var m = M.new()
	m.selection_depart = "creature_lys"
	root.add_child(m)
	for i in 4:
		await process_frame
	var bts: Array = m._portrait.find_children("*", "Button", true, false).filter(func(b): return str(b.get_meta("cle", "")).begins_with("formation_creature_"))
	verifier("Fiche de la créature liée : deux boutons Rangée avant / Rangée arrière", bts.size() == 2, str(bts.size()))
	var choisi: Array = bts.filter(func(b): return str(b.get_meta("cle", "")) == "formation_creature_" + autre)
	if choisi.size() == 1:
		var tip = choisi[0]._make_custom_tooltip("")
		verifier("Le bouton a une infobulle avec l'effet", tip != null)
		if tip:
			tip.free()
	m.queue_free()
	await process_frame
	# Le bouton du menu écrit bien dans l'état de la créature.
	cr.erase("rangee")
	m = M.new()
	m.selection_depart = "creature_lys"
	root.add_child(m)
	for i in 4:
		await process_frame
	for b in m._portrait.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "formation_creature_" + autre:
			b.pressed.emit()
	await process_frame
	verifier("Bouton du menu : le choix va dans l'état de la créature (sauvegardé)", str(P.creature("lys").get("rangee", "")) == autre, str(P.creature("lys")))
	for x in root.get_children():
		if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
			x.queue_free()
	await process_frame
	# 6. En combat : la créature se place dans sa rangée.
	P.combat_groupe = "sangliers_sauvages"
	var arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	for i in 6:
		await process_frame
	var c_lys = null
	var c_aren = null
	var h_lys = null
	for x in arene.combattants:
		if x.creature and str(x.maitre) == "lys":
			c_lys = x
		elif x.creature and str(x.maitre) == "aren":
			c_aren = x
		elif not x.creature and str(x.id) == "lys":
			h_lys = x
	verifier("Combat : la créature de Lys est dans sa rangée choisie (%s)" % autre, c_lys != null and str(c_lys.rangee) == autre, str(c_lys.rangee) if c_lys else "absente")
	verifier("Combat : Lys reste dans sa propre rangée (%s)" % lys_r, h_lys != null and str(h_lys.rangee) == lys_r, str(h_lys.rangee) if h_lys else "absent")
	verifier("Combat : la créature d'Aren, sans choix, suit son héros", c_aren != null and str(c_aren.rangee) == str(V.fiche("aren").rangee), str(c_aren.rangee) if c_aren else "absente")
	# 7. Relais : une créature portée qui entre prend sa propre rangée.
	var portee: Dictionary = C.nouvelle("chouette_effraie")
	var r_aren := str(V.fiche("aren").rangee)
	var r_portee := "avant" if r_aren == "arriere" else "arriere"
	portee["rangee"] = r_portee
	P.portees = [portee]
	if c_aren:
		arene._relais(c_aren, 0)
		await process_frame
		var entree = null
		for x in arene.combattants:
			if x.creature and str(x.maitre) == "aren":
				entree = x
		verifier("Relais : la portée entre dans sa rangée choisie (%s)" % r_portee, entree != null and str(entree.rangee) == r_portee, str(entree.rangee) if entree else "absente")
	# Relais sans choix : la rangée du héros qu'elle rejoint.
	var portee2: Dictionary = C.nouvelle("rainette")
	P.portees = [portee2]
	var c_aren2 = null
	for x in arene.combattants:
		if x.creature and str(x.maitre) == "aren":
			c_aren2 = x
	if c_aren2:
		arene._relais(c_aren2, 0)
		await process_frame
		var entree2 = null
		for x in arene.combattants:
			if x.creature and str(x.maitre) == "aren":
				entree2 = x
		verifier("Relais sans choix : la portée prend la rangée de son nouveau héros (%s)" % r_aren, entree2 != null and str(entree2.rangee) == r_aren, str(entree2.rangee) if entree2 else "absente")
	arene.queue_free()
	P.simulation = false
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
