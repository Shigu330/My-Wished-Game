## Tronçons des étages : Etages.troncons() garde tous les champs d'etages.json dont le jeu se sert
## (dont « musique » : sans elle, les hameaux jouaient la musique de l'étage).
## Lancer : godot --headless --path . -s tests/test_troncons.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	var Et = load("res://scripts/monde/etages.gd")
	D.assurer()
	var etages: Dictionary = D.table("etages", "etages")
	verifier("Des étages existent", etages.size() >= 7, str(etages.size()))
	var fautes: PackedStringArray = []
	var avec_musique := 0
	for id_etage in etages:
		var json: Dictionary = etages[id_etage].get("troncons", {})
		var liste: Array = Et.troncons(str(id_etage))
		if liste.size() != json.size():
			fautes.append("%s : %d tronçons au lieu de %d" % [id_etage, liste.size(), json.size()])
		for t in liste:
			var src: Dictionary = json.get(t.id, {})
			if src.has("musique"):
				avec_musique += 1
				if str(t.get("musique", "")) != str(src.musique):
					fautes.append("%s/%s : musique « %s » au lieu de « %s »" % [id_etage, t.id, t.get("musique", ""), src.musique])
	verifier("Des tronçons ont leur propre musique", avec_musique >= 3, str(avec_musique))
	verifier("Etages.troncons() garde la musique de chaque tronçon", fautes.is_empty(), ", ".join(fautes))
	verifier("Le hameau de Souchebrune joue « hameau »", Et.troncons("etage_1").filter(func(t): return t.id == "hameau").map(func(t): return t.musique) == ["hameau"])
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
