extends RefCounted
## Arrondi des stats entières sous un pourcentage (SUIVI P-144) : un bonus ou un malus en % ne vaut jamais
## 0 point. Avant, « Pieds légers » (VIT +6 %) sur une VIT d'une dizaine ne changeait rien : la fiche
## promettait +6 % et la VIT ne bougeait pas, parce que la somme des % était arrondie une seule fois.
## Comme dans les RPG classiques à stats entières (dégâts minimum de 1), chaque source de % vaut sa part
## arrondie, et au moins 1 point (+1 pour un bonus, −1 pour un malus) : on voit ce que chaque source donne.
## Les ennemis suivent la même règle (renforts de l'Empire, traits des bêtes) : aucune difficulté ne baisse.


## Points de chaque source de % sur la valeur « brut » : part arrondie, jamais 0 pour un % non nul.
static func parts(brut: float, pcts: Array) -> Array:
	var r: Array = []
	for p in pcts:
		var v := float(p)
		var pts := int(round(brut * v))
		if pts == 0 and v != 0.0 and brut > 0.0:
			pts = 1 if v > 0.0 else -1
		r.append(pts)
	return r


## Total arrondi de « brut » augmenté de « pct » (0,06 = +6 %) venu d'une seule source : au moins 1, et
## jamais égal à brut si pct ≠ 0.
static func stat_pct(brut: float, pct: float) -> int:
	var pts: int = parts(brut, [pct])[0]
	return maxi(1, int(round(brut)) + pts)
