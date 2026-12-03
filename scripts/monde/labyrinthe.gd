extends RefCounted
## Labyrinthe des zones sauvages (SUIVI P-30) : une grille de n × n cellules, un arbre couvrant
## tiré au hasard (chaque cellule atteignable par un seul chemin), puis quelques murs ouverts
## en plus pour faire des boucles. Les impasses (cellules à une seule sortie) reçoivent les
## récompenses du détour. Tout dépend de la graine : la même zone a toujours le même plan.
##
## Une cellule est un Vector2i (colonne, ligne). Une arête est [a, b] avec a < b (ordre x puis y).


## Rend {n, ouverts: Array[[a, b]], fermes: Array[[a, b]], impasses: Array[Vector2i]}.
static func generer(n: int, graine: int, boucles := 2) -> Dictionary:
	var h := RandomNumberGenerator.new()
	h.seed = graine
	var vu := {}
	var ouverts := {}
	var pile: Array[Vector2i] = [Vector2i(h.randi_range(0, n - 1), h.randi_range(0, n - 1))]
	vu[pile[0]] = true
	while not pile.is_empty():
		var c: Vector2i = pile.back()
		var libres: Array[Vector2i] = []
		for v in voisins(c, n):
			if not vu.has(v):
				libres.append(v)
		if libres.is_empty():
			pile.pop_back()
			continue
		var s: Vector2i = libres[h.randi_range(0, libres.size() - 1)]
		vu[s] = true
		ouverts[_cle(c, s)] = true
		pile.append(s)
	# Quelques murs en moins : des boucles, pour qu'un chemin ne soit pas toujours le seul.
	var fermes: Array = []
	for e in toutes_aretes(n):
		if not ouverts.has(_cle(e[0], e[1])):
			fermes.append(e)
	var faites := 0
	while faites < boucles and not fermes.is_empty():
		var i := h.randi_range(0, fermes.size() - 1)
		var e: Array = fermes[i]
		fermes.remove_at(i)
		ouverts[_cle(e[0], e[1])] = true
		faites += 1
	var liste_ouverts: Array = []
	for k in ouverts:
		liste_ouverts.append(_de_cle(k))
	var impasses: Array[Vector2i] = []
	for y in n:
		for x in n:
			var c := Vector2i(x, y)
			if degre(c, liste_ouverts) == 1:
				impasses.append(c)
	return {"n": n, "ouverts": liste_ouverts, "fermes": fermes, "impasses": impasses}


static func voisins(c: Vector2i, n: int) -> Array[Vector2i]:
	var r: Array[Vector2i] = []
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var v: Vector2i = c + d
		if v.x >= 0 and v.y >= 0 and v.x < n and v.y < n:
			r.append(v)
	return r


static func toutes_aretes(n: int) -> Array:
	var r: Array = []
	for y in n:
		for x in n:
			if x + 1 < n:
				r.append([Vector2i(x, y), Vector2i(x + 1, y)])
			if y + 1 < n:
				r.append([Vector2i(x, y), Vector2i(x, y + 1)])
	return r


static func degre(c: Vector2i, ouverts: Array) -> int:
	var k := 0
	for e in ouverts:
		if e[0] == c or e[1] == c:
			k += 1
	return k


## Cellules atteignables depuis « depart » en passant par les arêtes ouvertes.
static func atteignables(depart: Vector2i, ouverts: Array) -> Dictionary:
	var vu := {depart: true}
	var file: Array = [depart]
	while not file.is_empty():
		var c: Vector2i = file.pop_front()
		for e in ouverts:
			var autre = e[1] if e[0] == c else (e[0] if e[1] == c else null)
			if autre != null and not vu.has(autre):
				vu[autre] = true
				file.append(autre)
	return vu


static func _cle(a: Vector2i, b: Vector2i) -> String:
	var p := a if (a.y < b.y or (a.y == b.y and a.x < b.x)) else b
	var q := b if p == a else a
	return "%d,%d|%d,%d" % [p.x, p.y, q.x, q.y]


static func _de_cle(k: String) -> Array:
	var m := k.split("|")
	var a := m[0].split(",")
	var b := m[1].split(",")
	return [Vector2i(int(a[0]), int(a[1])), Vector2i(int(b[0]), int(b[1]))]


## Contenu des coffres d'une zone : une récompense par impasse, dans l'ordre de la liste. S'il y a plus de
## récompenses que d'impasses (Combe aux fougères, Taillis moussu : 2 impasses pour 3), les dernières
## s'ajoutent aux coffres déjà posés, à tour de rôle, quantités additionnées : rien n'est perdu ni ajouté,
## le total de la zone reste le même. Moins de récompenses que d'impasses : la liste telle quelle.
static func repartir_recompenses(liste: Array, nb_impasses: int) -> Array:
	if nb_impasses <= 0 or liste.size() <= nb_impasses:
		return liste.duplicate(true)
	var coffres: Array = []
	for i in nb_impasses:
		coffres.append((liste[i] as Dictionary).duplicate(true))
	for j in range(nb_impasses, liste.size()):
		var c: Dictionary = coffres[(j - nb_impasses) % nb_impasses]
		var r: Dictionary = liste[j]
		for cle in r:
			c[cle] = int(c.get(cle, 0)) + int(r[cle])
	return coffres
