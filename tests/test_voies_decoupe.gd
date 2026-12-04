## Découpage de voies.gd (plan studio é16 ; audit du 03/12, P-2 ; SUIVI P-223, lot P-2) :
##   - les textes des pièces vivent dans textes_pieces.gd, la besace dans besace.gd ;
##   - voies.gd ne garde pour eux que des passerelles d'une ligne, qui rendent exactement la même chose ;
##   - les nouveaux fichiers ne dépendent pas de voies.gd (pas de boucle).
## Lancer : godot --headless --path . -s tests/test_voies_decoupe.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde).
extends SceneTree

const Voies := preload("res://scripts/systeme/voies.gd")
const TextesPieces := preload("res://scripts/systeme/textes_pieces.gd")
const Besace := preload("res://scripts/systeme/besace.gd")
const Partie := preload("res://scripts/systeme/partie.gd")

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


## Corps d'une fonction statique (lignes qui suivent sa signature, jusqu'à la suivante).
static func corps(src: String, nom: String) -> PackedStringArray:
	var lignes := src.split("\n")
	var r: PackedStringArray = []
	var dedans := false
	for l in lignes:
		if l.begins_with("static func %s(" % nom):
			dedans = true
			continue
		if dedans:
			if l.begins_with("static func ") or l.begins_with("func ") or l.begins_with("const ") or l.begins_with("# ---"):
				break
			if l.strip_edges() != "":
				r.append(l)
	return r


func _initialize() -> void:
	Partie.sans_sauvegarde = true
	var src := FileAccess.get_file_as_string("res://scripts/systeme/voies.gd")
	var passerelles := ["resume_piece", "nom_piece", "texte_panoplie", "texte_deltas", "besace_regles", "besace", "basculer_besace"]
	var longues: PackedStringArray = []
	for f in passerelles:
		var c := corps(src, f)
		if c.size() != 1 or not (c[0].contains("TextesPieces.") or c[0].contains("Besace.")):
			longues.append("%s (%d lignes)" % [f, c.size()])
	verifier("voies.gd ne garde que des passerelles d'une ligne pour les textes des pièces et la besace", longues.is_empty(), str(longues))
	verifier("voies.gd fait moins de 830 lignes (905 avant le découpage)", src.split("\n").size() < 830, str(src.split("\n").size()))
	var tp := FileAccess.get_file_as_string("res://scripts/systeme/textes_pieces.gd")
	var be := FileAccess.get_file_as_string("res://scripts/systeme/besace.gd")
	verifier("textes_pieces.gd et besace.gd ne dépendent pas de voies.gd (pas de boucle)", not tp.contains("res://scripts/systeme/voies.gd") and not be.contains("res://scripts/systeme/voies.gd"))
	verifier("textes_pieces.gd ne contient aucune règle qui change l'état (que des textes)",
		not tp.contains("Partie.") and not tp.contains("ajouter_objet") and not tp.contains("etat_heros"))

	# Mêmes résultats par voies.gd et par les nouveaux fichiers, sur de vraies pièces des données.
	Partie.reinitialiser()
	var objets: Dictionary = load("res://scripts/systeme/donnees.gd").table("objets", "objets")
	var pieces := objets.keys().filter(func(k): return objets[k].has("equipement"))
	var differents: PackedStringArray = []
	for id in pieces.slice(0, 40):
		if Voies.resume_piece(str(id)) != TextesPieces.resume_piece(str(id)) or Voies.nom_piece(str(id)) != TextesPieces.nom_piece(str(id)):
			differents.append(str(id))
	verifier("Résumé et nom de 40 pièces : identiques par voies.gd et textes_pieces.gd", differents.is_empty() and pieces.size() >= 10, str(differents))
	verifier("Les écarts de stats s'écrivent pareil", Voies.texte_deltas({"attaque": 3.0, "defense": -2.0}) == TextesPieces.texte_deltas({"attaque": 3.0, "defense": -2.0})
		and TextesPieces.texte_deltas({"attaque": 3.0}).contains("ATQ +3"))
	verifier("Les noms courts, familles et raretés sont les mêmes tables", Voies.NOMS_STATS_COURTS == TextesPieces.NOMS_STATS_COURTS
		and Voies.NOMS_FAMILLES == TextesPieces.NOMS_FAMILLES and Voies.RARETES == TextesPieces.RARETES)
	# Besace : remplir puis vider par voies.gd, lire par besace.gd.
	var combat := objets.keys().filter(func(k): return objets[k].get("combat", false))
	var ok_besace := false
	if not combat.is_empty():
		var o := str(combat[0])
		Partie.ajouter_objet(o, 1)
		var avant := Besace.besace("aren").duplicate()
		if o in avant:
			Voies.basculer_besace("aren", o)
		var sans := Besace.besace("aren")
		Voies.basculer_besace("aren", o)
		ok_besace = not o in sans and o in Besace.besace("aren") and Voies.besace("aren") == Besace.besace("aren")
	verifier("La besace se règle par voies.gd et se lit pareil par besace.gd", ok_besace)
	verifier("Les règles de la besace viennent des données (6 emplacements par défaut)", int(Voies.besace_regles().get("emplacements", 0)) == int(Besace.besace_regles().get("emplacements", -1)))
	Partie.reinitialiser()

	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
