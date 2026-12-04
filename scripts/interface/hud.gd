extends Control
## Interface à l'écran pendant l'exploration (HUD), d'après la refonte validée le 29/11.
## Chaque morceau n'apparaît que quand il sert :
##   - nom du lieu et de l'étage en haut à gauche, quelques secondes à chaque changement ;
##   - boussole en haut : points cardinaux, lieux et passages DÉJÀ VUS (jamais un objectif) ;
##   - quête suivie (choisie par le joueur dans le journal) : son texte seul, sans flèche ;
##   - invite d'action en bas (« [E] Parler · Bastien ») à la place des textes au-dessus des têtes ;
##   - équipe compacte en bas à gauche : visible quand quelqu'un est blessé ;
##   - notifications en bas à droite (objet reçu, quête notée) : elles ne bloquent jamais.
## Trois modes (Options, « Interface en exploration ») : complet, épuré (sans boussole, carte
## ni équipe), aucun (seulement les invites d'action et les notifications).
## Usage ailleurs : Hud.notifier(get_tree(), "Reçu : Baies × 3", "petit texte facultatif")

const Charte := preload("res://scripts/systeme/charte.gd")
const Options := preload("res://scripts/systeme/options.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Pnj := preload("res://scripts/monde/pnj.gd")
const Reperes := preload("res://scripts/interface/reperes.gd")
const Principale := preload("res://scripts/systeme/principale.gd")

## Un lieu est « vu » (donc sur la boussole) quand le héros passe à moins de cette distance.
const DISTANCE_DECOUVERTE := 14.0
## Au-delà, un lieu vu ne s'affiche plus sur la boussole.
const PORTEE_BOUSSOLE := 140.0
## Demi-champ de la boussole, en radians (de -100° à +100° autour du regard).
const DEMI_CHAMP := deg_to_rad(100.0)
const LARGEUR_BOUSSOLE := 520.0

## La zone ou l'étage : fournit heros, zones_carte(), nom_lieu().
var source: Node

var _lieu: VBoxContainer
var _lieu_titre: Label
var _lieu_sous: Label
var _lieu_anim: Tween
var _nom_affiche := ""
var _boussole: Control
var _suivi: PanelContainer
var _suivi_titre: Label
var _suivi_texte: Label
var _action: PanelContainer
var _action_touche: Label
var _action_texte: Label
var _equipe: PanelContainer
var _equipe_lignes: VBoxContainer
var _toasts: VBoxContainer
var _police_chiffres: Font
var _police_titre: Font
var _police_texte: Font
## Repères vus, recalculés 4 fois par seconde : [{pos: Vector3, texte, type}]
var _reperes: Array = []
var _minuterie := 0.0
var _pv_cache := {}
var _pv_cache_age := 99.0
var _equipe_jusqua := 0.0
var _temps := 0.0


static func notifier(arbre: SceneTree, texte: String, detail := "") -> void:
	Journal.info("Notification : %s%s" % [texte, (" (" + detail + ")") if detail != "" else ""])
	if arbre == null:
		return
	var h = arbre.get_first_node_in_group("hud")
	if h:
		var Partie = load("res://scripts/systeme/partie.gd")
		h.ajouter_toast(Partie.remplacer_noms(texte), Partie.remplacer_noms(detail))


static func mode() -> String:
	return str(Options.valeur("hud", "complet"))


func _ready() -> void:
	add_to_group("hud")
	Pnj.invites_hud = true
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_police_chiffres = Charte.police("chiffres")
	_police_titre = Charte.police("titre")
	_police_texte = Charte.police("texte")
	if Elements.COULEURS.is_empty():
		Elements.charger()
	_creer_lieu()
	_creer_boussole()
	_creer_suivi()
	_creer_action()
	_creer_equipe()
	_creer_toasts()
	_equipe_jusqua = 5.0  # l'équipe se montre quelques secondes à l'arrivée


func _exit_tree() -> void:
	# Au changement de zone, le nouveau HUD arrive avant que l'ancien parte : ne pas rallumer
	# les invites 3D des PNJ, sinon « E : parler » s'affiche en double (SUIVI P-82).
	for h in get_tree().get_nodes_in_group("hud"):
		if h != self:
			return
	Pnj.invites_hud = false


func _panneau(marge := 10) -> StyleBoxFlat:
	var s := Charte.cadre(Color(Charte.couleur("or"), 0.45), Color(Charte.couleur("nuit"), 0.78), 1, marge)
	return s


func _label(taille: int, couleur: Color, police: Font) -> Label:
	var l := Label.new()
	l.add_theme_font_override("font", police)
	l.add_theme_font_size_override("font_size", taille)
	l.add_theme_color_override("font_color", couleur)
	l.add_theme_color_override("font_outline_color", Color(Charte.couleur("nuit"), 0.85))
	l.add_theme_constant_override("outline_size", 6)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# --- Nom du lieu ---

func _creer_lieu() -> void:
	_lieu = VBoxContainer.new()
	_lieu.add_theme_constant_override("separation", -2)
	_lieu.position = Vector2(26, 18)
	_lieu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lieu.modulate.a = 0.0
	add_child(_lieu)
	_lieu_titre = _label(30, Charte.couleur("or_pale"), _police_titre)
	_lieu_titre.add_theme_constant_override("outline_size", 9)
	_lieu.add_child(_lieu_titre)
	_lieu_sous = _label(17, Charte.couleur("ivoire"), _police_texte)
	_lieu_sous.add_theme_constant_override("outline_size", 7)
	_lieu.add_child(_lieu_sous)


func _annoncer_lieu(nom: String) -> void:
	_lieu_titre.text = nom
	var etage := ""
	if source and "id_etage" in source:
		var Etages = load("res://scripts/monde/etages.gd")
		var e: Dictionary = Etages.etage(str(source.id_etage))
		etage = str(e.get("nom", ""))
		if etage == nom:
			etage = ""
	_lieu_sous.text = etage
	_lieu_sous.visible = etage != ""
	if _lieu_anim:
		_lieu_anim.kill()
	_lieu_anim = create_tween()
	_lieu_anim.tween_property(_lieu, "modulate:a", 1.0, 0.5)
	_lieu_anim.tween_interval(3.5)
	_lieu_anim.tween_property(_lieu, "modulate:a", 0.0, 1.2)


# --- Boussole ---

func _creer_boussole() -> void:
	_boussole = Control.new()
	_boussole.custom_minimum_size = Vector2(LARGEUR_BOUSSOLE, 58)
	_boussole.size = _boussole.custom_minimum_size
	_boussole.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boussole.draw.connect(_dessiner_boussole)
	add_child(_boussole)


func _cap_camera() -> float:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return 0.0
	var avant := -cam.global_transform.basis.z
	return atan2(avant.x, -avant.z)


func _dessiner_boussole() -> void:
	var l := _boussole.size.x
	var y := 12.0  # ligne des lettres ; les repères sont dessous
	var y_rep := 28.0
	var nuit := Charte.couleur("nuit")
	# Bande sombre qui s'efface sur les bords (un seul dégradé, sans coutures).
	var c0 := Color(nuit, 0.0)
	var c1 := Color(nuit, 0.82)
	var xs := [0.0, l * 0.18, l * 0.82, l]
	var cs := [c0, c1, c1, c0]
	for i in 3:
		_boussole.draw_polygon(PackedVector2Array([Vector2(xs[i], 2), Vector2(xs[i + 1], 2), Vector2(xs[i + 1], 38), Vector2(xs[i], 38)]),
			PackedColorArray([cs[i], cs[i + 1], cs[i + 1], cs[i]]))
	_boussole.draw_line(Vector2(l * 0.14, 2), Vector2(l * 0.86, 2), Color(Charte.couleur("or"), 0.35), 1.0)
	_boussole.draw_line(Vector2(l * 0.14, 38), Vector2(l * 0.86, 38), Color(Charte.couleur("or"), 0.35), 1.0)
	var cap := _cap_camera()
	# Points cardinaux et graduations tous les 45°.
	var noms := {0: "N", 1: "NE", 2: "E", 3: "SE", 4: "S", 5: "SO", 6: "O", 7: "NO"}
	for i in 8:
		var rel := wrapf(i * PI / 4.0 - cap, -PI, PI)
		if absf(rel) > DEMI_CHAMP:
			continue
		var x := l / 2.0 + rel / DEMI_CHAMP * l / 2.0
		var a := _fondu(rel)
		var cardinal := i % 2 == 0
		var t := str(noms[i])
		var taille := 15 if cardinal else 11
		var coul := Charte.couleur("or") if i == 0 else (Charte.couleur("ivoire") if cardinal else Charte.couleur("brume"))
		_boussole.draw_string(_police_chiffres, Vector2(x - 20, y + 5), t, HORIZONTAL_ALIGNMENT_CENTER, 40, taille, Color(coul, a))
	# Repères déjà vus.
	if source == null or source.get("heros") == null:
		return
	var h: Vector3 = source.heros.global_position
	var proche_txt := ""
	var proche_x := 0.0
	var proche_rel := 99.0
	for r in _reperes:
		var d: Vector3 = r.pos - h
		var dist := Vector2(d.x, d.z).length()
		if dist < 2.0 or dist > PORTEE_BOUSSOLE:
			continue
		var rel := wrapf(atan2(d.x, -d.z) - cap, -PI, PI)
		if absf(rel) > DEMI_CHAMP:
			continue
		var x := l / 2.0 + rel / DEMI_CHAMP * l / 2.0
		var a := _fondu(rel)
		var c := Vector2(x, y_rep)
		# La même icône que sur la carte (coffre, escalier, sanctuaire…), plus grande droit devant.
		var t := 18.0 + 4.0 * (1.0 - clampf(absf(rel) / DEMI_CHAMP, 0.0, 1.0))
		var tex := Reperes.texture(r, 48)
		if tex:
			_boussole.draw_texture_rect(tex, Rect2(c - Vector2(t, t) / 2.0, Vector2(t, t)), false, Color(1, 1, 1, a))
		if absf(rel) < proche_rel:
			proche_rel = absf(rel)
			proche_txt = str(r.texte)
			proche_x = x
	# Le nom du repère droit devant (à moins de 7°).
	if proche_rel < deg_to_rad(7.0) and proche_txt != "":
		_boussole.draw_string(_police_texte, Vector2(proche_x - 120, 54), proche_txt, HORIZONTAL_ALIGNMENT_CENTER, 240, 13, Color(Charte.couleur("ivoire"), 0.9))
	# Repère du regard.
	_boussole.draw_line(Vector2(l / 2.0, 0), Vector2(l / 2.0, 5), Charte.couleur("cristal"), 2.0)


func _fondu(rel: float) -> float:
	return clampf((1.0 - absf(rel) / DEMI_CHAMP) * 3.0, 0.0, 1.0)


func _actualiser_reperes() -> void:
	_reperes.clear()
	if source == null or source.get("heros") == null or not source.has_method("zones_carte"):
		return
	var h: Vector3 = source.heros.global_position
	var connus: Dictionary = Partie.drapeaux.get("lieux_connus", {})
	var montrees: Array = Reperes.montrees("boussole")
	var change := false
	for z in source.zones_carte():
		if not is_instance_valid(z) or not "carte" in z:
			continue
		var o: Vector3 = z.global_position
		var scene := str(z.scene_file_path)
		for e in z.carte:
			if not (e is Dictionary) or not e.get("type", "") in ["lieu", "passage", "pnj"]:
				continue
			# Un PNJ ne va sur la boussole que s'il a une marque de quête (SUIVI P-78, P-81).
			if e.type == "pnj" and Reperes.categorie(e) != "quetes":
				continue
			var pos: Vector3
			if e.has("noeud"):
				if not is_instance_valid(e.noeud) or not e.noeud.is_inside_tree():
					continue
				pos = e.noeud.global_position
			elif e.has("pos"):
				pos = o + e.pos
			else:
				continue
			var cle := "%s|%s|%d|%d" % [scene, str(e.get("texte", "")), int(pos.x - o.x), int(pos.z - o.z)]
			# Un PNJ se déplace : on retient seulement qu'on l'a croisé.
			if e.type == "pnj":
				cle = "pnj|%s|%s" % [scene, str(e.get("texte", ""))]
			if not connus.has(cle):
				if Vector2(pos.x - h.x, pos.z - h.z).length() > DISTANCE_DECOUVERTE:
					continue
				connus[cle] = true
				change = true
			# Découvert même s'il est caché : les Options choisissent ce que montre la boussole (SUIVI P-81).
			if not montrees.has(Reperes.categorie(e)):
				continue
			_reperes.append({"pos": pos, "texte": e.get("texte", ""), "type": e.type, "ouvert": e.get("ouvert", true), "icone": e.get("icone", ""), "noeud": e.get("noeud")})
	if change:
		Partie.drapeaux["lieux_connus"] = connus


# --- Quête suivie ---

func _creer_suivi() -> void:
	_suivi = PanelContainer.new()
	_suivi.add_theme_stylebox_override("panel", _panneau(12))
	_suivi.custom_minimum_size.x = 300
	_suivi.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_suivi)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_suivi.add_child(v)
	_suivi_titre = _label(17, Charte.couleur("or_pale"), _police_titre)
	_suivi_titre.add_theme_constant_override("outline_size", 0)
	v.add_child(_suivi_titre)
	_suivi_texte = _label(14, Charte.couleur("ivoire"), _police_texte)
	_suivi_texte.add_theme_constant_override("outline_size", 0)
	_suivi_texte.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_suivi_texte.custom_minimum_size.x = 300
	v.add_child(_suivi_texte)


func _actualiser_suivi() -> void:
	var id := str(Partie.drapeaux.get("quete_suivie", ""))
	var Quetes = load("res://scripts/systeme/quetes.gd")
	# Le fil principal se suit comme une quête (texte seul, sans flèche) : SUIVI P-72.
	if id == "principale":
		var e: Dictionary = load("res://scripts/systeme/principale.gd").courante()
		_suivi.visible = not e.is_empty()
		if not e.is_empty():
			_suivi_titre.text = "Fil principal · " + str(e.get("titre", ""))
			_suivi_texte.text = Partie.remplacer_noms(str(e.get("journal", "")))
		return
	if id == "" or Quetes.etat(id) != "en_cours":
		_suivi.visible = false
		return
	var q: Dictionary = Quetes.quete(id)
	_suivi_titre.text = str(q.get("nom", id))
	_suivi_texte.text = str(q.get("journal", {}).get("en_cours", ""))
	_suivi.visible = true


# --- Invite d'action ---

func _creer_action() -> void:
	_action = PanelContainer.new()
	_action.add_to_group("invite_action")  # les noms flottants du monde ne la couvrent pas (P-171)
	_action.add_theme_stylebox_override("panel", Charte.cadre(Color(0, 0, 0, 0), Color(Charte.couleur("nuit"), 0.72), 0, 8))
	_action.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_action)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_action.add_child(h)
	var cap := PanelContainer.new()
	var s := StyleBoxFlat.new()
	s.bg_color = Color(Charte.couleur("nuit"), 0.9)
	s.border_color = Charte.couleur("ivoire")
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	s.content_margin_left = 7
	s.content_margin_right = 7
	s.content_margin_top = 1
	s.content_margin_bottom = 1
	cap.add_theme_stylebox_override("panel", s)
	cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(cap)
	_action_touche = _label(16, Charte.couleur("ivoire"), _police_chiffres)
	_action_touche.add_theme_constant_override("outline_size", 0)
	_action_touche.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cap.add_child(_action_touche)
	_action_texte = _label(19, Charte.couleur("or_pale"), _police_titre)
	_action_texte.add_theme_constant_override("outline_size", 0)
	h.add_child(_action_texte)
	_action.visible = false


func _actualiser_action() -> void:
	var actif = null
	var heros = source.get("heros") if source else null
	if heros != null and not heros.bloque and not get_tree().paused:
		# Le plus proche du héros quand deux invites se chevauchent (un feu de camp près d'une scène).
		var d_min := INF
		for n in get_tree().get_nodes_in_group("interactif"):
			if n.get("_heros") != null and not n.get("_parle") and n.est_actif():
				var d: float = (n as Node3D).global_position.distance_squared_to(heros.global_position)
				if d < d_min:
					d_min = d
					actif = n
	if actif == null:
		_action.visible = false
		return
	var invite := str(actif.invite)
	var verbe := invite
	var touche := Controles.touche("interagir")
	if invite.contains(":"):
		touche = Controles.touche("interagir") if invite.begins_with("E :") else invite.get_slice(":", 0).strip_edges()
		verbe = invite.get_slice(":", 1).strip_edges()
	verbe = verbe.substr(0, 1).to_upper() + verbe.substr(1)
	var nom := str(actif.nom)
	_action_touche.text = touche
	_action_texte.text = verbe + ((" · " + nom) if nom != "" and nom != verbe else "")
	_action.visible = true
	_action.reset_size()


# --- Équipe compacte ---

func _creer_equipe() -> void:
	_equipe = PanelContainer.new()
	var s := _panneau(10)
	s.border_width_top = 0
	s.border_width_right = 0
	s.border_width_bottom = 0
	s.border_width_left = 2
	s.border_color = Charte.couleur("or")
	_equipe.add_theme_stylebox_override("panel", s)
	_equipe.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_equipe.custom_minimum_size.x = 230
	add_child(_equipe)
	_equipe_lignes = VBoxContainer.new()
	_equipe_lignes.add_theme_constant_override("separation", 6)
	_equipe_lignes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_equipe.add_child(_equipe_lignes)


## PV max des héros, recalculés comme dans le menu Équipe (données + progression).
func _pv_max(id: String) -> int:
	if _pv_cache.has(id):
		return int(_pv_cache[id].pv)
	var Voies = load("res://scripts/systeme/voies.gd")
	var Combattant = load("res://scripts/combat/combattant.gd")
	var d: Dictionary = Voies.fiche(id)
	if d.is_empty():
		return 0
	var c = Combattant.creer(d)
	var els: Array = d.get("elements", ["neutre"])
	_pv_cache[id] = {"pv": int(c.pv_max), "nom": str(d.get("nom", id)), "element": str(els[0]) if not els.is_empty() else "neutre"}
	return int(c.pv_max)


func _actualiser_equipe(delta: float) -> void:
	_pv_cache_age += delta
	if _pv_cache_age > 3.0:
		_pv_cache_age = 0.0
		_pv_cache.clear()
	var lignes: Array = []
	var blesse := false
	for id in Partie.equipe_active():
		id = str(id)
		var mx := _pv_max(id)
		if mx <= 0:
			continue
		var pv := Partie.pv_actuels(id, mx)
		if pv < mx:
			blesse = true
		lignes.append({"id": id, "pv": pv, "max": mx})
	_equipe.visible = not lignes.is_empty() and (blesse or _temps < _equipe_jusqua)
	if not _equipe.visible:
		return
	while _equipe_lignes.get_child_count() > lignes.size():
		var e := _equipe_lignes.get_child(_equipe_lignes.get_child_count() - 1)
		_equipe_lignes.remove_child(e)
		e.queue_free()
	while _equipe_lignes.get_child_count() < lignes.size():
		_equipe_lignes.add_child(_ligne_equipe())
	for i in lignes.size():
		var l = lignes[i]
		var info: Dictionary = _pv_cache.get(l.id, {})
		var r: Control = _equipe_lignes.get_child(i)
		var frac := float(l.pv) / float(maxi(1, l.max))
		r.get_meta("pastille").color = Elements.couleur(str(info.get("element", "neutre")))
		r.get_meta("nom").text = str(info.get("nom", l.id))
		r.get_meta("pv").text = "%d / %d" % [l.pv, l.max]
		var barre: ColorRect = r.get_meta("barre")
		barre.size.x = r.get_meta("fond").size.x * frac
		barre.color = _couleur_pv(frac)


func _couleur_pv(f: float) -> Color:
	if f < 0.25:
		return Charte.couleur("empire")
	if f < 0.5:
		return Charte.couleur("moral")
	return Charte.couleur("ivoire")


func _ligne_equipe() -> Control:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 8)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var pastille := ColorRect.new()
	pastille.custom_minimum_size = Vector2(10, 10)
	pastille.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	pastille.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(pastille)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.add_child(v)
	var haut := HBoxContainer.new()
	haut.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(haut)
	var nom := _label(15, Charte.couleur("ivoire"), _police_texte)
	nom.add_theme_constant_override("outline_size", 0)
	nom.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(nom)
	var pv := _label(13, Charte.couleur("brume"), _police_chiffres)
	pv.add_theme_constant_override("outline_size", 0)
	haut.add_child(pv)
	var fond := ColorRect.new()
	fond.color = Color(0.04, 0.06, 0.08, 0.9)
	fond.custom_minimum_size = Vector2(0, 4)
	fond.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(fond)
	var barre := ColorRect.new()
	barre.mouse_filter = Control.MOUSE_FILTER_IGNORE
	barre.size = Vector2(0, 4)
	fond.add_child(barre)
	h.set_meta("pastille", pastille)
	h.set_meta("nom", nom)
	h.set_meta("pv", pv)
	h.set_meta("fond", fond)
	h.set_meta("barre", barre)
	return h


# --- Notifications ---

func _creer_toasts() -> void:
	_toasts = VBoxContainer.new()
	_toasts.add_theme_constant_override("separation", 6)
	_toasts.alignment = BoxContainer.ALIGNMENT_END
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)


func ajouter_toast(texte: String, detail := "") -> void:
	while _toasts.get_child_count() >= 4:
		var vieux := _toasts.get_child(0)
		_toasts.remove_child(vieux)
		vieux.queue_free()
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _panneau(10))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.size_flags_horizontal = Control.SIZE_SHRINK_END
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(v)
	var t := _label(16, Charte.couleur("cristal"), _police_texte)
	t.add_theme_constant_override("outline_size", 0)
	t.text = texte
	v.add_child(t)
	if detail != "":
		var d := _label(14, Charte.couleur("ivoire"), Charte.police("histoire"))
		d.add_theme_constant_override("outline_size", 0)
		d.text = detail
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.custom_minimum_size.x = 340
		v.add_child(d)
	_toasts.add_child(p)
	p.modulate.a = 0.0
	var duree := 4.0 + (2.5 if detail != "" else 0.0)
	var tw := p.create_tween()
	tw.tween_property(p, "modulate:a", 1.0, 0.25)
	tw.tween_interval(duree)
	tw.tween_property(p, "modulate:a", 0.0, 0.8)
	tw.tween_callback(p.queue_free)


# --- Mise à jour et disposition ---

## Le fil principal (SUIVI P-72) est vérifié une fois par seconde : une étape remplie se valide seule.
var _fil_attente := 1.0


func _process(delta: float) -> void:
	_temps += delta
	_fil_attente -= delta
	if _fil_attente <= 0.0:
		_fil_attente = 1.0
		if not Partie.simulation:
			Principale.avancer(get_tree())
	var ok := source != null and is_instance_valid(source) and source.get("heros") != null
	var m := mode()
	var dialogue: bool = ok and source.heros.bloque
	visible = ok
	if not ok:
		return
	_minuterie -= delta
	if _minuterie <= 0.0:
		_minuterie = 0.25
		_actualiser_reperes()
		_actualiser_suivi()
		var nom: String = source.nom_lieu() if source.has_method("nom_lieu") else ""
		if nom != _nom_affiche:
			_nom_affiche = nom
			if nom != "":
				_annoncer_lieu(nom)
	_actualiser_action()
	_actualiser_equipe(delta)
	_boussole.visible = m == "complet" and not dialogue
	_suivi.visible = _suivi.visible and m != "aucun" and not dialogue
	_lieu.visible = m != "aucun"
	if m != "complet":
		_equipe.visible = false
	if _boussole.visible:
		_boussole.queue_redraw()
	_disposer()


func _disposer() -> void:
	var ecran := get_viewport_rect().size
	_boussole.position = Vector2((ecran.x - _boussole.size.x) / 2.0, 14)
	# La quête suivie sous la minimap (à droite).
	_suivi.reset_size()
	_suivi.position = Vector2(ecran.x - _suivi.size.x - 18, 250)
	_action.position = Vector2((ecran.x - _action.size.x) / 2.0, ecran.y * 0.70)
	_equipe.reset_size()
	_equipe.position = Vector2(18, ecran.y - _equipe.size.y - 18)
	_toasts.reset_size()
	_toasts.position = Vector2(ecran.x - _toasts.size.x - 18, ecran.y - _toasts.size.y - 18)
