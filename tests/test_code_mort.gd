## Code mort retiré (SUIVI P-102, audit AU-17 du 01/12) : l'ancien écran « Fin de la démo · Étage 2 »
## (fin_demo.tscn) et son repli dans six zones ont disparu, puisque les 7 étages existent. Chaque sortie
## d'étage mène à une scène qui existe, et le temps par lieu (console « temps ») vit dans Partie.
## Lancer : godot --headless --path . -s tests/test_code_mort.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

## Zone de sortie de chaque étage -> constante de l'étage suivant.
const SORTIES := {
	"montee": "BASSINS", "gouffre": "ETAGE_3", "fracture_antre": "ETAGE_4", "fournaises_cheminee": "ETAGE_5",
	"vents_nid": "ETAGE_6", "orage_coeur": "ETAGE_7",
}
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	verifier("L'ancien écran fin_demo.tscn n'existe plus", not ResourceLoader.exists("res://scenes/menu/fin_demo.tscn"))
	var restes: PackedStringArray = []
	for dossier in ["res://scripts", "res://scenes", "res://tests"]:
		_chercher(dossier, restes)
	verifier("Plus aucune référence à fin_demo.tscn ni à FIN_DEMO", restes.is_empty(), ", ".join(restes))
	for z in SORTIES:
		var script = load("res://scripts/monde/zones/%s.gd" % z)
		var cible := str(script.get(SORTIES[z])) if script else ""
		verifier("%s : la sortie mène à une scène qui existe (%s)" % [z, cible.get_file()], cible != "" and ResourceLoader.exists(cible))
	P.temps_sections = {"Bois de Cendre": 540, "Combats": 720, "Menu": 10}
	var t: String = P.texte_temps_sections()
	verifier("Le temps par lieu se lit dans Partie (du plus long au plus court)", t == "Combats 12 min · Bois de Cendre 9 min", t)
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func _chercher(dossier: String, restes: PackedStringArray) -> void:
	for f in DirAccess.get_files_at(dossier):
		if not (f.ends_with(".gd") or f.ends_with(".tscn")) or f == "test_code_mort.gd":
			continue
		var texte := FileAccess.get_file_as_string(dossier.path_join(f))
		if texte.contains("fin_demo.tscn") or texte.contains("FIN_DEMO") or texte.contains("menu/fin_demo.gd"):
			restes.append(f)
	for d in DirAccess.get_directories_at(dossier):
		_chercher(dossier.path_join(d), restes)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
