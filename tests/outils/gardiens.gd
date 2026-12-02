extends RefCounted
## Gardiens (SUIVI P-18), le calcul : pour chacun des 7 gardiens, le simulateur joue des compositions types
## (chaque héros seul avec sa créature, au niveau du gardien ; puis Kael en changeant UNE chose : créature
## éveillée à l'élément qui frappe le gardien, Kael en rangée arrière, Kael sans Voie de soin) et relève ce qui
## fait gagner ou perdre : victoires, durée, statuts posés par le gardien, éléments qui ont porté, chutes de
## Moral. Même IA simple que tests/simulateur_equilibrage.gd. Ne change rien aux gardiens.
## Utilisé par tests/outil_gardiens.gd (rapport) et tests/test_outils_rapports.gd (vérification courte).

const GARDIENS := [["mere_racine", 6, "La Mère-Racine"], ["ondoire", 10, "Ondoire"], ["le_mur", 13, "Le Mur"],
	["fosse_molosse", 16, "Le Molosse de braise"], ["haute_aile", 19, "Haute-Aile"], ["coeur_orage", 22, "Le Cœur-d'Orage"], ["ainee", 24, "L'Aînée"]]
const SEC := {"aren": ["lame", "guerisseur"], "kael": ["rempart", "guerisseur"], "lys": ["lame", "heraut"], "sena": ["lame", "guerisseur"]}
const BETES := {"aren": "tortue", "kael": "renard_roux", "lys": "rainette", "sena": "aigle_royal"}
const ELEMENTS := ["feu", "eau", "flore", "terre", "vent", "foudre", "faune"]
## Au-delà, le combat est compté perdu (repousse plus forte que les dégâts).
const MAX_ACTIONS := 400

var P; var V; var Cr; var R; var El
var arene = null


func _init() -> void:
	P = load("res://scripts/systeme/partie.gd")
	V = load("res://scripts/systeme/voies.gd")
	Cr = load("res://scripts/creatures/creature.gd")
	R = load("res://scripts/combat/regles.gd")
	El = load("res://scripts/combat/elements.gd")


## Les compositions jouées : [nom, héros, variante].
static func compositions(courtes := false) -> Array:
	if courtes:
		return [["Kael et son renard", "kael", ""]]
	return [["Aren et sa tortue", "aren", ""], ["Kael et son renard", "kael", ""], ["Lys et sa rainette", "lys", ""], ["Sena et son aigle", "sena", ""],
		["Kael, créature à l'élément fort", "kael", "eveil"], ["Kael en rangée arrière", "kael", "arriere"], ["Kael sans Voie de soin", "kael", "sans_soin"]]


## Joue tout et rend [{gardien, nom, compositions: [{nom, victoires, n, actions, pv, statuts, elements, moral}]}].
func calculer(arbre: SceneTree, graines := 2, seulement := "", courtes := false) -> Array:
	P._charge = true
	P.sans_sauvegarde = true
	P.emplacement = 9
	P.mode_solo = "seul"
	P.simulation = true
	load("res://scripts/systeme/donnees.gd").assurer()
	El.charger()
	var ancien := Engine.time_scale
	Engine.time_scale = 30.0
	var res: Array = []
	for g in GARDIENS:
		if seulement != "" and g[0] != seulement:
			continue
		var bloc := {"gardien": g[0], "nom": g[2], "niveau": g[1], "compositions": []}
		for c in compositions(courtes):
			var r := {"nom": c[0], "victoires": 0, "n": 0, "actions": 0, "pv": 0.0, "statuts": {}, "elements_gardien": {}, "elements_heros": {}, "moral": 0, "eveil": ""}
			for graine in range(1, graines + 1):
				await _un_combat(arbre, g, c, graine, r)
			bloc.compositions.append(r)
		res.append(bloc)
	Engine.time_scale = ancien
	return res


func _un_combat(arbre: SceneTree, g: Array, c: Array, graine: int, r: Dictionary) -> void:
	var h: String = c[1]
	P.reinitialiser()
	P.simulation = true
	P.mode_solo = "seul"
	P.heros = {}
	P.equipe = [h]
	var e = V.etat(h)
	e.niveau = int(g[1])
	e.secondaires = SEC[h].duplicate()
	if c[2] == "sans_soin":
		e.secondaires = SEC[h].filter(func(x): return x != "guerisseur") + ["lame" if h != "lys" else "rempart"]
		if e.voie == "guerisseur":
			e.voie = "lame"
	if c[2] == "arriere":
		e["rangee"] = "arriere"  # Voies.fiche lit etat.rangee
	var cr = Cr.nouvelle(BETES[h])
	for k in int(g[1]) - 1:
		Cr.monter_niveau(cr)
	if c[2] == "eveil":
		var el := _element_fort(str(g[0]))
		r.eveil = el
		cr.eveil = el
		cr.forme = {"type": "pure", "elements": [el]}
	P.etat_heros(h).creature = cr
	P.inventaire = {"baume": 3}
	P.pv_manquants = {}
	P.combat_groupe = str(g[0])
	P.combat_graine = graine
	arene = load("res://scenes/combat/arene.tscn").instantiate()
	arbre.root.add_child(arene)
	var images := 0
	var a_craque := false
	while not arene._fini and arene.historique.size() <= MAX_ACTIONS and images < 40000:
		await arbre.process_frame
		images += 1
		if arene._c_au_menu != null and not arene._fini:
			_jouer(arene._c_au_menu)
		for x in arene.combattants:
			if x.camp == "heros" and x.vivant() and x.etat_moral() != "normal":
				a_craque = true
	var gagne: bool = arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant()).is_empty()
	var hp = arene.combattants.filter(func(x): return x.camp == "heros" and not x.creature)[0]
	r.n += 1
	r.victoires += 1 if gagne else 0
	r.actions += arene.historique.size()
	r.pv += maxf(0.0, float(hp.pv)) / float(hp.pv_max)
	r.moral += 1 if a_craque else 0
	# Ce que le gardien a posé (statuts) et ses éléments ; les éléments des coups des héros.
	for a in arene.historique:
		if int(a.get("acteur", -1)) < 0 or int(a.acteur) >= arene.combattants.size():
			continue
		var acteur = arene.combattants[int(a.acteur)]
		if a.get("charge", false) and acteur.camp == "ennemis":
			r.statuts["charge " + str(a.competence)] = int(r.statuts.get("charge " + str(a.competence), 0)) + 1
			continue
		var comp: Dictionary = arene.COMPETENCES.get(str(a.competence), {})
		if comp.is_empty():
			continue
		var el := str(comp.get("element", "neutre"))
		if acteur.camp == "ennemis":
			r.elements_gardien[el] = int(r.elements_gardien.get(el, 0)) + 1
			# Statuts : ce que ses compétences posent sur les héros (affaiblissements, altérations, Moral).
			var sur_heros: bool = int(a.get("cible", -1)) >= 0 and int(a.cible) < arene.combattants.size() and arene.combattants[int(a.cible)].camp == "heros"
			for ef in comp.get("effets", []):
				var id := str(ef.get("id", ef.get("stat", ef.get("alteration", ""))))
				if id != "" and (sur_heros or comp.get("zone", false) or float(ef.get("valeur", -1.0)) < 0.0):
					r.statuts[id] = int(r.statuts.get(id, 0)) + 1
			if comp.has("moral"):
				r.statuts["Moral"] = int(r.statuts.get("Moral", 0)) + 1
		elif comp.get("type", "") == "degats":
			r.elements_heros[el] = int(r.elements_heros.get(el, 0)) + 1
	arene.queue_free()
	await arbre.process_frame


## L'élément qui frappe le plus fort le gardien (multiplicateur le plus haut contre ses éléments).
func _element_fort(groupe: String) -> String:
	var D = load("res://scripts/systeme/donnees.gd")
	var g: Dictionary = D.entree("groupes", "groupes", groupe)
	var els: Array = []
	for e in g.get("ennemis", []):
		var id := str(e.get("id", e.get("animal", ""))) if e is Dictionary else str(e)
		var en: Dictionary = D.entree("combattants", "combattants", id)
		for x in en.get("elements", []):
			if str(x) != "neutre":
				els.append(str(x))
	if els.is_empty():
		els = ["neutre"]
	var meilleur := "feu"
	var m := -1.0
	for el in ELEMENTS:
		var x := float(El.multiplicateur(el, els))
		if x > m:
			m = x
			meilleur = el
	return meilleur


# --- IA simple (la même que le simulateur d'équilibrage) ---

func _score(a, comp, cible) -> float:
	var r = R.prevoir(a, cible, comp)
	match comp.type:
		"degats":
			if r.nourrit: return -50.0
			var moy = (r.min + r.max) / 2.0 * r.touche / 100.0
			if comp.get("zone", false): moy *= 1.6
			if cible.has_meta("charge") and str(comp.get("element", "")) == str(cible.get_meta("charge").element): moy *= 2.5
			return moy + (30.0 if cible.pv <= r.max else 0.0)
		"soin":
			var manque = cible.pv_max - cible.pv
			return min(r.min, manque) * (2.0 if cible.pv < cible.pv_max * 0.4 else 0.6)
		"effet":
			for e in cible.effets:
				for ce in comp.get("effets", []):
					if e.id == ce.get("id", ""): return 0.0
			if comp.get("purge", false): return 25.0 if cible.effets.any(func(x): return x.valeur < 0.0) else -5.0
			if comp.has("jauge") or comp.has("moral"): return 8.0
			return 9.0 if a.camp == cible.camp else 8.0
	return 0.0


func _jouer(c) -> void:
	var meilleur = null
	var sc := -999.0
	for id in c.competences:
		if id == "apprivoiser" or id == "passer": continue
		if arene._silence_bloque(c, id): continue
		var comp = arene.COMPETENCES.get(id, {})
		if comp.is_empty(): continue
		var camp = c.camp if comp.cible == "allie" else "ennemis"
		var cibles = [c] if comp.cible == "soi" else arene._cibles_valides(c, comp, camp)
		for x in cibles:
			var s = _score(c, comp, x) + randf() * 3.0
			if id == "defendre": s = 2.0
			if s > sc:
				sc = s
				meilleur = [id, x]
	if not c.creature and c.pv < c.pv_max * 0.3 and int(P.inventaire.get("baume", 0)) > 0:
		arene.soumettre_action(arene._action(c, "objet_baume", c))
		return
	if meilleur == null:
		arene.soumettre_action(arene._action(c, "defendre", c))
		return
	arene.soumettre_action(arene._action(c, meilleur[0], meilleur[1]))


static func _top(d: Dictionary, n := 3) -> String:
	var cles := d.keys()
	cles.sort_custom(func(a, b): return int(d[a]) > int(d[b]))
	return ", ".join(cles.slice(0, n).map(func(k): return "%s ×%d" % [k, d[k]])) if not cles.is_empty() else "—"


## Écrit gardiens.md dans « dossier ». Rend [chemin, constats] : constats = paires de gardiens qui se battent pareil.
static func ecrire(res: Array, dossier: String) -> Array:
	DirAccess.make_dir_recursive_absolute(dossier)
	var md := "# Les 7 gardiens au simulateur (SUIVI P-18)\n\n"
	md += "Chaque gardien contre des compositions types (un héros seul et sa créature, au niveau du gardien), IA simple du simulateur. Puis Kael en changeant une seule chose. « Moral » : combats où le héros ou sa créature a été Ébranlé ou en Panique.\n\n"
	var signatures := {}
	for b in res:
		md += "## %s (niveau %d)\n\n| Composition | Victoires | Actions | PV du héros à la fin | Moral cassé | Statuts posés par le gardien | Éléments des coups des héros |\n|---|---|---|---|---|---|---|\n" % [b.nom, b.niveau]
		var statuts := {}
		var els := {}
		for c in b.compositions:
			md += "| %s%s | %d / %d | %d | %d %% | %d / %d | %s | %s |\n" % [c.nom, (" (%s)" % c.eveil) if c.eveil != "" else "", c.victoires, c.n, c.actions / maxi(1, c.n),
				int(100.0 * c.pv / maxf(1.0, c.n)), c.moral, c.n, _top(c.statuts), _top(c.elements_heros)]
			for k in c.statuts:
				statuts[k] = int(statuts.get(k, 0)) + int(c.statuts[k])
			for k in c.elements_gardien:
				els[k] = int(els.get(k, 0)) + int(c.elements_gardien[k])
		# Ce qui change l'issue : chaque variante de Kael comparée à Kael de base.
		var base: Dictionary = {}
		for c in b.compositions:
			if c.nom == "Kael et son renard":
				base = c
		var effets: PackedStringArray = []
		for c in b.compositions:
			if c.nom.begins_with("Kael") and c != base and not base.is_empty():
				var d: int = int(c.victoires) - int(base.victoires)
				effets.append("%s : %s%d victoire(s)" % [c.nom.trim_prefix("Kael, ").trim_prefix("Kael "), "+" if d >= 0 else "", d])
		md += "\nLe gardien frappe surtout en : %s. Statuts qu'il pose : %s.\n" % [_top(els), _top(statuts, 4)]
		if not effets.is_empty():
			md += "Ce qui change l'issue pour Kael : %s.\n" % "; ".join(effets)
		md += "\n"
		var top_s := statuts.keys()
		top_s.sort_custom(func(a, c2): return int(statuts[a]) > int(statuts[c2]))
		var top_e := els.keys()
		top_e.sort_custom(func(a, c2): return int(els[a]) > int(els[c2]))
		signatures[b.nom] = "%s|%s" % [",".join(top_s.slice(0, 2)), ",".join(top_e.slice(0, 1))]
	# Deux gardiens qui posent les mêmes statuts principaux avec le même élément : ils se battent pareil.
	var constats: PackedStringArray = []
	var noms := signatures.keys()
	for i in noms.size():
		for j in range(i + 1, noms.size()):
			if signatures[noms[i]] == signatures[noms[j]] and signatures[noms[i]] != "|":
				constats.append("%s et %s se battent de la même façon (mêmes statuts principaux et même élément : %s)" % [noms[i], noms[j], signatures[noms[i]]])
	md += "## Gardiens qui se battent de la même façon\n\n" + ("\n".join(Array(constats).map(func(x): return "- " + x)) if not constats.is_empty() else "Aucun : chaque gardien a ses statuts principaux ou son élément à lui.") + "\n"
	var chemin := dossier.path_join("gardiens.md")
	var f := FileAccess.open(chemin, FileAccess.WRITE)
	f.store_string(md)
	f.close()
	return [chemin, constats]
