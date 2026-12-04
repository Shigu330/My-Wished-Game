extends "res://scripts/combat/arene_gardiens.gd"
## Arène de combat, couche règles : calcul des coups, réactions entre éléments, statuts, fusion héros + créature.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).
## Ce fichier ne se charge pas seul : la scène et les tests chargent arene.gd.


# --- Déroulement ---

## Joue à l'écran les événements rendus par le moteur de combat (journal, bulles, chute).
func _jouer_evenements(ev: Array) -> void:
	var teintes := {"or": C_OR, "buff": C_BUFF, "debuff": C_DEBUFF, "gris": C_GRIS, "texte": C_TEXTE, "allie": C_ALLIE, "fusion": C_FUSION, "moral": C_MORAL, "reaction": Color(1.0, 0.85, 0.45)}
	for e in ev:
		var c = e.get("c")
		match str(e.quoi):
			"journal":
				var t := str(e.texte)
				_ecrire(t if not e.has("teinte") else "[color=#%s]%s[/color]" % [(teintes.get(e.teinte, C_TEXTE) as Color).to_html(false), t])
			"bulle":
				_bulle(c, str(e.texte), teintes.get(e.get("teinte", "texte"), C_TEXTE), float(e.get("hauteur", 0.0)))
			"bulle_effet":
				_bulle(c, _tag_effet(e.effet), teintes.get(e.get("teinte", "texte"), C_TEXTE), float(e.get("hauteur", 0.0)))
			"cache":
				if c.noeud:
					c.noeud.visible = false
			"secouer":
				_secouer(c)
			"son":
				Sons.jouer(str(e.nom))
			"info":
				Journal.info(str(e.texte))
			"tombe":
				Sons.jouer("ko")
				_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), c.nom])
				if c.noeud:
					c.noeud.visible = false


## Moral quand un combattant tombe : règle dans le moteur (moteur_combat.gd).
func _moral_chute(tombe) -> void:
	moteur.moral_chute(tombe)


# --- Règles ---

## Cibles valides (provocation, rangées, allonge, relever) : règle dans le moteur.
func _cibles_valides(acteur, comp: Dictionary, camp_cible: String) -> Array:
	return moteur.cibles_valides(acteur, comp, camp_cible)


func _executer(acteur, id: String, cible, puissance_mult := 1.0, suffixe := "écho") -> void:
	var comp: Dictionary = _comp_de(acteur, id)
	_alignement_action(acteur, id, comp, cible)
	if comp.get("type", "") == "capture":
		comp = comp.duplicate()
		comp.sceau = str(acteur.get_meta("sceau", ""))
		if comp.sceau != "" and not Partie.simulation:
			Partie.ajouter_objet(comp.sceau, -1)
	# Confusion : une vraie chance (affichée) de frapper n'importe qui, alliés compris.
	if comp.type == "degats" and acteur.modificateur("confusion") > 0.0:
		var chance := float(_regles_statuts().get("confusion_chance", 40))
		if rng.randf() * 100.0 < chance:
			var autres := combattants.filter(func(x): return x != acteur and x.vivant() and not x.enfui)
			if not autres.is_empty():
				cible = autres[rng.randi_range(0, autres.size() - 1)]
				_bulle(acteur, "Confus", C_DEBUFF, 0.8)
				_ecrire("[color=#%s]%s est confus (%d %%) et frappe %s.[/color]" % [C_DEBUFF.to_html(false), acteur.nom, int(chance), cible.nom])
	if puissance_mult != 1.0:
		comp = comp.duplicate()
		comp.puissance = float(comp.get("puissance", 0.0)) * puissance_mult
		comp.nom = "%s (%s)" % [comp.nom, suffixe]
	var coul := _couleur_comp(comp).to_html(false)
	# Protéger (Rempart, face Bon) : le protecteur prend le coup à la place de l'allié.
	if comp.type == "degats" and acteur.camp != cible.camp:
		var p = _protecteur(cible)
		if p != null:
			_ecrire("[color=#%s]%s s'interpose devant %s.[/color]" % [C_ALLIE.to_html(false), p.nom, cible.nom])
			_bulle(p, "Protège", C_ALLIE, 0.9)
			cible = p
	var r := Regles.prevoir(acteur, cible, comp)
	match comp.type:
		"degats":
			await _elan(acteur, cible, comp)
			await EffetsSorts.lancer(self, acteur, cible, comp)
			var res := Regles.resoudre(r, rng)
			if not res.touche and not r.nourrit:
				if await _proposer_fortune(acteur, "%s rate %s avec %s." % [acteur.nom, cible.nom, comp.nom]):
					res = Regles.resoudre(r, rng)
			elif res.critique and acteur.camp != cible.camp:
				if await _proposer_fortune(cible, "%s va subir un coup critique de %s (%d dégâts)." % [cible.nom, acteur.nom, res.montant]):
					res = Regles.resoudre(r, rng)
			if not res.touche:
				Sons.jouer("rate")
				_bulle(cible, "Raté", C_GRIS)
				_animer(cible, "Esquive")
				_ecrire("%s · [color=#%s]%s[/color] → %s : raté." % [acteur.nom, coul, comp.nom, cible.nom])
			elif Partie.dieu and cible.camp == "heros" and not r.nourrit:
				_bulle(cible, "0", C_GRIS)
				_ecrire("%s · [color=#%s]%s[/color] → %s : aucun dégât (mode dieu)." % [acteur.nom, coul, comp.nom, cible.nom])
			elif r.nourrit:
				Sons.jouer("soin")
				cible.pv = mini(cible.pv_max, cible.pv + res.montant)
				_bulle(cible, "+%d" % res.montant, C_BUFF)
				# Nourri : sa prochaine action est renforcée.
				cible.ajouter_effet({"id": "nourri", "stat": "nourri", "valeur": float(Donnees.valeur("elements", "nourri_elan", {}).get("bonus", 0.15)), "tours": 1}, false)
				_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]l'élément le nourrit, +%d PV[/color]." % [
					acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), res.montant])
			elif cible.modificateur("invulnerable") > 0.0:
				_bulle(cible, "Intouchable", C_ALLIE, 1.0)
				_ecrire("%s · [color=#%s]%s[/color] → %s : aucun dégât (Citadelle)." % [acteur.nom, coul, comp.nom, cible.nom])
			else:
				# Citadelle (fusion) : un allié fusionné prend une part du coup à la place de la cible.
				res.montant = _encaisser(cible, int(res.montant))
				# Bouclier (Soin béni) : absorbe d'abord.
				var absorbe := _absorber(cible, int(res.montant))
				res.montant = int(res.montant) - absorbe
				if absorbe > 0:
					_bulle(cible, "Bouclier −%d" % absorbe, C_ALLIE, 1.2)
				cible.pv = maxi(0, cible.pv - res.montant)
				# Tenir bon (passif du Rempart) : une fois par combat, il reste à 1 PV.
				if cible.pv <= 0 and cible.modificateur("egide") > 0.0:
					cible.pv = 1
					_bulle(cible, "Égide", C_OR, 1.3)
				elif cible.pv <= 0 and _serment_tenu(cible):
					cible.pv = 1
					_bulle(cible, "Serment tenu", C_OR, 1.3)
					_ecrire("[color=#%s]Le serment tient %s debout, à 1 PV.[/color]" % [C_OR.to_html(false), cible.nom])
				elif cible.pv <= 0 and float(cible.speciaux.get("renaissance", 0.0)) > 0.0 and not cible.has_meta("renaissance_prise"):
					# Forme légendaire (Tanngrisnir, Bennu) : une fois par combat, revient avec une part de ses PV.
					cible.set_meta("renaissance_prise", true)
					cible.pv = maxi(1, int(round(cible.pv_max * float(cible.speciaux.renaissance))))
					_bulle(cible, "Renaît", C_OR, 1.3)
					_ecrire("[color=#%s]%s renaît avec %d PV ![/color]" % [C_OR.to_html(false), cible.nom, cible.pv])
				elif cible.pv <= 0 and float(cible.speciaux.get("tenir_bon", 0.0)) > 0.0 and not cible.has_meta("tenir_bon_pris"):
					cible.pv = 1
					cible.set_meta("tenir_bon_pris", true)
					_bulle(cible, "Tient bon", C_OR, 1.3)
					_ecrire("[color=#%s]%s tient bon, à 1 PV ![/color]" % [C_OR.to_html(false), cible.nom])
				# Bjarki (ours) : la première fois sous 50 % de ses PV, il entre en furie.
				if cible.vivant() and float(cible.speciaux.get("furie", 0.0)) > 0.0 and not cible.has_meta("furie_prise") and cible.pv < cible.pv_max * 0.5:
					cible.set_meta("furie_prise", true)
					cible.ajouter_effet({"id": "furie", "stat": "attaque", "valeur": 0.3, "tours": 3}, false)
					cible.ajouter_effet({"id": "furie_egide", "stat": "egide", "valeur": 1, "tours": 2}, false)
					_bulle(cible, "Furie", C_DEBUFF, 1.3)
					_ecrire("[color=#%s]%s entre en furie : ATQ +30 %%, et il ne peut plus tomber pendant 2 tours ![/color]" % [C_OR.to_html(false), cible.nom])
				_apres_coup(acteur, cible, comp, int(res.montant))
				_gagner_fusion(acteur, float(res.montant) / maxf(1.0, cible.pv_max), "inflige")
				_gagner_fusion(cible, float(res.montant) / maxf(1.0, cible.pv_max), "subi")
				var texte := str(res.montant)
				var col := C_TEXTE
				if r.mult > 1.0:
					col = Color(1.0, 0.62, 0.30)
				elif r.mult < 1.0:
					col = C_GRIS
				if res.critique:
					Sons.jouer("critique")
				elif comp.get("nature", "physique") == "magique":
					Sons.jouer_parmi(["el_" + str(comp.get("element", "neutre")), "coup_magique"])
				else:
					Sons.jouer_parmi(["arme_" + _famille_arme(acteur), "el_" + str(comp.get("element", "neutre")) if acteur.creature else "", "coup"])
				if res.critique:
					texte = "%d !" % res.montant
					col = C_OR
					_bulle(cible, "CRITIQUE", C_OR, 0.9)
				_bulle(cible, texte, col, 0.0, str(comp.get("element", "neutre")))
				_secouer(cible)
				EffetsSorts.impact(self, cible, comp, res.critique)
				_ressenti_coup(res.critique)
				if res.critique:
					cible.perdre_moral(5.0)
				var note := ""
				if r.mult > 1.0:
					note = " · efficace ×%s" % _virgule(r.mult)
				elif r.mult < 1.0:
					note = " · résisté ×%s" % _virgule(r.mult)
				if res.critique:
					note += " · critique"
				if res.get("pare", false):
					note += " · gardé ×0,5"
					Sons.jouer("parade")
					_bulle(cible, "Garde", C_OR, 0.7)
				_ecrire("%s · [color=#%s]%s[/color] → %s : [b]%d[/b] dégâts%s." % [acteur.nom, coul, comp.nom, cible.nom, res.montant, note])
				for e in comp.get("effets_soi", []):
					acteur.ajouter_effet(e, true)
				if res.critique and cible.vivant() and acteur.camp != cible.camp \
						and float(res.montant) > cible.pv_max * float(Donnees.valeur("blessures", "seuil_pct", 25)) / 100.0:
					await _blessure_grave(cible)
				if not cible.vivant():
					Sons.jouer("ko")
					_moral_chute(cible)
					_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), cible.nom])
					var faim := float(acteur.speciaux.get("faim", 0.0))
					if faim > 0.0 and acteur.camp != cible.camp and acteur.vivant():
						var gf := int(round(acteur.pv_max * faim))
						acteur.pv = mini(acteur.pv_max, acteur.pv + gf)
						_bulle(acteur, "Faim +%d" % gf, C_DEBUFF, 1.2)
					var souffle := float(acteur.speciaux.get("second_souffle", 0.0))
					if souffle > 0.0 and acteur.camp != cible.camp:
						acteur.jauge += souffle
						_bulle(acteur, "Second souffle", C_BUFF, 1.2)
					var t := create_tween()
					if _animer(cible, "Death", false):
						# La bête s'effondre, puis s'efface.
						t.tween_interval(1.4)
						t.tween_property(cible.noeud, "scale", Vector3(0.6, 0.6, 0.6), 0.25)
					else:
						t.tween_property(cible.noeud, "scale", Vector3(1.0, 0.05, 1.0), 0.3)
					t.tween_callback(func(): cible.noeud.visible = false)
		"capture":
			await _elan(acteur, cible)
			var reussi: bool = rng.randf() * 100.0 < r.touche
			if not reussi and await _proposer_fortune(acteur, "%s n'arrive pas à apprivoiser %s (%d %%)." % [acteur.nom, cible.nom, int(round(r.touche))]):
				reussi = rng.randf() * 100.0 < r.touche
			Sons.jouer("capture" if reussi else "rate")
			if reussi:
				cible.enfui = true
				# Elle connaît toute sa liste jusqu'à son niveau (P-79).
				var etat := Creature.nouvelle(cible.animal, int(cible.niveau))
				etat.eveil = cible.eveil
				etat.traits = cible.traits.duplicate()
				if cible.variante != "":
					etat.variante = cible.variante
				var ou := Partie.capturer(etat)
				# Légendaire unique : elle est liée pour toute la partie, et reprend sa pierre.
				if Creature.est_unique(etat):
					Partie.drapeaux["legendaire_" + str(cible.animal)] = "liee"
					var obj_ep := str(Creature.animal(cible.animal).get("epreuve", {}).get("objet", ""))
					if obj_ep != "" and not Partie.simulation:
						Partie.ajouter_objet(obj_ep, -int(Partie.inventaire.get(obj_ep, 0)))
				_bulle(cible, "Apprivoisé !", C_OR)
				_ecrire("[color=#%s]%s apprivoise %s (%d %%). %s[/color]" % [C_OR.to_html(false), acteur.nom, cible.nom, int(round(r.touche)),
					"Il rejoint les créatures portées." if ou == "portees" else "Les créatures portées sont au complet : il part dans la réserve."])
				Journal.info("Capture : %s niv. %d." % [cible.animal, cible.niveau])
				var t := create_tween()
				t.tween_property(cible.noeud, "scale", Vector3(0.1, 0.1, 0.1), 0.4)
				t.tween_callback(func(): cible.noeud.visible = false)
			else:
				_bulle(cible, "Se dérobe", C_GRIS)
				_ecrire("%s tente d'apprivoiser %s (%d %%) : la bête se dérobe." % [acteur.nom, cible.nom, int(round(r.touche))])
		"soin":
			_animer(acteur, "Sort")
			Sons.jouer("soin")
			EffetsSorts.soutien(self, acteur, cible, comp)
			if acteur.camp == "heros":
				_echo_soins += 1
			# Règles du soin dans le moteur ; la Floraison (réaction d'éléments) reste ici jusqu'au lot 2c.
			var so: Dictionary = moteur.soigner(acteur, cible, r)
			_suivi_de(acteur).soins += int(so.utile)
			_jouer_evenements(so.evenements)
			_floraison_alliee(acteur, cible, comp)
			_jouer_evenements(moteur.soin_suite(acteur, cible, comp, r))
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]+%d PV[/color]." % [
				acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), r.min])
		"relever":
			Sons.jouer("soin")
			EffetsSorts.soutien(self, acteur, cible, comp)
			moteur.relever(cible, comp)
			if cible.noeud:
				cible.noeud.visible = true
				cible.noeud.scale = Vector3.ONE
				_animer(cible, "Idle", false)
			_bulle(cible, "Relevé", C_BUFF, 1.2)
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]se relève avec %d PV.[/color]" % [acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), cible.pv])
		"passer":
			_rompre_serment(acteur, "coeur_ferme")
			var garde: float = moteur.passer(acteur, comp)
			_bulle(acteur, "Passe", C_GRIS)
			_ecrire("%s passe son tour (garde %d %% de sa jauge)." % [acteur.nom, int(round(garde * 100))])
		"effet":
			_animer(acteur, "Sort")
			Sons.jouer("effet")
			EffetsSorts.soutien(self, acteur, cible, comp)
			var ef: Dictionary = moteur.appliquer_effet(acteur, cible, comp)
			_jouer_evenements(ef.evenements)
			_ecrire("%s · [color=#%s]%s[/color] → %s : %s." % [acteur.nom, coul, comp.nom, cible.nom, ", ".join(ef.textes)])
	_maj_interface()
	await _attendre(0.45)


## Héros dont la Fortune couvre ce combattant (lui-même, ou le maître d'une créature) ; "" pour l'ennemi.
func _proprio_fortune(c) -> String:
	if c.camp != "heros":
		return ""
	return str(c.maitre) if c.creature else str(c.id)


## Fortune : propose au joueur de relancer un jet qui tourne mal pour ce combattant.
## Renvoie true si le point est dépensé (le jet doit être relancé). Refuser garde le point.
func _proposer_fortune(c, texte: String) -> bool:
	var h := _proprio_fortune(c)
	if h == "" or int(fortune.get(h, 0)) <= 0 or _fini:
		return false
	if Partie.simulation:
		fortune[h] = int(fortune[h]) - 1
		return true
	if Partie.controleur(h) != "local":
		return false
	# Combat automatique : jamais de jet de Fortune, ce choix reste au joueur (le point est gardé).
	if _auto:
		return false
	var menu_avant = _c_au_menu
	_vider_menu()
	_titre_menu.text = "Fortune de %s (%d)" % [h.capitalize(), int(fortune[h])]
	_ecrire("[color=#%s]%s[/color]" % [C_OR.to_html(false), texte])
	var oui := _bouton("Relancer le jet (Fortune)", C_OR, func(): _fortune_choisie.emit(true), "1 / combat")
	oui.focus_entered.connect(func(): _montrer_fiche("[b]Fortune[/b]\n%s\nChaque héros a 1 point de Fortune par combat : il relance un jet qui le concerne, lui ou sa créature (toucher, critique subi, apprivoisement, panique). Le nouveau jet compte, même s'il est pire." % texte))
	_bouton("Garder le résultat", C_GRIS, func(): _fortune_choisie.emit(false))
	_retour = func(): _fortune_choisie.emit(false)
	_focus_premier()
	var choix: bool = await _fortune_choisie
	_vider_menu()
	_c_au_menu = menu_avant
	if choix:
		fortune[h] = int(fortune[h]) - 1
		Sons.jouer("fortune")
		_bulle(c, "Fortune", C_OR, 1.2)
		_ecrire("[color=#%s]%s use de sa Fortune : on relance.[/color]" % [C_OR.to_html(false), h.capitalize()])
	return choix


## Qui protège ce combattant, sinon null (règle dans le moteur).
func _protecteur(cible):
	return moteur.protecteur(cible)


## Le bouclier absorbe une partie des dégâts. Renvoie ce qui a été absorbé (règle dans le moteur).
func _absorber(cible, montant: int) -> int:
	return moteur.absorber(cible, montant)


## Après un coup qui porte : Épines (renvoi), Drain, recul de jauge.
func _apres_coup(acteur, cible, comp: Dictionary, montant: int) -> void:
	if montant <= 0:
		return
	var charges_avant := _echo_charges
	_suivre_charge(cible, comp, montant)
	if cible.camp == "heros" and not cible.invocation and not cible.vivant():
		_echo_ko = true
	_suivre_coup(acteur, cible, montant, _echo_charges > charges_avant)
	# Épines, Drain, Soif, Communion, Riposte : règles dans le moteur.
	_jouer_evenements(moteur.apres_coup_a(acteur, cible, comp, montant))
	# Dérober (Rôdeur) : un objet ou des Éclats passent dans le sac.
	if comp.get("vol", false) and acteur.camp == "heros" and not Partie.simulation:
		var butins := ["baume", "baume", "remede", "grand_baume", "poussiere_cristal"]
		if rng.randf() < 0.35:
			var ec := 10 + int(cible.niveau) * 3
			Partie.ajouter_argent(ec)
			_bulle(acteur, "+%d Éclats" % ec, C_OR, 1.1)
			_ecrire("%s dérobe %d Éclats à %s." % [acteur.nom, ec, cible.nom])
		else:
			var ob: String = butins[rng.randi() % butins.size()]
			Partie.ajouter_objet(ob, 1)
			_bulle(acteur, "Dérobé", C_OR, 1.1)
			_ecrire("%s dérobe %s à %s." % [acteur.nom, Donnees.entree("objets", "objets", ob).get("nom", ob), cible.nom])
	# Moral des alliés, Dissipation, jauge, réveil, réactions d'éléments, effets posés : règles dans le moteur.
	_jouer_evenements(moteur.apres_coup_b(acteur, cible, comp, montant))


# --- Réactions entre éléments (donnees/elements.json › reactions) : règles dans le moteur ---

func _trace_de(c) -> String:
	return MoteurCombat.trace_de(c)


func _reveiller(c) -> void:
	_jouer_evenements(moteur.reveiller(c))


## Floraison sur un allié (règle dans le moteur).
func _floraison_alliee(acteur, cible, comp: Dictionary) -> void:
	_jouer_evenements(moteur.floraison_alliee(acteur, cible, comp))


func _soin_recu(c, montant: float) -> int:
	return moteur.soin_recu(c, montant)


## Serment tenu (Porte-Serment) : une fois par combat, un allié qui devrait tomber reste à 1 PV.
func _serment_tenu(cible) -> bool:
	return moteur.serment_tenu(cible)


## Blessure grave (Règles du Pacte) : tirée dans donnees/blessures.json, chacune avec la même chance.
## La Fortune d'un héros peut relancer le tirage (le nouveau compte, même pire).
func _blessure_grave(cible) -> void:
	var table := Donnees.table("blessures", "blessures")
	if table.is_empty():
		return
	var ids: Array = table.keys()
	var id: String = str(ids[rng.randi() % ids.size()])
	var pct := 100.0 / ids.size()
	if await _proposer_fortune(cible, "%s subit une Blessure grave : %s (%.1f %%)." % [cible.nom, table[id].get("nom", id), pct]):
		id = str(ids[rng.randi() % ids.size()])
	var b: Dictionary = table[id]
	var k := 0
	for e in b.get("effets", []):
		var eff: Dictionary = (e as Dictionary).duplicate()
		eff["id"] = "blessure_%s_%d" % [id, k]
		eff["blessure"] = id
		cible.ajouter_effet(eff, cible == _actif)
		k += 1
	cible.perdre_moral(10.0)
	Sons.jouer("critique")
	_bulle(cible, b.get("nom", id), C_DEBUFF, 1.6)
	_ecrire("[color=#%s]Blessure grave : %s subit %s (%s, %.1f %%).[/color]" % [C_DEBUFF.to_html(false), cible.nom, str(b.get("nom", id)).to_lower(), b.get("desc", ""), pct])
	_maj_interface()
	await _attendre(0.4)


# --- Statuts (Règles du Pacte) : sommeil, paralysie, confusion, silence, aveuglé ---

func _regles_statuts() -> Dictionary:
	return moteur.regles_statuts()


## Sommeil (perd ses tours jusqu'au réveil) ou paralysie (vraie chance de perdre le tour) : tirage dans le moteur.
func _statut_bloque(c) -> bool:
	match moteur.statut_bloque(c):
		"sommeil":
			_bulle(c, "Endormi", C_DEBUFF, 0.8)
			_ecrire("%s dort et ne joue pas (un coup le réveille)." % c.nom)
		"paralysie":
			_bulle(c, "Paralysé", C_DEBUFF, 0.8)
			_ecrire("%s est paralysé et perd son tour (%d %%)." % [c.nom, int(moteur.chance_paralysie())])
		_:
			return false
	_maj_interface()
	await _attendre(0.6)
	return true


## Sonné : le combattant perd ce tour, puis se reprend (règle dans le moteur).
func _sonne(c) -> bool:
	if not moteur.sonne(c):
		return false
	_bulle(c, "Sonné", C_DEBUFF, 0.8)
	_ecrire("%s est sonné et perd son tour." % c.nom)
	_maj_interface()
	await _attendre(0.6)
	return true


## Effets du début de tour (brûlure, poison, Bannière, régénération) : règle dans le moteur.
func _effets_debut(c) -> void:
	_jouer_evenements(moteur.effets_debut(c))


# --- Fusion héros + créature (donnees/fusion.json) ---
# La jauge se remplit quand le héros ou sa créature frappe, est frappé ou soigne. Pleine, le héros
# fusionne au début de son tour (sans perdre le tour) : la créature se fond en lui pendant 3 actions.
# Le couple de rôles (Voie principale du héros + rôle de la créature) choisit la fusion.

func _role_norme(r: String) -> String:
	return MoteurCombat.role_norme(r)


func _role_fusion(c) -> String:
	return MoteurCombat.role_fusion(c)


func _heros_de(id_heros: String):
	return moteur.heros_de(id_heros)


## Héros dont la jauge de fusion compte ce combattant (règle dans le moteur).
func _proprio_fusion(c) -> String:
	return MoteurCombat.proprio_fusion(c)


func _cle_fusion(h, cr) -> String:
	return MoteurCombat.cle_fusion(h, cr)


## Gain de jauge de fusion (règle dans le moteur).
func _gagner_fusion(c, part: float, regle: String) -> void:
	_jouer_evenements(moteur.gagner_fusion(c, part, regle))


func _fusion_possible(c) -> bool:
	return moteur.fusion_possible(c)


## Ce que donnerait la fusion de ce héros, pour la fiche : {cle, nom, desc, meme}.
func _apercu_fusion(h) -> Dictionary:
	return moteur.apercu_fusion(h)


## Fusion : la règle (effets, créature retirée) est dans le moteur ; ici, le son, le texte et l'animation.
func _fusionner(h) -> void:
	if _creature_de(h) == null:
		return
	if not Partie.simulation:
		Partie.Plateforme.debloquer_succes("premiere_fusion")
	var fu: Dictionary = moteur.fusionner(h)
	if fu.is_empty():
		return
	Sons.jouer_parmi(["fusion", "effet"], 0.0)
	_jouer_evenements(fu.evenements)
	var cr = fu.creature
	var k: float = fu.k
	Sons.jouer("fortune")
	_bulle(h, "Fusion : %s" % fu.nom, C_FUSION, 1.6)
	_ecrire("[color=#%s][b]%s et %s fusionnent : %s ![/b][/color] %s%s" % [C_FUSION.to_html(false), h.nom, cr.nom, fu.nom, fu.desc,
		" (même rôle : +%d %%)" % int(round((k - 1.0) * 100)) if k > 1.0 else ""])
	if cr.noeud and h.noeud:
		var t := create_tween()
		t.tween_property(cr.noeud, "position", h.noeud.position + Vector3(0, 0.6, 0), 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		t.parallel().tween_property(cr.noeud, "scale", Vector3(0.15, 0.15, 0.15), 0.45)
		t.tween_callback(func(): cr.noeud.visible = false)
		cr.set_meta("pos_avant_fusion", cr.noeud.position)
		if not Partie.simulation:
			EvolutionVisuel.fusion(h.noeud, cr.elements if cr.element_principal() != "neutre" else h.elements, _alignement_de(cr))
	_maj_interface()


## Fin d'une fusion (durée écoulée, héros vaincu, fin du combat) : la créature revient à sa place.
func _fin_fusion(id_heros: String) -> void:
	var fu: Dictionary = moteur.fin_fusion(id_heros)
	if fu.is_empty():
		return
	var cr = fu.creature
	var h = fu.heros
	if h and h.noeud and not Partie.simulation:
		EvolutionVisuel.fin_fusion(h.noeud)
	if cr.noeud:
		cr.noeud.visible = true
		var t := create_tween()
		t.tween_property(cr.noeud, "position", cr.get_meta("pos_avant_fusion", cr.noeud.position), 0.4)
		t.parallel().tween_property(cr.noeud, "scale", Vector3.ONE, 0.4)
	if not _fini:
		_ecrire("[color=#%s]La fusion %s se défait : %s reprend sa place.[/color]" % [C_FUSION.to_html(false), fu.nom, cr.nom])


## Après chaque tour : une fusion finie (plus d'effet « fusion ») ou dont le héros est tombé se défait.
func _verifier_fusions() -> void:
	for id in moteur.fusions_finies():
		_fin_fusion(str(id))


## Lien vital, Citadelle, Couverture : un allié prend une part des dégâts (règle dans le moteur).
## Renvoie ce qui reste à la cible.
func _encaisser(cible, montant: int) -> int:
	var r: Dictionary = moteur.encaisser(cible, montant)
	_jouer_evenements(r.evenements)
	return int(r.reste)
