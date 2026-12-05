## Tests de l'apparence des héros (apparences.json › personnalisation, choix gardés dans la sauvegarde) ; depuis P-222, plus d'onglet Apparence au menu Équipe.
## Lancer : godot --headless --path . -s tests/test_apparence.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## Ne touche ni à la sauvegarde ni aux options (Partie.sans_sauvegarde = true).
## Les 4 tests sur le vrai modèle (.vrm) sont « SAUTÉS » s'il manque (copie sans Git LFS) :
## comptés à part, jamais réussis (voir tests/lancer_tests.gd).
extends SceneTree

var D; var P; var Pe
var ok := 0
var sautes := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	D = load("res://scripts/systeme/donnees.gd")
	P = load("res://scripts/systeme/partie.gd")
	Pe = load("res://scripts/monde/personnages.gd")
	P.sans_sauvegarde = true
	# Teinture des VRM : sans les modèles Meshy du PC (non teintables), comme sur GitHub.
	load("res://scripts/monde/meshy.gd").desactive = true
	load("res://scripts/combat/elements.gd").charger()
	D.assurer()
	P.reinitialiser()
	_donnees()
	_choix()
	_accessoires()
	_texture()
	_modele()
	await _menu()
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s), %d sauté(s)." % [ok, echecs.size(), sautes])
	for e in echecs:
		print("  ÉCHEC : ", e)
	quit(1 if echecs.size() > 0 else 0)


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append("%s %s" % [nom, detail])
		print("ÉCHEC  ", nom, " ", detail)


## Chaque partie renvoie à une palette qui existe, chaque couleur se lit, les ids sont uniques.
func _donnees() -> void:
	var r: Dictionary = Pe.regles_personnalisation()
	var parties: Dictionary = r.get("parties", {})
	var palettes: Dictionary = r.get("palettes", {})
	verifier("Parties de l'apparence décrites", parties.size() >= 6, str(parties.keys()))
	var fautes: PackedStringArray = []
	for p in parties:
		var def: Dictionary = parties[p]
		if not bool(def.get("interrupteur", false)) and not palettes.has(str(def.get("palette", ""))):
			fautes.append("%s : palette %s" % [p, def.get("palette", "")])
	for nom in palettes:
		var vus := {}
		for c in palettes[nom]:
			if str(c.get("id", "")) == "" or vus.has(c.id) or not Color.html_is_valid(str(c.get("couleur", ""))) or str(c.get("nom", "")) == "":
				fautes.append("%s : %s" % [nom, str(c)])
			vus[c.get("id", "")] = true
	verifier("Palettes complètes (id unique, nom, couleur lisible)", fautes.is_empty(), ", ".join(fautes))
	for h in ["aren", "kael", "lys", "sena"]:
		var liste: Array = Pe.parties_personnalisables(Pe.apparence_combattant(h))
		verifier("%s : cheveux, yeux et haut personnalisables" % h, "cheveux" in liste and "yeux" in liste and "haut" in liste, str(liste))
	verifier("Seul Kael a une capeline à teindre", "cape" in Pe.parties_personnalisables("kael") and not "cape" in Pe.parties_personnalisables("aren"))


func _choix() -> void:
	verifier("D'origine sans choix", Pe.couleur_choisie("lys", "cheveux") == "" and P.apparence_heros("lys").is_empty())
	P.changer_apparence("lys", "cheveux", "blanc")
	verifier("Cheveux blancs choisis", Pe.couleur_choisie("lys", "cheveux") == "#ECEBE6", Pe.couleur_choisie("lys", "cheveux"))
	P.changer_apparence("lys", "cheveux", "inconnue")
	verifier("Une couleur inconnue (mod retiré) rend la couleur d'origine", Pe.couleur_choisie("lys", "cheveux") == "")
	P.changer_apparence("lys", "cheveux", "")
	verifier("« D'origine » efface le choix", P.apparence_heros("lys").is_empty() and not P.etat_heros("lys").has("apparence"))
	P.changer_apparence("lys", "casque", false)
	verifier("Casque caché", P.apparence_heros("lys").get("casque", true) == false)
	P.changer_apparence("lys", "casque", true)
	verifier("Casque de nouveau visible : rien n'est gardé", P.apparence_heros("lys").is_empty())
	# Aller-retour de sauvegarde (Partie.heros est écrit tel quel).
	P.changer_apparence("sena", "haut", "ocre")
	P.changer_apparence("sena", "casque", false)
	var relu: Dictionary = JSON.parse_string(JSON.stringify({"heros": P.heros}))
	P.heros = relu.heros
	verifier("Sauvegarde : couleur relue", Pe.couleur_choisie("sena", "haut") == "#C49A4C")
	verifier("Sauvegarde : casque caché relu", P.apparence_heros("sena").get("casque", true) == false)
	P.reinitialiser()
	verifier("Nouvelle partie : apparence d'origine", P.apparence_heros("sena").is_empty())


func _accessoires() -> void:
	var cape: Array = D.entree("apparences", "apparences", "kael").get("accessoires", [])
	var avant := str(cape.filter(func(a): return str(a.get("nom", "")) == "Capeline")[0].couleur)
	P.changer_apparence("kael", "cape", "nuit")
	var apres: Array = Pe.accessoires_personnalises(cape, "kael")
	var capeline: Dictionary = apres.filter(func(a): return str(a.get("nom", "")) == "Capeline")[0]
	var epaule: Dictionary = apres.filter(func(a): return str(a.get("nom", "")) == "Épaule de la capeline")[0]
	verifier("Capeline teinte en bleu nuit", str(capeline.couleur) == "#34405E", str(capeline.couleur))
	verifier("L'épaule de la capeline suit", str(epaule.couleur) == "#34405E")
	verifier("Les données d'origine ne changent pas", str(cape.filter(func(a): return str(a.get("nom", "")) == "Capeline")[0].couleur) == avant)
	var sabre: Dictionary = apres.filter(func(a): return str(a.get("nom", "")) == "Sabre")[0]
	verifier("Le sabre garde sa couleur", str(sabre.couleur) == "#C9C6C0")
	var casque: Array = D.valeur("apparences", "equipement_visible", {}).get("tete_lourde", [])
	var avec := cape + casque
	verifier("Casque visible par défaut", Pe.accessoires_personnalises(avec, "kael").size() == avec.size())
	P.changer_apparence("kael", "casque", false)
	var sans: Array = Pe.accessoires_personnalises(avec, "kael")
	verifier("Casque caché : ses pièces ne sont pas dessinées", sans.size() == cape.size() and sans.filter(func(a): return str(a.get("nom", "")) == "Casque").is_empty())
	verifier("Sans héros (PNJ, soldat) : rien ne change", Pe.accessoires_personnalises(avec, "") == avec)
	P.reinitialiser()
	# Rangement dans le dos des corps Meshy : posé contre le dos mesuré, quelle que soit la carrure.
	var mince := PackedVector3Array([Vector3(0, 1.3, -0.1), Vector3(0.05, 1.35, -0.12), Vector3(0.4, 1.3, -0.3), Vector3(0, 0.6, -0.4)])
	var large := PackedVector3Array([Vector3(0, 1.3, -0.2), Vector3(-0.05, 1.25, -0.22)])
	verifier("Dos mesuré : bras et jambes à l'écart ignorés", is_equal_approx(float(Pe.surface_dos(mince, Vector3(0, 1.3, -0.3), 0.12)), -0.12))
	verifier("Dos mesuré : un corps plus épais recule l'objet", is_equal_approx(float(Pe.surface_dos(large, Vector3(0, 1.3, -0.3), 0.12)), -0.22))
	verifier("Dos mesuré : rien derrière le point, pas de changement", Pe.surface_dos(large, Vector3(0, 2.0, -0.3), 0.12) == null)
	var gabarit_bouclier: Array = D.valeur("apparences", "equipement_visible", {}).get("main_gauche_bouclier", [])
	verifier("Le bouclier a sa place dans le dos des corps Meshy", gabarit_bouclier[0].get("repos_meshy", {}).get("os", "") == "UpperChest")


## La texture grise garde ses détails et éclaircit ses parties claires.
func _texture() -> void:
	var img := Image.create(32, 32, false, Image.FORMAT_RGBA8)
	for y in 32:
		for x in 32:
			img.set_pixel(x, y, Color(0.45, 0.25, 0.12) if x < 24 else Color(0.18, 0.1, 0.05))
	var gris: Texture2D = Pe.texture_grise(ImageTexture.create_from_image(img))
	var g := gris.get_image()
	if g.is_compressed():
		g.decompress()
	var clair := g.get_pixel(4, 4)
	var sombre := g.get_pixel(28, 4)
	verifier("Texture grise : plus de couleur", absf(clair.r - clair.g) < 0.02 and absf(clair.g - clair.b) < 0.02, str(clair))
	verifier("Texture grise : parties claires presque blanches", clair.r > 0.8, str(clair))
	verifier("Texture grise : les détails sombres restent sombres", sombre.r < clair.r * 0.6, "%s / %s" % [sombre, clair])


## Sur le vrai modèle : les matériaux des cheveux sont teints, la peau ne bouge pas.
func _modele() -> void:
	if not ResourceLoader.exists("res://assets/personnages/lys.vrm") or load("res://assets/personnages/lys.vrm") == null:
		for nom in ["Cheveux : couleur blanche posée (1)", "Cheveux : couleur blanche posée (2)",
				"Les deux matériaux de cheveux sont teints", "La peau n'est pas teinte"]:
			sautes += 1
			print("SAUTÉ  %s  (modèle .vrm absent : Git LFS)" % nom)
		return
	P.changer_apparence("lys", "cheveux", "blanc")
	var m: Node3D = Pe.creer(Pe.apparence_combattant("lys"), true, "lys")
	var teints := 0
	var peau_teinte := false
	for mi in m.find_children("*", "MeshInstance3D", true, false):
		for i in mi.mesh.get_surface_count():
			var o = mi.get_surface_override_material(i)
			var nom := str(mi.mesh.surface_get_material(i).resource_name) if mi.mesh.surface_get_material(i) else ""
			if o != null and "_HAIR" in nom:
				teints += 1
				verifier("Cheveux : couleur blanche posée", (o.get_shader_parameter("_Color") as Color).is_equal_approx(Color("#ECEBE6")))
			if o != null and "SKIN" in nom:
				peau_teinte = true
	verifier("Les deux matériaux de cheveux sont teints", teints == 2, str(teints))
	verifier("La peau n'est pas teinte", not peau_teinte)
	m.free()
	P.reinitialiser()


## P-222 (décision de jonathan du 05/12) : le menu Équipe n'a plus d'onglet Apparence (les modèles des héros ne
## montraient pas ces choix). Remplace les 6 tests de l'onglet (pastilles, clic, casque, héros refait à la fermeture) :
## l'onglet n'existe plus, la navigation le saute, le nom se change toujours (E-3), et une partie qui a d'anciens
## choix d'apparence se relit et s'ouvre sans erreur, sans rien perdre.
func _menu() -> void:
	var capteur := CapteurErreurs.new()
	OS.add_logger(capteur)
	P.reinitialiser()
	P.equipe = ["kael"]
	# Une partie d'avant P-222 : des couleurs choisies, un nom donné, de l'argent ; écrite puis relue comme une sauvegarde.
	for partie in {"cheveux": "noir", "haut": "sapin"}:
		P.changer_apparence("kael", partie, {"cheveux": "noir", "haut": "sapin"}[partie])
	P.renommer_heros("kael", "Tison")
	P.argent = 123
	var ancienne: Dictionary = JSON.parse_string(JSON.stringify({"version_format": P.VERSION_FORMAT, "zone": "", "equipe": ["kael"],
		"argent": P.argent, "heros": P.heros}))
	P.reinitialiser()
	capteur.erreurs = 0
	P.appliquer(ancienne)
	verifier("Ancienne sauvegarde avec des choix d'apparence : relue sans erreur, rien de perdu (nom, argent, choix gardés)",
		capteur.erreurs == 0 and P.nom_heros("kael") == "Tison" and P.argent == 123 and P.apparence_heros("kael").get("cheveux", "") == "noir",
		"%d erreur(s), nom %s, argent %d, choix %s" % [capteur.erreurs, P.nom_heros("kael"), P.argent, str(P.apparence_heros("kael"))])
	var racine := Node.new()
	root.add_child(racine)
	var menu = load("res://scripts/menu/menu_equipe.gd").new()
	# Un raccourci d'avant (onglet de départ « Apparence ») ouvre la fiche sur Statistiques.
	menu.onglet_depart = "Apparence"
	racine.add_child(menu)
	await process_frame
	verifier("Menu : plus d'onglet Apparence (barre, fiche d'un héros, fiche d'une créature)",
		not "Apparence" in menu.ONGLETS and not "Apparence" in menu.FICHE_HEROS and not "Apparence" in menu.FICHE_CREATURE)
	var boutons: Array = menu._onglets.get_children().filter(func(b): return b is Button and b.text == "Apparence")
	verifier("Menu : aucun bouton « Apparence » dans la barre des onglets", boutons.is_empty(), str(boutons.size()))
	verifier("Menu : ouvert sur l'ancien onglet « Apparence », il s'ouvre sur Statistiques", menu.ONGLETS[menu._onglet] == "Statistiques",
		menu.ONGLETS[menu._onglet])
	verifier("Menu : la fiche d'un héros qui a d'anciens choix d'apparence s'ouvre sans erreur", capteur.erreurs == 0, "%d erreur(s)" % capteur.erreurs)
	# Tab (action « carte ») : de Pacte, le dernier onglet de la fiche d'un héros, on passe à Réserve.
	menu._choisir_onglet(menu.ONGLETS.find("Pacte"))
	await process_frame
	var tab := InputEventAction.new()
	tab.action = "carte"
	tab.pressed = true
	menu._unhandled_input(tab)
	await process_frame
	verifier("Menu : Tab depuis Pacte passe à Réserve", menu.ONGLETS[menu._onglet] == "Réserve", menu.ONGLETS[menu._onglet])
	# Un tour complet au Tab, depuis Statistiques : chaque onglet d'un héros une fois, jamais Apparence.
	menu._choisir_onglet(0)
	await process_frame
	var vus: Array = [menu.ONGLETS[menu._onglet]]
	for k in menu.ONGLETS.size():
		# Un appui par image, comme au clavier.
		menu._unhandled_input(tab)
		await process_frame
		if menu.ONGLETS[menu._onglet] == "Statistiques":
			break
		vus.append(menu.ONGLETS[menu._onglet])
	verifier("Menu : un tour au Tab passe par chaque onglet d'un héros, sans Apparence", vus == menu.FICHE_HEROS + menu.GROUPE, str(vus))
	# Renommer marche toujours (E-3) : le nom donné par la fiche du héros est gardé.
	menu._renommer(menu._entree(), "Braise")
	await process_frame
	verifier("Menu : renommer un héros marche toujours (E-3)", P.nom_heros("kael") == "Braise", P.nom_heros("kael"))
	verifier("Menu : rien n'a produit d'erreur (onglets, Tab, renommer)", capteur.erreurs == 0, "%d erreur(s)" % capteur.erreurs)
	OS.remove_logger(capteur)
	paused = false
	racine.queue_free()
	await process_frame


## Compte les erreurs du moteur (P-222). Un fichier absent ou illisible (modèle .vrm du portrait 3D, sans Git LFS sur
## la vérification GitHub) n'est pas une erreur du menu : les erreurs du chargement des fichiers (« core/io/ ») ne
## comptent pas, comme les tests du vrai modèle sont sautés.
class CapteurErreurs extends Logger:
	var erreurs := 0

	func _log_error(_fonction: String, fichier: String, _ligne: int, code: String, raison: String, _editeur: bool, _type: int, _piles: Array[ScriptBacktrace]) -> void:
		if fichier.begins_with("core/io/") or code.contains("Failed loading resource") or raison.contains("Failed loading resource"):
			return
		erreurs += 1

	func _log_message(_message: String, _erreur: bool) -> void:
		pass
