extends Node
## Outils de développement présents dans toutes les scènes :
##   ²  (ou F1) : console de commandes (tape « aide »)
##   F3 : infos de debug
##   F4 : éditeur de données en jeu (enregistre ses changements comme un mod)
## Le jeu est mis en pause tant que la console ou l'éditeur est ouvert.
## Ce nœud s'ajoute une seule fois à la racine (Outils.installer) et survit aux changements de scène.

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const EditeurDonnees := preload("res://scripts/systeme/editeur_donnees.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Plateforme := preload("res://scripts/plateforme/plateforme.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Options := preload("res://scripts/systeme/options.gd")

const C_FOND := Color(0.06, 0.05, 0.08, 0.94)
const C_BRONZE := Color(0.56, 0.43, 0.25)
const C_OR := Color(0.93, 0.76, 0.42)
const C_TEXTE := Color(0.93, 0.90, 0.84)
const C_GRIS := Color(0.62, 0.59, 0.66)

static var instance: Node = null

## nom -> {f: Callable, usage, aide, triche}
var commandes := {}
var _console: CanvasLayer
var _sortie: RichTextLabel
var _entree: LineEdit
var _historique: PackedStringArray = []
var _pos_historique := 0
var _overlay: CanvasLayer
var _overlay_texte: Label
var _overlay_minuteur := 0.0
var _editeur: CanvasLayer = null


static func installer(arbre: SceneTree) -> void:
	Controles.installer()
	if instance != null and is_instance_valid(instance):
		return
	# Une seule fois au lancement : la taille de référence de l'interface (audit I-3).
	load("res://scripts/systeme/charte.gd").regler_ecran(arbre.root)
	var o = load("res://scripts/systeme/outils.gd").new()
	o.name = "Outils"
	instance = o
	arbre.root.add_child.call_deferred(o)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_creer_console()
	_creer_overlay()
	_enregistrer_commandes()
	Journal.ecouteurs.append(_sur_journal)
	Plateforme.appliquer_reglages(get_tree().root)
	Options.appliquer(get_tree().root)
	Journal.info("Jeu %s lancé. Console : touche ² ou F1." % Partie.VERSION_JEU)


func _process(delta: float) -> void:
	var sc := get_tree().current_scene
	if not get_tree().paused and sc and not sc.scene_file_path.begins_with("res://scenes/menu"):
		Partie.temps_jeu += delta
		# Temps par section (pour mesurer la durée de la démo) : combats à part, sinon le lieu.
		var section := "Combats" if sc.scene_file_path.ends_with("arene.tscn") else (
			str(sc.nom_lieu()) if sc.has_method("nom_lieu") else sc.scene_file_path.get_file().get_basename())
		Partie.temps_sections[section] = float(Partie.temps_sections.get(section, 0.0)) + delta
	if _overlay.visible:
		_overlay_minuteur -= delta
		if _overlay_minuteur <= 0.0:
			_overlay_minuteur = 0.25
			_maj_overlay()


var _pause: CanvasLayer = null


## Échap / Start en exploration : menu pause (pas en combat ni dans les menus).
func _unhandled_input(event: InputEvent) -> void:
	if not InputMap.has_action("pause") or not event.is_action_pressed("pause"):
		return
	if _pause != null and is_instance_valid(_pause):
		return
	var sc := get_tree().current_scene
	if sc == null or not sc.get("heros") is Node3D or get_tree().paused:
		return
	get_viewport().set_input_as_handled()
	_pause = load("res://scripts/menu/menu_pause.gd").new()
	add_child(_pause)


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var k := event as InputEventKey
	if k.physical_keycode == KEY_QUOTELEFT or k.keycode == KEY_F1:
		basculer_console()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F3:
		_overlay.visible = not _overlay.visible
		_maj_overlay()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_F4:
		basculer_editeur()
		get_viewport().set_input_as_handled()
	elif k.keycode == KEY_ESCAPE and _editeur != null and _editeur.visible:
		basculer_editeur()
		get_viewport().set_input_as_handled()


func basculer_console() -> void:
	_console.visible = not _console.visible
	if _console.visible:
		_entree.clear()
		_entree.grab_focus.call_deferred()
	else:
		_entree.release_focus()
	_maj_pause()


func basculer_editeur() -> void:
	if _editeur == null:
		_editeur = EditeurDonnees.new()
		_editeur.ferme.connect(func(): _maj_pause())
		add_child(_editeur)
		_editeur.visible = false
	_editeur.visible = not _editeur.visible
	if _editeur.visible:
		_editeur.ouvrir()
	_maj_pause()


func _maj_pause() -> void:
	get_tree().paused = _console.visible or (_editeur != null and _editeur.visible)


# --- Console ---

func ecrire(texte: String) -> void:
	_sortie.append_text(texte + "\n")


func _sur_journal(texte: String, niveau: String) -> void:
	if niveau == "INFO":
		return
	var col := "#ff8a80" if niveau == "ERREUR" else "#ffd27f"
	ecrire("[color=%s]%s : %s[/color]" % [col, niveau, texte])


func ajouter_commande(nom: String, f: Callable, usage: String, aide: String, triche := false) -> void:
	commandes[nom] = {"f": f, "usage": usage, "aide": aide, "triche": triche}


func executer(ligne: String) -> void:
	ligne = ligne.strip_edges()
	if ligne == "":
		return
	ecrire("[color=#%s]> %s[/color]" % [C_OR.to_html(false), ligne])
	var morceaux := Array(ligne.split(" ", false))
	var nom: String = morceaux.pop_front().to_lower()
	if not commandes.has(nom):
		ecrire("Commande inconnue : %s. Tape « aide »." % nom)
		return
	var c: Dictionary = commandes[nom]
	if c.triche and not Partie.triche_active:
		ecrire("Commande de triche. Active d'abord la triche : « triche on ».")
		return
	if c.triche:
		Journal.info("Triche : " + ligne)
	var resultat = c.f.call(morceaux)
	if resultat is String and resultat != "":
		ecrire(resultat)


func _sur_entree(texte: String) -> void:
	_entree.clear()
	if texte.strip_edges() != "":
		_historique.append(texte)
	_pos_historique = _historique.size()
	executer(texte)


func _sur_touche_entree(event: InputEvent) -> void:
	if not (event is InputEventKey and event.pressed):
		return
	match (event as InputEventKey).keycode:
		KEY_UP:
			if _historique.size() > 0:
				_pos_historique = maxi(0, _pos_historique - 1)
				_entree.text = _historique[_pos_historique]
				_entree.caret_column = _entree.text.length()
			_entree.accept_event()
		KEY_DOWN:
			_pos_historique = mini(_historique.size(), _pos_historique + 1)
			_entree.text = _historique[_pos_historique] if _pos_historique < _historique.size() else ""
			_entree.caret_column = _entree.text.length()
			_entree.accept_event()
		KEY_TAB:
			_completer()
			_entree.accept_event()


func _completer() -> void:
	var t := _entree.text
	if t.contains(" "):
		return
	var possibles := commandes.keys().filter(func(n): return n.begins_with(t.to_lower()))
	possibles.sort()
	if possibles.size() == 1:
		_entree.text = possibles[0] + " "
	elif possibles.size() > 1:
		ecrire("  " + "   ".join(possibles))
	_entree.caret_column = _entree.text.length()


func _creer_console() -> void:
	_console = CanvasLayer.new()
	_console.layer = 100
	_console.visible = false
	add_child(_console)
	var p := PanelContainer.new()
	p.anchor_right = 1.0
	p.anchor_bottom = 0.5
	p.add_theme_stylebox_override("panel", _style(C_FOND, C_BRONZE))
	_console.add_child(p)
	var col := VBoxContainer.new()
	p.add_child(col)
	var titre := Label.new()
	titre.text = "Console  ·  aide = liste des commandes  ·  ↑↓ historique  ·  Tab complète  ·  ² ferme"
	titre.add_theme_color_override("font_color", C_OR)
	titre.add_theme_font_size_override("font_size", 14)
	col.add_child(titre)
	_sortie = RichTextLabel.new()
	_sortie.bbcode_enabled = true
	_sortie.scroll_following = true
	_sortie.selection_enabled = true
	_sortie.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_sortie.add_theme_font_size_override("normal_font_size", 14)
	_sortie.add_theme_color_override("default_color", C_TEXTE)
	col.add_child(_sortie)
	_entree = LineEdit.new()
	_entree.placeholder_text = "commande…"
	_entree.keep_editing_on_text_submit = true
	_entree.text_submitted.connect(_sur_entree)
	_entree.gui_input.connect(_sur_touche_entree)
	col.add_child(_entree)
	for l in Journal.lignes:
		ecrire("[color=#%s]%s[/color]" % [C_GRIS.to_html(false), l])


func _style(fond: Color, bord: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = fond
	s.border_color = bord
	s.set_border_width_all(2)
	s.set_corner_radius_all(4)
	s.set_content_margin_all(10)
	return s


# --- Infos de debug (F3) ---

func _creer_overlay() -> void:
	_overlay = CanvasLayer.new()
	_overlay.layer = 99
	_overlay.visible = false
	add_child(_overlay)
	var p := PanelContainer.new()
	p.anchor_top = 0.5
	p.anchor_bottom = 0.5
	p.offset_left = 16.0
	p.offset_top = -40.0
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", _style(Color(0, 0, 0, 0.7), Color(0, 0, 0, 0)))
	_overlay.add_child(p)
	_overlay_texte = Label.new()
	_overlay_texte.add_theme_font_size_override("font_size", 13)
	_overlay_texte.add_theme_color_override("font_color", Color(0.75, 1.0, 0.75))
	p.add_child(_overlay_texte)


func _maj_overlay() -> void:
	var scene := get_tree().current_scene
	var heros := get_tree().get_first_node_in_group("heros") as Node3D
	var t := int(Partie.temps_jeu)
	var lignes: PackedStringArray = [
		"Version %s · Godot %s" % [Partie.VERSION_JEU, Engine.get_version_info().string],
		"FPS %d · vitesse ×%.1f · mémoire %.0f Mo" % [Engine.get_frames_per_second(), Engine.time_scale, OS.get_static_memory_usage() / 1048576.0],
		"Scène : %s" % (scene.scene_file_path.get_file() if scene else "—"),
		"Position : %s" % (str(heros.global_position.snapped(Vector3.ONE * 0.1)) if heros else "—"),
		"Temps de jeu : %dh%02d · argent %d · objets %d" % [t / 3600, (t / 60) % 60, Partie.argent, Partie.inventaire.size()],
		"Triche : %s%s%s" % ["oui" if Partie.triche_active else "non", " · dieu" if Partie.dieu else "", " · sans rencontres" if Partie.sans_rencontres else ""],
		"Mods : %s" % (", ".join(Donnees.mods_charges.map(func(m): return m.nom)) if not Donnees.mods_charges.is_empty() else "aucun"),
	]
	_overlay_texte.text = "\n".join(lignes)


# --- Commandes ---

func _enregistrer_commandes() -> void:
	ajouter_commande("aide", _cmd_aide, "aide [commande]", "Liste les commandes, ou détaille l'une d'elles.")
	ajouter_commande("effacer", _cmd_effacer, "effacer", "Vide la console.")
	ajouter_commande("temps", _cmd_temps, "temps", "Temps de jeu total et par lieu (mesure de la démo).")
	ajouter_commande("journal", _cmd_journal, "journal", "Dernières lignes du journal et emplacement du fichier.")
	ajouter_commande("debug", _cmd_debug, "debug", "Affiche ou cache les infos de debug (F3).")
	ajouter_commande("editeur", _cmd_editeur, "editeur", "Ouvre l'éditeur de données (F4).")
	ajouter_commande("triche", _cmd_triche, "triche [on|off]", "Active ou coupe les commandes de triche.")
	ajouter_commande("dieu", _cmd_dieu, "dieu", "Invincibilité des héros (bascule).", true)
	ajouter_commande("argent", _cmd_argent, "argent <n>", "Ajoute (ou retire, si négatif) de l'argent.", true)
	ajouter_commande("objet", _cmd_objet, "objet <nom> [quantité]", "Ajoute un objet à l'inventaire.", true)
	ajouter_commande("inventaire", _cmd_inventaire, "inventaire", "Affiche l'argent et l'inventaire.")
	ajouter_commande("joueurs", _cmd_joueurs, "joueurs [1-4]", "Affiche ou change le nombre de joueurs (équilibrage des combats).", true)
	ajouter_commande("equipe", _cmd_equipe, "equipe [id1 id2 …]", "Affiche ou remplace l'équipe (ids de combattants.json).", true)
	ajouter_commande("stat", _cmd_stat, "stat <combattant> [stat valeur]", "Affiche les stats d'un combattant, ou en change une (gardé dans la sauvegarde).", true)
	ajouter_commande("stat_reset", _cmd_stat_reset, "stat_reset [combattant]", "Annule les stats changées (toutes si aucun nom).", true)
	ajouter_commande("gagner", func(_a): return _arene("triche_gagner"), "gagner", "Gagne le combat en cours.", true)
	ajouter_commande("perdre", func(_a): return _arene("triche_perdre"), "perdre", "Perd le combat en cours.", true)
	ajouter_commande("tuer", func(a): return _arene("triche_tuer", " ".join(a)), "tuer [nom|tous]", "Met un ennemi (ou tous) à 0 PV.", true)
	ajouter_commande("soigner", func(_a): return _arene("triche_soigner"), "soigner", "Rend tous les PV aux héros et retire les débuffs.", true)
	ajouter_commande("zone", _cmd_zone, "zone <%s> [point]" % "|".join(Partie.ZONES.keys()), "Téléporte dans une zone.", true)
	ajouter_commande("pos", _cmd_pos, "pos [x y z]", "Affiche la position du héros, ou le téléporte.", true)
	ajouter_commande("vitesse", _cmd_vitesse, "vitesse <facteur>", "Vitesse du jeu (1 = normal, 2, 4…).", true)
	ajouter_commande("rencontres", _cmd_rencontres, "rencontres <on|off>", "Active ou coupe les combats au contact des ennemis.", true)
	ajouter_commande("drapeau", _cmd_drapeau, "drapeau [nom] [valeur]", "Affiche ou change un choix d'histoire.", true)
	ajouter_commande("heros", _cmd_heros, "heros [id]", "Choix, alignement et joueur de chaque héros.")
	ajouter_commande("choix", _cmd_choix, "choix <heros> <nom> <valeur> [delta]", "Enregistre un choix pour un héros (delta : + vers Bon, - vers Chaos).", true)
	ajouter_commande("alignement", _cmd_alignement, "alignement <heros> <valeur>", "Fixe la jauge d'alignement (-100 Chaos … +100 Bon).", true)
	ajouter_commande("creature", _cmd_creature, "creature [heros]", "Détail de la créature d'un héros (stats, points d'élément, évolution).")
	ajouter_commande("donner_creature", _cmd_donner_creature, "donner_creature <heros> <animal>", "Lie un animal à un héros (liste : « liste animaux »).", true)
	ajouter_commande("niveau", _cmd_niveau, "niveau <heros> <n>", "Monte la créature d'un héros jusqu'au niveau n (évolutions comprises).", true)
	ajouter_commande("xp", _cmd_xp, "xp <heros> <n>", "Donne de l'expérience à la créature d'un héros.", true)
	ajouter_commande("apprendre", _cmd_apprendre, "apprendre <heros> <competence>", "La créature apprend une compétence (donne ses points d'élément).", true)
	ajouter_commande("points", _cmd_points, "points <heros> <element> <n>", "Fixe les points d'un élément de la créature.", true)
	ajouter_commande("plateforme", _cmd_plateforme, "plateforme", "Plateforme, appareil et réglages (store, mobile, tactile).")
	ajouter_commande("succes", _cmd_succes, "succes", "Succès débloqués.")
	ajouter_commande("reserve", _cmd_reserve, "reserve", "Créatures capturées en réserve.")
	ajouter_commande("bestiaire", _cmd_bestiaire, "bestiaire", "Animaux vus et capturés.")
	ajouter_commande("combat", _cmd_combat, "combat <groupe>", "Lance un combat précis (ids : « liste groupes »), puis revient ici.", true)
	ajouter_commande("xp_x", _cmd_xp_x, "xp_x <facteur>", "Multiplie l'expérience des combats (1 = normal, 10 pour tester vite). Pas gardé dans la sauvegarde.", true)
	ajouter_commande("liste", _cmd_liste, "liste <elements|competences|combattants|groupes>", "Liste les identifiants d'un fichier de données.")
	ajouter_commande("mods", _cmd_mods, "mods", "Mods chargés.")
	ajouter_commande("recharger", _cmd_recharger, "recharger", "Relit les données et les mods (pris en compte au prochain combat).")
	ajouter_commande("sauver", _cmd_sauver, "sauver", "Sauvegarde maintenant.")
	ajouter_commande("charger", _cmd_charger, "charger", "Recharge la sauvegarde.")
	ajouter_commande("quitter", _cmd_quitter, "quitter", "Quitte le jeu.")


func _cmd_effacer(_a: Array) -> String:
	_sortie.clear()
	return ""


func _cmd_debug(_a: Array) -> String:
	_overlay.visible = not _overlay.visible
	_maj_overlay()
	return ""


func _cmd_editeur(_a: Array) -> String:
	basculer_console()
	basculer_editeur()
	return ""


## En quittant le jeu (quelle que soit la manière), on attend que la dernière sauvegarde soit écrite (S-2).
func _exit_tree() -> void:
	Partie.attendre_ecritures()


func _cmd_quitter(_a: Array) -> String:
	get_tree().quit()
	return ""


func _cmd_aide(a: Array) -> String:
	if a.size() > 0 and commandes.has(a[0]):
		var c: Dictionary = commandes[a[0]]
		return "%s\n  %s%s" % [c.usage, c.aide, "  [triche]" if c.triche else ""]
	var noms := commandes.keys()
	noms.sort()
	var t := ""
	for n in noms:
		var c: Dictionary = commandes[n]
		t += "[color=#%s]%s[/color]  %s%s\n" % [C_OR.to_html(false), c.usage, c.aide,
			"  [color=#ff9e80](triche)[/color]" if c.triche else ""]
	return t


func _cmd_temps(_args: Array) -> String:
	var t := int(Partie.temps_jeu)
	return "Temps de jeu : %d min %02d s.\n%s" % [t / 60, t % 60, Partie.texte_temps_sections()]


func _cmd_journal(_a: Array) -> String:
	var dernieres := Journal.lignes.slice(maxi(0, Journal.lignes.size() - 15))
	return "\n".join(dernieres) + "\nFichier : " + Journal.chemin_complet()


func _cmd_triche(a: Array) -> String:
	if a.is_empty():
		return "Triche : %s." % ("active" if Partie.triche_active else "coupée")
	Partie.triche_active = a[0] in ["on", "1", "oui"]
	if not Partie.triche_active:
		Partie.dieu = false
		Partie.sans_rencontres = false
		Engine.time_scale = 1.0
	Journal.info("Triche %s." % ("activée" if Partie.triche_active else "coupée"))
	return "Triche %s." % ("activée" if Partie.triche_active else "coupée")


func _cmd_dieu(_a: Array) -> String:
	Partie.dieu = not Partie.dieu
	return "Mode dieu : %s." % ("oui" if Partie.dieu else "non")


func _cmd_argent(a: Array) -> String:
	if a.is_empty() or not str(a[0]).is_valid_int():
		return "Usage : argent <n>"
	Partie.ajouter_argent(int(a[0]))
	return "Argent : %d." % Partie.argent


func _cmd_objet(a: Array) -> String:
	if a.is_empty():
		return "Usage : objet <nom> [quantité]"
	var n := int(a[1]) if a.size() > 1 and str(a[1]).is_valid_int() else 1
	Partie.ajouter_objet(a[0], n)
	return "%s : %d." % [a[0], int(Partie.inventaire.get(a[0], 0))]


func _cmd_inventaire(_a: Array) -> String:
	var t := "Argent : %d" % Partie.argent
	for o in Partie.inventaire:
		t += "\n  %s × %d" % [o, Partie.inventaire[o]]
	return t if not Partie.inventaire.is_empty() else t + "\n  (inventaire vide)"


func _cmd_plateforme(_a: Array) -> String:
	return "Backend %s · %s · %s · tactile %s · joueur %s · %d joueur(s), mode solo %s" % [Plateforme.nom_backend(), OS.get_name(),
		"mobile" if Plateforme.est_mobile() else "ordinateur", "oui" if Plateforme.tactile() else "non", Plateforme.nom_joueur(),
		Partie.nb_joueurs, Partie.mode_solo]


func _cmd_succes(_a: Array) -> String:
	var t := "Succès :"
	var defs := Plateforme.succes_definis()
	for id in defs:
		t += "\n  [%s] %s : %s" % ["x" if Plateforme.a_succes(id) else " ", defs[id].get("nom", id), defs[id].get("desc", "")]
	return t


func _cmd_reserve(_a: Array) -> String:
	if Partie.reserve.is_empty():
		return "Réserve vide. Apprivoise une bête sauvage en combat."
	var t := "Réserve (%d) :" % Partie.reserve.size()
	for i in Partie.reserve.size():
		var c: Dictionary = Partie.reserve[i]
		t += "\n  %d. %s (%s, niv. %d)" % [i + 1, Creature.nom(c), c.get("animal", "?"), int(c.get("niveau", 1))]
	return t


func _cmd_bestiaire(_a: Array) -> String:
	if Partie.bestiaire.is_empty():
		return "Bestiaire vide."
	var t := "Bestiaire (%d animaux vus) :" % Partie.bestiaire.size()
	for id in Partie.bestiaire:
		t += "\n  %s : vu, %d capturé(s)" % [id, int(Partie.bestiaire[id].get("captures", 0))]
	return t


func _cmd_joueurs(a: Array) -> String:
	if not a.is_empty() and str(a[0]).is_valid_int():
		Partie.nb_joueurs = clampi(int(a[0]), 1, 4)
	return "%d joueur(s) · équipe : %s" % [Partie.nb_joueurs, ", ".join(Partie.equipe_active())]


func _cmd_equipe(a: Array) -> String:
	var connus := Donnees.table("combattants", "combattants")
	if not a.is_empty():
		var inconnus := a.filter(func(id): return not connus.has(id))
		if not inconnus.is_empty():
			return "Inconnus : %s. Tape « liste combattants »." % ", ".join(inconnus)
		Partie.equipe = a.duplicate()
	var equipe: Array = Partie.equipe_active()
	return "Équipe : " + ", ".join(equipe)


func _cmd_stat(a: Array) -> String:
	if a.is_empty():
		return "Usage : stat <combattant> [stat valeur]"
	var d := Donnees.entree("combattants", "combattants", a[0])
	if d.is_empty():
		return "Combattant inconnu : %s. Tape « liste combattants »." % a[0]
	var modifs: Dictionary = Partie.modifs_combattants.get(a[0], {})
	if a.size() >= 3:
		if not d.has(a[1]) or not (d[a[1]] is float or d[a[1]] is int):
			return "Stat inconnue : %s." % a[1]
		if not str(a[2]).is_valid_float():
			return "Valeur invalide : %s." % a[2]
		Partie.modifier_stat(a[0], a[1], float(a[2]))
		return "%s : %s = %s (au prochain combat)." % [a[0], a[1], a[2]]
	var t := "%s (%s)" % [d.get("nom", a[0]), a[0]]
	for s in ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse", "precision", "esquive", "critique", "degats_crit"]:
		if d.has(s):
			t += "\n  %s : %s%s" % [s, _nombre(modifs.get(s, d[s])), "  (changé, base %s)" % _nombre(d[s]) if modifs.has(s) else ""]
	return t


func _nombre(v) -> String:
	return str(int(v)) if float(v) == floorf(float(v)) else str(v)


func _cmd_stat_reset(a: Array) -> String:
	if a.is_empty():
		Partie.modifs_combattants = {}
		return "Toutes les stats changées sont annulées."
	Partie.modifs_combattants.erase(a[0])
	return "Stats de %s remises à la base." % a[0]


func _arene(methode: String, arg = null) -> String:
	var arene := get_tree().get_first_node_in_group("arene")
	if arene == null:
		return "Pas de combat en cours."
	return arene.call(methode) if arg == null else arene.call(methode, arg)


func _cmd_zone(a: Array) -> String:
	if a.is_empty() or not Partie.ZONES.has(a[0]):
		return "Zones : " + ", ".join(Partie.ZONES.keys())
	Partie.changer_zone(get_tree(), Partie.ZONES[a[0]], a[1] if a.size() > 1 else "depart")
	return "Direction %s." % a[0]


func _cmd_combat(a: Array) -> String:
	if a.is_empty() or Donnees.entree("groupes", "groupes", a[0]).is_empty():
		return "Usage : combat <groupe> (ids : « liste groupes »)"
	var sc := get_tree().current_scene
	if sc == null or sc.scene_file_path.ends_with("arene.tscn"):
		return "Impossible pendant un combat."
	var heros := get_tree().get_first_node_in_group("heros") as Node3D
	basculer_console()
	Partie.lancer_combat(get_tree(), sc.scene_file_path, heros.global_position if heros else Vector3.ZERO, "", a[0])
	return "Combat : %s." % a[0]


func _cmd_xp_x(a: Array) -> String:
	if not a.is_empty():
		Partie.multiplicateur_xp = maxf(0.0, float(a[0]))
	return "Expérience des combats × %s." % str(Partie.multiplicateur_xp)


func _cmd_pos(a: Array) -> String:
	var heros := get_tree().get_first_node_in_group("heros") as Node3D
	if heros == null:
		return "Pas de héros dans cette scène."
	if a.size() >= 3:
		heros.global_position = Vector3(float(a[0]), float(a[1]), float(a[2]))
	return "Position : " + str(heros.global_position.snapped(Vector3.ONE * 0.01))


func _cmd_vitesse(a: Array) -> String:
	if a.is_empty() or not str(a[0]).is_valid_float():
		return "Vitesse : ×%.1f. Usage : vitesse <facteur>" % Engine.time_scale
	Engine.time_scale = clampf(float(a[0]), 0.1, 10.0)
	return "Vitesse : ×%.1f." % Engine.time_scale


func _cmd_rencontres(a: Array) -> String:
	if not a.is_empty():
		Partie.sans_rencontres = a[0] in ["off", "0", "non"]
	return "Rencontres : %s." % ("coupées" if Partie.sans_rencontres else "actives")


func _cmd_drapeau(a: Array) -> String:
	if a.is_empty():
		return "Drapeaux : " + (JSON.stringify(Partie.drapeaux) if not Partie.drapeaux.is_empty() else "aucun")
	if a.size() >= 2:
		var v = JSON.parse_string(a[1])
		Partie.drapeaux[a[0]] = v if v != null else a[1]
	return "%s = %s" % [a[0], str(Partie.drapeaux.get(a[0], "(absent)"))]


func _cmd_heros(a: Array) -> String:
	var equipe: Array = Partie.equipe_active()
	var ids: Array = a if not a.is_empty() else equipe
	var t := ""
	for id in ids:
		var e := Partie.etat_heros(id)
		var cr: Dictionary = e.get("creature", {})
		t += "%s : joueur %s · alignement %s (%+d) · créature %s · choix %s\n" % [id, Partie.nom_joueur(e.joueur), Partie.alignement(id),
			int(e.alignement), ("%s niv. %d" % [Creature.nom(cr), int(cr.niveau)]) if not cr.is_empty() else "aucune", JSON.stringify(e.choix)]
	return t.strip_edges()


func _cmd_choix(a: Array) -> String:
	if a.size() < 3:
		return "Usage : choix <heros> <nom> <valeur> [bon|neutre|chaos poids]"
	var v = JSON.parse_string(a[2])
	Partie.choix_heros(a[0], a[1], v if v != null else a[2], int(a[3]) if a.size() > 3 else 0)
	return _cmd_heros([a[0]])


func _cmd_alignement(a: Array) -> String:
	if a.size() < 2 or not str(a[1]).is_valid_int():
		return "Usage : alignement <heros> <valeur>"
	Partie.etat_heros(a[0]).alignement = clampi(int(a[1]), -100, 100)
	return _cmd_heros([a[0]])


func _creature_de(id: String) -> Dictionary:
	return Partie.creature(id)


func _cmd_creature(a: Array) -> String:
	var equipe: Array = Partie.equipe_active()
	var ids: Array = a if not a.is_empty() else equipe
	var t := ""
	for id in ids:
		var c := _creature_de(id)
		if c.is_empty():
			t += "%s : pas de créature.\n" % id
			continue
		var f := Creature.fiche_combat(c, id, "avant")
		t += "%s → %s (%s, niv. %d, XP %d/%d, stade %d)\n" % [id, Creature.nom(c), c.animal, int(c.niveau), int(c.xp),
			Creature.xp_pour_niveau_suivant(int(c.niveau)), Creature.stade(c)]
		t += "  %s\n" % Creature.description_evolution(c)
		t += "  Éléments : %s · bonus %s\n" % [", ".join(f.elements), JSON.stringify(f.bonus_elements)]
		t += "  Points : %s\n" % ", ".join(Creature.parts(c).map(func(x): return "%s %.1f (%d %%)" % [x[0], float(c.points[x[0]]), int(round(x[1] * 100))]))
		t += "  Compétences : %s\n" % ", ".join(c.competences)
		t += "  PV %d · ATQ %d · DÉF %d · MAG %d · RÉS %d · VIT %d\n" % [f.pv_max, f.attaque, f.defense, f.magie, f.resistance, f.vitesse]
	return t.strip_edges()


func _cmd_donner_creature(a: Array) -> String:
	if a.size() < 2 or Creature.animal(a[1]).is_empty():
		return "Usage : donner_creature <heros> <animal>. Tape « liste animaux »."
	Partie.etat_heros(a[0]).creature = Creature.nouvelle(a[1])
	return _cmd_creature([a[0]])


func _cmd_niveau(a: Array) -> String:
	if a.size() < 2 or _creature_de(a[0]).is_empty() or not str(a[1]).is_valid_int():
		return "Usage : niveau <heros> <n> (le héros doit avoir une créature)."
	var c := _creature_de(a[0])
	var t := ""
	while int(c.niveau) < int(a[1]):
		for e in Creature.monter_niveau(c):
			if e.type in ["eveil", "forme"]:
				t += "Évolution : %s !\n" % e.nom
	c.xp = 0
	return t + _cmd_creature([a[0]])


func _cmd_xp(a: Array) -> String:
	if a.size() < 2 or _creature_de(a[0]).is_empty():
		return "Usage : xp <heros> <n>"
	var ev := Creature.gagner_xp(_creature_de(a[0]), int(a[1]))
	return "%d événement(s) : %s\n%s" % [ev.size(), JSON.stringify(ev), _cmd_creature([a[0]])]


func _cmd_apprendre(a: Array) -> String:
	if a.size() < 2 or _creature_de(a[0]).is_empty():
		return "Usage : apprendre <heros> <competence>"
	if not Creature.apprendre(_creature_de(a[0]), a[1]):
		return "Impossible : compétence inconnue, déjà connue, ou 6 compétences déjà."
	return _cmd_creature([a[0]])


func _cmd_points(a: Array) -> String:
	if a.size() < 3 or _creature_de(a[0]).is_empty() or not str(a[2]).is_valid_float():
		return "Usage : points <heros> <element> <n>"
	_creature_de(a[0]).points[a[1]] = float(a[2])
	return _cmd_creature([a[0]])


func _cmd_liste(a: Array) -> String:
	var fichier: String = a[0] if not a.is_empty() else ""
	var sections := {"elements": "elements", "competences": "competences", "combattants": "combattants", "groupes": "groupes", "animaux": "animaux", "formes": "formes"}
	if not sections.has(fichier):
		return "Usage : liste <%s>" % "|".join(sections.keys())
	var t := Donnees.table(fichier, sections[fichier])
	var ids := t.keys()
	ids.sort()
	return "%s (%d) :\n  %s" % [fichier, ids.size(), "\n  ".join(ids.map(func(id): return "%s — %s" % [id, t[id].get("nom", "")] if t[id] is Dictionary else str(id)))]


func _cmd_mods(_a: Array) -> String:
	if Donnees.mods_charges.is_empty():
		return "Aucun mod chargé."
	return "\n".join(Donnees.mods_charges.map(func(m): return "%s %s (%s) — %s" % [m.nom, m.version, m.id, m.dossier]))


func _cmd_recharger(_a: Array) -> String:
	Donnees.recharger()
	Elements.charger()
	return "Données rechargées (%d mod(s))." % Donnees.mods_charges.size()


func _cmd_sauver(_a: Array) -> String:
	var heros := get_tree().get_first_node_in_group("heros") as Node3D
	var scene := get_tree().current_scene
	if heros == null or scene == null:
		return "Sauvegarde possible seulement dans une zone (pas en combat)."
	Partie.sauver(scene.scene_file_path, heros.global_position)
	return "Partie sauvegardée."


func _cmd_charger(_a: Array) -> String:
	Partie.charger(true)
	if Partie.zone != "" and ResourceLoader.exists(Partie.zone):
		get_tree().change_scene_to_file.call_deferred(Partie.zone)
	return "Sauvegarde rechargée."
