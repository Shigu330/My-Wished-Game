extends CanvasLayer
## Boutique (donnees/boutiques.json) : acheter et revendre contre des Éclats.
## Prix, effets et quantités possédées sont affichés en clair. Le jeu est en pause.
## Usage : await Boutique.ouvrir(self, "pernelle")

signal ferme

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Charte := preload("res://scripts/systeme/charte.gd")
## Revente : 25 % du prix (Voies et arsenal, Économie).
const PART_REVENTE := 0.25
const Voies := preload("res://scripts/systeme/voies.gd")
const Alignement := preload("res://scripts/systeme/alignement.gd")
const Icones := preload("res://scripts/interface/icones.gd")
const Butin := preload("res://scripts/systeme/butin.gd")
const Qualite := preload("res://scripts/systeme/qualite.gd")
const Infobulle := preload("res://scripts/interface/infobulle.gd")

var id_boutique := ""
var _vente := false
var _liste: VBoxContainer
var _detail: RichTextLabel
var _eclats: Label
var _titre: Label
var _onglet_achat: Button
var _onglet_vente: Button
var _sel := ""


static func ouvrir(parent: Node, id: String) -> void:
	# Contrainte du Pacte « Marchands fermés » : aucune boutique ne traite avec le groupe.
	if load("res://scripts/systeme/partie.gd").contrainte("marchands_fermes"):
		load("res://scripts/interface/hud.gd").notifier(parent.get_tree(), "Marchands fermés", "Le Pacte l'interdit : pas d'achat ni de revente. La forge reste ouverte.")
		return
	var b = load("res://scripts/systeme/boutique.gd").new()
	b.id_boutique = id
	parent.add_child(b)
	await b.ferme


static func objet(id: String) -> Dictionary:
	return Donnees.entree("objets", "objets", id)


## Revente : 25 % du prix, 40 % avec le Troc (héros de tête Neutre).
static func part_revente() -> float:
	return float(Alignement.marchand().get("revente", PART_REVENTE))


static func prix_revente(id: String) -> int:
	return int(floor(int(objet(id).get("prix", 0)) * part_revente()))


## Monnaie de la boutique : "" pour les Éclats, sinon l'id d'un objet (« jeton_fosse »).
func monnaie() -> String:
	return str(Donnees.entree("boutiques", "boutiques", id_boutique).get("monnaie", ""))


func solde() -> int:
	return Partie.argent if monnaie() == "" else int(Partie.inventaire.get(monnaie(), 0))


func nom_monnaie(n: int) -> String:
	if monnaie() == "":
		return "%d Éclats" % n
	var nom := str(objet(monnaie()).get("nom", monnaie()))
	return "%d %s" % [n, nom.replace("Jeton", "Jetons") if n > 1 else nom]


func _payer(n: int) -> void:
	if monnaie() == "":
		Partie.ajouter_argent(-n)
	else:
		Partie.ajouter_objet(monnaie(), -n)


## Prix d'achat : −10 % avec la Confiance du hameau (héros de tête Bon), sauf au Marché noir.
## Une boutique à monnaie propre (Fosse) donne ses prix dans boutiques.json › prix.
func prix_achat(id: String) -> int:
	if monnaie() != "":
		return int(Donnees.entree("boutiques", "boutiques", id_boutique).get("prix", {}).get(id, 1))
	var p := int(objet(id).get("prix", 0))
	if id_boutique != "marche_noir":
		p = int(round(p * (1.0 - float(Alignement.marchand().get("remise", 0.0)))))
	return p


func _ready() -> void:
	layer = 60
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Échap ferme l'écran même quand une infobulle ouverte prend la touche (P-132).
	load("res://scripts/interface/garde_echap.gd").ajouter(self)
	get_tree().paused = true
	var b := Donnees.entree("boutiques", "boutiques", id_boutique)
	var racine := Control.new()
	racine.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.theme = Charte.theme()
	add_child(racine)
	var voile := ColorRect.new()
	voile.color = Color(Charte.couleur("nuit"), 0.6)
	voile.set_anchors_preset(Control.PRESET_FULL_RECT)
	racine.add_child(voile)
	var p := PanelContainer.new()
	p.anchor_left = 0.14
	p.anchor_right = 0.86
	p.anchor_top = 0.12
	p.anchor_bottom = 0.88
	p.add_theme_stylebox_override("panel", Charte.cadre(Charte.couleur("or"), Color(), 1, 18))
	racine.add_child(p)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	p.add_child(col)
	var haut := HBoxContainer.new()
	col.add_child(haut)
	_titre = Label.new()
	_titre.text = str(b.get("nom", "Boutique"))
	var accueil := Alignement.marchand()
	if not accueil.is_empty() and id_boutique != "marche_noir":
		var t_acc := str(accueil.get("nom", ""))
		if accueil.has("remise"):
			t_acc += " : prix −%d %%, Offrandes en vente" % int(round(float(accueil.remise) * 100.0))
		elif accueil.has("revente"):
			t_acc += " : revente à %d %% au lieu de %d %%" % [int(round(float(accueil.revente) * 100.0)), int(round(PART_REVENTE * 100.0))]
		else:
			t_acc = ""
		if t_acc != "":
			_titre.text += "  ·  " + t_acc
	_titre.add_theme_font_override("font", Charte.police("titre_sc"))
	_titre.add_theme_font_size_override("font_size", 28)
	_titre.add_theme_color_override("font_color", Charte.couleur("or"))
	_titre.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	haut.add_child(_titre)
	_eclats = Label.new()
	_eclats.add_theme_font_override("font", Charte.police("chiffres"))
	_eclats.add_theme_font_size_override("font_size", 22)
	_eclats.add_theme_color_override("font_color", Charte.couleur("cristal"))
	haut.add_child(_eclats)
	var onglets := HBoxContainer.new()
	onglets.add_theme_constant_override("separation", 10)
	col.add_child(onglets)
	_onglet_achat = Button.new()
	_onglet_achat.text = "Acheter"
	_onglet_achat.pressed.connect(func(): _changer(false))
	onglets.add_child(_onglet_achat)
	_onglet_vente = Button.new()
	_onglet_vente.text = "Revendre"
	_onglet_vente.pressed.connect(func(): _changer(true))
	onglets.add_child(_onglet_vente)
	_onglet_vente.visible = monnaie() == ""
	var corps := HBoxContainer.new()
	corps.add_theme_constant_override("separation", 18)
	corps.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(corps)
	var defile := ScrollContainer.new()
	defile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	defile.size_flags_stretch_ratio = 1.2
	corps.add_child(defile)
	_liste = VBoxContainer.new()
	_liste.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_liste.add_theme_constant_override("separation", 6)
	defile.add_child(_liste)
	_detail = RichTextLabel.new()
	_detail.bbcode_enabled = true
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_font_size_override("normal_font_size", 19)
	_detail.add_theme_font_size_override("bold_font_size", 21)
	corps.add_child(_detail)
	var aide := Label.new()
	aide.text = "Entrée : %s · Tab : acheter / revendre · Échap : partir" % "acheter ou revendre"
	aide.add_theme_font_size_override("font_size", 14)
	aide.add_theme_color_override("font_color", Charte.couleur("brume"))
	col.add_child(aide)
	_changer(false)


func _changer(vente: bool) -> void:
	if vente and monnaie() != "":
		vente = false  # le comptoir ne rachète rien
	_vente = vente
	if vente:
		Charte.marquer_choisi(_onglet_vente)
		_onglet_achat.remove_theme_stylebox_override("normal")
		Charte.marquer_autre(_onglet_achat)
	else:
		Charte.marquer_choisi(_onglet_achat)
		_onglet_vente.remove_theme_stylebox_override("normal")
		Charte.marquer_autre(_onglet_vente)
	_remplir()


func _ids() -> Array:
	if not _vente:
		var l_a: Array = Donnees.entree("boutiques", "boutiques", id_boutique).get("objets", []).duplicate()
		if id_boutique != "marche_noir":
			for o in Alignement.marchand().get("offrandes", []):
				if not o in l_a:
					l_a.append(o)
		# Panoplie de la Voie du Pacte qui répond à l'alignement du héros de tête (au Faîte).
		for o2 in Donnees.entree("boutiques", "boutiques", id_boutique).get("pacte", {}).get(Alignement.alignement_chef(), []):
			if not o2 in l_a:
				l_a.append(o2)
		# Stock tournant de l'étage (pièces Soignées ou Rares tirées une fois par étage), en tête de liste.
		var tournant := Butin.stock_etage(id_boutique, Butin.numero_etage(Partie.zone))
		l_a = tournant + l_a
		# Un parchemin de recettes déjà au sac ne se rachète pas.
		return l_a.filter(func(o): return not (objet(str(o)).has("recettes") and int(Partie.inventaire.get(str(o), 0)) > 0))
	var l: Array = []
	for id in Partie.inventaire:
		var o := objet(str(id))
		if not o.is_empty() and not o.get("quete", false) and not o.has("recettes") and int(o.get("prix", 0)) > 0:
			l.append(str(id))
	return l


func _remplir() -> void:
	_eclats.text = nom_monnaie(solde())
	for x in _liste.get_children():
		_liste.remove_child(x)
		x.queue_free()
	var ids := _ids()
	if ids.is_empty():
		var vide := Label.new()
		vide.text = "Rien à revendre." if _vente else "Plus rien en stock."
		vide.add_theme_color_override("font_color", Charte.couleur("brume"))
		_liste.add_child(vide)
		_detail.text = ""
		return
	var premier: Button = null
	var a_garder: Button = null
	for id in ids:
		var o := objet(str(id))
		var prix := prix_revente(id) if _vente else prix_achat(id)
		var b := Button.new()
		var equipe: Array = Partie.equipe_active()
		Infobulle.sur_bouton(b, Infobulle.objet(str(id), str(equipe[0]) if not equipe.is_empty() else ""), Qualite.couleur(str(id)))
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		var ilvl := Qualite.ilvl(str(id))
		b.text = "%s%s  ·  %s  ·  possédé %d" % [o.get("nom", id), ("  ·  ilvl %d" % ilvl) if ilvl >= 0 else "",
			("%d Éclats" % prix) if _vente else nom_monnaie(prix), int(Partie.inventaire.get(id, 0))]
		b.icon = Icones.objet(str(id))
		b.add_theme_constant_override("icon_max_width", 40)
		b.custom_minimum_size.y = 46
		# Le nom prend la couleur de sa qualité ; grisé (mais teinté) si on n'a pas de quoi payer.
		var qc := Qualite.couleur(str(id))
		if not _vente and solde() < prix:
			qc = Color(qc.lerp(Charte.couleur("brume"), 0.6), 0.7)
		for etat in ["font_color", "font_hover_color", "font_focus_color", "font_pressed_color"]:
			b.add_theme_color_override(etat, qc if etat == "font_color" else qc.lightened(0.15))
		b.focus_entered.connect(func():
			_sel = id
			_montrer(id))
		b.mouse_entered.connect(func(): b.grab_focus())
		b.pressed.connect(func(): _valider(id))
		_liste.add_child(b)
		if premier == null:
			premier = b
		if id == _sel:
			a_garder = b
	(a_garder if a_garder else premier).grab_focus.call_deferred()


func _montrer(id: String) -> void:
	var o := objet(id)
	var t: String = Icones.bb_objet(id, 112)
	t = ("[center]%s[/center]\n" % t) if t != "" else ""
	var ilvl := Qualite.ilvl(id)
	t += "[b][color=#%s]%s[/color][/b]\n[color=#%s]%s[/color]%s\n\n%s\n\n" % [Qualite.hexa(id), o.get("nom", id), Qualite.hexa(id), Qualite.nom(id),
		(" · ilvl %d (%s)" % [ilvl, Qualite.detail_ilvl(id)]) if ilvl >= 0 else "", o.get("desc", "")]
	if _vente:
		t += "Revente : [b]%d Éclats[/b] (%d %% du prix de %d)." % [prix_revente(id), int(round(part_revente() * 100.0)), int(o.get("prix", 0))]
	else:
		t += "Prix : [b]%s[/b]" % nom_monnaie(prix_achat(id))
		if monnaie() == "" and prix_achat(id) != int(o.get("prix", 0)):
			t += " (au lieu de %d)" % int(o.get("prix", 0))
		if solde() < prix_achat(id):
			t += " · il te manque %s." % nom_monnaie(prix_achat(id) - solde())
	if o.get("offrande", false):
		t += "\n[color=#%s]Offrande : vendue seulement à qui a la confiance du hameau (héros de tête Bon).[/color]" % Charte.couleur("or").to_html(false)
	if o.get("maudit", false):
		t += "\n[color=#d9505e]Maudit : un bonus très fort et un défaut, affichés ci-dessous.[/color]"
	if o.get("combat", false):
		t += "\n[color=#%s]Utilisable en combat par un héros : prend son tour.[/color]" % Charte.couleur("brume").to_html(false)
	if o.has("equipement"):
		t += "\n[color=#%s]%s[/color]" % [Charte.couleur("brume").to_html(false), Voies.resume_piece(id)]
		for h in Partie.equipe_active():
			var cmp := Voies.comparer(str(h), id)
			if cmp.is_empty():
				continue
			var nom_h := Partie.nom_heros(str(h))
			var ancien := str(Voies.objet(cmp.ancien).get("nom", "rien")) if cmp.ancien != "" else "rien"
			t += "\n%s, à la place de %s : %s" % [nom_h, ancien, Voies.texte_deltas(cmp.deltas)]
			if cmp.perte:
				t += " [color=#f29a8f](hors de sa Voie : −15 % des stats de base)[/color]"
	t += "\nPossédé : %d" % int(Partie.inventaire.get(id, 0))
	_detail.text = t


func _valider(id: String) -> void:
	var o := objet(id)
	if _vente:
		if int(Partie.inventaire.get(id, 0)) <= 0:
			return
		Partie.ajouter_objet(id, -1)
		Partie.ajouter_argent(prix_revente(id))
		Journal.info("Revendu : %s (+%d Éclats)." % [o.get("nom", id), prix_revente(id)])
	else:
		var prix := prix_achat(id)
		if solde() < prix:
			return
		_payer(prix)
		Partie.ajouter_objet(id, 1)
		Butin.retirer_du_stock(id_boutique, Butin.numero_etage(Partie.zone), id)
		Journal.info("Acheté : %s (−%s)." % [o.get("nom", id), nom_monnaie(prix)])
	_remplir()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		get_tree().paused = false
		ferme.emit()
		queue_free()
	elif event is InputEventKey and event.pressed and event.keycode == KEY_TAB:
		get_viewport().set_input_as_handled()
		_changer(not _vente)
