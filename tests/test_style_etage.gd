extends SceneTree
## Style d'un étage (plan studio é17 ; planche de style J0, lumière validée par jonathan le 04/12) : les réglages de
## etages.json › <étage> › style sont lus par scripts/monde/rendu.gd et appliqués à la lumière, à la brume, à
## l'étalonnage, aux lumières chaudes et aux taches des puits. Un étage sans style ne change pas.
## Lancer : godot --headless --path . -s tests/test_style_etage.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, Options.sans_ecriture).

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	_derouler.call_deferred()


func _derouler() -> void:
	var R = load("res://scripts/monde/rendu.gd")
	var st: Dictionary = R.style_etage("etage_1")
	verifier("L'étage 1 a un style", not st.is_empty())
	verifier("Sans étage, pas de style", R.style_etage("").is_empty())
	var ids: Array = load("res://scripts/systeme/donnees.gd").table("etages", "etages").keys()
	verifier("Les étages 2 à 7 n'ont pas encore de style (seul l'étage 1 est figé)", ids.filter(func(i): return str(i) != "etage_1" and not R.style_etage(str(i)).is_empty()).is_empty())

	# Lumière générale, brume et étalonnage.
	var parent := Node3D.new()
	root.add_child(parent)
	var env := Environment.new()
	var soleil := DirectionalLight3D.new()
	R.regler_style(parent, env, soleil, st)
	verifier("La lumière générale prend la teinte du style", soleil.light_color.is_equal_approx(Color(str(st.lumiere))), str(soleil.light_color))
	verifier("La lumière générale prend son énergie", is_equal_approx(soleil.light_energy, float(st.lumiere_energie)))
	verifier("L'ambiante et la brume sont teintées", env.ambient_light_color.is_equal_approx(Color(str(st.ambiante))) and env.fog_light_color.is_equal_approx(Color(str(st.brume))))
	verifier("L'étalonnage vers la palette est posé", env.adjustment_color_correction is GradientTexture1D)
	verifier("Le grain commun est posé une seule fois", parent.get_node_or_null("GrainStyle") != null)
	R.regler_style(parent, env, soleil, st)
	verifier("Un deuxième réglage n'ajoute pas un second grain", parent.get_children().filter(func(c): return c.name.begins_with("GrainStyle")).size() == 1)

	# Sans style : rien ne change.
	var env2 := Environment.new()
	var soleil2 := DirectionalLight3D.new()
	var e0 := soleil2.light_energy
	R.regler_style(parent, env2, soleil2, {})
	verifier("Sans style, la lumière ne change pas", is_equal_approx(soleil2.light_energy, e0) and env2.adjustment_color_correction == null)

	# Îlots chauds : une lumière chaude plus forte, une lueur posée à une torche qui n'en a pas.
	var troncon := Node3D.new()
	parent.add_child(troncon)
	var feu := OmniLight3D.new()
	feu.light_color = Color(1.0, 0.6, 0.3)
	feu.light_energy = 1.0
	troncon.add_child(feu)
	# La torche est dans son propre groupe : une lumière voisine (même parent) compte comme la sienne.
	var coin := Node3D.new()
	troncon.add_child(coin)
	var torche := Node3D.new()
	torche.set_meta("modele", "torche")
	coin.add_child(torche)
	R.styliser_lumieres(troncon, st)
	verifier("Une lumière chaude est renforcée", is_equal_approx(feu.light_energy, float(st.lumieres_chaudes)), str(feu.light_energy))
	verifier("Une torche sans lumière reçoit sa lueur", torche.get_children().filter(func(c): return c is OmniLight3D).size() == 1)
	R.styliser_lumieres(troncon, st)
	verifier("Un deuxième passage ne renforce ni n'ajoute rien", is_equal_approx(feu.light_energy, float(st.lumieres_chaudes)) and torche.get_children().filter(func(c): return c is OmniLight3D).size() == 1)

	# Tache d'un puits : plus forte, et jamais retraitée comme lumière chaude.
	var tache := OmniLight3D.new()
	tache.light_energy = 1.0
	R.styliser_puits(tache, st)
	verifier("La tache d'un puits est renforcée", is_equal_approx(tache.light_energy, float(st.puits_force)))
	verifier("Les puits du style sont listés avec une position", Array(st.get("puits", [])).all(func(p): return p is Dictionary and Array(p.get("pos", [])).size() == 3))

	parent.queue_free()
	tache.free()
	soleil.free()
	soleil2.free()
	await process_frame
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
