extends SceneTree
## Créatures Meshy animées (lot 1, 03/12) : une entrée de donnees/meshy.json avec « anime »: true garde les clips de son
## fichier et joue ses rôles (Idle, Walk, Attack, Death…) ; s'il manque un rôle requis, l'ancien modèle revient.
## Les fichiers Meshy ne sont que sur le PC (licence privée, assets/meshy/ ignoré par Git) : sans eux, les tests sur
## le modèle sont « SAUTÉS » et seul le repli (ancien modèle du pack) est vérifié.
## Lancer : godot --headless --path . -s tests/test_meshy_anime.gd
## Affiche chaque test « OK », « ÉCHEC » ou « SAUTÉ », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json (Partie.sans_sauvegarde, emplacement 9).

var ok := 0
var echecs: PackedStringArray = []
var sautes := 0
var M
var Meshy
## P-245 : rôles écartés des héros de jonathan parce que leur clip dérive (Meshy.DERIVE) : l'animation commune joue à la
## place. P-248 (A-19, oui de jonathan) : leurs morts (0,59-0,73 de la taille pour un seuil de 0,6) sont jouées sur place
## (« en_place » : Death), plus aucune n'est écartée.
const ECARTES_P245 := {"aren": [], "kael": [], "lys": [], "sena": []}


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func sauter(nom: String) -> void:
	sautes += 1
	print("SAUTÉ  %s  (fichier Meshy absent : licence privée, seulement sur le PC)" % nom)


## Hauteur d'un personnage dans le monde : la tête (os « Head », plus un peu pour le crâne) s'il a un
## squelette humanoïde, sinon la boîte de ses maillages. Le pied est au sol (y = 0).
func _hauteur_en_jeu(p: Node3D) -> float:
	for s in p.find_children("*", "Skeleton3D", true, false):
		var sk := s as Skeleton3D
		var tete := sk.find_bone("Head")
		if tete >= 0:
			var y := (sk.global_transform * sk.get_bone_global_pose(tete)).origin.y - p.global_position.y
			return y / 0.88
	var b := AABB()
	var premier := true
	for mi in p.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if m.mesh == null:
			continue
		var a: AABB = m.global_transform * m.get_aabb()
		b = a if premier else b.merge(a)
		premier = false
	return b.end.y - p.global_position.y


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	load("res://scripts/systeme/donnees.gd").assurer()
	M = load("res://scripts/monde/modeles.gd")
	Meshy = load("res://scripts/monde/meshy.gd")
	_derouler.call_deferred()


func _derouler() -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var table: Dictionary = D.table("meshy", "modeles")
	var animes: Array = table.keys().filter(func(k): return table[k] is Dictionary and table[k].get("anime", false))
	verifier("Des créatures Meshy animées sont déclarées dans donnees/meshy.json (%d)" % animes.size(), animes.size() >= 2, str(animes))
	for cle in animes:
		var roles: Dictionary = table[cle].get("roles", {})
		# Rôles requis de l'entrée (« roles_requis », Meshy.ROLES_REQUIS par défaut) : un quadrupède n'a que repos,
		# marche et course (squelettes 1), ses autres gestes restent procéduraux.
		var requis: Array = table[cle].get("roles_requis", Meshy.ROLES_REQUIS)
		verifier("%s : ses rôles requis ont chacun un clip nommé" % cle, requis.all(func(r): return roles.has(r)), str(roles))
		if not ResourceLoader.exists(str(table[cle].fichier)):
			sauter("%s : le modèle Meshy joue ses clips" % cle)
			sauter("%s : taille du catalogue gardée" % cle)
			continue
		var n: Node3D = M.instancier(cle)
		var noms: Dictionary = n.get_meta("noms_animations", {}) if n else {}
		var lecteur: AnimationPlayer = n.get_meta("animations") if n and n.has_meta("animations") else null
		if Meshy.incomplets.has(cle) and table[cle].has("repli"):
			# Squelettes 1 : un clip requis écarté (os racine qui dérive, ex. le repos du Mapinguari qui erre de 1,4 m)
			# ramène la ligne « repli » : le modèle d'avant, avec son mouvement procédural. C'est le repli voulu.
			verifier("%s : clips écartés, le modèle d'avant revient avec son mouvement" % cle,
				n != null and n.has_meta("mouvement") and not n.has_meta("animations"), str(noms))
		else:
			verifier("%s : le modèle Meshy joue ses clips (%s)" % [cle, ", ".join(noms.keys())],
				lecteur != null and requis.all(func(r): return noms.has(r)) and lecteur.is_playing() and not Meshy.incomplets.has(cle), str(noms))
		var h := float(D.entree("modeles", "modeles", cle).get("hauteur", 0.0))
		var t: Vector3 = n.get_meta("taille", Vector3.ZERO) if n else Vector3.ZERO
		verifier("%s : taille du catalogue gardée (%.2f m pour %.2f m voulus)" % [cle, t.y, h], h <= 0.0 or absf(t.y - h) < 0.05 * h + 0.01, str(t))
		if n:
			n.free()
	# Lot 2 : modèles fixes (« anime »: false) avec mouvement procédural.
	var fixes: Array = table.keys().filter(func(k): return table[k] is Dictionary and table[k].has("anime") and not table[k].anime)
	var presents: Array = fixes.filter(func(k): return ResourceLoader.exists(str(table[k].fichier)))
	if presents.is_empty():
		sauter("Modèles fixes : chacun se charge avec son mouvement procédural")
		sauter("Modèles fixes : taille du catalogue gardée")
		sauter("Modèles fixes : chaque rôle se joue sans erreur (repos, marche, attaque, coup reçu, mort)")
	else:
		var sans_mv: Array = []
		var tailles: Array = []
		var roles_ko: Array = []
		for cle in presents:
			var n: Node3D = M.instancier(cle)
			if n:
				root.add_child(n)
			if n == null or not n.has_meta("mouvement"):
				sans_mv.append(cle)
				if n:
					n.free()
				continue
			var h := float(M.entree(cle).get("hauteur", 0.0))
			var t: Vector3 = n.get_meta("taille", Vector3.ZERO)
			if h > 0.0 and absf(t.y - h) > 0.05 * h + 0.01:
				tailles.append("%s %.2f/%.2f" % [cle, t.y, h])
			for role in ["Idle", "Walk", "Attack", "Hit", "Death"]:
				if not M.jouer(n, role) and role != "Death":
					roles_ko.append("%s %s" % [cle, role])
				await process_frame
			n.free()
		verifier("Modèles fixes : chacun se charge avec son mouvement procédural (%d)" % presents.size(), sans_mv.is_empty(), str(sans_mv))
		verifier("Modèles fixes : taille du catalogue gardée", tailles.is_empty(), str(tailles))
		verifier("Modèles fixes : chaque rôle se joue sans erreur (repos, marche, attaque, coup reçu, mort)", roles_ko.is_empty(), str(roles_ko))
	# Lot 3 : les soldats ont chacun leur modèle Meshy (apparence propre, avant l'apparence commune « soldat »).
	var Pers = load("res://scripts/monde/personnages.gd")
	var app: Dictionary = D.table("meshy", "apparences")
	var soldats: Array = ["eclaireur_imperial", "arbaletrier_imperial", "garde_legate"].filter(func(k): return app.has(k))
	if soldats.is_empty() or not ResourceLoader.exists(str(app[soldats[0]].fichier)):
		sauter("Soldats : chacun prend son modèle Meshy")
	else:
		var bons: Array = soldats.filter(func(k): return Pers.apparence_combattant(k) == k)
		var p0: Node3D = Pers.creer(Pers.apparence_combattant(soldats[0]))
		verifier("Soldats : chacun prend son modèle Meshy (%d)" % bons.size(), bons.size() == soldats.size() and p0 != null, str(bons))
		if p0:
			p0.free()
	# Lot 3 : les habitants animés (squelette Mixamo) sont importés avec la table d'os Mixamo : « GeneralSkeleton »,
	# comme les héros, pour que les gestes de métier (gestes.gd) leur aillent aussi.
	if not ResourceLoader.exists("res://assets/meshy/habitants/pernelle.glb"):
		sauter("Habitants animés : squelette humanoïde commun (GeneralSkeleton)")
	else:
		var h: Node3D = M.instancier("pnj_pernelle")
		var squel: Array = h.find_children("GeneralSkeleton", "Skeleton3D", true, false) if h else []
		verifier("Habitants animés : squelette humanoïde commun (GeneralSkeleton)", not squel.is_empty())
		if h:
			h.free()
	# Correction 03/12 (héros géants dans l'export du lot 3) : chaque apparence Meshy (héros, soldats) est bien
	# importée (squelette renommé par sa table d'os) et, créée comme dans le jeu puis animée, garde sa hauteur.
	var avec_fichier: Array = app.keys().filter(func(k): return app[k] is Dictionary and ResourceLoader.exists(str(app[k].get("fichier", ""))))
	if avec_fichier.is_empty():
		sauter("Apparences Meshy : chaque fichier est importé avec sa table d'os")
		sauter("Apparences Meshy : hauteur voulue gardée en jeu, animation jouée")
	else:
		var mal_importes: Array = []
		var hauteurs: Array = []
		for k in avec_fichier:
			var sc := load(str(app[k].fichier)) as PackedScene
			var brut: Node = sc.instantiate() if sc else null
			if brut == null or not Pers.meshy_importe(brut):
				mal_importes.append(k)
			if brut:
				brut.free()
			var p: Node3D = Pers.creer(k)
			if p == null:
				hauteurs.append("%s : rien" % k)
				continue
			root.add_child(p)
			var lect: AnimationPlayer = p.get_meta("animations") if p.has_meta("animations") else null
			if lect and lect.has_animation("Idle"):
				lect.play("Idle")
			for _i in 6:
				await process_frame
			var voulue := float(app[k].get("hauteur", 0.0))
			var mesuree := _hauteur_en_jeu(p)
			if voulue > 0.0 and (mesuree < voulue * 0.8 or mesuree > voulue * 1.1):
				hauteurs.append("%s %.2f m pour %.2f m (échelle %.2f)" % [k, mesuree, voulue, p.scale.x])
			p.free()
		verifier("Apparences Meshy : chaque fichier est importé avec sa table d'os (%d)" % avec_fichier.size(), mal_importes.is_empty(),
			"réglages du .glb.import perdus : " + str(mal_importes))
		verifier("Apparences Meshy : hauteur voulue gardée en jeu, animation jouée (%d)" % avec_fichier.size(), hauteurs.is_empty(), str(hauteurs))
	# Correction 03/12 (plaque vert foncé sous Mère Hulotte) : un socle plat fondu dans le maillage est retiré,
	# les pieds d'un personnage sans socle ne bougent pas. Avec la plaque partent aussi les faces du dessous des pieds
	# (ici le dessous de la boîte : 2 faces), qui ne se voient pas.
	var corps := BoxMesh.new()
	corps.size = Vector3(0.3, 1.6, 0.2)
	var plaque := PlaneMesh.new()
	plaque.size = Vector2(0.9, 0.9)
	for avec_plaque in [true, false]:
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		st.append_from(corps, 0, Transform3D(Basis(), Vector3(0.0, 0.8 + (0.005 if avec_plaque else 0.0), 0.0)))
		if avec_plaque:
			st.append_from(plaque, 0, Transform3D(Basis(), Vector3(0.0, 0.004, 0.0)))
			st.append_from(plaque, 0, Transform3D(Basis(Vector3.RIGHT, PI), Vector3.ZERO))
		st.index()
		var faux := Node3D.new()
		var mi := MeshInstance3D.new()
		mi.mesh = st.commit()
		faux.add_child(mi)
		var avant_aire: float = Meshy.aire_socle(faux)
		var retirees: int = Meshy.retirer_socle(faux)
		var reste: int = mi.mesh.get_faces().size() / 3
		if avec_plaque:
			verifier("Socle Meshy : la plaque sous les pieds est retirée, le corps reste (aire %.2f, %d faces retirées, %d restent)" % [avant_aire, retirees, reste],
				avant_aire > Meshy.SOCLE_AIRE and retirees == 6 and reste == 10 and Meshy.aire_socle(faux) < Meshy.SOCLE_AIRE)
		else:
			verifier("Socle Meshy : sans plaque, rien n'est retiré (aire %.4f)" % avant_aire, retirees == 0 and reste == 12)
		faux.free()
	# En jeu : aucun personnage Meshy (habitants du catalogue « pnj_… », apparences) n'a de plaque plate sous les pieds.
	var persos: Array = table.keys().filter(func(k): return str(k).begins_with("pnj_") and table[k] is Dictionary and ResourceLoader.exists(str(table[k].get("fichier", ""))))
	if persos.is_empty() and avec_fichier.is_empty():
		sauter("Personnages Meshy : aucune plaque plate sous les pieds, en jeu")
	else:
		var plaques: Array = []
		for k in persos:
			var n: Node3D = M.instancier(k)
			if n and Meshy.aire_socle(n) >= Meshy.SOCLE_AIRE:
				plaques.append("%s %.2f" % [k, Meshy.aire_socle(n)])
			if n:
				n.free()
		for k in avec_fichier:
			var p: Node3D = Pers.creer(k)
			if p and Meshy.aire_socle(p) >= Meshy.SOCLE_AIRE:
				plaques.append("%s %.2f" % [k, Meshy.aire_socle(p)])
			if p:
				p.free()
		verifier("Personnages Meshy : aucune plaque plate sous les pieds, en jeu (%d habitants, %d apparences)" % [persos.size(), avec_fichier.size()],
			plaques.is_empty(), str(plaques))
	# Correction 03/12 : les arbres Meshy (feuillu, pin) restent estompables : la caméra perce leur feuillage.
	var arbres_meshy: Array = ["arbre", "pin"].filter(func(k): return table.has(k))
	# Modeles.entree passe par Meshy.catalogue : l'entrée Meshy (sur le PC) ou celle du pack (ailleurs).
	var non_estompables: Array = arbres_meshy.filter(func(k): return not bool(M.entree(k).get("estompable", false)))
	verifier("Arbres Meshy : estompables par la caméra comme ceux du pack (%s)" % ", ".join(arbres_meshy), arbres_meshy.size() == 2 and non_estompables.is_empty(), str(non_estompables))
	# Repli : un rôle requis sans clip -> l'ancien modèle (pack) revient.
	var cle0 := "taureau"
	if ResourceLoader.exists(str(table.get(cle0, {}).get("fichier", ""))):
		var n2: Node3D = M.instancier(cle0, 0, {"roles_requis": ["Idle", "Voler"]})
		verifier("Repli : il manque un rôle requis, l'ancien modèle revient", n2 != null and Meshy.incomplets.has(cle0) and not M.entree(cle0).get("meshy", false))
		if n2:
			n2.free()
		Meshy.incomplets.erase(cle0)
	else:
		var e0: Dictionary = M.entree(cle0)
		verifier("Sans le fichier Meshy, le taureau reprend l'entrée du pack", not e0.get("meshy", false), str(e0.get("fichiers", e0.get("fichier", ""))))
		# Sans Git LFS (copie du cloud, vérification GitHub), le fichier du pack n'est qu'un pointeur : test SAUTÉ.
		var pack: String = str(M._fichiers(e0)[0]) if not M._fichiers(e0).is_empty() else ""
		var f: FileAccess = FileAccess.open(pack, FileAccess.READ) if pack != "" else null
		var pointeur_lfs: bool = f != null and f.get_buffer(24).get_string_from_ascii().begins_with("version https://git-lfs")
		if f:
			f.close()
		if pointeur_lfs:
			sautes += 1
			print("SAUTÉ  Sans le fichier Meshy, l'ancien modèle du taureau est là  (modèles Git LFS absents)")
		else:
			var n3: Node3D = M.instancier(cle0)
			verifier("Sans le fichier Meshy, l'ancien modèle du taureau est là", n3 != null)
			if n3:
				n3.free()
	await _squelettes_1(D, M, Pers)
	await _squelettes_2(D, M, Pers)
	_paliers_detail(D, M)
	# Lot 5a (03/12) : armes et bouclier Meshy, par la section « accessoires » (clé = ancien objet).
	var accs: Dictionary = D.table("meshy", "accessoires")
	var cles_acc: Array = accs.keys().filter(func(k): return not str(k).begins_with("_"))
	var mauvaises: Array = cles_acc.filter(func(k): return not FileAccess.file_exists(str(k)) or not str(accs[k].get("fichier", "")).begins_with("res://assets/meshy/"))
	verifier("Accessoires Meshy : chaque clé (%d) est un ancien objet présent, chaque fichier est sous assets/meshy/" % cles_acc.size(),
		cles_acc.size() >= 6 and mauvaises.is_empty(), str(mauvaises))
	var inconnu := {"objet": "res://assets/accessoires/inconnu.glb", "os": "RightHand"}
	verifier("Accessoires Meshy : un objet sans entrée reste tel quel", Meshy.accessoire(inconnu) == inconnu)
	var acc_presents: Array = cles_acc.filter(func(k): return ResourceLoader.exists(str(accs[k].fichier)))
	if acc_presents.is_empty():
		sauter("Accessoires Meshy : l'objet est remplacé par le fichier Meshy, avec ses réglages  (fichiers Meshy absents)")
	else:
		var fautes: Array = []
		for k in acc_presents:
			var r: Dictionary = Meshy.accessoire({"objet": k, "retourner": "ancien", "os": "RightHand"})
			var reg: Dictionary = accs[k].get("reglages", {})
			if r.objet != accs[k].fichier or not r.get("meshy", false) or r.os != "RightHand" or r.retourner != reg.get("retourner", "ancien"):
				fautes.append(k)
		verifier("Accessoires Meshy : l'objet est remplacé par le fichier Meshy, avec ses réglages (%d)" % acc_presents.size(), fautes.is_empty(), str(fautes))
	if cles_acc.is_empty():
		sauter("Accessoires Meshy : Meshy désactivé, l'ancien objet revient")
	else:
		Meshy.desactive = true
		var k0 = cles_acc[0]
		verifier("Accessoires Meshy : Meshy désactivé, l'ancien objet revient", Meshy.accessoire({"objet": k0}).objet == k0)
		Meshy.desactive = false
	# Lot 5b (03/12) : textures Meshy compressées en mémoire vidéo (tests/outils/textures_meshy.gd). L'outil reconnaît la
	# carte de relief à son nom (suffixe « _2 », gardé même quand Blender réordonne les images ; « _normal » pour les fichiers
	# animés sur le site Meshy, P-245) : on le vérifie sur chaque .glb, puis que chaque image extraite est réglée en compression « VRAM ».
	var glbs := _fichiers_meshy("res://assets/meshy", ".glb")
	if glbs.is_empty():
		sauter("Textures Meshy : la carte de relief de chaque modèle porte le suffixe _2 ou _normal  (fichiers Meshy absents)")
		sauter("Textures Meshy : chaque image extraite est compressée en mémoire vidéo  (fichiers Meshy absents)")
	else:
		var mal_nommees: Array = []
		for g in glbs:
			var j := _json_glb(g)
			var tex: Array = j.get("textures", [])
			var ims: Array = j.get("images", [])
			for m in j.get("materials", []):
				var cartes := {"relief": m.get("normalTexture", {}), "couleur": m.get("pbrMetallicRoughness", {}).get("baseColorTexture", {}),
					"rugosite": m.get("pbrMetallicRoughness", {}).get("metallicRoughnessTexture", {})}
				for sorte in cartes:
					if not cartes[sorte].has("index"):
						continue
					var src := int(tex[int(cartes[sorte].index)].get("source", -1))
					var nom := str(ims[src].get("name", src)) if src >= 0 and src < ims.size() and ims[src].get("name") != null else str(src)
					if (sorte == "relief") != (nom.ends_with("2") or nom.ends_with("_normal")):
						mal_nommees.append("%s (%s : %s)" % [g.get_file(), sorte, nom])
		verifier("Textures Meshy : la carte de relief de chaque modèle porte le suffixe _2 ou _normal (%d modèles)" % glbs.size(), mal_nommees.is_empty(), str(mal_nommees.slice(0, 5)))
		var non_compressees: Array = []
		var imports := _fichiers_meshy("res://assets/meshy", ".png.import") + _fichiers_meshy("res://assets/meshy", ".jpg.import")
		for f in imports:
			var c := ConfigFile.new()
			var lim := int(c.get_value("params", "process/size_limit", 0)) if c.load(f) == OK else -1
			if lim >= 0 and (int(c.get_value("params", "compress/mode", 0)) != 2 or lim <= 0 or lim > 1024):
				non_compressees.append(f.get_file())
		verifier("Textures Meshy : chaque image extraite est compressée en mémoire vidéo, 1024 au plus (%d images)" % imports.size(),
			not imports.is_empty() and non_compressees.is_empty(), "%d non compressées ou trop grandes, ex. %s ; lancer tests/outils/textures_meshy.gd" % [non_compressees.size(), str(non_compressees.slice(0, 3))])
	await process_frame
	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	quit(1 if echecs.size() > 0 else 0)

## Fichiers sous « dossier » (récursif) qui finissent par « fin ».
func _fichiers_meshy(dossier: String, fin: String) -> Array:
	var l: Array = []
	if not DirAccess.dir_exists_absolute(dossier):
		return l
	for s in DirAccess.get_directories_at(dossier):
		l.append_array(_fichiers_meshy(dossier.path_join(s), fin))
	for f in DirAccess.get_files_at(dossier):
		if f.ends_with(fin):
			l.append(dossier.path_join(f))
	return l


## Le JSON d'un .glb (en-tête de 12 octets, puis le premier bloc, de type JSON).
func _json_glb(chemin: String) -> Dictionary:
	var f := FileAccess.open(chemin, FileAccess.READ)
	if f == null or f.get_length() < 20:
		return {}
	f.seek(12)
	var n := f.get_32()
	f.get_32()
	var j = JSON.parse_string(f.get_buffer(n).get_string_from_utf8())
	return j if j is Dictionary else {}


## Squelettes 1 (03/12) : clips propres des modèles Meshy à squelette Mixamo, et leur repli obligatoire.
func _squelettes_1(D, Mo, Pers) -> void:
	# 1. Dérive de l'os racine, sur un squelette et des clips fabriqués ici (rien à charger).
	var sq := Skeleton3D.new()
	sq.add_bone("Hips")
	sq.set_bone_rest(0, Transform3D(Basis(), Vector3(0, 1, 0)))
	sq.add_bone("Head")
	sq.set_bone_parent(1, 0)
	sq.set_bone_rest(1, Transform3D(Basis(), Vector3(0, 0.8, 0)))
	var fait := func(pas: Vector3) -> Animation:
		var a := Animation.new()
		var i := a.add_track(Animation.TYPE_POSITION_3D)
		a.track_set_path(i, NodePath(".:Hips"))
		for k in 5:
			a.position_track_insert_key(i, k * 0.25, Vector3(0, 1, 0) + pas * k + Vector3(0, 0.05 * (k % 2), 0))
		return a
	var sur_place: Animation = fait.call(Vector3.ZERO)
	var part: Animation = fait.call(Vector3(0, 0, 0.3))  # l'os racine part de 1,2 m (squelette de 1,8 m)
	verifier("Squelettes : un clip qui garde le corps en place joue son rôle (repos, coup reçu, mort)",
		Meshy.clip_valide_anim(sur_place, "Idle", sq) and Meshy.clip_valide_anim(sur_place, "Hit", sq) and Meshy.clip_valide_anim(sur_place, "Death", sq))
	verifier("Squelettes : un clip dont l'os racine dérive est écarté (marche, coup reçu, mort) : repli",
		not Meshy.clip_valide_anim(part, "Walk", sq) and not Meshy.clip_valide_anim(part, "Hit", sq) and not Meshy.clip_valide_anim(part, "Death", sq),
		str(Meshy.derive(part, sq)))
	Meshy.en_place(part, sq)
	var fin: Vector3 = part.track_get_key_value(0, 4)
	verifier("Squelettes : « en_place » retire le déplacement au sol et garde la hauteur",
		Meshy.clip_valide_anim(part, "Hit", sq) and absf(fin.z) < 0.001 and absf(fin.y - 1.0) < 0.001, str(fin))
	sq.free()
	# 2. Quadrupède (3 clips) : repos, marche, course par ses clips ; attaque, coup reçu et mort restent procéduraux.
	var cle_q := "ours_brun_legendaire"
	if not ResourceLoader.exists(str(D.entree("meshy", "modeles", cle_q).get("fichier", ""))):
		sauter("Squelettes : un quadrupède joue ses clips de repos, de marche et de course")
		sauter("Squelettes : sans clip, l'attaque, le coup reçu et la mort restent procéduraux (jamais figé)")
		sauter("Squelettes : sans clip de repos, le modèle reprend sa ligne « repli » (modèle fixe d'aujourd'hui)")
	else:
		var q: Node3D = Mo.instancier(cle_q)
		root.add_child(q)
		var lq: AnimationPlayer = q.get_meta("animations") if q.has_meta("animations") else null
		var nq: Dictionary = q.get_meta("noms_animations", {})
		verifier("Squelettes : un quadrupède joue ses clips de repos, de marche et de course",
			lq != null and lq.is_playing() and nq.has("Idle") and nq.has("Walk") and nq.has("Run") and Mo.jouer(q, "Walk") and lq.current_animation == str(nq.Walk), str(nq))
		# Squelettes 2 : l'ours a ses clips d'attaque et de mort ; on lui retire ici pour juger le geste procédural.
		q.free()
		q = Mo.instancier(cle_q, 0, {"animations": {"Idle": str(nq.get("Idle", "")), "Walk": str(nq.get("Walk", "")), "Run": str(nq.get("Run", ""))}, "sans_animations": ["Attack", "Death"]})
		root.add_child(q)
		var mv = q.get_meta("mouvement", null)
		var gestes_ok: bool = mv != null and mv.gestes_seuls and Mo.jouer(q, "Attack") and mv.geste == "Attack" and Mo.jouer(q, "Hit") and mv.geste == "Hit"
		await process_frame
		gestes_ok = gestes_ok and Mo.jouer(q, "Death") and q.has_meta("chute")
		verifier("Squelettes : sans clip, l'attaque, le coup reçu et la mort restent procéduraux (jamais figé)", gestes_ok)
		q.free()
		var r: Node3D = Mo.instancier(cle_q, 0, {"animations": {"Idle": "clip_absent"}})
		var repli_ok: bool = r != null and Meshy.incomplets.has(cle_q) and r.has_meta("mouvement") and not r.has_meta("animations") 			and str(Mo.entree(cle_q).get("fichiers", [""])[0]) == str(D.entree("meshy", "modeles", cle_q).repli.fichier)
		verifier("Squelettes : sans clip de repos, le modèle reprend sa ligne « repli » (modèle fixe d'aujourd'hui)", repli_ok)
		if r:
			r.free()
		Meshy.incomplets.erase(cle_q)
	# 3. Héros : un squelette faux pour les gestes communs (cou retourné, hanches tassées) garde le modèle d'avant ;
	# un bon squelette prend ses clips propres, à la même hauteur, l'arme toujours dans la main.
	# Squelettes 2 (03/12) : Kael et Lys ont un squelette juste (kael_v2, lys_v2). Le contrôle se juge donc sur un
	# squelette faussé ici : la tête de Kael retournée sous le cou, puis ses hanches tassées au sol.
	var chemin_k := str(D.entree("meshy", "apparences", "kael").get("fichier", ""))
	if not ResourceLoader.exists(chemin_k):
		sauter("Squelettes : squelette faux (cou retourné, hanches tassées) repéré ; Kael et Lys justes au repos")
		sauter("Squelettes : héros au squelette faux : modèle d'avant gardé (ligne « repli »)")
	else:
		var justes: Array = []
		for f in [chemin_k, str(D.entree("meshy", "apparences", "lys").get("fichier", ""))]:
			if ResourceLoader.exists(f):
				var brut: Node = (load(f) as PackedScene).instantiate()
				var dj: String = Pers.defaut_squelette(brut)
				if dj != "":
					justes.append("%s « %s »" % [f.get_file(), dj])
				brut.free()
		var cou: Node = (load(chemin_k) as PackedScene).instantiate()
		var sqc: Skeleton3D = cou.find_children("*", "Skeleton3D", true, false)[0]
		var tete := sqc.find_bone("Head")
		var rt := sqc.get_bone_rest(tete)
		sqc.set_bone_rest(tete, Transform3D(rt.basis, -rt.origin))
		var d_cou: String = Pers.defaut_squelette(cou)
		var hanches: Node = (load(chemin_k) as PackedScene).instantiate()
		var sqh: Skeleton3D = hanches.find_children("*", "Skeleton3D", true, false)[0]
		var ih := sqh.find_bone("Hips")
		var rh := sqh.get_bone_rest(ih)
		sqh.set_bone_rest(ih, Transform3D(rh.basis, rh.origin * Vector3(1, 0.05, 1)))
		var d_hanches: String = Pers.defaut_squelette(hanches)
		hanches.free()
		verifier("Squelettes : squelette faux (cou retourné, hanches tassées) repéré ; Kael et Lys justes au repos",
			d_cou.contains("Head") and d_hanches.contains("hanches") and justes.is_empty(),
			"cou « %s », hanches « %s », %s" % [d_cou, d_hanches, str(justes)])
		# Le Kael faussé prend la place du vrai dans le cache des scènes : Pers.creer doit reprendre sa ligne « repli ».
		var faux_k := PackedScene.new()
		faux_k.pack(cou)
		cou.free()
		Pers._cache[chemin_k] = faux_k
		var k: Node3D = Pers.creer("kael")
		Pers._cache.erase(chemin_k)
		# P-245 : la ligne « repli » de Kael est maintenant son ancien squelette Meshy (avec ses clips) : on vérifie que le
		# modèle vient du fichier de la ligne « repli » (avant : un modèle fixe, donc « sans clips propres »).
		var repli_k := str(D.entree("meshy", "apparences", "kael").get("repli", {}).get("fichier", ""))
		var du_repli_k := false
		if k:
			for mi in k.find_children("*", "MeshInstance3D", true, false):
				var m_k: Mesh = (mi as MeshInstance3D).mesh
				if m_k and repli_k != "" and m_k.resource_path.contains(repli_k.get_file()):
					du_repli_k = true
		verifier("Squelettes : héros au squelette faux : modèle d'avant gardé (ligne « repli »)",
			k != null and du_repli_k and Pers.meshy_importe(k), "repli %s, modèle du repli %s" % [repli_k.get_file(), str(du_repli_k)])
		if k:
			k.free()
	var bon := "aren"
	if not ResourceLoader.exists(str(D.entree("meshy", "apparences", bon).get("fichier", ""))):
		sauter("Squelettes : Aren joue ses clips propres (repos, marche, course, attaque, coup reçu sur place, mort)")
		sauter("Squelettes : Aren garde sa hauteur et son arme dans la main droite")
	else:
		var a: Node3D = Pers.creer(bon)
		root.add_child(a)
		var propres: Dictionary = a.get_meta("clips_propres", {})
		verifier("Squelettes : Aren joue ses clips propres (repos, marche, course, attaque, coup reçu sur place, mort)",
			["Idle", "Walk", "Jog_Fwd", "Sword_Attack", "Hit_Chest", "Death01"].all(func(n): return propres.has(n)), str(propres))
		for _i in 4:
			await process_frame
		var h := _hauteur_en_jeu(a)
		var main := a.find_child("Attache_RightHand", true, false)
		verifier("Squelettes : Aren garde sa hauteur et son arme dans la main droite",
			absf(h - 1.85) < 0.2 and main != null and main.get_child_count() > 0, "%.2f m, main %s" % [h, str(main)])
		a.free()


## Paliers de détail (03/12) : aucun modèle Meshy au-dessus de 40 000 triangles ; fichiers réduits (Blender) pour ceux
## que les LOD automatiques n'allègent pas, chacun dans sa tranche de distance ; biais des LOD par dossier.

func _attendre_s(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame


## Squelettes 2 (03/12) : clips d'attaque et de mort des quadrupèdes, mort posée au sol, Kael et Lys justes,
## soldats et habitants à squelette.
func _squelettes_2(D, Mo, Pers) -> void:
	const QUADRUPEDES := ["blaireau_legendaire", "ours_brun_legendaire", "sanglier_legendaire", "tortue_legendaire", "rainette_legendaire",
		"ecureuil_roux_legendaire", "loutre_legendaire", "pangolin_legendaire", "lapin", "biche"]
	var presents: Array = QUADRUPEDES.filter(func(k): return ResourceLoader.exists(str(D.entree("meshy", "modeles", k).get("fichier", ""))))
	if presents.size() < QUADRUPEDES.size():
		for nom in ["Squelettes 2 : les 10 quadrupèdes jouent leurs clips d'attaque et de mort (aucun écarté)",
				"Squelettes 2 : la mesure du corps posé suit le modèle (rehaussé de 1 m : 1 m)",
				"Squelettes 2 : mort par clip, le corps finit posé sur le sol (ours, biche : ni dessous, ni en l'air)",
				"Squelettes 2 : chute de secours sur le flanc, posée au sol (ours sans clip de mort)",
				"Correction P-162 : l'écureuil tombé finit couché, au sol, bien moins haut que debout (queue non dressée)"]:
			sauter(nom)
	else:
		var fautes: Array = []
		for k in QUADRUPEDES:
			var n: Node3D = Mo.instancier(k)
			var noms: Dictionary = n.get_meta("noms_animations", {}) if n else {}
			if n == null or Meshy.incomplets.has(k) or not noms.has("Attack") or not noms.has("Death") or not (n.get_meta("clips_ecartes", []) as Array).is_empty():
				fautes.append("%s %s écartés %s" % [k, str(noms.keys()), str(n.get_meta("clips_ecartes", []) if n else "")])
			if n:
				n.free()
		verifier("Squelettes 2 : les 10 quadrupèdes jouent leurs clips d'attaque et de mort (aucun écarté)", fautes.is_empty(), str(fautes))
		var o: Node3D = Mo.instancier("ours_brun_legendaire")
		root.add_child(o)
		await process_frame
		var m0: Transform3D = (o.get_child(0) as Node3D).transform
		var b0: float = Mo.bas_pose(o, m0)
		var b1: float = Mo.bas_pose(o, Transform3D(m0.basis, m0.origin + Vector3(0, 1, 0)))
		verifier("Squelettes 2 : la mesure du corps posé suit le modèle (rehaussé de 1 m : 1 m)", absf(b1 - b0 - 1.0) < 0.001 and absf(b0) < 0.1, "%.3f → %.3f" % [b0, b1])
		o.free()
		var ecarts: Array = []
		for k in ["ours_brun_legendaire", "biche"]:
			var n: Node3D = Mo.instancier(k)
			root.add_child(n)
			await process_frame
			var lecteur: AnimationPlayer = n.get_meta("animations")
			Mo.jouer(n, "Death")
			await _attendre_s(lecteur.get_animation(str(n.get_meta("noms_animations").Death)).length + 0.5)
			var bas: float = Mo.bas_pose(n, (n.get_child(0) as Node3D).transform)
			if absf(bas) > 0.02:
				ecarts.append("%s %.3f m" % [k, bas])
			n.free()
		verifier("Squelettes 2 : mort par clip, le corps finit posé sur le sol (ours, biche : ni dessous, ni en l'air)", ecarts.is_empty(), str(ecarts))
		var c: Node3D = Mo.instancier("ours_brun_legendaire", 0, {"sans_animations": ["Death"]})
		root.add_child(c)
		await process_frame
		Mo.jouer(c, "Death")
		await _attendre_s(0.9)
		var mc: Transform3D = (c.get_child(0) as Node3D).transform
		var bas_c: float = Mo.bas_pose(c, mc)
		# Sur le flanc : l'axe vertical du modèle couché à 85° autour de son axe avant-arrière (Z).
		var penche := rad_to_deg(mc.basis.y.angle_to(Vector3.UP))
		verifier("Squelettes 2 : chute de secours sur le flanc, posée au sol (ours sans clip de mort)",
			absf(bas_c) < 0.02 and absf(penche - 85.0) < 1.0, "bas %.3f m, penché %.1f°" % [bas_c, penche])
		c.free()
		# Correction P-162 : l'écureuil, assis dans son repos, finissait debout sur la tête, queue dressée
		# (0,59 m de haut « couché », pour 0,57 m debout). Il doit finir couché, bien moins haut que debout.
		var ec: Node3D = Mo.instancier("ecureuil_roux_legendaire", 0, {"sans_animations": ["Death"]})
		root.add_child(ec)
		await process_frame
		var debout: float = (ec.get_meta("taille") as Vector3).y
		Mo.jouer(ec, "Death")
		await _attendre_s(0.9)
		var me: Transform3D = (ec.get_child(0) as Node3D).transform
		var bas_e: float = Mo.bas_pose(ec, me)
		var haut_e: float = -Mo.bas_pose(ec, Transform3D(Basis.FLIP_Y, Vector3.ZERO) * me)
		verifier("Correction P-162 : l'écureuil tombé finit couché, au sol, bien moins haut que debout (queue non dressée)",
			absf(bas_e) < 0.02 and haut_e < 0.7 * debout, "bas %.3f m, haut %.2f m, debout %.2f m" % [bas_e, haut_e, debout])
		ec.free()
	# Lys (lys_v2) : ses clips propres, sa hauteur, l'épée dans la main droite.
	# Kael : kael_v2 (tête à 99° dans « Idle ») puis kael_v3 (buste à 24°) ont été refusés ; kael_v4 (03/12, buste
	# redressé de 28° dans chaque clip) est juste : il prend ses clips propres, droit au repos (P-147).
	# Le refus reste jugé sur un clip de repos faussé ici : le buste replié de 35°, puis la tête pliée de 90°.
	var e_l: Dictionary = D.entree("meshy", "apparences", "lys")
	var e_k: Dictionary = D.entree("meshy", "apparences", "kael")
	if not ResourceLoader.exists(str(e_l.get("fichier", ""))) or not ResourceLoader.exists(str(e_k.get("fichier", ""))):
		sauter("Squelettes 2 : Lys joue ses clips propres, à sa hauteur, l'épée dans la main droite")
		sauter("Squelettes 2 : Kael joue ses clips propres, à sa hauteur, l'épée en main, droit au repos (tête pas penchée en avant)")
		sauter("Squelettes 2 : un clip de repos qui plie le buste ou la tête est refusé (modèle d'avant gardé)")
	else:
		var p: Node3D = Pers.creer("lys")
		root.add_child(p)
		# P-248 : le repos de Lys est maintenant la garde de Sena (choix de jonathan) : hanches tournées et genoux fléchis,
		# la tête 21 cm plus bas. La taille (le contrôle d'échelle) se mesure donc en marchant, debout, et plus au repos.
		var l_lys: AnimationPlayer = Pers.animations_de(p)
		if l_lys and l_lys.has_animation("Walk"):
			l_lys.play("Walk")
		for _i in 4:
			await process_frame
		var roles_j: Array = (p.get_meta("clips_propres", {}) as Dictionary).values()
		var main := p.find_child("Attache_RightHand", true, false)
		var haut := _hauteur_en_jeu(p)
		verifier("Squelettes 2 : Lys joue ses clips propres, à sa hauteur, l'épée dans la main droite",
			["Idle", "Walk", "Run", "Attack", "Hit", "Death"].all(func(r): return r in roles_j or r in ECARTES_P245.lys) and absf(haut - float(e_l.hauteur)) < 0.2 and main != null and main.get_child_count() > 0,
			"rôles %s, %.2f m, main %s" % [str(roles_j), haut, str(main)])
		p.free()
		var clip_k := str(e_k.roles.Idle)
		var brut_k: Node = (load(str(e_k.fichier)) as PackedScene).instantiate()
		var d_k: String = Pers.defaut_squelette(brut_k, clip_k)
		brut_k.free()
		var k2: Node3D = Pers.creer("kael")
		root.add_child(k2)
		for _i in 4:
			await process_frame
		var roles_k: Array = (k2.get_meta("clips_propres", {}) as Dictionary).values() if k2 else []
		var main_k := k2.find_child("Attache_RightHand", true, false) if k2 else null
		var haut_k := _hauteur_en_jeu(k2) if k2 else 0.0
		var lk: AnimationPlayer = Pers.animations_de(k2) if k2 else null
		var mes := {}
		if lk and lk.has_animation("Idle"):
			# P-248 (relecture v43, M2) : la posture est mesurée sur tout le clip de repos (24 instants), pas à un seul
			# instant. Le défaut de P-147 était une tête basse tout le temps (29° vers l'avant) : la moyenne vers l'avant
			# reste sous 18° (kael_0512 : 14°). Un coup d'œil vers le bas est permis, pas plus de 30° (kael_0512 : 27° vers
			# 2 s). Bornes ajoutées : 30° sur le côté (26°), 15° en arrière (0°), 35° au total (30°) ; le buste reste sous 8°
			# à chaque instant (7°). Les valeurs mesurées vont au journal (ligne « MESURE »).
			lk.play("Idle")
			var sq_k: Skeleton3D = k2.find_children("*", "Skeleton3D", true, false)[0]
			var avant_k := k2.global_transform.basis.z.normalized()
			var cote_k := k2.global_transform.basis.x.normalized()
			var duree_k := lk.get_animation("Idle").length
			var somme_av := 0.0
			mes = {"buste": 0.0, "tete": 0.0, "tete_avant_max": -99.0, "tete_arriere_max": 0.0, "tete_cote_max": 0.0}
			for i in 24:
				lk.seek(duree_k * i / 24.0, true)
				await process_frame
				await process_frame
				var m_i: Dictionary = load("res://tests/outil_posture.gd").mesurer(sq_k)
				var cou_k := sq_k.global_transform * sq_k.get_bone_global_pose(sq_k.find_bone("Neck"))
				var tete_k := sq_k.global_transform * sq_k.get_bone_global_pose(sq_k.find_bone("Head"))
				var v_k := tete_k.origin - cou_k.origin
				var av := rad_to_deg(atan2(v_k.dot(avant_k), v_k.dot(Vector3.UP)))
				var co := absf(rad_to_deg(atan2(v_k.dot(cote_k), v_k.dot(Vector3.UP))))
				somme_av += av
				mes.buste = maxf(mes.buste, float(m_i.buste))
				mes.tete = maxf(mes.tete, float(m_i.tete))
				mes.tete_avant_max = maxf(mes.tete_avant_max, av)
				mes.tete_arriere_max = maxf(mes.tete_arriere_max, -av)
				mes.tete_cote_max = maxf(mes.tete_cote_max, co)
			mes["tete_avant_moyenne"] = somme_av / 24.0
			for c in mes:
				mes[c] = snappedf(float(mes[c]), 0.1)
			print("MESURE  Kael, posture sur tout le repos (%.1f s, 24 instants) : %s" % [duree_k, str(mes)])
		verifier("Squelettes 2 : Kael joue ses clips propres, à sa hauteur, l'épée en main, droit au repos (tête pas penchée en avant)",
			d_k == "" and ["Idle", "Walk", "Run", "Attack", "Hit", "Death"].all(func(r): return r in roles_k or r in ECARTES_P245.kael)
				and absf(haut_k - float(e_k.hauteur)) < 0.2 and main_k != null and main_k.get_child_count() > 0
				and float(mes.get("buste", 99.0)) < 8.0 and float(mes.get("tete_avant_moyenne", 99.0)) < 18.0
				and float(mes.get("tete_avant_max", 99.0)) < 30.0 and float(mes.get("tete_arriere_max", 99.0)) < 15.0
				and float(mes.get("tete_cote_max", 99.0)) < 30.0 and float(mes.get("tete", 99.0)) < 35.0,
			"« %s », rôles %s, %.2f m, main %s, posture %s" % [d_k, str(roles_k), haut_k, str(main_k), str(mes)])
		if k2:
			k2.free()
		var refus: Array = []
		for faute in [["Spine", 35.0, "Hips → Neck"], ["Neck", 90.0, "Neck → Head"]]:
			var fk: Node = (load(str(e_k.fichier)) as PackedScene).instantiate()
			var ap: AnimationPlayer = fk.find_children("*", "AnimationPlayer", true, false)[0]
			var nom_lib := ap.find_animation_library(ap.get_animation(clip_k))
			var lib: AnimationLibrary = ap.get_animation_library(nom_lib).duplicate()
			var anim: Animation = lib.get_animation(clip_k).duplicate()
			for i in anim.get_track_count():
				if anim.track_get_type(i) == Animation.TYPE_ROTATION_3D and anim.track_get_path(i).get_concatenated_subnames() == faute[0]:
					for c in anim.track_get_key_count(i):
						anim.track_set_key_value(i, c, (anim.track_get_key_value(i, c) as Quaternion) * Quaternion(Vector3.RIGHT, deg_to_rad(faute[1])))
			lib.add_animation(clip_k, anim)
			ap.remove_animation_library(nom_lib)
			ap.add_animation_library(nom_lib, lib)
			var d_f: String = Pers.defaut_squelette(fk, clip_k)
			if not d_f.contains(faute[2]):
				refus.append("%s plié de %d° : « %s »" % [faute[0], int(faute[1]), d_f])
			fk.free()
		verifier("Squelettes 2 : un clip de repos qui plie le buste ou la tête est refusé (modèle d'avant gardé)",
			refus.is_empty(), str(refus))
	# Les 15 soldats : 6 rôles par leurs clips ; tir à l'arc pour le chasseur et l'arbalétrier.
	var soldats: Array = (D.table("meshy", "apparences") as Dictionary).keys().filter(func(k): return str(D.entree("meshy", "apparences", k).get("fichier", "")).contains("/soldats/"))
	if soldats.size() < 15 or not soldats.all(func(k): return ResourceLoader.exists(str(D.entree("meshy", "apparences", k).fichier))):
		sauter("Squelettes 2 : les 15 soldats jouent leurs clips (6 rôles ; tir à l'arc du chasseur et de l'arbalétrier)")
	else:
		var sf: Array = []
		for k in soldats:
			var p: Node3D = Pers.creer(k)
			var roles_j: Array = (p.get_meta("clips_propres", {}) as Dictionary).values() if p else []
			var attendus := ["Idle", "Walk", "Run", "Attack", "Hit", "Death"]
			if k in ["chasseur_appeles", "arbaletrier_imperial"]:
				attendus.append("Archery_Shot")
			if not attendus.all(func(r): return r in roles_j):
				sf.append("%s %s" % [k, str(roles_j)])
			if p:
				p.free()
		verifier("Squelettes 2 : les 15 soldats jouent leurs clips (6 rôles ; tir à l'arc du chasseur et de l'arbalétrier)", soldats.size() == 15 and sf.is_empty(), str(sf))
	# Les 6 habitants : leur squelette (repos sur place « Respirez et regardez autour »), pas leur modèle fixe d'avant.
	var habitants := ["pnj_yse", "pnj_orane", "pnj_odile", "pnj_hulotte", "pnj_forgeron", "pnj_brune"]
	if not habitants.all(func(k): return ResourceLoader.exists(str(D.entree("meshy", "modeles", k).get("fichier", "")))):
		sauter("Squelettes 2 : les 6 habitants jouent leur repos par leur squelette (pas de repli)")
	else:
		var hf: Array = []
		for k in habitants:
			var n: Node3D = Mo.instancier(k)
			root.add_child(n)
			await process_frame
			var lecteur: AnimationPlayer = n.get_meta("animations") if n and n.has_meta("animations") else null
			var noms: Dictionary = n.get_meta("noms_animations", {}) if n else {}
			if lecteur == null or Meshy.incomplets.has(k) or not lecteur.is_playing() or lecteur.current_animation != str(noms.get("Idle", "?")):
				hf.append("%s %s" % [k, str(noms)])
			if n:
				n.free()
		verifier("Squelettes 2 : les 6 habitants jouent leur repos par leur squelette (pas de repli)", hf.is_empty(), str(hf))
	# P-245 (05/12) : les 4 héros refaits par jonathan (fichiers « *_0512.glb », squelette Mixamo, 20 clips chacun) :
	# chaque héros charge son nouveau fichier (pas sa ligne « repli ») et joue ses 6 rôles par ses clips propres.
	var heros_0512 := ["aren", "kael", "lys", "sena"]
	var nom_p245 := "P-245 : les 4 héros chargent leur nouveau fichier et jouent leurs 6 rôles (clip propre, ou animation commune pour une mort qui dérive)"
	if not heros_0512.all(func(h): return ResourceLoader.exists(str(D.entree("meshy", "apparences", h).get("fichier", "")))):
		sauter(nom_p245)
	else:
		var fautes_h: Array = []
		for h in heros_0512:
			var e_h: Dictionary = D.entree("meshy", "apparences", h)
			var p_h: Node3D = Pers.creer(h)
			if p_h == null:
				fautes_h.append("%s : rien" % h)
				continue
			var du_fichier := false
			for mi in p_h.find_children("*", "MeshInstance3D", true, false):
				var m_h: Mesh = (mi as MeshInstance3D).mesh
				if m_h and m_h.resource_path.contains(str(e_h.fichier).get_file()):
					du_fichier = true
			var roles_h: Array = (p_h.get_meta("clips_propres", {}) as Dictionary).values()
			var manque: Array = ["Idle", "Walk", "Run", "Attack", "Hit", "Death"].filter(func(r): return not r in roles_h)
			# Un rôle écarté (clip qui dérive) garde l'animation commune : seuls ceux de ECARTES_P245 le sont, jamais un autre.
			var lect_h: AnimationPlayer = Pers.animations_de(p_h)
			var communs_ok: bool = lect_h != null and manque.all(func(r): return Meshy.ROLES_COMMUNS[r].any(func(c): return lect_h.has_animation(c)))
			var ecartes_h: Array = p_h.get_meta("clips_ecartes", [])
			if not str(e_h.fichier).ends_with("_0512.glb") or not du_fichier or manque != ECARTES_P245[h] or ecartes_h != ECARTES_P245[h] or not communs_ok:
				fautes_h.append("%s : fichier %s, du fichier %s, rôles manquants %s, écartés %s" % [h, str(e_h.fichier).get_file(),
					str(du_fichier), str(manque), str(p_h.get_meta("clips_ecartes", []))])
			p_h.free()
		verifier(nom_p245, fautes_h.is_empty(), str(fautes_h))
	# P-248 (A-19, oui de jonathan) : Kael, Lys et Sena jouent leur propre mort (dying_backwards,
	# Fall_Dead_from_Abdominal_Injury, Electrocuted_Fall), sur place : l'os racine ne bouge plus au sol (x, z fixes),
	# le corps tombe sans glisser. Leur entrée le demande (« en_place » : Death).
	var nom_p248 := "P-248 : Kael, Lys et Sena jouent leur propre mort, sur place (le corps ne glisse plus au sol)"
	if not heros_0512.all(func(h): return ResourceLoader.exists(str(D.entree("meshy", "apparences", h).get("fichier", "")))):
		sauter(nom_p248)
	else:
		var fautes_m: Array = []
		for h in ["kael", "lys", "sena"]:
			var e_m: Dictionary = D.entree("meshy", "apparences", h)
			var p_m: Node3D = Pers.creer(h)
			if p_m == null:
				fautes_m.append("%s : rien" % h)
				continue
			var joues: Dictionary = p_m.get_meta("clips_propres", {})
			var l_m: AnimationPlayer = Pers.animations_de(p_m)
			var sq_m: Skeleton3D = p_m.find_children("*", "Skeleton3D", true, false)[0]
			var d_m: Vector2 = Meshy.derive(l_m.get_animation("Death01"), sq_m) if l_m and l_m.has_animation("Death01") else Vector2.ONE
			if not "Death" in e_m.get("en_place", []) or joues.get("Death01", "") != "Death" or d_m.length() > 0.001:
				fautes_m.append("%s : en_place %s, Death01 = %s, glissement %s" % [h, str(e_m.get("en_place", [])), str(joues.get("Death01", "commune")), str(d_m)])
			p_m.free()
		verifier(nom_p248, fautes_m.is_empty(), str(fautes_m))
	# P-248 (A-19, choix de jonathan du 05/12) : le repos de Lys est celui de Sena (« sena_0512.glb::Idle_5 », même
	# squelette) : il joue chez Lys, ses hanches recalées sur le repos de Lys (même place au sol), et il passe le contrôle de
	# posture du jeu (Personnages.defaut_squelette). Sans le fichier de Sena, Lys garde le repos commun.
	var nom_emprunt := "P-248 : Lys joue le repos de Sena (clip emprunté, même squelette), à sa place, posture droite"
	var e_ly: Dictionary = D.entree("meshy", "apparences", "lys")
	if not ResourceLoader.exists(str(e_ly.get("fichier", ""))) or not ResourceLoader.exists("res://assets/meshy/heros/sena_0512.glb"):
		sauter(nom_emprunt)
	else:
		var f_e: Array = []
		var brut_ly: Node = (load(str(e_ly.fichier)) as PackedScene).instantiate()
		var d_ly: String = Pers.defaut_squelette(brut_ly, str(e_ly.roles.Idle))
		var sq_ly: Skeleton3D = brut_ly.find_children("*", "Skeleton3D", true, false)[0]
		var a_e: Animation = Pers.clip_emprunte(str(e_ly.roles.Idle), sq_ly)
		var hanches_ok := false
		if a_e:
			for i in a_e.get_track_count():
				if a_e.track_get_type(i) == Animation.TYPE_POSITION_3D and a_e.track_get_path(i).get_concatenated_subnames() == "Hips":
					var p0: Vector3 = a_e.track_get_key_value(i, 0)
					# Place au sol (x, z) : celle du repos de Lys ; la hauteur, elle, suit la garde (genoux fléchis).
					var r0: Vector3 = sq_ly.get_bone_rest(sq_ly.find_bone("Hips")).origin
					hanches_ok = Vector2(p0.x - r0.x, p0.z - r0.z).length() < 0.06
		brut_ly.free()
		var p_ly: Node3D = Pers.creer("lys")
		var joues_ly: Dictionary = p_ly.get_meta("clips_propres", {}) if p_ly else {}
		var l_ly: AnimationPlayer = Pers.animations_de(p_ly) if p_ly else null
		if str(e_ly.roles.Idle) != "res://assets/meshy/heros/sena_0512.glb::Idle_5" or d_ly != "" or a_e == null or not hanches_ok 				or joues_ly.get("Idle", "") != "Idle" or l_ly == null or absf(l_ly.get_animation("Idle").length - a_e.length) > 0.01:
			f_e.append("rôle %s, défaut « %s », clip %s, hanches %s, joués %s" % [str(e_ly.roles.Idle), d_ly, str(a_e), str(hanches_ok), str(joues_ly)])
		if p_ly:
			p_ly.free()
		verifier(nom_emprunt, f_e.is_empty(), str(f_e))
	# P-248 (relecture v43, I1) : le bâton de Lys (1,2 m) traversait son corps à la mort. Il tombe maintenant de la main
	# (« lacher_mort ») : à plat, au sol, à côté d'elle, hors du corps qui tombe sur place ; il revient en main, à sa
	# place d'avant, quand elle est relevée.
	var nom_lacher := "P-248 : à la mort, le bâton de Lys tombe à plat au sol à côté d'elle, et revient en main quand elle est relevée"
	if not ResourceLoader.exists(str(D.entree("meshy", "apparences", "lys").get("fichier", ""))):
		sauter(nom_lacher)
	else:
		var l_p: Node3D = Pers.creer("lys")
		root.add_child(l_p)
		await process_frame
		var baton: Node3D = null
		for n in l_p.find_children("*", "Node3D", true, false):
			if str(n.get_meta("lacher_mort", "")) == "objet":
				baton = n
		var fautes_l: Array = []
		if baton == null or not baton.get_parent() is BoneAttachment3D:
			fautes_l.append("pas de bâton en main")
		else:
			var attache: Node = baton.get_parent()
			var avant_l := baton.transform
			Pers.lacher_armes(l_p)
			await create_timer(Pers.LACHER_DUREE + 0.2).timeout
			var g := baton.global_transform
			var plat := absf(g.basis.y.normalized().y)
			var haut := g.origin.y - l_p.global_position.y
			var ecart := Vector2(g.origin.x - l_p.global_position.x, g.origin.z - l_p.global_position.z).length()
			if baton.get_parent() != l_p or plat > 0.05 or absf(haut) > 0.1 or ecart < 0.5:
				fautes_l.append("lâché : parent %s, axe vertical %.2f, hauteur %.2f m, écart %.2f m" % [baton.get_parent().name, plat, haut, ecart])
			Pers.reprendre_armes(l_p)
			if baton.get_parent() != attache or not baton.transform.is_equal_approx(avant_l) or l_p.has_meta("armes_lachees"):
				fautes_l.append("repris : parent %s" % baton.get_parent().name)
		l_p.free()
		verifier(nom_lacher, fautes_l.is_empty(), str(fautes_l))
	# P-248 : le corps Meshy de Lys n'a pas de doigts (28 os) : la prise « poing » ne s'applique pas et le bâton était
	# tenu en son milieu, sa moitié basse dans la jupe. Sa « position » le remonte : la main le tient près du bas.
	var nom_prise := "P-248 : Lys tient son bâton près du bas (rien ne pend sous la main jusque dans la jupe)"
	if not ResourceLoader.exists(str(D.entree("meshy", "apparences", "lys").get("fichier", ""))):
		sauter(nom_prise)
	else:
		var b_p: Node3D = Pers.creer(Pers.apparence_combattant("lys"), false, "lys")
		root.add_child(b_p)
		await process_frame
		var pts_b := PackedVector3Array()
		var main_b := Vector3.INF
		for n in b_p.find_children("*", "Node3D", true, false):
			if str(n.get_meta("lacher_mort", "")) == "objet" and n.get_parent() is BoneAttachment3D:
				main_b = (n.get_parent() as Node3D).global_position
				for m in n.find_children("*", "MeshInstance3D", true, false):
					var mi_b := m as MeshInstance3D
					for s in mi_b.mesh.get_surface_count():
						for x in mi_b.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
							pts_b.append(mi_b.global_transform * x)
		var bas_b := INF
		var haut_b := 0.0
		if not pts_b.is_empty() and main_b != Vector3.INF:
			# Les deux bouts : le point le plus loin du centre, puis le plus loin de lui ; on garde leur distance à la main.
			var c_b := Vector3.ZERO
			for x in pts_b:
				c_b += x
			c_b /= pts_b.size()
			var b1 := pts_b[0]
			for x in pts_b:
				if x.distance_to(c_b) > b1.distance_to(c_b):
					b1 = x
			var b2 := pts_b[0]
			for x in pts_b:
				if x.distance_to(b1) > b2.distance_to(b1):
					b2 = x
			bas_b = minf(b1.distance_to(main_b), b2.distance_to(main_b))
			haut_b = maxf(b1.distance_to(main_b), b2.distance_to(main_b))
		b_p.free()
		verifier(nom_prise, bas_b < 0.3 and haut_b > 0.8, "bout près de la main %.2f m, bout loin %.2f m" % [bas_b, haut_b])
	# P-245 : si le nouveau fichier manque sur la machine (export incomplet), la ligne « repli » (le modèle d'avant) revient.
	var e_a: Dictionary = D.entree("meshy", "apparences", "aren")
	var nom_repli := "P-245 : fichier absent : la ligne « repli » (modèle d'avant) est reprise"
	if not ResourceLoader.exists(str(e_a.get("repli", {}).get("fichier", ""))):
		sauter(nom_repli)
	else:
		var essai: Dictionary = e_a.duplicate(true)
		essai["fichier"] = "res://assets/meshy/heros/absent_p245.glb"
		D.ajouter("meshy", "apparences", "essai_p245", essai)
		var vu: Dictionary = Meshy.entree("apparences", "essai_p245")
		var p_r: Node3D = Pers.creer("essai_p245")
		var du_repli := false
		if p_r:
			for mi in p_r.find_children("*", "MeshInstance3D", true, false):
				var m_r: Mesh = (mi as MeshInstance3D).mesh
				if m_r and m_r.resource_path.contains(str(e_a.repli.fichier).get_file()):
					du_repli = true
		verifier(nom_repli, str(vu.get("fichier", "")) == str(e_a.repli.fichier) and du_repli,
			"entrée %s, modèle du repli %s" % [str(vu.get("fichier", "")), str(du_repli)])
		if p_r:
			p_r.free()
		D.table("meshy", "apparences").erase("essai_p245")

func _paliers_detail(D, Mo) -> void:
	var pal: Array = Meshy.paliers({"paliers": {"3000": "res://absent_3k.glb", "10000": str(D.entree("meshy", "modeles", "maison").get("paliers", {}).get("10000", ""))}})
	verifier("Paliers : un fichier de palier absent est ignoré, les présents sont rangés du plus proche au plus loin",
		pal.all(func(p): return ResourceLoader.exists(str(p[1]))) and pal.size() <= 1, str(pal))
	var bn: Dictionary = (D.table("meshy", "paliers") as Dictionary).get("lod_bias", {})
	verifier("Paliers : biais des LOD par dossier (décor et nature plus tôt, créatures et héros à 1)",
		is_equal_approx(Meshy.biais_lod("res://assets/meshy/nature/x.glb"), float(bn.get("nature", 1.0)))
		and is_equal_approx(Meshy.biais_lod("res://assets/meshy/heros/x.glb"), float(bn.get("heros", bn.get("defaut", 1.0)))), str(bn))
	# P-209 : à toute distance, au moins un palier peut apparaître depuis l'état caché (modèle juste créé,
	# caméra posée d'un coup). Avec le fondu coupé, une marge est une hystérésis : il faut être dans la
	# tranche, marge comprise. Sans fichier Meshy : de simples nœuds suffisent.
	var niv: Array = []
	for i in 4:
		var nn := Node3D.new()
		nn.add_child(MeshInstance3D.new())
		if i > 0:
			niv[0].add_child(nn)
		niv.append(nn)
	Mo._distances_paliers(niv, [[3.0, ""], [5.0, ""], [7.0, ""]], 6.0)
	var trous: Array = []
	for k in 280:
		var dist := 0.25 + k * 0.25
		var un := false
		for nn in niv:
			var g := (nn as Node).get_child(-1) as GeometryInstance3D if nn != niv[0] else (nn as Node).get_child(0) as GeometryInstance3D
			var apres_debut: bool = g.visibility_range_begin <= 0.0 or dist >= g.visibility_range_begin + g.visibility_range_begin_margin
			var avant_fin: bool = g.visibility_range_end <= 0.0 or dist <= g.visibility_range_end - g.visibility_range_end_margin
			un = un or (apres_debut and avant_fin)
		if not un:
			trous.append(dist)
	verifier("Paliers : à toute distance un palier s'affiche, même juste créé (P-209, maison invisible vers 17 m)",
		trous.is_empty(), "sans palier à %s m" % str(trous.slice(0, 6)))
	niv[0].free()
	if not ResourceLoader.exists(str(D.entree("meshy", "modeles", "buisson").get("paliers", {}).get("3000", ""))):
		sauter("Paliers : le buisson a son palier réduit, visible seulement au-delà du modèle détaillé")
	else:
		var b: Node3D = Mo.instancier("buisson")
		var palier: Node = b.find_child("Palier1", true, false) if b else null
		var detail: Array = []
		var leger: Array = []
		for g in (b.find_children("*", "GeometryInstance3D", true, false) if b else []):
			(leger if palier and palier.is_ancestor_of(g) else detail).append(g)
		var ok: bool = palier != null and not detail.is_empty() and not leger.is_empty() 			and detail.all(func(g): return g.visibility_range_begin == 0.0 and g.visibility_range_end > 0.5) 			and leger.all(func(g): return g.visibility_range_end == 0.0 and is_equal_approx(g.visibility_range_begin, detail[0].visibility_range_end))
		verifier("Paliers : le buisson a son palier réduit, visible seulement au-delà du modèle détaillé", ok,
			"détail jusqu'à %.1f m" % (detail[0].visibility_range_end if not detail.is_empty() else -1.0))
		if b:
			b.free()
	# Plafond de 40 000 triangles (décision de jonathan) : chaque fichier Meshy cité par meshy.json.
	var trop: Array = []
	var vus := 0
	var texte := FileAccess.get_file_as_string("res://donnees/meshy.json")
	var rx := RegEx.create_from_string("res://assets/meshy/[^\"]+[.]glb")
	var chemins := {}
	for r in rx.search_all(texte):
		chemins[r.get_string()] = true
	for c in chemins.keys():
		if not ResourceLoader.exists(c):
			continue
		var n: Node = (load(c) as PackedScene).instantiate()
		var tri := 0
		for mi in n.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh:
				for s in mi.mesh.get_surface_count():
					tri += mi.mesh.surface_get_array_index_len(s) / 3
		n.free()
		vus += 1
		if tri > 40000:
			trop.append("%s : %d" % [c.get_file(), tri])
	if vus == 0:
		sauter("Paliers : aucun modèle Meshy au-dessus de 40 000 triangles")
	else:
		verifier("Paliers : aucun modèle Meshy au-dessus de 40 000 triangles (%d fichiers)" % vus, trop.is_empty(), str(trop))

