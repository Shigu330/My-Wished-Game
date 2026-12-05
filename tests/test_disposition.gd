extends SceneTree
## Disposition par règles (03/12, donnees/disposition.json, scripts/monde/disposition.gd) : les règles sont valides,
## la variation (règle 10) est stable et bornée, et dans chaque lieu de l'étage 1 (plus la place des Forges) :
## tout ce que les règles demandent trouve sa place, rien de posé par les règles ne traverse un autre objet,
## le repère est là, chaque maison du hameau a son sentier, et deux habitants ne se tiennent jamais l'un dans l'autre
## ni dans un objet solide (règle 6).
## Lancer : godot --headless --path . -s tests/test_disposition.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde, emplacement 9).

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Disposition := preload("res://scripts/monde/disposition.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")
## Les lieux essayés dans la scène (étage 1, plus les Forges pour ses habitants).
const LIEUX := [
	"res://scenes/zones/souchebrune.tscn",
	"res://scenes/test/scene_test.tscn",
	"res://scenes/zones/etang.tscn",
	"res://scenes/zones/poste.tscn",
	"res://scenes/zones/route.tscn",
	"res://scenes/zones/clairiere.tscn",
	"res://scenes/zones/fournaises_forges.tscn",
]
## Repère attendu par lieu (meta « modele » d'un nœud de la zone).
const REPERES := {
	"res://scenes/zones/souchebrune.tscn": "tour_cloche",
	"res://scenes/zones/etang.tscn": "moulin",
	"res://scenes/zones/route.tscn": "ecurie",
}

var echecs: PackedStringArray = []
var nb := 0
var sautes := 0
## Sans les modèles Git LFS (vérification GitHub, copie sans LFS), rien du catalogue ne se pose : les vérifications
## qui demandent un vrai modèle (tout posé, repère, sentiers devant les portes) sont SAUTÉES, le reste est joué.
var modeles_la := true
var meshy_la := true
var P
var _zone: Node3D
var _i := 0
var _n := 0


func sauter(nom: String, pourquoi := "modèles Git LFS absents") -> void:
	sautes += 1
	print("SAUTÉ  " + nom + "  (" + pourquoi + ")")


## Vrai si les modèles Meshy des bâtiments sont là (ils sont hors Git : seul le PC et l'export les ont).
static func meshy_presents() -> bool:
	for chemin in ["res://assets/meshy/decor/maison_souche.glb", "res://assets/meshy/decor/maison.glb"]:
		if not ResourceLoader.exists(chemin):
			return false
	return true


## Vrai si les modèles du catalogue sont là (pas des pointeurs Git LFS).
static func modeles_presents() -> bool:
	for nom in ["arbre", "maison_souche", "tour_cloche"]:
		var f := str((Modeles.entree(nom).get("fichiers", [""]) as Array)[0])
		if not ResourceLoader.exists(f) or FileAccess.get_file_as_string(f).begins_with("version https://git-lfs"):
			return false
	return true


func verifier(nom: String, ok: bool, detail := "") -> void:
	nb += 1
	print(("OK     " if ok else "ÉCHEC  ") + nom + ("" if detail == "" else "  (" + detail + ")"))
	if not ok:
		echecs.append(nom)


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.emplacement = 9
	P.equipe = ["kael", "aren"]
	P.drapeaux = {"pacte_fait": true}
	Donnees.assurer()
	modeles_la = modeles_presents()
	meshy_la = meshy_presents()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	_donnees()
	_variation()
	_de_nom()


func _donnees() -> void:
	var zones: Dictionary = Donnees.table("disposition", "zones")
	verifier("Des règles pour les six lieux de l'étage 1", zones.size() >= 6 and LIEUX.slice(0, 6).all(func(l): return zones.has(l)), str(zones.keys()))
	var sans_scene: Array = zones.keys().filter(func(k): return not ResourceLoader.exists(str(k)))
	verifier("Chaque lieu des règles est une scène qui existe", sans_scene.is_empty(), str(sans_scene))
	var inconnus: Array = []
	var sans_raison: Array = []
	for k in zones:
		var r: Dictionary = zones[k]
		for o in r.get("reperes", []) + r.get("objets", []):
			if Modeles.entree(str(o.modele)).is_empty():
				inconnus.append(str(o.modele))
			if str(o.get("raison", "")) == "":
				sans_raison.append("%s %s" % [o.modele, o.pos])
		for g in r.get("groupes", []) + r.get("bosquets", []):
			for c in g.get("couches", []):
				if Modeles.entree(str(c.modele)).is_empty():
					inconnus.append(str(c.modele))
	verifier("Chaque modèle nommé est au catalogue (donnees/modeles.json)", inconnus.is_empty(), str(inconnus))
	verifier("Chaque repère et chaque objet dit pourquoi il est là (règle 5)", sans_raison.is_empty(), str(sans_raison))


## « de » devant un nom de forgeron (zone_secrets.gd › de_nom) : élision et contraction.
func _de_nom() -> void:
	var Z = load("res://scripts/monde/zone_secrets.gd")
	var cas := {"Les Braisiers": "des Braisiers", "Pernelle": "de Pernelle", "Orin": "d'Orin", "Le Guet": "du Guet",
		"La Forge": "de la Forge", "L'Atelier": "de l'Atelier", "Hesk": "d'Hesk"}
	var faux: Array = cas.keys().filter(func(k): return Z.de_nom(k) != cas[k])
	verifier("Noms de forge : « de » s'élide et se contracte (des Braisiers, d'Orin, du Guet…)", faux.is_empty(),
		str(faux.map(func(k): return Z.de_nom(k))))


func _variation() -> void:
	var avec := Node3D.new()
	avec.scene_file_path = "res://scenes/zones/souchebrune.tscn"
	var sans := Node3D.new()
	sans.scene_file_path = "res://scenes/zones/inexistante.tscn"
	var v: Dictionary = Donnees.table("disposition", "variation")
	var rot := deg_to_rad(float(v.objets.rotation_deg)) + 0.0001
	var pct := float(v.objets.taille_pct) / 100.0 + 0.0001
	var bornes := true
	var differents := {}
	for i in 60:
		var p := Vector3(i * 1.7 - 40.0, 0.0, i * 0.9 - 20.0)
		var a := Disposition.variation(avec, "tonneau", p, false, {})
		bornes = bornes and absf(a.x) <= rot and absf(a.y - 1.0) <= pct
		differents[snappedf(a.x, 0.01)] = true
	verifier("Variation bornée (±%.0f°, ±%.0f %%) et jamais en grille (rotations différentes)" % [v.objets.rotation_deg, v.objets.taille_pct], bornes and differents.size() > 30, str(differents.size()))
	var p0 := Vector3(3.3, 0.0, -7.1)
	verifier("Variation stable : même objet, même place, même résultat", Disposition.variation(avec, "caisse", p0, false, {}) == Disposition.variation(avec, "caisse", p0, false, {}))
	verifier("Pas de variation hors des lieux qui ont des règles", Disposition.variation(sans, "caisse", p0, false, {}) == Vector2(0.0, 1.0))
	verifier("« fixe » et les modèles de « sans » (barrières alignées) ne varient pas",
		Disposition.variation(avec, "caisse", p0, false, {"fixe": true}) == Vector2(0.0, 1.0) and Disposition.variation(avec, "barriere", p0, false, {}) == Vector2(0.0, 1.0))
	var b := Disposition.variation(avec, "maison_souche", p0, true, {})
	verifier("Un bâtiment varie moins (±%.0f°)" % v.batiments.rotation_deg, absf(b.x) <= deg_to_rad(float(v.batiments.rotation_deg)) + 0.0001)
	avec.free()
	sans.free()


func _process(_d: float) -> bool:
	_n += 1
	if _zone == null:
		if _i >= LIEUX.size():
			print("\n%d tests OK, %d échec(s), %d sauté(s)." % [nb - echecs.size(), echecs.size(), sautes])
			quit(1 if echecs.size() > 0 else 0)
			return false
		P.zone = LIEUX[_i]
		_zone = load(LIEUX[_i]).instantiate()
		root.add_child(_zone)
		_n = 0
		return false
	if _n < 3:
		return false
	_verifier_lieu(_zone)
	_zone.queue_free()
	_zone = null
	_i += 1
	return false


func _verifier_lieu(z: Node3D) -> void:
	var lieu := str(z.scene_file_path).get_file().get_basename()
	var regles := Disposition.regles(z)
	if not regles.is_empty():
		var refus: Array = z.get_meta("disposition_refus", ["(pas appliqué)"])
		if modeles_la and meshy_la:
			verifier("%s : tout ce que les règles demandent a trouvé sa place" % lieu, refus.is_empty(), str(refus))
		elif modeles_la:
			# Copie avec Git LFS mais sans les modèles Meshy (hors Git, gitignorés) : les bâtiments reprennent
			# leur ancien modèle, d'une autre emprise, et la disposition est réglée sur les emprises Meshy du jeu.
			sauter("%s : tout ce que les règles demandent a trouvé sa place" % lieu, "modèles Meshy absents, hors Git")
		else:
			sauter("%s : tout ce que les règles demandent a trouvé sa place" % lieu)
	# Rien ne traverse : deux objets solides posés ne se chevauchent pas (règle 10).
	var solides: Array = z.emprises.filter(func(e): return bool(e.get("solide", false)) and e.get("noeud") != null and str(e.nom) != "tente")
	var croises: Array = []
	for i in solides.size():
		for j in range(i + 1, solides.size()):
			var a: Dictionary = solides[i]
			var b: Dictionary = solides[j]
			if Vector2(a.pos.x - b.pos.x, a.pos.z - b.pos.z).length() < (float(a.rayon) + float(b.rayon)) * 0.5:
				croises.append("%s/%s" % [a.nom, b.nom])
	verifier("%s : aucun objet solide dans un autre" % lieu, croises.is_empty(), str(croises))
	# Correction 03/12 (« un arbre dans l'eau, sur le nénuphar ») : rien de solide ni d'arbre dans l'eau de l'étang,
	# sauf sur l'îlot du vieux saule (le gué y mène) ; rien sur le nénuphar d'aube qu'on cueille.
	if lieu == "etang":
		var Etang = load("res://scripts/monde/zones/etang.gd")
		var mouilles: Array = []
		var corps_habilles := 0
		for n in z.find_children("*", "Node3D", true, false):
			# Les objets posés : un modèle nommé, ou un corps solide qui en porte un (arbre, roche…). Le sol, le relief
			# et le bord de l'eau (qui retient le héros) ne sont pas des objets posés.
			# P-242 : un « habit » Meshy (é19, Zone._modele_ajuste, meta « habille ») prend la place et la taille d'une
			# forme simple (le nénuphar habille la fleur, les pierres plates le gué) : seul ce nœud habit ne compte pas.
			# P-243 (M1 de la relecture v39) : un corps solide qui porte un habit (la racine creuse) reste compté.
			var porte_modele: bool = (n.has_meta("modele") and not n.has_meta("habille")) or n.get_children().any(
				func(c): return c.has_meta("modele") and (n is StaticBody3D or not c.has_meta("habille")))
			if not porte_modele:
				continue
			if n is StaticBody3D and n.get_children().any(func(c): return c.has_meta("habille")):
				corps_habilles += 1
			var p: Vector3 = z.global_transform.affine_inverse() * n.global_position
			var e: float = Vector2((p.x - Etang.EAU.x) / Etang.RAYON_EAU.x, (p.z - Etang.EAU.z) / Etang.RAYON_EAU.y).length()
			var sur_ilot: bool = Vector2(p.x - Etang.EAU.x, p.z - Etang.EAU.z).length() < Etang.ILOT
			var fleur: Vector3 = Etang.EAU + Vector3(-1.0, 0.0, -Etang.RAYON_EAU.y + 0.5)
			if (e < 0.95 and not sur_ilot) or Vector2(p.x - fleur.x, p.z - fleur.z).length() < 1.2:
				mouilles.append("%s %s (%.1f, %.1f)" % [n.name, str(n.get_meta("modele", "")), p.x, p.z])
		verifier("etang : rien de solide dans l'eau hors de l'îlot, rien sur le nénuphar d'aube", mouilles.is_empty(), str(mouilles))
		# P-243 (M1) : la racine creuse, corps solide habillé par son modèle Meshy, reste surveillée.
		if meshy_la:
			verifier("etang : un corps solide habillé (la racine creuse) reste surveillé (%d)" % corps_habilles, corps_habilles >= 1)
		else:
			sauter("etang : un corps solide habillé (la racine creuse) reste surveillé", "modèles Meshy absents, hors Git")
		# L'îlot se lit comme une île : une berge de terre qui sort de l'eau, plus large que son dessus d'herbe.
		var berge := z.get_children().any(func(n): return n is MeshInstance3D and n.mesh is CylinderMesh 			and (n.mesh as CylinderMesh).bottom_radius > Etang.ILOT + 0.5 and (n.mesh as CylinderMesh).height >= 0.3)
		verifier("etang : l'îlot du vieux saule a sa berge (pas un disque plat)", berge)
	# Correction 03/12 : l'enclume où l'on forge porte un nom juste (« des Braisiers », pas « de Les Braisiers ») et
	# c'est l'enclume du catalogue, pas une boîte.
	if lieu in ["souchebrune", "fournaises_forges"]:
		var voulu_nom: String = {"souchebrune": "Enclume de Pernelle", "fournaises_forges": "Enclume des Braisiers"}[lieu]
		var enclumes: Array = z.carte.filter(func(e): return str(e.get("type", "")) == "lieu" and str(e.get("texte", "")).begins_with("Enclume d"))
		verifier("%s : l'enclume de forge s'appelle « %s »" % [lieu, voulu_nom], enclumes.size() == 1 and str(enclumes[0].texte) == voulu_nom,
			str(enclumes.map(func(e): return e.texte)))
		if not modeles_la:
			sauter("%s : l'enclume de forge est le modèle du catalogue" % lieu)
		elif enclumes.size() == 1:
			var pe: Vector3 = (enclumes[0].noeud as Node3D).position
			var modele := z.find_children("*", "Node3D", true, false).any(func(n): return str(n.get_meta("modele", "")) == "enclume" 				and Vector2(n.global_position.x - z.to_global(pe).x, n.global_position.z - z.to_global(pe).z).length() < 0.6)
			verifier("%s : l'enclume de forge est le modèle du catalogue" % lieu, modele)
	if REPERES.has(str(z.scene_file_path)) and not modeles_la:
		sauter("%s : le repère est là" % lieu)
	elif REPERES.has(str(z.scene_file_path)):
		var voulu: String = REPERES[str(z.scene_file_path)]
		var trouve := z.find_children("*", "Node3D", true, false).any(func(n): return str(n.get_meta("modele", "")) == voulu)
		verifier("%s : le repère est là (%s)" % [lieu, voulu], trouve)
	if lieu == "souchebrune" and not modeles_la:
		sauter("souchebrune : chaque maison a un sentier devant sa porte")
	elif lieu == "souchebrune":
		var maisons: Array = z.portes.filter(func(p): return str(p.modele) in ["maison_souche", "maison_pierre", "auberge", "tronc_creux"])
		var relies := maisons.filter(func(p): return z.sur_chemin(p.pos + (p.avant as Vector3) * (float(p.profondeur) / 2.0 + 0.4), 0.0))
		verifier("souchebrune : chaque maison a un sentier devant sa porte (%d/%d)" % [relies.size(), maisons.size()], maisons.size() >= 5 and relies.size() == maisons.size())
	# P-243 (M2 de la relecture v39) : le héros n'entre dans aucun tronc d'arbre solide (le vieux chêne de la clairière,
	# les arbres morts du Bois). Avant, un cylindre de 0,25 m laissait le héros au milieu des troncs creux Meshy.
	if lieu in ["scene_test", "clairiere"] and not modeles_la:
		sauter("%s : le héros n'entre dans aucun tronc d'arbre solide" % lieu)
	elif lieu in ["scene_test", "clairiere"]:
		var res := _troncs_traverses(z)
		verifier("%s : le héros n'entre dans aucun tronc d'arbre solide (%d arbres, 8 directions)" % [lieu, res[1]],
			res[1] > 0 and (res[0] as Array).is_empty(), str(res[0]))
	# Règle 6 : habitants jamais l'un dans l'autre, ni dans un objet solide.
	var lieux := {}
	for e in z.carte:
		if str(e.get("type", "")) == "lieu":
			lieux[e.get("noeud")] = true
	var pnjs: Array = z.get_children().filter(func(n): return n.get("lignes") != null and n.get("errance") != null and not lieux.has(n))
	var serres: Array = []
	for i in pnjs.size():
		for j in range(i + 1, pnjs.size()):
			var d := Vector2(pnjs[i].position.x - pnjs[j].position.x, pnjs[i].position.z - pnjs[j].position.z).length()
			if d < 1.2 + float(pnjs[i].errance) + float(pnjs[j].errance):
				serres.append("%s/%s (%.1f m)" % [pnjs[i].nom, pnjs[j].nom, d])
	verifier("%s : aucun habitant dans un autre (%d habitants)" % [lieu, pnjs.size()], serres.is_empty(), str(serres))
	var dedans: Array = []
	for p in pnjs:
		for e in z.emprises:
			if bool(e.get("solide", false)) and e.get("noeud") != null and Vector2(p.position.x - e.pos.x, p.position.z - e.pos.z).length() < float(e.rayon) * 0.6:
				dedans.append("%s dans %s" % [p.nom, e.nom])
	verifier("%s : aucun habitant dans un objet solide" % lieu, dedans.is_empty(), str(dedans))


## P-243 : pour chaque arbre solide à « tronc » posé par le catalogue, une capsule de la taille du héros (0,35 × 1,7 m)
## marche à pas de 5 cm vers l'axe depuis 8 directions (à 3,5 m) et s'arrête au premier contact. Là, aucun sommet du
## modèle (entre 0,4 et 1,7 m au-dessus du pied, sans les paliers de détail) n'est à l'intérieur de son corps, à 15 cm
## près (le contour de collision suit le tronc, pas chaque brindille). Rend [les arbres traversés, le nombre d'arbres].
func _troncs_traverses(z: Node3D) -> Array:
	var corps := CharacterBody3D.new()
	var forme := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.7
	forme.shape = capsule
	forme.position.y = 0.85
	corps.add_child(forme)
	z.add_child(corps)
	var traverses: Array = []
	var nb_arbres := 0
	for e in z.emprises:
		var arbre = e.get("noeud")
		if not (arbre is StaticBody3D) or not bool(e.get("solide", false)) or not bool(Modeles.entree(str(e.nom)).get("tronc", false)):
			continue
		nb_arbres += 1
		var centre: Vector3 = (arbre as Node3D).global_position
		var points := PackedVector2Array()
		for mi in (arbre as Node).find_children("*", "MeshInstance3D", true, false):
			var palier := false
			var x: Node = mi
			while x != arbre:
				palier = palier or str(x.name).begins_with("Palier")
				x = x.get_parent()
			if palier or (mi as MeshInstance3D).mesh == null:
				continue
			var m: Mesh = (mi as MeshInstance3D).mesh
			var g: Transform3D = (mi as MeshInstance3D).global_transform
			for s in m.get_surface_count():
				for v in m.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					var p: Vector3 = g * v
					if p.y - centre.y >= 0.4 and p.y - centre.y <= 1.7 and Vector2(p.x - centre.x, p.z - centre.z).length() < 3.5:
						points.append(Vector2(p.x, p.z))
		for sec in 8:
			var dir := Vector3(cos(deg_to_rad(sec * 45.0)), 0.0, sin(deg_to_rad(sec * 45.0)))
			corps.global_position = centre + dir * 3.5 + Vector3.UP * 0.4
			for _pas in 80:
				var reste := Vector3(centre.x - corps.global_position.x, 0.0, centre.z - corps.global_position.z)
				if reste.length() < 0.05 or corps.move_and_collide(reste.normalized() * 0.05):
					break
			var axe := Vector2(corps.global_position.x, corps.global_position.z)
			var profond := 0.0
			for q in points:
				profond = maxf(profond, 0.35 - q.distance_to(axe))
			if profond > 0.15:
				traverses.append("%s (%.1f, %.1f) depuis %d° : le tronc entre de %.2f m dans le héros (arrêté à %.2f m de l'axe)" % [
					e.nom, centre.x, centre.z, sec * 45, profond, axe.distance_to(Vector2(centre.x, centre.z))])
	corps.free()
	return [traverses, nb_arbres]
