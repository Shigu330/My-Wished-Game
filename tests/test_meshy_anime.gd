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
	# carte de relief à son nom (suffixe « _2 », gardé même quand Blender réordonne les images) : on le vérifie sur
	# chaque .glb, puis que chaque image extraite est réglée en compression « VRAM ».
	var glbs := _fichiers_meshy("res://assets/meshy", ".glb")
	if glbs.is_empty():
		sauter("Textures Meshy : la carte de relief de chaque modèle porte le suffixe _2  (fichiers Meshy absents)")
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
					if (sorte == "relief") != nom.ends_with("2"):
						mal_nommees.append("%s (%s : %s)" % [g.get_file(), sorte, nom])
		verifier("Textures Meshy : la carte de relief de chaque modèle porte le suffixe _2 (%d modèles)" % glbs.size(), mal_nommees.is_empty(), str(mal_nommees.slice(0, 5)))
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
	var faux := {"res://assets/meshy/heros/kael_squelette.glb": "Neck", "res://assets/meshy/heros/lys_squelette.glb": "hanches"}
	var presents: Array = faux.keys().filter(func(f): return ResourceLoader.exists(f))
	if presents.is_empty():
		sauter("Squelettes : squelette faux (cou retourné de Kael, hanches de Lys) repéré")
		sauter("Squelettes : héros au squelette faux : modèle d'avant gardé (ligne « repli »)")
	else:
		var defauts: Array = []
		for f in presents:
			var brut: Node = (load(f) as PackedScene).instantiate()
			var d: String = Pers.defaut_squelette(brut)
			if not d.contains(str(faux[f])):
				defauts.append("%s : « %s »" % [f.get_file(), d])
			brut.free()
		verifier("Squelettes : squelette faux (cou retourné de Kael, hanches de Lys) repéré", defauts.is_empty(), str(defauts))
		var k: Node3D = Pers.creer("kael")
		var fichier_k := ""
		for sk in (k.find_children("*", "Skeleton3D", true, false) if k else []):
			fichier_k = str(sk.get_bone_count())
		verifier("Squelettes : héros au squelette faux : modèle d'avant gardé (ligne « repli »)",
			k != null and not k.has_meta("clips_propres") and Pers.meshy_importe(k), "os " + fichier_k)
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
func _paliers_detail(D, Mo) -> void:
	var pal: Array = Meshy.paliers({"paliers": {"3000": "res://absent_3k.glb", "10000": str(D.entree("meshy", "modeles", "maison").get("paliers", {}).get("10000", ""))}})
	verifier("Paliers : un fichier de palier absent est ignoré, les présents sont rangés du plus proche au plus loin",
		pal.all(func(p): return ResourceLoader.exists(str(p[1]))) and pal.size() <= 1, str(pal))
	var bn: Dictionary = (D.table("meshy", "paliers") as Dictionary).get("lod_bias", {})
	verifier("Paliers : biais des LOD par dossier (décor et nature plus tôt, créatures et héros à 1)",
		is_equal_approx(Meshy.biais_lod("res://assets/meshy/nature/x.glb"), float(bn.get("nature", 1.0)))
		and is_equal_approx(Meshy.biais_lod("res://assets/meshy/heros/x.glb"), float(bn.get("heros", bn.get("defaut", 1.0)))), str(bn))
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

