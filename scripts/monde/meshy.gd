extends RefCounted
## Modèles Meshy (lot de la nuit du 03/12/2026) : s'ils sont présents, ils remplacent le modèle d'une
## apparence (héros, PNJ humains : donnees/meshy.json › apparences) ou d'une entrée du catalogue
## (donnees/meshy.json › modeles, même clé que modeles.json).
##
## Les fichiers Meshy ne sont pas dans le dépôt public (licence privée du compte) : ils vivent sur le PC
## dans res://assets/meshy/ (ignoré par Git). Quand un fichier manque, rien ne change : le jeu garde
## l'ancien modèle (VRM, pack gratuit). Un mod peut retirer une ligne de meshy.json pour revenir à l'ancien.
##
## Les modèles Meshy humanoïdes ont le squelette Meshy (24 os), recalé à l'import sur le squelette
## humanoïde de Godot (assets/animations/meshy_bone_map.tres, pose A redressée) : ils jouent donc les
## mêmes animations communes que les VRM (UAL1, Quaternius). Les autres (bêtes, gardiens, décor) sont fixes.

const Donnees := preload("res://scripts/systeme/donnees.gd")

## Champs du catalogue propres à l'ancien fichier (orientation, teinte, morceaux, noms d'animations
## du pack) : ils ne valent plus pour le modèle Meshy et sont retirés de l'entrée.
const CHAMPS_DU_PACK := ["fichiers", "fichier", "rotation_x", "rotation_y", "teinte", "gris", "masquer",
	"sans_surfaces", "animations", "sans_animations", "echelle"]

## Rôles des animations (Modeles.jouer) -> animation commune, pour un modèle Meshy humanoïde.
const ROLES := {"Idle": "Idle", "Walk": "Walk", "Run": "Jog_Fwd", "Attack": "Sword_Attack",
	"Hit": "Hit_Chest", "Death": "Death01"}

## Contour noir des modèles Meshy (shader toon gardé). Coupé par défaut : leur maillage a des détails fins
## (yeux, nez, doigts) que la coque inversée du contour (2 cm) recouvre, et le visage devenait des taches
## blanches. Une entrée peut le remettre avec « contour »: true (meshy.json, ou ses « reglages »).
const CONTOUR := false

## Les textures Meshy ont déjà leur modelé et des couleurs claires : sous l'éclairage toon du jeu (face éclairée
## pleine lumière), la peau et les tissus clairs tournaient au blanc. Ce facteur sur la couleur les ramène
## au rendu du fichier (essai côte à côte du 03/12 : 0,85 rend la peau crème d'origine).
const LUMIERE := 0.85

## Tests : vrai pour faire comme si aucun fichier Meshy n'était présent.
static var desactive := false

## Créatures Meshy animées (lot 1, 03/12) : une entrée de « modeles » avec « anime »: true garde les clips de son
## fichier ; « roles » dit quel clip joue chaque rôle du jeu (Idle, Walk, Run, Attack, Hit, Death). Les rôles de
## « roles_requis » (par défaut ROLES_REQUIS) doivent exister dans le fichier : sinon le jeu garde l'ancien modèle
## (animé, du pack) et le note ici pour toute la partie.
const ROLES_REQUIS := ["Idle", "Walk", "Attack", "Death"]
static var incomplets := {}

## Squelettes (lot « squelettes 1 », 03/12) : un clip du fichier ne joue son rôle que s'il garde le corps en place.
## On mesure l'os racine (Hips, root…) dans le plan du sol, en part de la taille du squelette :
## - repos, marche, course (en boucle) : retour au point de départ (« boucle_fin ») et faible écart (« boucle_max ») ;
## - gestes (attaque, coup reçu…) : retour presque au départ (« geste_fin »), élan permis (« geste_max ») ;
## - mort : le corps peut tomber en arrière (« mort »).
## Un clip qui manque ou qui dérive est écarté : le rôle garde ce qu'il jouait avant (animation commune d'un
## héros, mouvement procédural d'une bête). Sans repos valable, le modèle entier revient à son « repli ».
const DERIVE := {"boucle_fin": 0.05, "boucle_max": 0.25, "geste_fin": 0.15, "geste_max": 0.5, "mort": 0.6}
const ROLES_BOUCLE := ["Idle", "Walk", "Run"]

## Rôle -> animations communes (UAL1) qu'un clip propre remplace sur un héros ou une apparence.
const ROLES_COMMUNS := {"Idle": ["Idle"], "Walk": ["Walk"], "Run": ["Jog_Fwd", "Sprint"],
	"Attack": ["Sword_Attack"], "Hit": ["Hit_Chest", "Hit_Head"], "Death": ["Death01"]}


## L'entrée Meshy de « cle » dans la table « table » (apparences ou modeles), ou {} si elle n'existe pas
## ou si son fichier manque sur cette machine. P-245 : si le fichier manque mais que celui de sa ligne « repli »
## (le modèle Meshy d'avant) est là, c'est cette ligne qui sert (ex. un nouveau héros oublié par un export).
static func entree(table: String, cle: String) -> Dictionary:
	if desactive or cle == "":
		return {}
	var e := Donnees.entree("meshy", table, cle)
	var f := str(e.get("fichier", ""))
	if f == "" or not ResourceLoader.exists(f):
		return _repli(e)
	return e


## Entrée du catalogue modeles.json avec le modèle Meshy à la place du fichier d'origine (si présent).
static func catalogue(nom: String, e: Dictionary) -> Dictionary:
	var m := entree("modeles", nom)
	if not m.is_empty() and incomplets.has(nom):
		# Squelette sans repos valable : son « repli » (la ligne d'avant, souvent le modèle fixe), sinon l'ancien modèle.
		m = _repli(m)
	if m.is_empty():
		return e
	var r := e.duplicate(true)
	for k in CHAMPS_DU_PACK:
		r.erase(k)
	r["fichiers"] = fichiers_variantes(m)
	r["meshy"] = true
	r["contour"] = CONTOUR
	r["teinte"] = [LUMIERE, LUMIERE, LUMIERE]
	# Les personnages du catalogue (clé « pnj_… », ou « personnage »: true) perdent leur socle (retirer_socle).
	if nom.begins_with("pnj_") or bool(m.get("personnage", false)):
		r["retirer_socle"] = true
	r.merge(m.get("reglages", {}), true)
	# Lot 2 : « anime »: false = modèle fixe (sans squelette) qui bouge quand même (scripts/monde/mouvement_fixe.gd).
	if m.has("anime") and not bool(m.anime):
		r["mouvement_fixe"] = true
	# Paliers de détail (meshy.json › paliers) : fichiers plus légers au-delà d'une distance, en tailles du modèle.
	# Les paliers sont ceux du fichier d'origine : avec des variantes, ils montreraient une autre forme au loin.
	var pal := paliers(m) if r["fichiers"] == [str(m.fichier)] else []
	if not pal.is_empty():
		r["paliers"] = pal
	var biais := biais_lod(str(m.fichier))
	if biais != 1.0:
		r["lod_bias"] = biais
	if m.get("anime", false):
		r["meshy_anime"] = true
		r["animations"] = (m.get("roles", {}) as Dictionary).duplicate()
		r["roles_requis"] = m.get("roles_requis", ROLES_REQUIS)
		r["en_place"] = m.get("en_place", [])
	return r


## Les fichiers d'une entrée (é19) : ses variantes présentes sur la machine (meshy.json › modeles › variantes,
## les remplaçants refaits), sinon son fichier d'origine. Le catalogue choisit l'une d'elles par objet posé
## (graine du lieu), comme pour les fichiers d'un pack. Une variante absente est ignorée : sans aucune variante
## sur la machine, l'ancien modèle reste, avec ses paliers.
static func fichiers_variantes(m: Dictionary) -> Array:
	var r: Array = []
	var v = m.get("variantes", [])
	if v is Array:
		for f in v:
			if not str(f) in r and ResourceLoader.exists(str(f)):
				r.append(str(f))
	return r if not r.is_empty() else [str(m.get("fichier", ""))]


## Les paliers d'une entrée, du plus détaillé au plus léger : [[distance en tailles du modèle, chemin], …].
## Seuls les fichiers présents comptent ; la distance de chaque palier (20000, 10000, 3000…) vient de
## meshy.json › paliers › distances (en plus grandes dimensions du modèle, la taille à l'écran ne dépend que d'elle).
static func paliers(m: Dictionary) -> Array:
	var fichiers = m.get("paliers", {})
	if not fichiers is Dictionary or fichiers.is_empty():
		return []
	var distances: Dictionary = (Donnees.table("meshy", "paliers") as Dictionary).get("distances", {})
	var r: Array = []
	for cle in fichiers.keys():
		var chemin := str(fichiers[cle])
		if distances.has(str(cle)) and ResourceLoader.exists(chemin):
			r.append([float(distances[str(cle)]), chemin])
	r.sort_custom(func(a, b): return a[0] < b[0])
	return r


## Biais des LOD automatiques pour un fichier (meshy.json › paliers › lod_bias, par dossier d'assets/meshy/) :
## sous 1, le modèle s'allège plus près (petits décors semés par centaines) ; 1 par défaut.
static func biais_lod(chemin: String) -> float:
	var b: Dictionary = (Donnees.table("meshy", "paliers") as Dictionary).get("lod_bias", {})
	var dossier := chemin.trim_prefix("res://assets/meshy/").get_slice("/", 0)
	return float(b.get(dossier, b.get("defaut", 1.0)))


## La ligne « repli » d'une entrée (même forme qu'une entrée), si son fichier est sur la machine ; sinon {}.
static func _repli(m: Dictionary) -> Dictionary:
	var r = m.get("repli", {})
	if not r is Dictionary or not ResourceLoader.exists(str(r.get("fichier", ""))):
		return {}
	return r


## Dérive de l'os racine d'un clip, en part de la taille du squelette : Vector2(écart à la fin, plus grand écart),
## dans le plan du sol. L'os racine est le moins profond des os qui ont une piste de position.
static func derive(anim: Animation, squelette: Skeleton3D) -> Vector2:
	var taille := _taille_squelette(squelette)
	var piste := -1
	var profondeur := 1 << 20
	for i in anim.get_track_count():
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D or anim.track_get_key_count(i) == 0:
			continue
		var os := squelette.find_bone(anim.track_get_path(i).get_concatenated_subnames())
		if os == -1:
			continue
		var p := 0
		var b := os
		while squelette.get_bone_parent(b) != -1:
			b = squelette.get_bone_parent(b)
			p += 1
		if p < profondeur:
			profondeur = p
			piste = i
	if piste == -1 or taille <= 0.0:
		return Vector2.ZERO
	var p0: Vector3 = anim.track_get_key_value(piste, 0)
	var plus := 0.0
	var fin := 0.0
	for k in anim.track_get_key_count(piste):
		var p: Vector3 = anim.track_get_key_value(piste, k)
		fin = Vector2(p.x - p0.x, p.z - p0.z).length()
		plus = maxf(plus, fin)
	return Vector2(fin, plus) / taille


## Rend un clip « sur place » : l'os racine garde sa hauteur mais plus son déplacement au sol (écart au premier
## repère retiré). Pour un clip qui recule de lui-même (réaction au coup : 1,15 m), choisi par les données
## (meshy.json › « en_place » : liste de rôles). Modifie l'animation donnée.
static func en_place(anim: Animation, squelette: Skeleton3D) -> void:
	var racine := -1
	var profondeur := 1 << 20
	for i in anim.get_track_count():
		if anim.track_get_type(i) != Animation.TYPE_POSITION_3D or anim.track_get_key_count(i) == 0:
			continue
		var os := squelette.find_bone(anim.track_get_path(i).get_concatenated_subnames())
		if os == -1:
			continue
		var p := 0
		var b := os
		while squelette.get_bone_parent(b) != -1:
			b = squelette.get_bone_parent(b)
			p += 1
		if p < profondeur:
			profondeur = p
			racine = i
	if racine == -1:
		return
	var p0: Vector3 = anim.track_get_key_value(racine, 0)
	for k in anim.track_get_key_count(racine):
		var p: Vector3 = anim.track_get_key_value(racine, k)
		anim.track_set_key_value(racine, k, Vector3(p0.x, p.y, p0.z))


## Taille d'un squelette au repos : la plus grande dimension de la boîte de ses os.
static func _taille_squelette(squelette: Skeleton3D) -> float:
	if squelette.get_bone_count() == 0:
		return 0.0
	var boite := AABB(squelette.get_bone_global_rest(0).origin, Vector3.ZERO)
	for i in squelette.get_bone_count():
		boite = boite.expand(squelette.get_bone_global_rest(i).origin)
	return maxf(boite.size.x, maxf(boite.size.y, boite.size.z))


## Le clip « nom » peut-il jouer le rôle « role » ? Il doit exister et ne pas dériver (voir DERIVE).
static func clip_valide(lecteur: AnimationPlayer, nom: String, role: String, squelette: Skeleton3D) -> bool:
	if lecteur == null or squelette == null or nom == "" or not lecteur.has_animation(nom):
		return false
	return clip_valide_anim(lecteur.get_animation(nom), role, squelette)


static func clip_valide_anim(anim: Animation, role: String, squelette: Skeleton3D) -> bool:
	var d := derive(anim, squelette)
	if role in ROLES_BOUCLE:
		return d.x <= DERIVE.boucle_fin and d.y <= DERIVE.boucle_max
	if role == "Death":
		return d.x <= DERIVE.mort and d.y <= DERIVE.mort
	return d.x <= DERIVE.geste_fin and d.y <= DERIVE.geste_max


## Lot 5a (03/12) : accessoire tenu (arme, bouclier) remplacé par son modèle Meshy (donnees/meshy.json ›
## accessoires, clé = chemin de l'ancien objet). Les « reglages » de l'entrée remplacent ceux de l'apparence
## (prise, retournement, rotation : le fichier Meshy n'a pas la même orientation que celui du pack).
## Sans fichier sur la machine, l'accessoire reste celui du pack.
static func accessoire(acc: Dictionary) -> Dictionary:
	var m := entree("accessoires", str(acc.get("objet", "")))
	if m.is_empty():
		return acc
	var r := acc.duplicate(true)
	r["objet"] = str(m.fichier)
	r["meshy"] = true
	r.merge(m.get("reglages", {}), true)
	return r


## Retire les morceaux parasites des fichiers Meshy : la sphère d'aide « Icosphere » livrée avec le squelette,
## et le lecteur d'animations du fichier (un seul clip de pose, qui masquerait les animations communes),
## sauf pour un modèle « anime » : ses clips sont ceux qu'il joue.
static func nettoyer(racine: Node, garder_animations := false) -> void:
	for n in racine.find_children("Icosphere*", "MeshInstance3D", true, false):
		n.get_parent().remove_child(n)
		n.free()
	if garder_animations:
		return
	for a in racine.find_children("*", "AnimationPlayer", true, false):
		a.get_parent().remove_child(a)
		a.free()


## Socle sous les pieds (03/12 : plaque vert foncé sous Mère Hulotte) : certaines générations Meshy livrent le
## personnage debout sur une plaque plate, fondue dans le même maillage. On la reconnaît à sa surface : des faces
## tournées vers le haut, toutes dans la tranche du bas (SOCLE_TRANCHE de la hauteur), qui couvrent plus de
## SOCLE_AIRE × hauteur². Les semelles des pieds restent bien en dessous (0,0025 au plus sur les 43 autres humains Meshy
## du 03/12, contre 0,32 pour la plaque). On retire alors toutes les faces de cette tranche : seuls les dessous
## des semelles partent avec, et ils ne se voient pas. Rend le nombre de faces retirées.
const SOCLE_TRANCHE := 0.012
const SOCLE_AIRE := 0.02
## Le calcul parcourt chaque face : on garde le résultat par maillage d'origine (les copies d'un même fichier
## partagent leurs maillages). Valeur : le maillage sans socle, ou null s'il n'y avait pas de socle.
static var _sans_socle := {}


static func retirer_socle(racine: Node3D) -> int:
	var deja := 0
	var connus := true
	for mi in racine.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh is ArrayMesh and not str(mi.name).begins_with("Icosphere"):
			if not _sans_socle.has(mi.mesh.get_instance_id()):
				connus = false
	if connus:
		for mi in racine.find_children("*", "MeshInstance3D", true, false):
			if mi.mesh is ArrayMesh and not str(mi.name).begins_with("Icosphere"):
				var r = _sans_socle[mi.mesh.get_instance_id()]
				if r != null:
					deja += mi.mesh.get_faces().size() / 3 - (r as ArrayMesh).get_faces().size() / 3
					mi.mesh = r
		return deja
	var bas := _bas(racine)
	if bas.is_empty():
		return 0
	var maillages: Array = bas.maillages
	var limite: float = bas.limite
	var h: float = bas.h
	var aire: float = bas.aire
	if aire < SOCLE_AIRE * h * h:
		for m in maillages:
			_sans_socle[m[0].mesh.get_instance_id()] = null
		return 0
	# 2) Il y a une plaque : on retire toutes les faces de la tranche du bas.
	var retirees := 0
	for m in maillages:
		var mi: MeshInstance3D = m[0]
		var t: Transform3D = m[1]
		var ancien: ArrayMesh = mi.mesh
		var neuf := ArrayMesh.new()
		for s_i in ancien.get_surface_count():
			var tab := ancien.surface_get_arrays(s_i)
			var mat := ancien.surface_get_material(s_i)
			if ancien.surface_get_primitive_type(s_i) == Mesh.PRIMITIVE_TRIANGLES and tab[Mesh.ARRAY_INDEX] != null:
				var v: PackedVector3Array = tab[Mesh.ARRAY_VERTEX]
				var ind: PackedInt32Array = tab[Mesh.ARRAY_INDEX]
				var garde := PackedInt32Array()
				for k in range(0, ind.size() - 2, 3):
					if (t * v[ind[k]]).y <= limite and (t * v[ind[k + 1]]).y <= limite and (t * v[ind[k + 2]]).y <= limite:
						retirees += 1
						continue
					garde.append(ind[k])
					garde.append(ind[k + 1])
					garde.append(ind[k + 2])
				tab[Mesh.ARRAY_INDEX] = garde
			neuf.add_surface_from_arrays(ancien.surface_get_primitive_type(s_i), tab, [], {}, ancien.surface_get_format(s_i) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			neuf.surface_set_material(neuf.get_surface_count() - 1, mat)
		_sans_socle[ancien.get_instance_id()] = neuf
		mi.mesh = neuf
	return retirees


## Surface relative (÷ hauteur²) des faces tournées vers le haut dans la tranche du bas : 0,32 avec une plaque,
## 0,0025 au plus pour de simples pieds (voir retirer_socle).
static func aire_socle(racine: Node3D) -> float:
	var bas := _bas(racine)
	return 0.0 if bas.is_empty() else float(bas.aire) / (float(bas.h) * float(bas.h))


static func _bas(racine: Node3D) -> Dictionary:
	var maillages: Array = []
	var ymin := INF
	var ymax := -INF
	for mi in racine.find_children("*", "MeshInstance3D", true, false):
		if not (mi.mesh is ArrayMesh) or str(mi.name).begins_with("Icosphere"):
			continue
		var t := _vers_racine(racine, mi)
		maillages.append([mi, t])
		var b: AABB = t * mi.mesh.get_aabb()
		ymin = minf(ymin, b.position.y)
		ymax = maxf(ymax, b.end.y)
	var h := ymax - ymin
	if maillages.is_empty() or h <= 0.01:
		return {}
	var limite := ymin + SOCLE_TRANCHE * h
	# 1) Surface des faces du haut dans la tranche du bas, tous maillages confondus.
	var aire := 0.0
	for m in maillages:
		var mesh: ArrayMesh = m[0].mesh
		var t: Transform3D = m[1]
		for s_i in mesh.get_surface_count():
			if mesh.surface_get_primitive_type(s_i) != Mesh.PRIMITIVE_TRIANGLES:
				continue
			var tab := mesh.surface_get_arrays(s_i)
			var v: PackedVector3Array = tab[Mesh.ARRAY_VERTEX]
			var ind: PackedInt32Array = tab[Mesh.ARRAY_INDEX] if tab[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
			var nb := ind.size() if not ind.is_empty() else v.size()
			for k in range(0, nb - 2, 3):
				var a := t * v[ind[k] if not ind.is_empty() else k]
				var b := t * v[ind[k + 1] if not ind.is_empty() else k + 1]
				var c := t * v[ind[k + 2] if not ind.is_empty() else k + 2]
				if a.y > limite or b.y > limite or c.y > limite:
					continue
				var n := (b - a).cross(c - a)
				# Godot : faces avant dans le sens horaire, la normale extérieure est -n.
				if -n.normalized().y > 0.7:
					aire += n.length() * 0.5
	return {"maillages": maillages, "limite": limite, "h": h, "aire": aire}


static func _vers_racine(racine: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var x: Node = n
	while x != null and x != racine:
		if x is Node3D:
			t = (x as Node3D).transform * t
		x = x.get_parent()
	return t


## Animations communes pour un modèle Meshy humanoïde chargé par le catalogue, avec ses rôles
## (Idle, Walk…). Rend l'AnimationPlayer, ou null si le squelette n'est pas humanoïde.
static func animer(modele: Node3D) -> AnimationPlayer:
	if modele.find_children("*", "Skeleton3D", true, false).is_empty():
		return null  # modèle fixe (bête, serpent, arbre…)
	var Personnages = load("res://scripts/monde/personnages.gd")
	var lecteur: AnimationPlayer = Personnages.brancher_animations(modele)
	if lecteur == null:
		return null
	var noms := {}
	for role in ROLES:
		if lecteur.has_animation(ROLES[role]):
			noms[role] = ROLES[role]
	modele.set_meta("noms_animations", noms)
	if modele.get_parent():
		modele.get_parent().set_meta("noms_animations", noms)
	return lecteur
