extends RefCounted
## Pouvoirs de terrain des créatures (donnees/terrain.json) : qui, dans l'équipe, « parle » un élément,
## et quels éléments répondent à la règle d'une vasque d'énigme (d'après la Boussole des éléments).
## Logique pure, sans nœud : le décor est construit par zone_base.gd (_terrain_zone).

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Creature := preload("res://scripts/creatures/creature.gd")

const ORDRE := ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]


## Une créature parle un élément si elle y est éveillée (ou en a la forme), ou si elle connaît
## une compétence de cet élément.
static func parle(c: Dictionary, element: String) -> bool:
	if c.is_empty():
		return false
	if element in Creature.elements(c):
		return true
	for id in c.get("competences", []):
		if str(Donnees.entree("competences", "competences", str(id)).get("element", "")) == element:
			return true
	return false


## Les créatures de l'équipe : celle du Pacte de chaque héros actif, puis les bêtes portées.
static func creatures_equipe() -> Array:
	var liste: Array = []
	for id in Partie.equipe_active():
		var c := Partie.creature(str(id))
		if not c.is_empty():
			liste.append(c)
	for c in Partie.portees:
		if c is Dictionary and not c.is_empty():
			liste.append(c)
	return liste


## La première créature de l'équipe qui parle cet élément, ou {}.
static func porte_parole(element: String) -> Dictionary:
	for c in creatures_equipe():
		if parle(c, element):
			return c
	return {}


## Les éléments que l'équipe parle, dans l'ordre de la Boussole : [[element, nom de la créature], …].
static func elements_parles() -> Array:
	var liste: Array = []
	for e in ORDRE:
		var c := porte_parole(e)
		if not c.is_empty():
			liste.append([e, Creature.nom(c)])
	return liste


## Éléments qui répondent à la règle d'une vasque marquée « marque » :
## maitre (domine la marque), proie (la marque le domine), nourricier (nourrit la marque),
## nourrit (la marque le nourrit), intouchable (la marque ne le prend pas).
static func reponses(marque: String, regle: String) -> Array:
	var rel: Dictionary = Donnees.valeur("elements", "relations", {})
	var liste: Array = []
	for e in ORDRE:
		var r := ""
		match regle:
			"maitre":
				r = "domine" if str(rel.get(e, {}).get(marque, "")) == "domine" else ""
			"proie":
				r = "domine" if str(rel.get(marque, {}).get(e, "")) == "domine" else ""
			"nourricier":
				r = "nourrit" if str(rel.get(e, {}).get(marque, "")) == "nourrit" else ""
			"nourrit":
				r = "nourrit" if str(rel.get(marque, {}).get(e, "")) == "nourrit" else ""
			"intouchable":
				r = "neprendpas" if str(rel.get(marque, {}).get(e, "")) == "neprendpas" else ""
		if r != "":
			liste.append(e)
	return liste


static func pouvoir(element: String) -> Dictionary:
	return Donnees.entree("terrain", "pouvoirs", element)


## Obstacles et énigme d'une zone (nom du script de zone, ex. « bassins_lacs »).
static func obstacles_de(zone: String) -> Array:
	var liste: Array = []
	var t := Donnees.table("terrain", "obstacles")
	for id in t:
		if str(t[id].get("zone", "")) == zone:
			liste.append(str(id))
	return liste


static func enigmes_de(zone: String) -> Array:
	var liste: Array = []
	var t := Donnees.table("terrain", "enigmes")
	for id in t:
		if str(t[id].get("zone", "")) == zone:
			liste.append(str(id))
	return liste


static func enigmes_resolues() -> int:
	var n := 0
	for id in Donnees.table("terrain", "enigmes"):
		if Partie.drapeaux.get("enigme_" + str(id), false):
			n += 1
	return n


static func obstacles_ouverts() -> int:
	var n := 0
	for id in Donnees.table("terrain", "obstacles"):
		if Partie.drapeaux.get("terrain_" + str(id), false):
			n += 1
	return n
