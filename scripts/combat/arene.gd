extends "res://scripts/combat/arene_menus.gd"
## Arène de combat au tour par tour (prototype de l'étape 3).
## 4 héros contre un groupe d'ennemis. Ordre des tours selon la vitesse, formation
## avant / arrière, éléments d'après la « Boussole des éléments ».
## Toutes les stats, les effets et les prévisions de dégâts sont affichés.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).

func _ready() -> void:
	add_to_group("arene")
	if not Partie.simulation:
		_auto = bool(Options.valeur("combat_auto", false))
		Engine.time_scale = float(_vitesse())
	tree_exiting.connect(func(): if not Partie.simulation: Engine.time_scale = 1.0)
	graine = Partie.combat_graine if Partie.combat_graine != 0 else randi()
	Partie.combat_graine = 0
	rng.seed = graine
	Outils.installer(get_tree())
	# L'interface est dessinée pour 1280×720 et s'agrandit avec la fenêtre.
	get_tree().root.content_scale_mode = Window.CONTENT_SCALE_MODE_CANVAS_ITEMS
	get_tree().root.content_scale_aspect = Window.CONTENT_SCALE_ASPECT_EXPAND
	get_tree().root.content_scale_size = Vector2i(1280, 720)
	_creer_decor()
	_creer_equipes()
	_creer_interface()
	_maj_interface()
	cadrer_camera.call_deferred()
	_boucle_combat()


# --- Déroulement ---

func _boucle_combat() -> void:
	Sons.ambiance("")
	# Musique : celle du groupe (groupes.json › musique, ex. combat final), celle du gardien
	# (« gardien_<id> »), sinon le thème commun des gardiens ou du combat.
	var g_mus := str(Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("musique", ""))
	var gardiens_ici := combattants.filter(func(x): return not x.gardien.is_empty())
	if not gardiens_ici.is_empty():
		Sons.musique_parmi([g_mus, "gardien_" + str(gardiens_ici[0].id), "gardien"])
	else:
		Sons.musique_parmi([g_mus, "combat"])
	_ecrire("[color=#%s]Des ennemis surgissent ![/color]" % C_ENNEMI.to_html(false))
	_echo = Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("echo", {})
	if not _echo.is_empty():
		_ecrire("[color=#%s]Condition de l'Écho : vaincre %s. Sinon, il se dissipe sans rien laisser.[/color]" % [C_OR.to_html(false), str(_echo.get("condition", {}).get("texte", ""))])
	if Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("fosse_sans_fond", false):
		_ecrire("[color=#%s]Fosse sans fond : manche %d. Les blessures restent d'une manche à l'autre.[/color]" % [C_OR.to_html(false), int(Partie.drapeaux.get("fosse_sf_manche", 0)) + 1])
	await _attendre(0.8)
	if _victoire_immediate():
		return
	# P-86 : pas de combat automatique contre un gardien, un boss ou un combat spécial (le réglage reste gardé).
	if _auto and auto_interdit():
		_auto = false
		_ecrire("[color=#%s]Combat automatique interdit ici : gardien, boss ou combat spécial, à toi de jouer.[/color]" % C_GRIS.to_html(false))
		_maj_aide()
	_debut_gardiens()
	# Jauge de départ = VIT × 10 : les plus rapides ouvrent.
	for c in combattants:
		c.jauge = c.stat("vitesse") * 10.0 + float(c.get_meta("jauge_panoplie", 0.0)) + float(c.speciaux.get("jauge_depart", 0.0))
		_pouvoir_legendaire(c)
		# Veille (passif du Guérisseur) : régénération pour tout le combat.
		if float(c.speciaux.get("regen_permanent", 0.0)) > 0.0:
			c.ajouter_effet({"id": "veille", "stat": "regen", "valeur": float(c.speciaux.regen_permanent), "tours": 999}, false)
		# Alignement : Serment « Jamais en arrière », Équilibre, Serment « Cœur ferme ».
		if float(c.speciaux.get("defense_avant", 0.0)) > 0.0 and c.rangee == "avant":
			c.ajouter_effet({"id": "serment_avant", "stat": "defense", "valeur": float(c.speciaux.defense_avant), "tours": 999}, false)
		# Affixe « Pertes de Moral réduites » : s'ajoute aux autres réductions.
		if float(c.speciaux.get("moral_affixe", 0.0)) > 0.0:
			c.reduction_moral = minf(0.9, c.reduction_moral + float(c.speciaux.moral_affixe))
		if float(c.speciaux.get("equilibre_moral", 0.0)) > 0.0:
			c.reduction_moral = maxf(c.reduction_moral, float(c.speciaux.equilibre_moral))
		var cf := float(c.speciaux.get("moral_voisins", 0.0))
		if cf > 0.0:
			for x in combattants:
				if x.camp == c.camp and x.rangee == c.rangee:
					x.reduction_moral = maxf(x.reduction_moral, cf)
		# Présence (passif du Héraut) : toute l'équipe perd moins de Moral.
		var pr := float(c.speciaux.get("presence", 0.0))
		if pr > 0.0:
			for x in combattants:
				if x.camp == c.camp:
					x.reduction_moral = maxf(x.reduction_moral, pr)
	if Partie.combat_surprise:
		# Infiltration réussie : tout le groupe agit avant l'ennemi.
		Partie.combat_surprise = false
		for c in combattants:
			if c.camp == "heros":
				c.jauge = JAUGE_TOUR - 1.0 - (100.0 - c.stat("vitesse"))
			else:
				c.jauge = 0.0
		_ecrire("[color=#%s]Attaque surprise ! Le groupe frappe le premier.[/color]" % C_OR.to_html(false))
	for c in combattants:
		if c.camp == "heros" and not c.creature:
			# Contrainte du Pacte « Fortune éteinte » : aucun point de Fortune.
			fortune[str(c.id)] = 0 if Partie.contrainte("fortune_eteinte") else 1
		elif c.camp == "ennemis" and not c.sauvage and not Partie.simulation:
			var vus: Array = Partie.drapeaux.get("codex_ennemis", [])
			var base := str(c.id).get_slice("#", 0)
			if Donnees.entree("combattants", "combattants", base).size() > 0 and not base in vus:
				vus.append(base)
				Partie.drapeaux["codex_ennemis"] = vus
	while not _fini:
		var c = _prochain()
		if c == null:
			break
		c.debut_tour()
		_effets_debut(c)
		if not c.vivant():
			_verifier_fusions()
			_maj_interface()
			_verifier_fin()
			continue
		_gagner_fusion(c, 1.0, "par_tour")
		_actif = c
		_maj_ordre(c)
		_maj_interface()
		_placer_anneau(_anneau_actif, c)
		if not c.gardien.is_empty():
			_embraser(c)
			await _repousse(c)
		else:
			_repousse_flore(c)
		var perd_tour: bool = await _sonne(c)
		if not perd_tour:
			perd_tour = await _statut_bloque(c)
		if perd_tour:
			pass
		elif await _moral_debut_tour(c):
			_serment_rangee(c)
			if c.camp == "heros" and not c.allie and not await _possession(c):
				await _tour_joueur(c)
			else:
				await _tour_ennemi(c)
		c.fin_tour()
		_verifier_fusions()
		await _verifier_phases()
		_maj_interface()
		_verifier_fin()
		await _attendre(0.35)


## Avance le temps jusqu'au prochain combattant prêt et le renvoie (sa jauge repart à 0).
func _prochain():
	var vivants := combattants.filter(func(x): return x.vivant())
	if vivants.is_empty():
		return null
	var choisi = null
	var t_min := INF
	for x in vivants:
		var t: float = maxf(0.0, JAUGE_TOUR - x.jauge) / maxf(1.0, x.stat("vitesse"))
		if t < t_min - 0.000001:
			t_min = t
			choisi = x
	for x in vivants:
		x.jauge += x.stat("vitesse") * t_min
	choisi.jauge = 0.0
	return choisi


## Moral au début du tour : sous-nombre, puis Panique (vraie chance, affichée en %).
## Renvoie false si le combattant ne joue pas ce tour.
func _moral_debut_tour(c) -> bool:
	var miens := combattants.filter(func(x): return x.camp == c.camp and x.vivant()).size()
	var autres := combattants.filter(func(x): return x.camp != c.camp and x.vivant()).size()
	if miens < autres:
		c.perdre_moral(5.0)
	if c.etat_moral() != "panique":
		return true
	if rng.randf() * 100.0 >= Combattant.CHANCE_PANIQUE:
		return true
	if await _proposer_fortune(c, "%s panique et va perdre son tour (%d %%)." % [c.nom, int(Combattant.CHANCE_PANIQUE)]):
		if rng.randf() * 100.0 >= Combattant.CHANCE_PANIQUE:
			_ecrire("%s se reprend." % c.nom)
			return true
		_ecrire("La relance ne suffit pas.")
	if c.sauvage:
		c.enfui = true
		_bulle(c, "S'enfuit", C_GRIS)
		_ecrire("%s panique (%d %%) et s'enfuit." % [c.nom, int(Combattant.CHANCE_PANIQUE)])
		var t := create_tween()
		t.tween_property(c.noeud, "position:x", c.noeud.position.x - 6.0, 0.5)
		t.tween_callback(func(): c.noeud.visible = false)
	else:
		_bulle(c, "Panique", C_DEBUFF)
		_ecrire("%s panique (%d %%) et perd son tour." % [c.nom, int(Combattant.CHANCE_PANIQUE)])
	await _attendre(0.6)
	return false


func _tour_joueur(c) -> void:
	# Chaque héros a un contrôleur : « local » aujourd'hui, un joueur en ligne plus tard.
	# Une créature obéit au joueur de son héros.
	var proprio: String = c.maitre if c.creature else c.id
	if Partie.simulation and _fusion_possible(c):
		_fusionner(c)
	# Combat automatique : le héros et sa créature jouent seuls (meilleure action prévue).
	if _auto and not Partie.simulation and Partie.controleur(proprio) == "local":
		_suivre_progres_auto()
	if _auto and not Partie.simulation and Partie.controleur(proprio) == "local":
		await _attendre(0.3)
		await _executer_action(_action_auto(c))
		return
	_cat_menu = ""
	if Partie.controleur(proprio) == "local":
		_menu_competences(c)
		# P-14 : en « répéter le tour », l'ordre précédent part tout seul (après l'ouverture de l'attente ci-dessous).
		if _repeter:
			essayer_repeter.call_deferred(c)
	else:
		_ecrire("En attente de %s…" % Partie.nom_joueur(Partie.controleur(proprio)))
	var action: Dictionary = await _action_validee
	_derniers_ordres[int(action.get("acteur", -1))] = action.duplicate()
	_vider_menu()
	_fiche_panneau.visible = false
	_anneau_cible.visible = false
	await _executer_action(action)


## P-151 : le combattant marche jusqu'à l'autre rangée (place libre selon la taille des corps, comme P-150) ; son tour est fini.
func _changer_rangee(c, vers: String) -> void:
	if vers == "":
		vers = "arriere" if c.rangee == "avant" else "avant"
	c.rangee = vers
	var texte := "rangée avant" if vers == "avant" else "rangée arrière"
	_ecrire("%s passe en %s." % [c.nom, texte])
	_bulle(c, "Rangée avant" if vers == "avant" else "Rangée arrière", C_ALLIE if c.camp == "heros" else C_ENNEMI, 1.0)
	if c.noeud:
		var cote := 1.0 if c.camp == "heros" else -1.0
		var n: Node3D = c.noeud
		var depart: Vector3 = n.position
		var visee := Vector3(cote * (2.0 if vers == "avant" else 4.4), 0.0, depart.z)
		var arrivee := place_libre(n, c.camp, visee, vers)
		var t := create_tween()
		t.tween_property(n, "position", arrivee, 0.55).set_trans(Tween.TRANS_SINE)
		await t.finished
		if _camera != null:
			cadrer_camera()
	await _attendre(0.2)


## Point d'entrée unique des actions. Refuse une action invalide (mauvais tour,
## compétence inconnue, cible impossible) : un joueur distant ne peut pas tricher.
func soumettre_action(action: Dictionary) -> bool:
	var ia := int(action.get("acteur", -1))
	var ic := int(action.get("cible", -1))
	var id_comp: String = action.get("competence", "")
	if ia < 0 or ia >= combattants.size() or combattants[ia] != _actif:
		return false
	var c = combattants[ia]
	if id_comp.begins_with("objet_"):
		return _soumettre_objet(c, id_comp, ic)
	var face_equilibre: bool = c.competences.any(func(x): return id_comp in _faces_equilibre(c, str(x)))
	if not (id_comp in c.competences or id_comp in ACTIONS_COMMUNES or face_equilibre) or not COMPETENCES.has(id_comp):
		return false
	var sceau := str(action.get("sceau", ""))
	if sceau != "" and int(Partie.inventaire.get(sceau, 0)) <= 0:
		return false
	if _silence_bloque(c, id_comp):
		return false
	var comp: Dictionary = COMPETENCES[id_comp]
	if ic < 0 or ic >= combattants.size():
		return false
	var cible = combattants[ic]
	if comp.cible == "soi":
		if cible != c:
			return false
	else:
		var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
		if not cible in _cibles_valides(c, comp, camp):
			return false
	var validee := {"acteur": ia, "competence": id_comp, "cible": ic}
	# P-151 : changer de rangée vise une rangée (l'autre par défaut) ; « Répéter le tour » garde la même rangée visée,
	# et l'ordre n'est plus possible si le combattant y est déjà.
	if id_comp == "changer_rangee":
		var vers := str(action.get("rangee", "arriere" if c.rangee == "avant" else "avant"))
		if not vers in ["avant", "arriere"] or vers == c.rangee:
			return false
		validee["rangee"] = vers
	if sceau != "":
		validee["sceau"] = sceau
	_action_validee.emit(validee)
	return true


func _appel_gardien(acteur, gid: String) -> void:
	var fiche := Donnees.entree("gardiens", "gardiens", gid)
	var a: Dictionary = fiche.get("appel", {})
	_gardiens_appeles.append(gid)
	var coul := Elements.couleur(str(fiche.get("element", "neutre")))
	Sons.jouer("effet")
	_ecrire("[color=#%s]%s appelle %s ![/color] %s" % [coul.to_html(false), acteur.nom, fiche.get("nom", gid), a.get("texte", "")])
	_bulle(acteur, fiche.get("nom", gid), coul, 1.2)
	var allies := combattants.filter(func(x): return x.camp == acteur.camp and x.vivant())
	var ennemis := combattants.filter(func(x): return x.camp != acteur.camp and x.vivant())
	match str(a.get("effet", "")):
		"soin":
			for x in allies:
				var g := int(round(x.pv_max * float(a.get("valeur", 0.0))))
				x.pv = mini(x.pv_max, x.pv + g)
				_bulle(x, "+%d" % g, C_BUFF)
		"degats":
			for x in ennemis:
				var boss: bool = not x.gardien.is_empty() or Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("boss", false) and x == ennemis[0]
				var d := maxi(1, int(round(x.pv_max * float(a.get("valeur", 0.0)) * (0.5 if boss else 1.0))))
				if Partie.dieu and x.camp == "heros":
					d = 0
				x.pv = maxi(0, x.pv - d)
				_bulle(x, str(d), coul, 0.0, str(fiche.get("element", "neutre")))
				_secouer(x)
				if a.has("jauge"):
					x.jauge = maxf(0.0, x.jauge + float(a.jauge))
				if x.vivant():
					for e in a.get("effets_cible", []):
						x.ajouter_effet(e, false)
				else:
					Sons.jouer("ko")
					_moral_chute(x)
					_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), x.nom])
					if x.noeud:
						x.noeud.visible = false
		"elan":
			for x in allies:
				x.jauge = x.jauge + float(a.get("valeur", 0.0))
	if str(a.get("effet", "")) != "degats":
		for x in allies:
			for e in a.get("effets", []):
				x.ajouter_effet(e, x == acteur)
	_maj_interface()
	await _attendre(0.8)


func _soumettre_objet(c, id_comp: String, ic: int) -> bool:
	var id_objet := id_comp.trim_prefix("objet_")
	var objet := Donnees.entree("objets", "objets", id_objet)
	if c.creature or not objet.get("combat", false) or _reste_besace(c, id_objet) <= 0:
		return false
	if ic < 0 or ic >= combattants.size():
		return false
	var cible = combattants[ic]
	if not cible in _cibles_objet(c, objet):
		return false
	_action_validee.emit({"acteur": combattants.find(c), "competence": id_comp, "cible": ic})
	return true


## Cibles permises d'un objet : un allié debout (défaut), un allié à terre (Phénix), un ennemi (Bombe).
func _cibles_objet(c, objet: Dictionary) -> Array:
	match str(objet.get("cible", "allie")):
		"allie_ko":
			return combattants.filter(func(x): return x.camp == c.camp and x.pv <= 0 and not x.enfui and not x.invocation)
		"ennemi":
			return combattants.filter(func(x): return x.camp != c.camp and x.vivant())
	return combattants.filter(func(x): return x.camp == c.camp and x.vivant())


func _utiliser_objet(acteur, id_objet: String, cible) -> void:
	Sons.jouer_parmi(["objet"], 0.0)
	var objet := Donnees.entree("objets", "objets", id_objet)
	var effet: Dictionary = objet.get("effet", {})
	Partie.ajouter_objet(id_objet, -1)
	var cle_b := "%s|%s" % [acteur.id, id_objet]
	_besace_utilises[cle_b] = int(_besace_utilises.get(cle_b, 0)) + 1
	if acteur.camp == "heros":
		_echo_objets += 1
	var textes: PackedStringArray = []
	if effet.has("soin_pct"):
		var soin := _soin_recu(cible, cible.pv_max * float(effet.soin_pct) / 100.0 * (1.0 + float(acteur.speciaux.get("objets_mult", 0.0))))
		cible.pv = mini(cible.pv_max, cible.pv + soin)
		_bulle(cible, "+%d" % soin, C_BUFF)
		textes.append("+%d PV" % soin)
	if effet.has("moral"):
		cible.gagner_moral(float(effet.moral))
		_bulle(cible, "Moral +%d" % int(effet.moral), C_MORAL, 0.6)
		textes.append("Moral +%d" % int(effet.moral))
	if effet.get("bandage", false):
		var bl: Array = cible.blessures()
		if bl.is_empty():
			textes.append("aucune blessure grave à panser")
		else:
			var dern: String = str(bl[-1])
			cible.effets = cible.effets.filter(func(e): return str(e.get("blessure", "")) != dern)
			_bulle(cible, "Pansé", C_BUFF, 0.95)
			textes.append("%s pansée" % Donnees.entree("blessures", "blessures", dern).get("nom", dern))
	if effet.get("purge", false):
		cible.effets = cible.effets.filter(func(e): return not Combattant.negatif(e) or e.has("blessure"))
		_bulle(cible, "Purgé", C_BUFF, 0.95)
		textes.append("effets négatifs retirés")
	# Sel de courage : sort de la Panique (Moral remonté au seuil d'Ébranlé au moins).
	if effet.get("calme", false) and cible.etat_moral() == "panique":
		cible.moral = maxf(cible.moral, 25.0)
		textes.append("sort de la Panique")
	# Toniques : bonus de stat pendant quelques tours.
	for e in effet.get("effets", []):
		cible.ajouter_effet(e, cible == acteur)
		_bulle(cible, _tag_effet(e), C_BUFF, 1.1)
		textes.append(Combattant.texte_effet(e))
	# Phénix de cendre : ranime un allié à terre.
	if effet.has("ranime_pct"):
		cible.pv = maxi(1, int(round(cible.pv_max * float(effet.ranime_pct) / 100.0)))
		cible.effets = cible.effets.filter(func(e): return e.has("blessure"))
		cible.moral = maxf(cible.moral, 50.0)
		cible.jauge = 0.0
		if cible.noeud:
			cible.noeud.visible = true
			cible.noeud.scale = Vector3.ONE
			_animer(cible, "Idle", false)
		_bulle(cible, "Ranimé", C_BUFF, 0.95)
		textes.append("ranimé à %d PV" % cible.pv)
	# Bombe d'élément : dégâts fixes sur la rangée de la cible, sans DÉF ni RÉS, multiplicateur de la Boussole.
	if effet.has("bombe"):
		var bo: Dictionary = effet.bombe
		var el := str(bo.get("element", "neutre"))
		Sons.jouer("impact")
		for x in combattants.filter(func(y): return y.camp == cible.camp and y.vivant() and y.rangee == cible.rangee):
			var m := Elements.multiplicateur(el, x.elements)
			var d := int(round(float(bo.get("degats", 0)) * absf(m) * (1.0 + float(acteur.speciaux.get("objets_mult", 0.0)))))
			if m < 0.0:
				var g := _soin_recu(x, float(d) * Regles.PART_NOURRIT)
				x.pv = mini(x.pv_max, x.pv + g)
				_bulle(x, "+%d" % g, C_BUFF)
				textes.append("%s nourri +%d" % [x.nom, g])
				continue
			x.pv = maxi(0, x.pv - d)
			_bulle(x, str(d), C_DEBUFF)
			_secouer(x)
			textes.append("%s −%d (×%s)" % [x.nom, d, _virgule(m)])
			if not x.vivant():
				Sons.jouer("ko")
				_moral_chute(x)
				if x.noeud:
					x.noeud.visible = false
	_ecrire("%s utilise [b]%s[/b] sur %s : [color=#%s]%s[/color]. (reste %d)" % [acteur.nom, objet.get("nom", id_objet), cible.nom,
		C_BUFF.to_html(false), ", ".join(textes), int(Partie.inventaire.get(id_objet, 0))])
	_maj_interface()
	await _attendre(0.45)


## Combien de cet objet le héros peut encore sortir de sa besace ce combat (sac, emplacement, 5 par combat).
func _reste_besace(c, id_objet: String) -> int:
	if not id_objet in Voies.besace(str(c.id)):
		return 0
	var par := int(Voies.besace_regles().get("par_emplacement", 5))
	return mini(int(Partie.inventaire.get(id_objet, 0)), par - int(_besace_utilises.get("%s|%s" % [c.id, id_objet], 0)))


## Objets de la besace du héros utilisables maintenant : [[id, quantité, fiche], …].
func _objets_combat(c) -> Array:
	var liste: Array = []
	# Contrainte du Pacte « Sans repli » : aucun objet en combat.
	if Partie.contrainte("sans_repli"):
		return liste
	var table := Donnees.table("objets", "objets")
	for id in Voies.besace(str(c.id)):
		var o: Dictionary = table.get(id, {})
		var n := _reste_besace(c, str(id))
		if o.get("combat", false) and n > 0:
			liste.append([id, n, o])
	return liste


func _menu_objets(c) -> void:
	_vider_menu()
	_titre_menu.text = "%s — quel objet ?" % c.nom
	for entree in _objets_combat(c):
		var id: String = entree[0]
		var o: Dictionary = entree[2]
		var b := _bouton(o.get("nom", id), C_TEXTE, func(): _menu_cibles_objet(c, id), "×%d" % entree[1], "", Icones.objet(id))
		b.focus_entered.connect(func(): _montrer_fiche("[b]%s[/b]\n%s\n\nPrend le tour du héros." % [o.get("nom", id), o.get("desc", "")]))
	_retour = func(): _menu_competences(c)
	_bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	_focus_premier()


## La créature du héros retourne avec les portées ; la portée choisie entre à sa place, sur sa case.
func _relais(sortante, i: int) -> void:
	if i < 0 or i >= Partie.portees.size():
		return
	var maitre := str(sortante.maitre)
	var entrante: Dictionary = Partie.portees[i]
	var ancienne := Partie.creature(maitre)
	# Les blessures suivent chaque créature.
	ancienne["pv_manquants"] = maxi(0, sortante.pv_max - maxi(1, sortante.pv))
	Partie.portees[i] = ancienne
	Partie.etat_heros(maitre).creature = entrante
	# La créature qui entre prend sa propre rangée si elle en a une, sinon celle de son nouveau héros.
	var rangee_entree := Creature.rangee(entrante, str(Voies.fiche(maitre).get("rangee", sortante.rangee)))
	var f := Creature.fiche_combat(entrante, maitre, rangee_entree)
	f.competences = f.competences.filter(func(x): return COMPETENCES.has(x))
	var nouv = Combattant.creer(f)
	nouv.camp = sortante.camp
	nouv.rangee = rangee_entree
	nouv.pv = maxi(1, nouv.pv_max - int(entrante.get("pv_manquants", 0)))
	entrante.erase("pv_manquants")
	nouv.couleur = Elements.couleur(nouv.element_principal())
	nouv.jauge = 0.0
	var pos: Vector3 = sortante.noeud.position if sortante.noeud else Vector3.ZERO
	if sortante.noeud:
		sortante.noeud.queue_free()
	combattants[combattants.find(sortante)] = nouv
	_creer_visuel(nouv, pos)
	# Sa ligne dans le panneau d'équipe prend la place de l'ancienne, et sa miniature rejoint la barre d'ordre.
	var ancienne_carte: Dictionary = _cartes.get(sortante, {})
	if not ancienne_carte.is_empty():
		var vieux: Control = ancienne_carte.panneau
		var parent := vieux.get_parent()
		var rang := vieux.get_index()
		var ligne := _creer_membre(nouv)
		parent.add_child(ligne)
		parent.move_child(ligne, rang)
		vieux.queue_free()
		_cartes.erase(sortante)
	_miniatures.erase(sortante)
	_generer_miniatures([nouv])
	_ecrire("[color=#%s]%s revient avec les portées. %s prend le relais.[/color]" % [C_ALLIE.to_html(false), sortante.nom, nouv.nom])
	_bulle(nouv, "Relais", C_ALLIE, 1.0)
	Sons.jouer("effet")
	_maj_interface()
	await _attendre(0.6)


func _menu_cibles_objet(c, id: String) -> void:
	_vider_menu()
	var o := Donnees.entree("objets", "objets", id)
	_titre_menu.text = "%s — sur qui ?" % o.get("nom", id)
	for cible in _cibles_objet(c, o):
		var b := _bouton(cible.nom, C_TEXTE, func(): soumettre_action(_action(c, "objet_" + id, cible)), "%d / %d PV" % [cible.pv, cible.pv_max])
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, cible)
			_maj_cible(cible)
			_montrer_fiche(_fiche_combattant(cible)))
	_retour = func(): _menu_objets(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_objets(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


func _executer_action(action: Dictionary) -> void:
	historique.append(action)
	var acteur = combattants[action.acteur]
	if String(action.competence).begins_with("objet_"):
		await _utiliser_objet(acteur, String(action.competence).trim_prefix("objet_"), combattants[action.cible])
		return
	if String(action.competence).begins_with("relais_"):
		await _relais(acteur, int(String(action.competence).trim_prefix("relais_")))
		return
	if String(action.competence).begins_with("appel_"):
		await _appel_gardien(acteur, String(action.competence).trim_prefix("appel_"))
		return
	if String(action.competence) == "changer_rangee":
		await _changer_rangee(acteur, str(action.get("rangee", "")))
		return
	if str(action.get("sceau", "")) != "":
		acteur.set_meta("sceau", str(action.sceau))
	elif acteur.has_meta("sceau"):
		acteur.remove_meta("sceau")
	var comp: Dictionary = COMPETENCES.get(action.competence, {})
	if comp.get("zone", false):
		# Compétence de zone : touche tout le camp visé (la cible choisie d'abord).
		var cible0 = combattants[action.cible]
		var toutes := combattants.filter(func(x): return x.camp == cible0.camp and x.vivant())
		# P-151 : seulement les rangées que la zone atteint (zone_rangee, corps à corps arrêté par l'avant, règle du gardien).
		toutes = zone_permise(acteur, comp, toutes, cible0)
		toutes.erase(cible0)
		toutes.push_front(cible0)
		for x in toutes:
			if x.vivant():
				await _executer(acteur, action.competence, x)
		_lourde(acteur, comp)
		return
	var cible = combattants[action.cible]
	await _executer(acteur, action.competence, cible)
	# Double frappe (passif de la Lame) : l'attaque de base frappe parfois deux fois.
	var df := float(acteur.speciaux.get("double_frappe", 0.0))
	if df > 0.0 and action.competence == "attaque" and cible.vivant() and acteur.vivant() and rng.randf() < df:
		_bulle(acteur, "Double frappe", C_OR, 1.0)
		await _executer(acteur, "attaque", cible)
	# Écho (passif de l'Évocateur) : un sort à cible unique se relance parfois, à 50 % de puissance.
	var echo := float(acteur.speciaux.get("echo", 0.0))
	if echo > 0.0 and comp.get("type", "") == "degats" and comp.get("nature", "") == "magique" and cible.vivant() and acteur.vivant() \
			and rng.randf() < echo:
		_bulle(acteur, "Écho", Elements.couleur(acteur.element_principal()), 1.0)
		await _executer(acteur, action.competence, cible, 0.5)
	_lourde(acteur, comp)


## Compétence lourde : le prochain tour du lanceur arrive plus tard (jauge −300, moitié avec Fil de cristal).
func _lourde(acteur, comp: Dictionary) -> void:
	if comp.get("lourde", false) and acteur.vivant():
		acteur.jauge -= 300.0 * (1.0 - clampf(float(acteur.speciaux.get("lourde_reduite", 0.0)), 0.0, 1.0))


func _tour_ennemi(c) -> void:
	await _attendre(0.5)
	# Un héros possédé ou confus joue au hasard (il ne se contrôle plus).
	if c.camp == "heros" and not c.allie:
		await _tour_aleatoire(c)
		return
	if not c.gardien.is_empty() and await _charge_gardien(c):
		return
	var options := _options_ia(c)
	if not c.gardien.is_empty():
		options = _filtrer_cibles_regles(c, options)
	var choix := IA.choisir(c, options, rng)
	# P-149 : « premiere_action » d'une phase (le brame de l'Aînée, annoncé par le texte de phase) : jouée à son
	# premier tour de la phase, sur la meilleure cible ; ensuite l'IA choisit seule.
	if not c.gardien.is_empty() and c.has_meta("action_entree"):
		var id_e := str(c.get_meta("action_entree"))
		c.remove_meta("action_entree")
		var forcees := options.filter(func(o): return str(o.id) == id_e)
		if not forcees.is_empty():
			choix = forcees[0]
	if choix.is_empty():
		await _tour_aleatoire(c)
		return
	await _executer_action(_action(c, str(choix.id), choix.cible))


## Toutes les actions possibles d'un combattant joué par l'ordinateur : [{id, comp, cible, zone}].
func _options_ia(c) -> Array:
	var options: Array = []
	for id in c.competences:
		if not COMPETENCES.has(id) or _silence_bloque(c, id) or id in ["passer", "apprivoiser"]:
			continue
		var comp: Dictionary = _comp_de(c, str(id))
		if comp.get("type", "") == "capture":
			continue
		var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
		var cibles := [c] if comp.cible == "soi" else _cibles_valides(c, comp, camp)
		for x in cibles:
			var zone: Array = []
			if comp.get("zone", false):
				zone = combattants.filter(func(y): return y != x and y.camp == x.camp and y.vivant())
				zone = zone_permise(c, comp, zone, x)
			options.append({"id": str(id), "comp": comp, "cible": x, "zone": zone})
	return options


## Ancien comportement : compétence et cible au hasard (possession, confusion, secours).
func _tour_aleatoire(c) -> void:
	var possibles: Array = c.competences.filter(func(x): return not _silence_bloque(c, x))
	if possibles.is_empty():
		possibles = ["attaque"] if COMPETENCES.has("attaque") else c.competences
	var id: String = possibles[rng.randi_range(0, possibles.size() - 1)]
	var comp: Dictionary = COMPETENCES[id]
	var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
	var cibles := _cibles_valides(c, comp, camp)
	if comp.cible == "soi":
		cibles = [c]
	if cibles.is_empty():
		return
	# Évite de nourrir une cible si une autre est possible.
	if comp.type == "degats":
		var utiles := cibles.filter(func(x): return not Regles.prevoir(c, x, comp).nourrit)
		if not utiles.is_empty():
			cibles = utiles
	await _executer_action(_action(c, id, cibles[rng.randi_range(0, cibles.size() - 1)]))


# --- Expérience et apprentissage (après une victoire) ---

## Matériaux d'artisanat : Poussière de cristal (1 par ennemi vaincu), Cristal pur (élite ou gardien),
## et 8 % de chances de Noyau d'élément sur chaque ennemi d'un élément (Voies et arsenal, Gravure).
## Relique d'un gardien vaincu : donnée une fois, quel que soit son sort.
func _reliques_gardiens() -> String:
	if Partie.simulation:
		return ""
	var table: Dictionary = Donnees.valeur("butin", "reliques", {})
	var noms: PackedStringArray = []
	for c in combattants:
		if c.camp != "ennemis" or c.gardien.is_empty() or not table.has(str(c.id)):
			continue
		var id_r := str(table[str(c.id)])
		var drap := "relique_" + id_r
		if Partie.drapeaux.get(drap, false):
			continue
		Partie.drapeaux[drap] = true
		Partie.ajouter_objet(id_r, 1)
		var o := Donnees.entree("objets", "objets", id_r)
		noms.append("[b]%s[/b] : %s" % [o.get("nom", id_r), o.get("propriete", "")])
	if noms.is_empty():
		return ""
	return Icones.bb("eclats", 16, Charte.couleur("cristal")) + "[color=#%s]Relique · %s[/color]" % [Charte.couleur("cristal").to_html(false), " · ".join(noms)]


## Butin d'équipement (vrais %, Persévérance) : une ligne du récapitulatif.
func _butin_equipement(elite: bool) -> String:
	if Partie.simulation:
		return ""
	var Butin := load("res://scripts/systeme/butin.gd")
	var ennemis: Array = []
	var elite_compte := false
	for c in combattants:
		if c.camp != "ennemis" or c.enfui or c.invocation:
			continue
		var est_elite: bool = elite and not elite_compte and c.gardien.is_empty()
		if est_elite:
			elite_compte = true
		ennemis.append({"gardien": not c.gardien.is_empty(), "elite": est_elite})
	if ennemis.is_empty():
		return ""
	# Doigts agiles (Rôdeur) : chance de butin d'objet +25 % (le meilleur de l'équipe).
	var bonus := 0.0
	for x in combattants:
		if x.camp == "heros":
			bonus = maxf(bonus, float(x.speciaux.get("chance_objet", 0.0)))
	var r: Dictionary = Butin.tirer(ennemis, _numero_etage(), rng, bonus)
	var jets: PackedStringArray = []
	for j in r.jets:
		jets.append("%d %%" % int(j[1]))
	var t := Icones.bb("butin", 16, C_OR_PALE)
	if r.objets.is_empty():
		t += "[color=#%s]Aucune pièce (chances : %s) · Persévérance +%d : prochaine chance par ennemi %d %%[/color]" % [C_GRIS.to_html(false),
			", ".join(jets), r.perseverance_apres - r.perseverance_avant, int(Butin.chance("ennemi"))]
	else:
		var noms: PackedStringArray = []
		for id in r.objets:
			var o := Donnees.entree("objets", "objets", str(id))
			var Qualite = load("res://scripts/systeme/qualite.gd")
			noms.append("[b][color=#%s]%s[/color][/b] (%s · ilvl %d)" % [Qualite.hexa(str(id)), o.get("nom", id), Qualite.nom(str(id)), Qualite.ilvl(str(id))])
		t += "[color=#%s]%s[/color] [color=#%s]· chances : %s%s[/color]" % [C_OR.to_html(false), ", ".join(noms), C_GRIS.to_html(false), ", ".join(jets),
			(" (dont Persévérance +%d)" % r.perseverance_avant) if r.perseverance_avant > 0 else ""]
	return t


func _butin_artisanat(elite: bool, gardien: bool) -> PackedStringArray:
	var lignes: PackedStringArray = []
	if Partie.simulation:
		return lignes
	var gains := {}
	var chance := float(Artisanat.regles("gravure").get("chance_noyau", 8))
	for c in combattants:
		if c.camp != "ennemis" or c.enfui:
			continue
		gains["poussiere_cristal"] = int(gains.get("poussiere_cristal", 0)) + 1
		var el: String = c.element_principal()
		if el != "neutre" and rng.randf() * 100.0 < chance:
			var n := Artisanat.noyau(el)
			gains[n] = int(gains.get(n, 0)) + 1
	# Essences d'élément : butin rare, sûr sur un gardien.
	var ess: Dictionary = Donnees.valeur("butin", "essences", {})
	var elite_vu := false
	for c in combattants:
		if c.camp != "ennemis" or c.enfui or c.invocation:
			continue
		var el_e: String = c.element_principal()
		if el_e == "neutre" or Donnees.entree("objets", "objets", "essence_" + el_e).is_empty():
			continue
		var ch_e := float(ess.get("ennemi", 2))
		if not c.gardien.is_empty():
			ch_e = float(ess.get("gardien", 100))
		elif elite and not elite_vu:
			elite_vu = true
			ch_e = float(ess.get("elite", 15))
		if rng.randf() * 100.0 < ch_e:
			gains["essence_" + el_e] = int(gains.get("essence_" + el_e, 0)) + 1
	if elite or gardien:
		gains["cristal_pur"] = 2 if gardien else 1
	var textes: PackedStringArray = []
	for id in gains:
		Partie.ajouter_objet(id, int(gains[id]))
		textes.append("%s ×%d" % [Donnees.entree("objets", "objets", id).get("nom", id), int(gains[id])])
	if not textes.is_empty():
		lignes.append(", ".join(textes))
	return lignes


func _experience() -> void:
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	var xp := int(round(int(groupe.get("xp", 40)) * Partie.multiplicateur_xp))
	# Éclats : 3 × niveau par ennemi vaincu (pas pour une bête apprivoisée, qui a rejoint l'équipe).
	var eclats := 0
	for c in combattants:
		if c.camp == "ennemis" and not c.enfui:
			eclats += 3 * int(c.niveau)
	Partie.ajouter_argent(eclats)
	# Récapitulatif condensé : une ligne pour le butin, une par héros, une par créature.
	var gris := C_GRIS.to_html(false)
	var or_h := C_OR.to_html(false)
	var gardien := combattants.any(func(x): return not x.gardien.is_empty())
	var elite := str(groupe.get("menace", "")) in ["severe", "extreme"]
	var tete := Icones.bb("xp", 16, C_OR_PALE) + "[b]+%d XP[/b]   " % xp + Icones.bb("eclats", 16, Charte.couleur("cristal")) + "[color=#%s]+%d Éclats[/color] [color=#%s](%d)[/color]" % [or_h, eclats, gris, Partie.argent]
	var mats := _butin_artisanat(elite, gardien)
	if not mats.is_empty():
		tete += "   " + Icones.bb("butin", 16, C_OR) + "[color=#%s]%s[/color]" % [gris, mats[0]]
	var lignes: PackedStringArray = [tete]
	# Jetons de la Fosse (groupes.json › jetons) : la monnaie du comptoir de la Fosse.
	var jetons := int(groupe.get("jetons", 0))
	if jetons > 0:
		Partie.ajouter_objet("jeton_fosse", jetons)
		lignes.append(Icones.bb("butin", 16, C_OR) + "[color=#%s]+%d Jetons de la Fosse[/color] [color=#%s](%d)[/color]" % [or_h, jetons, gris, int(Partie.inventaire.get("jeton_fosse", 0))])
	var ligne_relique := _reliques_gardiens()
	if ligne_relique != "":
		lignes.append(ligne_relique)
	var ligne_butin := _butin_equipement(elite)
	if ligne_butin != "":
		lignes.append(ligne_butin)
	var pts := Voies.points_maitrise(_numero_etage(), elite, gardien)
	# Niveau moyen des ennemis (sans les renforts invoqués) : sert à réduire l'XP d'un groupe en avance.
	var niv_ennemis := 0.0
	var nb_ennemis := 0
	for x in combattants:
		if x.camp == "ennemis" and not x.invocation:
			niv_ennemis += float(x.niveau)
			nb_ennemis += 1
	niv_ennemis = niv_ennemis / maxf(1.0, float(nb_ennemis))
	for c in combattants:
		if c.creature or c.allie or c.camp != "heros" or Donnees.entree("combattants", "combattants", c.id).is_empty():
			continue
		var e := Voies.etat(c.id)
		var niv_avant := int(e.niveau)
		var cumul := {}
		var nb_niv := 0
		var f_xp := Rencontres.facteur_xp(niv_avant, niv_ennemis)
		var xp_h := int(round(xp * f_xp))
		for niv in Voies.gagner_xp(c.id, xp_h):
			if nb_niv == 0:
				Sons.jouer("niveau", 0.0)
			nb_niv += 1
			for st in niv.gains:
				cumul[st] = int(cumul.get(st, 0)) + int(niv.gains[st])
		var el: String = c.element_principal()
		var t := Icones.bb(el, 16, Elements.couleur(el)) + "[b]%s[/b] " % c.nom
		if nb_niv > 0:
			t += Icones.bb("niveau", 16, C_OR) + "[color=#%s][b]niv %d → %d[/b][/color]" % [or_h, niv_avant, int(e.niveau)]
		else:
			t += "niv %d" % int(e.niveau)
		t += " [color=#%s]· XP %d/%d[/color]" % [gris, int(e.xp), Voies.xp_pour_niveau_suivant(int(e.niveau))]
		if f_xp < 1.0:
			t += " [color=#%s](+%d XP, −%d %% : en avance sur ces ennemis)[/color]" % [gris, xp_h, int(round((1.0 - f_xp) * 100.0))]
		for m in Voies.gagner_maitrise(c.id, pts):
			var v := Voies.voie(m.voie)
			var suiv := Voies.rang_suivant(c.id, m.voie)
			t += "  " + Icones.bb("maitrise", 16, Charte.couleur("cristal")) + "[color=#%s]%s +%s (%d%s)[/color]" % [gris, v.get("nom", m.voie),
				str(snappedf(m.apres - m.avant, 0.01)).replace(".", ","), int(m.apres), "/%d" % int(suiv.maitrise) if not suiv.is_empty() else ""]
			if m.rang_monte:
				var ouv := Voies.ouvert(c.id, m.voie)
				var noms: PackedStringArray = []
				for a in ouv.actives:
					noms.append(str(COMPETENCES.get(Voies.face(a, c.id), {}).get("nom", a)))
				t += "\n    " + Icones.bb("rang", 16, C_OR) + "[color=#%s][b]%s %s ![/b] %s[/color]" % [or_h, v.get("nom", m.voie), Voies.nom_rang(Voies.rang(c.id, m.voie)), ", ".join(noms)]
		if nb_niv > 0:
			var g: PackedStringArray = []
			for st in Combattant.ORDRE_STATS:
				if cumul.has(st):
					g.append("%s %+d" % [Combattant.NOMS_STATS.get(st, st), cumul[st]])
			t += "\n    [color=#%s]%s · +%d points d'amélioration[/color]" % [gris, ", ".join(g), nb_niv * int(Voies.regles_amelio().get("par_niveau", 3))]
		lignes.append(t)
	var a_apprendre: Array = []  # [[id_heros, id_competence], …] une entrée par compétence apprise
	for c in combattants:
		if not c.creature:
			continue
		var etat := Partie.creature(c.maitre)
		var avant := Creature.nom(etat)
		var niv_avant := int(etat.niveau)
		var extra: PackedStringArray = []
		var f_xp_c := Rencontres.facteur_xp(niv_avant, niv_ennemis)
		var xp_c := int(round(xp * f_xp_c))
		for ev in Creature.gagner_xp(etat, xp_c):
			match ev.type:
				"eveil", "forme":
					extra.append(Icones.bb("evolution", 16, C_OR) + "[color=#%s][b]devient %s ![/b][/color]" % [or_h, ev.nom])
					Partie.Plateforme.debloquer_succes("premiere_evolution")
					if ev.type == "forme":
						Partie.Plateforme.debloquer_succes("troisieme_forme")
				"apprendre":
					a_apprendre.append([c.maitre, str(ev.get("id", ""))])
		var t := Icones.bb("faune", 16, Elements.couleur("faune")) + "[b]%s[/b] " % avant
		if int(etat.niveau) > niv_avant:
			t += Icones.bb("niveau", 16, C_OR) + "[color=#%s][b]niv %d → %d[/b][/color]" % [or_h, niv_avant, int(etat.niveau)]
		else:
			t += "niv %d" % int(etat.niveau)
		t += " [color=#%s]· XP %d/%d[/color]" % [gris, int(etat.xp), Creature.xp_pour_niveau_suivant(int(etat.niveau))]
		if f_xp_c < 1.0:
			t += " [color=#%s](+%d XP, −%d %%)[/color]" % [gris, xp_c, int(round((1.0 - f_xp_c) * 100.0))]
		for x in extra:
			t += "  " + x
		var noms_app: PackedStringArray = []
		for x in a_apprendre:
			if x[0] == c.maitre:
				noms_app.append(str(COMPETENCES.get(x[1], {}).get("nom", x[1])))
		if not noms_app.is_empty():
			t += "  " + Icones.bb("apprendre", 16, Charte.couleur("cristal")) + "[color=#%s]apprend %s[/color]" % [Charte.couleur("cristal").to_html(false), ", ".join(noms_app)]
		lignes.append(t)
	if lignes.size() == 1 and eclats == 0:
		return  # rien à montrer
	# La bannière « Victoire » s'efface pour laisser lire le récapitulatif.
	create_tween().tween_property(_banniere, "modulate:a", 0.0, 0.4)
	_montrer_fiche("\n".join(lignes))
	# Le récapitulatif reste lisible jusqu'à « Continuer » ; les choix de compétences viennent après.
	_vider_menu()
	_titre_menu.text = "Fin du combat"
	_bouton("Continuer", C_TEXTE, func(): _choix_fin.emit(""))
	_focus_premier()
	await _choix_fin
	for x in a_apprendre:
		await _choisir_competence(x[0], x[1])


## La créature apprend la compétence de sa liste (P-79). S'il reste une place, elle devient active ;
## sinon on choisit laquelle laisse sa place, en voyant le détail de chacune comparé à la nouvelle.
## Ce qui n'est pas actif reste au répertoire (menu Équipe › Créature).
func _choisir_competence(id_heros: String, choisi: String) -> void:
	var etat := Partie.creature(id_heros)
	var neuve: Dictionary = COMPETENCES.get(choisi, {})
	if etat.is_empty() or neuve.is_empty() or choisi in Creature.repertoire(etat):
		return
	if etat.competences.size() < int(Creature.reglages().get("max_competences", 6)):
		Creature.apprendre(etat, choisi)
		Journal.info("%s apprend %s." % [Creature.nom(etat), choisi])
		return
	_vider_menu()
	_titre_menu.text = "%s apprend %s · oublier quelle compétence ?" % [Creature.nom(etat), str(neuve.get("nom", choisi))]
	var texte_neuve := "[b]Nouvelle : %s[/b]\n%s\n\n%s" % [str(neuve.get("nom", choisi)), _fiche_competence(null, neuve), _texte_points(etat, choisi)]
	_montrer_fiche(texte_neuve, true)
	for id in etat.competences:
		var ancienne: Dictionary = COMPETENCES.get(id, {})
		var idc: String = id
		var b := _bouton_competence(ancienne, func(): _choix_fin.emit(idc), "", idc)
		b.focus_entered.connect(func(): _montrer_fiche(_comparer_competences(ancienne, neuve, choisi), true))
		b.mouse_entered.connect(func(): _montrer_fiche(_comparer_competences(ancienne, neuve, choisi), true))
	var garder := _bouton("Garder les anciennes (la nouvelle va au répertoire)", C_GRIS, func(): _choix_fin.emit(""))
	garder.focus_entered.connect(func(): _montrer_fiche(texte_neuve, true))
	_focus_premier()
	var oubli: String = await _choix_fin
	# Rien ne se perd : l'oubliée comme la refusée restent au répertoire.
	Creature.apprendre(etat, choisi, oubli)
	Journal.info("%s apprend %s%s." % [Creature.nom(etat), choisi, (" à la place de " + oubli) if oubli != "" else " (au répertoire)"])


## Côte à côte : la compétence qui laisserait sa place et la nouvelle.
func _comparer_competences(ancienne: Dictionary, neuve: Dictionary, id_neuve: String) -> String:
	var gris := C_GRIS.to_html(false)
	return "[b]Laisser sa place : %s[/b]\n%s\n\n[b]Pour : %s[/b]\n%s\n\n[color=#%s]L'oubliée reste au répertoire : on la remet active hors combat (menu Équipe › Créature).[/color]" % [
		str(ancienne.get("nom", "?")), _fiche_competence(null, ancienne), str(neuve.get("nom", id_neuve)), _fiche_competence(null, neuve), gris]


## Effet d'une compétence sur l'évolution : parts d'éléments avant et après.
func _texte_points(etat: Dictionary, id_comp: String) -> String:
	var copie := etat.duplicate(true)
	copie.competences = []  # pour contourner la limite pendant la simulation
	Creature.apprendre(copie, id_comp)
	var avant := ", ".join(Creature.parts(etat).map(func(x): return "%s %d %%" % [Elements.nom(x[0]), int(round(x[1] * 100))]))
	var apres := ", ".join(Creature.parts(copie).map(func(x): return "%s %d %%" % [Elements.nom(x[0]), int(round(x[1] * 100))]))
	return "[b]Évolution[/b]\nPoints d'élément maintenant : %s\nAprès : %s\n[color=#%s]%s[/color]" % [
		avant if avant != "" else "aucun", apres if apres != "" else "aucun", C_GRIS.to_html(false), Creature.description_evolution(etat)]


# --- Triche (appelé par la console) ---

func triche_gagner() -> String:
	for c in combattants:
		if c.camp == "ennemis":
			c.pv = 0
			if c.noeud:
				c.noeud.visible = false
	_maj_interface()
	_verifier_fin()
	return "Victoire forcée."


func triche_perdre() -> String:
	for c in combattants:
		if c.camp == "heros":
			c.pv = 0
	_maj_interface()
	_verifier_fin()
	return "Défaite forcée."


func triche_tuer(nom: String) -> String:
	var touches := 0
	for c in combattants:
		if c.camp == "ennemis" and c.vivant() and (nom == "" or nom == "tous" or c.nom.to_lower().begins_with(nom.to_lower())):
			c.pv = 0
			if c.noeud:
				c.noeud.visible = false
			touches += 1
			if nom == "":
				break
	_maj_interface()
	_verifier_fin()
	return "%d ennemi(s) vaincu(s)." % touches


func triche_soigner() -> String:
	for c in combattants:
		if c.camp == "heros":
			c.pv = c.pv_max
			c.effets = c.effets.filter(func(e): return e.valeur > 0.0)
	Partie.reposer()
	_maj_interface()
	return "Équipe soignée."
