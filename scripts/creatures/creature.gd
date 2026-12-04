extends RefCounted
## Créatures du Pacte : niveaux, stats, compétences et évolution.
## Tout est calculé à partir de l'état sauvegardé (Partie.heros[id].creature) et des
## données (animaux.json, formes.json, creatures.json) : aucune règle n'est en dur
## dans les scènes, et un mod peut ajouter un animal qui évoluera tout seul.
##
## État d'une créature : {animal, niveau, xp, competences: [] (les actives, 6 au plus),
##                        repertoire: [] (tout ce qu'elle connaît), points: {element: n},
##                        eveil: "" | element | "neutre", forme: {} (stade 3)}
## Compétences (SUIVI P-79) : chaque espèce a sa liste (animaux.json › apprend : [[niveau, id], …]).
## Au niveau prévu, elle apprend la compétence ; ce qui n'est pas actif reste au répertoire.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Arrondi := preload("res://scripts/systeme/arrondi.gd")

const STATS := ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse",
	"precision", "esquive", "critique", "degats_crit", "volonte"]
const STATS_PLATES := ["precision", "esquive", "critique", "degats_crit"]


static func regles() -> Dictionary:
	return Donnees.table("formes", "regles")


static func reglages() -> Dictionary:
	return Donnees._tables.get("creatures", {})


static func animal(id: String) -> Dictionary:
	var a := Donnees.entree("animaux", "animaux", id)
	if a.is_empty():
		a = Donnees.entree("legendaires", "legendaires", id)
	return a


# --- Légendaires uniques (legendaires.json) ---

## Une légendaire unique : une seule au monde, sans expérience ni évolution.
static func est_unique(c: Dictionary) -> bool:
	return bool(animal(str(c.get("animal", ""))).get("unique", false))


static func regles_uniques() -> Dictionary:
	return Donnees.table("legendaires", "regles")


## Échos : un par gardien de la tour dont le sort est réglé (libéré, honoré ou absorbé).
static func echos() -> int:
	var Partie := load("res://scripts/systeme/partie.gd")
	var n := 0
	for d in Partie.SORTS_GARDIENS:
		if str(Partie.drapeaux.get(d, "")) != "":
			n += 1
	return n


## Niveau d'une légendaire unique : le sien, ou celui de la plus haute créature du groupe.
static func niveau_unique(c: Dictionary) -> int:
	var Partie := load("res://scripts/systeme/partie.gd")
	var n := int(animal(str(c.animal)).get("niveau", int(c.get("niveau", 1))))
	n = maxi(n, int(c.get("niveau", 1)))
	for id in Partie.heros:
		var cr: Dictionary = Partie.heros[id].get("creature", {})
		if not cr.is_empty() and not est_unique(cr):
			n = maxi(n, int(cr.get("niveau", 1)))
	for cr in Partie.portees + Partie.reserve:
		if cr is Dictionary and not est_unique(cr):
			n = maxi(n, int(cr.get("niveau", 1)))
	return n


## Compétences gagnées par les Échos, et bonus de stats (en %) cumulés.
static func dons_echos(c: Dictionary) -> Dictionary:
	var a := animal(str(c.animal))
	var n := echos()
	var res := {"competences": [], "stats": {}, "textes": []}
	var liste: Array = a.get("echos", [])
	for i in mini(n, liste.size()):
		var e: Dictionary = liste[i]
		res.textes.append(str(e.get("texte", "")))
		if e.has("competence"):
			res.competences.append(str(e.competence))
		for s in e.get("stats", {}):
			res.stats[s] = float(res.stats.get(s, 0.0)) + float(e.stats[s])
	return res


## Nouvelle créature au niveau 1.
## Une créature neuve. « niveau » > 1 (bête capturée ou sauvage) : elle connaît déjà toute sa liste
## jusqu'à ce niveau, et garde actives les plus récentes.
static func nouvelle(id_animal: String, niveau := 1) -> Dictionary:
	var a := animal(id_animal)
	var c := {"animal": id_animal, "niveau": 1, "xp": 0, "competences": [], "repertoire": [], "points": {}, "eveil": "", "forme": {}}
	for comp in a.get("competences_depart", ["charge"]):
		apprendre(c, comp)
	c.niveau = maxi(1, niveau)
	rattraper(c)
	return c


## Liste d'apprentissage de l'espèce : [[niveau, id], …], triée par niveau.
static func liste_apprentissage(id_animal: String) -> Array:
	var l: Array = []
	for x in animal(id_animal).get("apprend", []):
		if x is Array and x.size() >= 2:
			l.append([int(x[0]), str(x[1])])
	l.sort_custom(func(a, b): return a[0] < b[0])
	return l


## Ce que la créature connaît : ses actives et son répertoire (une ancienne sauvegarde n'a que ses actives).
static func repertoire(c: Dictionary) -> Array:
	var r: Array = c.get("repertoire", [])
	for x in c.get("competences", []):
		if not x in r:
			r.append(x)
	c["repertoire"] = r
	return r


## Les compétences de sa liste jusqu'à son niveau qu'elle ne connaît pas encore : elle les apprend.
## Si ses places sont prises, la plus ancienne active laisse la place (elle reste au répertoire).
## Sert à la capture, aux bêtes sauvages et aux anciennes sauvegardes (aucune perte : tout reste connu).
static func rattraper(c: Dictionary) -> Array:
	var appris: Array = []
	if est_unique(c):
		return appris
	var maxi := int(reglages().get("max_competences", 6))
	for x in liste_apprentissage(str(c.animal)):
		if int(x[0]) > int(c.niveau) or x[1] in repertoire(c):
			continue
		if c.competences.size() >= maxi:
			c.competences.remove_at(0)
		if apprendre(c, x[1]):
			appris.append(x[1])
	return appris


# --- Niveaux et expérience ---

static func xp_pour_niveau_suivant(niveau: int) -> int:
	var r := reglages()
	return int(r.get("xp_base", 30)) + int(r.get("xp_par_niveau", 10)) * niveau + int(r.get("xp_par_niveau_carre", 0)) * niveau * niveau


## Ajoute de l'expérience. Renvoie la liste des événements : {type: "niveau"|"eveil"|"forme"|"apprendre", …}.
static func gagner_xp(c: Dictionary, xp: int) -> Array:
	var evenements: Array = []
	if est_unique(c):
		return evenements  # une légendaire unique grandit par ses Échos, pas par l'expérience
	var niveau_max := int(reglages().get("niveau_max", 60))
	c.xp = int(c.get("xp", 0)) + xp
	while int(c.niveau) < niveau_max and c.xp >= xp_pour_niveau_suivant(int(c.niveau)):
		c.xp -= xp_pour_niveau_suivant(int(c.niveau))
		evenements.append_array(monter_niveau(c))
	return evenements


static func monter_niveau(c: Dictionary) -> Array:
	c.niveau = int(c.niveau) + 1
	var ev: Array = [{"type": "niveau", "niveau": c.niveau}]
	ev.append_array(verifier_evolution(c))
	# Sa liste dit ce qu'elle apprend à ce niveau (plus aucun tirage au hasard).
	for x in liste_apprentissage(str(c.animal)):
		if int(x[0]) == int(c.niveau) and not x[1] in repertoire(c):
			ev.append({"type": "apprendre", "id": x[1]})
	return ev


# --- Compétences et points d'élément ---

## Apprend une compétence : elle entre au répertoire (et donne ses points d'élément la première fois),
## et devient active s'il reste une place, ou à la place de « remplacer ».
## Vrai si elle est nouvelle ou vient d'être activée.
static func apprendre(c: Dictionary, id_comp: String, remplacer := "") -> bool:
	var comp := Donnees.entree("competences", "competences", id_comp)
	if comp.is_empty() or id_comp in c.competences:
		return false
	var connue: bool = id_comp in repertoire(c)
	if remplacer != "" and remplacer in c.competences:
		c.competences[c.competences.find(remplacer)] = id_comp
	elif c.competences.size() < int(reglages().get("max_competences", 6)):
		c.competences.append(id_comp)
	elif connue:
		return false
	if connue:
		return true
	c.repertoire.append(id_comp)
	var e: String = comp.get("element", "neutre")
	if e != "neutre":
		var poids := float(comp.get("points", 1.0))
		if e == animal(c.animal).get("affinite", ""):
			poids *= float(regles().get("affinite_points", 1.25))
		# Charme de croissance : plus de points d'évolution.
		poids *= 1.0 + bonus_charme(c, "points_evolution")
		c.points[e] = float(c.points.get(e, 0.0)) + poids
	return true


## Active ou retire une compétence du répertoire (hors combat). Rend vrai si quelque chose a changé.
## « remplacer » : l'active qui laisse sa place quand les 6 places sont prises.
static func activer(c: Dictionary, id_comp: String, remplacer := "") -> bool:
	if not id_comp in repertoire(c) or id_comp in c.competences:
		return false
	return apprendre(c, id_comp, remplacer)


static func desactiver(c: Dictionary, id_comp: String) -> bool:
	# Il en faut au moins une active.
	if not id_comp in c.competences or c.competences.size() <= 1:
		return false
	c.competences.erase(id_comp)
	return true


## Part de chaque élément dans les points, triée de la plus grande à la plus petite : [[element, part], …].
static func parts(c: Dictionary) -> Array:
	var total := 0.0
	for e in c.points:
		total += float(c.points[e])
	var liste: Array = []
	for e in c.points:
		liste.append([e, float(c.points[e]) / total if total > 0.0 else 0.0])
	liste.sort_custom(func(a, b): return a[1] > b[1] or (a[1] == b[1] and a[0] < b[0]))
	return liste


# --- Évolution ---

## Passe les stades atteints par le niveau. Renvoie les événements « eveil » / « forme ».
static func verifier_evolution(c: Dictionary) -> Array:
	var r := regles()
	var ev: Array = []
	if est_unique(c):
		return ev
	var p := parts(c)
	if c.eveil == "" and int(c.niveau) >= int(r.get("niveau_eveil", 15)):
		if not p.is_empty() and p[0][1] >= float(r.get("part_eveil", 0.40)):
			c.eveil = p[0][0]
		else:
			c.eveil = "neutre"
		ev.append({"type": "eveil", "nom": nom_espece(c)})
	if c.forme.is_empty() and c.eveil != "" and int(c.niveau) >= int(r.get("niveau_forme", 35)):
		c.forme = calculer_forme(c)
		ev.append({"type": "forme", "nom": nom_espece(c)})
	return ev


## Forme du stade 3, d'après l'éveil et les points actuels.
static func calculer_forme(c: Dictionary) -> Dictionary:
	var r := regles()
	var a := animal(c.animal)
	var principal: String = c.eveil
	if principal == "neutre":
		return {"type": "voie_neutre"}
	var p := parts(c)
	var part_principal := 0.0
	var second := ""
	for x in p:
		if x[0] == principal:
			part_principal = x[1]
		elif second == "" and x[1] >= float(r.get("part_second", 0.25)):
			second = x[0]
	if second == "" or part_principal > float(r.get("part_pure", 0.70)):
		if principal == a.get("affinite", ""):
			return {"type": "legendaire", "elements": [principal]}
		return {"type": "pure", "elements": [principal]}
	return {"type": type_paire(principal, second), "elements": [principal, second]}


## alliee (voisins sur le cercle, ou avec la Faune), equilibree (opposés), mixte (sinon).
static func type_paire(a: String, b: String) -> String:
	var r := regles()
	var centre: String = r.get("centre", "faune")
	if a == centre or b == centre:
		return "alliee"
	var cercle: Array = r.get("cercle", [])
	var ia := cercle.find(a)
	var ib := cercle.find(b)
	if ia < 0 or ib < 0:
		return "mixte"
	var d := absi(ia - ib)
	d = mini(d, cercle.size() - d)
	if d == 1:
		return "alliee"
	if d == cercle.size() / 2:
		return "equilibree"
	return "mixte"


static func cle_forme(a: String, b: String) -> String:
	var l := [a, b]
	l.sort()
	return "+".join(l)


## Éléments de la créature en combat.
static func elements(c: Dictionary) -> Array:
	if est_unique(c):
		return animal(str(c.animal)).get("elements", ["neutre"])
	if not c.forme.is_empty() and c.forme.has("elements"):
		return c.forme.elements
	if c.eveil != "" and c.eveil != "neutre":
		return [c.eveil]
	return ["neutre"]


## Stade : 1 Spécimen, 2 Éveil, 3 Forme.
static func stade(c: Dictionary) -> int:
	if est_unique(c):
		return 3
	return 3 if not c.forme.is_empty() else (2 if c.eveil != "" else 1)


## Nom affiché : celui que le joueur lui a donné (« nom_donne », menu Équipe › Renommer),
## qui tient à travers l'Éveil et la Forme, sinon celui de son espèce et de son stade.
static func nom(c: Dictionary) -> String:
	var donne := str(c.get("nom_donne", ""))
	if donne != "":
		return donne
	return nom_espece(c)


## Donne un nom à une créature ; un nom vide rend le nom de son espèce.
static func renommer(c: Dictionary, nom_saisi: String) -> void:
	var n: String = load("res://scripts/systeme/partie.gd").nettoyer_nom(nom_saisi)
	if n == "" or n == nom_espece(c):
		c.erase("nom_donne")
	else:
		c["nom_donne"] = n


## Nom de l'espèce au stade actuel (Spécimen, Éveil, Forme), sans le nom donné par le joueur.
static func nom_espece(c: Dictionary) -> String:
	var a := animal(c.animal)
	var court: String = a.get("court", a.get("nom", c.animal))
	if bool(a.get("unique", false)):
		return str(a.get("nom", court))
	# Un surnom (le loup de cendre de Dabrel) tient jusqu'à l'Éveil.
	if c.forme.is_empty() and str(c.get("eveil", "")) == "" and str(c.get("surnom", "")) != "":
		return str(c.surnom)
	if not c.forme.is_empty():
		match c.forme.type:
			"voie_neutre":
				return "%s de la Voie neutre" % a.get("nom", court)
			"legendaire":
				return a.get("legendaire", {}).get("nom", court)
			"pure":
				return "%s ancien" % a.get("eveils", {}).get(c.forme.elements[0], court)
			_:
				var f := Donnees.entree("formes", "formes", cle_forme(c.forme.elements[0], c.forme.elements[1]))
				var nf: String = f.get("nom", "?")
				if "faune" in c.forme.elements:
					return "%s-%s" % [court, nf.to_lower()]
				if nf.ends_with("é"):
					return "%s %s" % [court, nf.to_lower()]
				var voyelle := nf.substr(0, 1).to_lower() in ["a", "e", "i", "o", "u", "é", "è", "h"]
				return "%s %s%s" % [court, "d'" if voyelle else "de ", nf]
	if c.eveil != "" and c.eveil != "neutre":
		return a.get("eveils", {}).get(c.eveil, court)
	return a.get("nom", court)


## Texte court du type d'évolution, pour l'interface (avec les traits et la variante, s'il y en a).
static func description_evolution(c: Dictionary) -> String:
	var t := _description_stade(c)
	var tr := description_traits(c)
	return t + ("\n" + tr if tr != "" else "")


static func _description_stade(c: Dictionary) -> String:
	if est_unique(c):
		var dons := dons_echos(c)
		var lu := "Légendaire unique : elle n'évolue pas et ne gagne pas d'expérience. Niveau %d (celui de ta plus haute créature). Échos : %d / %d." % [
			niveau_unique(c), echos(), (animal(str(c.animal)).get("echos", []) as Array).size()]
		if not dons.textes.is_empty():
			lu += "\n" + "\n".join(dons.textes)
		return lu
	var r := regles()
	if not c.forme.is_empty():
		match c.forme.type:
			"voie_neutre":
				return "Voie neutre : +%d %% à toutes les stats, aucune faiblesse." % int(float(r.get("voie_neutre_bonus", 0.1)) * 100)
			"legendaire":
				var lg: Dictionary = animal(c.animal).get("legendaire", {})
				var pw_t := str(lg.get("pouvoir", {}).get("texte", ""))
				return "Légendaire : %s%s" % [lg.get("effet", ""), ("\nEn combat : " + pw_t) if pw_t != "" else ""]
			"pure":
				return "Forme Pure : +%d %% sur %s." % [int(float(r.bonus_type.pure) * 100), Elements.nom(c.forme.elements[0])]
			_:
				var f := Donnees.entree("formes", "formes", cle_forme(c.forme.elements[0], c.forme.elements[1]))
				return "Forme %s (%s, %+d %%) : %s" % [f.get("nom", "?"), c.forme.type, int(float(r.bonus_type.get(c.forme.type, 0.0)) * 100), f.get("desc", "")]
	if c.eveil == "neutre":
		return "Restée Neutre à l'éveil : en route vers la Voie neutre."
	if c.eveil != "":
		return "Éveil %s." % Elements.nom(c.eveil)
	return "Spécimen. Éveil au niveau %d si un élément pèse au moins %d %% des points." % [
		int(r.get("niveau_eveil", 15)), int(float(r.get("part_eveil", 0.4)) * 100)]


## Compétence de signature du stade 3 (formes.json) : "" avant la Forme.
static func signature(c: Dictionary) -> String:
	if c.get("forme", {}).is_empty():
		return ""
	var r := regles()
	match str(c.forme.type):
		"voie_neutre":
			return str(r.get("signature_voie_neutre", ""))
		"pure", "legendaire":
			return str(r.get("signature_pure", "")) + str(c.forme.elements[0])
		_:
			return str(Donnees.entree("formes", "formes", cle_forme(c.forme.elements[0], c.forme.elements[1])).get("signature", ""))


## Bonus de puissance par élément : affinité, forme.
static func bonus_elements(c: Dictionary) -> Dictionary:
	var r := regles()
	var b := {}
	var aff: String = animal(c.animal).get("affinite", "")
	if est_unique(c):
		var bu := float(regles().get("bonus_type", {}).get("pure", 0.25)) + float(regles().get("legendaire_bonus", 0.10))
		for e in elements(c):
			b[e] = float(b.get(e, 0.0)) + bu
		return b
	if aff != "":
		b[aff] = float(b.get(aff, 0.0)) + float(r.get("affinite_bonus", 0.10))
	if not c.forme.is_empty() and c.forme.has("elements"):
		var t: String = c.forme.type
		var bonus := float(r.get("bonus_type", {}).get("pure" if t == "legendaire" else t, 0.0))
		if t == "legendaire":
			bonus += float(r.get("legendaire_bonus", 0.10))
		for e in c.forme.elements:
			b[e] = float(b.get(e, 0.0)) + bonus
	return b


# --- Combat ---

## Compétences à faces (soins d'élément…) : la face Bon ou Chaos selon l'alignement du héros lié.
static func _faces(comps: Array, id_heros: String) -> Array:
	if id_heros == "" or Donnees.entree("combattants", "combattants", id_heros).is_empty():
		return comps
	var V = load("res://scripts/systeme/voies.gd")
	return comps.map(func(x): return V.face(str(x), id_heros))


## Rangée de combat d'une créature (Formation propre aux créatures, demande de jonathan du 02/12) :
## celle que le joueur a choisie dans le menu Équipe (champ « rangee » de l'état de la créature, gardé
## dans la sauvegarde), sinon « defaut » (la rangée de son héros, comme avant ce choix).
## Les anciennes sauvegardes n'ont pas le champ : la créature suit son héros.
static func rangee(c: Dictionary, defaut := "avant") -> String:
	var r := str(c.get("rangee", ""))
	return r if r in ["avant", "arriere"] else defaut


## Vrai si le joueur a choisi la rangée de cette créature (sinon elle suit son héros).
static func rangee_choisie(c: Dictionary) -> bool:
	return str(c.get("rangee", "")) in ["avant", "arriere"]


## Données de combattant pour l'arène (même format que combattants.json).
static func fiche_combat(c: Dictionary, id_heros: String, rangee: String) -> Dictionary:
	var a := animal(c.animal)
	var r := reglages()
	var base: Dictionary = r.get("base", {})
	var croissance: Dictionary = r.get("croissance", {})
	var role_bonus: Dictionary = r.get("role_bonus", {}).get(a.get("role", ""), {})
	var pente: Dictionary = a.get("pente_stats", {})
	var neutre: bool = not c.forme.is_empty() and c.forme.type == "voie_neutre"
	# La signature de la Forme s'ajoute aux compétences apprises (elle ne prend pas de place).
	var comps: Array = c.competences.duplicate()
	var unique := est_unique(c)
	var dons := dons_echos(c) if unique else {}
	if unique:
		for x in dons.competences:
			if not x in comps:
				comps.append(x)
	var sig := signature(c)
	if sig != "" and not sig in comps and not Donnees.entree("competences", "competences", sig).is_empty():
		comps.push_front(sig)
	var d := {
		"id": "creature_" + id_heros, "nom": nom(c), "camp": "heros", "role": "créature · " + str(a.get("role", "")),
		"elements": elements(c), "rangee": rangee, "competences": _faces(load("res://scripts/systeme/voies.gd").filtrer_rangees(comps, c.get("rangees", [])), id_heros),
		"competences_toutes": comps,
		"bonus_elements": bonus_elements(c), "niveau": int(c.niveau), "maitre": id_heros, "creature": true, "animal": str(c.animal),
		"stade": stade(c), "eveil": str(c.get("eveil", "")),
	}
	# Forme légendaire : son pouvoir (effets au début du combat, effets spéciaux lus par l'arène).
	if not c.forme.is_empty() and str(c.forme.get("type", "")) == "legendaire":
		var pw: Dictionary = a.get("legendaire", {}).get("pouvoir", {})
		d.pouvoir = pw
		d.speciaux = (pw.get("speciaux", {}) as Dictionary).duplicate()
	# Légendaire unique : son pouvoir dépend de l'alignement de son héros.
	if unique:
		var Partie := load("res://scripts/systeme/partie.gd")
		var al := "neutre"
		if id_heros != "" and not Donnees.entree("combattants", "combattants", id_heros).is_empty():
			al = str(Partie.alignement(id_heros))
		var pws: Dictionary = a.get("pouvoir", {})
		d.pouvoir = pws.get(al, pws.get("neutre", {}))
		d.speciaux = (d.pouvoir.get("speciaux", {}) as Dictionary).duplicate()
		d.niveau = niveau_unique(c)
	var n := (int(d.niveau) if unique else int(c.niveau)) - 1
	var taille_am: Dictionary = _regles_amelio().get("taille", {})
	var bonus_stade := float(r.get("stade_bonus", {}).get(str(stade(c)), 0.0))
	for s in STATS:
		var v := float(base.get(s, 10)) + float(croissance.get(s, 0.0)) * n
		# Améliorations achetées (comme les héros).
		v += float(taille_am.get(s, 0.0)) * int(c.get("ameliorations", {}).get(s, 0))
		var mult := 1.0 + float(pente.get(s, 0.0))
		# Évolution : Éveil et Forme donnent des stats en plus.
		if not s in STATS_PLATES:
			mult += bonus_stade
			if unique:
				mult += float(regles_uniques().get("bonus_stats", 0.25)) + float(regles_uniques().get("par_echo", 0.04)) * echos()
				mult += float(dons.stats.get(s, 0.0))
		if s in STATS_PLATES:
			v += float(role_bonus.get(s, 0.0))
		else:
			mult += float(role_bonus.get(s, 0.0))
			if neutre:
				mult += float(regles().get("voie_neutre_bonus", 0.10))
		v *= mult
		d[s] = int(round(v)) if not s in STATS_PLATES else v
	# Équipement de créature (Harnais, Charme) : stats de base, puis % additifs.
	var pct := {}
	for em in EMPLACEMENTS:
		var o := str(c.get("equipement", {}).get(em, ""))
		var eq: Dictionary = Donnees.entree("objets", "objets", o).get("equipement", {})
		if eq.is_empty():
			continue
		for s in eq.get("stats", {}):
			if d.has(s):
				d[s] = d[s] + (int(eq.stats[s]) if not s in STATS_PLATES else float(eq.stats[s]))
		for src in [eq.get("mods", {}), eq.get("affixes", {})]:
			for s in src:
				if str(s).ends_with("_pct"):
					pct[str(s).trim_suffix("_pct")] = float(pct.get(str(s).trim_suffix("_pct"), 0.0)) + float(src[s])
				elif d.has(s):
					d[s] = d[s] + float(src[s])
		var cr: Dictionary = eq.get("creature", {})
		for el in cr.get("degats_element", {}):
			d.bonus_elements[el] = float(d.bonus_elements.get(el, 0.0)) + float(cr.degats_element[el])
	for s in pct:
		if d.has(s) and not s in STATS_PLATES:
			d[s] = Arrondi.stat_pct(float(d[s]), float(pct[s]))  # P-144 : un % ne vaut jamais 0
	# Traits individuels (traits.json) : % sur les stats, points sur les stats plates.
	var tr := effets_traits(c)
	for s in tr:
		var v := float(tr[s])
		if not d.has(s):
			continue
		if s in STATS_PLATES:
			d[s] = float(d[s]) + v
		else:
			d[s] = Arrondi.stat_pct(float(d[s]), v)
	d.traits = (c.get("traits", []) as Array).duplicate()
	d.variante = str(c.get("variante", ""))
	return d


# --- Traits individuels et variantes (donnees/traits.json) ---

static func regles_traits() -> Dictionary:
	return Donnees.valeur("traits", "regles", {})


static func trait_(id: String) -> Dictionary:
	return Donnees.entree("traits", "traits", id)


## Tire les traits d'une bête (1, parfois 2) et, rarement, une variante de pelage.
## Une bête éveillée peut avoir un trait rare. Ne fait rien si elle en a déjà (légendaire unique : jamais).
static func tirer_traits(c: Dictionary, rng: RandomNumberGenerator) -> void:
	if c.has("traits") or est_unique(c):
		return
	var r := regles_traits()
	var communs: Array = []
	var rares: Array = []
	for id in Donnees.table("traits", "traits"):
		if bool(trait_(str(id)).get("rare", false)):
			rares.append(str(id))
		else:
			communs.append(str(id))
	communs.sort()
	rares.sort()
	var liste: Array = []
	var nb := 2 if rng.randf() < float(r.get("second_trait", 0.2)) else 1
	var eveillee := str(c.get("eveil", "")) != ""
	for i in nb:
		var pool := communs
		if eveillee and not rares.is_empty() and rng.randf() < float(r.get("rare_si_eveillee", 0.25)):
			pool = rares
		pool = pool.filter(func(x): return not x in liste)
		if not pool.is_empty():
			liste.append(pool[rng.randi() % pool.size()])
	c.traits = liste
	if rng.randf() < float(r.get("variante", 0.01)):
		var vs: Array = Donnees.table("traits", "variantes").keys()
		vs.sort()
		if not vs.is_empty():
			c.variante = str(vs[rng.randi() % vs.size()])


## La part des traits dans une stat, pour la fiche : « +4 » (points) ou « +8 % » ; "" si aucun trait n'y touche.
static func part_trait(c: Dictionary, stat: String) -> String:
	var v := float(effets_traits(c).get(stat, 0.0))
	if v == 0.0:
		return ""
	var txt := ("%+d" % int(v)) if stat in STATS_PLATES else ("%+d %%" % int(round(v * 100)))
	return txt.replace("-", "−")


## Somme des effets des traits : {stat: valeur}.
static func effets_traits(c: Dictionary) -> Dictionary:
	var e := {}
	for id in c.get("traits", []):
		var st: Dictionary = trait_(str(id)).get("stats", {})
		for s in st:
			e[s] = float(e.get(s, 0.0)) + float(st[s])
	return e


const NOMS_STATS_COURTS := {"pv_max": "PV", "attaque": "ATQ", "defense": "DÉF", "magie": "MAG", "resistance": "RÉS",
	"vitesse": "VIT", "precision": "PRÉ", "esquive": "ESQ", "critique": "CRIT", "degats_crit": "DÉG. CRIT"}


## « Robuste (PV +6 %) · Nerveux (VIT +7 %, DÉF −4 %) », et la variante de pelage ; "" sinon.
static func description_traits(c: Dictionary) -> String:
	var morceaux: PackedStringArray = []
	for id in c.get("traits", []):
		var t := trait_(str(id))
		var eff: PackedStringArray = []
		for s in t.get("stats", {}):
			var v := float(t.stats[s])
			var txt := ("%+d %%" % int(round(v * 100))) if not s in STATS_PLATES else ("%+d" % int(v))
			eff.append("%s %s" % [NOMS_STATS_COURTS.get(s, s), txt.replace("-", "−")])
		morceaux.append("%s%s (%s)" % [t.get("nom", id), " ★" if bool(t.get("rare", false)) else "", ", ".join(eff)])
	var v := str(c.get("variante", ""))
	if v != "":
		# Un pelage ne change que l'allure du modèle : on le dit (P-211, sinon on lui cherche un effet).
		morceaux.append("%s (apparence seule)" % str(Donnees.entree("traits", "variantes", v).get("nom", v)))
	return ("Traits : " + " · ".join(morceaux)) if not morceaux.is_empty() else ""


## Teinte d'un modèle selon la variante de pelage : {} si aucune.
static func reglages_variante(variante: String, base: Array) -> Dictionary:
	var v := Donnees.entree("traits", "variantes", variante)
	if v.is_empty():
		return {}
	var t := Color(float(base[0]), float(base[1]), float(base[2]))
	if v.has("eclaircir"):
		t = t.lightened(float(v.eclaircir))
	if v.has("assombrir"):
		t = t.darkened(float(v.assombrir))
	return {"teinte": [t.r, t.g, t.b]}


# --- Équipement (Harnais et Charme) ---

const EMPLACEMENTS := ["harnais", "charme"]
const NOMS_EMPLACEMENTS := {"harnais": "Harnais", "charme": "Charme"}


static func equipement(c: Dictionary) -> Dictionary:
	return c.get("equipement", {})


## Bonus propre aux créatures d'un charme porté : points_evolution, jauge_fusion…
static func bonus_charme(c: Dictionary, cle: String) -> float:
	var o := str(equipement(c).get("charme", ""))
	return float(Donnees.entree("objets", "objets", o).get("equipement", {}).get("creature", {}).get(cle, 0.0))


## Équipe une pièce du sac (ou retire avec ""). L'ancienne retourne dans le sac.
static func equiper(c: Dictionary, emplacement: String, id_objet: String) -> bool:
	var Partie := load("res://scripts/systeme/partie.gd")
	if id_objet != "":
		var eq: Dictionary = Donnees.entree("objets", "objets", id_objet).get("equipement", {})
		if int(Partie.inventaire.get(id_objet, 0)) <= 0 or str(eq.get("emplacement", "")) != emplacement:
			return false
	var e: Dictionary = c.get("equipement", {})
	var ancien := str(e.get(emplacement, ""))
	if ancien != "":
		Partie.ajouter_objet(ancien, 1)
		e.erase(emplacement)
	if id_objet != "":
		Partie.ajouter_objet(id_objet, -1)
		e[emplacement] = id_objet
	c["equipement"] = e
	return true


# --- Améliorations (Règles du Pacte : mêmes règles que les héros) ---

static func _regles_amelio() -> Dictionary:
	return Donnees.valeur("voies", "regles", {}).get("ameliorations", {})


static func points_gagnes(c: Dictionary) -> int:
	return (int(c.niveau) - 1) * int(_regles_amelio().get("par_niveau", 3))


## Moitié prix (arrondi au-dessus) pour les stats fortes de l'espèce.
static func moitie_prix(c: Dictionary, stat: String) -> bool:
	return bool(reglages().get("ameliorations", {}).get("moitie_prix_pente", true)) and float(animal(c.animal).get("pente_stats", {}).get(stat, 0.0)) > 0.0


static func _cout_n(c: Dictionary, stat: String, k: int) -> int:
	return int(ceil(k / 2.0)) if moitie_prix(c, stat) else k


static func points_depenses(c: Dictionary) -> int:
	var t := 0
	var a: Dictionary = c.get("ameliorations", {})
	for st in a:
		for k in int(a[st]):
			t += _cout_n(c, str(st), k + 1)
	return t


static func points_libres(c: Dictionary) -> int:
	return points_gagnes(c) - points_depenses(c)


static func cout_amelio(c: Dictionary, stat: String) -> int:
	return _cout_n(c, stat, int(c.get("ameliorations", {}).get(stat, 0)) + 1)


static func ameliorer(c: Dictionary, stat: String) -> bool:
	if not _regles_amelio().get("taille", {}).has(stat) or cout_amelio(c, stat) > points_libres(c):
		return false
	if not c.has("ameliorations"):
		c.ameliorations = {}
	c.ameliorations[stat] = int(c.ameliorations.get(stat, 0)) + 1
	return true


static func annuler_amelio(c: Dictionary, stat: String) -> bool:
	var a: Dictionary = c.get("ameliorations", {})
	if int(a.get(stat, 0)) <= 0:
		return false
	a[stat] = int(a[stat]) - 1
	if int(a[stat]) == 0:
		a.erase(stat)
	return true

