extends RefCounted
## Chasses (donnees/chasses.json) : chaque pièce des panoplies d'étage est gardée par une bête de chasse,
## un mini-boss de zone. On l'accepte au tableau de chasse de l'étage ; tant qu'elle est en cours, la bête
## se tient dans sa zone et une piste de traces mène à elle. La battre donne sa pièce (ou, si on l'a déjà,
## du Cristal pur). Une chasse finie le reste.
## État : Partie.drapeaux["chasse_<id>"] = "en_cours" ou "finie".

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")


static func toutes() -> Dictionary:
	return Donnees.table("chasses", "chasses")


static func chasse(id: String) -> Dictionary:
	return Donnees.entree("chasses", "chasses", id)


static func etat(id: String) -> String:
	return str(Partie.drapeaux.get("chasse_" + id, ""))


static func de_l_etage(id_etage: String) -> Array:
	var l: Array = []
	for id in toutes():
		if str(toutes()[id].get("etage", "")) == id_etage:
			l.append(str(id))
	return l


static func de_la_zone(nom_zone: String) -> Array:
	var l: Array = []
	for id in toutes():
		if str(toutes()[id].get("zone", "")) == nom_zone:
			l.append(str(id))
	return l


static func accepter(id: String) -> void:
	if etat(id) == "":
		Partie.drapeaux["chasse_" + id] = "en_cours"


## Récompense d'une chasse gagnée : la pièce, ou 2 Cristaux purs si elle est déjà au sac ou portée. Renvoie les lignes.
static func recompenser(id: String) -> PackedStringArray:
	var gains: PackedStringArray = []
	var r: Dictionary = chasse(id).get("recompense", {})
	var recues: Array = Partie.drapeaux.get("panoplie_recues", [])
	for o in r:
		var k := str(o)
		if k == "eclats":
			Partie.ajouter_argent(int(r[o]))
			gains.append("%d Éclats" % int(r[o]))
		elif k.begins_with("pano_") and k in recues:
			Partie.ajouter_objet("cristal_pur", 2)
			gains.append("Cristal pur × 2 (la pièce, tu l'as déjà)")
		else:
			Partie.ajouter_objet(k, int(r[o]))
			if k.begins_with("pano_"):
				recues.append(k)
			gains.append("%s × %d" % [Donnees.entree("objets", "objets", k).get("nom", k), int(r[o])])
	Partie.drapeaux["panoplie_recues"] = recues
	Partie.drapeaux["chasse_" + id] = "finie"
	return gains


## Pour le journal : [{id, nom, etat, texte}] des chasses acceptées, celles en cours d'abord.
static func journal() -> Array:
	var l: Array = []
	for id in toutes():
		var e := etat(str(id))
		if e == "":
			continue
		var c: Dictionary = toutes()[id]
		var piece := ""
		for o in c.get("recompense", {}):
			if str(o).begins_with("pano_"):
				piece = str(Donnees.entree("objets", "objets", str(o)).get("nom", o))
		l.append({"id": id, "nom": c.get("nom", id), "etat": e,
			"texte": ("%s  Trophée : %s." % [c.get("indice", ""), piece]) if e == "en_cours" else "Chasse finie. Trophée : %s." % piece})
	l.sort_custom(func(a, b): return a.etat == "en_cours" and b.etat != "en_cours")
	return l
