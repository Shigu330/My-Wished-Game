## Nom du jeu et version (SUIVI P-105, audit AU-21 à AU-24 du 01/12) : une seule graphie, « Pacte de Cendre »,
## dans le projet, l'export, l'écran titre, l'intro et le README ; l'exe porte la version du jeu ; le README
## n'annonce plus « ZQSD, WASD » comme deux jeux de touches.
## Lancer : godot --headless --path . -s tests/test_nom_version.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

const NOM := "Pacte de Cendre"
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	verifier("Nom du projet : « %s »" % NOM, str(ProjectSettings.get_setting("application/config/name")) == NOM,
		str(ProjectSettings.get_setting("application/config/name")))
	var presets := ConfigFile.new()
	verifier("export_presets.cfg se lit", presets.load("res://export_presets.cfg") == OK)
	var section := ""
	for s in presets.get_sections():
		if presets.has_section_key(s, "application/product_name"):
			section = s
	var produit := str(presets.get_value(section, "application/product_name", ""))
	var description := str(presets.get_value(section, "application/file_description", ""))
	verifier("Nom du produit de l'exe", produit.begins_with(NOM), produit)
	verifier("Description de l'exe", description.begins_with(NOM), description)
	var version := str(P.VERSION_JEU)
	for cle in ["application/file_version", "application/product_version"]:
		var v := str(presets.get_value(section, cle, ""))
		verifier("%s = version du jeu (%s)" % [cle.get_file(), version], v == version or v.begins_with(version + "."), v)
	var restes: PackedStringArray = []
	for chemin in ["res://project.godot", "res://export_presets.cfg", "res://README.md", "res://scripts/menu/menu_principal.gd",
			"res://scripts/menu/intro.gd"]:
		var t := FileAccess.get_file_as_string(chemin)
		if t.contains("Pacte De Cendre") or t.contains("\"Le Pacte de Cendre\""):
			restes.append(chemin.get_file())
	verifier("Plus de « Pacte De Cendre » ni de titre « Le Pacte de Cendre »", restes.is_empty(), ", ".join(restes))
	var readme := FileAccess.get_file_as_string("res://README.md")
	verifier("Le README porte le nom du jeu", readme.begins_with("# " + NOM))
	verifier("Le README n'annonce plus « ZQSD, WASD »", not readme.contains("ZQSD, WASD"))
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
