extends RefCounted
## Courbe de l'argent (SUIVI P-16), le calcul : étage par étage (1 à 7), les éclats qu'on peut gagner
## (combats du chemin principal, coffres et élites des tronçons, zones sauvages, bêtes de chasse, revente du
## butin et des objets trouvés) contre les prix de la boutique et de la forge de cet étage.
## Utilisé par tests/outil_courbe_argent.gd (rapport complet) et tests/test_outils_rapports.gd (vérification).
## Rien n'est écrit dans la partie : Partie.simulation, sans_sauvegarde, emplacement 9.
##
## Hypothèses (écrites aussi en tête du rapport) :
## - combats : le chemin principal du simulateur d'équilibrage, un héros seul (mode solo de la démo), au niveau
##   prévu par le simulateur ; éclats = 3 × niveau de chaque ennemi vaincu (arene.gd › _experience) ;
## - butin des combats : chance de pièce par ennemi (donnees/butin.json), revendue au prix de la boutique
##   (25 %, Boutique.prix_revente) ; valeur moyenne des pièces communes de l'étage × prix de la rareté ;
## - coffres et élites : chaque appel _coffre / _elite des scripts des tronçons, compté une fois par id
##   (les variantes d'un même coffre selon l'histoire ne sont pas additionnées) ; objets comptés à la revente ;
## - zones sauvages (donnees/zones_sauvages.json) et bêtes de chasse (donnees/chasses.json) : leurs récompenses ;
## - prix : boutique de l'étage (pièces d'équipement : moins chère, médiane, plus chère ; un Baume) et
##   forge (+1 sur une pièce de prix médian, Artisanat.cout_forge).

const ETAGES := 7
## Le chemin principal, repris du simulateur d'équilibrage : [groupe, niveau du héros].
const CHEMIN := [["renard_sauvage", 1], ["sangliers_sauvages", 2], ["patrouille_imperiale", 2], ["garde_poste", 3],
	["sergent_dabrel", 4], ["montee_palier_1", 4], ["montee_palier_2", 5], ["montee_palier_3", 5], ["mere_racine", 6],
	["eclaireurs_bassins", 7], ["camp_ecluse", 8], ["eveille_rives", 8], ["assaut_mareuil", 9], ["ondoire", 10],
	["garnison_carreau", 11], ["eveille_carreau", 11], ["ronde_galeries", 11], ["contremaitre_varn", 12], ["eveille_galeries", 12], ["revolte_caves", 12], ["sorin", 13], ["le_mur", 13],
	["patrouille_forges", 14], ["eveille_forges", 14], ["garde_coulees", 14], ["capitaine_coulees", 15], ["eveille_coulees", 15], ["fosse_manche_1", 15], ["fosse_sorin", 15], ["fosse_finale", 16], ["fosse_molosse", 16],
	["matelots_quai", 17], ["barge_hald", 17], ["eveille_veilleurs", 17], ["archivistes", 18], ["eveille_archive", 18], ["haute_aile", 19],
	["gardes_passerelles", 20], ["automates", 20], ["eveille_station", 21], ["garnison_pompes", 21], ["coeur_orage", 22],
	["gardes_faite", 23], ["dompteurs_faite", 23], ["eveille_faite", 23], ["garnison_qg", 24], ["ainee", 24], ["faite_sorin", 24], ["legate_morne", 25]]
## Dernier combat de chaque étage (son gardien, ou le combat final au 7e).
const FIN_ETAGE := ["mere_racine", "ondoire", "le_mur", "fosse_molosse", "haute_aile", "coeur_orage", "legate_morne"]
## Boutique principale de chaque étage (où le jeu ouvre Boutique.ouvrir dans les scripts des zones).
const BOUTIQUE := ["pernelle", "mareuil", "caves", "forges", "vents", "station", "faite"]

var P
var Et


func _init() -> void:
	P = load("res://scripts/systeme/partie.gd")
	Et = load("res://scripts/monde/etages.gd")


## L'étage (1 à 7) de chaque groupe du chemin.
static func etages_du_chemin() -> Dictionary:
	var r := {}
	var e := 1
	for c in CHEMIN:
		r[c[0]] = e
		if c[0] in FIN_ETAGE:
			e += 1
	return r


## Calcule toutes les lignes (une par étage). « un_par_etage » : un seul combat joué par étage (test rapide).
func calculer(arbre: SceneTree, un_par_etage := false) -> Array:
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.simulation = true
	P.mode_solo = "seul"
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	load("res://scripts/combat/elements.gd").charger()
	var lignes: Array = []
	for n in range(1, ETAGES + 1):
		lignes.append({"etage": n, "combats": 0, "eclats_combats": 0, "butin_combats": 0, "eclats_coffres": 0, "objets_coffres": 0,
			"eclats_sauvages": 0, "objets_sauvages": 0, "eclats_chasses": 0, "objets_chasses": 0})
	await _combats(arbre, lignes, un_par_etage)
	_coffres(lignes)
	_sauvages_et_chasses(lignes)
	_prix(lignes)
	for l in lignes:
		l.total = int(l.eclats_combats + l.butin_combats + l.eclats_coffres + l.objets_coffres + l.eclats_sauvages + l.objets_sauvages + l.eclats_chasses + l.objets_chasses)
	var cumul := 0
	for l in lignes:
		cumul += int(l.total)
		l.cumul = cumul
	return lignes


func _combats(arbre: SceneTree, lignes: Array, un_par_etage: bool) -> void:
	var V = load("res://scripts/systeme/voies.gd")
	var Butin = load("res://scripts/systeme/butin.gd")
	var Boutique = load("res://scripts/systeme/boutique.gd")
	var D = load("res://scripts/systeme/donnees.gd")
	var sources: Dictionary = D.valeur("butin", "sources", {})
	var raretes: Dictionary = D.valeur("butin", "raretes", {})
	var et := etages_du_chemin()
	var vus := {}
	for c in CHEMIN:
		var n: int = et[c[0]]
		if un_par_etage and vus.has(n):
			continue
		vus[n] = true
		P.reinitialiser()
		P.simulation = true
		P.mode_solo = "seul"
		P.equipe = ["kael"]
		V.etat("kael").niveau = int(c[1])
		P.combat_groupe = str(c[0])
		P.combat_graine = 1
		var arene = load("res://scenes/combat/arene.tscn").instantiate()
		arbre.root.add_child(arene)
		for i in 6:
			await arbre.process_frame
		var l: Dictionary = lignes[n - 1]
		l.combats += 1
		# Valeur moyenne d'une pièce commune de l'étage, revendue.
		var base_prix := 0.0
		var bases: Array = Butin.bases(n)
		for b in bases:
			base_prix += float(D.entree("objets", "objets", str(b)).get("prix", 0))
		base_prix = base_prix / maxf(1.0, bases.size())
		for x in arene.combattants:
			if x.camp != "ennemis":
				continue
			l.eclats_combats += 3 * int(x.niveau)
			var src := "gardien" if not x.gardien.is_empty() else ("elite" if x.get("elite") else "ennemi")
			var s: Dictionary = sources.get(src, {})
			var attendu := 0.0
			var tot := 0.0
			for r in s.get("raretes", {}):
				tot += float(s.raretes[r])
			for r in s.get("raretes", {}):
				attendu += float(s.raretes[r]) / maxf(1.0, tot) * base_prix * float(raretes.get(r, {}).get("prix", 1.0))
			l.butin_combats += int(round(float(s.get("chance", 0)) / 100.0 * attendu * Boutique.part_revente()))
		arene.queue_free()
		await arbre.process_frame


## Revente d'un objet (25 %), 0 pour les éclats et les objets inconnus.
static func _revente(id: String, qte: int) -> int:
	var D = load("res://scripts/systeme/donnees.gd")
	var Boutique = load("res://scripts/systeme/boutique.gd")
	return int(floor(float(D.entree("objets", "objets", id).get("prix", 0)) * Boutique.part_revente())) * qte


func _coffres(lignes: Array) -> void:
	var re := RegEx.create_from_string("_(coffre|elite)\\(\"([^\"]+)\"[^{]*(\\{[^}]*\\})")
	for n in range(1, ETAGES + 1):
		var vus := {}
		for t in Et.troncons("etage_%d" % n):
			var scene := FileAccess.get_file_as_string(str(t.get("scene", "")))
			var m := RegEx.create_from_string("path=\"(res://scripts/monde/zones/[^\"]+\\.gd)\"").search(scene)
			if m == null:
				continue
			var code := FileAccess.get_file_as_string(m.get_string(1))
			for r in re.search_all(code):
				var id := r.get_string(2)
				if vus.has(id):
					continue
				var contenu = JSON.parse_string(r.get_string(3))
				if not contenu is Dictionary:
					continue
				vus[id] = true
				for k in contenu:
					if k == "eclats":
						lignes[n - 1].eclats_coffres += int(contenu[k])
					else:
						lignes[n - 1].objets_coffres += _revente(str(k), int(contenu[k]))


func _sauvages_et_chasses(lignes: Array) -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var zones: Dictionary = D.table("zones_sauvages", "zones")
	for cle in zones:
		var n := int(str(cle).get_slice("/", 0).trim_prefix("etage_"))
		if n < 1 or n > ETAGES:
			continue
		for r in zones[cle].get("recompenses", []):
			for k in r:
				if k == "eclats":
					lignes[n - 1].eclats_sauvages += int(r[k])
				else:
					lignes[n - 1].objets_sauvages += _revente(str(k), int(r[k]))
	var chasses: Dictionary = D.valeur("chasses", "chasses", {})
	for id in chasses:
		var n := int(str(chasses[id].get("etage", "")).trim_prefix("etage_"))
		if n < 1 or n > ETAGES:
			continue
		var r: Dictionary = chasses[id].get("recompense", {})
		for k in r:
			if k == "eclats":
				lignes[n - 1].eclats_chasses += int(r[k])
			else:
				lignes[n - 1].objets_chasses += _revente(str(k), int(r[k]))


func _prix(lignes: Array) -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var A = load("res://scripts/systeme/artisanat.gd")
	for n in range(1, ETAGES + 1):
		var l: Dictionary = lignes[n - 1]
		var b: Dictionary = D.entree("boutiques", "boutiques", BOUTIQUE[n - 1])
		l.boutique = str(b.get("nom", BOUTIQUE[n - 1]))
		var prix: Array = []
		var med_id := ""
		for o in b.get("objets", []):
			var ob: Dictionary = D.entree("objets", "objets", str(o))
			if ob.get("equipement", {}).is_empty():
				continue
			prix.append([int(ob.get("prix", 0)), str(o)])
		prix.sort_custom(func(a, c): return a[0] < c[0])
		l.prix_min = prix[0][0] if not prix.is_empty() else 0
		l.prix_max = prix[-1][0] if not prix.is_empty() else 0
		l.prix_median = prix[prix.size() / 2][0] if not prix.is_empty() else 0
		med_id = prix[prix.size() / 2][1] if not prix.is_empty() else ""
		l.pieces = prix.size()
		l.baume = int(D.entree("objets", "objets", "baume").get("prix", 0))
		l.forge = int(A.cout_forge(med_id).get("eclats", 0)) if med_id != "" else 0


## Écrit courbe_argent.csv et courbe_argent.md dans « dossier ». Rend les deux chemins.
static func ecrire(lignes: Array, dossier: String) -> Array:
	DirAccess.make_dir_recursive_absolute(dossier)
	var cols := ["etage", "combats", "eclats_combats", "butin_combats", "eclats_coffres", "objets_coffres", "eclats_sauvages", "objets_sauvages",
		"eclats_chasses", "objets_chasses", "total", "cumul", "boutique", "pieces", "prix_min", "prix_median", "prix_max", "baume", "forge"]
	var csv := ";".join(cols) + "\n"
	for l in lignes:
		csv += ";".join(cols.map(func(c): return str(l.get(c, "")))) + "\n"
	var f := FileAccess.open(dossier.path_join("courbe_argent.csv"), FileAccess.WRITE)
	f.store_string(csv)
	f.close()
	var md := "# Courbe de l'argent, étage par étage (SUIVI P-16)\n\n"
	md += "Éclats qu'on peut gagner sur chaque étage contre ce que coûtent la boutique et la forge de cet étage. Calculé sur les données du jeu, héros seul (mode solo de la démo) au niveau du simulateur d'équilibrage.\n\n"
	md += "| Étage | Combats (éclats) | Butin des combats (revente) | Coffres et élites (éclats + revente) | Zones sauvages | Chasses | **Total de l'étage** | Cumul | Boutique | Pièce : min / médiane / max | Forge +1 (pièce médiane) | Baume |\n"
	md += "|---|---|---|---|---|---|---|---|---|---|---|---|\n"
	for l in lignes:
		md += "| %d | %d (%d combats) | %d | %d + %d | %d + %d | %d + %d | **%d** | %d | %s | %d / %d / %d | %d | %d |\n" % [l.etage, l.eclats_combats, l.combats, l.butin_combats,
			l.eclats_coffres, l.objets_coffres, l.eclats_sauvages, l.objets_sauvages, l.eclats_chasses, l.objets_chasses, l.total, l.cumul,
			l.get("boutique", ""), l.get("prix_min", 0), l.get("prix_median", 0), l.get("prix_max", 0), l.get("forge", 0), l.get("baume", 0)]
	md += "\nLecture : « Total de l'étage » contre « médiane » dit combien de pièces moyennes de la boutique l'étage permet d'acheter s'il dépense tout.\n"
	md += "\n| Étage | Pièces médianes achetables avec le total de l'étage |\n|---|---|\n"
	for l in lignes:
		md += "| %d | %s |\n" % [l.etage, str(snappedf(float(l.total) / maxf(1.0, float(l.get("prix_median", 0))), 0.1)).replace(".", ",")]
	md += "\nHypothèses : combats du chemin principal (pas les rencontres répétées), 3 éclats × niveau par ennemi ; butin = chance de pièce × valeur moyenne de la pièce commune de l'étage × prix de la rareté, revendu à 25 % ; coffres et élites comptés une fois par coffre (pas les variantes de l'histoire) ; objets trouvés comptés à leur prix de revente.\n"
	f = FileAccess.open(dossier.path_join("courbe_argent.md"), FileAccess.WRITE)
	f.store_string(md)
	f.close()
	return [dossier.path_join("courbe_argent.csv"), dossier.path_join("courbe_argent.md")]
