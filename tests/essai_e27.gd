extends SceneTree
## Essai E-27, joué par l'IA dans le vrai jeu (fenêtre) : menu Équipe, survol d'une stat, d'un effet spécial,
## d'une Voie et d'un objet du Sac (infobulles riches, bas de page entier), choix de la rangée d'une créature,
## puis un combat : la créature s'y place dans la rangée choisie.
## Lancer (fenêtre) : godot --path . -s tests/essai_e27.gd -- <dossier de sortie>
## Écrit journal.txt et des captures dans le dossier. Code de sortie 1 si un point échoue.
## Partie de test en mémoire : Partie.sans_sauvegarde, emplacement 9 ; options en mémoire (jamais écrites).

var P
var m = null
var sortie := "user://essai_e27/"
var journal: FileAccess
var ok := 0
var echecs: PackedStringArray = []


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	DirAccess.make_dir_recursive_absolute(sortie)
	journal = FileAccess.open(sortie + "journal.txt", FileAccess.WRITE)
	var O = load("res://scripts/systeme/options.gd")
	O.sans_ecriture = true
	O._lu = true
	O._valeurs = O.DEFAUTS.duplicate(true)
	P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	P.emplacement = 9
	P._charge = true
	load("res://scripts/systeme/donnees.gd").assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	var Creature = load("res://scripts/creatures/creature.gd")
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	# Le Sac de la partie de test : une arme (infobulle avec la comparaison en colonnes) et des baumes.
	P.ajouter_objet("dague_os", 1)
	P.ajouter_objet("baume", 2)
	_derouler.call_deferred()


func _ecrire(t: String) -> void:
	print("E27 " + t)
	journal.store_line(t)
	journal.flush()


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
	else:
		echecs.append(nom)
	_ecrire(("OK     " if condition else "ÉCHEC  ") + nom + ("" if detail == "" else " (" + detail + ")"))


func _attendre(s: float) -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < s * 1000.0:
		await process_frame


func _texte(tip: Object) -> String:
	var morceaux: PackedStringArray = []
	for r in (tip as Node).find_children("*", "", true, false):
		if r is Label:
			morceaux.append(str(r.text))
		elif r is RichTextLabel:
			morceaux.append((r as RichTextLabel).get_parsed_text())
	if tip is RichTextLabel:
		morceaux.append((tip as RichTextLabel).get_parsed_text())
	return " ".join(morceaux)


## Pose la souris sur le bouton (comme un joueur), capture, vérifie l'infobulle et le bas de page.
func _survoler(b: Button, nom: String, attendu: String) -> void:
	if b == null:
		verifier("%s : une ligne à survoler" % nom, false)
		return
	b.grab_focus()
	await _attendre(0.3)
	var ecran := b.get_global_rect().get_center() * root.content_scale_factor
	Input.warp_mouse(ecran)
	var ev := InputEventMouseMotion.new()
	ev.position = ecran
	ev.global_position = ecran
	root.push_input(ev)
	await _attendre(1.4)
	root.get_texture().get_image().save_png(sortie + nom + ".png")
	var tip = b._make_custom_tooltip("") if b.has_method("_make_custom_tooltip") else null
	var t := _texte(tip) if tip else ""
	verifier("%s : infobulle lisible avec « %s »" % [nom, attendu], tip != null and t.contains(attendu), t.left(120).replace("\n", " / "))
	if tip:
		tip.free()
	var vue: Rect2 = root.get_visible_rect()
	var d: Rect2 = m._detail.get_global_rect()
	verifier("%s : bas de page entier à l'écran" % nom, vue.encloses(Rect2(d.position, d.size)), "%s dans %s" % [str(d), str(vue)])


func _derouler() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	DisplayServer.window_set_size(Vector2i(1280, 720))
	root.size = Vector2i(1280, 720)
	m = load("res://scripts/menu/menu_equipe.gd").new()
	m.selection_depart = "lys"
	root.add_child(m)
	await _attendre(1.5)
	m._choisir_onglet(m.ONGLETS.find("Statistiques"))
	await _attendre(0.6)
	var stat_b: Button = null
	var effet_b: Button = null
	for b in m._contenu.find_children("*", "Button", true, false):
		var st := str(b.get_meta("stat", ""))
		if stat_b == null and st == "pv_max":
			stat_b = b
		if effet_b == null and st.begins_with("sp:"):
			effet_b = b
	await _survoler(stat_b, "e27_stat", "Total")
	await _survoler(effet_b, "e27_effet", "Total")
	m._choisir_onglet(m.ONGLETS.find("Voies"))
	await _attendre(0.6)
	var voie_b: Button = null
	for b in m._contenu.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")).begins_with("voie_"):
			voie_b = b
			break
	await _survoler(voie_b, "e27_voie", "Maîtrise")
	m._choisir_onglet(m.ONGLETS.find("Sac"))
	await _attendre(0.8)
	var objet_b: Button = null
	for b in m.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and str(b.get("bb")).contains("Dague"):
			objet_b = b
			break
	await _survoler(objet_b, "e27_sac", "Dague")
	# Rangée de la créature de Lys : « avant » (elle suit Lys, rangée arrière, sans choix).
	m.free()
	m = load("res://scripts/menu/menu_equipe.gd").new()
	m.selection_depart = "creature_lys"
	root.add_child(m)
	await _attendre(1.2)
	var bouton: Button = null
	for b in m._portrait.find_children("*", "Button", true, false):
		if str(b.get_meta("cle", "")) == "formation_creature_avant":
			bouton = b
	verifier("Fiche de la créature : bouton « Rangée avant »", bouton != null)
	if bouton:
		bouton.pressed.emit()
		await _attendre(0.8)
		root.get_texture().get_image().save_png(sortie + "e27_rangee_choisie.png")
	verifier("Le choix est gardé dans l'état de la créature", str(P.creature("lys").get("rangee", "")) == "avant", str(P.creature("lys").get("rangee", "-")))
	for x in root.get_children():
		if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
			x.queue_free()
	await _attendre(0.3)
	# Combat : la créature de Lys est en rangée avant.
	P.combat_groupe = "sangliers_sauvages"
	var arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	await _attendre(3.0)
	var c_lys = null
	for x in arene.combattants:
		if x.creature and str(x.maitre) == "lys":
			c_lys = x
	root.get_texture().get_image().save_png(sortie + "e27_combat.png")
	verifier("En combat, la créature de Lys est dans la rangée choisie (avant)", c_lys != null and str(c_lys.rangee) == "avant", str(c_lys.rangee) if c_lys else "absente")
	_ecrire("%d OK, %d échec(s)" % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)
