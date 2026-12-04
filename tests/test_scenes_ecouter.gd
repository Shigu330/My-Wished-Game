extends SceneTree
## Scènes à écouter (SUIVI P-82) : au palier, tant que la scène entre deux Appelés n'a pas été vue, ils sont
## là en formes spectrales (silhouettes lumineuses) sous un titre lisible ; écouter les dissipe ; une scène
## vue ne revient pas. Et l'invite « E : parler » ne s'affiche plus en double après un changement de zone.
## Lancer : godot --headless --path . -s tests/test_scenes_ecouter.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options.

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Pnj := preload("res://scripts/monde/pnj.gd")

var echecs: PackedStringArray = []
var nb := 0
var P
var n := 0
var _zone: Node3D
var _lieu: Node3D
var _etape := 0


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
	Donnees.assurer()
	P.mode_solo = "compagnie"
	P.equipe = ["aren", "kael"]
	P.drapeaux = {"pacte_fait": true}
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "bassins_rives"
	_zone = load("res://scenes/etages/etage_2.tscn").instantiate()
	root.add_child(_zone)


func _spectres(lieu: Node3D) -> Array:
	return lieu.get_children().filter(func(c): return c.is_in_group("spectre") and c is Node3D and not c is Light3D and not c is Label3D)


func _process(_d: float) -> bool:
	n += 1
	# L'étage charge ses zones en quelques images : on attend la scène du palier (200 images au plus).
	if _etape == 0 and (not get_nodes_in_group("scene_a_ecouter").is_empty() or n > 200):
		_etape = 1
		var l: Array = get_nodes_in_group("scene_a_ecouter")
		verifier("Au palier de l'étage 2, une scène à écouter (Aren et Kael dans l'équipe)", l.size() == 1)
		# P-221 : ce test plantait parfois sur le PC (« wrong RID ») : sans affichage, le rendu factice ne supporte
		# pas les maillages créés sur un autre fil par le préchargement. Sans affichage, on ne précharge donc pas.
		if DisplayServer.get_name() == "headless":
			var M = load("res://scripts/monde/modeles.gd")
			var Pe = load("res://scripts/monde/personnages.gd")
			# Un modèle et un personnage déjà lus sont oubliés : le préchargement aurait à les relire.
			var oublies := 0
			for C in [M, Pe]:
				if not C._cache.is_empty():
					C._cache.erase(C._cache.keys()[0])
					oublies += 1
			M.prechauffer()
			Pe.prechauffer()
			verifier("Sans affichage, rien ne se précharge sur un autre fil (P-221)", M._en_attente.is_empty() and Pe._en_attente.is_empty(),
				"%d oubliés ; %d modèles, %d personnages en attente" % [oublies, M._en_attente.size(), Pe._en_attente.size()])
			M.terminer()
			Pe.terminer()
		if l.is_empty():
			print("%d tests, %d échec(s)" % [nb, echecs.size()])
			quit(1)
			return true
		_lieu = l[0]
		var sp: Array = _spectres(_lieu)
		verifier("Deux formes spectrales, une par Appelé de la scène", sp.size() == 2, str(sp.map(func(s): return s.name)))
		var geo: Array = []
		for s in sp:
			geo += s.find_children("*", "GeometryInstance3D", true, false)
		var tous := geo.all(func(g): return g.material_override is ShaderMaterial and str(g.material_override.shader.resource_path).ends_with("spectre.gdshader"))
		verifier("Elles sont lumineuses et transparentes (matériau spectral sur tout le corps)", not geo.is_empty() and tous, str(geo.size()))
		verifier("Elles se font face", sp.size() == 2 and absf(sp[0].rotation.y - sp[1].rotation.y) > 3.0)
		var t: Label3D = _lieu.get_node_or_null("TitreScene")
		verifier("Un titre lisible au-dessus : les deux noms, grand et cerné", t != null and t.text == "%s et %s" % [P.nom_heros("aren"), P.nom_heros("kael")] and t.font_size >= 40 and t.outline_size >= 12, t.text if t else "")
		verifier("Pas de second nom en petit sous le titre", float(_lieu.hauteur_nom) == 0.0)
		verifier("L'invite dit d'écouter", str(_lieu.invite).ends_with("écouter"))
		verifier("Une lueur éclaire la scène", _lieu.get_node_or_null("Lueur") is OmniLight3D)
		# À l'écart du feu de camp : son invite ne passe plus devant celle de la scène.
		var feux: Array = get_nodes_in_group("interactif").filter(func(x): return str(x.get("nom")) == "Feu de camp" and x.get_parent() == _lieu.get_parent())
		var loin := feux.all(func(f): return (f as Node3D).global_position.distance_to(_lieu.global_position) >= 3.4)
		verifier("La scène est à l'écart du feu de camp", loin, str(feux.map(func(f): return (f as Node3D).global_position.distance_to(_lieu.global_position))))
		# Deux invites qui se chevauchent : seul le plus proche du héros répond.
		var h = get_first_node_in_group("hud")
		if h and h.source and h.source.heros:
			var heros: Node3D = h.source.heros
			heros.global_position = _lieu.global_position + Vector3(0.0, 0.0, 0.8)
			_lieu._heros = heros
			for f in feux:
				f._heros = heros
			verifier("Près de la scène, c'est elle qui répond, pas le feu", _lieu.le_plus_proche() and feux.all(func(f): return not f.le_plus_proche()))
			h._actualiser_action()
			verifier("Le HUD montre « Écouter · Aren et Kael »", str(h._action_texte.text) == "Écouter · %s et %s" % [P.nom_heros("aren"), P.nom_heros("kael")], str(h._action_texte.text))
		verifier("Le HUD prend les invites : pas d'invite 3D en double", Pnj.invites_hud)
		# Écouter pour de vrai : l'action du lieu (celle que lance Interagir).
		_lieu.action.call()
		n = 0
	if _etape == 1 and n == 70:
		_etape = 2
		verifier("Écouter dissipe les formes spectrales", _spectres(_lieu).is_empty() and _lieu.get_node_or_null("TitreScene") == null)
		verifier("Le lieu reste (on peut encore lui parler)", is_instance_valid(_lieu))
		verifier("La scène est notée comme vue", P.drapeaux.get("scene_palier_etage_2", false))
		var b = get_first_node_in_group("boite_dialogue")
		verifier("La scène se joue (dialogue ouvert)", b != null and b.est_ouverte())
		if b:
			b.visible = false
			b.termine.emit()
		# Changement de zone : le nouveau HUD arrive avant que l'ancien parte.
		var z2: Node3D = load("res://scenes/etages/etage_2.tscn").instantiate()
		root.add_child(z2)
		_zone.queue_free()
		_zone = z2
	if _etape == 2 and n == 150:
		verifier("Après un changement de zone, les invites 3D restent éteintes (pas de double)", Pnj.invites_hud)
		verifier("Une scène déjà vue ne revient pas", get_nodes_in_group("scene_a_ecouter").is_empty())
		print("%d tests, %d échec(s)" % [nb, echecs.size()])
		quit(1 if echecs.size() > 0 else 0)
	return false
