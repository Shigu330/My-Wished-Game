## Noms flottants du monde (SUIVI P-171, demandes de jonathan du 03/12).
## Monstres : chaque ennemi et chaque bête qu'on peut combattre montre « Nom · Niv N » au-dessus de sa tête,
## tout le temps, à toute distance, même derrière le décor (précision du 03/12, 23 h 15) ; taille fixe, coloré
## selon l'écart de niveau (règle au Codex) ; les niveaux sont ceux du combat ; rien ne se chevauche à 3 ou 4 ;
## en combat, chaque ennemi montre son nom et son niveau en permanence.
## Objets et récoltables : même style sans niveau, effacés au-delà de la portée des données et derrière un mur ;
## un coffre vidé ou un récoltable pris montre son état ; dans le hameau, le Bois et l'étang, chaque objet
## interactif et chaque récoltable a un nom non vide.
## Lancer : godot --headless --path . -s tests/test_etiquettes_monstres.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde).
extends SceneTree

var ok := 0
var echecs: PackedStringArray = []
var P
var R
var E


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "" if detail == "" else "  (" + detail + ")")


func _initialize() -> void:
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	R = load("res://scripts/combat/rencontres.gd")
	E = load("res://scripts/monde/etiquettes_monstres.gd")
	_lancer.call_deferred()


func _lancer() -> void:
	# 1. Texte et paliers.
	verifier("Texte : « Loup de cendre · Niv 4 »", E.texte("Loup de cendre", [4]) == "Loup de cendre · Niv 4")
	verifier("Texte d'un groupe de plusieurs niveaux : « Niv 3–5 »", E.texte("Bandits", [5, 3, 4]) == "Bandits · Niv 3–5")
	var paliers := [R.palier_ecart(16, 10), R.palier_ecart(13, 10), R.palier_ecart(12, 10), R.palier_ecart(8, 10), R.palier_ecart(7, 10)]
	verifier("Paliers d'écart : +6 bien plus fort, +3 plus fort, +2 et −2 égal, −3 plus faible",
		paliers == ["bien_plus_fort", "plus_fort", "egal", "egal", "plus_faible"], str(paliers))
	var t: Dictionary = R.regles().get("ecart_etiquette", {})
	var codex := ""
	for r in load("res://scripts/menu/menu_equipe_base.gd").REGLES_CODEX:
		if str(r[0]) == "Niveau des ennemis":
			codex = str(r[1])
	verifier("La règle est au Codex, avec les mêmes chiffres que les données (+6, +3 à +5, −2 à +2, −3)",
		codex != "" and int(t.get("bien_plus_fort", 0)) == 6 and int(t.get("plus_fort", 0)) == 3 and int(t.get("plus_faible", 0)) == -3
			and codex.contains("+6") and codex.contains("+3 à +5") and codex.contains("−2 à +2") and codex.contains("−3"))

	# 2. Les niveaux affichés sont ceux du combat : même calcul que l'arène, pour chaque groupe, avec 1 et 4 héros.
	var arene = load("res://scripts/combat/arene_visuels.gd").new()
	var ecarts: Array = []
	var nb_groupes := 0
	var groupes: Dictionary = load("res://scripts/systeme/donnees.gd").table("groupes", "groupes")
	for nb in [1.0, 2.0, 4.0]:
		for id in groupes:
			var g: Dictionary = groupes[id]
			if g.get("ennemis", []).is_empty():
				continue
			nb_groupes += 1
			var prevus: Array = R.niveaux_prevus(g, nb, R.niveau_equipe())
			var vrais: Array = arene._composer_ennemis(g, nb).map(func(d): return int(d.get("niveau", 0)))
			if prevus != vrais:
				ecarts.append("%s ×%d : %s / %s" % [id, nb, str(prevus), str(vrais)])
	arene.free()
	verifier("Niveaux affichés = niveaux du combat, pour les %d compositions (groupes × 1, 2, 4 héros)" % nb_groupes,
		nb_groupes > 30 and ecarts.is_empty(), str(ecarts.slice(0, 5)))

	# 3. L'étiquette posée sur un ennemi : toujours visible, taille fixe, contour, cachée derrière un mur.
	# Une vue de jeu (1280 × 720), comme à l'écran.
	var vue := SubViewport.new()
	vue.size = Vector2i(1280, 720)
	vue.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vue)
	var zone := Node3D.new()
	vue.add_child(zone)
	var cam := Camera3D.new()
	zone.add_child(cam)
	cam.position = Vector3(0, 2.0, 8.0)
	cam.look_at(Vector3(0, 1.5, 0))
	cam.make_current()
	var id_g := ""
	for id in groupes:
		if not groupes[id].get("ennemis", []).is_empty() and not groupes[id].get("boss", false):
			id_g = str(id)
			break
	var cibles: Array = []
	for k in 4:
		var c := Node3D.new()
		c.position = Vector3(0.35 * k, 0.0, -0.4 * k)
		zone.add_child(c)
		cibles.append(c)
	var etiquettes: Array = cibles.map(func(c): return E.poser(zone, c, id_g, 1.7))
	var e: Label3D = etiquettes[0]
	verifier("Texte posé : nom du groupe · Niv", e.text.contains(str(groupes[id_g].get("nom", ""))) and e.text.contains("· Niv "), e.text)
	verifier("Toujours affichée : aucune portée (avant : 8 m pour la faune, rien pour les groupes)",
		e.visible and e.visibility_range_end == 0.0)
	verifier("Lisible à toute distance : taille fixe à l'écran, face caméra, contour sombre",
		e.fixed_size and e.billboard == BaseMaterial3D.BILLBOARD_ENABLED and e.outline_size >= 8 and e.outline_modulate.a > 0.8)
	# Changé le 03/12 (23 h 15, jonathan) : le nom d'un monstre n'est plus caché par le décor (avant : test de
	# profondeur, qui coupait aussi les noms dans le feuillage), et il reste sous les noms des habitants.
	verifier("Par-dessus le décor (le feuillage ne coupe plus le nom), sous les noms des habitants",
		e.no_depth_test and e.render_priority < 10)
	verifier("Couleur selon l'écart de niveau", e.has_meta("palier") and e.modulate == E.COULEURS[e.get_meta("palier")])

	# 4. Quatre ennemis serrés : après la mise en page, aucun nom n'en chevauche un autre.
	await process_frame
	await process_frame
	var g = E.gestionnaire(zone)
	g._t = 0.0
	g._process(0.2)
	g._mise_en_page()
	var rects: Array = etiquettes.map(func(x): return E.rect_ecran(cam, x, x.offset))
	var chevauche := 0
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if rects[i].intersects(rects[j]):
				chevauche += 1
	verifier("Quatre ennemis serrés : aucun nom ne chevauche un autre", chevauche == 0, str(rects))
	verifier("… et aucun n'est retiré (les quatre restent affichés)", etiquettes.all(func(x): return x.visible))
	var pousses: Array = etiquettes.filter(func(x): return x.offset.length() > 0.0)
	verifier("Un nom poussé loin de sa place est relié à son monstre par un trait (au-delà de %d px)" % int(E.TRAIT_PX),
		not pousses.is_empty() and pousses.all(func(x): return E.besoin_trait(cam, x) == (x.offset.length() * E.rect_ecran(cam, x, x.offset).size.y / x.font_size >= E.TRAIT_PX))
			and pousses.any(func(x): return E.besoin_trait(cam, x)) and not E.besoin_trait(cam, etiquettes.filter(func(x): return x.offset == Vector2.ZERO)[0]),
		str(etiquettes.map(func(x): return x.offset)))

	# 5. Le nom d'un habitant passe devant : un nom d'ennemi qui le couvrirait monte.
	var pnj_nom := Label3D.new()
	pnj_nom.fixed_size = true
	pnj_nom.pixel_size = 0.0011
	pnj_nom.font_size = 34
	pnj_nom.text = "Mère Hulotte"
	pnj_nom.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	pnj_nom.visibility_range_end = 12.0  # visible à cette distance (un nom d habitant caché ne gêne pas)
	pnj_nom.add_to_group("etiquettes_pnj")
	cibles[0].add_child(pnj_nom)
	pnj_nom.position.y = 2.05
	g._t = 0.0
	g._process(0.2)
	g._mise_en_page()
	var r_pnj: Rect2 = E.rect_ecran(cam, pnj_nom, Vector2.ZERO)
	verifier("Le nom d'un habitant n'est couvert par aucun nom d'ennemi", etiquettes.all(func(x): return not E.rect_ecran(cam, x, x.offset).intersects(r_pnj)),
		"habitant %s ; ennemis %s" % [str(r_pnj), str(etiquettes.map(func(x): return [E.rect_ecran(cam, x, x.offset), x.offset.y]))])

	# 6. Partout où un ennemi est posé dans le monde : groupes, faune, rondes.
	var src_ennemis := FileAccess.get_file_as_string("res://scripts/monde/zone_ennemis.gd")
	var src_vie := FileAccess.get_file_as_string("res://scripts/monde/vie.gd")
	var src_ronde := FileAccess.get_file_as_string("res://scripts/monde/ronde.gd")
	verifier("Groupes de la carte, faune et rondes posent l'étiquette commune",
		src_ennemis.contains("etiquettes_monstres.gd\").poser(self, ennemi, groupe, tete)") and src_vie.contains("etiquettes_monstres.gd\").poser(zone, b, groupe")
			and src_ronde.contains("etiquettes_monstres.gd\").poser(zone, self, groupe"))
	verifier("La faune n'a plus d'étiquette limitée à 8 m", not src_vie.contains("visibility_range_end = 8.0"))

	# 7. En combat : chaque ennemi vivant montre son nom et son niveau, en permanence.
	var src_combat := FileAccess.get_file_as_string("res://scripts/combat/arene_interface.gd").replace("\r", "")
	verifier("En combat, l'étiquette d'un ennemi vivant est toujours visible, avec « Nom · Niv N », la couleur d'écart et une taille fixe lisible (au fond de l'arène aussi)",
		src_combat.contains("\"%s · Niv %d\" % [c.nom, int(c.niveau)]") and src_combat.contains("c.etiquette.modulate = Etiq.COULEURS[palier]")
			and src_combat.contains("c.etiquette.fixed_size = true") and src_combat.contains("c.etiquette.pixel_size = Etiq.PIXEL_COMBAT") and src_combat.contains("c.etiquette.visible = c.vivant()\n"))
	verifier("En combat, le panneau de la cible montre son niveau", src_combat.contains("_cible_niv.text = \"Niv %d\" % c.niveau"))

	# 6 bis. Distance et murs : un monstre à 40 m reste étiqueté, un coffre à 40 m non ; derrière un mur, le
	# nom d'un objet se cache, celui d'un monstre reste.
	var loin_m := Node3D.new()
	loin_m.position = Vector3(0, 0, -32.0)  # 40 m de la caméra
	zone.add_child(loin_m)
	var em: Label3D = E.poser(zone, loin_m, id_g, 1.7)
	var loin_c := Node3D.new()
	loin_c.position = Vector3(1.5, 0, -32.0)
	zone.add_child(loin_c)
	var ec: Label3D = E.poser_objet(zone, loin_c, E.nom_objet("coffre"), 1.25)
	await process_frame
	g._t = 0.0
	g._process(0.2)
	g._mise_en_page()
	var d_m := cam.global_position.distance_to(em.global_position)
	verifier("Un monstre à 40 m est toujours étiqueté (distance %.0f m)" % d_m, d_m >= 39.0 and em.visible and E.objet_affiche_a(em, d_m))
	verifier("Un coffre à 40 m ne l'est pas (portée des objets : %.0f m)" % E.portee_objets(),
		not ec.visible and not E.objet_affiche_a(ec, cam.global_position.distance_to(ec.global_position)))
	loin_m.position.z = -4.0
	loin_c.position.z = -4.0
	var mur := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = Vector3(8.0, 8.0, 0.4)
	cs.shape = bx
	mur.add_child(cs)
	mur.position = Vector3(0, 2.0, 2.0)
	zone.add_child(mur)
	await physics_frame
	await physics_frame
	g._t = 0.0
	g._process(0.2)
	g._mise_en_page()
	verifier("Derrière un mur : le nom d'un objet se cache, celui d'un monstre reste", not ec.visible and em.visible)
	verifier("… plus pâle quand le monstre est caché (le nom reste affiché)", is_equal_approx(em.modulate.a, E.PALE))
	mur.queue_free()
	await physics_frame
	await physics_frame
	g._t = 0.0
	g._process(0.2)
	g._mise_en_page()
	verifier("… et le nom de l'objet revient sans le mur (à 12 m), celui du monstre redevient plein", ec.visible and em.modulate.a == 1.0)

	# 6 ter. Au bord de l'écran : le nom est ramené dedans, jamais coupé par le bord.
	var bord := Node3D.new()
	bord.position = Vector3(-10.4, 0.0, 0.0)  # au bord gauche du champ, à 8 m de profondeur
	zone.add_child(bord)
	var eb: Label3D = E.poser(zone, bord, id_g, 1.7)
	await process_frame
	g._mise_en_page()
	var r_bord: Rect2 = E.rect_ecran(cam, eb, eb.offset)
	var ecran := Rect2(Vector2.ZERO, Vector2(vue.size))
	verifier("Un nom au bord de l'écran reste entier dans l'écran", ecran.encloses(r_bord) and absf(eb.offset.x) > 0.0, "%s, décalage %s" % [str(r_bord), str(eb.offset)])
	# P-208 : le nom d'un habitant au bord gauche (« …LE, MARCHANDE ») est ramené dedans lui aussi,
	# puis reprend sa place quand il revient au milieu.
	var nb := Label3D.new()
	nb.fixed_size = true
	nb.pixel_size = 0.0011
	nb.font_size = 34
	nb.text = "Pernelle, marchande"
	nb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	nb.add_to_group("etiquettes_pnj")
	bord.add_child(nb)
	nb.position.y = 2.0
	g._garder_dans_ecran()
	var r_nb: Rect2 = E.rect_ecran(cam, nb, nb.offset)
	var coupe_avant: bool = not ecran.encloses(E.rect_ecran(cam, nb, Vector2.ZERO))
	verifier("Le nom d'un habitant au bord de l'écran reste entier dans l'écran (P-208)",
		coupe_avant and ecran.encloses(r_nb) and nb.offset.x > 0.0, "%s, décalage %s" % [str(r_nb), str(nb.offset)])
	bord.position = Vector3(0.0, 0.0, 0.0)
	g._garder_dans_ecran()
	verifier("… et reprend sa place au-dessus de la tête une fois revenu au milieu", nb.offset == Vector2.ZERO, str(nb.offset))

	vue.queue_free()
	await process_frame

	# 8. Les objets du monde : chaque objet interactif et chaque récoltable du hameau, du Bois et de l'étang a un
	# nom non vide, affiché au-dessus de lui ; un coffre vidé et un récoltable pris montrent leur état.
	verifier("Un coffre vidé : « Coffre (vide) » (mots des données)", E.texte_objet(E.nom_objet("coffre"), "vide") == "Coffre (vide)")
	for chemin in ["res://scenes/zones/souchebrune.tscn", "res://scenes/test/scene_test.tscn", "res://scenes/zones/etang.tscn"]:
		P.zone = chemin
		var z: Node3D = load(chemin).instantiate()
		root.add_child(z)
		for _k in 4:
			await process_frame
		_verifier_objets(z, str(chemin).get_file().get_basename())
		z.queue_free()
		await process_frame
	# 9. P-169 (05/12) : un tronçon retiré (le héros s'éloigne) quitte la scène avant d'être libéré ; ses noms de
	# monstres restent dans la liste des noms placés jusqu'à la mise en page suivante. Ils ne sont plus lus :
	# avant, chaque nom donnait une erreur par image (« !is_inside_tree() », avec sa pile), 75 à 83 ms d'à-coup
	# au retrait de l'étang et du Poste en marchant vers le Bois.
	var capteur := CapteurErreurs.new()
	OS.add_logger(capteur)
	var cam_r := Camera3D.new()
	root.add_child(cam_r)
	cam_r.current = true
	cam_r.global_position = Vector3(0.0, 2.0, 8.0)
	var troncon := Node3D.new()
	root.add_child(troncon)
	var nom := Label3D.new()
	nom.text = "Loup de cendre · Niv 4"
	nom.offset = Vector2(0.0, 400.0)
	troncon.add_child(nom)
	var gestion: Node = E.new()
	root.add_child(gestion)
	var toile := Control.new()
	root.add_child(toile)
	await process_frame
	E._places = [nom]
	root.remove_child(troncon)
	capteur.erreurs = 0
	gestion._garder_dans_ecran()
	E._tracer(toile)
	verifier("Tronçon retiré : ses noms de monstres ne sont plus lus (aucune erreur, pas d'à-coup)", capteur.erreurs == 0,
		"%d erreur(s)" % capteur.erreurs)
	OS.remove_logger(capteur)
	E._places = []
	troncon.free()
	for x in [gestion, toile, cam_r]:
		x.queue_free()
	await process_frame
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	for x in echecs:
		print("  ÉCHEC : ", x)
	quit(1 if echecs.size() > 0 else 0)


## Chaque objet interactif (lieu sans corps de personnage) et chaque récoltable a un nom non vide affiché :
## le sien (NomObjet), ou, pour un lieu sans nom au-dessus (hauteur 0), un nom posé tout près (coffre,
## récoltable, titre d'une scène, habitant au même endroit).
func _verifier_objets(z: Node3D, lieu: String) -> void:
	var noms: Array = []
	for n in z.find_children("*", "Label3D", true, false):
		var l := n as Label3D
		if l.text.strip_edges() != "" and (str(l.name) in ["NomObjet", "TitreScene"] or l.is_in_group("etiquettes_pnj")):
			noms.append(l)
	var sans: Array = []
	var nb := 0
	for o in get_nodes_in_group("interactif"):
		if not z.is_ancestor_of(o) or o.get("se_tourne") != false:
			continue
		nb += 1
		var nom := str(o.get("nom")).strip_edges()
		var o3 := o as Node3D
		var montre := noms.any(func(l): return Vector2(l.global_position.x - o3.global_position.x, l.global_position.z - o3.global_position.z).length() < 2.5)
		if nom == "" or not montre:
			sans.append("%s (%s)" % [nom, "pas de nom affiché" if nom != "" else "nom vide"])
	var coffres := 0
	var recoltables := 0
	for c in z.find_children("*", "Node3D", true, false):
		if c.has_meta("coffre") or c.has_meta("recoltable"):
			var l := c.get_node_or_null("NomObjet") as Label3D
			if c.has_meta("coffre"):
				coffres += 1
			else:
				recoltables += 1
			if l == null or l.text.strip_edges() == "":
				sans.append("%s (sans nom)" % c.name)
	verifier("%s : %d objets interactifs, %d coffre(s), %d récoltable(s), chacun avec un nom non vide affiché" % [lieu, nb, coffres, recoltables],
		nb > 0 and sans.is_empty(), str(sans))


## Compte les erreurs du moteur (P-169).
class CapteurErreurs extends Logger:
	var erreurs := 0

	func _log_error(_fonction: String, _fichier: String, _ligne: int, _code: String, _raison: String, _editeur: bool, _type: int, _piles: Array[ScriptBacktrace]) -> void:
		erreurs += 1

	func _log_message(_message: String, _erreur: bool) -> void:
		pass
