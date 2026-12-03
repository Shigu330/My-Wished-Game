## Codex › adversaires : faiblesses et résistances lisibles (SUIVI P-96, audit AU-7 et AU-8 du 01/12).
## Un élément qui soigne s'écrit « le soigne » (jamais « ×-1,0 »), faiblesses et résistances sont séparées
## (« Craint » / « Résiste »), et les nombres ont une virgule (« ×1,5 », jamais « ×1.5 »).
## Lancer : godot --headless --path . -s tests/test_codex_affinites.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var M = load("res://scripts/menu/menu_equipe.gd")
	var El = load("res://scripts/combat/elements.gd")
	El.charger()  # comme le menu Équipe à son ouverture
	verifier("×2 s'écrit « ×2 »", M.texte_mult(2.0) == "×2", M.texte_mult(2.0))
	verifier("×1,5 avec une virgule", M.texte_mult(1.5) == "×1,5", M.texte_mult(1.5))
	verifier("×0,5 avec une virgule", M.texte_mult(0.5) == "×0,5", M.texte_mult(0.5))
	verifier("Un multiplicateur négatif s'écrit « le soigne »", M.texte_mult(-1.0) == "le soigne", M.texte_mult(-1.0))
	# Un adversaire réel avec l'élément Faune.
	var combattants: Dictionary = load("res://scripts/systeme/donnees.gd").table("combattants", "combattants")
	var faune := ""
	for id in combattants:
		if "faune" in combattants[id].get("elements", []):
			faune = id
			break
	verifier("On trouve un adversaire Faune dans combattants.json", faune != "")
	var els: Array = combattants.get(faune, {}).get("elements", [])
	var court: String = M.faiblesses_courtes(els)
	var a: Dictionary = M.affinites(els)
	verifier("Adversaire Faune (%s) : « Craint » et « Résiste » séparés" % faune,
		(a.craint.is_empty() or court.contains("Craint ")) and (a.resiste.is_empty() or court.contains("Résiste ")) and not (a.craint.is_empty() and a.resiste.is_empty()), court)
	verifier("Adversaire Faune : ni « -1 » ni point décimal", not court.contains("-1") and not court.contains("."), court)
	# Une combinaison d'éléments qu'un coup soigne (multiplicateur négatif), cherchée dans les règles.
	var soigne := []
	var noms := ["feu", "vent", "foudre", "eau", "flore", "terre", "faune"]
	for x in noms:
		for y in noms:
			for att in noms:
				if soigne.is_empty() and El.multiplicateur(att, [x, y]) < 0.0:
					soigne = [x, y, att]
	verifier("Les règles ont un cas où un coup soigne", not soigne.is_empty())
	if not soigne.is_empty():
		var t: String = M.faiblesses_courtes([soigne[0], soigne[1]])
		verifier("Ce cas s'écrit « %s le soigne », rangé dans « Résiste »" % El.nom(soigne[2]),
			t.contains(El.nom(soigne[2]) + " le soigne") and t.contains("Résiste ") and not t.contains("×-"), t)
	var src: String = M.source_complete()  # toutes les couches (découpage P-47)
	verifier("Plus de « str(m) » brut dans les affinités du Codex", not src.contains("[Elements.nom(att), str(m)"))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
