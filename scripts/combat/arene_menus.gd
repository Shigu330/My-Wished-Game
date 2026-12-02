extends "res://scripts/combat/arene_regles.gd"
## Arène de combat, couche menus d'action et fiches de stats.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).
## Ce fichier ne se charge pas seul : la scène et les tests chargent arene.gd.

# --- Talons (appels vers une couche du dessus) ---

## Talon : la vraie fonction est dans arene.gd (couche du dessus).
func _menu_objets(c) -> void:
	pass

## Talon : la vraie fonction est dans arene.gd (couche du dessus).
func _objets_combat(c) -> Array:
	return []

## Talon : la vraie fonction est dans arene.gd (couche du dessus).
func soumettre_action(action: Dictionary) -> bool:
	return false


## Talon : redéfini dans arene.gd (cibles permises d'un objet), pour « Répéter le tour » (P-14).
func _cibles_objet(_c, _objet: Dictionary) -> Array:
	return []


# --- Déroulement ---

## Gardiens Libérés qu'on peut encore appeler dans ce combat (seulement contre un boss).
func gardiens_appelables() -> Array:
	if not Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("boss", false):
		return []
	var l: Array = []
	for g in Partie.SORTS_GARDIENS:
		if str(Partie.drapeaux.get(g, "")) == "libere" and not g in _gardiens_appeles \
				and not Donnees.entree("gardiens", "gardiens", g).is_empty():
			l.append(g)
	return l


func _menu_relais(c) -> void:
	_vider_menu()
	_titre_menu.text = "%s — qui prend le relais ?" % c.nom
	for i in Partie.portees.size():
		var p: Dictionary = Partie.portees[i]
		var ii: int = i
		var f := Creature.fiche_combat(p, str(c.maitre), Creature.rangee(p, str(Voies.fiche(str(c.maitre)).get("rangee", "avant"))))
		var pvm := int(f.get("pv_max", 1))
		var pv := pvm - int(p.get("pv_manquants", 0))
		var el := str(Creature.elements(p)[0])
		var b := _bouton(Creature.nom(p), Elements.couleur(el) if el != "neutre" else C_TEXTE, func():
			_action_validee.emit({"acteur": combattants.find(c), "competence": "relais_%d" % ii, "cible": combattants.find(c)}),
			"niv %d · %d / %d PV" % [int(p.niveau), pv, pvm], el if el != "neutre" else "")
		b.focus_entered.connect(func(): _montrer_fiche("[b]%s[/b] · niveau %d\n%s" % [Creature.nom(p), int(p.niveau), Creature.description_evolution(p)]))
	_retour = func(): _menu_competences(c)
	_bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	_focus_premier()


func _action(acteur, id_comp: String, cible) -> Dictionary:
	return {"acteur": combattants.find(acteur), "competence": id_comp, "cible": combattants.find(cible)}


# --- Menus ---

## Genre d'une action, pour ranger le menu.
func _categorie(comp: Dictionary, id: String) -> String:
	if id in ACTIONS_COMMUNES:
		return "Défense"
	match str(comp.get("type", "")):
		"degats":
			return "Sorts" if comp.get("nature", "physique") == "magique" else "Attaques"
		"soin", "relever":
			return "Soins"
		"capture":
			return ""
		"effet":
			if comp.get("cible", "") == "ennemi":
				return "Entraves"
			for e in comp.get("effets", []):
				if str(e.get("stat", "")) in ["parade", "provoque", "protege", "defense", "resistance", "esquive", "bouclier", "renvoi", "egide"] \
						and comp.get("cible", "") == "soi":
					return "Défense"
			return "Soutien"
	return "Soutien"


func _menu_competences(c) -> void:
	_vider_menu()
	# P-14 : le bouton « Répéter le tour » (même chose que la touche), dès qu'il y a des ordres à rejouer.
	if not _derniers_ordres.is_empty():
		var br := _bouton("Répéter le tour", C_TEXTE, func(): lancer_repeter(), Controles.touche("repeter_tour"))
		br.set_meta("cle", "repeter_tour")
	var par_cat := {}
	var apprivoiser: Array = []
	for id in c.competences + ACTIONS_COMMUNES:
		if not COMPETENCES.has(id) or (id in ACTIONS_COMMUNES and id in par_cat.get("Défense", [])):
			continue
		var cat := _categorie(_comp_de(c, id), id)
		if cat == "":
			apprivoiser.append(id)
			continue
		if not par_cat.has(cat):
			par_cat[cat] = []
		if not id in par_cat[cat]:
			par_cat[cat].append(id)
	if _cat_menu != "" and par_cat.has(_cat_menu):
		_menu_categorie(c, _cat_menu, par_cat[_cat_menu])
		return
	_cat_menu = ""
	_titre_menu.text = "%s — que faire ?" % c.nom
	for cat in CATEGORIES:
		if not par_cat.has(cat):
			continue
		var liste: Array = par_cat[cat]
		var nom_cat: String = cat
		var bloques := liste.filter(func(x): return _silence_bloque(c, x)).size()
		var droite := "%d" % liste.size() + (" · %d muette%s" % [bloques, "s" if bloques > 1 else ""] if bloques > 0 else "")
		var b := _bouton(cat, C_TEXTE, func():
			_cat_menu = nom_cat
			_menu_competences(c), droite)
		b.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_maj_cible(null)
			var noms: PackedStringArray = []
			for x in liste:
				noms.append(str(_comp_de(c, x).get("nom", x)))
			_montrer_fiche("[b]%s[/b]\n%s\n\n%s\n\n%s" % [nom_cat, SENS_CATEGORIES.get(nom_cat, ""), " · ".join(noms), _fiche_combattant(c)]))
	for id in apprivoiser:
		var comp_a: Dictionary = _comp_de(c, id)
		var ida: String = id
		var ba := _bouton_competence(comp_a, func(): _menu_cibles(c, ida), "", ida)
		ba.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_competence(c, comp_a)
			_maj_cible(null)
			_montrer_fiche(_fiche_competence(c, comp_a) + "\n\n" + _fiche_combattant(c)))
	_c_au_menu = c
	# Fusion : jauge pleine, la créature debout. Ne prend pas le tour.
	if _fusion_possible(c):
		var ap := _apercu_fusion(c)
		var bf := _bouton("Fusion · %s" % ap.nom, C_FUSION, func():
			_fusionner(c)
			_menu_competences(c), "ne prend pas le tour")
		bf.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_montrer_fiche("[b][color=#%s]Fusion · %s[/color][/b]\n%s et %s ne font plus qu'un pendant %d actions du héros (celle-ci comprise). La créature quitte le terrain le temps de la fusion.\n%s\n%s" % [
				C_FUSION.to_html(false), ap.nom, c.nom, ap.creature, int(Donnees.valeur("fusion", "duree", 3)), ap.desc,
				"Même rôle que la créature : fusion +%d %%." % int(round(float(Donnees.valeur("fusion", "meme_role", 0.2)) * 100)) if ap.meme else "Rôles différents : la jauge s'est remplie 15 % plus vite."]))
	# Combat de boss : un gardien Libéré répond à l'appel, une fois par combat.
	if not c.creature:
		for g in gardiens_appelables():
			var gid: String = g
			var fiche := Donnees.entree("gardiens", "gardiens", gid)
			var bg := _bouton("Appeler %s" % fiche.get("nom", gid), Elements.couleur(str(fiche.get("element", "neutre"))),
				func(): _action_validee.emit({"acteur": combattants.find(c), "competence": "appel_" + gid, "cible": combattants.find(c)}),
				"gardien", str(fiche.get("element", "")))
			bg.focus_entered.connect(func():
				_anneau_cible.visible = false
				_apercu_panneau.visible = false
				_montrer_fiche("[b]Appeler %s[/b] · gardien Libéré, une fois par combat de boss. Prend le tour.\n%s" % [fiche.get("nom", gid), fiche.get("appel", {}).get("texte", "")]))
	# Relais : la créature d'un héros laisse sa place à une créature portée (prend le tour).
	if c.creature and c.camp == "heros" and not c.allie and not Partie.portees.is_empty() and not Partie.simulation:
		var rb := _bouton("Relais", C_TEXTE, func(): _menu_relais(c), "%d portée%s" % [Partie.portees.size(), "s" if Partie.portees.size() > 1 else ""])
		rb.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_montrer_fiche("[b]Relais[/b]\nUne créature portée prend la place de %s, qui retourne avec les portées. Prend le tour." % c.nom))
	if not c.creature and not _objets_combat(c).is_empty():
		var sac := _bouton("Objets", C_TEXTE, func(): _menu_objets(c))
		sac.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_panneau.visible = false
			_montrer_fiche("[b]Objets[/b]\nUtiliser un objet du sac sur un allié. Prend le tour."))
	var ins := _bouton("Inspecter les combattants", C_GRIS, func(): _menu_inspecter(c))
	ins.focus_entered.connect(func():
		_anneau_cible.visible = false
		_apercu_panneau.visible = false
		_montrer_fiche("[b]Inspecter[/b]\nVoir toutes les stats de chaque combattant, effets compris."))
	_focus_premier()


## Les actions d'une catégorie, chacune avec sa prévision complète au survol.
func _menu_categorie(c, cat: String, liste: Array) -> void:
	_titre_menu.text = "%s — %s" % [c.nom, cat.to_lower()]
	for id in liste:
		var comp: Dictionary = _comp_de(c, id)
		var idc: String = id
		var touche := ""
		if id in ACTIONS_COMMUNES:
			touche = Controles.touche("se_defendre" if id == "defendre" else "passer")
		var b := _bouton_competence(comp, func(): _menu_cibles(c, idc), touche, idc)
		if _silence_bloque(c, id):
			b.disabled = true
			b.tooltip_text = "Silence : pas de sort, de soin ni de chant."
		b.focus_entered.connect(func():
			_anneau_cible.visible = false
			_apercu_competence(c, comp)
			_maj_cible(c if comp.get("cible", "") == "soi" else null)
			_montrer_fiche(_fiche_competence(c, comp) + "\n\n" + _fiche_combattant(c)))
		# Équilibre (héros neutre) : une fois par combat, la face Bon ou Chaos de cette compétence.
		for fid in _faces_equilibre(c, id):
			var fcomp: Dictionary = _comp_de(c, fid)
			var fidc: String = fid
			var bf := _bouton_competence(fcomp, func(): _menu_cibles(c, fidc), "⇄ " + ("Bon" if Alignement.face_de(fid) == "bon" else "Chaos"), fidc)
			bf.focus_entered.connect(func():
				_apercu_competence(c, fcomp)
				_montrer_fiche(_fiche_competence(c, fcomp) + "\n\n[color=#%s]Équilibre : utilisable une fois par combat.[/color]" % C_OR.to_html(false)))
	_c_au_menu = c
	_retour = func():
		_cat_menu = ""
		_menu_competences(c)
	_bouton("← Retour", C_GRIS, func():
		_cat_menu = ""
		_menu_competences(c))
	_focus_premier()


func _menu_cibles(c, id: String) -> void:
	var comp: Dictionary = _comp_de(c, id)
	if comp.cible == "soi":
		soumettre_action(_action(c, id, c))
		return
	_vider_menu()
	_titre_menu.text = "%s — sur qui ?" % comp.nom
	var camp := "heros" if comp.cible in ["allie", "allie_ko"] else "ennemis"
	for cible in _cibles_valides(c, comp, camp):
		var r := Regles.prevoir(c, cible, comp)
		var resume := ""
		var col := C_TEXTE
		match comp.type:
			"degats":
				if r.nourrit:
					resume = "+%d PV" % r.min
					col = C_BUFF
				else:
					resume = "%d–%d · %d %%" % [r.min, r.max, int(r.touche)]
					if r.mult > 1.0:
						col = Elements.couleur(comp.element).lightened(0.3)
					elif r.mult < 1.0:
						col = C_GRIS
			"soin":
				resume = "+%d PV" % r.min
				col = C_BUFF
			"relever":
				resume = "ranimer · %d %% PV" % int(comp.get("pv_pct", 30))
				col = C_BUFF
			"capture":
				# Un bouton par sceau possédé (et à mains nues), chacun avec sa vraie chance.
				for sc in _sceaux_possedes():
					var comp_s := comp.duplicate()
					comp_s.sceau = sc
					var rs := Regles.prevoir(c, cible, comp_s)
					var nom_s := "à mains nues" if sc == "" else "%s ×%d" % [Donnees.entree("objets", "objets", sc).get("nom", sc), int(Partie.inventaire.get(sc, 0))]
					var sc_c: String = sc
					var bs := _bouton("%s · %s" % [cible.nom, nom_s], C_BUFF if rs.touche >= 50.0 else C_TEXTE, func():
						var act := _action(c, id, cible)
						if sc_c != "":
							act["sceau"] = sc_c
						soumettre_action(act), "%d %%" % int(round(rs.touche)))
					var cible_s = cible
					bs.focus_entered.connect(func():
						_placer_anneau(_anneau_cible, cible_s)
						_maj_cible(cible_s)
						_apercu_cible(c, cible_s, comp_s, rs)
						_montrer_fiche(Regles.detail(c, cible_s, comp_s, rs) + "\n\n" + _fiche_combattant(cible_s)))
				continue
		var b := _bouton(cible.nom, col, func(): soumettre_action(_action(c, id, cible)), resume)
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, cible)
			_maj_cible(cible)
			_apercu_cible(c, cible, comp, r)
			_montrer_fiche(Regles.detail(c, cible, comp, r) + "\n\n" + _fiche_combattant(cible)))
	# P-151 : les cibles hors de portée restent visibles, grisées, avec la raison.
	if comp.cible == "ennemi":
		var permises := _cibles_valides(c, comp, camp)
		for cible in combattants.filter(func(x): return x.camp == camp and x.vivant() and not x in permises):
			var raison := raison_hors_portee(c, comp, cible)
			var bx := _bouton(cible.nom, C_GRIS, func(): pass, "hors de portée")
			bx.disabled = true
			var cible_x = cible
			var texte_x := "[color=#%s]%s[/color]\n\n%s" % [C_GRIS.to_html(false), raison, _fiche_combattant(cible_x)]
			bx.focus_entered.connect(func():
				_placer_anneau(_anneau_cible, cible_x)
				_maj_cible(cible_x)
				_montrer_fiche(texte_x))
			bx.mouse_entered.connect(func(): _montrer_fiche(texte_x))
	_retour = func(): _menu_competences(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


## Sceaux de Pacte dans le sac (et "" pour à mains nues).
func _sceaux_possedes() -> Array:
	var l: Array = [""]
	var table := Donnees.table("objets", "objets")
	for id in Partie.inventaire:
		if table.get(id, {}).has("sceau") and int(Partie.inventaire[id]) > 0:
			l.append(str(id))
	return l


func _menu_inspecter(c) -> void:
	_vider_menu()
	_titre_menu.text = "Inspecter"
	for x in combattants:
		if not x.vivant():
			continue
		var b := _bouton(x.nom, C_ALLIE if x.camp == "heros" else C_ENNEMI, func(): pass)
		b.focus_entered.connect(func():
			_placer_anneau(_anneau_cible, x)
			_maj_cible(x)
			_montrer_fiche(_fiche_combattant(x), true))
	_retour = func(): _menu_competences(c)
	var retour := _bouton("← Retour", C_GRIS, func(): _menu_competences(c))
	retour.focus_entered.connect(func(): _anneau_cible.visible = false)
	_focus_premier()


## Ligne de compétence : symbole et nom à la couleur de son élément, liseré de la même couleur au focus.
func _bouton_competence(comp: Dictionary, action: Callable, droite := "", id := "") -> Button:
	var coul := _couleur_comp(comp)
	var e: String = comp.get("element", "neutre")
	var b := _bouton(comp.nom, coul.lightened(0.1) if e != "neutre" else C_TEXTE, action, droite, e, Icones.competence(id) if id != "" else null)
	var on := StyleBoxFlat.new()
	on.bg_color = Color(coul, 0.22)
	on.border_width_left = 3
	on.border_color = coul
	for etat in ["focus", "hover", "pressed"]:
		b.add_theme_stylebox_override(etat, on)
	return b


func _basculer_vitesse() -> void:
	var v: int = {1: 2, 2: 4, 4: 1}.get(_vitesse(), 1)
	Options.changer("combat_vitesse", v)
	Options.changer("combat_x2", v >= 2)
	Engine.time_scale = float(v)
	_ecrire("[color=#%s]Vitesse du combat : ×%d.[/color]" % [C_GRIS.to_html(false), v])
	_maj_aide()


func _suivre_progres_auto() -> void:
	var pv := 0.0
	for x in combattants:
		if x.camp != "heros" and x.vivant():
			pv += float(x.pv)
	if pv < _auto_pv_min - 0.5:
		_auto_pv_min = pv
		_auto_sans_progres = 0
		return
	_auto_sans_progres += 1
	if _auto_sans_progres >= AUTO_TOURS_SANS_PROGRES:
		_auto = false
		_auto_sans_progres = 0
		_auto_pv_min = INF
		_ecrire("[color=#%s]Combat automatique arrêté : l'ennemi n'a rien perdu depuis %d tours. À toi de jouer.[/color]" % [C_GRIS.to_html(false), AUTO_TOURS_SANS_PROGRES])
		_maj_aide()


func _basculer_auto() -> void:
	if not _auto and auto_interdit():
		_ecrire("[color=#%s]Combat automatique interdit ici : gardien, boss ou combat spécial, à toi de jouer.[/color]" % C_GRIS.to_html(false))
		return
	_auto = not _auto
	_auto_sans_progres = 0
	_auto_pv_min = INF
	Options.changer("combat_auto", _auto)
	_ecrire("[color=#%s]Combat automatique : %s.[/color]" % [C_GRIS.to_html(false), "oui" if _auto else "non"])
	_maj_aide()
	# Si un héros attend une décision, il joue tout de suite.
	if _auto and _c_au_menu != null:
		var c = _c_au_menu
		soumettre_action(_action_auto(c))


## La meilleure action prévue : soigner un allié sous 50 % s'il le peut, sinon les dégâts moyens les plus hauts
## (chance de toucher comprise), sinon un effet. Mêmes règles que le joueur : rien n'est triché.
## P-14 « Répéter le tour » : chaque héros et créature rejoue son ordre du tour précédent, jusqu'à ce que
## chacun ait rejoué une fois. Un ordre est revalidé comme si le joueur le donnait (mêmes règles, mêmes coûts) :
## cible tombée → la cible du même camp la plus proche ; ordre impossible → le menu reste ouvert sur ce
## personnage et le mode s'arrête. Aucune aide en plus.
func lancer_repeter() -> void:
	if _derniers_ordres.is_empty():
		_ecrire("[color=#%s]Rien à répéter : aucun ordre au tour précédent.[/color]" % C_GRIS.to_html(false))
		return
	_repeter = true
	_repetes = {}
	essayer_repeter(_c_au_menu)


## Tente de rejouer l'ordre précédent de « c » (dont c'est le tour). Rend vrai si l'ordre est parti.
func essayer_repeter(c) -> bool:
	if not _repeter or c == null:
		return false
	var i := combattants.find(c)
	if _repetes.has(i):
		# Tout le monde a rejoué : le tour répété est fini, le joueur reprend la main.
		_repeter = false
		_repetes = {}
		return false
	var action := ordre_rejoue(c)
	if not action.is_empty() and soumettre_action(action):
		_repetes[i] = true
		return true
	_repeter = false
	_repetes = {}
	_ecrire("[color=#%s]Répéter le tour : l'ordre de %s n'est plus possible, à toi de choisir.[/color]" % [C_GRIS.to_html(false), c.nom])
	return false


## L'ordre précédent de « c », la cible remplacée par la plus proche du même camp si elle n'est plus valable.
## {} si « c » n'a pas d'ordre à rejouer.
func ordre_rejoue(c) -> Dictionary:
	var i := combattants.find(c)
	if not _derniers_ordres.has(i):
		return {}
	var a: Dictionary = (_derniers_ordres[i] as Dictionary).duplicate()
	var id_comp := str(a.get("competence", ""))
	var valides: Array = []
	if id_comp.begins_with("objet_"):
		valides = _cibles_objet(c, Donnees.entree("objets", "objets", id_comp.trim_prefix("objet_")))
	elif COMPETENCES.has(id_comp):
		var comp: Dictionary = COMPETENCES[id_comp]
		if comp.cible == "soi":
			valides = [c]
		else:
			var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
			valides = _cibles_valides(c, comp, camp)
	var ic := int(a.get("cible", -1))
	var ancienne = combattants[ic] if ic >= 0 and ic < combattants.size() else null
	if ancienne != null and ancienne in valides:
		return a
	if valides.is_empty():
		return a  # la validation refusera : le menu s'ouvrira sur ce personnage
	var choix = valides[0]
	if ancienne != null and ancienne.noeud != null:
		var d := INF
		for x in valides:
			if x.noeud != null and x.camp == ancienne.camp and (x.noeud as Node3D).position.distance_to((ancienne.noeud as Node3D).position) < d:
				d = (x.noeud as Node3D).position.distance_to((ancienne.noeud as Node3D).position)
				choix = x
	a["cible"] = combattants.find(choix)
	return a


func _action_auto(c) -> Dictionary:
	var meilleur := {}
	var score_max := -1.0
	for id in c.competences:
		if not COMPETENCES.has(id) or _silence_bloque(c, id) or id == "passer":
			continue
		var comp: Dictionary = _comp_de(c, str(id))
		if comp.get("type", "") in ["capture", "relever"]:
			continue
		var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
		var cibles := [c] if comp.cible == "soi" else _cibles_valides(c, comp, camp)
		for x in cibles:
			var score := 0.0
			match str(comp.type):
				"degats":
					var r := Regles.prevoir(c, x, comp)
					if r.nourrit:
						continue
					score = float(r.get("moyenne", r.min)) * float(r.touche) / 100.0 * (float(cibles.size()) if comp.get("zone", false) else 1.0)
				"soin":
					if float(x.pv) < x.pv_max * 0.5:
						score = float(Regles.prevoir(c, x, comp).min) * 2.0
				"effet":
					score = 1.0
				_:
					score = 0.5 if id == "defendre" else 0.0
			if score > score_max:
				score_max = score
				meilleur = _action(c, str(id), x)
	if meilleur.is_empty():
		meilleur = _action(c, "defendre" if "defendre" in c.competences else "passer", c)
	return meilleur


func _unhandled_input(event: InputEvent) -> void:
	if event.is_pressed() and not event.is_echo() and not _fini:
		if InputMap.has_action("vitesse_combat") and event.is_action_pressed("vitesse_combat"):
			get_viewport().set_input_as_handled()
			_basculer_vitesse()
			return
		if InputMap.has_action("combat_auto") and event.is_action_pressed("combat_auto"):
			get_viewport().set_input_as_handled()
			_basculer_auto()
			return
		if _c_au_menu != null and InputMap.has_action("repeter_tour") and event.is_action_pressed("repeter_tour"):
			get_viewport().set_input_as_handled()
			lancer_repeter()
			return
	if _c_au_menu != null and event.is_pressed() and not event.is_echo():
		var raccourci := ""
		if InputMap.has_action("se_defendre") and event.is_action_pressed("se_defendre"):
			raccourci = "defendre"
		elif InputMap.has_action("passer") and event.is_action_pressed("passer"):
			raccourci = "passer"
		elif InputMap.has_action("changer_rangee") and event.is_action_pressed("changer_rangee"):
			raccourci = "changer_rangee"
		if raccourci != "":
			get_viewport().set_input_as_handled()
			var c = _c_au_menu
			soumettre_action(_action(c, raccourci, c))
			return
	if InputMap.has_action("carte") and event.is_action_pressed("carte") and not _fini:
		get_viewport().set_input_as_handled()
		_details = not _details
		_fiche_panneau.visible = _details
		return
	var annuler: bool = event.is_action_pressed("ui_cancel") or (
		event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_RIGHT)
	if annuler and _retour.is_valid():
		get_viewport().set_input_as_handled()
		Sons.jouer("ui_retour", 0.0)
		_retour.call()


# --- Fiches (stats complètes) ---

func _fiche_competence(c, comp: Dictionary) -> String:
	var coul := _couleur_comp(comp).to_html(false)
	var t := "[color=#%s][b]● %s[/b][/color]   " % [coul, comp.nom]
	var morceaux: PackedStringArray = []
	match comp.type:
		"degats":
			morceaux.append("Dégâts %s" % ("magiques (MAG / RÉS)" if comp.nature == "magique" else "physiques (ATQ / DÉF)"))
			morceaux.append("Puissance %.1f" % comp.puissance)
		"soin":
			morceaux.append("Soin, puissance %.1f" % comp.puissance)
		"effet":
			morceaux.append("Effet")
		"rangee":
			morceaux.append("Formation · coûte le tour")
	if comp.get("element", "neutre") != "neutre":
		morceaux.append("Élément %s" % Elements.nom(comp.element))
	if comp.has("portee"):
		morceaux.append("Corps à corps" if comp.portee == "melee" else "À distance")
	t += "\n" + " · ".join(morceaux)
	# P-151 : ce que la compétence atteint, en clair, selon la formation.
	t += "\n" + portee_texte(c, comp)
	t += "\n[color=#%s]%s[/color]" % [C_GRIS.to_html(false), comp.desc]
	if comp.type == "effet":
		for e in comp.effets:
			t += "\n• " + Combattant.texte_effet(e)
	if comp.type == "rangee":
		t += "\n" + _texte_rangees(c)
	return t


## P-151 : ce que change la rangée, en vrais %, pour ce combattant (infobulle de « Changer de rangée »).
func _texte_rangees(c) -> String:
	var vers := "arrière" if c.rangee == "avant" else "avant"
	var t := "Maintenant : rangée %s → passe en rangée %s." % ["avant" if c.rangee == "avant" else "arrière", vers]
	t += "\n• Rangée avant : 100 % des coups au corps à corps adverses peuvent te viser."
	t += "\n• Rangée arrière : 0 % des coups au corps à corps adverses tant qu'un allié tient la rangée avant ; une arme à allonge t'atteint quand même (lance à 75 % des dégâts, arc à 100 %) ; les coups à distance et les zones à distance t'atteignent à 100 %."
	t += "\n• Tes propres coups ne changent pas avec ta rangée."
	if float(c.speciaux.get("defense_avant", 0.0)) > 0.0:
		t += "\n• Ton serment : DÉF +%d %% en rangée avant." % int(round(float(c.speciaux.defense_avant) * 100.0))
	return t


func _fiche_combattant(c) -> String:
	var titre_col := (C_ALLIE if c.camp == "heros" else C_ENNEMI).to_html(false)
	var elems := ", ".join(c.elements.map(func(e): return "[color=#%s]%s[/color]" % [Elements.couleur(e).to_html(false), Elements.nom(e)]))
	var t := "[color=#%s][b]%s[/b][/color]  %s · %s · rangée %s\n" % [
		titre_col, c.nom, c.role.capitalize(), elems, "avant" if c.rangee == "avant" else "arrière"]
	if not c.traits.is_empty() or c.variante != "":
		t += "[color=#%s]%s[/color]\n" % [C_OR.to_html(false), Creature.description_traits({"traits": c.traits, "variante": c.variante})]
	if _proprio_fortune(c) != "":
		t += "Fortune : %d relance%s pour ce combat (partagée avec %s)\n" % [int(fortune.get(_proprio_fortune(c), 0)),
			"" if int(fortune.get(_proprio_fortune(c), 0)) <= 1 else "s", "sa créature" if not c.creature else _proprio_fortune(c).capitalize()]
	if c.creature:
		t += "Créature de %s · niveau %d" % [c.maitre.capitalize(), c.niveau]
		if not c.bonus_elements.is_empty():
			var bonus: PackedStringArray = []
			for e in c.bonus_elements:
				bonus.append("%s %+d %%" % [Elements.nom(e), int(round(c.bonus_elements[e] * 100))])
			t += " · puissance " + ", ".join(bonus)
		t += "\n"
	t += "[table=4]"
	t += "[cell][color=#%s]Stat   [/color][/cell][cell][color=#%s]Base   [/color][/cell][cell][color=#%s]Effets   [/color][/cell][cell][color=#%s]Final[/color][/cell]" % [
		C_GRIS.to_html(false), C_GRIS.to_html(false), C_GRIS.to_html(false), C_GRIS.to_html(false)]
	for s in Combattant.ORDRE_STATS:
		var nom: String = Combattant.NOMS_STATS[s]
		var b: float = c.base(s)
		var m: float = c.modificateur(s)
		var f: float = c.stat(s)
		var plate: bool = s in Combattant.STATS_PLATES
		var suffixe := " %" if plate else ""
		var mod_txt := "—"
		var col := C_TEXTE.to_html(false)
		if m != 0.0:
			mod_txt = ("%+d pts" % int(m)) if plate else ("%+d %%" % int(round(m * 100.0)))
			col = (C_BUFF if m > 0.0 else C_DEBUFF).to_html(false)
		var base_txt := "%d/%d" % [c.pv, c.pv_max] if s == "pv_max" else "%d%s" % [int(b), suffixe]
		var fin_txt := "%d/%d" % [c.pv, c.pv_max] if s == "pv_max" else "%d%s" % [int(round(f)), suffixe]
		t += "[cell]%s[/cell][cell]%s[/cell][cell][color=#%s]%s[/color][/cell][cell][color=#%s][b]%s[/b][/color][/cell]" % [
			nom, base_txt, col, mod_txt, col, fin_txt]
	t += "[/table]"
	var em: String = c.etat_moral()
	var col_m := (C_TEXTE if em == "normal" else C_DEBUFF).to_html(false)
	t += "\n[color=#%s]Moral %d / 100 · %s[/color]" % [col_m, int(round(c.moral)), _texte_moral(em)]
	t += "[color=#%s]  (Ébranlé sous %d : ATQ et MAG −%d %%, PRÉ −%d pts · Panique sous %d : %d %% de chances de perdre son tour · VOL %d réduit chaque perte de %d %%)[/color]" % [
		C_GRIS.to_html(false), Combattant.MORAL_EBRANLE, int(Combattant.MALUS_EBRANLE * 100), int(Combattant.MALUS_EBRANLE * 100),
		Combattant.MORAL_PANIQUE, Combattant.CHANCE_PANIQUE, int(c.stat("volonte")), int(round(100.0 - 10000.0 / (100.0 + c.stat("volonte"))))]
	if c.effets.is_empty():
		t += "\n[color=#%s]Aucun effet actif.[/color]" % C_GRIS.to_html(false)
	else:
		for e in c.effets:
			var col := Alterations.couleur(e).to_html(false)
			t += "\n%s[color=#%s]%s[/color]" % [Alterations.bb(e, 16), col, Combattant.texte_effet(e)]
	return t
