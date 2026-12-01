extends SceneTree
## Captures des repères (SUIVI P-81) au hameau de Souchebrune, tout découvert : la boussole par défaut
## (quêtes et sorties seulement), puis les Options › Repères (une case Boussole et une case Carte par
## catégorie). Options en mémoire seulement.
## Lancer : godot --path . -s res://tests/capture_reperes.gd -- <dossier de sortie>
## Prend reperes_boussole, reperes_options (.png). Ne touche ni à la sauvegarde ni aux options.
const Options := preload("res://scripts/systeme/options.gd")
var n := 0
var P
var sortie := "user://"
var _zone: Node3D


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	Options.sans_ecriture = true
	Options._lu = true
	Options._valeurs = Options.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "souchebrune"
	_zone = load("res://scenes/zones/souchebrune.tscn").instantiate()
	root.add_child(_zone)


func _process(_d):
	n += 1
	if n == 20:
		var h = root.get_tree().get_first_node_in_group("hud")
		var heros: Node3D = h.source.heros
		var depart := heros.global_position
		for z in h.source.zones_carte():
			for e in z.carte:
				if e is Dictionary and e.get("type", "") in ["lieu", "passage"]:
					heros.global_position = e.noeud.global_position if e.has("noeud") and is_instance_valid(e.noeud) else z.global_position + e.get("pos", Vector3.ZERO)
					h._actualiser_reperes()
		heros.global_position = depart
	if n == 60:
		_photo("reperes_boussole")
		var couche := CanvasLayer.new()
		couche.layer = 100
		root.add_child(couche)
		var fond := PanelContainer.new()
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0.06, 0.08, 0.11, 0.97)
		st.set_content_margin_all(24)
		fond.add_theme_stylebox_override("panel", st)
		fond.set_anchors_preset(Control.PRESET_FULL_RECT)
		couche.add_child(fond)
		var defil := ScrollContainer.new()
		fond.add_child(defil)
		var pan = load("res://scripts/menu/panneau_options.gd").new()
		defil.add_child(pan)
	if n == 70:
		# On descend jusqu'aux repères.
		for c in root.find_children("*", "CheckButton", true, false):
			if c.has_meta("repere"):
				var defil: ScrollContainer = c.get_parent().get_parent().get_parent()
				defil.scroll_vertical = int(c.get_parent().position.y) - 80
				break
	if n == 80:
		_photo("reperes_options")
		print("fin des captures")
		quit()
	return false


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
