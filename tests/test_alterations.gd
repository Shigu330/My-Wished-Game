## Altérations (buffs, débuffs, statuts) affichées en icônes + chiffre, lexique du Codex,
## icônes des repères (minicarte, boussole) et icônes des stats.
## Lancer : godot --headless --path . -s tests/test_alterations.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	var A = load("res://scripts/interface/alterations.gd")
	var R = load("res://scripts/interface/reperes.gd")
	var C = load("res://scripts/combat/combattant.gd")
	D.assurer()
	var icones: Dictionary = D.table("icones", "icones")
	var fiches: Dictionary = D.table("alterations", "alterations")

	# Données : chaque effet que le combat peut poser a sa fiche et une icône qui existe.
	var attendues: Array = C.NOMS_STATS.keys() + ["brulure", "poison", "saignement", "regen", "nourri", "charge", "blessure", "ebranle", "panique"]
	var sans: PackedStringArray = []
	for k in attendues:
		if not fiches.has(k):
			sans.append(str(k))
	verifier("Chaque effet du combat a sa fiche dans alterations.json", sans.is_empty(), ", ".join(sans))
	var mauvaises: PackedStringArray = []
	for k in fiches:
		var ic := str(fiches[k].get("icone", ""))
		if ic != "element" and not icones.has(ic):
			mauvaises.append("%s → %s" % [k, ic])
		for champ in ["nom", "nature", "effet", "cumul", "chiffre"]:
			if str(fiches[k].get(champ, "")) == "":
				mauvaises.append("%s sans « %s »" % [k, champ])
	verifier("Chaque fiche est complète (nom, nature, effet chiffré, cumul, chiffre) et son icône existe", mauvaises.is_empty(), ", ".join(mauvaises))
	var licences: PackedStringArray = []
	for k in icones:
		var i: Dictionary = icones[k]
		if not str(i.get("licence", "")) in ["CC BY 3.0", "CC0"] or str(i.get("auteur", "")) == "" or not str(i.get("svg", "")).contains('"C"'):
			licences.append(str(k))
	verifier("Chaque icône a un auteur, une licence claire (CC BY 3.0 ou CC0) et une couleur à remplacer", licences.is_empty(), ", ".join(licences))
	var credits := FileAccess.get_file_as_string("res://donnees/credits.json")
	verifier("game-icons.net et ses auteurs sont crédités", credits.contains("game-icons.net") and credits.contains("Lorc") and credits.contains("Delapouite"))

	# Regroupement : une icône par altération.
	var e_atq1 := {"id": "cri", "stat": "attaque", "valeur": 0.3, "tours": 3}
	var e_atq2 := {"id": "tonique", "stat": "attaque", "valeur": 0.2, "tours": 2}
	var e_atq_m := {"id": "brise", "stat": "attaque", "valeur": -0.2, "tours": 1}
	var g: Array = A.groupes([e_atq1, e_atq2, e_atq_m])
	verifier("Deux bonus d'ATQ font une seule icône, le malus une autre", g.size() == 2 and g[0].effets.size() == 2, str(g.size()))
	verifier("Le chiffre d'un groupe est la plus longue durée restante", A.chiffre(g[0]) == "3", A.chiffre(g[0]))
	verifier("L'infobulle d'un groupe donne le total (+50 %)", A.infobulle(g[0]).contains("+50 %"), A.infobulle(g[0]))
	verifier("Bonus : flèche montante ; malus : descendante", A.sens(e_atq1) == 1 and A.sens(e_atq_m) == -1)
	var g_b: Array = A.groupes([{"id": "egide", "stat": "bouclier", "valeur": 48.0, "tours": 3}])
	verifier("Le chiffre d'un bouclier est ses PV restants", A.chiffre(g_b[0]) == "48", A.chiffre(g_b[0]))
	var g_c: Array = A.groupes([{"id": "charge", "stat": "charge", "valeur": 0.0, "tours": 3, "cumul": 40, "seuil": 120, "nom_element": "Feu"}])
	verifier("Le chiffre d'une charge est ce qui manque pour la briser", A.chiffre(g_c[0]) == "80", A.chiffre(g_c[0]))
	verifier("Une charge prend la couleur de son élément", A.couleur(g_c[0].effets[0]).is_equal_approx(load("res://scripts/combat/elements.gd").couleur("feu")))
	var g_d: Array = A.groupes([{"id": "defendre", "stat": "defense", "valeur": 0.5, "tours": 1, "jusqu_au_tour": true}, {"id": "pano", "stat": "regen", "valeur": 0.02, "tours": 99}])
	verifier("Pas de chiffre pour « jusqu'à son tour » ni « tout le combat »", A.chiffre(g_d[0]) == "" and A.chiffre(g_d[1]) == "")
	verifier("Poison, saignement et brûlure ont chacun leur icône", A.cle({"id": "poison", "stat": "brulure"}) == "poison"
		and A.cle({"stat": "brulure", "saignement": true}) == "saignement" and A.cle({"stat": "brulure"}) == "brulure")
	var g_m: Array = A.groupes([], "panique")
	verifier("L'état du Moral (Panique) a son icône", g_m.size() == 1 and str(g_m[0].cle) == "panique")
	verifier("La signature change quand un tour passe", A.signature([e_atq1]) != A.signature([{"id": "cri", "stat": "attaque", "valeur": 0.3, "tours": 2}]))

	# Rendu : chaque icône se dessine.
	var rates: PackedStringArray = []
	for k in A.cles_lexique():
		if A.texture_effet(A.exemple(str(k)), 32) == null:
			rates.append(str(k))
	verifier("Chaque altération du lexique a une icône qui se dessine", rates.is_empty(), ", ".join(rates))
	var stats_sans: PackedStringArray = []
	for s in C.ORDRE_STATS:
		if A.glyphe(str(A.fiche(s).get("icone", "")), 32, Color.WHITE) == null:
			stats_sans.append(s)
	verifier("Chaque stat de la fiche a son icône", stats_sans.is_empty(), ", ".join(stats_sans))
	var case_c: Control = A.case(g[0], 26)
	verifier("Une case montre le chiffre et « ×2 »", case_c.get_child_count() == 2 and (case_c.get_child(0) as Label).text == "3" and (case_c.get_child(1) as Label).text == "×2")
	case_c.free()
	verifier("Le lexique a une fiche chiffrée pour l'ATQ", A.fiche_lexique("attaque").contains("Cumul"))

	# Repères.
	var mal: PackedStringArray = []
	for t in D.valeur("reperes", "types", {}).values():
		if not icones.has(str(t)):
			mal.append(str(t))
	for m in D.valeur("reperes", "mots", []):
		if not icones.has(str(m[1])):
			mal.append(str(m[1]))
	verifier("Chaque icône de repère existe", mal.is_empty(), ", ".join(mal))
	verifier("Un coffre a l'icône de coffre", R.icone({"type": "lieu", "texte": "Coffre (carte du sergent)"}) == "locked-chest")
	verifier("Un palier a l'icône d'escalier", R.icone({"type": "passage", "texte": "Palier"}) == "stairs")
	verifier("Une bête sauvage et un soldat n'ont pas la même icône", R.icone({"type": "ennemi", "sauvage": true}) != R.icone({"type": "ennemi"}))
	verifier("Un passage fermé est grisé", R.genre({"type": "passage", "ouvert": false}) == "passage_ferme")
	verifier("Une pastille de repère se dessine", R.texture({"type": "pnj", "texte": "Pernelle"}, 32) != null)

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
