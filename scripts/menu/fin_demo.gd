extends Node3D
## « L'escalier s'ouvre » : on monte les premières marches et on voit l'étage 2 d'en haut,
## des lacs étagés et des cascades qui tombent du plafond. Puis l'écran « Fin de la démo »,
## avec le bilan des choix de la partie. On peut ensuite continuer à explorer l'étage 1.

const Partie := preload("res://scripts/systeme/partie.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Silhouettes := preload("res://scripts/monde/silhouettes.gd")
const MENU := "res://scenes/menu/menu_principal.tscn"

const EAU := Color(0.25, 0.45, 0.85)
const PIERRE := Color(0.42, 0.45, 0.47)
const MOUSSE := Color(0.30, 0.50, 0.36)

var _camera: Camera3D
var _ecran: Control
var _boutons: VBoxContainer


func _ready() -> void:
	Sons.musique("fin")
	get_tree().paused = false
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	Outils.installer(get_tree())
	Partie.drapeaux["fin_demo"] = true
	Partie.Plateforme.debloquer_succes("fin_demo")
	_ambiance()
	_bassins()
	_camera = Camera3D.new()
	_camera.fov = 60.0
	_camera.position = Vector3(0.0, 34.0, 62.0)
	_camera.rotation_degrees = Vector3(-14.0, 0.0, 0.0)
	add_child(_camera)
	_camera.make_current()
	# Lent travelling : on entre dans l'étage 2 en le survolant.
	var t := create_tween().set_parallel()
	t.tween_property(_camera, "position", Vector3(-6.0, 26.0, 40.0), 9.0).set_trans(Tween.TRANS_SINE)
	t.tween_property(_camera, "rotation_degrees", Vector3(-18.0, -12.0, 0.0), 9.0).set_trans(Tween.TRANS_SINE)
	_interface()
	await get_tree().create_timer(3.5).timeout
	_montrer_ecran()


func _ambiance() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.62, 0.74, 0.82)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.55, 0.62, 0.72)
	env.ambient_light_energy = 0.7
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.82, 0.88)
	env.fog_density = 0.012
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var soleil := DirectionalLight3D.new()
	soleil.rotation_degrees = Vector3(-55.0, 30.0, 0.0)
	soleil.light_energy = 1.1
	soleil.shadow_enabled = true
	add_child(soleil)


func _eau_mat(alpha := 0.85) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(EAU, alpha)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.metallic = 0.2
	m.roughness = 0.1
	m.emission_enabled = true
	m.emission = EAU.lightened(0.3)
	m.emission_energy_multiplier = 0.25
	return m


func _disque(pos: Vector3, rayon: float, hauteur: float, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = rayon
	c.bottom_radius = rayon * 1.08
	c.height = hauteur
	c.radial_segments = 32
	c.material = mat
	mi.mesh = c
	mi.position = pos
	add_child(mi)


## Les Bassins : des lacs en terrasses, des cascades qui tombent du plafond, des roseaux.
func _bassins() -> void:
	var pierre := Silhouettes.materiau(PIERRE)
	var mousse := Silhouettes.materiau(MOUSSE)
	var eau := _eau_mat()
	var cascade := _eau_mat(0.55)
	cascade.emission_energy_multiplier = 0.8
	# Plancher de l'étage (loin en bas) et plafond (le dessous de l'étage 3).
	_disque(Vector3(0, -2, 0), 120.0, 2.0, mousse)
	var plafond := MeshInstance3D.new()
	var pl := PlaneMesh.new()
	pl.size = Vector2(300, 300)
	pl.flip_faces = true
	pl.material = Silhouettes.materiau(Color(0.30, 0.33, 0.36), false)
	plafond.mesh = pl
	plafond.position.y = 70.0
	add_child(plafond)
	# Terrasses : chaque lac déborde dans le suivant.
	var terrasses := [
		[Vector3(0, 0, -40), 34.0, 14.0], [Vector3(-18, 0, -8), 22.0, 9.0], [Vector3(20, 0, -4), 18.0, 6.5],
		[Vector3(0, 0, 18), 20.0, 3.5], [Vector3(-26, 0, 26), 14.0, 1.5], [Vector3(26, 0, 30), 12.0, 0.5],
	]
	for tr in terrasses:
		var p: Vector3 = tr[0]
		var r: float = tr[1]
		var h: float = tr[2]
		_disque(Vector3(p.x, h / 2.0, p.z), r, h, pierre)
		_disque(Vector3(p.x, h + 0.15, p.z), r * 0.9, 0.3, eau)
		_disque(Vector3(p.x, h + 0.05, p.z), r * 0.98, 0.2, mousse)
		# Roseaux au bord.
		for k in 10:
			var a := TAU * k / 10.0 + r
			var ro := MeshInstance3D.new()
			var c := CylinderMesh.new()
			c.top_radius = 0.0
			c.bottom_radius = 0.35
			c.height = 2.6
			c.material = mousse
			ro.mesh = c
			ro.position = Vector3(p.x + cos(a) * r * 0.93, h + 1.3, p.z + sin(a) * r * 0.93)
			add_child(ro)
	# Cascades : du plafond vers les lacs hauts, puis d'un lac à l'autre.
	var chutes := [
		[Vector3(-8, 0, -48), 70.0, 14.0, 4.0], [Vector3(10, 0, -52), 70.0, 14.0, 2.5], [Vector3(-30, 0, -12), 70.0, 9.0, 2.0],
		[Vector3(-6, 0, -12), 14.0, 9.0, 3.0], [Vector3(10, 0, -12), 14.0, 6.5, 2.0], [Vector3(-10, 0, 10), 9.0, 3.5, 2.5],
		[Vector3(14, 0, 14), 6.5, 3.5, 2.0], [Vector3(-16, 0, 24), 3.5, 1.5, 2.0],
	]
	for ch in chutes:
		var p: Vector3 = ch[0]
		var haut: float = ch[1]
		var bas: float = ch[2]
		var mi := MeshInstance3D.new()
		var b := BoxMesh.new()
		b.size = Vector3(ch[3], haut - bas, 0.4)
		b.material = cascade
		mi.mesh = b
		mi.position = Vector3(p.x, (haut + bas) / 2.0, p.z)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		# Écume au pied.
		var ecume := MeshInstance3D.new()
		var s := SphereMesh.new()
		s.radius = ch[3] * 0.9
		s.height = ch[3] * 0.6
		s.material = Silhouettes.lumineux(Color(0.88, 0.95, 1.0), 0.6)
		ecume.mesh = s
		ecume.position = Vector3(p.x, bas + 0.3, p.z + 0.6)
		add_child(ecume)
	# Veines de cristal au plafond : la lumière de l'étage.
	for k in 14:
		var v := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(1.2, 4.0 + (k % 3) * 2.0, 1.2)
		pm.material = Silhouettes.lumineux(Color(0.62, 0.89, 0.88), 2.2)
		v.mesh = pm
		v.position = Vector3(-60.0 + k * 9.0, 67.0, -30.0 + (k % 4) * 18.0)
		v.rotation.z = PI
		add_child(v)
	# Le haut des marches, au premier plan.
	for k in 4:
		var m := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(4.0, 0.4, 1.0)
		bm.material = Silhouettes.materiau(Color(0.36, 0.26, 0.18))
		m.mesh = bm
		m.position = Vector3(0.0, 28.0 - k * 0.4, 52.0 + k * 1.0)
		add_child(m)


# --- Écran « Fin de la démo » ---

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
	voile.color = Color(Charte.couleur("nuit"), 0.55)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	voile.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ecran.add_child(voile)
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(Charte.couleur("pierre"), 0.94), 1, 28))
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = -330.0
	p.offset_right = 330.0
	p.offset_top = -230.0
	p.offset_bottom = 230.0
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	_ecran.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	p.add_child(v)
	var sur := _label("Étage 2 · Les Bassins", "titre_sc", 18, Charte.couleur("cristal"))
	v.add_child(sur)
	v.add_child(_label("Fin de la démo", "titre", 46, Charte.couleur("or_pale")))
	var filet := ColorRect.new()
	filet.color = Color(Charte.couleur("or"), 0.5)
	filet.custom_minimum_size = Vector2(0, 1)
	v.add_child(filet)
	var bilan := RichTextLabel.new()
	bilan.bbcode_enabled = true
	bilan.fit_content = true
	bilan.scroll_active = false
	bilan.add_theme_font_override("normal_font", Charte.police("histoire"))
	bilan.add_theme_font_size_override("normal_font_size", 19)
	bilan.add_theme_font_size_override("bold_font_size", 19)
	bilan.text = texte_bilan()
	v.add_child(bilan)
	var merci := _label("Merci d'avoir joué ! La suite de la tour se construit avec tes retours.", "texte", 17, Charte.couleur("brume"))
	merci.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(merci)
	_boutons = VBoxContainer.new()
	_boutons.add_theme_constant_override("separation", 8)
	v.add_child(_boutons)
	var continuer := Button.new()
	continuer.text = "Continuer à explorer l'étage 1"
	continuer.pressed.connect(_continuer)
	_boutons.add_child(continuer)
	var avis := Button.new()
	avis.text = "Donner mon avis"
	avis.pressed.connect(func(): add_child(load("res://scripts/menu/ecran_retours.gd").new()))
	_boutons.add_child(avis)
	var menu := Button.new()
	menu.text = "Menu principal"
	menu.pressed.connect(func(): get_tree().change_scene_to_file.call_deferred(MENU))
	_boutons.add_child(menu)


func _label(texte: String, police: String, taille: int, couleur: Color) -> Label:
	var l := Label.new()
	l.text = texte
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", Charte.police(police))
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	return l


func _montrer_ecran() -> void:
	create_tween().tween_property(_ecran, "modulate:a", 1.0, 0.8)
	(_boutons.get_child(0) as Button).grab_focus()


## Bilan de la partie : temps, équipe, choix d'histoire, alignement, captures.
static func texte_bilan() -> String:
	var or_pale := Charte.couleur("or_pale").to_html(false)
	var brume := Charte.couleur("brume").to_html(false)
	var lignes: PackedStringArray = []
	var t := int(Partie.temps_jeu)
	lignes.append("[center][color=#%s]Temps de jeu : %d h %02d[/color][/center]" % [brume, t / 3600, (t / 60) % 60])
	lignes.append("[center][color=#%s]%s[/color][/center]" % [brume, texte_sections()])
	lignes.append("")
	var sorts_racine := {"libere": "libérée, endormie en graine", "honore": "honorée, gardienne de l'escalier", "absorbe": "absorbée, sa sève bue"}
	var sorts_dabrel := {"epargne": "épargné", "interroge": "interrogé, prisonnier au hameau", "livre": "livré à son loup"}
	var racine := str(Partie.drapeaux.get("sort_mere_racine", ""))
	var dabrel := str(Partie.drapeaux.get("sort_dabrel", ""))
	lignes.append("[b][color=#%s]La Mère-Racine[/color][/b] : %s" % [or_pale, sorts_racine.get(racine, "vaincue")])
	lignes.append("[b][color=#%s]Le sergent Dabrel[/color][/b] : %s" % [or_pale, sorts_dabrel.get(dabrel, "laissé en paix")])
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
	return "\n".join(lignes)


## Temps par lieu, du plus long au plus court : « Bois de Cendre 9 min · Combats 12 min · … ».
static func texte_sections() -> String:
	var cles: Array = Partie.temps_sections.keys()
	cles.sort_custom(func(a, b): return float(Partie.temps_sections[a]) > float(Partie.temps_sections[b]))
	var parts: PackedStringArray = []
	for k in cles:
		var s := int(Partie.temps_sections[k])
		if s >= 30:
			parts.append("%s %d min" % [k, int(round(s / 60.0))])
	return " · ".join(parts)


## Retour au sommet de la Montée, devant l'escalier.
func _continuer() -> void:
	Partie.changer_zone(get_tree(), "res://scenes/zones/montee.tscn", "sommet")
