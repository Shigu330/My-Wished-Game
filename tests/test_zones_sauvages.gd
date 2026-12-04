extends SceneTree
## Zones sauvages (SUIVI P-30) : chaque zone de donnees/zones_sauvages.json a un tronçon dans
## etages.json, un plan connexe (toute cellule atteignable), au moins 2 impasses avec une
## récompense, un coffre dans chaque impasse (P-140) et au moins 1 boucle ; ses groupes, modèles et objets existent ; les bêtes de sa
## vie sont de l'élément de son étage (D-4). Les zones sauvages n'ouvrent aucun raccourci entre
## deux tronçons que l'étage sépare exprès (bords fermés : palissade du Poste, Nid des Hauts-Vents…).
## Lancer : godot --headless --path . -s tests/test_zones_sauvages.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const ELEMENT_ETAGE := {"etage_1": "flore", "etage_2": "eau", "etage_3": "terre", "etage_4": "feu",
	"etage_5": "vent", "etage_6": "foudre", "etage_7": "faune"}

var echecs: PackedStringArray = []
var nb := 0


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	var L = load("res://scripts/monde/labyrinthe.gd")
	var Et = load("res://scripts/monde/etages.gd")
	D.assurer()
	# Le labyrinthe seul : même graine, même plan ; arbre couvrant + boucles.
	var p1: Dictionary = L.generer(5, 42, 2)
	var p2: Dictionary = L.generer(5, 42, 2)
	verifier("Même graine, même plan", str(p1.ouverts) == str(p2.ouverts))
	verifier("Arbre couvrant + 2 boucles = 26 passages", p1.ouverts.size() == 26, str(p1.ouverts.size()))
	var zones: Dictionary = D.table("zones_sauvages", "zones")
	verifier("Des zones sauvages existent", zones.size() >= 6, str(zones.size()))
	var groupes: Dictionary = D.table("groupes", "groupes")
	var modeles: Dictionary = D.table("modeles", "modeles")
	var objets: Dictionary = D.table("objets", "objets")
	var animaux: Dictionary = D.table("animaux", "animaux")
	for cle in zones:
		var z: Dictionary = zones[cle]
		var id_etage := str(cle).get_slice("/", 0)
		var id_t := str(cle).get_slice("/", 1)
		var t := {}
		for x in Et.troncons(id_etage):
			if x.id == id_t:
				t = x
		verifier("%s : tronçon dans etages.json" % cle, not t.is_empty() and ResourceLoader.exists(str(t.get("scene", ""))))
		var n := int(z.get("cellules", 5))
		var plan: Dictionary = L.generer(n, int(z.get("graine", 1)), int(z.get("boucles", 2)))
		var vu: Dictionary = L.atteignables(Vector2i(0, 0), plan.ouverts)
		verifier("%s : toutes les cellules sont atteignables" % cle, vu.size() == n * n, "%d / %d" % [vu.size(), n * n])
		verifier("%s : au moins 1 boucle" % cle, plan.ouverts.size() >= n * n, "%d passages" % plan.ouverts.size())
		var recompenses: Array = z.get("recompenses", [])
		verifier("%s : au moins 2 impasses récompensées" % cle, mini(plan.impasses.size(), recompenses.size()) >= 2,
			"%d impasses, %d récompenses" % [plan.impasses.size(), recompenses.size()])
		# P-140 : chaque impasse a son coffre (sinon le détour ne mène à rien, essai E-6).
		verifier("%s : un coffre dans chaque impasse" % cle, recompenses.size() >= plan.impasses.size(),
			"%d impasses, %d récompenses" % [plan.impasses.size(), recompenses.size()])
		# Toute la récompense est posée (Combe, Taillis : 2 impasses pour 3 récompenses, la 3e manquait) :
		# les coffres contiennent exactement le total de la liste, rien de perdu ni d'ajouté.
		var coffres: Array = L.repartir_recompenses(recompenses, plan.impasses.size())
		var tot_liste := {}
		var tot_coffres := {}
		for r in recompenses:
			for o in r:
				tot_liste[o] = int(tot_liste.get(o, 0)) + int(r[o])
		for r in coffres.slice(0, plan.impasses.size()):
			for o in r:
				tot_coffres[o] = int(tot_coffres.get(o, 0)) + int(r[o])
		verifier("%s : toute la récompense est dans les coffres posés (même total)" % cle, tot_liste == tot_coffres,
			"liste %s, coffres %s" % [str(tot_liste), str(tot_coffres)])
		var manquants: PackedStringArray = []
		for g in z.get("groupes", []):
			if not groupes.has(g):
				manquants.append("groupe " + str(g))
			else:
				for e in groupes[g].get("ennemis", []):
					var a := str(e.get("animal", "")) if e is Dictionary else ""
					if a != "" and str(animaux.get(a, {}).get("affinite", "")) != ELEMENT_ETAGE.get(id_etage, ""):
						manquants.append("%s hors élément (%s)" % [a, g])
		for m in z.get("murs", []) + z.get("decor", []):
			if not modeles.has(m) and m != "arbre":
				manquants.append("modèle " + str(m))
		for r in recompenses:
			for o in r:
				if o != "eclats" and not objets.has(o):
					manquants.append("objet " + str(o))
		for b in z.get("vie", {}).get("faune_sol", []) + z.get("vie", {}).get("faune_air", []):
			if str(animaux.get(str(b[0]), {}).get("affinite", "")) != ELEMENT_ETAGE.get(id_etage, ""):
				manquants.append("bête %s hors élément" % b[0])
		for k in z.get("vie", {}):
			if str(k).begins_with("couleur") and not Color.html_is_valid(str(z.vie[k])):
				manquants.append("couleur %s" % k)
		verifier("%s : groupes, modèles, objets et bêtes valides" % cle, manquants.is_empty(), ", ".join(manquants))
	# Aucun raccourci : deux tronçons écrits à la main reliés par des zones sauvages doivent
	# déjà se toucher par un bord ouvert.
	for id_etage in ELEMENT_ETAGE:
		var liste: Array = Et.troncons(id_etage)
		var sauvages := {}
		var fermes := {}
		for t in liste:
			if zones.has("%s/%s" % [id_etage, t.id]):
				sauvages[t.id] = true
				fermes[t.id] = zones["%s/%s" % [id_etage, t.id]].get("bords_fermes", [])
			else:
				fermes[t.id] = _bords_fermes_du_script(str(t.scene))
		var ouverts := {}
		for a in liste:
			ouverts[a.id] = []
			for b in liste:
				var cote := _cote_vers(a.origine, b.origine, a.taille)
				if cote != "" and not cote in fermes[a.id] and not _oppose(cote) in fermes[b.id]:
					ouverts[a.id].append(b.id)
		var raccourcis: PackedStringArray = []
		var isolees: PackedStringArray = []
		for a in liste:
			if sauvages.has(a.id):
				continue
			# Les tronçons écrits à la main qu'on atteint depuis « a » par des zones sauvages seulement.
			var vu := {a.id: true}
			var file: Array = ouverts[a.id].filter(func(x): return sauvages.has(x))
			for x in file:
				vu[x] = true
			while not file.is_empty():
				var c: String = file.pop_front()
				for v in ouverts[c]:
					if vu.has(v):
						continue
					vu[v] = true
					if sauvages.has(v):
						file.append(v)
					elif not v in ouverts[a.id]:
						raccourcis.append("%s → %s" % [a.id, v])
		for s in sauvages:
			if ouverts[s].is_empty():
				isolees.append(s)
		verifier("%s : aucun raccourci par les zones sauvages" % id_etage, raccourcis.is_empty(), ", ".join(raccourcis))
		verifier("%s : chaque zone sauvage a une entrée" % id_etage, isolees.is_empty(), ", ".join(isolees))



## Le répit se vérifie à la première image : il faut une zone dans l'arbre de scène.
var _fait := false


func _process(_delta: float) -> bool:
	if _fait:
		return false
	_fait = true
	# Répit à la sortie d'un combat (P-38) : aucune rencontre ne se lance pendant REPIT_MS.
	var Partie = load("res://scripts/systeme/partie.gd")
	var zone_test = load("res://scripts/monde/zones/sauvage.gd").new()
	var faux_heros := GDScript.new()
	faux_heros.source_code = "extends CharacterBody3D\nvar bloque := false\n"
	faux_heros.reload()
	var heros_test = faux_heros.new()
	zone_test.heros = heros_test
	root.add_child(zone_test)
	# Le répit s'arme une fois la zone en place, comme dans le jeu (etage.gd › reprendre_apres_combat : l'étage
	# est déjà bâti). P-221 : armé avant, il s'usait pendant le chargement du script de zone, qui dure plus de
	# 3 s sur le PC avec les vrais modèles (2,7 s de chargement + 0,5 s de construction mesurées) : le test
	# n'échouait que là, jamais sur GitHub.
	Partie.repit_jusqu = Time.get_ticks_msec() + Partie.REPIT_MS
	verifier("Répit : pas de rencontre juste après un combat", Partie.en_repit() and not zone_test.lancer_rencontre("x", "flore_cerfs"))
	Partie.repit_jusqu = 0
	verifier("Répit : fini, il ne bloque plus rien", not Partie.en_repit())
	zone_test.free()
	heros_test.free()
	print("%d tests, %d échec(s)" % [nb, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
	return false


## Le côté de « a » qui touche « b » (tronçons carrés de même taille), ou "".
func _cote_vers(a: Vector3, b: Vector3, taille: float) -> String:
	var d := b - a
	if is_equal_approx(absf(d.x), taille) and is_zero_approx(d.z):
		return "est" if d.x > 0 else "ouest"
	if is_equal_approx(absf(d.z), taille) and is_zero_approx(d.x):
		return "sud" if d.z > 0 else "nord"
	return ""


func _oppose(cote: String) -> String:
	return {"nord": "sud", "sud": "nord", "est": "ouest", "ouest": "est"}[cote]


## Les bords fermés d'une zone écrite à la main, lus dans son script (bords_fermes = [...]).
func _bords_fermes_du_script(scene: String) -> Array:
	var texte := FileAccess.get_file_as_string(scene)
	var m := RegEx.create_from_string('path="(res://scripts/[^"]+\\.gd)"').search(texte)
	if m == null:
		return []
	var source := FileAccess.get_file_as_string(m.get_string(1))
	var r := RegEx.create_from_string('bords_fermes = \\[([^\\]]*)\\]').search(source)
	if r == null:
		return []
	var liste: Array = []
	for c in RegEx.create_from_string('"(\\w+)"').search_all(r.get_string(1)):
		liste.append(c.get_string(1))
	return liste
