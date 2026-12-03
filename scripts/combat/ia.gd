extends RefCounted
## IA des ennemis (et des alliés joués par l'ordinateur), réglée dans donnees/ia.json.
##
## Chaque action possible (compétence × cible) reçoit un score calculé avec les vraies formules
## (Regles.prevoir, sans le hasard) : l'ennemi ne voit que ce que le joueur voit, rien n'est triché.
## Le profil (bête, soldat, tacticien, gardien) dose les priorités et la part de hasard.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Regles := preload("res://scripts/combat/regles.gd")
const Elements := preload("res://scripts/combat/elements.gd")

const ELEMENTS := ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]


static func regles() -> Dictionary:
	return Donnees.valeur("ia", "profils", {})


## Identifiant du profil d'un combattant : champ « ia » de combattants.json, sinon selon sa nature.
static func id_profil(c) -> String:
	var base := str(c.id).get_slice("#", 0)
	var d := Donnees.entree("combattants", "combattants", base)
	if d.has("ia"):
		return str(d.ia)
	var defaut: Dictionary = Donnees.valeur("ia", "par_defaut", {})
	if not c.gardien.is_empty():
		return str(defaut.get("gardien", "gardien"))
	if c.sauvage or c.creature:
		return str(defaut.get("sauvage", "bete"))
	if c.invocation:
		return str(defaut.get("invocation", "bete"))
	if c.allie:
		return str(defaut.get("allie", "soldat"))
	return str(defaut.get("autre", "soldat"))


static func profil(c) -> Dictionary:
	var p: Dictionary = regles().get(id_profil(c), {})
	if p.is_empty():
		p = regles().get("soldat", {})
	return p


## Score d'une compétence sur une cible (et toute la zone si c'en est une).
## cibles_zone : les combattants touchés en plus par une compétence de zone.
static func score(a, comp: Dictionary, cible, p: Dictionary, cibles_zone: Array = []) -> float:
	var pref: Dictionary = p.get("preferences", {})
	match str(comp.get("type", "")):
		"degats":
			var total := 0.0
			var liste: Array = [cible] + cibles_zone
			for x in liste:
				total += _score_degats(a, comp, x, p, pref)
			return total
		"soin":
			var s := 0.0
			for x in [cible] + cibles_zone:
				if x.pv_max <= 0:
					continue
				var r := Regles.prevoir(a, x, comp)
				var manque := float(x.pv_max - x.pv)
				var part := float(x.pv) / float(x.pv_max)
				if part > 0.7:
					continue
				s += minf(float(r.min), manque) / float(x.pv_max) * 100.0 * float(p.get("soin", 1.0)) * (1.6 if part < 0.35 else 1.0)
			return s
		"relever":
			return 60.0 * float(p.get("soin", 1.0))
		"effet":
			return _score_effet(a, comp, cible, p, cibles_zone)
		"passer":
			return -20.0
	return 0.0


static func _score_degats(a, comp: Dictionary, x, p: Dictionary, pref: Dictionary) -> float:
	var r := Regles.prevoir(a, x, comp)
	if r.get("nourrit", false):
		return -60.0
	var moy := (float(r.min) + float(r.max)) / 2.0 * float(r.touche) / 100.0
	moy *= 1.0 + float(r.crit) / 100.0 * (float(r.mult_crit) - 1.0)
	var reste := maxf(1.0, float(x.pv))
	# Valeur = part des PV restants enlevée (plafonnée à 100) : un coup qui achève vaut le plus.
	var s := minf(100.0, moy / reste * 100.0)
	if float(r.min) >= reste * 0.95 and float(r.touche) >= 50.0:
		s += float(p.get("achever", 30))
	if float(r.get("mult", 1.0)) > 1.0:
		s += float(p.get("faiblesse", 0)) * (float(r.mult) - 1.0)
	elif float(r.get("mult", 1.0)) < 1.0:
		s -= float(p.get("faiblesse", 0)) * (1.0 - float(r.mult))
	s += _preferences(x, pref)
	return s


static func _preferences(x, pref: Dictionary) -> float:
	var s := 0.0
	if x.pv_max > 0:
		s += float(pref.get("blesse", 0)) * (1.0 - float(x.pv) / float(x.pv_max))
	if str(x.role) in ["soin", "guerisseur"] or str(x.voie) == "guerisseur":
		s += float(pref.get("soigneur", 0))
	if x.rangee == "avant":
		s += float(pref.get("avant", 0))
	else:
		s += float(pref.get("arriere", 0))
	return s


static func _score_effet(a, comp: Dictionary, cible, p: Dictionary, cibles_zone: Array) -> float:
	var effets: Array = comp.get("effets", [])
	var poids := float(p.get("effet", 1.0))
	if comp.get("purge", false):
		for x in [cible] + cibles_zone:
			if x.effets.any(func(e): return float(e.get("valeur", 0.0)) < 0.0):
				return 25.0 * poids
		return -5.0
	var s := 0.0
	# P-149 : un changement de Moral vaut selon le Moral actuel des cibles (avant, une compétence qui ne faisait
	# que baisser le Moral, comme le brame de l'Aînée, valait 6 points et n'était jamais choisie).
	if comp.has("moral"):
		s += _valeur_moral(a, float(comp.moral), [cible] + cibles_zone)
	for x in [cible] + cibles_zone:
		if effets.is_empty():
			break
		var neuf := false
		for ce in effets:
			if not x.effets.any(func(e): return str(e.get("id", "")) == str(ce.get("id", ""))):
				neuf = true
		if not neuf:
			continue
		if x.camp == a.camp:
			# Renforcer un allié : plus utile en début de combat, sur un allié encore en forme.
			s += 14.0 * (0.5 + 0.5 * float(x.pv) / maxf(1.0, float(x.pv_max)))
		else:
			# Affaiblir une cible solide plutôt qu'une cible qui va tomber.
			s += 14.0 * (0.4 + 0.6 * float(x.pv) / maxf(1.0, float(x.pv_max)))
	if comp.has("jauge"):
		s += 6.0
	return s * poids


## Valeur d'un changement de Moral (P-149), avec la vraie formule (Volonté, immunités) :
## - une baisse vaut 0,5 point par point de Moral réellement perdu, plus une part de 35 points (Ébranlé) ou de
##   30 points (Panique) selon le chemin fait vers le prochain seuil (tout le bonus s'il est franchi) ;
##   rien sur une cible déjà en Panique ou immunisée ;
## - une hausse sur un allié ne vaut que si elle le sort d'Ébranlé ou de Panique (sinon, presque rien).
static func _valeur_moral(a, m: float, cibles: Array) -> float:
	var v := 0.0
	for x in cibles:
		if x == null or not x.vivant():
			continue
		var avant := float(x.moral)
		if m < 0.0:
			if x.camp == a.camp or float(x.speciaux.get("immunite_moral", 0.0)) > 0.0 or x.modificateur("banniere") > 0.0:
				continue
			var perte: float = -m * 100.0 / (100.0 + float(x.stat("volonte"))) * (1.0 - float(x.reduction_moral))
			var apres: float = maxf(0.0, avant - perte)
			if avant < float(x.MORAL_PANIQUE):
				continue
			var perdu: float = avant - apres
			v += perdu * 0.5
			if avant >= float(x.MORAL_EBRANLE):
				v += 35.0 * minf(1.0, perdu / maxf(1.0, avant - float(x.MORAL_EBRANLE) + 1.0))
			else:
				v += 30.0 * minf(1.0, perdu / maxf(1.0, avant - float(x.MORAL_PANIQUE) + 1.0))
		elif x.camp == a.camp:
			var apres_h: float = minf(100.0, avant + m)
			if avant < float(x.MORAL_EBRANLE):
				v += (apres_h - avant) * 0.25 + (15.0 if apres_h >= float(x.MORAL_EBRANLE) else 0.0) + (10.0 if avant < float(x.MORAL_PANIQUE) else 0.0)
			else:
				v += 1.0
	return v


## Choisit l'action d'un combattant. options : [{id, comp, cible, zone: [autres cibles]}].
## Renvoie l'option retenue (ou {} si aucune).
static func choisir(a, options: Array, rng: RandomNumberGenerator) -> Dictionary:
	if options.is_empty():
		return {}
	var p := profil(a)
	var notes: Array = []
	# P-149 : une compétence sans dégâts (cri, brame, entrave) jouée au tour d'avant ne revient pas tout de suite :
	# son score est réduit des trois quarts (pas de cri deux fois de suite).
	var derniere := str(a.get_meta("ia_derniere", "")) if a.has_meta("ia_derniere") else ""
	for o in options:
		var s := score(a, o.comp, o.cible, p, o.get("zone", []))
		if derniere != "" and str(o.get("id", "")) == derniere and str(o.comp.get("type", "")) == "effet" and s > 0.0:
			s *= 0.25
		notes.append([s + rng.randf() * 3.0, o])
	notes.sort_custom(func(x, y): return x[0] > y[0])
	# Hasard : une action utile (score positif) prise au hasard, comme une bête qui hésite.
	if rng.randf() < float(p.get("hasard", 0.1)):
		var utiles := notes.filter(func(n): return n[0] > 0.0)
		if not utiles.is_empty():
			var au_hasard: Dictionary = utiles[rng.randi_range(0, utiles.size() - 1)][1]
			a.set_meta("ia_derniere", str(au_hasard.get("id", "")))
			return au_hasard
	var choix: Dictionary = notes[0][1]
	a.set_meta("ia_derniere", str(choix.get("id", "")))
	return choix


## Élément qui fait le plus mal à ces éléments (pour briser une charge).
static func faiblesse(elements_cible: Array) -> String:
	var meilleur := ""
	var m_max := 1.0
	for e in ELEMENTS:
		var m := Elements.multiplicateur(e, elements_cible)
		if m > m_max:
			m_max = m
			meilleur = e
	return meilleur


## Réglages de charge d'un gardien (ia.json › charge, remplacés par combattants.json › gardien › charge).
## Renvoie {} si ce gardien ne charge jamais.
static func reglage_charge(c) -> Dictionary:
	var base: Dictionary = Donnees.valeur("ia", "charge", {}).duplicate()
	var propre = c.gardien.get("charge", {})
	if propre is bool and not propre:
		return {}
	if propre is Dictionary:
		for k in propre:
			base[k] = propre[k]
	if not base.has("element"):
		base.element = faiblesse(c.elements)
	return base
