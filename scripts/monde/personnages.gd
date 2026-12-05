extends RefCounted
## Fabrique le visuel 3D d'un personnage humain d'après donnees/apparences.json :
## le modèle VRoid (.vrm), les animations humanoïdes communes (Quaternius, CC0)
## et les accessoires accrochés aux os (bouclier, arme, casque…).
## Sert à l'exploration (héros, ennemis sur la carte) et à l'arène.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const Cape := preload("res://scripts/monde/cape.gd")
const Meshy := preload("res://scripts/monde/meshy.gd")

## Animations humanoïdes (Quaternius, CC0), déjà converties au squelette standard de Godot.
const ANIMATIONS := "res://assets/animations/UAL1_Standard.glb"
const ANIMS_UTILES := ["Idle", "Walk", "Jog_Fwd", "Sprint"]

## Chemin de remplacement d'un modèle (tests sans importeur VRM) : modèle -> autre fichier.
static var substitutions := {}


## Fichiers déjà chargés, gardés en mémoire : un .vrm coûte plusieurs secondes à charger,
## il ne doit l'être qu'une fois (et pas à l'arrivée dans une zone, sinon tout se fige).
static var _cache := {}
static var _en_attente := {}


## Lance en arrière-plan le chargement de tous les modèles de personnages, des animations
## et des accessoires : quand une zone en a besoin, ils sont déjà prêts.
static func prechauffer() -> void:
	# Sans affichage (--headless), pas de préchargement : le rendu factice ne supporte pas les maillages créés sur
	# un autre fil (P-221, voir Modeles.prechauffer).
	if DisplayServer.get_name() == "headless":
		return
	var chemins: Array = [ANIMATIONS]
	for id in Donnees.table("apparences", "apparences"):
		var a := apparence(str(id))
		var m := str(a.get("modele", ""))
		chemins.append(str(substitutions.get(m, m)))
		chemins.append(str(Meshy.entree("apparences", str(id)).get("fichier", "")))
		for acc in a.get("accessoires", []):
			if acc is Dictionary and str(acc.get("objet", "")) != "":
				chemins.append(str(Meshy.accessoire(acc).objet))
	for chemin in chemins:
		if chemin == "" or _cache.has(chemin) or _en_attente.has(chemin) or not ResourceLoader.exists(chemin):
			continue
		if ResourceLoader.load_threaded_request(chemin, "PackedScene", true) == OK:
			_en_attente[chemin] = true


## Attend la fin des chargements lancés par prechauffer() (au début d'un étage, sous le
## fondu d'entrée) : plus rien ne se charge ensuite en pleine marche.
static func terminer() -> void:
	for chemin in _en_attente.keys():
		_en_attente.erase(chemin)
		var scene := ResourceLoader.load_threaded_get(chemin) as PackedScene
		if scene:
			_cache[chemin] = scene


static func _charger(chemin: String) -> PackedScene:
	if _cache.has(chemin):
		return _cache[chemin]
	var scene: PackedScene = null
	if _en_attente.has(chemin):
		_en_attente.erase(chemin)
		scene = ResourceLoader.load_threaded_get(chemin) as PackedScene
	if scene == null:
		scene = load(chemin) as PackedScene
	if scene:
		_cache[chemin] = scene
	return scene


static func apparence(id: String) -> Dictionary:
	return Donnees.entree("apparences", "apparences", id)


## Apparence d'un combattant (champ « apparence » de combattants.json, sinon son identifiant).
static func apparence_combattant(id_combattant: String) -> String:
	# P-154 (lot 3) : un modèle Meshy propre à ce combattant (soldats) passe avant son apparence commune.
	if not Meshy.entree("apparences", id_combattant).is_empty():
		return id_combattant
	var d := Donnees.entree("combattants", "combattants", id_combattant)
	return str(d.get("apparence", id_combattant if not apparence(id_combattant).is_empty() else ""))


## Le modèle d'une apparence, avec animations et accessoires, ou null s'il n'y a pas de fichier
## (l'appelant garde alors sa capsule). « animations » reçoit l'AnimationPlayer s'il y en a un.
## au_repos : hors combat, les armes qui ont une position « repos » sont rangées (dos, ceinture).
static func creer(id_apparence: String, au_repos := false, id_heros := "") -> Node3D:
	var a := apparence(id_apparence)
	# Une apparence peut n'exister que dans donnees/meshy.json (un soldat, P-154 lot 3).
	if a.is_empty() and Meshy.entree("apparences", id_apparence).is_empty():
		return null
	var chemin: String = str(a.get("modele", ""))
	chemin = str(substitutions.get(chemin, chemin))
	# Modèle Meshy présent sur la machine (donnees/meshy.json) : il remplace le VRM.
	var meshy := Meshy.entree("apparences", id_apparence)
	if not meshy.is_empty():
		chemin = str(meshy.fichier)
	if chemin == "" or not ResourceLoader.exists(chemin):
		return null
	var t0 := Time.get_ticks_usec()
	var scene := _charger(chemin)
	if scene == null:
		return null
	var t1 := Time.get_ticks_usec()
	var racine := scene.instantiate() as Node3D
	if racine == null:
		return null
	racine.name = "Personnage"
	var defaut_squelette := defaut_squelette(racine, str(meshy.roles.get("Idle", ""))) if not meshy.is_empty() and meshy.has("roles") else ""
	if defaut_squelette != "":
		# Squelettes 1 (03/12) : squelette à clips propres, mais faux pour les gestes communs (combat, métier) :
		# on garde le modèle d'avant (ligne « repli »), comme aujourd'hui.
		if not _signales.has(chemin):
			_signales[chemin] = true
			push_warning("Squelette Meshy « %s » : %s ; modèle d'avant gardé." % [chemin, defaut_squelette])
		var repli_s = meshy.get("repli", {})
		racine.free()
		racine = null
		if repli_s is Dictionary and ResourceLoader.exists(str(repli_s.get("fichier", ""))):
			var sc_r := _charger(str(repli_s.fichier))
			racine = sc_r.instantiate() as Node3D if sc_r else null
		if racine == null:
			return null
		racine.name = "Personnage"
		meshy = repli_s
		chemin = str(repli_s.fichier)
	if not meshy.is_empty() and not meshy_importe(racine):
		# Correction 03/12 : un héros Meshy à squelette importé sans sa table d'os (réglages du .glb.import
		# perdus, cas de l'export du lot 3) garde son armature à l'échelle 0,01 : mis à la hauteur, il devenait
		# géant. L'ancien modèle revient, avec un avertissement dans le journal.
		push_warning("Modèle Meshy « %s » importé sans sa table d'os (squelette non renommé) : ancien modèle gardé." % chemin)
		racine.free()
		racine = null
		# Squelettes (lot « squelettes 1 ») : d'abord la ligne « repli » de meshy.json (le modèle Meshy d'avant).
		var repli = meshy.get("repli", {})
		if repli is Dictionary and ResourceLoader.exists(str(repli.get("fichier", ""))):
			var scene_repli := _charger(str(repli.fichier))
			racine = scene_repli.instantiate() as Node3D if scene_repli else null
			if racine != null and not meshy_importe(racine):
				racine.free()
				racine = null
			meshy = repli if racine != null else {}
		if racine == null:
			var ancien := str(a.get("modele", ""))
			if ancien == "" or not ResourceLoader.exists(ancien):
				return null
			meshy = {}
			scene = _charger(ancien)
			racine = scene.instantiate() as Node3D if scene else null
			if racine == null:
				return null
		racine.name = "Personnage"
	# Squelettes (lot « squelettes 1 ») : les clips propres du fichier, pris avant que le nettoyage retire son lecteur.
	var propres := clips_propres(racine, meshy.get("roles", {}), meshy.get("en_place", [])) if not meshy.is_empty() else {}
	if not meshy.is_empty():
		_preparer_meshy(racine, meshy)
	var t2 := Time.get_ticks_usec()
	var lecteur := brancher_animations(racine)
	if lecteur:
		remplacer_par_propres(racine, lecteur, propres)
		racine.set_meta("animations", lecteur)
	var t3 := Time.get_ticks_usec()
	var accessoires := accessoires_personnalises(accessoires_equipes(a.get("accessoires", []), id_heros), id_heros)
	if not meshy.is_empty():
		accessoires = accessoires_meshy(accessoires)
	ajouter_accessoires(racine, accessoires, au_repos, not meshy.is_empty())
	# La teinture de l'onglet Apparence ne vaut que pour les matériaux des VRM : un modèle Meshy
	# garde ses couleurs (le choix reste enregistré et reviendra avec le VRM).
	if id_heros != "" and meshy.is_empty():
		teindre(racine, id_heros)
	var t4 := Time.get_ticks_usec()
	if t4 - t0 > 15000:
		Journal.info("Mesure personnage %s : fichier %.0f ms, instance %.0f ms, animations %.0f ms, accessoires %.0f ms." % [id_apparence, (t1 - t0) / 1000.0, (t2 - t1) / 1000.0, (t3 - t2) / 1000.0, (t4 - t3) / 1000.0])
	return racine


## Modèle Meshy : sans la sphère d'aide, au style du jeu (shader toon, mat : la brillance du fichier
## disparaît), et à la hauteur voulue (« hauteur » en mètres, sinon la taille du fichier).
## Un modèle Meshy est-il bien importé ? Sans squelette (modèle fixe) : oui. Avec squelette : il doit avoir
## été renommé « GeneralSkeleton » avec ses os humanoïdes (table d'os de son .glb.import), sinon les
## animations ne le tiennent pas et son armature reste à l'échelle du fichier (0,01 : héros géant).
static func meshy_importe(racine: Node) -> bool:
	var squelettes := racine.find_children("*", "Skeleton3D", true, false)
	if squelettes.is_empty():
		return true
	for s in squelettes:
		if s.name == "GeneralSkeleton" and (s as Skeleton3D).find_bone("Hips") >= 0:
			return true
	return false


static func _preparer_meshy(racine: Node3D, e: Dictionary) -> void:
	Meshy.nettoyer(racine)
	Meshy.retirer_socle(racine)
	var Modeles = load("res://scripts/monde/modeles.gd")
	# Sans contour (il passait devant les yeux et le nez) et un peu moins clair : voir Meshy.CONTOUR et LUMIERE.
	var k := float(e.get("lumiere", Meshy.LUMIERE))
	Modeles.styliser(racine, false, bool(e.get("contour", Meshy.CONTOUR)), 0.0, Color(k, k, k))
	var boite: AABB = Modeles.englobant(racine)
	if e.has("hauteur") and boite.size.y > 0.01:
		racine.scale = Vector3.ONE * float(e.hauteur) / boite.size.y
	# P-154, lot 3 : un modèle fixe (sans squelette) a souvent son origine au milieu du corps : on le pose sur
	# ses pieds (les modèles à squelette ont déjà les pieds à 0 et ne bougent pas).
	if boite.size.y > 0.01 and absf(boite.position.y) > 0.02 * boite.size.y:
		for enfant in racine.get_children():
			if enfant is Node3D:
				(enfant as Node3D).position.y -= boite.position.y


## Sur un modèle Meshy, la tenue est déjà dans le modèle : on ne garde que les vrais objets (arme, bouclier,
## accessoires tirés d'un fichier). Les formes simples dessinées pour les VRM (écharpe, épaulettes, casque
## en boîtes et sphères, capeline) traverseraient la tenue Meshy.
static func accessoires_meshy(liste: Array) -> Array:
	return liste.filter(func(x): return x is Dictionary and (str(x.get("objet", "")) != "" \
		or str(x.get("role", "")) in ["arme", "main_gauche"]))


## Équipement visible (apparences.json › equipement_visible) : l'arme, la main gauche et le casque
## portés par l'Appelé remplacent les accessoires « role » de son apparence. Sans id, rien ne change.
static func accessoires_equipes(liste: Array, id_heros: String) -> Array:
	if id_heros == "":
		return liste
	var Voies = load("res://scripts/systeme/voies.gd")
	var eq: Dictionary = Voies.etat(id_heros).get("equipement", {})
	if eq.is_empty():
		return liste
	var gabarits: Dictionary = Donnees.valeur("apparences", "equipement_visible", {})
	var r: Array = liste.filter(func(x): return not str(x.get("role", "")) in ["arme", "main_gauche"])
	var arme := str(eq.get("arme", ""))
	if arme != "":
		var fam := str(Voies.objet(arme).get("equipement", {}).get("famille", ""))
		r.append_array(gabarits.get("arme_" + fam, liste.filter(func(x): return str(x.get("role", "")) == "arme")))
	var gauche := str(eq.get("main_gauche", ""))
	if gauche != "":
		var fam_g := str(Voies.objet(gauche).get("equipement", {}).get("famille", ""))
		r.append_array(gabarits.get("main_gauche_" + fam_g, []))
	var tete := str(eq.get("tete", ""))
	if tete != "":
		r.append_array(gabarits.get("tete_" + str(Voies.objet(tete).get("equipement", {}).get("poids", "")), []))
	return r


# --- Apparence choisie par le joueur (apparences.json › personnalisation, menu Équipe › Apparence) ---

static func regles_personnalisation() -> Dictionary:
	return Donnees.valeur("apparences", "personnalisation", {})


## Parties qu'on peut changer sur cette apparence (champ « personnalisable », sinon toutes).
static func parties_personnalisables(id_apparence: String) -> Array:
	var toutes: Dictionary = regles_personnalisation().get("parties", {})
	var liste: Array = apparence(id_apparence).get("personnalisable", toutes.keys())
	return liste.filter(func(p): return toutes.has(str(p)))


## Couleur choisie pour une partie (« » = d'origine), d'après la palette de la partie.
static func couleur_choisie(id_heros: String, partie: String) -> String:
	var Partie = load("res://scripts/systeme/partie.gd")
	var choix: Dictionary = Partie.apparence_heros(id_heros)
	var id_couleur := str(choix.get(partie, ""))
	if id_couleur == "":
		return ""
	var r := regles_personnalisation()
	var nom_palette := str(r.get("parties", {}).get(partie, {}).get("palette", ""))
	for c in r.get("palettes", {}).get(nom_palette, []):
		if str(c.get("id", "")) == id_couleur:
			return str(c.get("couleur", ""))
	return ""


## Casque caché et couleurs des accessoires teints (« teinte » : nom de la partie).
static func accessoires_personnalises(liste: Array, id_heros: String) -> Array:
	if id_heros == "":
		return liste
	var Partie = load("res://scripts/systeme/partie.gd")
	var choix: Dictionary = Partie.apparence_heros(id_heros)
	if choix.is_empty():
		return liste
	var casques: Array = []
	if choix.get("casque", true) == false:
		for k in ["tete_lourde", "tete_moyenne"]:
			for x in Donnees.valeur("apparences", "equipement_visible", {}).get(k, []):
				casques.append(str(x.get("nom", "")))
	var r: Array = []
	for acc in liste:
		if acc is Dictionary and str(acc.get("nom", "")) in casques:
			continue
		var teinte := str(acc.get("teinte", "")) if acc is Dictionary else ""
		if teinte != "":
			var coul := couleur_choisie(id_heros, teinte)
			if coul != "":
				acc = acc.duplicate(true)
				acc.couleur = coul
		r.append(acc)
	return r


## Textures en niveaux de gris déjà calculées : id de la texture -> ImageTexture.
static var _gris := {}


## Teint les matériaux du modèle selon les couleurs choisies (cheveux, yeux, tenue…). La texture passe
## en niveaux de gris éclaircis : ses détails (mèches, coutures, ombres) restent, la couleur change.
static func teindre(racine: Node, id_heros: String) -> void:
	var parties: Dictionary = regles_personnalisation().get("parties", {})
	var couleurs := {}  # motif de matériau -> Color
	for p in parties:
		var coul := couleur_choisie(id_heros, str(p))
		if coul == "":
			continue
		for motif in parties[p].get("materiaux", []):
			couleurs[str(motif)] = Color(coul)
	if couleurs.is_empty():
		return
	for mi in racine.find_children("*", "MeshInstance3D", true, false):
		var mesh: Mesh = mi.mesh
		if mesh == null:
			continue
		for i in mesh.get_surface_count():
			var mat := mi.get_active_material(i) as ShaderMaterial
			if mat == null:
				continue
			for motif in couleurs:
				if motif in str(mat.resource_name):
					mi.set_surface_override_material(i, _materiau_teint(mat, couleurs[motif]))
					break


static func _materiau_teint(mat: ShaderMaterial, couleur: Color) -> ShaderMaterial:
	var m := mat.duplicate() as ShaderMaterial
	var tex = mat.get_shader_parameter("_MainTex")
	if tex is Texture2D:
		var gris := texture_grise(tex)
		if gris:
			m.set_shader_parameter("_MainTex", gris)
			if mat.get_shader_parameter("_ShadeTexture") == tex:
				m.set_shader_parameter("_ShadeTexture", gris)
	var c := couleur
	c.a = (mat.get_shader_parameter("_Color") as Color).a if mat.get_shader_parameter("_Color") is Color else 1.0
	m.set_shader_parameter("_Color", c)
	# L'ombre garde le ton du modèle d'origine (un peu plus froide), sur la nouvelle couleur.
	var ombre: Color = mat.get_shader_parameter("_ShadeColor") if mat.get_shader_parameter("_ShadeColor") is Color else Color(0.85, 0.82, 0.9)
	m.set_shader_parameter("_ShadeColor", Color(c.r * ombre.r, c.g * ombre.g, c.b * ombre.b, 1.0).darkened(0.18))
	return m


## Version en niveaux de gris d'une texture, éclaircie pour que ses parties claires soient presque
## blanches (la couleur choisie s'y voit telle quelle), gardée en mémoire.
static func texture_grise(tex: Texture2D) -> Texture2D:
	var cle := tex.get_rid().get_id()
	if _gris.has(cle):
		return _gris[cle]
	var img := tex.get_image()
	if img == null:
		return null
	img = img.duplicate()
	if img.is_compressed():
		img.decompress()
	img.convert(Image.FORMAT_RGBA8)
	img.adjust_bcs(1.0, 1.0, 0.0)
	# Clarté des parties claires (9 sur 10 pixels visibles sont plus sombres), mesurée sur une miniature.
	var petite := img.duplicate()
	petite.resize(48, 48, Image.INTERPOLATE_BILINEAR)
	var clartes: Array = []
	for y in 48:
		for x in 48:
			var p: Color = petite.get_pixel(x, y)
			if p.a > 0.5:
				clartes.append(p.r)
	clartes.sort()
	var haut := 1.0 if clartes.is_empty() else float(clartes[int(clartes.size() * 0.9)])
	if haut > 0.02 and haut < 0.92:
		img.adjust_bcs(minf(0.95 / haut, 4.0), 1.0, 1.0)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_gris[cle] = t
	return t


## Les animations des gestes de combat (donnees/animations_combat.json, SUIVI P-48), sans doublon.
static func anims_combat() -> Array:
	var r: Array = []
	var t = Donnees.table("animations_combat", "attaque")
	var valeurs: Array = t.values() if t is Dictionary else []
	for cle in ["sort", "coup_recu", "esquive", "ko", "victoire"]:
		valeurs.append(Donnees.valeur("animations_combat", cle, ""))
	for v in valeurs:
		for nom in (v if v is Array else [v]):
			if str(nom) != "" and not str(nom) in r:
				r.append(str(nom))
	return r


static func animations_de(modele: Node) -> AnimationPlayer:
	return modele.get_meta("animations") if modele and modele.has_meta("animations") else null


static func _squelette(racine: Node) -> Skeleton3D:
	var squelettes := racine.find_children("*", "Skeleton3D", true, false)
	return squelettes[0] if not squelettes.is_empty() else null


## AU-13 (P-147) : la colonne et le cou d'UAL1 sont courbés (cou et tête en arrière au repos) ; ceux des héros
## sont presque droits. Les mêmes rotations (les repos sont tous deux à l'identité) penchaient donc les héros en
## avant, tête très basse (tête à 29° de la verticale contre 15° sur le mannequin). Pour chaque os de la colonne,
## une correction fixe C fait pointer son os enfant dans la même direction que sur le mannequin :
## rotation jouée = C(parent)⁻¹ × rotation d'UAL1 × C(os). Rend {os: C} (vide si les repos ne sont pas à l'identité).
const COLONNE := {"Spine": "Chest", "Chest": "UpperChest", "UpperChest": "Neck", "Neck": "Head"}


static func _corrections_colonne(src: Skeleton3D, dst: Skeleton3D) -> Dictionary:
	var c := {}
	if src == null or dst == null:
		return c
	for os in COLONNE:
		var enfant: String = COLONNE[os]
		var a := src.find_bone(os)
		var b := dst.find_bone(os)
		var ea := src.find_bone(enfant)
		var eb := dst.find_bone(enfant)
		if a == -1 or b == -1 or ea == -1 or eb == -1:
			continue
		if not src.get_bone_rest(a).basis.get_rotation_quaternion().is_equal_approx(Quaternion.IDENTITY) 				or not dst.get_bone_rest(b).basis.get_rotation_quaternion().is_equal_approx(Quaternion.IDENTITY):
			return {}
		var vers_src := src.get_bone_rest(ea).origin.normalized()
		var vers_dst := dst.get_bone_rest(eb).origin.normalized()
		if vers_src.length() < 0.5 or vers_dst.length() < 0.5:
			continue
		c[os] = Quaternion(vers_dst, vers_src)
	return c


static func _corriger_colonne(anim: Animation, piste: int, corrections: Dictionary, os: String) -> void:
	var parent := ""
	for p in COLONNE:
		if COLONNE[p] == os:
			parent = p
	var c_os: Quaternion = corrections.get(os, Quaternion.IDENTITY)
	var c_parent: Quaternion = corrections.get(parent, Quaternion.IDENTITY)
	for k in anim.track_get_key_count(piste):
		var q: Quaternion = anim.track_get_key_value(piste, k)
		anim.track_set_key_value(piste, k, (c_parent.inverse() * q * c_os).normalized())


## Squelettes 1 (03/12) : ce qui empêche un squelette à clips propres de jouer aussi les gestes communs (UAL1),
## ou "" s'il n'y a rien. Mesuré au repos, en part de la hauteur du maillage :
## - les hanches doivent être entre 30 % et 85 % de la hauteur (squelette de Lys : 16 %, os tassés en bas) ;
## - le cou et la tête doivent monter : un os à plus de 60° de la verticale (cou sous le haut du buste, tête
##   sous le cou) retourne le buste dans les gestes communs, les bras partent au-dessus de la tête.
const COLONNE_MONTE_MAX := 60.0
const BUSTE_REPOS_MAX := 15.0
static var _signales := {}


static func defaut_squelette(racine: Node, clip_repos := "") -> String:
	var sq := _squelette(racine)
	if sq == null or sq.find_bone("Hips") == -1:
		return "squelette non humanoïde"
	var boite: AABB = load("res://scripts/monde/modeles.gd").englobant(racine)
	if boite.size.y < 0.01:
		return "maillage vide"
	var hanches := (sq.get_bone_global_rest(sq.find_bone("Hips")).origin.y - boite.position.y) / boite.size.y
	if hanches < 0.3 or hanches > 0.85:
		return "hanches à %d %% de la hauteur" % roundi(hanches * 100.0)
	for paire in [["UpperChest", "Neck"], ["Neck", "Head"]]:
		var a := sq.find_bone(paire[0])
		var b := sq.find_bone(paire[1])
		if a == -1 or b == -1:
			continue
		var v := sq.get_bone_global_rest(b).origin - sq.get_bone_global_rest(a).origin
		if v.length() > 0.001 and rad_to_deg(v.angle_to(Vector3.UP)) > COLONNE_MONTE_MAX:
			return "%s → %s à %d° de la verticale" % [paire[0], paire[1], roundi(rad_to_deg(v.angle_to(Vector3.UP)))]
	# Squelettes 2 (03/12) : un squelette juste au repos peut recevoir des clips qui lui plient la tête
	# (kael_v2 : tête à 99° de la verticale dans son « Idle », 70 à 107° dans les autres). On juge le clip de repos.
	var lecteurs := racine.find_children("*", "AnimationPlayer", true, false)
	var anim: Animation = null
	if clip_repos.contains("::"):
		anim = clip_emprunte(clip_repos, sq)
	elif clip_repos != "" and not lecteurs.is_empty() and (lecteurs[0] as AnimationPlayer).has_animation(clip_repos):
		anim = (lecteurs[0] as AnimationPlayer).get_animation(clip_repos)
	if anim != null:
		var t := minf(0.5, anim.length / 2.0)
		var cou := _os_anime(sq, anim, t, sq.find_bone("Neck"))
		var tete := _os_anime(sq, anim, t, sq.find_bone("Head"))
		if sq.find_bone("Neck") != -1 and sq.find_bone("Head") != -1:
			var v := tete.origin - cou.origin
			if v.length() > 0.001 and rad_to_deg(v.angle_to(Vector3.UP)) > COLONNE_MONTE_MAX:
				return "Neck → Head à %d° de la verticale dans le clip « %s »" % [roundi(rad_to_deg(v.angle_to(Vector3.UP))), clip_repos]
			# Correction P-161 (03/12) : au repos, le buste (hanches → cou) reste droit. kael_v3 se tenait courbé
			# à 24° dans son « Idle » (les autres : 5 à 8°) ; test_animations_combat demande moins de 8° pour Kael.
			var buste := cou.origin - _os_anime(sq, anim, t, sq.find_bone("Hips")).origin
			if buste.length() > 0.001 and rad_to_deg(buste.angle_to(Vector3.UP)) > BUSTE_REPOS_MAX:
				return "Hips → Neck à %d° de la verticale dans le clip « %s »" % [roundi(rad_to_deg(buste.angle_to(Vector3.UP))), clip_repos]
	return ""


## Pose globale (repère du squelette) d'un os à l'instant t d'un clip, sans le jouer : ses pistes de rotation et
## de position, sinon son repos, composées le long de ses parents.
static func _os_anime(sq: Skeleton3D, anim: Animation, t: float, os: int) -> Transform3D:
	if os == -1:
		return Transform3D.IDENTITY
	var nom := sq.get_bone_name(os)
	var repos := sq.get_bone_rest(os)
	var rot := repos.basis.get_rotation_quaternion()
	var pos := repos.origin
	var echelle := repos.basis.get_scale()
	for i in anim.get_track_count():
		if anim.track_get_path(i).get_concatenated_subnames() != nom:
			continue
		match anim.track_get_type(i):
			Animation.TYPE_ROTATION_3D:
				rot = anim.rotation_track_interpolate(i, t)
			Animation.TYPE_POSITION_3D:
				pos = anim.position_track_interpolate(i, t)
			Animation.TYPE_SCALE_3D:
				echelle = anim.scale_track_interpolate(i, t)
	var local := Transform3D(Basis(rot) * Basis.from_scale(echelle), pos)
	var parent := sq.get_bone_parent(os)
	return local if parent == -1 else _os_anime(sq, anim, t, parent) * local


## Squelettes (lot « squelettes 1 ») : les clips du fichier Meshy qui jouent un rôle (donnees/meshy.json › apparences
## › « roles » : {rôle: clip}), copiés avant le nettoyage. Un clip absent ou qui dérive (Meshy.clip_valide) est
## écarté : le rôle garde l'animation commune d'aujourd'hui. Rend {rôle: Animation}.
static func clips_propres(racine: Node, roles: Dictionary, en_place: Array = []) -> Dictionary:
	var r := {}
	if roles.is_empty():
		return r
	var lecteurs := racine.find_children("*", "AnimationPlayer", true, false)
	var squelette := _squelette(racine)
	if lecteurs.is_empty() or squelette == null:
		return r
	var lecteur := lecteurs[0] as AnimationPlayer
	var ecartes: Array = []
	for role in roles:
		var nom := str(roles[role])
		if nom.contains("::"):
			# P-248 : clip emprunté à un autre fichier (« <fichier>::<clip> »), jugé comme un clip propre.
			var e := clip_emprunte(nom, squelette)
			if e != null and role in en_place:
				Meshy.en_place(e, squelette)
			if e != null and Meshy.clip_valide_anim(e, str(role), squelette):
				r[role] = e
			else:
				ecartes.append(role)
			continue
		if role in en_place and lecteur.has_animation(nom):
			var a := lecteur.get_animation(nom).duplicate(true)
			Meshy.en_place(a, squelette)
			if Meshy.clip_valide_anim(a, str(role), squelette):
				r[role] = a
				continue
		if Meshy.clip_valide(lecteur, nom, str(role), squelette):
			r[role] = lecteur.get_animation(nom).duplicate(true)
		else:
			ecartes.append(role)
	racine.set_meta("clips_ecartes", ecartes)
	return r


## P-248 : un rôle peut prendre le clip d'un autre fichier Meshy au même squelette (meshy.json › apparences › roles :
## « <fichier>::<clip> » ; ex. le repos de Sena pour Lys, choix de jonathan du 05/12). Les pistes de position (hanches)
## sont recalées sur le repos de ce squelette-ci : le corps garde sa place et sa hauteur. Rend une copie, ou null si le
## fichier, son squelette ou le clip manque. Le clip est lu une fois par fichier et par squelette.
static var _empruntes := {}

static func clip_emprunte(nom: String, squelette: Skeleton3D) -> Animation:
	var morceaux := nom.split("::")
	if morceaux.size() != 2 or squelette == null or not ResourceLoader.exists(morceaux[0]):
		return null
	var cle := "%s|%d|%s" % [nom, squelette.get_bone_count(), str(squelette.get_bone_rest(0).origin)]
	if not _empruntes.has(cle):
		var sc := _charger(morceaux[0])
		var autre: Node = sc.instantiate() if sc else null
		if autre == null:
			return null
		var lecteurs := autre.find_children("*", "AnimationPlayer", true, false)
		var sq_autre := _squelette(autre)
		var anim: Animation = null
		if not lecteurs.is_empty() and sq_autre != null and (lecteurs[0] as AnimationPlayer).has_animation(morceaux[1]):
			anim = (lecteurs[0] as AnimationPlayer).get_animation(morceaux[1]).duplicate(true)
			for i in anim.get_track_count():
				if anim.track_get_type(i) != Animation.TYPE_POSITION_3D:
					continue
				var os_nom := anim.track_get_path(i).get_concatenated_subnames()
				var a := sq_autre.find_bone(os_nom)
				var b := squelette.find_bone(os_nom)
				if a == -1 or b == -1:
					continue
				var ecart: Vector3 = squelette.get_bone_rest(b).origin - sq_autre.get_bone_rest(a).origin
				for k in anim.track_get_key_count(i):
					anim.track_set_key_value(i, k, (anim.track_get_key_value(i, k) as Vector3) + ecart)
		autre.free()
		_empruntes[cle] = anim
	var r = _empruntes[cle]
	return (r as Animation).duplicate(true) if r != null else null


## Remplace dans la bibliothèque du lecteur les animations communes de chaque rôle (Meshy.ROLES_COMMUNS) par le
## clip propre du modèle. Un rôle hors de cette table (ex. « Archery_Shot ») est ajouté sous son propre nom.
static func remplacer_par_propres(racine: Node, lecteur: AnimationPlayer, propres: Dictionary) -> void:
	if propres.is_empty():
		return
	var squelette := _squelette(racine)
	var chemin := str(racine.get_path_to(squelette))
	var bibliotheque := lecteur.get_animation_library("")
	var joues: Dictionary = {}
	for role in propres:
		var anim: Animation = propres[role]
		for i in range(anim.get_track_count() - 1, -1, -1):
			var os := anim.track_get_path(i).get_concatenated_subnames()
			if os == "" or squelette.find_bone(os) == -1:
				anim.remove_track(i)
			else:
				anim.track_set_path(i, NodePath(chemin + ":" + os))
		anim.loop_mode = Animation.LOOP_LINEAR if role in Meshy.ROLES_BOUCLE else Animation.LOOP_NONE
		for nom in Meshy.ROLES_COMMUNS.get(role, [role]):
			if bibliotheque.has_animation(nom):
				bibliotheque.remove_animation(nom)
			bibliotheque.add_animation(nom, anim)
			joues[nom] = role
	racine.set_meta("clips_propres", joues)
	if lecteur.has_animation("Idle"):
		lecteur.play("Idle")


## Copie les animations communes sur le squelette du modèle, en recalant les chemins des pistes.
static func brancher_animations(racine: Node) -> AnimationPlayer:
	var squelette := _squelette(racine)
	if squelette == null or squelette.find_bone("Hips") == -1:
		push_warning("Squelette non humanoïde, animations désactivées.")
		return null
	var source := _charger(ANIMATIONS)
	if source == null:
		push_warning("Animations introuvables : " + ANIMATIONS)
		return null
	var instance := source.instantiate()
	var lecteur_source := instance.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var corrections := _corrections_colonne(_squelette(instance), squelette)
	var lecteur := AnimationPlayer.new()
	lecteur.name = "Animations"
	racine.add_child(lecteur)
	var chemin := str(racine.get_path_to(squelette))
	var bibliotheque := AnimationLibrary.new()
	for nom in ANIMS_UTILES + anims_combat():
		if lecteur_source == null or not lecteur_source.has_animation(nom):
			continue
		var anim: Animation = lecteur_source.get_animation(nom).duplicate(true)
		for i in range(anim.get_track_count() - 1, -1, -1):
			var os := anim.track_get_path(i).get_concatenated_subnames()
			if os == "" or squelette.find_bone(os) == -1:
				anim.remove_track(i)
			else:
				anim.track_set_path(i, NodePath(chemin + ":" + os))
				if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D and corrections.has(os):
					_corriger_colonne(anim, i, corrections, os)
		# Repos et déplacements en boucle ; les gestes de combat (P-48) une seule fois.
		anim.loop_mode = Animation.LOOP_LINEAR if nom in ANIMS_UTILES else Animation.LOOP_NONE
		if not bibliotheque.has_animation(nom):
			bibliotheque.add_animation(nom, anim)
	lecteur.add_animation_library("", bibliotheque)
	instance.free()
	if lecteur.has_animation("Idle"):
		lecteur.play("Idle")
	return lecteur


## Accroche chaque accessoire à son os. Sa place est donnée dans l'espace du personnage
## au repos ; on la convertit dans l'espace de l'os pour qu'il suive ensuite l'animation.
## dos_mesure (corps Meshy, dont la carrure change d'un modèle à l'autre) : un objet rangé dans le dos
## (os du buste, position vers l'arrière) est posé contre le dos mesuré sur le maillage, à « marge_dos »
## mètres de la surface, au lieu de la profondeur réglée pour les VRM.
static func ajouter_accessoires(racine: Node3D, liste: Array, au_repos := false, dos_mesure := false) -> void:
	var squelette := _squelette(racine)
	if squelette == null:
		return
	# Passage du squelette à la racine du modèle (le modèle VRM peut être tourné ou mis à l'échelle).
	var vers_racine := Transform3D()
	var n: Node = squelette
	while n != null and n != racine:
		if n is Node3D:
			vers_racine = (n as Node3D).transform * vers_racine
		n = n.get_parent()
	var attaches := {}
	var objets_charges: Array[String] = []
	var points_corps = null
	for acc in liste:
		# « repos_meshy » : place de rangement propre aux corps Meshy (en A, sans réglage à la main), prioritaire.
		var cle_repos := "repos_meshy" if dos_mesure and acc.get("repos_meshy") is Dictionary else "repos"
		if au_repos and acc.get(cle_repos) is Dictionary:
			acc = acc.duplicate()
			acc.merge(acc[cle_repos], true)
		var os: String = str(acc.get("os", "Hips"))
		var idx := squelette.find_bone(os)
		if idx == -1:
			push_warning("Os introuvable pour l'accessoire %s : %s" % [acc.get("nom", "?"), os])
			continue
		if not attaches.has(os):
			var attache := BoneAttachment3D.new()
			attache.name = "Attache_" + os
			attache.bone_name = os
			squelette.add_child(attache)
			attaches[os] = attache
		if acc.has("partie_de") and str(acc.partie_de) in objets_charges:
			continue
		acc = Meshy.accessoire(acc)
		var objet := _objet(acc)
		if objet == null:
			continue
		if acc.get("lacher_mort", false):
			objet.set_meta("lacher_mort", "partie" if acc.has("partie_de") else "objet")
		if objet.has_meta("fichier"):
			objets_charges.append(str(acc.get("nom", "")))
		var repos: Transform3D = vers_racine * squelette.get_bone_global_rest(idx)
		var p = acc.get("position", [0, 0, 0])
		var r = acc.get("rotation", [0, 0, 0])
		var e = acc.get("echelle", [1, 1, 1]) if not objet.has_meta("fichier") else [1, 1, 1]
		var base := Basis.from_euler(Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2])))
		base = base.scaled(Vector3(e[0], e[1], e[2])) if e is Array else base.scaled(Vector3.ONE * float(e))
		var voulu := Transform3D(base, repos.origin + Vector3(p[0], p[1], p[2]))
		if dos_mesure and os in OS_DOS and float(p[2]) < -0.05:
			if points_corps == null:
				points_corps = _points_corps(racine)
			var dos = surface_dos(points_corps, voulu.origin, float(acc.get("rayon_dos", 0.12)))
			if dos != null:
				voulu.origin.z = float(dos) - float(acc.get("marge_dos", 0.04))
		if str(acc.get("prise", "")) == "poing":
			var t = _prise_poing(squelette, vers_racine, os, float(acc.get("le_long", 0.0)), float(acc.get("inclinaison", 45.0)))
			if t != null:
				voulu = t
				# Axe de l'objet dans le repère de la main, pour que la pose redresse le poignet.
				var axe_racine: Vector3 = -(t as Transform3D).basis.y.normalized()
				_ajouter_pose_prise(squelette, os, (repos.basis.inverse() * axe_racine).normalized())
		objet.transform = repos.affine_inverse() * voulu
		attaches[os].add_child(objet)


## Os du buste où l'on range un objet dans le dos.
const OS_DOS := ["Spine", "Chest", "UpperChest"]


## P-248 : à la mort, l'objet tenu marqué « lacher_mort » (apparences.json : le bâton, 1,2 m, traversait le corps qui
## tombe) quitte la main et tombe à plat sur le sol en LACHER_DUREE secondes, à LACHER_ECART mètres du côté de la main
## qui le tenait, couché dans l'axe du corps : le corps qui tombe sur place ne passe pas dessus. Ses parties dessinées à
## part (« partie_de », sans le fichier du modèle) sont cachées. Il reste enfant du modèle et disparaît avec lui ;
## reprendre_armes le remet en main (allié relevé).
const LACHER_DUREE := 0.35
const LACHER_ECART := 0.6

static func lacher_armes(modele: Node3D) -> void:
	if modele == null or not modele.is_inside_tree():
		return
	var sq := _squelette(modele)
	var lachees: Array = modele.get_meta("armes_lachees", [])
	for n in modele.find_children("*", "Node3D", true, false):
		var o := n as Node3D
		if not o.has_meta("lacher_mort") or not o.get_parent() is BoneAttachment3D:
			continue
		lachees.append([o, o.get_parent(), o.transform, o.visible])
		modele.set_meta("armes_lachees", lachees)
		if str(o.get_meta("lacher_mort")) == "partie":
			o.visible = false
			continue
		var depart := o.global_transform
		# Côté de la main qui le tenait, pris sur le squelette au repos (la main peut être n'importe où à cet instant).
		var cote := modele.global_transform.basis.x.normalized()
		var os_main := sq.find_bone((o.get_parent() as BoneAttachment3D).bone_name) if sq else -1
		if os_main != -1:
			var main_repos := sq.global_transform * sq.get_bone_global_rest(os_main).origin
			if (modele.global_transform.affine_inverse() * main_repos).x < 0.0:
				cote = -cote
		var avant := modele.global_transform.basis.z
		avant.y = 0.0
		avant = avant.normalized() if avant.length() > 0.01 else Vector3.FORWARD
		# Couché : son axe (Y de l'objet) dans l'axe avant-arrière du corps, la même extrémité vers l'avant qu'en main.
		var axe := avant if depart.basis.y.dot(avant) >= 0.0 else -avant
		var x := axe.cross(Vector3.UP).normalized()
		var echelle := depart.basis.get_scale()
		var couche := Basis(x, axe, x.cross(axe)).scaled(echelle)
		var arrivee := Transform3D(couche, modele.global_position + cote * LACHER_ECART + Vector3.UP * 0.03)
		o.get_parent().remove_child(o)
		modele.add_child(o)
		o.global_transform = depart
		var q0 := depart.basis.get_rotation_quaternion()
		var q1 := couche.get_rotation_quaternion()
		var tw := o.create_tween()
		tw.tween_method(func(k: float):
			if is_instance_valid(o):
				o.global_transform = Transform3D(Basis(q0.slerp(q1, k)).scaled(echelle), depart.origin.lerp(arrivee.origin, k * k)),
			0.0, 1.0, LACHER_DUREE)
		o.set_meta("tween_lacher", tw)


## Remet en main les objets lâchés à la mort (lacher_armes), à leur place d'avant. Sans objet lâché, ne fait rien.
static func reprendre_armes(modele: Node3D) -> void:
	if modele == null or not modele.has_meta("armes_lachees"):
		return
	for x in modele.get_meta("armes_lachees"):
		var o: Node3D = x[0]
		var attache: Node = x[1]
		if not is_instance_valid(o) or not is_instance_valid(attache):
			continue
		var tw_l = o.get_meta("tween_lacher", null)
		if tw_l is Tween and (tw_l as Tween).is_valid():
			(tw_l as Tween).kill()
		if o.has_meta("tween_lacher"):
			o.remove_meta("tween_lacher")
		if o.get_parent() != attache:
			o.get_parent().remove_child(o)
			attache.add_child(o)
		o.transform = x[2]
		o.visible = x[3]
	modele.remove_meta("armes_lachees")


## Sommets du corps (tous les maillages du modèle), dans l'espace de la racine au repos.
static func _points_corps(racine: Node3D) -> PackedVector3Array:
	var r := PackedVector3Array()
	for m in racine.find_children("*", "MeshInstance3D", true, false):
		var mi := m as MeshInstance3D
		if mi.mesh == null:
			continue
		var t := Transform3D()
		var n: Node = mi
		while n != null and n != racine:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			for v in a[Mesh.ARRAY_VERTEX] as PackedVector3Array:
				r.append(t * v)
	return r


## Surface du dos (le z le plus en arrière, le modèle regarde vers +Z) derrière le point voulu : sommets
## proches de son axe vertical (± rayon en hauteur, ± 12 cm de côté). null si aucun sommet n'y est.
static func surface_dos(points: PackedVector3Array, centre: Vector3, rayon: float):
	var dos = null
	for v in points:
		if absf(v.y - centre.y) <= rayon and absf(v.x - centre.x) <= 0.12:
			dos = v.z if dos == null else minf(dos, v.z)
	return dos


## Pose de prise (avant-bras relevé) sur le bras qui tient un objet « poing », une seule fois par bras.
static func _ajouter_pose_prise(squelette: Skeleton3D, os_main: String, axe_main := Vector3.ZERO) -> void:
	var cote := "Left" if os_main.begins_with("Left") else "Right"
	if squelette.has_node("PosePrise" + cote):
		return
	var m = load("res://scripts/monde/pose_prise.gd").new()
	m.name = "PosePrise" + cote
	m.cote = cote
	m.axe_main = axe_main
	squelette.add_child(m)


## « prise » : « poing » — l'objet passe dans le poing, quelles que soient les conventions du modèle :
## son axe va du petit doigt vers l'index (à travers la paume), penché de « inclinaison » degrés vers
## le coude, et son centre est à « le_long » mètres du creux de la paume le long de cet axe.
## Tout est mesuré sur les os des doigts au repos. Rend null si le modèle n'a pas ces os.
static func _prise_poing(squelette: Skeleton3D, vers_racine: Transform3D, os_main: String, le_long: float, inclinaison: float):
	var cote := "Left" if os_main.begins_with("Left") else "Right"
	var pos := func(nom: String):
		var i := squelette.find_bone(nom)
		return null if i == -1 else (vers_racine * squelette.get_bone_global_rest(i)).origin
	var main = pos.call(os_main)
	var majeur = pos.call(cote + "MiddleProximal")
	var index = pos.call(cote + "IndexProximal")
	var auriculaire = pos.call(cote + "LittleProximal")
	var coude = pos.call(cote + "LowerArm")
	if main == null or majeur == null or index == null or auriculaire == null or coude == null:
		return null
	# Creux de la paume : un peu avant la base du majeur, côté paume.
	var doigts: Vector3 = (majeur - main).normalized()
	var travers: Vector3 = (index - auriculaire).normalized()
	var paume: Vector3 = main + (majeur - main) * 0.85
	var vers_coude: Vector3 = (coude - main).normalized()
	# On garde la part de « vers le coude » perpendiculaire au travers de la main.
	vers_coude = (vers_coude - travers * vers_coude.dot(travers)).normalized()
	var a := deg_to_rad(inclinaison)
	var axe: Vector3 = (travers * cos(a) + vers_coude * sin(a)).normalized()
	# Paume : décalée vers l'intérieur (côté des doigts repliés).
	var normale: Vector3 = doigts.cross(travers).normalized()
	paume -= normale * 0.02
	# Le haut de l'objet (après « retourner ») part vers l'index : l'axe Y du gabarit vaut -axe.
	var y := -axe
	var x := y.cross(doigts).normalized()
	if x.length() < 0.1:
		x = y.cross(Vector3.FORWARD).normalized()
	var z := x.cross(y).normalized()
	return Transform3D(Basis(x, y, z), paume + axe * le_long)


static func _objet(acc: Dictionary) -> Node3D:
	var forme: Dictionary = acc.get("forme", {})
	var chemin: String = str(acc.get("objet", ""))
	if chemin != "" and ResourceLoader.exists(chemin):
		var s := _charger(chemin)
		if s:
			var o := s.instantiate() as Node3D
			if o:
				if acc.get("meshy", false):
					# Arme Meshy (lot 5a) : au style du jeu, comme les personnages Meshy.
					Meshy.nettoyer(o)
					load("res://scripts/monde/modeles.gd").styliser(o, false, Meshy.CONTOUR, 0.0, Color(Meshy.LUMIERE, Meshy.LUMIERE, Meshy.LUMIERE))
				return _ajuster_objet(o, _gabarit(forme), acc)
	if forme.is_empty():
		return null
	if forme.has("cape"):
		return Cape.creer(acc)
	var mesh: Mesh
	if forme.has("boite"):
		var b := BoxMesh.new()
		b.size = Vector3(forme.boite[0], forme.boite[1], forme.boite[2])
		mesh = b
	elif forme.has("cylindre"):
		var c := CylinderMesh.new()
		c.top_radius = forme.cylindre[0]
		c.bottom_radius = forme.cylindre[0]
		c.height = forme.cylindre[1]
		mesh = c
	elif forme.has("cone"):
		var c := CylinderMesh.new()
		c.top_radius = 0.0
		c.bottom_radius = forme.cone[0]
		c.height = forme.cone[1]
		mesh = c
	elif forme.has("sphere"):
		var s := SphereMesh.new()
		s.radius = forme.sphere[0]
		s.height = forme.sphere[0] * 2.0
		mesh = s
	elif forme.has("tore"):
		var t := TorusMesh.new()
		t.inner_radius = forme.tore[0]
		t.outer_radius = forme.tore[1]
		mesh = t
	else:
		return null
	var couleur := Donnees.couleur(acc.get("couleur"), Color(0.5, 0.5, 0.5))
	if acc.get("brille", false):
		var m := StandardMaterial3D.new()
		m.albedo_color = couleur
		m.emission_enabled = true
		m.emission = couleur
		m.emission_energy_multiplier = 1.4
		mesh.set("material", m)
	else:
		var m := ShaderMaterial.new()
		m.shader = SHADER_TOON
		m.set_shader_parameter("couleur", couleur)
		var contour := ShaderMaterial.new()
		contour.shader = SHADER_CONTOUR
		Silhouettes.teinter_contour(contour, couleur)
		m.next_pass = contour
		mesh.set("material", m)
	var mi := MeshInstance3D.new()
	mi.name = str(acc.get("nom", "Accessoire"))
	mi.mesh = mesh
	return mi


## Encombrement [x, y, z] de la forme simple : l'objet .glb vient prendre sa place et sa taille.
static func _gabarit(forme: Dictionary) -> Vector3:
	if forme.has("cape"):
		return Vector3(maxf(forme.cape[0], forme.cape[1]), forme.cape[2], 0.15)
	if forme.has("boite"):
		return Vector3(forme.boite[0], forme.boite[1], forme.boite[2])
	if forme.has("cylindre"):
		return Vector3(forme.cylindre[0] * 2.0, forme.cylindre[1], forme.cylindre[0] * 2.0)
	if forme.has("cone"):
		return Vector3(forme.cone[0] * 2.0, forme.cone[1], forme.cone[0] * 2.0)
	if forme.has("sphere"):
		return Vector3.ONE * forme.sphere[0] * 2.0
	if forme.has("tore"):
		return Vector3(forme.tore[1] * 2.0, forme.tore[1] - forme.tore[0], forme.tore[1] * 2.0)
	return Vector3.ONE * 0.3


## Boîte englobante des maillages d'un objet, dans son propre repère.
static func _englobant(racine: Node3D) -> AABB:
	var boite := AABB()
	var premier := true
	for m in racine.find_children("*", "MeshInstance3D", true, false):
		var t := Transform3D()
		var n: Node = m
		while n != null and n != racine:
			if n is Node3D:
				t = (n as Node3D).transform * t
			n = n.get_parent()
		var b: AABB = t * (m as MeshInstance3D).get_aabb()
		boite = b if premier else boite.merge(b)
		premier = false
	return boite


## Place un objet .glb dans le gabarit de la forme simple : centré, sa plus grande dimension
## sur le plus grand axe du gabarit (et ainsi de suite), mis à l'échelle sur la plus grande.
## « retourner » fait un demi-tour (pointe de l'autre côté) ; « objet_rotation » ajoute une rotation ;
## « prise_modele » : le point tenu en main, dans le repère du fichier (sinon le centre de la boîte).
static func _ajuster_objet(o: Node3D, gabarit: Vector3, acc: Dictionary) -> Node3D:
	var boite := _englobant(o)
	var enveloppe := Node3D.new()
	enveloppe.name = str(acc.get("nom", "Accessoire"))
	enveloppe.set_meta("fichier", true)
	var pivot := Node3D.new()
	enveloppe.add_child(pivot)
	pivot.add_child(o)
	o.position = -boite.get_center()
	# « prise_modele » (P-12) : le point du modèle où la main serre, dans les unités du fichier. Sans lui,
	# la main tient le milieu de la boîte englobante : bon pour une épée, faux pour une masse dont la tête
	# pèse la moitié de la longueur (la main serrait le col, juste sous la tête).
	var prise = acc.get("prise_modele", null)
	if prise is Array and prise.size() == 3:
		o.position = -Vector3(float(prise[0]), float(prise[1]), float(prise[2]))
	# Axes classés du plus grand au plus petit, pour l'objet et pour le gabarit.
	var rang := func(v: Vector3) -> Array:
		var ax := [0, 1, 2]
		ax.sort_custom(func(a, b): return v[a] > v[b])
		return ax
	var ax_o: Array = rang.call(boite.size)
	var ax_g: Array = rang.call(gabarit)
	var colonnes := [Vector3.ZERO, Vector3.ZERO, Vector3.ZERO]
	for i in 3:
		var c := Vector3.ZERO
		c[ax_g[i]] = 1.0
		colonnes[ax_o[i]] = c
	var base := Basis(colonnes[0], colonnes[1], colonnes[2])
	if base.determinant() < 0.0:
		# Pas de miroir : on inverse l'axe le plus fin.
		colonnes[ax_o[2]] = -colonnes[ax_o[2]]
		base = Basis(colonnes[0], colonnes[1], colonnes[2])
	if acc.get("retourner", false):
		base = Basis(Vector3(0, 0, 1), PI) * base if ax_g[0] != 2 else Basis(Vector3(0, 1, 0), PI) * base
	var r = acc.get("objet_rotation", [0, 0, 0])
	base = Basis.from_euler(Vector3(deg_to_rad(r[0]), deg_to_rad(r[1]), deg_to_rad(r[2]))) * base
	var plus_grand: float = maxf(boite.size[ax_o[0]], 0.0001)
	var echelle: float = gabarit[ax_g[0]] / plus_grand * float(acc.get("objet_echelle", 1.0))
	pivot.transform = Transform3D(base.scaled(Vector3.ONE * echelle), Vector3.ZERO)
	return enveloppe
