extends Node3D
## Zone (tronçon d'étage ou lieu), couche 1 : constantes, variables et petits outils communs (SUIVI P-47).
## Une zone est découpée en couches qui s'étendent l'une l'autre, comme l'arène et le menu Équipe :
## zone_socle → zone_decor → zone_lieux → zone_secrets → zone_ennemis → zone_reveil → zone_base (création de la zone, héros,
## caméra, sauvegarde). Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous ; les rares appels
## vers le haut passent par un « talon » vide, ici, redéfini plus haut. Les scripts des zones étendent zone_base.gd.
## Base commune à toutes les zones explorables : contrôles, ambiance, sol, héros,
## caméra, dialogues, passages vers d'autres zones et sauvegarde automatique.
## Chaque zone hérite de ce script et décrit son décor dans _construire_decor().

const EvolutionVisuel := preload("res://scripts/combat/evolution_visuel.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")
const Joueur := preload("res://scripts/joueur/joueur.gd")
const CameraSuivi := preload("res://scripts/joueur/camera_suivi.gd")
const BoiteDialogue := preload("res://scripts/systeme/boite_dialogue.gd")
const Pnj := preload("res://scripts/monde/pnj.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Pas := preload("res://scripts/monde/pas.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Etages := preload("res://scripts/monde/etages.gd")
const Sons := preload("res://scripts/systeme/sons.gd")

const Personnages := preload("res://scripts/monde/personnages.gd")
const Vie := preload("res://scripts/monde/vie.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Chasses := preload("res://scripts/systeme/chasses.gd")
const Empire := preload("res://scripts/systeme/empire.gd")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const Rendu := preload("res://scripts/monde/rendu.gd")
const Terrain := preload("res://scripts/monde/terrain.gd")
const Relief := preload("res://scripts/monde/relief.gd")
const Disposition := preload("res://scripts/monde/disposition.gd")
const Rencontres := preload("res://scripts/combat/rencontres.gd")


## Taille du terrain carré, en mètres.
var taille_terrain := 60.0
var couleur_sol := Color(0.36, 0.48, 0.30)
## Points où le héros peut apparaître, par nom. "depart" sert par défaut.
var points_arrivee := {"depart": Vector3(0.0, 1.0, 0.0)}

var heros: CharacterBody3D
static var _demarre := false

## Quand la zone est un tronçon d'un étage (carte d'un seul tenant, voir etage.gd),
## l'étage la pose dans son monde : il fournit le héros, la caméra et l'ambiance,
## et la zone ne construit que son sol, son décor et ses bords.
var etage_parent: Node = null
var id_troncon := ""
## Ouvertures dans les bords vers les tronçons voisins : [{cote, centre, largeur}].
var _ouvertures: Array = []
## Ce que la minimap dessine, rempli par les outils de décor ci-dessous (positions locales
## à la zone, ou « noeud » pour ce qui bouge) : [{type, pos, taille, rayon, couleur, noeud, texte}].
## Types : bande, bati, arbre, roche, pnj, lieu, ennemi, passage. Un mod peut en ajouter.
var carte: Array = []
## Objets posés par _poser (disposition par règles, 03/12) : {pos, rayon, nom, noeud, solide}, pour ne rien poser au travers.
var emprises: Array = []
## Portes des bâtiments posés par _batiment : {pos, avant, profondeur, modele} (sentiers vers les portes).
var portes: Array = []
## Bords collés à un voisin mais fermés quand même (ex. la palissade du Poste côté hameau).
var bords_fermes: Array = []
## Le cœur de la tour (racine maîtresse), en coordonnées de la zone ; INF s'il n'est pas là.
var coeur_local := Vector3.INF
var rayon_coeur := 0.0
## Réglages de la vie de la zone (herbes, oiseaux, bêtes, lisière…), voir vie.gd.
var vie := {}

var _versions_estompables := {}

## Taille des arbres par rapport aux personnages (1 = l'ancienne taille, pensée pour des capsules).
const ECHELLE_ARBRES := 0.7

## Ennemis dont la défaite change le décor de la zone : elle est reconstruite au retour du combat.
var rebatir_apres: Array = []

## Rayon du corps solide d'un ennemi de la carte : la moitié de la largeur de son modèle, entre 0,35 et 0,8 m.
const RAYON_CONTACT_MARGE := 0.6


## Le code complet de la zone de base, toutes couches réunies (pour les tests qui vérifient une ligne, quelle que
## soit la couche où elle est rangée depuis le découpage P-47).
const COUCHES := ["zone_socle", "zone_decor", "zone_lieux", "zone_secrets", "zone_ennemis", "zone_reveil", "zone_base"]


static func source_complete() -> String:
	var t := ""
	for c in COUCHES:
		t += FileAccess.get_file_as_string("res://scripts/monde/%s.gd" % c) + char(10)
	return t


# --- Talons : fonctions des couches du dessus appelées d'ici (corps vide, redéfinies plus haut) ---


## Talon : redéfini dans zone_base.gd.
func recharger() -> void:
	pass


## Talon : redéfini dans zone_ennemis.gd.
func _ajouter_ennemi(id: String, pos: Vector3, groupe: String, visuel: Node3D = null, rayon_contact := 1.0) -> void:
	pass


## Talon : redéfini dans zone_ennemis.gd.
func _tableau_chasse(pos: Vector3) -> void:
	pass


## Talon : redéfini dans zone_secrets.gd.
func _obstacle_element(id: String, voulu: Vector3, element: String, contenu: Dictionary) -> void:
	pass


## Talon : redéfini dans zone_secrets.gd.
func _enigme_vasques(id: String, e: Dictionary) -> void:
	pass


## Talon : redéfini dans zone_reveil.gd.
func _reveil_zone() -> void:
	pass


## Talon : redéfini dans zone_reveil.gd.
func _foyer_zone() -> void:
	pass


func zones_carte() -> Array:
	return [self]


## Terrains à dessiner, en coordonnées du monde (x, z) : [{rect, nom, couleur, charge}].
func terrains_carte() -> Array:
	var demi := taille_terrain / 2.0
	return [{"rect": Rect2(global_position.x - demi, global_position.z - demi, taille_terrain, taille_terrain),
		"nom": nom_lieu(), "couleur": couleur_sol, "charge": true}]


func nom_lieu() -> String:
	return str(Partie.NOMS_ZONES.get(scene_file_path, ""))


## Marque un bâtiment sur la minimap (rectangle, ou disque si « rond »).
func _marquer_bati(pos: Vector3, taille: Vector2, couleur: Color, rond := false) -> void:
	carte.append({"type": "bati", "pos": pos, "taille": taille, "couleur": couleur, "rond": rond})


static func _couleur_de(mat: Material) -> Color:
	if mat is ShaderMaterial:
		var c = mat.get_shader_parameter("couleur")
		if c is Color:
			return c
	elif mat is BaseMaterial3D:
		return mat.albedo_color
	return Color(0.4, 0.5, 0.4)


## Scène à sauvegarder et où revenir (après un combat, un Pacte) : l'étage si la zone
## en est un tronçon, sinon la zone elle-même.
func chemin_scene() -> String:
	return etage_parent.scene_file_path if etage_parent != null else scene_file_path


func _materiau(couleur: Color, contour := true, estompable := false) -> ShaderMaterial:
	# Seul le décor que la caméra peut estomper garde la trame par objet (tampon limité).
	var mat := ShaderMaterial.new()
	mat.shader = SHADER_TOON if estompable else Silhouettes.fixe(SHADER_TOON)
	mat.set_shader_parameter("couleur", couleur)
	if contour:
		var contour_mat := ShaderMaterial.new()
		contour_mat.shader = SHADER_CONTOUR if estompable else Silhouettes.fixe(SHADER_CONTOUR)
		Silhouettes.teinter_contour(contour_mat, couleur)
		mat.next_pass = contour_mat
	return mat


## La même matière, en version que la caméra peut estomper (pour les arbres).
func _estompable(mat: Material) -> Material:
	if not mat is ShaderMaterial:
		return mat
	if not _versions_estompables.has(mat):
		var m := (mat as ShaderMaterial).duplicate() as ShaderMaterial
		m.shader = SHADER_TOON
		if m.next_pass is ShaderMaterial:
			m.next_pass = m.next_pass.duplicate()
			m.next_pass.shader = SHADER_CONTOUR
		_versions_estompables[mat] = m
	return _versions_estompables[mat]


## Hauteur du sol en un point de la zone (coordonnées locales) : 0 sans relief.
func hauteur_locale(p: Vector3) -> float:
	var r := get_node_or_null("Relief")
	return r.hauteur_locale(p) if r else 0.0


## Vrai si ce point est sur un chemin (une « bande » de la carte), à « marge » près.
func sur_chemin(pos: Vector3, marge := 1.0) -> bool:
	for e in carte:
		if e.type == "bande" and e.has("pos"):
			var t: Vector2 = e.taille
			if absf(pos.x - e.pos.x) < t.x / 2.0 + marge and absf(pos.z - e.pos.z) < t.y / 2.0 + marge:
				return true
	return false


## Vrai si ce point est trop près du cœur de la tour pour y poser un décor.
func pres_du_coeur(pos: Vector3, marge := 3.0) -> bool:
	return coeur_local.x != INF and Vector2(pos.x - coeur_local.x, pos.z - coeur_local.z).length() < rayon_coeur + marge


## Alignement moyen de l'équipe : bon, neutre ou chaos.
func _alignement_equipe() -> String:
	var eq := Partie.equipe_active()
	if eq.is_empty():
		return "neutre"
	var t := 0
	for h in eq:
		t += Partie.jauge_alignement(str(h))
	var m := float(t) / eq.size()
	return "bon" if m >= Partie.SEUIL_ALIGNEMENT else ("chaos" if m <= -Partie.SEUIL_ALIGNEMENT else "neutre")


func _demander_choix(t: String, txt: String, opts: Array, peut_annuler := false) -> int:
	return await load("res://scripts/systeme/boite_choix.gd").demander(self, t, txt, opts, peut_annuler)


## Lance l'action d'un PNJ ou d'un lieu et rend la main au héros à la fin, même si l'action
## a retiré le lieu entre-temps (objet ramassé, pierre soulevée).
func executer_action(action: Callable, h: Node, lieu: Node) -> void:
	await action.call()
	if is_instance_valid(h) and h.is_inside_tree():
		h.bloque = false
	if is_instance_valid(lieu) and lieu.is_inside_tree():
		lieu.fin_action()


func _nom_zone() -> String:
	var sc: Script = get_script()
	return sc.resource_path.get_file().get_basename() if sc else ""


func _place_libre(voulu: Vector3, rayon := 3.0, hors_solides := false) -> Vector3:
	var demi: float = taille_terrain / 2.0 - 3.0
	for anneau in 8:
		for k in maxi(1, anneau * 6):
			var a := TAU * k / maxf(1.0, anneau * 6.0)
			var p := voulu + Vector3(cos(a), 0.0, sin(a)) * anneau * 2.0
			if absf(p.x) > demi or absf(p.z) > demi or sur_chemin(p, 1.5) or pres_du_coeur(p, 3.0):
				continue
			var libre := true
			for n in get_children():
				if n is Node3D and not n is MultiMeshInstance3D and not n is Light3D and n.name != "Sol" \
						and Vector2(n.position.x - p.x, n.position.z - p.z).length() < rayon:
					libre = false
					break
			if libre and hors_solides and _dans_un_solide(p, rayon * 0.5):
				libre = false
			if libre:
				return p
	return voulu


## Le point est-il dans l'emprise d'un objet solide de la zone (maison, étal, enclume…), à « marge » près ?
## Lit les boîtes de collision posées par _poser(…, solide = true).
func _dans_un_solide(p: Vector3, marge := 0.5) -> bool:
	for corps in get_children():
		if not corps is StaticBody3D:
			continue
		for cs in corps.get_children():
			if not cs is CollisionShape3D or not cs.shape is BoxShape3D:
				continue
			var demi: Vector3 = (cs.shape as BoxShape3D).size / 2.0
			# Le sol (et tout ce qui ne dépasse pas du sol) n'est pas un obstacle.
			if corps.position.y + cs.position.y + demi.y <= 0.05:
				continue
			var local: Vector3 = (corps.transform * cs.transform).affine_inverse() * p
			if absf(local.x) <= demi.x + marge and absf(local.z) <= demi.z + marge:
				return true
	return false


## Dit quelques lignes dans la boîte de dialogue et attend qu'on les ferme.
func _dire(nom: String, lignes: Array) -> void:
	var boite = get_tree().get_first_node_in_group("boite_dialogue")
	if boite == null or lignes.is_empty():
		return
	boite.ouvrir(nom, PackedStringArray(lignes))
	await boite.termine


## Un choix qui engage chaque Appelé de l'équipe (alignement) : delta > 0 vers Bon, < 0 vers Chaos.
func _choix_equipe(nom: String, valeur, delta: int) -> void:
	for id in Partie.equipe_active():
		Partie.choix_heros(str(id), nom, valeur, delta)


# --- Pouvoirs de terrain et énigmes des éléments (donnees/terrain.json) ---


## Comme _place_libre, mais loin aussi de tout ce qui est marqué sur la carte (eau, bâtiments, escaliers) :
## une niche ou des vasques ne doivent ni tomber dans une mare ni couper un bâtiment.
func _place_terrain(voulu: Vector3, rayon: float) -> Vector3:
	var demi: float = taille_terrain / 2.0 - rayon - 1.0
	for anneau in 12:
		for k in maxi(1, anneau * 6):
			var a := TAU * k / maxf(1.0, anneau * 6.0)
			var p := voulu + Vector3(cos(a), 0.0, sin(a)) * anneau * 2.0
			if absf(p.x) > demi or absf(p.z) > demi or sur_chemin(p, rayon * 0.6) or pres_du_coeur(p, rayon + 2.0):
				continue
			if _pres_du_bati(p, rayon):
				continue
			var libre := true
			for n in get_children():
				if n is Node3D and not n is MultiMeshInstance3D and not n is Light3D and n.name != "Sol" \
						and Vector2(n.position.x - p.x, n.position.z - p.z).length() < rayon:
					libre = false
					break
			if libre:
				return p
	return _place_libre(voulu, rayon)


func _pres_du_bati(p: Vector3, marge: float) -> bool:
	for b in carte:
		if str(b.get("type", "")) != "bati":
			continue
		var c: Vector3 = b.pos
		var t: Vector2 = b.taille / 2.0 + Vector2(marge, marge)
		if b.get("rond", false):
			if Vector2((p.x - c.x) / t.x, (p.z - c.z) / t.y).length() < 1.0:
				return true
		elif absf(p.x - c.x) < t.x and absf(p.z - c.z) < t.y:
			return true
	return false


## L'angle qui tourne l'ouverture d'une niche (son +Z) vers le centre de la zone.
func _angle_vers_centre(pos: Vector3) -> float:
	var d := -Vector3(pos.x, 0.0, pos.z)
	return atan2(d.x, d.z) if d.length() > 0.1 else 0.0
