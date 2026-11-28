extends RefCounted
## Relations entre éléments, d'après la « Boussole des éléments ».
## Chaque élément de la cible donne des points ; le total fixe l'effet.

const NOMS := {
	"neutre": "Neutre", "feu": "Feu", "vent": "Vent", "foudre": "Foudre",
	"eau": "Eau", "flore": "Flore", "terre": "Terre", "faune": "Faune",
}

const COULEURS := {
	"neutre": Color(0.75, 0.75, 0.75), "feu": Color(0.86, 0.33, 0.16), "vent": Color(0.45, 0.70, 0.78),
	"foudre": Color(0.85, 0.68, 0.10), "eau": Color(0.25, 0.45, 0.85), "flore": Color(0.25, 0.60, 0.32),
	"terre": Color(0.55, 0.40, 0.25), "faune": Color(0.70, 0.28, 0.45),
}

# Points par relation : domine +1, légère faiblesse +0,5, ne prend pas −1, nourrit −2.
const D := 1.0
const L := 0.5
const N := -1.0
const F := -2.0

## RELATIONS[attaque][cible] = points (absent = 0, normal).
const RELATIONS := {
	"feu": {"faune": D, "feu": N, "eau": N, "flore": D, "terre": N},
	"vent": {"faune": F, "feu": F, "vent": N, "foudre": F, "eau": F, "flore": D, "terre": N},
	"foudre": {"faune": D, "feu": F, "foudre": N, "vent": L, "eau": D, "terre": N},
	"eau": {"faune": F, "feu": D, "eau": N, "flore": F},
	"flore": {"faune": F, "feu": F, "eau": D, "flore": N, "terre": D},
	"faune": {"flore": D, "faune": N},
	"terre": {"feu": D, "vent": N, "foudre": D, "flore": F, "terre": N},
}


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
