extends Node
## Noms flottants du monde (SUIVI P-171, demandes de jonathan du 03/12 : « qu'on puisse savoir ce qu'on
## affronte », puis « le nom pour récoltable ou tout item cohérent du monde comme coffre, forge »).
##
## Monstres : « Loup de cendre · Niv 4 », TOUJOURS affiché, à toute distance et même derrière le décor
## (pas de coupure par la distance ni par un mur : chaque monstre du lieu chargé dans le champ de la caméra
## montre son étiquette).
## - Taille fixe à l'écran, contour sombre : lisible de près comme de loin (au-delà de LOIN, un peu plus
##   petite, jamais sous TAILLE_MIN pixels de police).
## - Couleur et marque selon l'écart avec l'équipe (Rencontres.palier_ecart, chiffres dans
##   donnees/groupes.json › rencontres › ecart_etiquette, règle au Codex) : ▲▲ bien plus fort, ▲ plus fort,
##   égal, ▼ plus faible.
## - Les niveaux sont ceux du combat qui suivrait, avec l'équipe d'aujourd'hui (Rencontres.niveaux_prevus).
##
## Objets et récoltables (coffre, enclume, feu de camp, panneau, stèle, buisson…) : même style, sans niveau
## ni couleur d'écart. Ils s'effacent au-delà de portee_objets (donnees/etiquettes.json) et derrière un mur
## ou le relief (rayon vers la caméra : le feuillage, sans collision, ne les cache pas). Un coffre vidé ou un
## récoltable pris affiche son état : « Coffre (vide) ».
##
## Mise en page, plusieurs fois par seconde, de tous les noms ensemble : chacun prend une place libre (plus
## haut ou de côté) sans couvrir un autre nom, un habitant, le héros ni l'invite d'action ; aucun nom ne sort
## de l'écran ; un nom de monstre n'est jamais retiré.
## Un seul nœud par zone (« EtiquettesMonstres ») tient la liste.

const Rencontres := preload("res://scripts/combat/rencontres.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

## Taille à l'écran (Label3D à taille fixe), un peu plus petite que les noms des habitants (0,0011).
const PIXEL := 0.0010
const TAILLE := 32
## En combat (arène, caméra plus serrée) : au moins la taille des noms des alliés (≈ 15 px), pas plus du double.
const PIXEL_COMBAT := 0.0007
## Au-delà, un nom de monstre est un peu plus petit (× REDUIT), sans descendre sous TAILLE_MIN px de police.
const LOIN := 15.0
const REDUIT := 0.8
const TAILLE_MIN := 24.0
const PERIODE := 0.15
## Opacité du nom d'un monstre caché derrière un mur ou le relief.
const PALE := 0.55
## Au-delà de ce décalage (pixels d'écran), un trait fin relie le nom au point au-dessus de la tête du monstre.
const TRAIT_PX := 20.0
const COULEURS := {
	"bien_plus_fort": Color(1.0, 0.36, 0.30),
	"plus_fort": Color(1.0, 0.66, 0.32),
	"egal": Color(0.96, 0.93, 0.84),
	"plus_faible": Color(0.62, 0.72, 0.82),
}
const MARQUES := {"bien_plus_fort": "▲▲ ", "plus_fort": "▲ ", "egal": "", "plus_faible": "▼ "}
## Couleur des noms d'objets : celle des noms des habitants, un peu plus douce.
const COULEUR_OBJET := Color(0.90, 0.88, 0.80)

## [{etiquette, nom, groupe (monstre) ou objet: true, etat: Callable (objet, rend "" ou « vide »…)}]
var _liste: Array = []
var _t := 0.0
var _niv_eq := -1
var _nb_heros := -1.0


static func _style(e: Label3D) -> void:
	e.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	e.font = load("res://scripts/systeme/charte.gd").police("titre_sc")
	e.font_size = TAILLE
	e.outline_size = 10
	e.fixed_size = true
	e.pixel_size = PIXEL
	e.outline_modulate = Color(0.06, 0.06, 0.08, 0.95)
	# Par-dessus le décor : le feuillage ne coupe plus le nom (vu aux captures du 03/12). Pour un objet, un
	# rayon vers la caméra le cache derrière un mur ou le relief (_mise_en_page).
	e.no_depth_test = true
	# Sous les noms des habitants et les marques de quête (priorité 10) : ils restent lisibles par-dessus.
	e.render_priority = 4
	e.outline_render_priority = 3


## Pose l'étiquette d'un ennemi : « cible » (le nœud qui bouge), son groupe (donnees/groupes.json), la hauteur
## du haut de sa tête. Rend l'étiquette (Label3D, enfant de la cible).
static func poser(zone: Node, cible: Node3D, id_groupe: String, hauteur: float, nom := "") -> Label3D:
	var groupe := Donnees.entree("groupes", "groupes", id_groupe)
	var e := Label3D.new()
	e.name = "NomNiveau"
	e.position.y = hauteur + 0.35
	_style(e)
	# Aucune portée : le nom et le niveau d'un monstre restent affichés à toute distance.
	e.visibility_range_end = 0.0
	e.add_to_group("etiquettes_monstres")
	cible.add_child(e)
	var g := gestionnaire(zone)
	if g:
		g._liste.append({"etiquette": e, "nom": nom if nom != "" else str(groupe.get("nom", "Ennemis")), "groupe": groupe})
		g._maj_texte(g._liste.back())
	else:
		e.text = texte(nom if nom != "" else str(groupe.get("nom", "Ennemis")), Rencontres.niveaux_prevus(groupe))
	return e


## Pose le nom d'un objet du monde ou d'un récoltable au-dessus de « cible », à « hauteur ». « etat » (facultatif)
## rend la clé d'état du moment (« vide », « pris », ou "" quand l'objet est encore plein) : le texte devient
## « Coffre (vide) » (mots d'état dans donnees/etiquettes.json). Rend l'étiquette.
static func poser_objet(zone: Node, cible: Node3D, nom: String, hauteur: float, etat := Callable()) -> Label3D:
	var e := Label3D.new()
	e.name = "NomObjet"
	e.position.y = hauteur
	_style(e)
	e.modulate = COULEUR_OBJET
	e.visibility_range_end = portee_objets()
	e.visibility_range_end_margin = 3.0
	e.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	e.add_to_group("etiquettes_objets")
	e.text = texte_objet(nom, str(etat.call()) if etat.is_valid() else "")
	cible.add_child(e)
	var g := gestionnaire(zone)
	if g:
		g._liste.append({"etiquette": e, "nom": nom, "objet": true, "etat": etat})
	return e


## Distance (m) au-delà de laquelle le nom d'un objet s'efface (donnees/etiquettes.json).
static func portee_objets() -> float:
	return float(Donnees.valeur("etiquettes", "portee_objets", 20.0))


## Nom d'un objet posé par le code (« coffre »), depuis donnees/etiquettes.json.
static func nom_objet(id: String) -> String:
	return str(Donnees.valeur("etiquettes", "noms", {}).get(id, id.capitalize()))


## « Coffre », ou « Coffre (vide) » si « etat » vaut « vide » (mot d'état des données).
static func texte_objet(nom: String, etat: String) -> String:
	if etat == "":
		return nom
	return "%s (%s)" % [nom, str(Donnees.valeur("etiquettes", "etats", {}).get(etat, etat))]


## Le gestionnaire de la zone (créé au premier appel).
static func gestionnaire(zone: Node) -> Node:
	if zone == null:
		return null
	var g := zone.get_node_or_null("EtiquettesMonstres")
	if g == null:
		g = load("res://scripts/monde/etiquettes_monstres.gd").new()
		g.name = "EtiquettesMonstres"
		zone.add_child(g)
	return g


## « Nom · Niv 4 », ou « Nom · Niv 3–5 » si le groupe mêle plusieurs niveaux.
static func texte(nom: String, niveaux: Array) -> String:
	if niveaux.is_empty():
		return nom
	var a: int = niveaux.min()
	var b: int = niveaux.max()
	return "%s · Niv %d" % [nom, a] if a == b else "%s · Niv %d–%d" % [nom, a, b]


func _process(delta: float) -> void:
	# À chaque image (léger) : un nom que le mouvement d'une bête pousse hors de l'écran y est ramené.
	if Engine.get_process_frames() != _image_bord:
		_image_bord = Engine.get_process_frames()
		_garder_dans_ecran()
	_t -= delta
	if _t > 0.0:
		return
	_t = PERIODE
	_liste = _liste.filter(func(x): return is_instance_valid(x.etiquette))
	var niv := Rencontres.niveau_equipe()
	var nb := Rencontres.nb_heros_equipe()
	if niv != _niv_eq or nb != _nb_heros:
		# L'équipe a changé (niveau gagné, héros recruté) : niveaux prévus et couleurs à refaire.
		_niv_eq = niv
		_nb_heros = nb
		for x in _liste:
			if not x.has("objet"):
				_maj_texte(x)
	for x in _liste:
		if x.has("objet") and (x.etat as Callable).is_valid():
			(x.etiquette as Label3D).text = texte_objet(x.nom, str((x.etat as Callable).call()))
	# Un seul passage de mise en page par période pour tous les gestionnaires du monde chargé.
	if Time.get_ticks_msec() - _derniere_mise_en_page >= int(PERIODE * 1000.0) - 5:
		_mise_en_page()


func _maj_texte(x: Dictionary) -> void:
	var niveaux := Rencontres.niveaux_prevus(x.groupe, _nb_heros, _niv_eq)
	var palier := Rencontres.palier_ecart(niveaux.max() if not niveaux.is_empty() else 1, _niv_eq)
	var e: Label3D = x.etiquette
	e.text = MARQUES[palier] + texte(x.nom, niveaux)
	e.modulate = COULEURS[palier]
	e.set_meta("palier", palier)


## Vrai si le nom d'un objet est à l'écran à cette distance (portée des données, avec la marge de fondu).
static func objet_affiche_a(e: Label3D, distance: float) -> bool:
	return e.visibility_range_end <= 0.0 or distance <= e.visibility_range_end + e.visibility_range_end_margin


## Mise en page de TOUS les noms du monde chargé (les lieux d'un étage ont chacun leur gestionnaire, mais un
## seul passage les range ensemble, sinon deux lieux voisins se chevauchent) : du plus proche au plus loin,
## chaque nom prend la première place libre parmi PLACES (sur place, une à quatre lignes plus haut, ou décalé
## d'un côté), en évitant les noms déjà placés, les noms des habitants, le héros et l'invite d'action ; sans
## place libre, celle qui chevauche le moins. Un nom qui sortirait de l'écran est ramené dedans. Les noms
## d'objets trop loin ou cachés par un mur sont masqués ; un nom de monstre n'est jamais retiré.
## [lignes vers le haut, décalage de côté en largeurs du nom]
const PLACES := [[0, 0.0], [1, 0.0], [2, 0.0], [0, 0.55], [0, -0.55], [1, 0.55], [1, -0.55], [3, 0.0],
	[2, 0.55], [2, -0.55], [4, 0.0], [3, 0.55], [3, -0.55], [-1, 0.0]]
static var _derniere_mise_en_page := -100000
## Les noms placés au dernier passage (pour les garder dans l'écran à chaque image, et tracer leurs traits).
static var _places: Array = []
## Calque des traits qui relient un nom décalé à son monstre.
static var _calque: CanvasLayer = null
static var _image_bord := -1


func _mise_en_page() -> void:
	_derniere_mise_en_page = Time.get_ticks_msec()
	var vue := get_viewport()
	var cam := vue.get_camera_3d() if vue else null
	if cam == null:
		return
	var ecran := Rect2(Vector2.ZERO, vue.get_visible_rect().size)
	var espace := cam.get_world_3d().direct_space_state if cam.get_world_3d() else null
	var exclus := _corps_heros()
	var actifs: Array = []
	for gr in ["etiquettes_monstres", "etiquettes_objets"]:
		for n in get_tree().get_nodes_in_group(gr):
			var e := n as Label3D
			var parent := e.get_parent() as Node3D if e else null
			if parent == null or not parent.is_visible_in_tree():
				continue
			var d := cam.global_position.distance_to(e.global_position)
			e.offset = Vector2.ZERO
			if gr == "etiquettes_objets":
				e.pixel_size = PIXEL
				var montre := objet_affiche_a(e, d) and not cam.is_position_behind(e.global_position) 						and not _cache_par_un_mur(espace, cam.global_position, e.global_position, exclus)
				e.visible = montre
				if not montre:
					continue
			else:
				e.visible = true
				# Un monstre caché derrière un mur ou le relief garde son nom, plus pâle : on voit qui est à
				# découvert et qui ne l'est pas.
				e.modulate.a = PALE if d < 80.0 and _cache_par_un_mur(espace, cam.global_position, e.global_position, exclus) else 1.0
				e.pixel_size = PIXEL * (REDUIT if d > LOIN else 1.0)
				if e.font_size * e.pixel_size / PIXEL < TAILLE_MIN:
					e.pixel_size = PIXEL * TAILLE_MIN / e.font_size
				if cam.is_position_behind(e.global_position):
					continue
			var r0 := rect_ecran(cam, e, Vector2.ZERO)
			if not ecran.grow(r0.size.x).intersects(r0):
				continue  # loin hors du champ : rien à ranger
			actifs.append([d, e, r0])
	actifs.sort_custom(func(a, b): return a[0] < b[0])
	var pris: Array = _obstacles(cam)
	for a in actifs:
		var e: Label3D = a[1]
		var r0: Rect2 = a[2]
		# Pixels d'écran par pixel de police (Label3D.offset est en pixels de police).
		var px := r0.size.y / float(e.font_size) if r0.size.y > 0.0 else 1.0
		var ligne := e.font_size * 1.15
		var meilleur := Vector2.ZERO
		var meilleur_r := r0
		var moindre := INF
		for pl in PLACES:
			var dec := Vector2(r0.size.x * float(pl[1]) / px, ligne * float(pl[0]))
			var r := Rect2(r0.position + Vector2(dec.x, -dec.y) * px, r0.size)
			r = _dans_ecran(r, ecran)
			var gene := 0.0
			for o in pris:
				var inter := (o as Rect2).intersection(r)
				gene += inter.get_area()
			if gene < moindre:
				moindre = gene
				meilleur_r = r
				meilleur = Vector2((r.position.x - r0.position.x) / px, -(r.position.y - r0.position.y) / px)
				if gene <= 0.0:
					break
		e.offset = meilleur
		pris.append(meilleur_r)
	_places = actifs.map(func(a): return a[1])


func _garder_dans_ecran() -> void:
	var vue := get_viewport()
	var cam := vue.get_camera_3d() if vue else null
	if not is_instance_valid(_calque):
		_calque = CanvasLayer.new()
		_calque.name = "TraitsEtiquettes"
		_calque.layer = -1  # sous l'interface (HUD, menus)
		var toile := Control.new()
		toile.set_anchors_preset(Control.PRESET_FULL_RECT)
		toile.mouse_filter = Control.MOUSE_FILTER_IGNORE
		toile.draw.connect(_tracer.bind(toile))
		_calque.add_child(toile)
		add_child(_calque)
	(_calque.get_child(0) as Control).queue_redraw()
	if cam == null:
		return
	var ecran := Rect2(Vector2.ZERO, vue.get_visible_rect().size)
	for x in _places:
		if not is_instance_valid(x):
			continue
		var e := x as Label3D
		if not e.is_inside_tree() or not e.is_visible_in_tree() or cam.is_position_behind(e.global_position):
			continue
		var r := rect_ecran(cam, e, e.offset)
		var r2 := _dans_ecran(r, ecran)
		if r2.position != r.position and r.size.y > 0.0:
			var px := r.size.y / float(e.font_size)
			e.offset += Vector2((r2.position.x - r.position.x) / px, -(r2.position.y - r.position.y) / px)
	# Les noms des habitants aussi (P-208, 04/12 : « …LE, MARCHANDE » coupé au bord gauche). Recalculé depuis
	# leur place à chaque image : revenu dans l'écran, le nom reprend sa place au-dessus de la tête.
	for x in get_tree().get_nodes_in_group("etiquettes_pnj"):
		var e := x as Label3D
		if e == null or not e.is_inside_tree() or e.get_viewport() != vue or not e.is_visible_in_tree() or cam.is_position_behind(e.global_position):
			continue
		var r := rect_ecran(cam, e, Vector2.ZERO)
		var r2 := _dans_ecran(r, ecran)
		var px := r.size.y / float(e.font_size)
		e.offset = Vector2.ZERO if r.size.y <= 0.0 or r2.position == r.position 			else Vector2((r2.position.x - r.position.x) / px, -(r2.position.y - r.position.y) / px)


## Le rectangle ramené dans l'écran (2 px de marge) s'il en sort.
static func _dans_ecran(r: Rect2, ecran: Rect2) -> Rect2:
	var p := r.position
	p.x = clampf(p.x, ecran.position.x + 2.0, maxf(ecran.position.x + 2.0, ecran.end.x - 2.0 - r.size.x))
	p.y = clampf(p.y, ecran.position.y + 2.0, maxf(ecran.position.y + 2.0, ecran.end.y - 2.0 - r.size.y))
	return Rect2(p, r.size)


## Vrai si un mur, le relief ou un bâtiment (corps avec collision) se trouve entre la caméra et le nom.
## Le feuillage n'a pas de collision : il ne cache pas les noms. Les personnages (héros, habitants, bêtes)
## sont ignorés : on voit un nom au-dessus d'une épaule.
func _cache_par_un_mur(espace: PhysicsDirectSpaceState3D, depuis: Vector3, vers: Vector3, exclus: Array[RID]) -> bool:
	if espace == null:
		return false
	var ex := exclus.duplicate()
	for _i in 6:
		var q := PhysicsRayQueryParameters3D.create(depuis, vers)
		q.exclude = ex
		q.collide_with_areas = false
		var r := espace.intersect_ray(q)
		if r.is_empty():
			return false
		var o = r.collider
		if o is CharacterBody3D or o is RigidBody3D or o is AnimatableBody3D or (o is Node and (o as Node).get_parent() and (o as Node).get_parent().get("se_tourne") != null):
			ex.append((o as CollisionObject3D).get_rid())
			continue
		# Le corps de l'objet lui-même (un coffre sous son nom) ne le cache pas.
		if (r.position as Vector3).distance_to(vers) < 1.2:
			return false
		return true
	return false


func _corps_heros() -> Array[RID]:
	var r: Array[RID] = []
	for h in get_tree().get_nodes_in_group("heros"):
		if h is CollisionObject3D:
			r.append((h as CollisionObject3D).get_rid())
	return r


## Les noms des habitants proches, le héros et l'invite d'action du HUD : on ne les couvre pas.
func _obstacles(cam: Camera3D) -> Array:
	var r: Array = []
	for n in get_tree().get_nodes_in_group("etiquettes_pnj"):
		var l := n as Label3D
		if l and l.is_visible_in_tree() and not cam.is_position_behind(l.global_position) \
				and cam.global_position.distance_to(l.global_position) < l.visibility_range_end + l.visibility_range_end_margin:
			r.append(rect_ecran(cam, l, l.offset))  # à sa place réelle, ramené dans l'écran au besoin (P-208)
	for h in get_tree().get_nodes_in_group("heros"):
		var h3 := h as Node3D
		if h3 and not cam.is_position_behind(h3.global_position):
			var bas := cam.unproject_position(h3.global_position)
			var haut := cam.unproject_position(h3.global_position + Vector3.UP * 1.9)
			var large := absf(bas.y - haut.y) * 0.45
			r.append(Rect2(Vector2(haut.x - large * 0.5, haut.y), Vector2(large, absf(bas.y - haut.y))))
	for c in get_tree().get_nodes_in_group("invite_action"):
		var ctl := c as Control
		if ctl and ctl.is_visible_in_tree():
			r.append(ctl.get_global_rect().grow(6.0))
	return r


## Rectangle d'un Label3D à taille fixe à l'écran (en pixels de la vue), décalé de « decalage » (pixels de
## police, comme Label3D.offset).
static func rect_ecran(cam: Camera3D, e: Label3D, decalage: Vector2) -> Rect2:
	var p := e.global_position
	# Taille fixe (Godot) : un pixel de police vaut pixel_size × profondeur de vue unités du monde.
	var d := maxf(0.1, -(cam.global_transform.affine_inverse() * p).z)
	var unite := e.pixel_size * d
	var centre := cam.unproject_position(p + cam.global_basis.y * (decalage.y * unite) + cam.global_basis.x * (decalage.x * unite))
	var sommet := cam.unproject_position(p + cam.global_basis.y * ((decalage.y + e.font_size) * unite))
	var h := maxf(0.5, absf(centre.y - sommet.y))
	var w := h * 0.52 * float(e.text.length())
	return Rect2(Vector2(centre.x - w * 0.5, centre.y - h * 0.5), Vector2(w, h))


## Vrai si le nom est poussé à plus de TRAIT_PX pixels d'écran de sa place : un trait le relie à son monstre.
static func besoin_trait(cam: Camera3D, e: Label3D) -> bool:
	var r := rect_ecran(cam, e, e.offset)
	var px := r.size.y / float(e.font_size) if r.size.y > 0.0 else 0.0
	return e.offset.length() * px >= TRAIT_PX


## Trace, pour chaque nom poussé à plus de TRAIT_PX de sa place, un trait fin du nom au point au-dessus de la tête
## de son monstre, et ce point.
static func _tracer(toile: Control) -> void:
	var cam := toile.get_viewport().get_camera_3d()
	if cam == null:
		return
	for x in _places:
		if not is_instance_valid(x):
			continue
		var e := x as Label3D
		if not e.is_inside_tree() or not e.is_visible_in_tree() or cam.is_position_behind(e.global_position):
			continue
		if not besoin_trait(cam, e):
			continue
		var r := rect_ecran(cam, e, e.offset)
		var tete := cam.unproject_position(e.global_position - Vector3.UP * 0.2)
		var bout := Vector2(clampf(tete.x, r.position.x + 4.0, r.end.x - 4.0), r.end.y if tete.y > r.end.y else r.position.y)
		var c := e.modulate
		toile.draw_line(bout, tete, Color(0.05, 0.05, 0.07, 0.8 * c.a), 3.0, true)
		toile.draw_line(bout, tete, Color(c.r, c.g, c.b, 0.9 * c.a), 1.4, true)
		toile.draw_circle(tete, 3.5, Color(0.05, 0.05, 0.07, 0.8 * c.a))
		toile.draw_circle(tete, 2.2, Color(c.r, c.g, c.b, c.a))
