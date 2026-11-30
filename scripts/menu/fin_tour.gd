extends Node3D
## La fin de la tour : la Porte s'ouvre sur le Dehors. La tour est enterrée : on remonte par son
## sommet, qui affleure dans une plaine de cendre sous un ciel gris déchiré de bleu. Au loin, les
## sommets d'autres tours enterrées percent la cendre, presque tous éteints.
## Pages : la fin de la tour (selon le sort des sept gardiens), les épilogues personnels,
## l'accroche du Dehors, puis le bilan de la partie.

const Partie := preload("res://scripts/systeme/partie.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const MENU := "res://scenes/menu/menu_principal.tscn"
const PORTE := "res://scenes/zones/faite_porte.tscn"

const FINS := {
	"aube": ["L'Aube", [
		"La Porte s'ouvre en grand, et elle ne se referme pas.",
		"Les Aubrins sortent derrière toi : les gens de Souchebrune, les Mareux, les Cavés, les Forgerons, les derniers Veilleurs, les Faîtiers. Un peuple qui ne se connaissait plus, et qui marche ensemble.",
		"Les gardiens libérés les accompagnent, endormis dans leurs graines, leurs plumes, leurs étincelles. La promesse des bâtisseurs est tenue : la tour a osé regarder dehors.",
	]],
	"refuge": ["Le Refuge", [
		"La Porte s'ouvre, juste assez pour laisser passer les Appelés. Puis elle se referme derrière eux, doucement.",
		"La tour reste ce qu'elle a toujours été : un refuge fort, bien gardé, où les gardiens honorés veillent sur chaque étage.",
		"Dans ta poche, les fragments de sceau. Ils te permettront de rentrer. Le Dehors devra venir à toi.",
	]],
	"couronne": ["La Couronne de cendre", [
		"La Porte s'ouvre sur ton ordre. Derrière toi, la tour s'éteint étage après étage : tu as bu son cœur.",
		"Le peuple te suit par peur, ou reste en arrière pour te maudire. Personne ne te regarde dans les yeux.",
		"Les Appelés sont devenus ce que l'Empire craignait : une arme vivante. Et l'Empire, justement, voudrait te parler.",
	]],
	"treve": ["La Trêve", [
		"Ismara Vorn signe la trêve sur une pierre de la Porte, avec Sorin et Hesk comme témoins.",
		"Un peu de cristal pour Ostrade, ce que la tour peut donner. Et l'Empire quitte le Reliquaire d'Aube, étage après étage.",
		"Trois jours plus tard, un messager arrive d'Ostrade : l'Empereur renie la Légate. Elle rit, pour la première fois. « Alors je suis avec vous. Il va falloir courir. »",
	]],
}

const EPILOGUES := {
	"aren": {
		"bon": "Aren laisse Joran mener les Cavés libres. Il part devant, l'esprit léger, pour la première fois depuis que son frère a pris la Montée.",
		"neutre": "Aren ramène Joran à Souchebrune. Il devient le mur du hameau : rien ne passe la lisière sans qu'il le sache.",
		"chaos": "Aren ne lâche plus personne. Il garde les siens si près que sa protection devient une prison, et Joran le regarde comme un geôlier.",
	},
	"kael": {
		"bon": "Kael choisit pour qui se battre. Elle redescend aux Fournaises et apprend aux Forgerons à se défendre seuls.",
		"neutre": "Kael devient la meilleure lame de la tour. On grave son nom sur la pierre de la Fosse. Elle n'en demande pas plus.",
		"chaos": "Kael est devenue ce qu'elle haïssait. Un officier de l'Empire vient la voir, un soir, avec une proposition.",
	},
	"sena": {
		"bon": "Sena écrit la vraie histoire des bâtisseurs, sans rien cacher, et l'enseigne de palier en palier.",
		"neutre": "Sena rejoint les Veilleurs du vent. Il garde le savoir de l'Archive, et ne le donne qu'à ceux qui le méritent.",
		"chaos": "Sena veut finir l'œuvre des bâtisseurs, en mieux. Il a déjà les plans. Il fait peur, même à Aïla.",
	},
	"lys": {
		"bon": "Lys apprend à soigner en rendant autant qu'elle prend. Là où elle passe, l'herbe repousse un peu.",
		"neutre": "Lys retourne à son sanctuaire, soignante prudente. Elle ne prend jamais plus qu'il ne faut.",
		"chaos": "Le soin de Lys est devenu un drain. Elle prend la vie là où il y en a, pour la donner où elle veut. Elle trouve ça juste.",
	},
}

var _camera: Camera3D
var _ecran: Control
var _titre: Label
var _sur: Label
var _texte: RichTextLabel
var _boutons: HBoxContainer
var _pages: Array = []
var _page := 0


## Succès de fin de tour : la fin vue, les sorts des gardiens, le mode, les Contraintes du Pacte.
func _succes_de_fin(fin: String) -> void:
	var Pf = Partie.Plateforme
	Pf.debloquer_succes("fin_" + fin)
	for s in [["libere", "tous_liberes"], ["honore", "tous_honores"], ["absorbe", "tous_absorbes"]]:
		if Partie.compter_sorts(s[0]) >= Partie.SORTS_GARDIENS.size():
			Pf.debloquer_succes(s[1])
	if Partie.mode_solo == "seul":
		Pf.debloquer_succes("tour_solitaire")
	if Partie.exigeant:
		Pf.debloquer_succes("tour_exigeante")
		if not Partie.drapeaux.keys().any(func(k): return str(k).begins_with("mort_")):
			Pf.debloquer_succes("tour_sans_mort")
	var table := Donnees.table("contraintes", "contraintes")
	for idc in Partie.contraintes:
		Pf.debloquer_succes(str(table.get(idc, {}).get("succes", "")))
	if Partie.exigeant and table.keys().all(func(k): return k in Partie.contraintes):
		Pf.debloquer_succes("toutes_contraintes")


func _ready() -> void:
	Sons.musique("fin")
	get_tree().paused = false
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	Outils.installer(get_tree())
	var fin := fin_de_la_tour()
	Partie.drapeaux["fin_tour"] = fin
	Partie.drapeaux["fin_demo"] = true
	Partie.Plateforme.debloquer_succes("fin_demo")
	_succes_de_fin(fin)
	_ambiance()
	_dehors()
	_camera = Camera3D.new()
	_camera.fov = 62.0
	_camera.position = Vector3(0.0, 3.0, 14.0)
	_camera.rotation_degrees = Vector3(-2.0, 0.0, 0.0)
	add_child(_camera)
	_camera.make_current()
	var t := create_tween()
	t.tween_property(_camera, "position", Vector3(0.0, 8.0, -6.0), 12.0).set_trans(Tween.TRANS_SINE)
	_pages = _construire_pages(fin)
	_interface()
	await get_tree().create_timer(2.5).timeout
	_montrer(0)
	create_tween().tween_property(_ecran, "modulate:a", 1.0, 0.8)


## La fin de la tour : le sort le plus fréquent parmi les sept gardiens ; en cas d'égalité, celui
## de l'Aînée tranche. La Trêve demande les pompes partagées, Sorin sauvé et la Légate convaincue.
static func fin_de_la_tour() -> String:
	if Partie.drapeaux.get("pompes_partagees", false) and Partie.drapeaux.get("sorin_sauve", false) \
			and str(Partie.drapeaux.get("dilemme_legate", "")) == "convaincre":
		return "treve"
	var n := {"libere": Partie.compter_sorts("libere"), "honore": Partie.compter_sorts("honore"), "absorbe": Partie.compter_sorts("absorbe")}
	var max_n: int = maxi(n.libere, maxi(n.honore, n.absorbe))
	var en_tete: Array = n.keys().filter(func(k): return n[k] == max_n)
	var choix: String = en_tete[0]
	if en_tete.size() > 1:
		var ainee := str(Partie.drapeaux.get("sort_ainee", ""))
		choix = ainee if ainee in en_tete else ("honore" if "honore" in en_tete else en_tete[0])
	return {"libere": "aube", "honore": "refuge", "absorbe": "couronne"}[choix]


func _construire_pages(fin: String) -> Array:
	var pages: Array = []
	var f: Array = FINS[fin]
	pages.append({"sur": "Fin de la tour", "titre": f[0], "texte": "\n\n".join(f[1])})
	pages.append({"sur": "Épilogues", "titre": "Ce qu'ils sont devenus", "texte": _epilogues()})
	pages.append({"sur": "Le Dehors", "titre": "La Porte est ouverte", "texte": _dehors_texte(fin)})
	pages.append({"sur": "Fin de la démo", "titre": "Ta tour", "texte": texte_bilan(), "dernier": true})
	return pages


func _epilogues() -> String:
	var or_pale := Charte.couleur("or_pale").to_html(false)
	var lignes: PackedStringArray = []
	for id in Partie.equipe_active():
		var e: Dictionary = EPILOGUES.get(str(id), {})
		if e.is_empty():
			continue
		var nom := str(Donnees.entree("combattants", "combattants", str(id)).get("nom", id))
		var txt: String = e.get(Partie.alignement(str(id)), e.neutre)
		if str(id) == "aren":
			txt = epilogue_aren(Partie.alignement("aren"))
		lignes.append("[b][color=#%s]%s[/color][/b] · %s" % [or_pale, nom, txt])
	if Partie.drapeaux.get("joran_mort", false):
		lignes.append("[b][color=#%s]Joran[/color][/b] · Son nom est gravé à l'entrée de la galerie effondrée. Les Cavés y laissent une lampe allumée." % or_pale)
	elif str(Partie.drapeaux.get("joran_aren", "")) == "rentrer":
		lignes.append("[b][color=#%s]Joran[/color][/b] · Il est rentré à Souchebrune. Il coupe du bois avec son père, et regarde souvent la Montée." % or_pale)
	elif str(Partie.drapeaux.get("joran_aren", "")) == "forcer":
		lignes.append("[b][color=#%s]Joran[/color][/b] · Ramené de force à Souchebrune. Il regarde la Montée tous les soirs, et les Cavés ont gardé sa lampe allumée." % or_pale)
	elif Partie.drapeaux.get("joran_libre", false):
		lignes.append("[b][color=#%s]Joran[/color][/b] · Il mène les Cavés libres. La Fracture a des lampes à chaque galerie, maintenant." % or_pale)
	if Partie.drapeaux.get("sorin_sauve", false):
		lignes.append("[b][color=#%s]Sorin[/color][/b] · Il part vers le Reliquaire des Saules, sa tour morte. Il veut voir si quelque chose peut y repousser. Il t'a demandé de venir, un jour." % or_pale)
	elif str(Partie.drapeaux.get("sorin_destin", "")) == "parti":
		lignes.append("[b][color=#%s]Sorin[/color][/b] · Il est parti seul vers le Reliquaire des Saules. On dit qu'il creuse la terre morte, à la recherche d'une graine." % or_pale)
	elif str(Partie.drapeaux.get("sorin_destin", "")) == "mort":
		lignes.append("[b][color=#%s]Sorin[/color][/b] · Il est mort au Faîte. Sur sa pierre, deux noms : Sorin et Fané." % or_pale)
	elif str(Partie.drapeaux.get("sorin_destin", "")) == "absorbe":
		lignes.append("[b][color=#%s]Sorin[/color][/b] · Vidé de ce qui restait de Fané, il a erré dans la plaine de cendre. L'Empire le cherche. Toi aussi, parfois, en rêve." % or_pale)
	elif str(Partie.drapeaux.get("sorin_pompes", "")) == "laisse":
		lignes.append("[b][color=#%s]Sorin[/color][/b] · Il est monté seul jusqu'au Faîte, et t'y attend encore." % or_pale)
	match str(Partie.drapeaux.get("dilemme_orage", "")):
		"partager":
			lignes.append("[b][color=#%s]Hesk[/color][/b] · Elle règle les pompes elle-même, chaque matin. Sa fille respire. La tour aussi." % or_pale)
		"couper":
			lignes.append("[b][color=#%s]Hesk[/color][/b] · Elle est rentrée à Ostrade. On ne sait pas si sa fille respire encore." % or_pale)
	return "\n\n".join(lignes)


## L'épilogue d'Aren dépend aussi de ce qu'est devenu Joran (mort, rentré, ramené de force, libre, jamais retrouvé).
static func epilogue_aren(al: String) -> String:
	var etat := "perdu"
	if Partie.drapeaux.get("joran_mort", false):
		etat = "mort"
	elif str(Partie.drapeaux.get("joran_aren", "")) in ["rentrer", "forcer"]:
		etat = str(Partie.drapeaux.joran_aren)
	elif Partie.drapeaux.get("joran_libre", false):
		etat = "libre"
	var t := {
		"mort": {
			"bon": "Aren a gravé le nom de Joran à l'entrée de la galerie. Puis il est parti devant, l'esprit léger pour la première fois. Il dit qu'il marche pour deux.",
			"neutre": "Aren rentre seul à Souchebrune et devient le mur du hameau : rien ne passe la lisière sans qu'il le sache. Plus personne ne prend la Montée sans lui.",
			"chaos": "Aren a perdu un frère. Il garde les autres si près que sa protection devient une prison, et le hameau baisse les yeux quand il passe.",
		},
		"rentrer": {
			"bon": "Joran est rentré, et Aren l'a laissé choisir sa vie au hameau. Pour la première fois, il part devant sans se retourner.",
			"neutre": EPILOGUES.aren.neutre,
			"chaos": EPILOGUES.aren.chaos,
		},
		"forcer": {
			"bon": "Aren a fini par enlever la garde devant la porte de Joran. Ils ne se parlent pas encore, mais ils fendent le bois ensemble.",
			"neutre": "Aren a ramené Joran de force. Il devient le mur du hameau, et son frère le premier prisonnier de ce mur.",
			"chaos": EPILOGUES.aren.chaos,
		},
		"libre": {
			"bon": EPILOGUES.aren.bon,
			"neutre": "Joran mène les Cavés, Aren tient la lisière de Souchebrune. Une fois par saison, l'un descend ou l'autre monte, et ils parlent jusqu'au matin.",
			"chaos": "Aren ne lâche plus personne. Il est monté à la Fracture pour ramener Joran de force ; les Cavés lui ont fermé leurs galeries.",
		},
		"perdu": {
			"bon": "Aren n'a pas retrouvé Joran. Il redescend chaque saison fouiller les galeries, sans colère, et revient avec des lampes pour ceux qu'il croise.",
			"neutre": "Aren devient le mur de Souchebrune. Il n'a pas retrouvé Joran, et il ne laisse plus personne prendre la Montée seul.",
			"chaos": "Aren n'a pas retrouvé Joran. Il garde les autres si près que sa protection devient une prison.",
		},
	}
	return str(t[etat].get(al, t[etat].neutre))


func _dehors_texte(fin: String) -> String:
	var brume := Charte.couleur("brume").to_html(false)
	var lignes: PackedStringArray = [
		"Le dernier escalier débouche à fleur de terre. Pour la première fois, tu vois le vrai ciel : gris, déchiré par endroits de bleu. La cendre recouvre encore la plaine.",
		"Au loin, des dizaines de pointes de cristal percent la cendre : les sommets d'autres tours, enterrées comme la tienne. La plupart sont éteintes. Une seule brille encore, et sa lumière pulse au rythme des pierres du Cercle : là-bas aussi, des Appelés viennent d'être appelés.",
	]
	var qui := ""
	var dit := ""
	match fin:
		"treve":
			qui = "Ismara Vorn"
			dit = "« Ostrade est à vingt jours de marche. L'Empereur aussi. Si on veut que cette trêve dure, il faudra aller la lui faire signer. »"
		"aube":
			qui = "L'Aînée" if str(Partie.drapeaux.get("sort_ainee", "")) != "absorbe" else "Une voix, dans le vent"
			dit = "« Mes enfants n'ont pas besoin de cristal. Posez-les dans la cendre, et regardez ce qui pousse. »"
		"refuge":
			qui = "Sorin" if Partie.drapeaux.get("sorin_sauve", false) else "L'Aînée"
			dit = "« Une tour tient debout. Il en reste d'autres, là-bas, qui attendent qu'on vienne les chercher. »" if qui == "Sorin" else "« La tour t'attendra. Va voir ce que le monde est devenu, petit, et reviens nous le dire. »"
		_:
			qui = "Un envoyé d'Ostrade"
			dit = "« L'Empereur a entendu parler de toi. Il propose une alliance. Les autres tours, elles, viennent de fermer leurs portes. »"
	lignes.append("[color=#%s]%s[/color]\n%s" % [brume, qui, dit])
	lignes.append("[color=#%s]À suivre : Le Dehors.[/color]" % brume)
	return "\n\n".join(lignes)


## Bilan de la partie : temps, gardiens, dilemmes, alignements, captures.
static func texte_bilan() -> String:
	var or_pale := Charte.couleur("or_pale").to_html(false)
	var brume := Charte.couleur("brume").to_html(false)
	var lignes: PackedStringArray = []
	var t := int(Partie.temps_jeu)
	lignes.append("[center][color=#%s]Temps de jeu : %d h %02d[/color][/center]" % [brume, t / 3600, (t / 60) % 60])
	var noms_gardiens := ["La Mère-Racine", "Ondoire", "Le Mur", "Le Molosse", "Haute-Aile", "Le Cœur-d'Orage", "L'Aînée"]
	var mots := {"libere": "libéré", "honore": "honoré", "absorbe": "absorbé"}
	var g: PackedStringArray = []
	for i in Partie.SORTS_GARDIENS.size():
		var s := str(Partie.drapeaux.get(Partie.SORTS_GARDIENS[i], ""))
		g.append("%s : %s" % [noms_gardiens[i], mots.get(s, "—")])
	lignes.append("[b][color=#%s]Gardiens[/color][/b] · %s" % [or_pale, " · ".join(g)])
	lignes.append("[b][color=#%s]Libérés[/color][/b] %d · [b][color=#%s]Honorés[/color][/b] %d · [b][color=#%s]Absorbés[/color][/b] %d" % [
		or_pale, Partie.compter_sorts("libere"), or_pale, Partie.compter_sorts("honore"), or_pale, Partie.compter_sorts("absorbe")])
	var dilemmes := [
		["Mareuil", "dilemme_bassins", {"dire": "le marché dit au village", "partir": "parti en barque", "ecluse": "l'écluse ouverte"}],
		["La Fracture", "dilemme_fracture", {"liberer": "les Cavés libérés", "negocier": "un accord négocié", "effondrer": "la galerie effondrée"}],
		["La Fosse", "dilemme_fournaises", {"retourner": "les Forgerons retournés", "titre": "le titre pris", "champion": "champion de l'Empire"}],
		["L'Archive", "dilemme_vents", {"dire": "la vérité dite", "garder": "la vérité gardée", "pomper": "la méthode volée"}],
		["Les pompes", "dilemme_orage", {"partager": "partagées avec Hesk", "couper": "coupées", "surcharger": "détruites"}],
		["La Légate", "dilemme_legate", {"convaincre": "convaincue", "renvoyer": "renvoyée", "absorber": "morte, Morne bu"}],
	]
	var d: PackedStringArray = []
	for x in dilemmes:
		var v := str(Partie.drapeaux.get(x[1], ""))
		if v != "":
			d.append("%s : %s" % [x[0], x[2].get(v, v)])
	if not d.is_empty():
		lignes.append("[b][color=#%s]Choix[/color][/b] · %s" % [or_pale, " · ".join(d)])
	var noms_alignement := {"bon": "Bon", "neutre": "Neutre", "chaos": "Chaos"}
	for id in Partie.equipe_active():
		var nom := str(Donnees.entree("combattants", "combattants", str(id)).get("nom", id))
		var j := Partie.jauge_alignement(str(id))
		var marque: String = " · Marque du Chaos" if Partie.etat_heros(str(id)).get("choix", {}).get("marque_chaos", false) else ""
		lignes.append("[b][color=#%s]%s[/color][/b] : %s (%+d)%s" % [or_pale, nom, noms_alignement.get(Partie.alignement(str(id)), "Neutre"), j, marque])
	var captures := 0
	for a in Partie.bestiaire:
		captures += int(Partie.bestiaire[a].get("captures", 0))
	lignes.append("[b][color=#%s]Créatures apprivoisées[/color][/b] : %d · en réserve : %d" % [or_pale, captures, Partie.reserve.size()])
	lignes.append("")
	lignes.append("[center][color=#%s]Merci d'avoir joué ! Le Dehors se construit avec tes retours.[/color][/center]" % brume)
	return "\n".join(lignes)


# --- Décor : la plaine de cendre et les tours ---

func _ambiance() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.56, 0.58, 0.62)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.60, 0.62, 0.66)
	env.ambient_light_energy = 0.8
	env.fog_enabled = true
	env.fog_light_color = Color(0.62, 0.63, 0.66)
	env.fog_density = 0.008
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-30.0, 20.0, 0.0)
	soleil.light_energy = 0.9
	soleil.light_color = Color(0.95, 0.92, 0.85)
	soleil.shadow_enabled = true
	add_child(soleil)


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.95
	return m


func _dehors() -> void:
	var sol := MeshInstance3D.new()
	var p := PlaneMesh.new()
	p.size = Vector2(800.0, 800.0)
	p.material = _mat(Color(0.42, 0.41, 0.40))
	sol.mesh = p
	add_child(sol)
	# Le sommet de la tour, derrière la caméra : le seuil de pierre où débouche le dernier escalier.
	var seuil := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(10.0, 0.4, 6.0)
	b.material = _mat(Color(0.70, 0.68, 0.60))
	seuil.mesh = b
	seuil.position = Vector3(0.0, 0.2, 14.0)
	add_child(seuil)
	# Les dunes de cendre.
	var h := RandomNumberGenerator.new()
	h.seed = 8801
	for k in 40:
		var d := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = h.randf_range(6.0, 18.0)
		s.height = s.radius * 0.5
		s.material = _mat(Color(0.40, 0.39, 0.38).lightened(h.randf_range(0.0, 0.08)))
		d.mesh = s
		d.position = Vector3(h.randf_range(-200.0, 200.0), -s.radius * 0.12, h.randf_range(-260.0, -20.0))
		add_child(d)
	# Les autres tours, enterrées elles aussi : seule leur pointe de cristal perce la cendre.
	# Presque toutes éteintes. Une seule brille.
	for k in 22:
		var tour := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.15
		c.bottom_radius = h.randf_range(2.5, 5.0)
		c.height = h.randf_range(8.0, 18.0)
		var eteinte := k != 7
		c.material = _mat(Color(0.30, 0.30, 0.32)) if eteinte else Silhouettes.lumineux(Color(0.85, 0.92, 1.0), 1.4)
		tour.mesh = c
		var a := lerpf(-1.2, 1.2, k / 21.0) + h.randf_range(-0.05, 0.05)
		var r := h.randf_range(160.0, 320.0)
		tour.position = Vector3(sin(a) * r, c.height * 0.35, -cos(a) * r)
		add_child(tour)
		if not eteinte:
			var l := OmniLight3D.new()
			l.light_color = Color(0.85, 0.92, 1.0)
			l.light_energy = 3.0
			l.omni_range = 80.0
			l.position = tour.position + Vector3(0.0, c.height / 2.0, 0.0)
			add_child(l)
			var tw := create_tween().set_loops()
			tw.tween_property(l, "light_energy", 0.8, 1.2)
			tw.tween_property(l, "light_energy", 3.0, 1.2)
	# Des trouées de bleu dans le ciel gris.
	for k in 6:
		var trou := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(h.randf_range(60.0, 140.0), h.randf_range(20.0, 40.0))
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.55, 0.70, 0.90, 0.55)
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		q.material = m
		trou.mesh = q
		trou.position = Vector3(h.randf_range(-250.0, 250.0), h.randf_range(90.0, 160.0), -380.0)
		add_child(trou)


# --- Interface ---

func _interface() -> void:
	var calque := CanvasLayer.new()
	calque.layer = 10
	add_child(calque)
	_ecran = Control.new()
	_ecran.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ecran.theme = Charte.theme()
	_ecran.modulate.a = 0.0
	calque.add_child(_ecran)
	var voile := ColorRect.new()
	voile.color = Color(Charte.couleur("nuit"), 0.45)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ecran.add_child(voile)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(Charte.couleur("pierre"), 0.94), 1, 28))
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -380.0
	p.offset_right = 380.0
	p.offset_top = -280.0
	p.offset_bottom = 280.0
	_ecran.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	_sur = _label("", "titre_sc", 18, Charte.couleur("cristal"))
	v.add_child(_sur)
	_titre = _label("", "titre", 42, Charte.couleur("or_pale"))
	v.add_child(_titre)
	var filet := ColorRect.new()
	filet.color = Color(Charte.couleur("or"), 0.5)
	filet.custom_minimum_size = Vector2(0, 1)
	v.add_child(filet)
	var defile := ScrollContainer.new()
	defile.size_flags_vertical = Control.SIZE_EXPAND_FILL
	defile.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(defile)
	_texte = RichTextLabel.new()
	_texte.bbcode_enabled = true
	_texte.fit_content = true
	_texte.scroll_active = false
	_texte.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_texte.add_theme_font_override("normal_font", Charte.police("histoire"))
	_texte.add_theme_font_size_override("normal_font_size", 19)
	_texte.add_theme_font_size_override("bold_font_size", 19)
	defile.add_child(_texte)
	_boutons = HBoxContainer.new()
	_boutons.alignment = BoxContainer.ALIGNMENT_CENTER
	_boutons.add_theme_constant_override("separation", 12)
	v.add_child(_boutons)


func _label(texte: String, police: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = texte
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", Charte.police(police))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


func _montrer(i: int) -> void:
	_page = i
	var pg: Dictionary = _pages[i]
	_sur.text = pg.sur
	_titre.text = pg.titre
	_texte.text = pg.texte
	for b in _boutons.get_children():
		b.queue_free()
	if pg.get("dernier", false):
		var retour := Button.new()
		retour.text = "Retourner dans la tour"
		retour.pressed.connect(func(): Partie.changer_zone(get_tree(), PORTE, "depuis_qg"))
		_boutons.add_child(retour)
		var avis := Button.new()
		avis.text = "Donner mon avis"
		avis.pressed.connect(func(): add_child(load("res://scripts/menu/ecran_retours.gd").new()))
		_boutons.add_child(avis)
		var menu := Button.new()
		menu.text = "Menu principal"
		menu.pressed.connect(func(): get_tree().change_scene_to_file.call_deferred(MENU))
		_boutons.add_child(menu)
		retour.grab_focus()
	else:
		var suite := Button.new()
		suite.text = "Suite"
		suite.pressed.connect(func(): _montrer(_page + 1))
		_boutons.add_child(suite)
		suite.grab_focus()
