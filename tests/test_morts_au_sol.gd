## À la mort, une bête reste visible et posée au sol (SUIVI P-99, audit AU-10 du 01/12).
## L'Éboulis vivant et l'Automate s'enfonçaient sous le sol, l'hermine se retournait : leur Death du pack
## est écartée (« sans_animations » dans donnees/modeles.json) et la chute de secours de modeles.gd la
## remplace : la bête bascule sur le flanc, rien sous le sol, puis se relève si elle revient.
## Lancer : godot --headless --path . -s tests/test_morts_au_sol.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Sans les modèles Git LFS (copie du cloud), les tests sur les vrais modèles sont « SAUTÉS ».
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

const BETES := ["eboulis_vivant", "automate", "hermine"]
var nb := 0
var sautes := 0
var echecs: PackedStringArray = []
var M
var etape := 0
var temps := 0.0
var sujets: Array = []  # [nom, racine]


func _initialize() -> void:
	load("res://scripts/systeme/partie.gd").sans_sauvegarde = true
	# Animations des packs : sans les modèles Meshy du PC (eux ont leur propre Death), comme sur GitHub.
	load("res://scripts/monde/meshy.gd").desactive = true
	M = load("res://scripts/monde/modeles.gd")
	var d: Dictionary = load("res://scripts/systeme/donnees.gd").table("modeles", "modeles")
	for id in BETES:
		verifier("%s : sa Death du pack est écartée" % id, "Death" in d.get(id, {}).get("sans_animations", []))
	# Une bête de formes simples (toujours là, même sans LFS) : 0,6 m de large, 1,8 m de haut, 1 m de long.
	var racine := Node3D.new()
	var modele := Node3D.new()
	var boite := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.6, 1.8, 1.0)
	boite.mesh = bm
	boite.position.y = 0.9
	modele.add_child(boite)
	racine.add_child(modele)
	racine.set_meta("taille", bm.size)
	root.add_child(racine)
	sujets.append(["forme simple", racine])
	for id in BETES:
		var f := str(d.get(id, {}).get("fichiers", [""])[0])
		# Pointeur Git LFS, ou modèle jamais importé (copie sans LFS) : rien à animer.
		if FileAccess.get_file_as_string(f).begins_with("version https://git-lfs") or not ResourceLoader.exists(f):
			sauter("%s : chute au sol" % id)
			continue
		var r: Node3D = M.instancier(id)
		verifier("%s : le modèle se charge" % id, r != null)
		if r:
			root.add_child(r)
			verifier("%s : plus de Death du pack" % id, not r.get_meta("noms_animations", {}).has("Death"))
			sujets.append([id, r])


func _process(delta: float) -> bool:
	temps += delta
	match etape:
		0:
			for s in sujets:
				verifier("%s : la mort se joue (chute de secours)" % s[0], M.jouer(s[1], "Death"))
			etape = 1
			temps = 0.0
		1:
			if temps < 1.0:
				return false
			for s in sujets:
				var r: Node3D = s[1]
				var b: AABB = M.englobant(r.get_child(0))
				var t: Vector3 = r.get_meta("taille")
				verifier("%s : rien sous le sol après la chute" % s[0], b.position.y > -0.05 * maxf(1.0, t.y), "bas à %.2f m" % b.position.y)
				var haut: Vector3 = (r.get_child(0) as Node3D).transform.basis.y.normalized()
				verifier("%s : toujours visible, couchée" % s[0], r.get_child(0).visible and b.size.y > 0.02 and haut.dot(Vector3.UP) < 0.2,
					"hauteur %.2f m, inclinaison %.0f°" % [b.size.y, rad_to_deg(haut.angle_to(Vector3.UP))])
				M.jouer(r, "Idle")
				verifier("%s : se relève si elle revient" % s[0], not r.has_meta("chute") and absf(M.englobant(r.get_child(0)).size.y - t.y) < 0.05)
			return _fin()
	return false


func _fin() -> bool:
	print("\n%d tests, %d échec(s), %d sauté(s)." % [nb, echecs.size(), sautes])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)
	return true


func sauter(nom: String) -> void:
	sautes += 1
	print("SAUTÉ  " + nom + "  (modèles Git LFS absents)")


func verifier(nom: String, condition: bool, detail := "") -> void:
	nb += 1
	if condition:
		print("OK     ", nom)
	else:
		echecs.append(nom + ("" if detail == "" else " (" + detail + ")"))
		print("ÉCHEC  ", nom, "" if detail == "" else " (" + detail + ")")
