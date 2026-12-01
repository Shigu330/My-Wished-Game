extends SceneTree
## Voûte des étages (SUIVI P-53) : chaque étage qui a une « voute » dans etages.json la reçoit
## avec sa coupole (du haut de la paroi jusqu'à l'oculus), ses cristaux et ce qui pend de la voûte ;
## rien ne descend assez bas pour gêner le héros ni ne fait d'ombre ; le tronc de la racine
## maîtresse monte jusque dans l'oculus. Les données sont relues comme un mod le ferait.
## Lancer : godot --headless --path . -s tests/test_voute.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Vérifie aussi l'eau de l'étang (P-135) : eau animée, filets du plafond et leur gerbe.
## Ne touche ni à la sauvegarde ni aux options.

var echecs: PackedStringArray = []
var nb := 0
var _etang: Node3D
var _image := 0


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	load("res://scripts/systeme/donnees.gd").assurer()
	var E = load("res://scripts/monde/etages.gd")
	var Voute = load("res://scripts/monde/voute.gd")
	var avec := 0
	for id in load("res://scripts/systeme/donnees.gd").valeur("etages", "etages", {}):
		var donnees = E.etage(id).get("voute", null)
		if not donnees is Dictionary:
			continue
		avec += 1
		var r: Dictionary = Voute.DEFAUTS.duplicate()
		r.merge(donnees, true)
		var paroi := float(E.etage(id).get("paroi", 0.0))
		verifier("%s : une voûte demande une paroi" % id, paroi > 0.0, str(paroi))
		var racine := Node3D.new()
		root.add_child(racine)
		var v: Node3D = Voute.construire(racine, Vector3.ZERO, paroi, donnees, StandardMaterial3D.new())
		var coupole: MeshInstance3D = v.get_node_or_null("Coupole")
		verifier("%s : la coupole est construite" % id, coupole != null)
		if coupole:
			var b := coupole.get_aabb()
			verifier("%s : elle couvre toute la paroi" % id, b.size.x >= paroi * 2.0 - 1.0, "%.0f m pour %.0f" % [b.size.x, paroi * 2.0])
			verifier("%s : elle part du haut de la paroi" % id, absf(b.position.y - float(r.hauteur_bord)) < 0.5, "%.1f m" % b.position.y)
			# Godot montre la face dont les sommets tournent dans le sens horaire : le produit
			# vectoriel du premier triangle doit monter pour que la face visible regarde le sol.
			var tri: PackedVector3Array = coupole.mesh.get_faces()
			var n := (tri[1] - tri[0]).cross(tri[2] - tri[0])
			verifier("%s : on la voit d'en dessous (face tournée vers le sol)" % id, n.y > 0.0, "%.2f" % n.y)
			verifier("%s : elle monte vers l'oculus" % id, b.end.y > float(r.hauteur_bord) + 10.0 and b.end.y <= float(r.hauteur_sommet), "%.1f m" % b.end.y)
		var cristaux: MultiMeshInstance3D = v.get_node_or_null("Cristaux")
		verifier("%s : des cristaux sertissent la voûte" % id, cristaux != null and cristaux.multimesh.instance_count == int(r.nb_cristaux))
		var suspendus: MeshInstance3D = v.get_node_or_null("Racines") if str(r.suspendus) == "racines" else v.get_node_or_null("Stalactites")
		if str(r.suspendus) != "aucun":
			verifier("%s : des %s pendent de la voûte" % [id, r.suspendus], suspendus != null)
			if suspendus:
				var bs := suspendus.get_aabb()
				verifier("%s : rien ne pend plus bas que 20 m (au-dessus des arbres et du héros)" % id, bs.position.y > 20.0, "%.1f m" % bs.position.y)
				verifier("%s : ce qui pend reste sous la paroi" % id, Vector2(bs.position.x, bs.position.z).length() < paroi * 1.42)
		var ombres := 0
		for g in v.find_children("*", "GeometryInstance3D", true, false):
			if (g as GeometryInstance3D).cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF:
				ombres += 1
		verifier("%s : la voûte ne fait aucune ombre" % id, ombres == 0, "%d" % ombres)
		racine.free()
		verifier("%s : le plafond est au sommet au centre et au bord contre la paroi" % id,
			is_equal_approx(Voute.hauteur_plafond(donnees, paroi, 0.0), float(r.hauteur_sommet))
			and absf(Voute.hauteur_plafond(donnees, paroi, paroi) - float(r.hauteur_bord)) < 1.0)
	verifier("Au moins un étage a sa voûte (l'étage 1)", avec >= 1, str(avec))
	# Un mod sans « voute » : l'étage garde son ciel ouvert (aucune erreur).
	var mod := Node3D.new()
	root.add_child(mod)
	var v2: Node3D = Voute.construire(mod, Vector3.ZERO, 80.0, {"suspendus": "aucun", "nb_cristaux": 5}, StandardMaterial3D.new())
	verifier("Une voûte sans suspendus se construit", v2.get_node_or_null("Racines") == null and v2.get_node_or_null("Stalactites") == null and v2.get_node_or_null("Coupole") != null)
	mod.free()
	# L'étang de l'étage 1 (SUIVI P-135) : une eau animée, et les filets du plafond y font une gerbe.
	var P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_rencontres = true
	load("res://scripts/monde/zone_base.gd")._demarre = true
	_etang = load("res://scenes/zones/etang.tscn").instantiate()
	root.add_child(_etang)


## La zone se construit au fil des premières images : on la regarde à la troisième.
func _process(_d: float) -> bool:
	_image += 1
	if _image < 3:
		return false
	var etang := _etang
	var anime := false
	var filets := 0
	var gerbes := 0
	for m in etang.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var mat: Material = (mi.mesh as PrimitiveMesh).material if mi.mesh is PrimitiveMesh else null
		if mi.has_meta("surface_bloquante") and mat is ShaderMaterial and (mat as ShaderMaterial).shader == load("res://shaders/eau.gdshader"):
			anime = true
		if mat is ShaderMaterial and str((mat as ShaderMaterial).shader.code).contains("Un ruban d'eau qui coule"):
			filets += 1
		if mi.mesh is CylinderMesh and is_equal_approx((mi.mesh as CylinderMesh).top_radius, 0.9):
			gerbes += 1
	verifier("L'étang a l'eau animée des étages (rides, reflets)", anime)
	verifier("Les filets d'eau coulent jusqu'à l'étang et y font une gerbe", filets == 3 and gerbes == 3, "%d filets, %d gerbes" % [filets, gerbes])
	etang.free()
	print("%d tests, %d échec(s)" % [nb, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
	return false
