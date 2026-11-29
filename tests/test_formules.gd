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
