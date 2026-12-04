extends SceneTree
## Captures de la planche de style de l'étage 1 (lumière validée le 04/12, plan studio é17 à é3 ter), dans le vrai jeu :
## la place du hameau avec la forge, un coin du Bois, le bord de l'étang, la clairière sous son puits de jour,
## une rangée de modèles de l'étage à côté du héros, sous la même lumière, puis de près le pied du tronc central et
## le pied de la paroi (textures, é18). Même cadrage avant et après :
## on lance le même script sur le code de main (« avant ») et sur la branche d'un lot (« après »).
## Partie de l'EMPLACEMENT 9 d'un dossier utilisateur à part (jamais celui du joueur), comme capture_modeles_partout.gd.
## Lancer (fenêtre, modèles Meshy présents), APPDATA pointé sur un dossier dont le nom contient <bac> :
##   godot --path . -s res://tests/capture_style_etage1.gd -- --dossier=<sortie> --bac=<bac> [--depuis=<n° de vue>]
## S'arrête si user:// ne contient pas <bac>.

var P
var n := 0
var t0 := 0
var i := 0
var dossier := ""
var bac := ""
var etape := "menu"
var cam: Camera3D = null
var rangee: Node3D = null
var _place_heros := Vector3.ZERO

const HAMEAU := "res://scenes/zones/souchebrune.tscn"
const BOIS := "res://scenes/test/scene_test.tscn"
const ETANG := "res://scenes/zones/etang.tscn"
const CLAIRIERE := "res://scenes/zones/clairiere.tscn"
const POSTE := "res://scenes/zones/poste.tscn"
## [nom, zone, distance, angle caméra, objet visé (« modele:<clé> », un nom de lieu ou "" pour le centre),
##  inclinaison, décalage de la visée (x, y, z depuis l'objet)]
const VUES := [
	["hameau_forge", HAMEAU, 12.0, -0.9, "Enclume", 20.0, Vector3(-2.0, 1.2, 0)],
	["bois_coin", BOIS, 13.0, 0.5, "", 12.0, Vector3(0, 1.5, 0)],
	["etang_rive", ETANG, 16.0, 0.4, "", 18.0, Vector3(0, 0.5, 0)],
	["clairiere_puits", CLAIRIERE, 22.0, 0.3, "", 14.0, Vector3(0, 3.0, 2.0)],
	["rangee_modeles", CLAIRIERE, 7.0, 0.0, "rangee", 8.0, Vector3(0, 0.9, 0)],
	# Vues de près du tronc central (écorce, sol à son pied) et du pied de la paroi (é18) : « coeur » et « paroi »
	# visent un point calculé depuis l'étage (etages.json › coeur, paroi), pas un objet de la zone.
	["tronc_pied", POSTE, 24.0, 2.356, "coeur", 12.0, Vector3(0, 5.0, 0)],
	["paroi_pied", CLAIRIERE, 20.0, 2.896, "paroi", 14.0, Vector3(0, 3.0, 0)],
]
## La rangée : des modèles de l'étage 1 (décor, bêtes, une habitante), et le héros au milieu (« heros »).
## [clé, écart avant elle (m)]
const RANGEE := [
	["tonneau", 0.7], ["coffre", 0.55], ["torche", 0.4], ["enclume", 0.45], ["chaudron", 0.5], ["heros", 0.45],
	["pnj_pernelle", 0.5], ["rainette", 0.3], ["renard_roux", 0.45], ["blaireau", 0.45], ["sanglier", 0.65],
]


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--dossier="): dossier = a.substr(10)
		if a.begins_with("--bac="): bac = a.substr(6)
		if a.begins_with("--depuis="): i = int(a.substr(9)) - 1  # reprendre à la vue n (1 = toutes)
	DirAccess.make_dir_recursive_absolute(dossier)
	root.size = Vector2i(1280, 720)
	P = load("res://scripts/systeme/partie.gd")
	if bac == "" or not ProjectSettings.globalize_path("user://").contains(bac):
		print("STYLE : ARRÊT, user:// n'est pas le bac à sable : %s" % ProjectSettings.globalize_path("user://"))
		quit()
		return
	P.sans_sauvegarde = false
	load("res://scripts/systeme/options.gd").sans_ecriture = true
	change_scene_to_file("res://scenes/menu/menu_principal.tscn")


func _shot(nom: String) -> void:
	root.get_texture().get_image().save_png(dossier.path_join(nom + ".png"))
	print("STYLE : capture %s" % nom)


func _zone(sc, chemin: String) -> Node3D:
	if str(sc.scene_file_path) == chemin:
		return sc
	for z in sc.find_children("*", "Node3D", true, false):
		if str(z.scene_file_path) == chemin:
			return z
	return null


func _objet(zone: Node3D, debut: String) -> Node3D:
	for c in zone.find_children("*", "Node3D", true, false):
		if debut.begins_with("modele:"):
			if c.has_meta("modele") and str(c.get_meta("modele")) == debut.substr(7):
				return c
		elif str(c.name).begins_with(debut) or (c.get("se_tourne") == false and str(c.get("nom")).begins_with(debut)):
			return c
	return null


## La rangée de modèles, alignée sur l'axe X à partir de « depart », tournée vers +Z (la caméra).
## Le style de l'étage, s'il existe dans ce code (prototype), allume les torches comme dans le jeu.
func _rangee(zone: Node3D, depart: Vector3) -> float:
	var M = load("res://scripts/monde/modeles.gd")
	rangee = Node3D.new()
	rangee.name = "RangeeStyle"
	zone.add_child(rangee)
	rangee.global_position = depart
	var x := 0.0
	for r in RANGEE:
		if r[0] == "heros":
			x += float(r[1])
			_place_heros = depart + Vector3(x, 0.3, 0.0)
			x += float(r[1])
			continue
		if not M.existe(r[0]):
			print("STYLE : modèle %s absent" % r[0])
			continue
		x += float(r[1])
		var m: Node3D = M.instancier(r[0])
		if m == null:
			continue
		rangee.add_child(m)
		m.position = Vector3(x, 0.0, 0.0)
		x += float(r[1])
	var R = load("res://scripts/monde/rendu.gd")
	var noms: Array = R.get_script_method_list().map(func(f): return f.name)
	if noms.has("styliser_lumieres"):
		R.styliser_lumieres(rangee, R.style_etage("etage_1"))
	return x


## Les noms au-dessus des bêtes et des gens, la carte et l'interface : cachés, pour ne voir que le rendu du monde.
## Le grain du style (calque « GrainStyle ») reste : il fait partie du rendu.
func _sans_etiquettes() -> void:
	# La mise en page des noms les rallume à chaque passage : on les sort de ses groupes.
	for e in root.find_children("*", "Label3D", true, false):
		for g in ["etiquettes_monstres", "etiquettes_objets"]:
			if e.is_in_group(g):
				e.remove_from_group(g)
		e.visible = false
	for c in root.find_children("*", "CanvasLayer", true, false):
		if str(c.name) != "GrainStyle":
			c.visible = false


func _process(_d: float) -> bool:
	n += 1
	if n > 30000:
		print("STYLE : délai dépassé (%s)" % etape)
		quit()
		return false
	var sc = current_scene
	match etape:
		"menu":
			if n == 180:
				P.continuer(self, 9)
				etape = "arrivee"
				t0 = n
		"arrivee":
			if n - t0 == 400:
				if P.emplacement != 9:
					print("STYLE : ARRÊT, emplacement %d" % P.emplacement)
					quit()
					return false
				P.sans_rencontres = true
				P.aller(self, VUES[i][1], "")
				etape = "vues"
				t0 = n
		"vues":
			# Le compte des images ne part qu'une fois le lieu chargé : sur une machine lente (rendu logiciel
			# du cloud), le lieu arrivait après l'image 90 et la vue ne se prenait jamais.
			if sc == null or sc.get("heros") == null:
				t0 = n
				return false
			var zone := _zone(sc, VUES[i][1])
			if zone == null:
				t0 = n
				return false
			var t := n - t0
			if t == 90:
				sc.heros.bloque = true
				var quoi: String = VUES[i][4]
				var cible := zone.global_position
				var ang: float = VUES[i][3]
				var dist := float(VUES[i][2])
				var incl := deg_to_rad(float(VUES[i][5]))
				if quoi == "rangee":
					# Le héros dans la rangée (sa place « heros »), face à la caméra.
					var depart := cible + Vector3(-5.3, 0.0, 9.5)
					_rangee(zone, depart)
					sc.heros.visible = true
					sc.heros.global_position = _place_heros
					sc.heros.rotation = Vector3.ZERO
					sc.heros.regarder_vers(Vector3(0, 0, 1))  # face à la caméra (+Z)
					cible = zone.global_position + Vector3(0.4, 0.0, 9.5)  # caméra posée à un endroit sans arbre (essais du 04/12)
				elif quoi == "coeur" or quoi == "paroi":
					# Le pied du tronc, côté Poste ; ou le pied de la paroi, au bout de la clairière (8 m devant elle).
					var E = load("res://scripts/monde/etages.gd")
					var c: Dictionary = E.coeur("etage_1")
					var centre: Vector3 = c.pos if not c.is_empty() else Vector3.ZERO
					var dir := Vector3(sin(ang), 0.0, cos(ang))
					if quoi == "coeur":
						cible = sc.to_global(centre) + dir * float(c.get("rayon", 14.0))
					else:
						var vers: Vector3 = (zone.global_position - sc.to_global(centre)) * Vector3(1, 0, 1)
						cible = sc.to_global(centre) + vers.normalized() * (float(E.etage("etage_1").get("paroi", 140.0)) - 8.0)
				elif quoi != "":
					var o := _objet(zone, quoi)
					if o == null:
						print("STYLE : %s introuvable dans %s" % [quoi, VUES[i][1]])
					else:
						cible = o.global_position
				var vise: Vector3 = cible + VUES[i][6]
				if quoi != "rangee":
					# Le héros reste près (pour que le lieu reste chargé) mais caché, derrière la caméra.
					sc.heros.global_position = cible + Vector3(sin(ang), 0.0, cos(ang)) * (dist + 2.0) + Vector3(0, 0.3, 0)
					sc.heros.visible = false
				if cam == null or not is_instance_valid(cam):
					cam = Camera3D.new()
					cam.fov = 60.0
				if cam.get_parent() != sc:
					if cam.get_parent():
						cam.get_parent().remove_child(cam)
					sc.add_child(cam)
				cam.global_position = vise + Vector3(sin(ang) * cos(incl), sin(incl), cos(ang) * cos(incl)) * dist
				cam.look_at(vise)
				cam.make_current()
			if t == 300:
				_sans_etiquettes()
			if t == 330:
				_shot("%02d_%s" % [i + 1, VUES[i][0]])
				i += 1
				if i >= VUES.size():
					print("STYLE : FINI")
					quit()
				else:
					P.aller(self, VUES[i][1], "")
					t0 = n
	return false
