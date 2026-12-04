## Échelle des modèles (plan studio, temps 1b, étape é10 ; bible de style, section 5a) : chaque modèle du jeu
## (donnees/modeles.json, et donnees/meshy.json : modeles et apparences) appartient à une famille de
## donnees/echelle.json, et sa hauteur en jeu tombe dans la fourchette de cette famille. Un modèle sans famille,
## une fourchette dépassée ou une forme légendaire qui n'a pas 1,5 fois la taille de sa bête font échouer le test,
## sauf les écarts déjà notés au plan (« ecarts_a_corriger »), qui doivent disparaître de la liste une fois corrigés.
## Lancer : godot --headless --path . -s tests/test_echelle_familles.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne lit que des fichiers de données : ni sauvegarde ni options (Partie.sans_sauvegarde posé par principe).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _json(chemin: String) -> Dictionary:
	var d = JSON.parse_string(FileAccess.get_file_as_string(chemin))
	return d if d is Dictionary else {}


## Hauteur en jeu de chaque modèle : le réglage Meshy s'il y en a un, sinon modeles.json. Les apparences Meshy
## (héros, soldats) sont rangées sous « apparence:clé ». null : pas de hauteur.
static func hauteurs(modeles: Dictionary, meshy: Dictionary) -> Dictionary:
	var h := {}
	for k in modeles:
		if modeles[k] is Dictionary:
			h[k] = modeles[k].get("hauteur")
	var mm: Dictionary = meshy.get("modeles", {})
	for k in mm:
		if not mm[k] is Dictionary:
			continue
		var r = (mm[k] as Dictionary).get("reglages", {})
		if r is Dictionary and r.has("hauteur"):
			h[k] = r.hauteur
		elif not h.has(k):
			h[k] = null
	var ap: Dictionary = meshy.get("apparences", {})
	for k in ap:
		if ap[k] is Dictionary:
			h["apparence:" + k] = ap[k].get("hauteur")
	return h


## La famille d'un modèle et sa fourchette [min, max], ou {"legendaire": base} pour une forme légendaire,
## {"hors": raison} s'il est hors familles, {} s'il n'a pas de famille.
static func famille(cle: String, echelle: Dictionary, combattants: Dictionary, h: Dictionary) -> Dictionary:
	var fam: Dictionary = echelle.get("familles", {})
	for f in fam:
		if cle in (fam[f].get("modeles", []) as Array):
			return {"famille": f, "min": float(fam[f].min), "max": float(fam[f].max)}
	var hors: Dictionary = echelle.get("hors_familles", {})
	if hors.has(cle):
		return {"hors": str(hors[cle])}
	var regles: Dictionary = echelle.get("regles", {})
	if cle.begins_with("pnj_") or cle.begins_with("apparence:"):
		return {"famille": "humains", "min": float(regles.humains.min), "max": float(regles.humains.max)}
	var suffixe := str(regles.legendaires.suffixe)
	if cle.ends_with(suffixe):
		return {"legendaire": cle.trim_suffix(suffixe)}
	var c = combattants.get(cle)
	if c is Dictionary and c.has("gardien"):
		return {"famille": "gardiens", "min": float(regles.gardiens.min), "max": float(regles.gardiens.max)}
	return {}


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var echelle := _json("res://donnees/echelle.json")
	var modeles: Dictionary = _json("res://donnees/modeles.json").get("modeles", {})
	var meshy := _json("res://donnees/meshy.json")
	var cb := _json("res://donnees/combattants.json")
	var combattants: Dictionary = cb.get("combattants", cb)
	verifier("Les fichiers se lisent (échelle, modèles, Meshy, combattants)",
		not echelle.is_empty() and not modeles.is_empty() and not meshy.is_empty() and not combattants.is_empty())

	# Les familles elles-mêmes : fourchettes valides, aucun modèle dans deux familles, aucun nom inconnu.
	var h := hauteurs(modeles, meshy)
	var vus := {}
	var doubles: PackedStringArray = []
	var inconnus: PackedStringArray = []
	var fourchettes_ok := true
	for f in echelle.familles:
		var fa: Dictionary = echelle.familles[f]
		fourchettes_ok = fourchettes_ok and float(fa.min) > 0.0 and float(fa.min) < float(fa.max)
		for k in fa.modeles:
			if vus.has(k):
				doubles.append(k)
			vus[k] = true
			if not h.has(k):
				inconnus.append(k)
	verifier("Fourchettes valides (min > 0 et min < max)", fourchettes_ok)
	verifier("Aucun modèle dans deux familles", doubles.is_empty(), ", ".join(doubles))
	verifier("Chaque modèle nommé dans une famille existe", inconnus.is_empty(), ", ".join(inconnus))

	# Chaque modèle : une famille, une hauteur, dans la fourchette.
	var sans_famille: PackedStringArray = []
	var sans_hauteur: PackedStringArray = []
	var ecarts := {}
	var regle_leg: Dictionary = echelle.regles.legendaires
	var nb_familles := 0
	var nb_leg := 0
	for k in h:
		var f := famille(k, echelle, combattants, h)
		if f.is_empty():
			sans_famille.append("%s (%s m)" % [k, str(h[k])])
			continue
		if f.has("hors"):
			continue
		if f.has("legendaire"):
			nb_leg += 1
			var base = h.get(f.legendaire)
			if base == null or h[k] == null:
				ecarts[k] = "forme légendaire sans bête ou sans hauteur"
				continue
			var attendu := float(base) * float(regle_leg.rapport)
			if absf(float(h[k]) - attendu) > float(regle_leg.ecart):
				ecarts[k] = "%.2f m, attendu %.2f (1,5 × %.2f)" % [float(h[k]), attendu, float(base)]
			continue
		nb_familles += 1
		if h[k] == null:
			sans_hauteur.append(k)
		elif float(h[k]) < f.min or float(h[k]) > f.max:
			ecarts[k] = "%.2f m hors de %s (%.2f à %.2f)" % [float(h[k]), f.famille, f.min, f.max]
	print("   %d modèles rangés en familles, %d formes légendaires, %d hors familles." % [nb_familles, nb_leg,
		(echelle.hors_familles as Dictionary).size()])
	verifier("Chaque modèle du jeu a une famille (sinon l'ajouter à donnees/echelle.json)", sans_famille.is_empty(), ", ".join(sans_famille))
	verifier("Chaque modèle rangé a une hauteur", sans_hauteur.is_empty(), ", ".join(sans_hauteur))
	var connus: Dictionary = echelle.get("ecarts_a_corriger", {})
	var nouveaux: PackedStringArray = []
	for k in ecarts:
		if not connus.has(k):
			nouveaux.append("%s : %s" % [k, ecarts[k]])
	verifier("Chaque hauteur dans la fourchette de sa famille (hors écarts notés au plan)", nouveaux.is_empty(), " ; ".join(nouveaux))
	var corriges: PackedStringArray = []
	for k in connus:
		if not k.begins_with("_") and not ecarts.has(k):
			corriges.append(k)
	verifier("Aucun écart noté n'est déjà corrigé (sinon l'enlever de la liste)", corriges.is_empty(), ", ".join(corriges))
	for k in connus:
		if not k.begins_with("_"):
			print("   écart noté : %s : %s" % [k, connus[k]])

	# Repères de la bible : héros et soldats, et des exemples tirés du tableau.
	verifier("Héros entre 1,65 et 1,85 m (Kael et Sena 1,65 ; Aren 1,85)",
		h.get("apparence:kael") == 1.65 and h.get("apparence:sena") == 1.65 and h.get("apparence:aren") == 1.85)
	verifier("Fleurs jamais plus haut que la hanche (0,9 m)", float(h.get("fleurs", 9)) <= 0.9 and float(h.get("fleurs_violettes", 9)) <= 0.9)
	# Les fourchettes de la bible et celles des données ne divergent pas.
	var bible := FileAccess.get_file_as_string("res://docs/conception/13-bible-de-style.md")
	var absentes: PackedStringArray = []
	for f in echelle.familles:
		var fa: Dictionary = echelle.familles[f]
		var ligne := "| %s | %s à %s m" % [str(fa.nom).get_slice(" (", 0), _fr(fa.min), _fr(fa.max)]
		if not bible.contains(ligne):
			absentes.append(ligne)
	verifier("Chaque famille a sa ligne, avec la même fourchette, dans la bible de style (5a)", absentes.is_empty(), " ; ".join(absentes))

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)


## 0.5 → « 0,5 », 4.0 → « 4 » : comme dans la bible.
static func _fr(x) -> String:
	var s := str(snappedf(float(x), 0.01))
	if s.ends_with(".0"):
		s = s.trim_suffix(".0")
	return s.replace(".", ",")
