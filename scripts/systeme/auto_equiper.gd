extends RefCounted
## Auto-équiper (SUIVI P-70, lot 3) : cherche la meilleure tenue d'un héros parmi ce qu'il porte et ce
## qu'il y a dans le sac, selon le rôle de sa Voie principale et sa rangée (donnees/auto_equiper.json).
## Tient compte des panoplies (bonus à 2 pièces dans la fiche, bonus fixe à 4), de la perte hors Voie,
## des armes à deux mains. Ne change rien : proposer() rend un aperçu, appliquer() le pose.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const Artisanat := preload("res://scripts/systeme/artisanat.gd")


static func regles() -> Dictionary:
	return {"poids": Donnees.valeur("auto_equiper", "poids", {}),
		"roles": Donnees.valeur("auto_equiper", "roles", {}),
		"rangees": Donnees.valeur("auto_equiper", "rangees", {}),
		"panoplie_4": float(Donnees.valeur("auto_equiper", "panoplie_4", 25.0))}


## Poids d'une stat pour ce héros : base × rôle de la Voie × rangée.
static func poids(id: String, stat: String) -> float:
	var r := regles()
	var e := Voies.etat(id)
	var role := str(Voies.voie(str(e.voie)).get("role", ""))
	var rangee := str(e.get("rangee", Donnees.entree("combattants", "combattants", id).get("rangee", "avant")))
	return float(r.poids.get(stat, 0.0)) * float(r.roles.get(role, {}).get(stat, 1.0)) * float(r.rangees.get(rangee, {}).get(stat, 1.0))


## Score d'une tenue (emplacement → objet) pour ce héros. Ne touche ni à l'équipement ni au sac.
static func score(id: String, tenue: Dictionary) -> float:
	var e := Voies.etat(id)
	var sauve: Dictionary = e.equipement.duplicate()
	e.equipement = tenue.duplicate()
	var f := Voies.fiche(id)
	var pano4 := 0
	for p in Artisanat.panoplies_portees(e.equipement):
		if int(p.nb) >= 4:
			pano4 += 1
	e.equipement = sauve
	var s := 0.0
	for st in Voies.STATS:
		s += float(f.get(st, 0.0)) * poids(id, st)
	return s + pano4 * float(regles().panoplie_4)


## Pose « o » dans « em » d'une tenue, avec la règle des deux mains (comme Voies.equiper).
static func _poser(tenue: Dictionary, em: String, o: String) -> void:
	if o == "":
		tenue.erase(em)
		return
	tenue[em] = o
	if em == "arme" and int(Voies.objet(o).get("equipement", {}).get("mains", 1)) == 2:
		tenue.erase("main_gauche")
	if em == "main_gauche":
		var arme := str(tenue.get("arme", ""))
		if arme != "" and int(Voies.objet(arme).get("equipement", {}).get("mains", 1)) == 2:
			tenue.erase("arme")


## Pièces disponibles : celles du sac (avec leur nombre) et celles que le héros porte déjà.
static func _stock(id: String) -> Dictionary:
	var stock := {}
	for o in Partie.inventaire:
		if int(Partie.inventaire[o]) > 0 and not Voies.emplacements_de(str(o)).is_empty() and not Voies.objet(str(o)).get("maudit", false):
			stock[str(o)] = int(Partie.inventaire[o])
	for em in Voies.etat(id).equipement:
		var o2 := str(Voies.etat(id).equipement[em])
		stock[o2] = int(stock.get(o2, 0)) + 1
	return stock


static func _utilise(tenue: Dictionary, o: String) -> int:
	var n := 0
	for em in tenue:
		if str(tenue[em]) == o:
			n += 1
	return n


## Améliore la tenue emplacement par emplacement jusqu'à ce que plus rien ne la fasse monter.
static func _monter(id: String, tenue: Dictionary, stock: Dictionary) -> float:
	var meilleur := score(id, tenue)
	for _passe in 4:
		var mieux := false
		for em in Voies.EMPLACEMENTS:
			var choix := str(tenue.get(em, ""))
			for o in stock:
				if not em in Voies.emplacements_de(str(o)) or str(o) == choix or _utilise(tenue, str(o)) >= int(stock[o]):
					continue
				var essai := tenue.duplicate()
				_poser(essai, em, str(o))
				var sc := score(id, essai)
				if sc > meilleur + 0.01:
					meilleur = sc
					tenue.clear()
					tenue.merge(essai)
					choix = str(o)
					mieux = true
		if not mieux:
			break
	return meilleur


## La meilleure tenue trouvée : {tenue, score, score_avant, changements: [{em, avant, apres}], deltas: {stat: ±x}}.
## Essaie aussi chaque panoplie dont on a au moins 2 pièces, toutes portées d'un coup, puis complète.
static func proposer(id: String) -> Dictionary:
	var e := Voies.etat(id)
	var depart: Dictionary = e.equipement.duplicate()
	var stock := _stock(id)
	var avant := score(id, depart)
	var tenue := depart.duplicate()
	var meilleur := _monter(id, tenue, stock)
	var panos := {}
	for o in stock:
		var p := str(Voies.objet(str(o)).get("panoplie", ""))
		if p != "":
			(panos.get_or_add(p, []) as Array).append(str(o))
	for p in panos:
		if (panos[p] as Array).size() < 2:
			continue
		var essai := depart.duplicate()
		for o in panos[p]:
			var ems := Voies.emplacements_de(str(o))
			var em: String = ems[0]
			if ems.size() > 1 and str(essai.get(ems[0], "")) != "" and Voies.objet(str(essai[ems[0]])).get("panoplie", "") == p:
				em = ems[1]
			_poser(essai, em, str(o))
		var sc := _monter(id, essai, stock)
		if sc > meilleur + 0.01:
			meilleur = sc
			tenue = essai
	var changements: Array = []
	for em in Voies.EMPLACEMENTS:
		if str(depart.get(em, "")) != str(tenue.get(em, "")):
			changements.append({"em": em, "avant": str(depart.get(em, "")), "apres": str(tenue.get(em, ""))})
	# Écarts de la fiche.
	var sauve: Dictionary = e.equipement.duplicate()
	var f0 := Voies.fiche(id)
	e.equipement = tenue.duplicate()
	var f1 := Voies.fiche(id)
	e.equipement = sauve
	var deltas := {}
	for s in Voies.STATS:
		var dl := float(f1.get(s, 0.0)) - float(f0.get(s, 0.0))
		if absf(dl) >= 0.5:
			deltas[s] = dl
	return {"tenue": tenue, "score": meilleur, "score_avant": avant, "changements": changements, "deltas": deltas}


## Pose la tenue proposée : chaque ancienne pièce retourne au sac, chaque nouvelle en sort.
static func appliquer(id: String, proposition: Dictionary) -> bool:
	var tenue: Dictionary = proposition.get("tenue", {})
	# Vérifier d'abord que tout est encore là (le sac a pu changer depuis l'aperçu).
	var stock := _stock(id)
	for em in tenue:
		if _utilise(tenue, str(tenue[em])) > int(stock.get(str(tenue[em]), 0)):
			return false
	for em in Voies.EMPLACEMENTS:
		if Voies.etat(id).equipement.has(em):
			Voies.equiper(id, em, "")
	for em in ["arme", "main_gauche", "tete", "corps", "accessoire_1", "accessoire_2"]:
		if tenue.has(em):
			Voies.equiper(id, em, str(tenue[em]))
	return true
