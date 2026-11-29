extends RefCounted
## Butin aléatoire (Voies et arsenal › Butin) d'après donnees/butin.json, en vrais pourcentages.
## Une pièce trouvée est une copie d'une pièce Commune du niveau de l'étage, montée à la rareté tirée :
## un nouvel objet « base~rareté~n », gardé dans Partie.drapeaux.butin_objets et réinscrit au chargement.
## Persévérance : chaque combat sans objet ajoute des points à la chance du suivant (Partie.drapeaux.perseverance).

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

const NOMS_SOURCES := {"ennemi": "ennemi", "elite": "élite", "gardien": "gardien"}


static func perseverance() -> int:
	return int(Partie.drapeaux.get("perseverance", 0))


## Chance d'objet par ennemi pour une source, Persévérance comprise.
static func chance(source: String, bonus := 0.0) -> float:
	var base := float(Donnees.valeur("butin", "sources", {}).get(source, {}).get("chance", 0))
	return minf(100.0, (base + (perseverance() if source == "ennemi" else 0)) * (1.0 + bonus))


static func nom_rarete(r: String) -> String:
	return str(Donnees.valeur("butin", "raretes", {}).get(r, {}).get("nom", r.capitalize()))


## Réinscrit les pièces trouvées dans la table des objets (après un chargement).
static func enregistrer_tous() -> void:
	var t: Dictionary = Partie.drapeaux.get("butin_objets", {})
	for id in t:
		Donnees.ajouter("objets", "objets", str(id), t[id])
	# Sauvegarde d'avant les Reliques : un gardien déjà vaincu donne la sienne au chargement.
	var par_sort := {"sort_mere_racine": "mere_racine", "sort_ondoire": "ondoire", "sort_mur": "le_mur", "sort_molosse": "molosse_de_braise",
		"sort_haute_aile": "haute_aile", "sort_coeur_orage": "coeur_orage", "sort_ainee": "ainee"}
	var rel: Dictionary = Donnees.valeur("butin", "reliques", {})
	for drap in par_sort:
		var id_r := str(rel.get(par_sort[drap], ""))
		if Partie.drapeaux.has(drap) and id_r != "" and not Partie.drapeaux.get("relique_" + id_r, false):
			Partie.drapeaux["relique_" + id_r] = true
			Partie.ajouter_objet(id_r, 1)


static func _tirer_cle(table: Dictionary, rng: RandomNumberGenerator) -> String:
	var total := 0.0
	for k in table:
		total += float(table[k])
	var x := rng.randf() * total
	for k in table:
		x -= float(table[k])
		if x < 0.0:
			return str(k)
	return str(table.keys()[0]) if not table.is_empty() else "commun"


## Bases possibles à cet étage : pièces Communes, ni panoplie ni unique ni maudite, du bon niveau d'objet.
static func bases(etage: int) -> Array:
	var ne: Dictionary = Donnees.valeur("butin", "niveau_etage", {})
	var haut := int(ne.get("par_etage", 3)) * etage + int(ne.get("ecart_haut", 1))
	var bas := maxi(1, haut - int(ne.get("ecart_bas", 2)) - int(ne.get("ecart_haut", 1)))
	var l: Array = []
	var table := Donnees.table("objets", "objets")
	for id in table:
		var o: Dictionary = table[id]
		var eq: Dictionary = o.get("equipement", {})
		if eq.is_empty() or str(eq.get("rarete", "")) != "commun" or o.get("panoplie", false) or o.get("unique", false) \
				or o.get("maudit", false) or o.get("quete", false) or str(id).contains("~"):
			continue
		var n := int(eq.get("niveau", 1))
		if n >= bas and n <= haut:
			l.append(str(id))
	return l


## Crée la pièce : stats de base × mult de la rareté, affixes tirés pour son emplacement.
static func creer(base: String, rarete: String, rng: RandomNumberGenerator, origine := "Trouvée en combat") -> String:
	var o: Dictionary = Donnees.entree("objets", "objets", base).duplicate(true)
	var r: Dictionary = Donnees.valeur("butin", "raretes", {}).get(rarete, {})
	var eq: Dictionary = o.equipement
	eq.rarete = rarete
	var mult := float(r.get("mult", 1.0))
	var st: Dictionary = eq.get("stats", {})
	for k in st:
		st[k] = int(round(float(st[k]) * mult))
	var niveau := int(eq.get("niveau", 1))
	var em := str(eq.get("emplacement", ""))
	var permis: Array = []
	var aff_table: Dictionary = Donnees.valeur("artisanat", "affixes", {})
	for k in aff_table:
		if em in aff_table[k].get("emplacements", []):
			permis.append(str(k))
	var affixes := {}
	for i in int(r.get("affixes", 0)):
		if permis.is_empty():
			break
		var k: String = permis.pop_at(rng.randi_range(0, permis.size() - 1))
		var p := float(aff_table[k].get("plafond", 0.0)) * (0.3 + 0.7 * clampf(niveau / 50.0, 0.0, 1.0))
		var v := rng.randf_range(0.5, 1.0) * p
		affixes[k] = snappedf(v, 0.01) if k.ends_with("_pct") else float(maxi(1, int(round(v))))
	if not affixes.is_empty():
		eq.affixes = affixes
	o.prix = int(round(float(o.get("prix", 50)) * float(r.get("prix", 1.0))))
	o.nom = "%s (%s)" % [o.get("nom", base), nom_rarete(rarete)] if rarete != "commun" else str(o.get("nom", base))
	o.nom = str(o.nom).strip_edges()
	o.desc = str(o.get("desc", "")) + " %s (%s, %s)." % [origine, nom_rarete(rarete), r.get("metal", "")]
	o.butin = true
	if rarete == "commun":
		return base
	var t: Dictionary = Partie.drapeaux.get("butin_objets", {})
	var id := "%s~%s~%d" % [base, rarete, t.size() + 1]
	t[id] = o
	Partie.drapeaux["butin_objets"] = t
	Donnees.ajouter("objets", "objets", id, o)
	return id


## Numéro de l'étage d'une scène (étage ou tronçon ; 1 ailleurs : hameau, route, Montée…).
static func numero_etage(scene: String) -> int:
	var Etages = load("res://scripts/monde/etages.gd")
	var id := str(Etages.etage_de_scene(scene))
	if id == "":
		id = str(Etages.troncon_de_scene(scene).get("etage", ""))
	return maxi(1, int(id.get_slice("_", 1))) if id != "" else 1


## Stock tournant d'une boutique à cet étage (donnees/boutiques.json, « stock_etage » : {rareté: nombre}).
## Tiré au hasard à la première visite de l'étage, gardé dans Partie.drapeaux ; une pièce achetée sort du stock.
static func stock_etage(id_boutique: String, etage: int) -> Array:
	var b: Dictionary = Donnees.entree("boutiques", "boutiques", id_boutique)
	var regle: Dictionary = b.get("stock_etage", {})
	var cle := "stock_%s_%d" % [id_boutique, etage]
	# Stock meilleur sous condition (Bastien pardonné : des Rares et une Épique).
	var si: Dictionary = b.get("stock_si", {})
	if not si.is_empty() and str(Partie.drapeaux.get(str(si.get("drapeau", "")), "")) == str(si.get("valeur", "")):
		regle = si.get("stock_etage", regle)
		cle += "_si"
	if regle.is_empty():
		return []
	var stocks: Dictionary = Partie.drapeaux.get("stocks_boutiques", {})
	if not stocks.has(cle):
		var rng := RandomNumberGenerator.new()
		rng.randomize()
		var pool := bases(etage)
		var l: Array = []
		for rar in regle:
			for i in int(regle[rar]):
				if pool.is_empty():
					break
				l.append(creer(str(pool.pop_at(rng.randi_range(0, pool.size() - 1))), str(rar), rng, "Achetée à un marchand"))
		stocks[cle] = l
		Partie.drapeaux["stocks_boutiques"] = stocks
	return stocks[cle]


## Une pièce du stock tournant achetée : elle n'y est plus.
static func retirer_du_stock(id_boutique: String, etage: int, id_objet: String) -> void:
	var stocks: Dictionary = Partie.drapeaux.get("stocks_boutiques", {})
	for cle in ["stock_%s_%d" % [id_boutique, etage], "stock_%s_%d_si" % [id_boutique, etage]]:
		if stocks.has(cle):
			(stocks[cle] as Array).erase(id_objet)


## Tire le butin d'un combat gagné. ennemis : [{elite: bool, gardien: bool}, …].
## Rend {objets: [id], lignes: [texte], perseverance_avant, perseverance_apres}.
static func tirer(ennemis: Array, etage: int, rng: RandomNumberGenerator, bonus := 0.0) -> Dictionary:
	var res := {"objets": [], "jets": [], "perseverance_avant": perseverance()}
	var sources: Dictionary = Donnees.valeur("butin", "sources", {})
	var pool := bases(etage)
	for en in ennemis:
		var src := "gardien" if en.get("gardien", false) else ("elite" if en.get("elite", false) else "ennemi")
		var ch := chance(src, bonus)
		res.jets.append([src, ch])
		if pool.is_empty() or rng.randf() * 100.0 >= ch:
			continue
		var rar := _tirer_cle(sources.get(src, {}).get("raretes", {"commun": 1}), rng)
		var id := creer(str(pool[rng.randi_range(0, pool.size() - 1)]), rar, rng)
		Partie.ajouter_objet(id, 1)
		res.objets.append(id)
	if res.objets.is_empty():
		Partie.drapeaux["perseverance"] = perseverance() + int(Donnees.valeur("butin", "perseverance", 2))
	else:
		Partie.drapeaux["perseverance"] = 0
	res.perseverance_apres = perseverance()
	return res
