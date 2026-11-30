extends RefCounted
## Relations entre éléments, d'après la « Boussole des éléments ».
## Les données viennent de donnees/elements.json (modifiable par les mods).
## Chaque élément de la cible donne des points ; le total fixe l'effet.

const Donnees := preload("res://scripts/systeme/donnees.gd")

static var NOMS := {}
static var COULEURS := {}
## RELATIONS[attaque][cible] = points (absent = 0, normal).
static var RELATIONS := {}


static func charger() -> void:
	NOMS = {}
	COULEURS = {}
	RELATIONS = {}
	for id in Donnees.table("elements", "elements"):
		var e: Dictionary = Donnees.entree("elements", "elements", id)
		NOMS[id] = e.get("nom", id)
		COULEURS[id] = Donnees.couleur(e.get("couleur"), Color(0.75, 0.75, 0.75))
	# Option Daltonisme : une palette où chaque paire d'éléments reste distincte.
	var dalto := str(load("res://scripts/systeme/options.gd").valeur("daltonisme", "aucun"))
	var palette: Dictionary = Donnees.table("elements", "palettes_daltonisme").get(dalto, {})
	for id in palette:
		COULEURS[id] = Donnees.couleur(palette[id], COULEURS.get(id, Color(0.75, 0.75, 0.75)))
	var points := Donnees.table("elements", "points")
	var rel := Donnees.table("elements", "relations")
	for att in rel:
		RELATIONS[att] = {}
		for cible in rel[att]:
			RELATIONS[att][cible] = float(points.get(rel[att][cible], 0.0))
	if not NOMS.has("neutre"):
		NOMS["neutre"] = "Neutre"
		COULEURS["neutre"] = Color(0.75, 0.75, 0.75)


static func nom(e: String) -> String:
	if e == "heros":
		return "Élément du héros"
	return NOMS.get(e, e.capitalize())


static func couleur(e: String) -> Color:
	if COULEURS.is_empty():
		charger()
	return COULEURS.get(e, Color(0.75, 0.75, 0.75))


static func points(element_attaque: String, elements_cible: Array) -> float:
	var total := 0.0
	var table: Dictionary = RELATIONS.get(element_attaque, {})
	for e in elements_cible:
		total += table.get(e, 0.0)
	return total


## Multiplicateur de dégâts. Négatif = la cible est nourrie (soignée).
static func multiplicateur(element_attaque: String, elements_cible: Array) -> float:
	if element_attaque == "neutre":
		return 1.0
	var t := points(element_attaque, elements_cible)
	if t >= 2.0:
		return 2.0
	if t >= 1.0:
		return 1.5
	if t >= 0.5:
		return 1.2
	if t > -0.5:
		return 1.0
	if t > -1.0:
		return 0.8
	if t > -2.0:
		return 0.5
	return -1.0
