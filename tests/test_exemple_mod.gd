## L'exemple de mod du dépôt charge proprement (SUIVI P-100, audit AU-14 et AU-26 du 01/12).
## exemples_mods/exemple_equilibrage est fusionné aux données du jeu comme un vrai mod (sans rien copier
## sur le disque), puis on vérifie : aucune clé inconnue, chaque compétence et chaque ennemi cités
## existent, et le nouvel ennemi a tous les champs qu'ont les ennemis du jeu (niveau, volonté…).
## Vérifie aussi le bilan de tests/parcours_tour.gd : un parcours sans l'étage 7 n'attend pas l'écran de fin.
## Lancer : godot --headless --path . -s tests/test_exemple_mod.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

const MOD := "res://exemples_mods/exemple_equilibrage"
const CLES_MOD := ["nom", "version", "auteur", "description", "priorite", "actif"]
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	D.recharger()
	var base_combattants: Dictionary = D.table("combattants", "combattants").duplicate(true)
	var base_competences: Dictionary = D.table("competences", "competences").duplicate(true)
	var base_groupes: Dictionary = D.table("groupes", "groupes").duplicate(true)
	# Clés connues : celles que les données du jeu emploient déjà.
	var cles_comb := _cles(base_combattants)
	var cles_comp := _cles(base_competences)
	var cles_effet := {}
	for c in base_competences.values():
		for e in c.get("effets", []):
			for k in e:
				cles_effet[k] = true
	var cles_groupe := _cles(base_groupes)
	# Champs que tous les ennemis du jeu ont.
	var requis := {}
	var premier := true
	for c in base_combattants.values():
		if c.get("camp", "") != "ennemis":
			continue
		if premier:
			for k in c:
				requis[k] = true
			premier = false
		else:
			for k in requis.keys():
				if not c.has(k):
					requis.erase(k)

	var info = JSON.parse_string(FileAccess.get_file_as_string(MOD.path_join("mod.json")))
	verifier("mod.json se lit", info is Dictionary)
	var inconnues: Array = []
	if info is Dictionary:
		inconnues = info.keys().filter(func(k): return not k in CLES_MOD)
	verifier("mod.json : aucune clé inconnue", inconnues.is_empty(), str(inconnues))

	var lus := {}
	for f in ["combattants", "competences", "groupes"]:
		var contenu = JSON.parse_string(FileAccess.get_file_as_string(MOD.path_join("donnees/%s.json" % f)))
		verifier("donnees/%s.json se lit" % f, contenu is Dictionary)
		lus[f] = contenu if contenu is Dictionary else {}
	# Fusion comme un vrai mod.
	D._lire_dossier(MOD.path_join("donnees"), {"id": "exemple_equilibrage", "nom": "Exemple", "dossier": MOD})
	var combattants: Dictionary = D.table("combattants", "combattants")
	var competences: Dictionary = D.table("competences", "competences")
	var groupes: Dictionary = D.table("groupes", "groupes")

	var mauvaises: Array = []
	for id in lus.competences.get("competences", {}):
		for k in lus.competences.competences[id]:
			if not cles_comp.has(k):
				mauvaises.append("%s.%s" % [id, k])
		for e in lus.competences.competences[id].get("effets", []):
			for k in e:
				if not cles_effet.has(k):
					mauvaises.append("%s.effets.%s" % [id, k])
	verifier("Compétences du mod : aucune clé inconnue", mauvaises.is_empty(), str(mauvaises))
	verifier("La compétence Racines existe une fois le mod chargé", competences.has("racines"))
	verifier("Taille ardente est renforcée (puissance 1,6)", is_equal_approx(float(competences.get("taille_ardente", {}).get("puissance", 0.0)), 1.6))

	mauvaises = []
	var absentes: Array = []
	for id in lus.combattants.get("combattants", {}):
		var c: Dictionary = lus.combattants.combattants[id]
		for k in c:
			if not cles_comb.has(k):
				mauvaises.append("%s.%s" % [id, k])
		for comp in combattants[id].get("competences", []):
			if not competences.has(comp):
				absentes.append("%s → %s" % [id, comp])
	verifier("Combattants du mod : aucune clé inconnue", mauvaises.is_empty(), str(mauvaises))
	verifier("Chaque compétence citée existe", absentes.is_empty(), str(absentes))
	var ronce: Dictionary = combattants.get("sanglier_ronce", {})
	var manquants := requis.keys().filter(func(k): return not ronce.has(k))
	verifier("Sanglier ronce a tous les champs d'un ennemi du jeu (niveau, volonté…)", not ronce.is_empty() and manquants.is_empty(), str(manquants))
	verifier("Sena garde ses compétences de départ et gagne Racines",
		combattants.get("sena", {}).get("competences", []).has("racines")
		and base_combattants.get("sena", {}).get("competences", []).all(func(x): return x in combattants.sena.competences))

	mauvaises = []
	absentes = []
	for id in lus.groupes.get("groupes", {}):
		for k in lus.groupes.groupes[id]:
			if not cles_groupe.has(k):
				mauvaises.append("%s.%s" % [id, k])
		for e in groupes[id].get("ennemis", []):
			if not combattants.has(e):
				absentes.append("%s → %s" % [id, e])
	verifier("Groupes du mod : aucune clé inconnue", mauvaises.is_empty(), str(mauvaises))
	verifier("Chaque ennemi des groupes existe", absentes.is_empty(), str(absentes))
	D.recharger()  # on rend les données du jeu telles quelles

	# Bilan du parcours automatisé (AU-26).
	var Pa = load("res://tests/parcours_tour.gd")
	verifier("Parcours complet : l'écran de fin est attendu", Pa.fin_attendue(""))
	verifier("Parcours « 1 » : pas d'écran de fin attendu", not Pa.fin_attendue("1"))
	verifier("Parcours « 6,7 » : écran de fin attendu", Pa.fin_attendue("6,7"))
	verifier("Parcours « 1 » réussi sans écran de fin : OK", Pa.resultat(0, 0, false, false))
	verifier("Parcours complet sans écran de fin : ÉCHEC", not Pa.resultat(0, 0, true, false))
	verifier("Un blocage reste un ÉCHEC", not Pa.resultat(1, 0, false, false))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func _cles(table: Dictionary) -> Dictionary:
	var r := {}
	for v in table.values():
		if v is Dictionary:
			for k in v:
				r[k] = true
	return r


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
