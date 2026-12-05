extends SceneTree
## Captures du menu Équipe : portrait 3D d'un héros, de sa créature, l'onglet Voies,
## le bestiaire du Codex et la fiche d'un animal (Stats, Compétences).
## Lancer : godot --path . -s res://tests/capture_menu_equipe.gd -- <dossier de sortie>
## Prend equipe_heros, equipe_creature, voies, codex, codex_stats, codex_competences,
## renommer_saisie, renommer_creature, renommer_heros, onglets_heros, codex_lexique (.png). Ne touche pas à la sauvegarde.
var n := 0
var P
var m = null
var sortie := "user://"
## Animal ouvert dans le Codex (2e argument facultatif).
var animal_codex := "renard_roux"


func _initialize():
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		sortie = args[0].trim_suffix("/").trim_suffix("\\") + "/"
	if args.size() > 1:
		animal_codex = args[1]
	DirAccess.make_dir_recursive_absolute(sortie)
	P = load("res://scripts/systeme/partie.gd")
	var Creature = load("res://scripts/creatures/creature.gd")
	P._charge = true
	P.sans_sauvegarde = true
	P.sans_rencontres = true
	P.equipe = ["aren", "kael", "lys", "sena"]
	P.drapeaux["pacte_fait"] = true
	P.drapeaux["vu_etage_1"] = true
	var betes := {"aren": "renard_roux", "kael": "ours_brun", "lys": "rainette", "sena": "chouette_effraie"}
	for h in betes:
		var cr: Dictionary = Creature.nouvelle(betes[h])
		if not cr.is_empty():
			P.etat_heros(h).creature = cr
	for a in ["renard_roux", "ours_brun", "rainette", "chouette_effraie", "heron_cendre"]:
		P.bestiaire[a] = {"vu": true, "captures": 1 if a != "heron_cendre" else 0, "lieux": ["Souchebrune"]}
	P.aller(self, "res://scenes/etages/etage_1.tscn", "")


func _process(_d):
	n += 1
	var sc = current_scene
	if sc == null or sc.get("heros") == null:
		return false
	if n == 100 and sc.has_method("ouvrir_equipe"):
		sc.ouvrir_equipe()
	if n == 120:
		for x in sc.get_children():
			if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd"):
				m = x
		if m:
			m._choisir("kael")
	if n == 200:
		_photo("equipe_heros")
		if m:
			for cle in m._c:
				if str(cle).begins_with("creature_kael") or str(cle) == "creature_kael":
					m._choisir(cle)
	if n == 280:
		_photo("equipe_creature")
		if m:
			m._choisir("kael")
			m._choisir_onglet(m.ONGLETS.find("Voies"))
	if n == 320:
		_photo("voies")
		if m:
			m._choisir_onglet(m.ONGLETS.find("Codex"))
	if n == 360:
		_photo("codex")
		if m:
			m._codex_fiche = animal_codex
			m._codex_vue = "Stats"
			m._maj_contenu()
	if n == 420:
		_photo("codex_stats")
		if m:
			m._codex_vue = "Compétences"
			m._maj_contenu()
	if n == 460:
		_photo("codex_competences")
		if m:
			for v in ["Résumé", "Éveils"]:
				m._codex_vue = v
				m._maj_contenu()
			# Renommer (P-23) : la saisie ouverte sur la fiche de Kael.
			m._codex_fiche = ""
			m._choisir("kael")
			m._choisir_onglet(0)
	if n == 500 and m:
		var bt = m.find_child("Renommer", true, false)
		if bt:
			bt.pressed.emit()
	if n == 540 and m:
		var champ = m.find_child("Champ", true, false)
		if champ:
			champ.text = "Tison"
		_photo("renommer_saisie")
		if champ:
			champ.text_submitted.emit("Tison")
	if n == 580:
		m = _menu_ouvert(sc)
		if m:
			m._choisir("creature_kael")
	if n == 620 and m:
		var bt2 = m.find_child("Renommer", true, false)
		if bt2:
			bt2.pressed.emit()
	if n == 640 and m:
		var champ2 = m.find_child("Champ", true, false)
		if champ2:
			champ2.text_submitted.emit("Grisonne")
	if n == 700:
		m = _menu_ouvert(sc)
		_photo("renommer_creature")
		if m:
			m._choisir("kael")
	if n == 760:
		_photo("renommer_heros")
		# P-222 : plus d'onglet Apparence ; d'anciens choix gardés dans la partie ne gênent rien. Onglet Pacte sur Kael,
		# le dernier de la fiche d'un héros avant ceux du groupe (Réserve…).
		var choix := {"cheveux": "noir", "yeux": "ambre", "haut": "sapin", "cape": "nuit"}
		for partie in choix:
			P.changer_apparence("kael", partie, choix[partie])
		if m:
			m._choisir_onglet(m.ONGLETS.find("Pacte"))
			m._maj_portrait()
	if n == 840:
		_photo("onglets_heros")
		# Lexique des altérations (P-29) : la fiche de la Brûlure ouverte.
		m = _menu_ouvert(sc)
		if m:
			m._codex_fiche = ""
			m._choisir_onglet(m.ONGLETS.find("Codex"))
	if n == 850 and m:
		for b in m._contenu.get_children():
			if str(b.get_meta("cle", "")) == "alteration:brulure":
				b.grab_focus()
				b.mouse_entered.emit()
				b.focus_entered.emit()
	if n == 900:
		_photo("codex_lexique")
		print("CAPTURE OK : ", sortie)
		quit()
	return false


func _menu_ouvert(sc: Node):
	for x in sc.get_children():
		if x.get_script() and str(x.get_script().resource_path).ends_with("menu_equipe.gd") and not x.is_queued_for_deletion():
			return x
	return null


func _photo(nom: String) -> void:
	var t := root.get_viewport().get_texture()
	if t and t.get_image():
		t.get_image().save_png(sortie + nom + ".png")
