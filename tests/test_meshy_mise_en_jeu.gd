extends SceneTree
## Mise en jeu des modèles Meshy du lot é19 (plan studio, P-240, 05/12) : porte, chaînes et escalier de la Montée,
## objets et plantes de l'étage 1. Chaque forme simple est « habillée » par son modèle (Zone._modele_ajuste), à la
## même taille ; sans le fichier, la forme simple reste (repli). Les fichiers Meshy ne sont que sur le PC (licence
## privée, assets/meshy/ ignoré par Git) : dans le cloud, la mise à la taille est vérifiée avec un modèle du dépôt,
## et les tests sur les vrais modèles sont « SAUTÉS ».
## Lancer : godot --headless --path . -s tests/test_meshy_mise_en_jeu.gd
## Affiche chaque test « OK », « ÉCHEC » ou « SAUTÉ », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

var ok := 0
var echecs: PackedStringArray = []
var sautes := 0

## Modèle du lot -> script qui le pose (le branchement est vérifié dans le code).
const LOT := {
	"porte_racine": "res://scripts/monde/zones/poste.gd",
	"chaines_cadenas": "res://scripts/monde/zones/poste.gd",
	"escalier_racine": "res://scripts/monde/zones/montee.gd",
	"palier_racine": "res://scripts/monde/zones/montee.gd",
	"oeil_seve": "res://scripts/monde/zones/montee.gd",
	"rideau_lianes": "res://scripts/monde/zones/montee.gd",
	"noeud_lianes": "res://scripts/monde/zones/montee.gd",
	"graine_lumiere": "res://scripts/monde/zones/montee.gd",
	"cristal_sanctuaire": "res://scripts/monde/zones/souchebrune.gd",
	"cristal_socle": "res://scripts/monde/zone_lieux.gd",
	"roseaux": "res://scripts/monde/zones/etang.gd",
	"nenuphar": "res://scripts/monde/zones/etang.gd",
	"pierres_gue": "res://scripts/monde/zones/etang.gd",
	"racine_creuse": "res://scripts/monde/zones/etang.gd",
	"sceau_cristal": "res://scripts/monde/zones/etang.gd",
	"sureau": "res://scripts/test/scene_test.gd",
	"panneau": "res://scripts/monde/zone_decor.gd",
	"table": "res://scripts/monde/zone_decor.gd",
	"lit": "res://scripts/monde/zone_reveil.gd",
	"trophees": "res://scripts/monde/zone_reveil.gd",
	"tableau_chasse": "res://scripts/monde/zone_ennemis.gd",
}
## Posés par le catalogue seul (même nom que le modèle du pack) ou gardés pour plus tard.
const PAR_CATALOGUE := ["pile_bois", "abri_etang"]


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func sauter(nom: String) -> void:
	sautes += 1
	print("SAUTÉ  %s  (modèle absent : fichiers Meshy seulement sur le PC, ou dépôt sans Git LFS)" % nom)


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	load("res://scripts/systeme/donnees.gd").assurer()
	_derouler.call_deferred()


func _derouler() -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var Decor = load("res://scripts/monde/zone_decor.gd")
	var table: Dictionary = D.table("meshy", "modeles")

	# 1. Données : chaque modèle du lot a son entrée dans le magasin Meshy.
	var manquants: Array = []
	for nom in LOT.keys() + PAR_CATALOGUE:
		var f := str((table.get(nom, {}) as Dictionary).get("fichier", ""))
		if not f.begins_with("res://assets/meshy/") or f.get_extension() != "glb":
			manquants.append(nom)
	verifier("meshy.json : les 23 modèles du lot é19 ont leur fichier dans le magasin Meshy", manquants.is_empty(), str(manquants))

	# 2. Branchement : chaque modèle est posé par le script de son lieu.
	var non_poses: Array = []
	for nom in LOT:
		var code := FileAccess.get_file_as_string(str(LOT[nom]))
		if not ("\"%s\"" % nom) in code:
			non_poses.append("%s (%s)" % [nom, LOT[nom]])
	verifier("Chaque modèle du lot est posé dans le code de son lieu", non_poses.is_empty(), str(non_poses))

	# 3. Mise à la taille : facteurs par axe, et un axe à 0 suit les autres.
	var f1: Vector3 = Decor.facteurs_ajustes(Vector3(1.0, 1.0, 1.0), Vector3(2.0, 3.0, 4.0))
	verifier("Facteurs par axe : (1, 1, 1) vers (2, 3, 4)", f1.is_equal_approx(Vector3(2.0, 3.0, 4.0)), str(f1))
	var f2: Vector3 = Decor.facteurs_ajustes(Vector3(1.0, 2.0, 1.0), Vector3(2.0, 0.0, 4.0))
	verifier("Un axe à 0 prend la moyenne des autres facteurs", f2.is_equal_approx(Vector3(2.0, 3.0, 4.0)), str(f2))
	var f3: Vector3 = Decor.facteurs_ajustes(Vector3(1.0, 1.0, 1.0), Vector3.ZERO)
	verifier("Sans taille voulue, l'échelle reste 1", f3.is_equal_approx(Vector3.ONE), str(f3))

	# 3 bis. Captures du PC (05/12) : le lit n'entre plus dans le mur des trophées, et reste où il est s'il est libre.
	var lit: Vector3 = Decor.lit_hors_du_mur(Vector3(1.4, 0.0, 0.73), Vector3.ZERO)
	verifier("Un lit qui chevauche le mur des trophées recule vers la pièce, juste devant lui", is_equal_approx(lit.z, -1.55)
		and is_equal_approx(lit.x, 1.4), str(lit))
	verifier("Un lit loin du mur ne bouge pas", Decor.lit_hors_du_mur(Vector3(2.4, 0.0, -1.0), Vector3.ZERO)
		.is_equal_approx(Vector3(2.4, 0.0, -1.0)))

	# 4. Habiller une forme : le modèle prend la taille voulue ; sans modèle, rien n'est posé (repli).
	var zone: Node3D = Decor.new()
	root.add_child(zone)
	var voulu := Vector3(1.6, 0.8, 0.9)
	var m: Node3D = zone._modele_ajuste("table", zone, Vector3(1.0, 0.0, 2.0), 0.0, voulu)
	if m == null:
		# Sans Git LFS (vérification GitHub), aucune table ne se charge : les deux vérifications sont sautées.
		sauter("Le modèle habille à la taille voulue (aucune table présente)")
		sauter("… posé à la place demandée et marqué « habillé » (aucune table présente)")
	else:
		var t: Vector3 = (m.get_meta("taille") as Vector3) * m.scale
		verifier("Le modèle habille à la taille voulue (table 1,6 × 0,8 × 0,9 m)", t.is_equal_approx(voulu), str(t))
		verifier("… posé à la place demandée et marqué « habillé »", m.position.is_equal_approx(Vector3(1.0, 0.0, 2.0))
			and m.get_meta("habille", "") == "table", str(m.position))
	verifier("Un modèle absent ne pose rien : la forme simple reste",
		zone._modele_ajuste("modele_absent_e19", zone, Vector3.ZERO, 0.0, Vector3.ONE) == null)

	# 5. Cacher les formes : les maillages se cachent, collisions et lumières restent.
	var corps := StaticBody3D.new()
	var forme := MeshInstance3D.new()
	var col := CollisionShape3D.new()
	var lum := OmniLight3D.new()
	for n in [forme, col, lum]:
		corps.add_child(n)
	Decor.cacher_formes(corps)
	verifier("Les formes simples se cachent ; collision et lumière restent", not forme.visible and col.get_parent() == corps
		and lum.visible)
	corps.free()
	zone.queue_free()

	# 6. Sur le PC : chaque vrai modèle se charge et se pose.
	var Modeles = load("res://scripts/monde/modeles.gd")
	var presents := 0
	var rates: Array = []
	for nom in LOT.keys() + PAR_CATALOGUE:
		var f := str((table.get(nom, {}) as Dictionary).get("fichier", ""))
		if not ResourceLoader.exists(f):
			continue
		presents += 1
		var n: Node3D = Modeles.instancier(nom)
		if n == null:
			rates.append(nom)
		else:
			n.free()
	if presents == 0:
		sauter("Les 23 vrais modèles se chargent")
	else:
		verifier("Les vrais modèles présents se chargent (%d)" % presents, rates.is_empty(), str(rates))

	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)
