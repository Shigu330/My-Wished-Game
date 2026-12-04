## Tests automatiques des formules de combat (scripts/combat/regles.gd, elements.gd).
## Lancer : godot --headless --path . -s tests/test_formules.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.
extends SceneTree

var R; var E; var C
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	R = load("res://scripts/combat/regles.gd")
	E = load("res://scripts/combat/elements.gd")
	C = load("res://scripts/combat/combattant.gd")
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	E.charger()
	_elements()
	_degats()
	_touche_et_critique()
	_soin()
	_garde()
	_hasard_rejouable()
	_ia()
	_xp_ecart()
	_contraintes()
	_terrain()
	_traits()
	_reveil()
	_copies()
	_lot7b()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append("%s %s" % [nom, detail])
		print("ÉCHEC  ", nom, " ", detail)


func _combattant(stats: Dictionary, elements := ["neutre"]) -> RefCounted:
	var d := {"nom": "Test", "pv_max": 100, "attaque": 20, "defense": 0, "magie": 20, "resistance": 0, "vitesse": 50,
		"precision": 100, "esquive": 0, "critique": 0, "parade": 0, "elements": elements}
	for k in stats:
		d[k] = stats[k]
	var c = C.creer(d)
	c.pv = c.pv_max
	return c


func _coup(puissance := 1.0, element := "neutre", nature := "physique") -> Dictionary:
	return {"id": "test", "nom": "Test", "type": "degats", "puissance": puissance, "element": element, "nature": nature}


func _elements() -> void:
	verifier("Neutre : ×1 contre tout", is_equal_approx(E.multiplicateur("neutre", ["feu"]), 1.0))
	verifier("Feu domine Flore : ×1,5", is_equal_approx(E.multiplicateur("feu", ["flore"]), 1.5))
	verifier("Feu contre Flore + Faune : ×2", is_equal_approx(E.multiplicateur("feu", ["flore", "faune"]), 2.0))
	verifier("Feu ne prend pas sur Feu : moins de ×1", E.multiplicateur("feu", ["feu"]) < 1.0)
	verifier("Vent nourrit Feu : multiplicateur négatif", E.multiplicateur("vent", ["feu"]) < 0.0)
	for el in E.NOMS:
		verifier("Élément « %s » a une couleur" % el, E.COULEURS.has(el))


func _degats() -> void:
	var a = _combattant({"attaque": 20})
	var c = _combattant({"defense": 0})
	var r = R.prevoir(a, c, _coup(1.0))
	verifier("DÉF 0 : Puissance 1 × ATQ 20 × 2 = 40", is_equal_approx(r.moyenne, 40.0), str(r.moyenne))
	var c30 = _combattant({"defense": R.K_DEFENSE})
	var r30 = R.prevoir(a, c30, _coup(1.0))
	verifier("DÉF = K (%d) divise les dégâts par deux" % int(R.K_DEFENSE), is_equal_approx(r30.moyenne, 20.0), str(r30.moyenne))
	var a2 = _combattant({"attaque": 40})
	verifier("Deux fois plus d'ATQ, deux fois plus de dégâts", is_equal_approx(R.prevoir(a2, c, _coup(1.0)).moyenne, 80.0))
	verifier("Fourchette ± %d %%" % int(R.ECART * 100), r.min == int(floor(40 * (1 - R.ECART))) and r.max == int(ceil(40 * (1 + R.ECART))), "%d-%d" % [r.min, r.max])
	var m = _combattant({"magie": 30})
	var cr = _combattant({"resistance": 30, "defense": 999})
	verifier("Magique : MAG contre RÉS (la DÉF ne compte pas)", is_equal_approx(R.prevoir(m, cr, _coup(1.0, "neutre", "magique")).moyenne, 30.0))
	var cf = _combattant({}, ["flore"])
	verifier("Faiblesse appliquée aux dégâts (Feu sur Flore = 60)", is_equal_approx(R.prevoir(a, cf, _coup(1.0, "feu")).moyenne, 60.0))
	var cn = _combattant({}, ["feu"])
	var rn = R.prevoir(a, cn, _coup(1.0, "vent"))
	verifier("Cible nourrie : soignée de la moitié des dégâts bruts", rn.nourrit and rn.min == 20, str(rn.min))


func _touche_et_critique() -> void:
	var a = _combattant({"precision": 90})
	var c = _combattant({"esquive": 30})
	verifier("Toucher = Précision − Esquive (90 − 30 = 60 %)", is_equal_approx(R.prevoir(a, c, _coup()).touche, 60.0))
	var c2 = _combattant({"esquive": 200})
	verifier("Toucher jamais sous 5 %", is_equal_approx(R.prevoir(a, c2, _coup()).touche, 5.0))
	var a3 = _combattant({"precision": 300})
	verifier("Toucher jamais au-dessus de 100 %", is_equal_approx(R.prevoir(a3, c, _coup()).touche, 100.0))
	var a4 = _combattant({"critique": 25})
	verifier("Critique = stat de Critique (25 %)", is_equal_approx(R.prevoir(a4, c, _coup()).crit, 25.0))


func _soin() -> void:
	var a = _combattant({"magie": 20})
	var r = R.prevoir(a, _combattant({}), {"type": "soin", "puissance": 1.0, "element": "neutre"})
	verifier("Soin = Puissance × MAG × 1,5 + 10 = 40", r.min == 40, str(r.min))


func _garde() -> void:
	var a = _combattant({})
	var c = _combattant({"parade": 90})
	verifier("Garde plafonnée à %d %%" % int(R.GARDE_MAX), is_equal_approx(R.prevoir(a, c, _coup()).parade, R.GARDE_MAX))
	# Sur 2 000 coups à 40 % de Garde, environ 40 % sont divisés par deux.
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var r = R.prevoir(a, c, _coup())
	var pares := 0
	for i in 2000:
		var res = R.resoudre(r, rng)
		if res.pare:
			pares += 1
	verifier("Garde : environ 40 %% des coups divisés (%.1f %%)" % (pares / 20.0), absf(pares / 20.0 - 40.0) < 3.5)


func _hasard_rejouable() -> void:
	var a = _combattant({"critique": 30})
	var c = _combattant({"esquive": 20})
	var r = R.prevoir(a, c, _coup())
	var suite := func(graine: int) -> Array:
		var g := RandomNumberGenerator.new()
		g.seed = graine
		var t := []
		for i in 50:
			t.append(R.resoudre(r, g).montant)
		return t
	verifier("Même graine, mêmes résultats (combat rejouable)", suite.call(42) == suite.call(42))
	# Les touches suivent le vrai pourcentage affiché.
	var g := RandomNumberGenerator.new()
	g.seed = 3
	var touches := 0
	for i in 4000:
		if R.resoudre(r, g).touche:
			touches += 1
	verifier("Toucher à %d %% : %.1f %% sur 4 000 coups" % [int(r.touche), touches / 40.0], absf(touches / 40.0 - r.touche) < 2.5)


## IA des ennemis (scripts/combat/ia.gd) : elle achève, vise les faiblesses, soigne, et suit son profil.
func _ia() -> void:
	var IA = load("res://scripts/combat/ia.gd")
	var rng := RandomNumberGenerator.new()
	var p_tac: Dictionary = IA.regles().get("tacticien", {})
	verifier("IA : quatre profils dans ia.json", IA.regles().size() >= 4)
	var a = _combattant({"attaque": 20})
	a.camp = "ennemis"
	var plein = _combattant({"pv_max": 200})
	var bas = _combattant({"pv_max": 200})
	bas.pv = 20
	var coup := _coup(1.0)
	verifier("IA : achever vaut plus que frapper une cible pleine",
		IA.score(a, coup, bas, p_tac) > IA.score(a, coup, plein, p_tac))
	var flore = _combattant({"pv_max": 200}, ["flore"])
	var neutre = _combattant({"pv_max": 200})
	verifier("IA : viser une faiblesse (Feu contre Flore)",
		IA.score(a, _coup(1.0, "feu"), flore, p_tac) > IA.score(a, _coup(1.0, "feu"), neutre, p_tac))
	var feu = _combattant({"pv_max": 200}, ["feu"])
	verifier("IA : ne nourrit pas une cible (Vent sur Feu)", IA.score(a, _coup(1.0, "vent"), feu, p_tac) < 0.0)
	var allie = _combattant({"pv_max": 200})
	allie.camp = "ennemis"
	allie.pv = 40
	var soin := {"id": "soin", "nom": "Soin", "type": "soin", "puissance": 1.0, "element": "neutre"}
	var allie_ok = _combattant({"pv_max": 200})
	allie_ok.camp = "ennemis"
	verifier("IA : soigne un allié blessé, pas un allié en forme",
		IA.score(a, soin, allie, p_tac) > 0.0 and IA.score(a, soin, allie_ok, p_tac) == 0.0)
	# Le tacticien choisit (presque) toujours d'achever ; la bête hésite plus souvent.
	var opts := [{"id": "c", "comp": coup, "cible": plein, "zone": []}, {"id": "c", "comp": coup, "cible": bas, "zone": []}]
	var achevés := 0
	rng.seed = 7
	for i in 1000:
		if IA.choisir(a, opts, rng).cible == bas:
			achevés += 1
	verifier("IA soldat : achève la cible faible au moins 85 %% du temps (%d / 1000)" % achevés, achevés >= 850)
	verifier("IA : le Feu brise une charge de gardien Flore", IA.faiblesse(["flore"]) == "feu")


## XP réduite contre des ennemis plus faibles (rencontres.gd › facteur_xp), jamais augmentée.
func _xp_ecart() -> void:
	var Rc = load("res://scripts/combat/rencontres.gd")
	verifier("XP : même niveau, XP entière", is_equal_approx(Rc.facteur_xp(10, 10.0), 1.0))
	verifier("XP : en retard, pas de bonus", is_equal_approx(Rc.facteur_xp(4, 12.0), 1.0))
	# Règle changée par P-87 (jonathan, « encore plus dur ») : −34 % par niveau d'avance, 0 dès 3 niveaux.
	verifier("XP : deux niveaux d'avance, −68 %", is_equal_approx(Rc.facteur_xp(12, 10.0), 0.32))
	verifier("XP : très loin devant, rien", is_equal_approx(Rc.facteur_xp(60, 5.0), 0.0))


## Contraintes du Pacte (donnees/contraintes.json) : chacune a son succès, et le Pacte de sang limite les captures.
func _contraintes() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	var D = load("res://scripts/systeme/donnees.gd")
	var table: Dictionary = D.table("contraintes", "contraintes")
	var succes: Dictionary = D.table("succes", "succes")
	verifier("Contraintes : cinq règles", table.size() == 5)
	verifier("Contraintes : chacune a un succès défini", table.values().all(func(c): return succes.has(str(c.get("succes", "")))))
	verifier("Succès : une trentaine", succes.size() >= 30)
	var avant: Array = P.contraintes
	var drapeaux_avant: Dictionary = P.drapeaux
	P.contraintes = []
	P.drapeaux = {}
	verifier("Sans contrainte : capture permise", P.capture_refusee() == "")
	P.contraintes = ["pacte_de_sang"]
	verifier("Pacte de sang : première bête de l'étage permise", P.capture_refusee() == "")
	P.drapeaux["capture_etage_%d" % P._etage_actuel()] = true
	verifier("Pacte de sang : deuxième bête refusée", P.capture_refusee() != "")
	P.contraintes = avant
	P.drapeaux = drapeaux_avant


func _terrain() -> void:
	var T = load("res://scripts/monde/terrain.gd")
	var D = load("res://scripts/systeme/donnees.gd")
	var Cr = load("res://scripts/creatures/creature.gd")
	var P = load("res://scripts/systeme/partie.gd")
	verifier("Vasque Feu, maître : Eau et Terre", T.reponses("feu", "maitre") == ["eau", "terre"], str(T.reponses("feu", "maitre")))
	verifier("Vasque Flore, nourricier : Eau et Terre", T.reponses("flore", "nourricier") == ["eau", "terre"], str(T.reponses("flore", "nourricier")))
	verifier("Vasque Vent, proie : Flore", T.reponses("vent", "proie") == ["flore"], str(T.reponses("vent", "proie")))
	var vides: Array = []
	for id in D.table("terrain", "enigmes"):
		for v in D.entree("terrain", "enigmes", id).get("vasques", []):
			if T.reponses(str(v.marque), str(v.regle)).is_empty():
				vides.append("%s/%s/%s" % [id, v.marque, v.regle])
	verifier("Énigmes : chaque vasque a au moins une réponse", vides.is_empty(), str(vides))
	verifier("Énigmes : une par étage", D.table("terrain", "enigmes").size() == 7)
	var manquants: Array = []
	var compte := {}
	for id in D.table("terrain", "obstacles"):
		var o: Dictionary = D.entree("terrain", "obstacles", id)
		compte[str(o.element)] = int(compte.get(str(o.element), 0)) + 1
		if not ResourceLoader.exists("res://scripts/monde/zones/%s.gd" % o.zone):
			manquants.append(str(o.zone))
		for obj in o.get("contenu", {}):
			if obj != "eclats" and D.entree("objets", "objets", str(obj)).is_empty():
				manquants.append(str(obj))
	for id in D.table("terrain", "enigmes"):
		var e: Dictionary = D.entree("terrain", "enigmes", id)
		if not ResourceLoader.exists("res://scripts/monde/zones/%s.gd" % e.zone):
			manquants.append(str(e.zone))
		for obj in e.get("contenu", {}):
			if obj != "eclats" and D.entree("objets", "objets", str(obj)).is_empty():
				manquants.append(str(obj))
	verifier("Terrain : zones et objets existent", manquants.is_empty(), str(manquants))
	verifier("Terrain : chaque élément a deux obstacles", compte.size() == 7 and compte.values().all(func(n): return n == 2), str(compte))
	var renard: Dictionary = Cr.nouvelle("renard_roux")
	verifier("Un renard (Flammèche) parle le Feu", T.parle(renard, "feu"))
	verifier("Un renard ne parle pas l'Eau", not T.parle(renard, "eau"))
	var portees_avant: Array = P.portees
	P.portees = [Cr.nouvelle("loutre")]
	verifier("Une loutre portée parle l'Eau pour l'équipe", not T.porte_parole("eau").is_empty())
	P.portees = portees_avant


func _traits() -> void:
	var Cr = load("res://scripts/creatures/creature.gd")
	var D = load("res://scripts/systeme/donnees.gd")
	var de := RandomNumberGenerator.new()
	de.seed = 7
	var base: Dictionary = Cr.nouvelle("renard_roux")
	base.niveau = 10
	var robuste: Dictionary = base.duplicate(true)
	robuste.traits = ["robuste"]
	var f0: Dictionary = Cr.fiche_combat(base, "", "avant")
	var f1: Dictionary = Cr.fiche_combat(robuste, "", "avant")
	verifier("Trait Robuste : PV +6 %", f1.pv_max == int(round(f0.pv_max * 1.06)), "%d → %d" % [f0.pv_max, f1.pv_max])
	var feroce: Dictionary = base.duplicate(true)
	feroce.traits = ["feroce"]
	verifier("Trait Féroce : +3 points de critique", is_equal_approx(float(Cr.fiche_combat(feroce, "", "avant").critique), float(f0.critique) + 3.0))
	var sans_rare := true
	var deux := 0
	var variantes := 0
	for i in 2000:
		var c: Dictionary = Cr.nouvelle("loup_gris")
		Cr.tirer_traits(c, de)
		for t in c.traits:
			if bool(D.entree("traits", "traits", str(t)).get("rare", false)):
				sans_rare = false
		if c.traits.size() == 2:
			deux += 1
			if c.traits[0] == c.traits[1]:
				sans_rare = false
		if c.has("variante"):
			variantes += 1
	verifier("Pas de trait rare (ni de doublon) sans éveil", sans_rare)
	verifier("Second trait : environ 20 %", deux > 300 and deux < 500, str(deux))
	verifier("Variante de pelage : rare (environ 1 %)", variantes > 5 and variantes < 50, str(variantes))
	var rares := 0
	for i in 2000:
		var c: Dictionary = Cr.nouvelle("loup_gris")
		c.eveil = "faune"
		Cr.tirer_traits(c, de)
		for t in c.traits:
			if bool(D.entree("traits", "traits", str(t)).get("rare", false)):
				rares += 1
	verifier("Bête éveillée : des traits rares", rares > 300, str(rares))
	var deja: Dictionary = Cr.nouvelle("loup_gris")
	deja.traits = ["vif"]
	Cr.tirer_traits(deja, de)
	verifier("Une bête garde ses traits", deja.traits == ["vif"])
	verifier("Description des traits lisible", Cr.description_traits(robuste).begins_with("Traits : Robuste"), Cr.description_traits(robuste))
	# P-211 : la fiche dit où comptent les traits (leur part à côté de la stat) et qu'un pelage n'est qu'une allure.
	var fiche_t := {"traits": ["precis", "placide"], "variante": "sombre"}
	verifier("Part d'un trait dans une stat : « +4 » en points, « +8 % » et « −4 % » en %, rien ailleurs",
		Cr.part_trait(fiche_t, "precision") == "+4" and Cr.part_trait(fiche_t, "pv_max") == "+8 %"
		and Cr.part_trait(fiche_t, "vitesse") == "−4 %" and Cr.part_trait(fiche_t, "attaque") == "",
		"%s / %s / %s" % [Cr.part_trait(fiche_t, "precision"), Cr.part_trait(fiche_t, "pv_max"), Cr.part_trait(fiche_t, "vitesse")])
	verifier("Un pelage est écrit « apparence seule » (aucun effet caché)",
		Cr.description_traits(fiche_t).ends_with("Pelage sombre (apparence seule)"), Cr.description_traits(fiche_t))


func _reveil() -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var P = load("res://scripts/systeme/partie.gd")
	var Rc = load("res://scripts/combat/rencontres.gd")
	var drapeaux_avant: Dictionary = P.drapeaux
	P.drapeaux = {}
	verifier("Tour réveillée : pas avant la fin", not Rc.reveil_actif())
	P.drapeaux["fin_tour"] = "aube"
	verifier("Tour réveillée : après une fin", Rc.reveil_actif())
	P.drapeaux = drapeaux_avant
	var manques: Array = []
	var echos: Dictionary = D.valeur("reveil", "echos", {})
	for g in echos:
		var gr: Dictionary = D.entree("groupes", "groupes", "echo_" + str(g))
		if gr.is_empty():
			manques.append("groupe echo_" + str(g))
			continue
		for e in gr.get("ennemis", []):
			if D.entree("combattants", "combattants", str(e)).is_empty():
				manques.append(str(e))
		var rel := str(gr.get("echo", {}).get("relique", ""))
		if D.entree("objets", "objets", rel).is_empty():
			manques.append(rel)
		if not ResourceLoader.exists("res://scripts/monde/zones/%s.gd" % echos[g].zone):
			manques.append(str(echos[g].zone))
	verifier("Échos : 7 gardiens, groupes, combattants, reliques et zones", echos.size() == 7 and manques.is_empty(), str(manques))
	verifier("Fosse sans fond et Cœur des racines définis", not D.entree("groupes", "groupes", "fosse_sans_fond").is_empty() and not D.entree("combattants", "combattants", "coeur_des_racines").is_empty())
	# Anciennes sauvegardes : des traits tirés une fois, toujours les mêmes.
	var Cr = load("res://scripts/creatures/creature.gd")
	var heros_avant: Dictionary = P.heros
	var portees_avant: Array = P.portees
	var reserve_avant: Array = P.reserve
	var tirages: Array = []
	for i in 2:
		var ours: Dictionary = Cr.nouvelle("ours_brun")
		ours.niveau = 12
		P.heros = {"kael": {"creature": ours}}
		P.portees = []
		P.reserve = []
		P._traits_anciennes_creatures()
		tirages.append(ours.get("traits", []))
	verifier("Ancienne sauvegarde : des traits, les mêmes à chaque chargement", not tirages[0].is_empty() and tirages[0] == tirages[1], str(tirages))
	P.heros = heros_avant
	P.portees = portees_avant
	P.reserve = reserve_avant


## Copies de secours de la sauvegarde, sur un fichier de test à part (jamais la vraie sauvegarde).
func _copies() -> void:
	var S = load("res://scripts/systeme/sauvegarde.gd")
	var t := "user://test_copies_sauvegarde.json"
	for i in 5:
		var f := FileAccess.open(t, FileAccess.WRITE)
		f.store_string(JSON.stringify({"n": i}))
		f.close()
		if i < 4:
			S._tourner_copies(t)
	verifier("Copies de secours : trois, de la plus récente à la plus ancienne",
		int(JSON.parse_string(FileAccess.get_file_as_string(t + ".1")).n) == 3 and int(JSON.parse_string(FileAccess.get_file_as_string(t + ".3")).n) == 1 and not FileAccess.file_exists(t + ".4"))
	var f2 := FileAccess.open(t, FileAccess.WRITE)
	f2.store_string("{abîmé")
	f2.close()
	var d = S.lire(t)
	verifier("Sauvegarde abîmée : reprise depuis la copie la plus récente", d is Dictionary and int(d.n) == 3)
	for c in [t, t + ".1", t + ".2", t + ".3"]:
		if FileAccess.file_exists(c):
			DirAccess.remove_absolute(c)


## Lot 7b : rôdeurs, Défis de Maîtrise, forge au-delà du rang, victoire immédiate.
func _lot7b() -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var P = load("res://scripts/systeme/partie.gd")
	var rodeurs: Dictionary = D.valeur("rodeurs", "rodeurs", {})
	var manques: Array = []
	for k in rodeurs:
		var g: Dictionary = D.entree("groupes", "groupes", str(rodeurs[k].groupe))
		if g.is_empty() or not g.get("rodeur", false):
			manques.append(str(rodeurs[k].groupe))
		if not ResourceLoader.exists("res://scripts/monde/zones/%s.gd" % rodeurs[k].zone):
			manques.append(str(rodeurs[k].zone))
	verifier("Rôdeurs : un par étage, groupe et zone", rodeurs.size() == 7 and manques.is_empty(), str(manques))
	# P-87 (« encore plus dur », jonathan 30/11) : l'XP tombe à 0 dès 3 niveaux d'avance, la victoire
	# immédiate vient donc à 2 rangs (6 niveaux) au lieu de 3 : un combat qui ne rapporte plus rien.
	verifier("Victoire immédiate : 2 rangs d'écart (P-87)", int(D.valeur("groupes", "rencontres", {}).get("victoire_immediate_rangs", 0)) == 2)
	var Vo = load("res://scripts/systeme/voies.gd")
	var Cre = load("res://scripts/creatures/creature.gd")
	var Re = load("res://scripts/combat/rencontres.gd")
	verifier("Courbe d'XP P-87 : 50 + 35n + 3n² (88 au niveau 1, 700 au niveau 10)", Vo.xp_pour_niveau_suivant(1) == 88 and Vo.xp_pour_niveau_suivant(10) == 700, "%d, %d" % [Vo.xp_pour_niveau_suivant(1), Vo.xp_pour_niveau_suivant(10)])
	verifier("Courbe d'XP : la même pour les créatures", Cre.xp_pour_niveau_suivant(1) == 88 and Cre.xp_pour_niveau_suivant(20) == Vo.xp_pour_niveau_suivant(20))
	verifier("XP en avance : −34 % par niveau, 0 dès 3 niveaux", is_equal_approx(Re.facteur_xp(10, 10.0), 1.0) and is_equal_approx(Re.facteur_xp(11, 10.0), 0.66)
		and Re.facteur_xp(13, 10.0) == 0.0 and Re.facteur_xp(20, 10.0) == 0.0 and is_equal_approx(Re.facteur_xp(8, 10.0), 1.0), "%.2f %.2f" % [Re.facteur_xp(11, 10.0), Re.facteur_xp(13, 10.0)])
	verifier("XP de la faune divisée (niv. 4 : 6 XP, éveillée 9)", load("res://scripts/monde/vie.gd")._xp_faune(4, false) == 6 and load("res://scripts/monde/vie.gd")._xp_faune(4, true) == 9)
	verifier("Rôdeurs : XP divisée par deux (150 à 340)", int(D.entree("groupes", "groupes", "rodeur_etage_1").get("xp", 0)) == 150 and int(D.entree("groupes", "groupes", "rodeur_etage_7").get("xp", 0)) == 340)
	# P-80 : la victoire immédiate vaut aussi contre la faune et les bêtes sauvages ordinaires,
	# jamais contre un combat spécial ; un réglage permet de tout combattre.
	var AG = load("res://scripts/combat/arene_gardiens.gd")
	verifier("Victoire immédiate : faune et bêtes sauvages ordinaires permises",
		not AG.combat_special("flore_cerfs", "fourres_0") and not AG.combat_special("loutres_sauvages", "x") and not AG.combat_special("faune_loutre_7", "faune_123"))
	verifier("Victoire immédiate : jamais gardien, histoire, rôdeur, élite, chasse, bête rare, légendaire",
		AG.combat_special("mere_racine", "x") and AG.combat_special("sergent_dabrel", "x") and AG.combat_special("rodeur_etage_1", "x")
		and AG.combat_special("eveille_bois", "x") and AG.combat_special("chasse_ecorce_tete", "chasse_ecorce_tete") and AG.combat_special("rare_x", "rare_x")
		and AG.combat_special("legendaire_vouivre", "x"))
	# P-86 : combat automatique interdit contre tous les gardiens, boss, rôdeurs, chasses et combats d'histoire.
	var permis: Array = []
	for k in D.table("groupes", "groupes"):
		var gr: Dictionary = D.entree("groupes", "groupes", str(k))
		if (gr.get("boss", false) or gr.get("unique", false) or gr.get("rodeur", false) or gr.get("trophee", false) or str(k).begins_with("chasse_")) and not AG.combat_special(str(k), str(k)):
			permis.append(str(k))
	verifier("Auto interdit : chaque gardien, boss, rôdeur, chasse et combat d'histoire est un combat spécial", permis.is_empty(), str(permis))
	var src_arene := FileAccess.get_file_as_string("res://scripts/combat/arene.gd") + FileAccess.get_file_as_string("res://scripts/combat/arene_menus.gd")
	verifier("Auto interdit : coupé au début du combat et refusé à la touche", src_arene.count("auto_interdit()") >= 2)
	verifier("Victoire immédiate : réglage « passer_combats_gagnes » (oui par défaut)",
		bool(load("res://scripts/systeme/options.gd").DEFAUTS.get("passer_combats_gagnes", false)))
	# Défis : deux par Voie, des conditions connues.
	var connues := ["coup", "coup_final", "soins", "encaisse", "debout", "equipe_debout", "sans_objet", "charge", "tours_max"]
	var par_voie := {}
	var inconnues: Array = []
	var defis: Dictionary = D.table("defis", "defis")
	for k in defis:
		par_voie[str(defis[k].voie)] = int(par_voie.get(str(defis[k].voie), 0)) + 1
		for c in defis[k].get("conditions", []):
			if not str(c.get("type", "")) in connues:
				inconnues.append("%s:%s" % [k, c.get("type", "")])
	var voies: Dictionary = D.table("voies", "voies")
	verifier("Défis de Maîtrise : deux par Voie, conditions connues", voies.keys().all(func(v): return int(par_voie.get(v, 0)) == 2) and inconnues.is_empty(), "%s %s" % [par_voie, inconnues])
	# Jugement d'un défi, sur une arène sans scène.
	var A = load("res://scripts/combat/arene.gd").new()
	var h = _combattant({"pv_max": 100})
	h.id = "kael"
	h.camp = "heros"
	var g2 = _combattant({"pv_max": 1000})
	g2.id = "mere_racine"
	g2.camp = "ennemis"
	g2.gardien = {"charge": {}}
	A.combattants = [h, g2]
	A._suivre_coup(h, g2, 150, false)
	verifier("Défi « coup » : 15 % d'un seul coup tient 12 %, pas 16 %", A.defi_tenu(h, {"type": "coup", "valeur": 12}) and not A.defi_tenu(h, {"type": "coup", "valeur": 16}))
	verifier("Défi « coup final » : pas encore", not A.defi_tenu(h, {"type": "coup_final"}))
	g2.pv = 0
	A._suivre_coup(h, g2, 10, true)
	verifier("Défi « coup final » et « charge » : le coup qui abat, la charge brisée", A.defi_tenu(h, {"type": "coup_final"}) and A.defi_tenu(h, {"type": "charge"}))
	A._suivre_coup(g2, h, 40, false)
	verifier("Défi « encaisse » : tous les coups reçus, debout", A.defi_tenu(h, {"type": "encaisse", "valeur": 50}) and A.defi_tenu(h, {"type": "debout"}))
	h.pv = 0
	A._suivre_coup(g2, h, 60, false)
	verifier("Défi « debout » : rompu par une chute", not A.defi_tenu(h, {"type": "debout"}) and not A.defi_tenu(h, {"type": "encaisse", "valeur": 50}))
	A.free()
	# Forge au-delà du rang : seulement après la fin, gain réduit, coût croissant.
	var Ar = load("res://scripts/systeme/artisanat.gd")
	var drapeaux_avant: Dictionary = P.drapeaux
	var artisanat_avant: Dictionary = P.artisanat
	P.drapeaux = {}
	P.artisanat = {}
	var id := "epee_fer"
	var rang: int = Ar.forge_max_rang(id)
	verifier("Forge : pas d'au-delà avant la fin de la tour", Ar.forge_max(id) == rang)
	P.drapeaux = {"fin_tour": "aube"}
	verifier("Forge : +5 au-delà du rang après la fin", Ar.forge_max(id) == rang + 5)
	Ar._etat_rw(id)["forge"] = rang
	var c1: Dictionary = Ar.cout_forge(id)
	Ar._etat_rw(id)["forge"] = rang + 1
	var c2: Dictionary = Ar.cout_forge(id)
	var gain_rang: float = Ar.mult_pour(id, rang) - Ar.mult_pour(id, rang - 1)
	var gain_plus: float = Ar.mult_pour(id, rang + 1) - Ar.mult_pour(id, rang)
	verifier("Forge au-delà : coût qui grimpe, Cristaux purs, gain réduit",
		c1.get("au_dela", false) and int(c2.eclats) > int(c1.eclats) * 1.5 and int(c2.materiaux.get("cristal_pur", 0)) == 2 and gain_plus < gain_rang,
		"%s %s %.3f %.3f" % [c1, c2, gain_rang, gain_plus])
	P.drapeaux = drapeaux_avant
	P.artisanat = artisanat_avant
