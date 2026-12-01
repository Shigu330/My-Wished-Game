extends SceneTree
## Captures de la qualité des objets et du sac (SUIVI P-70, lots 1 et 2) : le sac (sous-onglets, cases et noms
## colorés, ilvl) et le menu d'actions d'un objet, l'aperçu de l'auto-équiper (lot 3),
## l'équipement avec l'infobulle encadrée d'une pièce épique (celle que montre le survol), une boutique
## et la forge.
## Lancer : godot --path . -s res://tests/capture_qualite.gd -- <dossier de sortie>
## Prend qualite_sac, sac_menu, qualite_infobulle, auto_equiper, qualite_boutique, qualite_forge (.png). Ne touche pas à la sauvegarde.
var n := 0
var P
var m = null
var sortie := "user://"
var _zone: Node3D
var _ecran = null


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_1"] = true
	load("res://scripts/systeme/donnees.gd").assurer()
	P.argent = 900
	P.pv_manquants["aren"] = 80
	P.inventaire = {"pano_braise_bijou": 1, "remige_haute_aile": 1, "bouclier_cercle": 1, "epee_bucheronne": 1, "casque_fer": 1,
		"baume": 3, "hache_tobie": 1, "poussiere_cristal": 1}
	var V = load("res://scripts/systeme/voies.gd")
	V.etat("aren").equipement["accessoire_1"] = "anneau_seve"
	load("res://scripts/monde/zone_base.gd")._demarre = true
	P.zone = "clairiere"
	_zone = load("res://scenes/zones/clairiere.tscn").instantiate()
	root.add_child(_zone)


func _process(_d):
	n += 1
	if n == 10:
		_zone.add_child(preload("res://scripts/menu/menu_equipe.gd").new())
	if n == 20:
		for x in _zone.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		m._choisir_onglet(m.ONGLETS.find("Sac"))
	if n == 50:
		_photo("qualite_sac")
		# Le menu d'actions d'un objet (lot 2), ouvert sous sa ligne.
		for b in m._contenu.find_children("*", "Button", true, false):
			if b.has_meta("objet") and b.get_meta("objet") == "baume":
				b.grab_focus()
				m.ouvrir_actions("baume", b)
	if n == 55:
		_photo("sac_menu")
		if m._menu_sac:
			m._menu_sac.hide()
		m._choisir_onglet(m.ONGLETS.find("Équipement"))
		m._emplacement_choisi = "accessoire_1"
		m._maj_contenu()
	if n == 60:
		# L'infobulle du survol, posée à côté de la ligne de la pièce (même cadre que dans le jeu).
		for b in m._contenu.find_children("*", "Button", true, false):
			if str(b.get("bb")).contains("Croc de braise"):
				b.grab_focus()
				var pan: Control = b._make_custom_tooltip("")
				var couche := CanvasLayer.new()
				couche.layer = 120
				root.add_child(couche)
				couche.add_child(pan)
				pan.position = b.get_global_rect().position + Vector2(120, 40)
	if n == 90:
		_photo("qualite_infobulle")
		for c in root.get_children():
			if c is CanvasLayer and c.layer == 120:
				c.queue_free()
		# L'aperçu de l'auto-équiper (lot 3).
		m._emplacement_choisi = ""
		m._auto_apercu = load("res://scripts/systeme/auto_equiper.gd").proposer("aren")
		m._maj_contenu()
	if n == 100:
		_photo("auto_equiper")
		m.queue_free()
		_ecran = load("res://scripts/systeme/boutique.gd").new()
		_ecran.id_boutique = "forges" if not load("res://scripts/systeme/donnees.gd").entree("boutiques", "boutiques", "forges").is_empty() else "pernelle"
		_zone.add_child(_ecran)
	if n == 120:
		_photo("qualite_boutique")
		_ecran.queue_free()
		_ecran = load("res://scripts/systeme/forge.gd").new()
		_ecran.nom_forgeron = "Forge"
		_zone.add_child(_ecran)
	if n == 150:
		_photo("qualite_forge")
		print("fin des captures")
		quit()
	return false


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
