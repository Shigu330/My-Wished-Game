extends SceneTree
## Ombres sans objet (SUIVI P-28) : la paroi de l'étage ne projette pas d'ombre, donc rien de haut et de fin
## posé dessus (veines de cristal de 30 à 58 m) ne doit en projeter : chacun jetait une longue bande d'ombre en
## diagonale sur le sol (clairière de l'étage 1, Pompes de l'étage 6) sans objet visible.
## Vérifie, aux étages 1 et 6, qu'aucun objet de l'étage lui-même (etage.gd) de plus de 20 m de haut et de
## moins de 2 m de large ne projette d'ombre. Voir aussi l'outil tests/outil_ombres.gd.
## Lancer : godot --headless --path . -s tests/test_ombres_etage.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const SCENES := ["res://scenes/zones/clairiere.tscn", "res://scenes/zones/orage_pompes.tscn"]

var ok := 0
var echecs: PackedStringArray = []
var P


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
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	P.equipe = ["kael"]
	P.sans_rencontres = true
	load("res://scripts/systeme/donnees.gd").assurer()
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("ÉCHEC  garde-fou : test interrompu au bout de 150 s")
		quit(1))
	_derouler.call_deferred()


func _derouler() -> void:
	for sc in SCENES:
		P.changer_zone(self, sc, "")
		for i in 120:
			await process_frame
		var fautifs: PackedStringArray = []
		var vus := 0
		for l in current_scene.find_children("*", "MeshInstance3D", true, false):
			var m := l as MeshInstance3D
			if m.mesh == null or m.get_parent() != current_scene:
				continue
			var b: AABB = m.global_transform * m.get_aabb()
			if b.size.y > 20.0 and maxf(b.size.x, b.size.z) < 2.0:
				vus += 1
				if m.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
					fautifs.append("%s (%s, %.0f m)" % [m.name, str(b.get_center().snapped(Vector3(1, 1, 1))), b.size.y])
		verifier("%s : les objets hauts et fins de l'étage (%d) ne projettent pas d'ombre" % [sc.get_file(), vus], vus > 0 and fautifs.is_empty(), ", ".join(fautifs.slice(0, 4)))
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
