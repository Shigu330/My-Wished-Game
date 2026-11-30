extends RefCounted
## Artisanat (Voies et arsenal) : forge +1 à +10, remodelage, gravure d'élément, démontage, panoplies.
## Les chiffres viennent de donnees/artisanat.json. Rien ne peut échouer : chaque opération donne
## son coût et son résultat exact avant qu'on paie (le remodelage propose trois tirages et laisse garder l'ancien).
## L'état d'une pièce est gardé par identifiant d'objet dans Partie.artisanat :
## {forge: n, gravure: élément, affixe: clé remodelée, affixes: {clé: valeur}, remodelages: n}.
## Deux exemplaires du même objet partagent donc leur travail de forge (la démo n'en a jamais deux).

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")


static func regles(cle: String) -> Variant:
	return Donnees.valeur("artisanat", cle, {})


static func objet(id: String) -> Dictionary:
	return Donnees.entree("objets", "objets", id)


static func equipement(id: String) -> Dictionary:
	return objet(id).get("equipement", {})


static func etat(id: String) -> Dictionary:
	return Partie.artisanat.get(id, {})


static func _etat_rw(id: String) -> Dictionary:
	if not Partie.artisanat.has(id):
		Partie.artisanat[id] = {}
	return Partie.artisanat[id]


static func rarete(id: String) -> String:
	return str(equipement(id).get("rarete", "commun"))


static func prix_base(id: String) -> int:
	return maxi(int(objet(id).get("prix", 0)), int((regles("forge") as Dictionary).get("prix_minimum", 100)))


# --- Forge ---

static func niveau_forge(id: String) -> int:
	return int(etat(id).get("forge", 0))


## Niveau de forge maximal : celui de la rareté, plus la forge au-delà du rang une fois la tour terminée.
static func forge_max(id: String) -> int:
	return forge_max_rang(id) + (int(au_dela().get("niveaux", 0)) if au_dela_ouvert() else 0)


static func forge_max_rang(id: String) -> int:
	return int((regles("raretes") as Dictionary).get(rarete(id), {}).get("forge_max", 3))


static func au_dela() -> Dictionary:
	return (regles("forge") as Dictionary).get("au_dela", {})


## La forge au-delà du rang s'ouvre à la fin de la tour (une fin choisie).
static func au_dela_ouvert() -> bool:
	return not au_dela().is_empty() and Partie.drapeaux.has("fin_tour")


## Multiplicateur des stats de base d'une pièce forgée (+4 % par niveau, +2 % au-delà du rang).
static func mult_forge(id: String) -> float:
	return mult_pour(id, niveau_forge(id))


static func mult_pour(id: String, niveau: int) -> float:
	var base := mini(niveau, forge_max_rang(id))
	var plus := maxi(0, niveau - base)
	return 1.0 + float((regles("forge") as Dictionary).get("par_niveau", 0.04)) * base + float(au_dela().get("par_niveau", 0.02)) * plus


## Coût du prochain niveau : {eclats, materiaux: {id: n}, niveau}. Vide si la pièce est au maximum.
static func cout_forge(id: String) -> Dictionary:
	var k := niveau_forge(id) + 1
	if k > forge_max(id):
		return {}
	var f: Dictionary = regles("forge")
	var mats := {str(f.get("materiau", "poussiere_cristal")): k}
	if k >= int(f.get("rare_des", 6)):
		mats[str(f.get("materiau_rare", "cristal_pur"))] = 1
	var eclats := prix_base(id) * float(f.get("part_prix", 0.1)) * k
	var plus := k - forge_max_rang(id)
	if plus > 0:
		# Au-delà du rang : coût multiplié à chaque niveau, et des Cristaux purs en plus.
		var ad := au_dela()
		eclats *= pow(float(ad.get("mult_cout", 1.6)), plus)
		var rare := str(f.get("materiau_rare", "cristal_pur"))
		mats[rare] = int(mats.get(rare, 0)) + int(ad.get("cristaux_par_niveau", 1)) * plus
		return {"niveau": k, "eclats": int(round(eclats)), "materiaux": mats, "au_dela": true}
	return {"niveau": k, "eclats": int(round(eclats)), "materiaux": mats}


## Ce qui manque pour payer un coût : liste de textes, vide si tout y est.
static func manque(cout: Dictionary) -> PackedStringArray:
	var l: PackedStringArray = []
	if Partie.argent < int(cout.get("eclats", 0)):
		l.append("%d Éclats" % (int(cout.eclats) - Partie.argent))
	for m in cout.get("materiaux", {}):
		var n := int(cout.materiaux[m]) - int(Partie.inventaire.get(m, 0))
		if n > 0:
			l.append("%d × %s" % [n, objet(str(m)).get("nom", m)])
	return l


static func _payer(cout: Dictionary) -> void:
	Partie.ajouter_argent(-int(cout.get("eclats", 0)))
	for m in cout.get("materiaux", {}):
		Partie.ajouter_objet(str(m), -int(cout.materiaux[m]))


static func forger(id: String) -> bool:
	var c := cout_forge(id)
	if c.is_empty() or not manque(c).is_empty():
		return false
	_payer(c)
	_etat_rw(id)["forge"] = int(c.niveau)
	return true


# --- Affixes et remodelage ---

## Affixes en vigueur : ceux de l'objet, avec la valeur remodelée à la place de l'ancienne.
static func affixes(id: String) -> Dictionary:
	var a: Dictionary = (equipement(id).get("affixes", {}) as Dictionary).duplicate()
	var e := etat(id)
	if e.has("affixes"):
		var origine := str(e.get("affixe_origine", ""))
		if origine != "":
			a.erase(origine)
		for k in e.affixes:
			a[k] = e.affixes[k]
	return a


## Plafond d'un affixe au niveau de la pièce : plafond au niveau 50 × (0,3 + 0,7 × n ÷ 50).
static func plafond(cle: String, niveau: int) -> float:
	var p := float((regles("affixes") as Dictionary).get(cle, {}).get("plafond", 0.0))
	return p * (0.3 + 0.7 * clampf(niveau / 50.0, 0.0, 1.0))


## Qualité d'un tirage : où la valeur tombe entre 50 % et 100 % du plafond (0 à 100 %).
static func qualite(cle: String, valeur: float, niveau: int) -> int:
	var p := plafond(cle, niveau)
	if p <= 0.0:
		return 0
	return clampi(int(round((valeur / p - 0.5) / 0.5 * 100.0)), 0, 100)


static func cout_remodelage(id: String) -> Dictionary:
	var r: Dictionary = regles("remodelage")
	var n := int(etat(id).get("remodelages", 0))
	return {"eclats": int(round(prix_base(id) * float(r.get("part_prix", 0.2)) * pow(float(r.get("multiplicateur", 1.5)), n)))}


## Affixe qu'on peut remodeler : celui choisi la première fois, ensuite toujours le même.
static func affixe_remodelable(id: String) -> String:
	return str(etat(id).get("affixe", ""))


## Trois tirages pour l'affixe choisi : {cle, valeur, qualite}. Le même affixe ou un autre permis à cet emplacement.
static func tirer(id: String, cle_affixe: String, rng: RandomNumberGenerator) -> Array:
	var eq := equipement(id)
	var niveau := int(eq.get("niveau", 1))
	var em := str(eq.get("emplacement", ""))
	var permis: Array = []
	var table: Dictionary = regles("affixes")
	for k in table:
		if em in table[k].get("emplacements", []) and (k == cle_affixe or not affixes(id).has(k)):
			permis.append(k)
	if permis.is_empty():
		permis = [cle_affixe]
	var l: Array = []
	for i in int((regles("remodelage") as Dictionary).get("tirages", 3)):
		# Le premier tirage garde l'affixe ; les autres en changent une fois sur deux.
		var k := cle_affixe
		if (i > 0 and rng.randf() < 0.5) or not table.has(k):
			k = str(permis[rng.randi() % permis.size()])
		var p := plafond(k, niveau)
		var v := 0.0
		# Trois propositions différentes autant que possible (petites valeurs aux bas niveaux).
		for essai in 8:
			v = rng.randf_range(0.5, 1.0) * p
			v = snappedf(v, 0.01) if k.ends_with("_pct") else float(maxi(1, int(round(v))))
			if not l.any(func(x): return x.cle == k and is_equal_approx(float(x.valeur), v)):
				break
			if essai >= 3:
				k = str(permis[rng.randi() % permis.size()])
				p = plafond(k, niveau)
		l.append({"cle": k, "valeur": v, "qualite": qualite(k, v, niveau)})
	return l


## Paie le remodelage (avant de voir les tirages). Fixe l'affixe choisi la première fois.
static func payer_remodelage(id: String, cle_affixe: String) -> bool:
	var c := cout_remodelage(id)
	if not manque(c).is_empty():
		return false
	_payer(c)
	var e := _etat_rw(id)
	if not e.has("affixe"):
		e["affixe"] = cle_affixe
		e["affixe_origine"] = cle_affixe
	e["remodelages"] = int(e.get("remodelages", 0)) + 1
	return true


## Garde un tirage : il remplace l'affixe remodelable (qui devient la nouvelle clé).
static func garder(id: String, tirage: Dictionary) -> void:
	var e := _etat_rw(id)
	e["affixes"] = {str(tirage.cle): float(tirage.valeur)}
	e["affixe"] = str(tirage.cle)


# --- Gravure ---

static func gravure(id: String) -> String:
	return str(etat(id).get("gravure", ""))


static func noyau(element: String) -> String:
	return str((regles("gravure") as Dictionary).get("noyau", "noyau_%s")) % element


static func graver(id: String, element: String) -> bool:
	var n := noyau(element)
	if int(Partie.inventaire.get(n, 0)) <= 0 or str(equipement(id).get("emplacement", "")) != "arme":
		return false
	Partie.ajouter_objet(n, -1)
	_etat_rw(id)["gravure"] = element
	return true


# --- Démontage ---

static func poussiere(id: String) -> int:
	return int((regles("raretes") as Dictionary).get(rarete(id), {}).get("poussiere", 1))


## Démonte un exemplaire du sac : il disparaît, la Poussière de cristal arrive. Le travail de forge est perdu.
static func demonter(id: String) -> int:
	if int(Partie.inventaire.get(id, 0)) <= 0 or equipement(id).is_empty():
		return 0
	var n := poussiere(id)
	Partie.ajouter_objet(id, -1)
	if int(Partie.inventaire.get(id, 0)) <= 0:
		Partie.artisanat.erase(id)
	Partie.ajouter_objet(str((regles("forge") as Dictionary).get("materiau", "poussiere_cristal")), n)
	return n


# --- Panoplies ---

## Panoplies portées par un héros : [{id, fiche, nb}] (seulement celles d'au moins 2 pièces).
static func panoplies_portees(equipement_heros: Dictionary) -> Array:
	var compte := {}
	for em in equipement_heros:
		var p := str(objet(str(equipement_heros[em])).get("panoplie", ""))
		if p != "":
			compte[p] = int(compte.get(p, 0)) + 1
	var l: Array = []
	var table: Dictionary = regles("panoplies")
	for p in compte:
		if int(compte[p]) >= 2 and table.has(p):
			l.append({"id": p, "fiche": table[p], "nb": int(compte[p])})
	return l


## Effets de combat des panoplies à 4 pièces, posés au début du combat (durée : tout le combat).
static func effets_combat(equipement_heros: Dictionary) -> Dictionary:
	var r := {"effets": [], "element": "", "bouclier_pct": 0.0, "jauge": 0.0, "speciaux": {}}
	for p in panoplies_portees(equipement_heros):
		if int(p.nb) < 4:
			continue
		var q: Dictionary = p.fiche.get("quatre", {})
		var k := 0
		for e in q.get("effets", []):
			var eff: Dictionary = (e as Dictionary).duplicate()
			eff["id"] = "%s_%d" % [p.id, k]
			eff["tours"] = 999
			eff["panoplie"] = str(p.fiche.get("nom", p.id))
			r.effets.append(eff)
			k += 1
		if q.has("element"):
			r.element = str(q.element)
		r.bouclier_pct += float(q.get("bouclier_pct", 0.0))
		r.jauge += float(q.get("jauge", 0.0))
		# Effets spéciaux lus par l'arène (drains, faces Bon/Chaos…), comme ceux des passifs.
		for k2 in q.get("speciaux", {}):
			r.speciaux[k2] = float(r.speciaux.get(k2, 0.0)) + float(q.speciaux[k2])
	return r


# --- Recettes (consommables, sceaux, bijoux) ---

## Recettes connues : celles « base », et celles dont le parchemin est au sac.
static func recettes_connues() -> Array:
	var l: Array = []
	var table: Dictionary = regles("recettes")
	for k in table:
		var g := str(table[k].get("parchemin", "base"))
		if g == "base" or int(Partie.inventaire.get("parchemin_" + g, 0)) > 0:
			l.append(str(k))
	return l


static func recette(id: String) -> Dictionary:
	return (regles("recettes") as Dictionary).get(id, {})


## Quantité produite : doublée si un héros de l'équipe a l'Alchimiste en Voie principale.
static func quantite_recette(id: String) -> int:
	var q := int(recette(id).get("quantite", 1))
	var rr: Dictionary = regles("recettes_regles")
	var voie := str(rr.get("voie_double", "alchimiste"))
	for h in Partie.equipe:
		if str(Partie.etat_heros(str(h)).get("voie", "")) == voie:
			return q * int(rr.get("mult", 2))
	return q


static func cout_recette(id: String) -> Dictionary:
	return {"eclats": 0, "materiaux": recette(id).get("ingredients", {})}


static func fabriquer(id: String) -> int:
	var c := cout_recette(id)
	if recette(id).is_empty() or not manque(c).is_empty():
		return 0
	_payer(c)
	var q := quantite_recette(id)
	Partie.ajouter_objet(str(recette(id).resultat), q)
	return q
