extends SceneTree
## Mémoire par étage (plan studio é5 ; audit du 03/12, M-2 ; SUIVI P-224) :
##   - donnees/modeles_etages.json a une liste pour chaque étage, de vrais noms du catalogue, et elle est à jour
##     (le décor de chaque étage, rebâti ici tronçon par tronçon, ne demande rien d'autre) ;
##   - un étage ne préchauffe pas le décor des autres étages, mais garde tout ce qu'un combat peut montrer ;
##   - en arrivant dans un étage, le décor des autres étages quitte le cache, un fichier partagé reste ;
##   - un étage sans liste (mod) préchauffe tout et ne retire rien, comme avant.
## Lancer : godot --headless --path . -s tests/test_modeles_etages.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Sans les modèles Git LFS (vérification GitHub, copie sans LFS), aucun modèle ne se charge : le relevé du décor et
## le cache ne veulent rien dire, ces vérifications sont SAUTÉES (comptées à part), le reste est joué.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, Options.sans_ecriture).

const Outil := preload("res://tests/outil_modeles_etages.gd")

var ok := 0
var echecs: PackedStringArray = []
var sautes := 0
var Modeles
var Donnees


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func sauter(nom: String, pourquoi := "modèles Git LFS absents") -> void:
	sautes += 1
	print("SAUTÉ  " + nom + "  (" + pourquoi + ")")


func _initialize() -> void:
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.equipe = ["kael"]
	P.sans_rencontres = true
	Modeles = load("res://scripts/monde/modeles.gd")
	Donnees = load("res://scripts/systeme/donnees.gd")
	create_timer(300.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 300 s")
		quit(1))
	_derouler.call_deferred()


func _derouler() -> void:
	var listes: Dictionary = Donnees.table("modeles_etages", "etages")
	var etages: Array = Donnees.table("etages", "etages").keys()
	var catalogue: Dictionary = Donnees.table("modeles", "modeles")
	# 1. Le fichier.
	var manquants := etages.filter(func(e): return not listes.has(e) or (listes[e] as Array).is_empty())
	verifier("Chaque étage a sa liste de modèles (donnees/modeles_etages.json)", manquants.is_empty(), str(manquants))
	var inconnus: PackedStringArray = []
	for e in listes:
		for n in listes[e]:
			if not catalogue.has(str(n)):
				inconnus.append("%s:%s" % [e, n])
	verifier("Les listes ne citent que des modèles du catalogue", inconnus.is_empty(), str(inconnus))

	# 2. À jour : le décor rebâti ne demande rien hors de la liste de son étage.
	var modeles_la: bool = ResourceLoader.exists("res://assets/creatures/fox.glb") and load("res://assets/creatures/fox.glb") != null
	var releve: Dictionary = await Outil.relever(self, etages) if modeles_la else {}
	var oublis: PackedStringArray = []
	var en_trop: PackedStringArray = []
	for e in releve:
		for n in releve[e]:
			if not n in listes.get(e, []):
				oublis.append("%s:%s" % [e, n])
		for n in listes.get(e, []):
			if not str(n) in releve[e]:
				en_trop.append("%s:%s" % [e, n])
	if modeles_la:
		verifier("Liste à jour : le décor de chaque étage ne demande aucun modèle hors de sa liste (sinon : outil -- --ecrire)",
			oublis.is_empty() and releve.size() == etages.size(), str(oublis))
		verifier("Liste à jour : aucun modèle de la liste n'est plus demandé par le décor", en_trop.is_empty(), str(en_trop))
	else:
		sauter("Liste à jour : le décor de chaque étage ne demande aucun modèle hors de sa liste")
		sauter("Liste à jour : aucun modèle de la liste n'est plus demandé par le décor")

	# 3. Ce qu'un étage préchauffe.
	var combat: Dictionary = Modeles.noms_combat()
	var seul_1: Array = listes.etage_1.filter(func(n): return not n in listes.etage_2 and not combat.has(n))
	var hors2: Dictionary = Modeles.hors_etage("etage_2")
	var a2: Array = Modeles.noms_a_prechauffer("etage_2")
	verifier("L'étage 2 ne préchauffe pas le décor propre à l'étage 1 (%d modèles, ex. %s)" % [seul_1.size(), seul_1.slice(0, 3)],
		not seul_1.is_empty() and seul_1.all(func(n): return hors2.has(n) and not n in a2), str(seul_1))
	verifier("L'étage 2 préchauffe tout son décor", listes.etage_2.all(func(n): return n in a2),
		str(listes.etage_2.filter(func(n): return not n in a2)))
	var betes_absentes: Array = combat.keys().filter(func(n): return catalogue.has(n) and not n in a2)
	verifier("Tout ce qu'un combat peut montrer reste préchauffé (renard roux, loup de cendre… : %d modèles)" % combat.keys().filter(func(n): return catalogue.has(n)).size(),
		betes_absentes.is_empty() and "renard_roux" in a2, str(betes_absentes))
	verifier("Un étage sans liste (mod) préchauffe tout le catalogue et ne retire rien",
		Modeles.hors_etage("etage_mod_inconnu").is_empty() and Modeles.noms_a_prechauffer("etage_mod_inconnu").size() == catalogue.size()
		and Modeles.vider_hors_etage("etage_mod_inconnu") == 0)

	# 4. Le cache en arrivant dans l'étage 2.
	if not modeles_la:
		sauter("En arrivant à l'étage 2 : le décor propre à l'étage 1 quitte le cache, le commun et les bêtes restent")
		sauter("Un modèle retiré se recharge à la demande s'il sert quand même")
		_finir()
		return
	var decor_1 := ""
	for n in seul_1:
		if Modeles.instancier(n) != null:
			decor_1 = n
			break
	var commun := ""
	for n in listes.etage_2:
		if n in listes.etage_1 and Modeles.instancier(n) != null:
			commun = n
			break
	var bete: Node3D = Modeles.instancier("renard_roux")
	var f1 := str(Modeles._fichiers_complets(decor_1)[0]) if decor_1 != "" else ""
	var fc := str(Modeles._fichiers_complets(commun)[0]) if commun != "" else ""
	var fb := str(Modeles._fichiers_complets("renard_roux")[0])
	var avant: bool = Modeles._cache.has(f1) and Modeles._cache.has(fc) and Modeles._cache.has(fb)
	var retires: int = Modeles.vider_hors_etage("etage_2")
	verifier("En arrivant à l'étage 2 : le décor propre à l'étage 1 quitte le cache (%s), le décor commun (%s) et les bêtes (renard roux) restent" % [decor_1, commun],
		avant and retires >= 1 and not Modeles._cache.has(f1) and Modeles._cache.has(fc) and Modeles._cache.has(fb),
		"avant=%s retirés=%d" % [avant, retires])
	verifier("Un modèle retiré se recharge à la demande s'il sert quand même", decor_1 != "" and Modeles.instancier(decor_1) != null)
	if bete:
		bete.free()

	_finir()


func _finir() -> void:
	if sautes > 0:
		print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	else:
		print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
