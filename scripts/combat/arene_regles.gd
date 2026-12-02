extends "res://scripts/combat/arene_gardiens.gd"
## Arène de combat, couche règles : calcul des coups, réactions entre éléments, statuts, fusion héros + créature.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).
## Ce fichier ne se charge pas seul : la scène et les tests chargent arene.gd.


# --- Déroulement ---

## Moral quand un combattant tombe : −15 pour ses alliés (−30 de plus pour sa créature), +10 pour ses ennemis.
func _moral_chute(tombe) -> void:
	for x in combattants:
		if x == tombe or not x.vivant():
			continue
		if x.camp == tombe.camp:
			x.perdre_moral(15.0)
			if x.creature and x.maitre == tombe.id:
				x.perdre_moral(30.0)
		else:
			x.gagner_moral(10.0)


# --- Règles ---

func _cibles_valides(acteur, comp: Dictionary, camp_cible: String) -> Array:
	if comp.get("cible", "") == "allie_ko":
		# Relever : un allié à terre (pas une créature fondue dans une fusion, pas un renfort).
		return combattants.filter(func(c): return c.camp == acteur.camp and c.pv <= 0 and not c.enfui and not c.invocation)
	var cibles := combattants.filter(func(c): return c.camp == camp_cible and c.vivant())
	if comp.type == "capture":
		return cibles.filter(func(c): return c.sauvage)
	if comp.get("exclut_soi", false):
		cibles.erase(acteur)
	if camp_cible != acteur.camp:
		var provocateurs := cibles.filter(func(c): return c.provoque())
		if not provocateurs.is_empty() and acteur.camp == "ennemis":
			return provocateurs
		if comp.get("portee", "") == "melee":
			var avant := cibles.filter(func(c): return c.rangee == "avant")
			for c in cibles:
				c.couvert = c.rangee == "arriere" and not avant.is_empty()
			# Allonge (lance, arc) : le coup atteint aussi la rangée arrière.
			if not avant.is_empty() and float(acteur.speciaux.get("allonge", 0.0)) <= 0.0:
				return avant
	return cibles


# --- Portée et formation (P-151) ---

## Vrai si le corps à corps de cet acteur est arrêté par la rangée avant de ce camp (elle tient et il n'a pas d'allonge).
func _avant_tient(acteur, camp: String) -> bool:
	if float(acteur.speciaux.get("allonge", 0.0)) > 0.0:
		return false
	return combattants.any(func(x): return x.camp == camp and x.vivant() and x.rangee == "avant")


## Les combattants qu'une compétence de zone (ou un coup chargé) atteint vraiment dans « liste » : une zone au corps
## à corps ne passe pas la rangée avant tant qu'elle tient ; « zone_rangee » garde sa rangée ; un gardien à la règle
## « zone_une_rangee » ne frappe que la rangée de sa cible (le Molosse).
func zone_permise(acteur, comp: Dictionary, liste: Array, cible = null) -> Array:
	if liste.is_empty():
		return liste
	var camp: String = liste[0].camp
	var l := liste
	if comp.has("zone_rangee"):
		var rang := l.filter(func(x): return x.rangee == str(comp.zone_rangee))
		if not rang.is_empty():
			l = rang
	if str(comp.get("portee", "")) == "melee" and camp != acteur.camp and _avant_tient(acteur, camp):
		l = l.filter(func(x): return x.rangee == "avant")
	if cible != null and not acteur.gardien.is_empty() and regles_gardien(acteur).get("zone_une_rangee", false):
		l = l.filter(func(x): return x.rangee == cible.rangee)
	return l


## « Atteint : … » d'une compétence pour cet acteur, en clair (infobulle, P-151).
func portee_texte(acteur, comp: Dictionary) -> String:
	match str(comp.get("cible", "")):
		"soi":
			return "Atteint : soi-même"
		"allie", "allie_ko":
			return "Atteint : toute l'équipe" if comp.get("zone", false) else "Atteint : un allié, n'importe quelle rangée"
	var melee: bool = str(comp.get("portee", "")) == "melee"
	var allonge := float(acteur.speciaux.get("allonge", 0.0))
	var t := ""
	if comp.get("zone", false):
		if comp.has("zone_rangee"):
			t = "toute la rangée %s" % ("avant" if str(comp.zone_rangee) == "avant" else "arrière")
		elif melee and allonge <= 0.0:
			t = "toute la rangée avant (la rangée arrière seulement quand l'avant est tombée)"
		else:
			t = "toutes les rangées"
	elif melee and allonge <= 0.0:
		t = "la rangée avant (la rangée arrière seulement quand l'avant est tombée)"
	elif melee:
		t = "toutes les rangées (allonge : la rangée arrière à %d %% des dégâts tant que l'avant tient)" % int(round(allonge * 100.0))
	else:
		t = "toutes les rangées (à distance)"
	return "Atteint : " + t


## Pourquoi une cible n'est pas permise (choix de cible, P-151) ; "" si elle l'est.
func raison_hors_portee(acteur, comp: Dictionary, cible) -> String:
	var camp: String = cible.camp
	if camp != acteur.camp:
		var provocs := combattants.filter(func(x): return x.camp == camp and x.vivant() and x.provoque())
		if not provocs.is_empty() and acteur.camp == "ennemis" and not cible in provocs:
			return "Un adversaire provoque : il faut le frapper d'abord."
		if str(comp.get("portee", "")) == "melee" and cible.rangee == "arriere" and _avant_tient(acteur, camp):
			return "Hors de portée : rangée arrière, protégée par la rangée avant tant qu'elle tient. Il faut une compétence à distance ou une arme à allonge (lance, arc)."
	return "Hors de portée."


## Forme légendaire : effets de son pouvoir posés au début du combat (lui, l'équipe, sa rangée, la rangée avant).
func _pouvoir_legendaire(c) -> void:
	var pw: Dictionary = c.pouvoir
	if pw.is_empty():
		return
	var allies := combattants.filter(func(x): return x.camp == c.camp and x.vivant())
	var groupes := {"effets_soi": [c], "effets_equipe": allies, "effets_rangee": allies.filter(func(x): return x.rangee == c.rangee),
		"effets_avant": allies.filter(func(x): return x.rangee == "avant")}
	for cle in groupes:
		var k := 0
		for e in pw.get(cle, []):
			for x in groupes[cle]:
				x.ajouter_effet({"id": "legendaire_%s_%s_%d" % [c.id, cle, k], "stat": str(e[0]), "valeur": float(e[1]), "tours": 999}, false)
			k += 1
	if float(pw.get("bouclier_equipe_pct", 0.0)) > 0.0:
		for x in allies:
			x.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(x.pv_max * float(pw.bouclier_equipe_pct) / 100.0), "tours": 999}, false)
	_ecrire("[color=#%s]%s : %s[/color]" % [C_OR.to_html(false), c.nom, str(pw.get("texte", ""))])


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
			var soigne := _soin_recu(cible, float(r.min))
			_suivi_de(acteur).soins += mini(soigne, cible.pv_max - cible.pv)
			_gagner_fusion(acteur, float(mini(soigne, cible.pv_max - cible.pv)) / maxf(1.0, cible.pv_max), "soin")
			cible.pv = mini(cible.pv_max, cible.pv + soigne)
			_bulle(cible, "+%d" % soigne, C_BUFF)
			_floraison_alliee(acteur, cible, comp)
			# Sève-Mère : chaque soin fait repousser la cible.
			var srp := float(acteur.speciaux.get("soin_repousse", 0.0))
			if srp > 0.0:
				cible.ajouter_effet({"id": "seve_mere", "stat": "regen", "valeur": srp, "tours": 2}, false)
			if comp.get("purge_soin", false):
				cible.effets = cible.effets.filter(func(e): return not Combattant.negatif(e) or e.has("blessure"))
			if comp.has("moral_soin"):
				cible.gagner_moral(float(comp.moral_soin))
			if comp.has("jauge_lanceur"):
				acteur.jauge += float(comp.jauge_lanceur)
			if comp.get("soin_creature", false):
				var crs = _creature_de(acteur)
				if crs and crs.vivant():
					var gs := _soin_recu(crs, float(r.min))
					crs.pv = mini(crs.pv_max, crs.pv + gs)
					_bulle(crs, "+%d" % gs, C_BUFF)
			var sm := float(acteur.speciaux.get("soin_moral", 0.0))
			if sm > 0.0:
				cible.gagner_moral(sm)
			for e in comp.get("effets_soin", []):
				cible.ajouter_effet(e, cible == acteur)
				_bulle(cible, _tag_effet(e), C_BUFF, 1.1)
			if comp.has("bouclier_pct"):
				var pts := int(round(cible.pv_max * float(comp.bouclier_pct) / 100.0))
				cible.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": float(pts), "tours": 2}, cible == acteur)
				_bulle(cible, "Bouclier %d" % pts, C_ALLIE, 0.9)
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]+%d PV[/color]." % [
				acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), r.min])
		"relever":
			Sons.jouer("soin")
			EffetsSorts.soutien(self, acteur, cible, comp)
			cible.pv = maxi(1, int(round(cible.pv_max * float(comp.get("pv_pct", 30)) / 100.0)))
			cible.effets = cible.effets.filter(func(e): return e.has("blessure"))
			cible.moral = maxf(cible.moral, 50.0)
			cible.jauge = 0.0
			for e in comp.get("effets", []):
				cible.ajouter_effet(e, false)
			if comp.has("bouclier_pct"):
				cible.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(cible.pv_max * float(comp.bouclier_pct) / 100.0), "tours": 2}, false)
			if cible.noeud:
				cible.noeud.visible = true
				cible.noeud.scale = Vector3.ONE
				_animer(cible, "Idle", false)
			_bulle(cible, "Relevé", C_BUFF, 1.2)
			_ecrire("%s · [color=#%s]%s[/color] → %s : [color=#%s]se relève avec %d PV.[/color]" % [acteur.nom, coul, comp.nom, cible.nom, C_BUFF.to_html(false), cible.pv])
		"passer":
			_rompre_serment(acteur, "coeur_ferme")
			acteur.jauge = JAUGE_TOUR * float(comp.get("garde_jauge", 0.5))
			_bulle(acteur, "Passe", C_GRIS)
			_ecrire("%s passe son tour (garde %d %% de sa jauge)." % [acteur.nom, int(round(float(comp.get("garde_jauge", 0.5)) * 100))])
		"effet":
			_animer(acteur, "Sort")
			Sons.jouer("effet")
			EffetsSorts.soutien(self, acteur, cible, comp)
			var textes: PackedStringArray = []
			if comp.has("absorption"):
				# Rune d'absorption : l'équipe boit l'élément de cette cible.
				var el_abs: String = cible.element_principal()
				for x in combattants:
					if x.camp == acteur.camp and x.vivant():
						x.ajouter_effet({"id": "absorbe", "stat": "absorbe", "valeur": 1.0, "tours": int(comp.absorption), "element": el_abs, "nom_element": Elements.nom(el_abs)}, x == acteur)
				textes.append("l'équipe absorbe l'élément %s" % Elements.nom(el_abs))
			if comp.get("inversion", false):
				var allies := combattants.filter(func(x): return x.camp == acteur.camp and x.vivant() and x != acteur)
				if not allies.is_empty():
					allies.sort_custom(func(a, b): return a.jauge < b.jauge)
					var lent = allies[0]
					var j: float = lent.jauge
					lent.jauge = cible.jauge
					cible.jauge = j
					textes.append("jauge échangée avec %s" % lent.nom)
			if comp.has("ordre_creature"):
				var cro = _creature_de(acteur)
				if cro and cro.vivant():
					cro.jauge = JAUGE_TOUR
					cro.ajouter_effet({"id": "ordre_atq", "stat": "attaque", "valeur": float(comp.ordre_creature), "tours": 1}, false)
					cro.ajouter_effet({"id": "ordre_mag", "stat": "magie", "valeur": float(comp.ordre_creature), "tours": 1}, false)
					textes.append("%s joue tout de suite" % cro.nom)
			if comp.get("avec_creature", false):
				var crw = _creature_de(acteur)
				if crw and crw.vivant():
					for e in comp.effets:
						crw.ajouter_effet(e, false)
			if comp.get("remplit_fusion", false) and _creature_de(acteur) != null:
				_jauge_fusion[str(acteur.id)] = float(_cfg_fusion().get("max", 100))
				textes.append("jauge de fusion pleine")
			if comp.has("amplifie"):
				# Ultime refrain : les bonus en cours valent double (ils gardent leur durée).
				var n_amp := 0
				for e in cible.effets:
					if not Combattant.negatif(e) and int(e.get("tours", 0)) < 99 and not e.get("amplifie", false) \
							and not e.stat in ["fusion", "provoque", "protege", "invulnerable", "immunite", "trace"]:
						e.valeur = float(e.valeur) * float(comp.amplifie)
						e.amplifie = true
						n_amp += 1
				textes.append("%d bonus doublé(s)" % n_amp)
			for e0 in comp.effets:
				var e: Dictionary = e0
				var bp := int(acteur.speciaux.get("buffs_plus", 0))
				if bp > 0 and cible.camp == acteur.camp and not Combattant.negatif(e) and not e.get("jusqu_au_tour", false):
					e = e.duplicate()
					e.tours = int(e.tours) + bp
				if e.stat in ["protege", "lien"]:
					e = e.duplicate()
					e.par = acteur.id
				cible.ajouter_effet(e, cible == acteur)
				var positif: bool = not Combattant.negatif(e)
				textes.append(Combattant.texte_effet(e))
				_bulle(cible, _tag_effet(e), C_BUFF if positif else C_DEBUFF, 0.6 + textes.size() * 0.35)
			if comp.has("moral"):
				var m := float(comp.moral)
				if m >= 0.0:
					cible.gagner_moral(m)
				else:
					cible.perdre_moral(-m)
				textes.append("Moral %+d" % int(m))
				_bulle(cible, "Moral %+d" % int(m), C_MORAL if m > 0 else C_DEBUFF, 0.6 + textes.size() * 0.35)
			if comp.has("jauge"):
				cible.jauge = maxf(0.0, cible.jauge + float(comp.jauge))
				textes.append("jauge %+d" % int(comp.jauge))
			if comp.get("purge", false):
				var n_avant: int = cible.effets.size()
				cible.effets = cible.effets.filter(func(x): return not Combattant.negatif(x) or x.has("blessure"))
				textes.append("%d effet(s) négatif(s) retiré(s)" % (n_avant - cible.effets.size()))
				_bulle(cible, "Purifié", C_BUFF, 0.9)
			_ecrire("%s · [color=#%s]%s[/color] → %s : %s." % [acteur.nom, coul, comp.nom, cible.nom, ", ".join(textes)])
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


## Qui protège ce combattant (effet « protege » posé par un allié encore debout), sinon null.
func _protecteur(cible):
	for e in cible.effets:
		if e.stat == "protege":
			for x in combattants:
				if x.id == e.get("par", "") and x != cible and x.vivant() and x.camp == cible.camp:
					return x
	return null


## Le bouclier absorbe une partie des dégâts. Renvoie ce qui a été absorbé.
func _absorber(cible, montant: int) -> int:
	for e in cible.effets:
		if e.stat == "bouclier" and e.valeur > 0.0:
			var a := mini(montant, int(e.valeur))
			e.valeur -= a
			if e.valeur <= 0.0:
				cible.effets.erase(e)
			return a
	return 0


## Après un coup qui porte : Épines (renvoi), Drain, recul de jauge.
func _apres_coup(acteur, cible, comp: Dictionary, montant: int) -> void:
	if montant <= 0:
		return
	var charges_avant := _echo_charges
	_suivre_charge(cible, comp, montant)
	if cible.camp == "heros" and not cible.invocation and not cible.vivant():
		_echo_ko = true
	_suivre_coup(acteur, cible, montant, _echo_charges > charges_avant)
	var renvoi: float = cible.modificateur("renvoi")
	if renvoi > 0.0 and comp.get("portee", "") == "melee" and acteur.vivant():
		var r := int(round(montant * renvoi))
		if r > 0:
			acteur.pv = maxi(1, acteur.pv - r)  # les épines blessent, elles ne tuent pas
			_bulle(acteur, "Épines −%d" % r, C_DEBUFF, 0.9)
			_ecrire("Les épines de %s renvoient %d dégâts à %s." % [cible.nom, r, acteur.nom])
	if comp.has("drain"):
		var soin := int(round(montant * float(comp.drain) * (1.0 + float(acteur.speciaux.get("drain_bonus", 0.0)))))
		# drain_vers : « allie » = l'allié le plus blessé, « equipe » = partagé entre tous les alliés debout.
		var vers := str(comp.get("drain_vers", ""))
		var receveurs: Array = [acteur]
		var debout := combattants.filter(func(x): return x.camp == acteur.camp and x.vivant())
		if vers == "allie" and not debout.is_empty():
			debout.sort_custom(func(a1, b1): return float(a1.pv) / a1.pv_max < float(b1.pv) / b1.pv_max)
			receveurs = [debout[0]]
		elif vers == "equipe" and not debout.is_empty():
			receveurs = debout
		var part := int(round(float(soin) / receveurs.size()))
		for rx in receveurs:
			var gx := _soin_recu(rx, part) if rx != acteur else part
			rx.pv = mini(rx.pv_max, rx.pv + gx)
			_bulle(rx, "+%d" % gx, C_BUFF, 0.9)
		_ecrire("%s draine %d PV%s." % [acteur.nom, soin, "" if receveurs == [acteur] else " pour %s" % ", ".join(receveurs.map(func(x): return x.nom))])
	# Fusion Soif : une part des dégâts revient en PV. Fusion Communion : soigne toute l'équipe.
	var vv: float = acteur.modificateur("vol_vie")
	if vv > 0.0 and acteur.vivant():
		var g := int(round(montant * vv))
		acteur.pv = mini(acteur.pv_max, acteur.pv + g)
		_bulle(acteur, "+%d" % g, C_BUFF, 0.9)
		_ecrire("%s boit %d PV (Soif)." % [acteur.nom, g])
	var cm: float = acteur.modificateur("communion")
	if cm > 0.0:
		var g2 := int(round(montant * cm))
		for x in combattants:
			if x.camp == acteur.camp and x.vivant() and x.pv < x.pv_max:
				var gx := _soin_recu(x, g2)
				x.pv = mini(x.pv_max, x.pv + gx)
				_bulle(x, "+%d" % gx, C_BUFF, 1.0)
		_ecrire("Communion : %d PV pour chaque allié." % g2)
	# Riposte (Briseur) : rend un coup de mêlée.
	var rip: float = cible.modificateur("riposte")
	if rip > 0.0 and comp.get("portee", "") == "melee" and cible.vivant() and acteur.vivant() and acteur.camp != cible.camp:
		var rr := Regles.prevoir(cible, acteur, {"type": "degats", "nature": "physique", "element": "neutre", "puissance": rip, "portee": "distance"})
		var dr := int(rr.min)
		acteur.pv = maxi(0, acteur.pv - dr)
		_bulle(acteur, "Riposte −%d" % dr, C_DEBUFF, 1.0)
		_ecrire("%s riposte : %d dégâts à %s." % [cible.nom, dr, acteur.nom])
		if not acteur.vivant():
			_moral_chute(acteur)
			if acteur.noeud:
				acteur.noeud.visible = false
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
	# Taillade vaillante : un coup qui porte redonne du cœur à toute l'équipe.
	if comp.has("moral_allies"):
		for x in combattants:
			if x.camp == acteur.camp and x.vivant():
				x.gagner_moral(float(comp.moral_allies))
		_ecrire("L'équipe de %s reprend courage (Moral +%d)." % [acteur.nom, int(comp.moral_allies)])
	# Dissipation (Sort, face Bon) : retire le bonus le plus récent de la cible.
	if comp.get("dissipe", 0) and cible.vivant():
		for i in range(cible.effets.size() - 1, -1, -1):
			var e: Dictionary = cible.effets[i]
			if not Combattant.negatif(e) and int(e.get("tours", 0)) < 99 and not e.has("blessure") and e.stat != "fusion":
				cible.effets.remove_at(i)
				_bulle(cible, "Dissipé", C_DEBUFF, 1.0)
				_ecrire("%s perd %s." % [cible.nom, Combattant.texte_effet(e)])
				break
	if comp.has("jauge") and cible.vivant():
		cible.jauge = maxf(0.0, cible.jauge + float(comp.jauge))
		_ecrire("La jauge de %s recule de %d." % [cible.nom, -int(comp.jauge)])
	# Un coup réveille la cible endormie.
	_reveiller(cible)
	# Réactions entre éléments : la trace laissée par un élément, puis le second qui la fait réagir.
	_impregner(acteur, cible, comp, montant)
	# Effets posés par le coup (brûlure, lenteur…) : seulement s'il a porté.
	if cible.vivant():
		for e in comp.get("effets_cible", []):
			cible.ajouter_effet(e, false)
			_bulle(cible, _tag_effet(e), C_DEBUFF if float(e.valeur) < 0.0 or e.stat == "brulure" else C_BUFF, 1.1)
			_ecrire("%s : %s." % [cible.nom, Combattant.texte_effet(e)])


# --- Réactions entre éléments (donnees/elements.json › reactions) ---

func _regles_reactions() -> Dictionary:
	return Donnees.valeur("elements", "reactions", {})


func _reaction_de(a: String, b: String) -> Dictionary:
	var l := [a, b]
	l.sort()
	var r = _regles_reactions().get("+".join(l), {})
	return r if r is Dictionary else {}


## L'élément dont la cible garde la trace (« » si aucune).
func _trace_de(c) -> String:
	for e in c.effets:
		if e.stat == "trace":
			return str(e.get("element", ""))
	return ""


func _effacer_trace(c) -> void:
	c.effets = c.effets.filter(func(e): return e.stat != "trace")


## Un coup d'élément porte : soit il réagit avec la trace d'un autre élément, soit il laisse la sienne.
## Une créature de forme Alliée déclenche seule la réaction de ses deux éléments.
func _impregner(acteur, cible, comp: Dictionary, montant: int) -> void:
	var el := str(comp.get("element", "neutre"))
	if el in ["", "neutre", "heros", "faune"] or not cible.vivant() or acteur.camp == cible.camp:
		return
	var reac := {}
	var trace := _trace_de(cible)
	if trace != "" and trace != el:
		reac = _reaction_de(el, trace)
	if reac.is_empty() and acteur.creature and acteur.elements.size() >= 2 and el in acteur.elements \
			and int(acteur.get_meta("reaction_recharge", 0)) <= 0:
		var autre: String = str(acteur.elements[1] if acteur.elements[0] == el else acteur.elements[0])
		if Creature.type_paire(el, autre) == "alliee":
			reac = _reaction_de(el, autre)
			if not reac.is_empty():
				acteur.set_meta("reaction_recharge", int(_regles_reactions().get("recharge_alliee", 3)))
	if reac.is_empty():
		if el in ["feu", "vent", "foudre", "eau", "flore", "terre"]:
			cible.ajouter_effet({"id": "trace", "stat": "trace", "valeur": 0.0, "tours": int(_regles_reactions().get("duree_trace", 2)),
				"element": el, "nom_element": Elements.nom(el)}, false)
		return
	_effacer_trace(cible)
	_declencher_reaction(reac, acteur, cible, montant)


func _declencher_reaction(reac: Dictionary, acteur, cible, montant: int) -> void:
	var nom := str(reac.get("nom", "Réaction"))
	var coul := Color(1.0, 0.85, 0.45)
	_bulle(cible, nom + " !", coul, 1.5)
	Sons.jouer("critique")
	match str(reac.get("id", "")):
		"brasier":
			var part := int(round(montant * float(reac.get("propagation", 0.5))))
			var touches: PackedStringArray = []
			for x in combattants:
				if x != cible and x.camp == cible.camp and x.vivant() and x.rangee == cible.rangee:
					_blesser_reaction(x, maxi(1, part), coul)
					touches.append(x.nom)
			_ecrire("[color=#%s]Brasier : le feu se propage à la rangée%s.[/color]" % [coul.to_html(false), (" (%s, %d chacun)" % [", ".join(touches), part]) if not touches.is_empty() else ", personne d'autre n'y est"])
		"orage":
			var d := _degats_reaction(acteur, cible, "foudre", float(reac.get("eclair", 0.9)))
			_blesser_reaction(cible, d, coul)
			_ecrire("[color=#%s]Orage : un éclair tombe sur %s, %d dégâts.[/color]" % [coul.to_html(false), cible.nom, d])
		"vapeur":
			for x in combattants:
				if x.vivant():
					x.ajouter_effet({"id": "vapeur", "stat": "precision", "valeur": float(reac.get("precision", -15)), "tours": int(reac.get("tours", 2))}, x == _actif)
			_ecrire("[color=#%s]Vapeur : un brouillard couvre le terrain, Précision %d pour tous pendant %d tours.[/color]" % [coul.to_html(false), int(reac.get("precision", -15)), int(reac.get("tours", 2))])
		"floraison":
			cible.ajouter_effet({"id": "lianes", "stat": "sonne", "valeur": -1.0, "tours": 1}, false)
			_ecrire("[color=#%s]Floraison : des lianes immobilisent %s, qui perd son prochain tour.[/color]" % [coul.to_html(false), cible.nom])
		"electrocution":
			var noms: PackedStringArray = []
			var cibles := [cible]
			for x in combattants:
				if x != cible and x.vivant() and _trace_de(x) == "eau":
					cibles.append(x)
			for x in cibles:
				var d2 := _degats_reaction(acteur, x, "foudre", float(reac.get("puissance", 0.7)))
				if x != cible:
					_effacer_trace(x)
				_blesser_reaction(x, d2, coul)
				noms.append("%s %d" % [x.nom, d2])
			_ecrire("[color=#%s]Électrocution : la décharge court dans l'eau (%s).[/color]" % [coul.to_html(false), ", ".join(noms)])
		"incendie":
			cible.ajouter_effet({"id": "incendie", "stat": "brulure", "valeur": float(reac.get("brulure", 0.03)), "tours": int(reac.get("tours", 4)),
				"croissance": float(reac.get("croissance", 0.02))}, false)
			_ecrire("[color=#%s]Incendie : %s brûle, et le feu grossit à chaque tour.[/color]" % [coul.to_html(false), cible.nom])
	Journal.info("Réaction %s sur %s." % [nom, cible.nom])


## Dégâts d'une réaction : magiques, de l'élément, comparés à la RÉS de la cible (au moins 1, 0 si l'élément la nourrit).
func _degats_reaction(acteur, cible, element: String, puissance: float) -> int:
	var r := Regles.prevoir(acteur, cible, {"type": "degats", "nature": "magique", "element": element, "puissance": puissance, "portee": "distance"})
	if r.nourrit:
		return 0
	return maxi(1, int(r.min))


func _blesser_reaction(x, d: int, coul: Color) -> void:
	if d <= 0 or not x.vivant():
		return
	if Partie.dieu and x.camp == "heros":
		return
	_reveiller(x)
	d = _encaisser(x, d)
	x.pv = maxi(0, x.pv - d)
	_bulle(x, "−%d" % d, coul, 1.0)
	_secouer(x)
	if not x.vivant():
		Sons.jouer("ko")
		_moral_chute(x)
		_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), x.nom])
		if x.noeud:
			x.noeud.visible = false


## Floraison sur un allié : un soin d'Eau ou de Flore sur un allié qui porte la trace de l'autre élément.
func _floraison_alliee(acteur, cible, comp: Dictionary) -> void:
	var el := str(comp.get("element", "neutre"))
	var trace := _trace_de(cible)
	if trace == "" or trace == el:
		return
	var reac := _reaction_de(el, trace)
	if str(reac.get("id", "")) != "floraison":
		return
	_effacer_trace(cible)
	cible.ajouter_effet({"id": "floraison", "stat": "regen", "valeur": float(reac.get("regen", 0.06)), "tours": int(reac.get("tours", 3))}, cible == acteur)
	_bulle(cible, "Floraison !", C_BUFF, 1.4)
	_ecrire("[color=#%s]Floraison : %s se couvre de fleurs, %d %% des PV par tour pendant %d tours.[/color]" % [C_BUFF.to_html(false), cible.nom, int(round(float(reac.get("regen", 0.06)) * 100.0)), int(reac.get("tours", 3))])


## Brûlure, poison et régénération : au début du tour du porteur.
## Soin reçu, après les Côtes fêlées et autres « soins reçus » (au moins 1).
func _soin_recu(c, montant: float) -> int:
	return maxi(1, int(round(montant * maxf(0.0, 1.0 + c.modificateur("soins_recus") + float(c.speciaux.get("soins_recus", 0.0))))))


## Serment tenu (Porte-Serment) : une fois par combat, un allié qui devrait tomber reste à 1 PV.
func _serment_tenu(cible) -> bool:
	for x in combattants:
		if x.camp == cible.camp and x.vivant() and float(x.speciaux.get("serment_tenu", 0.0)) > 0.0 and not x.has_meta("serment_pris"):
			x.set_meta("serment_pris", true)
			return true
	return false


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
	return Donnees.valeur("blessures", "statuts", {})


## Sommeil (perd ses tours jusqu'au réveil) ou paralysie (vraie chance de perdre le tour).
func _statut_bloque(c) -> bool:
	if c.modificateur("sommeil") > 0.0:
		_bulle(c, "Endormi", C_DEBUFF, 0.8)
		_ecrire("%s dort et ne joue pas (un coup le réveille)." % c.nom)
		_maj_interface()
		await _attendre(0.6)
		return true
	if c.modificateur("paralysie") > 0.0:
		var chance := float(_regles_statuts().get("paralysie_chance", 50))
		if rng.randf() * 100.0 < chance:
			_bulle(c, "Paralysé", C_DEBUFF, 0.8)
			_ecrire("%s est paralysé et perd son tour (%d %%)." % [c.nom, int(chance)])
			_maj_interface()
			await _attendre(0.6)
			return true
	return false


func _reveiller(c) -> void:
	if c.modificateur("sommeil") > 0.0 and c.vivant():
		c.effets = c.effets.filter(func(e): return e.stat != "sommeil")
		_bulle(c, "Réveillé", C_TEXTE, 1.2)


## Sonné : le combattant perd ce tour, puis se reprend.
func _sonne(c) -> bool:
	if c.modificateur("sonne") >= 0.0:
		return false
	c.effets = c.effets.filter(func(e): return e.stat != "sonne")
	_bulle(c, "Sonné", C_DEBUFF, 0.8)
	_ecrire("%s est sonné et perd son tour." % c.nom)
	_maj_interface()
	await _attendre(0.6)
	return true


func _effets_debut(c) -> void:
	if int(c.get_meta("reaction_recharge", 0)) > 0:
		c.set_meta("reaction_recharge", int(c.get_meta("reaction_recharge", 0)) - 1)
	for e in c.effets.duplicate():
		if not c.vivant():
			return
		if e.stat == "brulure":
			var d := maxi(1, int(round(c.pv_max * float(e.valeur))))
			if e.has("croissance"):
				e.valeur = float(e.valeur) + float(e.croissance)  # Incendie : le feu grossit
			c.pv = maxi(0, c.pv - d)
			_bulle(c, "−%d" % d, C_DEBUFF, 0.8)
			_ecrire("%s souffre (%s) : %d dégâts." % [c.nom, "saignement" if e.get("saignement", false) else ("poison" if e.id == "poison" else "brûlure"), d])
			if not c.vivant():
				Sons.jouer("ko")
				_moral_chute(c)
				_ecrire("[color=#%s]%s est vaincu.[/color]" % [C_GRIS.to_html(false), c.nom])
				if c.noeud:
					c.noeud.visible = false
		elif e.stat == "banniere":
			c.gagner_moral(float(e.valeur))
		elif e.stat == "regen":
			var g := maxi(1, _soin_recu(c, c.pv_max * float(e.valeur)))
			c.pv = mini(c.pv_max, c.pv + g)
			_bulle(c, "+%d" % g, C_BUFF, 0.8)


# --- Fusion héros + créature (donnees/fusion.json) ---
# La jauge se remplit quand le héros ou sa créature frappe, est frappé ou soigne. Pleine, le héros
# fusionne au début de son tour (sans perdre le tour) : la créature se fond en lui pendant 3 actions.
# Le couple de rôles (Voie principale du héros + rôle de la créature) choisit la fusion.

func _role_norme(r: String) -> String:
	r = r.to_lower().replace("é", "e").replace("â", "a").trim_prefix("creature · ").trim_prefix("créature · ")
	if r.begins_with("deg"):
		return "degats"
	if r.begins_with("soi") or r.begins_with("gue"):
		return "soin"
	if r.begins_with("tan"):
		return "tank"
	if r.begins_with("sou"):
		return "soutien"
	return "degats"


func _role_fusion(c) -> String:
	if c.creature:
		return _role_norme(str(Creature.animal(c.animal).get("role", c.role)))
	return _role_norme(str(Voies.voie(c.voie).get("role", c.role)) if c.voie != "" else str(c.role))


func _heros_de(id_heros: String):
	for x in combattants:
		if str(x.id) == id_heros and not x.creature and x.camp == "heros":
			return x
	return null


## Héros dont la jauge de fusion compte ce combattant (lui, ou le maître d'une créature) ; "" sinon.
func _proprio_fusion(c) -> String:
	if c == null or c.camp != "heros" or c.allie or c.invocation:
		return ""
	return str(c.maitre) if c.creature else str(c.id)


func _cle_fusion(h, cr) -> String:
	return "%s+%s" % [_role_fusion(h), _role_fusion(cr)]


## Gain de jauge : part (0 à 1) × points de la règle (inflige, subi, soin, par_tour). Rôles différents : +15 %.
func _gagner_fusion(c, part: float, regle: String) -> void:
	var id := _proprio_fusion(c)
	if id == "" or _fusions.has(id) or part <= 0.0:
		return
	var h = _heros_de(id)
	if h == null or not h.vivant():
		return
	var cr = _creature_de(h)
	if cr == null:
		return
	var cfg := _cfg_fusion()
	var mx := float(cfg.get("max", 100))
	var mult := 1.0 + float(h.speciaux.get("jauge_fusion", 0.0))
	# Charme du lien (porté par la créature) : la jauge de fusion monte plus vite.
	if not Partie.creature(str(h.id)).is_empty():
		mult += Creature.bonus_charme(Partie.creature(str(h.id)), "jauge_fusion")
	if _role_fusion(h) != _role_fusion(cr):
		mult += float(Donnees.valeur("fusion", "roles_differents", 0.15))
	var avant := float(_jauge_fusion.get(id, 0.0))
	var apres := minf(mx, avant + part * float(cfg.get(regle, 0.0)) * mult)
	_jauge_fusion[id] = apres
	if avant < mx and apres >= mx:
		_bulle(h, "Fusion prête", C_FUSION, 1.3)
		_ecrire("[color=#%s]La jauge de fusion de %s et %s est pleine.[/color]" % [C_FUSION.to_html(false), h.nom, cr.nom])


func _fusion_possible(c) -> bool:
	if c.creature or c.camp != "heros" or c.allie or c.invocation or _fusions.has(str(c.id)):
		return false
	var cr = _creature_de(c)
	return cr != null and cr.vivant() and float(_jauge_fusion.get(str(c.id), 0.0)) >= float(_cfg_fusion().get("max", 100))


## Ce que donnerait la fusion de ce héros, pour la fiche : {cle, nom, desc, meme}.
func _apercu_fusion(h) -> Dictionary:
	var cr = _creature_de(h)
	if cr == null:
		return {}
	var cle := _cle_fusion(h, cr)
	var f: Dictionary = Donnees.table("fusion", "fusions").get(cle, {})
	return {"cle": cle, "nom": f.get("nom", cle), "desc": f.get("desc", ""), "meme": _role_fusion(h) == _role_fusion(cr), "creature": cr.nom}


func _fusionner(h) -> void:
	var cr = _creature_de(h)
	if cr == null:
		return
	if not Partie.simulation:
		Partie.Plateforme.debloquer_succes("premiere_fusion")
	var cle := _cle_fusion(h, cr)
	var f: Dictionary = Donnees.table("fusion", "fusions").get(cle, {})
	if f.is_empty():
		return
	Sons.jouer_parmi(["fusion", "effet"], 0.0)
	var k := 1.0 + (float(Donnees.valeur("fusion", "meme_role", 0.2)) if _role_fusion(h) == _role_fusion(cr) else 0.0)
	var duree := int(Donnees.valeur("fusion", "duree", 3))
	var nom := str(f.get("nom", cle))
	_jauge_fusion[str(h.id)] = 0.0
	_fusions[str(h.id)] = {"creature": cr, "cle": cle, "nom": nom}
	var echelle := func(e: Dictionary) -> float:
		return float(e.valeur) if e.stat in ["provoque", "invulnerable"] else float(e.valeur) * k
	# Le héros : effets de la fusion pendant ses « duree » actions (celle-ci comprise).
	h.ajouter_effet({"id": "fusion", "stat": "fusion", "valeur": 1.0, "tours": duree, "nom": nom}, false)
	for e0 in f.get("effets", []):
		var e: Dictionary = e0
		h.ajouter_effet({"id": "fusion_" + str(e.stat), "stat": e.stat, "valeur": echelle.call(e), "tours": int(e.get("tours", duree))}, false)
	# Toute l'équipe.
	var allies := combattants.filter(func(x): return x.camp == h.camp and x.vivant() and x != cr)
	for x in allies:
		for e0 in f.get("allies", []):
			var e: Dictionary = e0
			x.ajouter_effet({"id": "fusion_al_" + str(e.stat), "stat": e.stat, "valeur": echelle.call(e), "tours": int(e.get("tours", duree))}, x == h)
		if f.has("bouclier_allies_pct"):
			var pts: float = round(x.pv_max * float(f.bouclier_allies_pct) * k / 100.0)
			x.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": pts, "tours": duree}, x == h)
			_bulle(x, "Bouclier %d" % int(pts), C_ALLIE, 1.0)
		if f.has("moral_allies"):
			x.gagner_moral(float(f.moral_allies) * k)
		if f.get("purge_allies", false):
			x.effets = x.effets.filter(func(e): return not Combattant.negatif(e) or e.has("blessure"))
		if f.get("doubler_buffs", false):
			for e in x.effets:
				if not Combattant.negatif(e) and int(e.get("tours", 0)) < 99 and not str(e.get("id", "")).begins_with("fusion"):
					e.tours = int(e.tours) * 2
		if f.has("jauge_allies") and x != h:
			x.jauge += float(f.jauge_allies) * k
	# La créature se fond dans le héros : elle quitte le terrain le temps de la fusion.
	cr.enfui = true
	Sons.jouer("fortune")
	_bulle(h, "Fusion : %s" % nom, C_FUSION, 1.6)
	_ecrire("[color=#%s][b]%s et %s fusionnent : %s ![/b][/color] %s%s" % [C_FUSION.to_html(false), h.nom, cr.nom, nom, f.get("desc", ""),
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
	var fu: Dictionary = _fusions.get(id_heros, {})
	if fu.is_empty():
		return
	_fusions.erase(id_heros)
	var cr = fu.creature
	cr.enfui = false
	cr.jauge = 0.0
	var h = _heros_de(id_heros)
	if h:
		h.effets = h.effets.filter(func(e): return not str(e.get("id", "")).begins_with("fusion_") and e.stat != "fusion")
		if h.noeud and not Partie.simulation:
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
	for id in _fusions.keys():
		var h = _heros_de(str(id))
		if h == null or not h.vivant() or h.modificateur("fusion") <= 0.0:
			_fin_fusion(str(id))


## Citadelle : un allié fusionné encaisse une part des dégâts visant un autre allié. Renvoie ce qui reste à la cible.
func _encaisser(cible, montant: int) -> int:
	# Lien vital (Sentinelle) : le lanceur prend une part des dégâts de l'allié lié.
	for e in cible.effets:
		if e.stat == "lien":
			for x in combattants:
				if str(x.id) == str(e.get("par", "")) and x != cible and x.vivant():
					var pris_l := int(round(montant * clampf(float(e.valeur), 0.0, 1.0)))
					x.pv = maxi(1, x.pv - pris_l)
					_bulle(x, "Lien −%d" % pris_l, C_ALLIE, 1.1)
					_ecrire("%s prend %d dégâts à la place de %s (Lien vital)." % [x.nom, pris_l, cible.nom])
					return montant - pris_l
	for x in combattants:
		if x == cible or x.camp != cible.camp or not x.vivant():
			continue
		var part: float = x.modificateur("encaisse")
		# Couverture (passif du Rempart) : seulement pour un allié sous 30 % de ses PV.
		if part <= 0.0 and float(cible.pv) < cible.pv_max * 0.3:
			part = float(x.speciaux.get("couverture", 0.0))
		if part > 0.0:
			var pris := int(round(montant * clampf(part, 0.0, 1.0)))
			if pris > 0:
				x.pv = maxi(1, x.pv - pris)
				_bulle(x, "Citadelle −%d" % pris, C_FUSION, 1.1)
				_ecrire("%s encaisse %d dégâts à la place de %s." % [x.nom, pris, cible.nom])
				return montant - pris
	return montant
