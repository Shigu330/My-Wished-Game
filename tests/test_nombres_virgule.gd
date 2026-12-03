extends SceneTree
## Nombres à la française en combat (SUIVI P-139, vu par l'IA à l'essai E-10) : le journal écrivait
## « efficace ×1.5 » et le détail d'un coup « ×1.5 », « +1.0 pt », alors que le menu Équipe écrit « ×1,5 ».
## Lancer : godot --headless --path . -s tests/test_nombres_virgule.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json.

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
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	var R = load("res://scripts/combat/regles.gd")
	verifier("« ×1.5 » devient « ×1,5 »", R.virgules("×1.5") == "×1,5", R.virgules("×1.5"))
	verifier("Les points de phrase restent", R.virgules("Raté. Touche 95 %.") == "Raté. Touche 95 %.")
	verifier("Plusieurs nombres d'un coup", R.virgules("+1.0 pt → ×1.5 ; 12.25") == "+1,0 pt → ×1,5 ; 12,25", R.virgules("+1.0 pt → ×1.5 ; 12.25"))
	# Un vrai coup : Kael (Feu, Lame vive) contre Aren rendu Flore par l'Écorce des Racines.
	var V = load("res://scripts/systeme/voies.gd")
	var C = load("res://scripts/combat/combattant.gd")
	V.etat("kael")["passifs"] = ["attaques_elementaires"]
	V.etat("aren").equipement = {"tete": "pano_ecorce_tete", "corps": "pano_ecorce_corps", "main_gauche": "pano_ecorce_bouclier", "accessoire_1": "pano_ecorce_bijou"}
	var k = C.creer(V.fiche("kael"))
	var a = C.creer(V.fiche("aren"))
	var comp: Dictionary = load("res://scripts/systeme/fiche_competence.gd").pour_lanceur(k, "attaque", D.entree("competences", "competences", "attaque"))
	var r: Dictionary = R.prevoir(k, a, comp)
	var t: String = R.detail(k, a, comp, r)
	verifier("Le coup Feu sur une cible Flore est efficace (×1,5)", float(r.mult) == 1.5 and t.contains("×1,5"), "×%s ; %s" % [str(r.mult), t.right(200)])
	var re := RegEx.create_from_string("\\d\\.\\d")
	verifier("Le détail du coup n'a aucun nombre à point", re.search(t) == null, t)
	var arene := FileAccess.get_file_as_string("res://scripts/combat/arene_regles.gd")
	verifier("Journal du combat : « efficace » et « résisté » passent par la virgule", arene.contains("efficace ×%s\" % _virgule(r.mult)") and arene.contains("résisté ×%s\" % _virgule(r.mult)"))
	var menu: String = load("res://scripts/menu/menu_equipe.gd").source_complete()  # toutes les couches (découpage P-47)
	verifier("Menu Équipe : « dégâts reçus » à la virgule", not menu.contains("dégâts reçus ×%.2f"))
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
