extends RefCounted
## Composition d'un combat (C-1, lot 3 ; SUIVI P-204) : qui se bat, avec quelles fiches. Sans nœud ni écran :
## l'arène s'en sert pour poser les corps, le simulateur pour jouer avec le moteur seul.
## Fiches des combattants (héros, créatures, alliés, ennemis, bêtes sauvages), ennemis du groupe selon le budget de
## menace (rencontres.gd), panoplies, puis combattants prêts à entrer dans le moteur.

const Combattant := preload("res://scripts/combat/combattant.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Rencontres := preload("res://scripts/combat/rencontres.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const Empire := preload("res://scripts/systeme/empire.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Artisanat := preload("res://scripts/systeme/artisanat.gd")

## Le moteur du combat : son hasard (traits des bêtes sauvages) et ses compétences.
var moteur


func _init(m) -> void:
	moteur = m


## Les deux camps du combat en cours (Partie.combat_groupe, Partie.equipe_active) :
## {heros : fiches (chaque héros suivi de sa créature, puis les alliés), ennemis : fiches}.
func equipes() -> Dictionary:
	Elements.charger()
	moteur.competences = Donnees.table("competences", "competences")
	var equipe: Array = Partie.equipe_active()
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	if groupe.is_empty():
		groupe = Donnees.entree("groupes", "groupes", "patrouille_imperiale")
	# Chaque héros est suivi de sa créature du Pacte : dans la rangée choisie pour elle (menu Équipe ›
	# Formation), sinon dans celle de son héros.
	var camp_heros: Array = []
	for d in fiches(equipe):
		camp_heros.append(d)
		if Partie.a_une_creature(d.id):
			var cr_d: Dictionary = Partie.creature(d.id)
			var fc := Creature.fiche_combat(cr_d, d.id, Creature.rangee(cr_d, str(d.get("rangee", "avant"))))
			fc.competences = fc.competences.filter(func(c): return moteur.competences.has(c))
			camp_heros.append(fc)
	# Bêtes sauvages : les héros (pas les créatures) peuvent tenter de les apprivoiser.
	if groupe.get("sauvage", false) and moteur.competences.has("apprivoiser"):
		for d in camp_heros:
			if not d.get("creature", false):
				d.competences.append("apprivoiser")
	# Équilibrage façon JDR : budget de menace selon le nombre de héros (voir rencontres.gd).
	# Une paire héros + créature = un personnage de JDR ; un héros seul compte pour une demi-paire.
	# Les alliés invités ne comptent pas : ils sont la récompense des choix d'avant.
	var nb_heros := camp_heros.size() / 2.0
	for d in fiches(Partie.allies_du_combat(groupe)):
		d.allie = true
		camp_heros.append(d)
	var ennemis := composer_ennemis(groupe, nb_heros)
	# Deux ennemis du même nom : on les distingue par une lettre (Sanglier A, Sanglier B).
	var compte := {}
	for d in ennemis:
		compte[d.nom] = int(compte.get(d.nom, 0)) + 1
	var vus := {}
	for d in ennemis:
		if compte[d.nom] > 1:
			vus[d.nom] = int(vus.get(d.nom, 0)) + 1
			d.nom = "%s %s" % [d.nom, "ABCDEFGH"[vus[d.nom] - 1]]
	return {"heros": camp_heros, "ennemis": ennemis}


## Combattants d'un camp, ajoutés au moteur : PV gardés d'un combat à l'autre pour les héros, panoplies,
## rangée connue (« avant » sinon), couleur de l'élément. Renvoie la liste, dans l'ordre des fiches.
func creer(liste: Array, camp: String) -> Array:
	var cree: Array = []
	for d in liste:
		var c = Combattant.creer(d)
		c.camp = camp
		if camp == "heros":
			# Les blessures restent d'un combat à l'autre (repos au sanctuaire ou au feu de camp).
			c.pv = maxi(1, Partie.pv_actuels(c.id, c.pv_max))
			if not c.creature and not c.allie:
				effets_panoplies(c)
		if not c.rangee in ["avant", "arriere"]:
			c.rangee = "avant"
		c.couleur = Elements.couleur(c.element_principal())
		moteur.combattants.append(c)
		cree.append(c)
	return cree


func effets_panoplies(c) -> void:
	var pe := Artisanat.effets_combat(Voies.etat(str(c.id)).get("equipement", {}))
	for e in pe.effets:
		c.ajouter_effet(e, false)
	# L'élément et les effets spéciaux des 4 pièces sont déjà dans la fiche du héros (Voies.fiche).
	if float(pe.bouclier_pct) > 0.0:
		c.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(c.pv_max * float(pe.bouclier_pct) / 100.0), "tours": 999}, false)
	if float(pe.jauge) > 0.0:
		c.set_meta("jauge_panoplie", float(pe.jauge))


func fiches(ids: Array) -> Array:
	var liste: Array = []
	for id in ids:
		var niv_impose := 0
		if id is Dictionary and id.has("id"):
			niv_impose = int(id.get("niveau", 0))  # {id, niveau} : combattant monté à ce niveau
			id = id.id  # {id} : combattant ordinaire
		if id is Dictionary:
			# Bête sauvage : {animal, niveau} → stats de créature de ce niveau.
			if Creature.animal(id.get("animal", "")).is_empty():
				continue
			# Une bête sauvage connaît toute sa liste jusqu'à son niveau (P-79).
			var bete := Creature.nouvelle(id.get("animal", ""), int(id.get("niveau", 1)))
			bete.eveil = str(id.get("eveil", ""))  # « flore » : un individu déjà éveillé
			Creature.tirer_traits(bete, moteur.rng)
			var fb := Creature.fiche_combat(bete, "", Creature.animal(bete.animal).get("rangee", "avant"))
			fb.id = "sauvage_%d" % liste.size()
			fb.nom = Creature.nom(bete) if bete.eveil != "" else Creature.animal(bete.animal).get("nom", bete.animal)
			fb.eveil = bete.eveil
			fb.role = "bête sauvage"
			var noms_traits: Array = bete.get("traits", []).map(func(t): return str(Creature.trait_(str(t)).get("nom", t)))
			if bete.get("variante", "") != "":
				noms_traits.append(str(Donnees.entree("traits", "variantes", str(bete.variante)).get("nom", "")))
			if not noms_traits.is_empty():
				fb.role += " · " + ", ".join(noms_traits)
			fb.sauvage = true
			fb.animal = bete.animal
			fb.creature = false
			fb.erase("maitre")
			fb.competences = fb.competences.filter(func(c): return moteur.competences.has(c))
			Partie.voir_animal(bete.animal)
			liste.append(fb)
			continue
		var d := Donnees.entree("combattants", "combattants", id).duplicate(true)
		if d.is_empty():
			push_warning("Combattant inconnu : " + str(id))
			continue
		if d.get("camp", "") == "heros":
			# Héros : niveau, Voies, passifs et équipement (voies.gd), triche comprise.
			d = Voies.fiche(str(id))
		else:
			d.id = id
			# Niveau imposé par le groupe : il grandit comme un héros (voies.json › croissance).
			var niv0 := int(d.get("niveau", 1))
			if niv_impose > niv0:
				var cr: Dictionary = Voies.regles().get("croissance", {})
				for s in cr:
					if d.has(s):
						d[s] = int(round(float(d[s]) + float(cr[s]) * (niv_impose - niv0)))
				d.niveau = niv_impose
			# Stats changées par la triche (console).
			var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
			for s in modifs:
				d[s] = modifs[s]
		var comps: Array = d.get("competences", [])
		d.competences = comps.filter(func(c): return moteur.competences.has(c))
		if d.competences.is_empty():
			d.competences = ["attaque"] if moteur.competences.has("attaque") else []
		liste.append(d)
	return liste


func composer_ennemis(groupe: Dictionary, nb_heros: float) -> Array:
	var niv_eq := Rencontres.niveau_equipe()
	var entrees: Array = groupe.get("ennemis", []).map(func(e): return {"entree": e, "niveau": Rencontres.niveau_entree(e)})
	var par_rang := maxi(1, int(Rencontres.regles().get("niveaux_par_rang", 3)))
	# Fosse sans fond : à chaque manche, des combattants plus hauts et une menace qui monte.
	var menace := str(groupe.get("menace", "moderee"))
	var manche := int(Partie.drapeaux.get("fosse_sf_manche", 0)) + 1
	if groupe.get("fosse_sans_fond", false):
		menace = "severe" if manche <= 3 else "extreme"
		entrees = entrees.map(func(x): return {"entree": x.entree, "niveau": maxi(int(x.niveau), niv_eq) + (manche - 1)})
	var compo := Rencontres.composer(entrees, menace, nb_heros, niv_eq, int(groupe.get("max", 0)))
	# Tour réveillée (après la fin) : les ennemis ordinaires reviennent deux rangs au-dessus de l'équipe.
	var reveil: bool = Rencontres.reveil_actif() and not groupe.get("boss", false)
	var rangs_reveil := int(Rencontres.regles().get("reveil", {}).get("rangs", 2))
	var liste: Array = []
	for ch in compo.ennemis:
		var e = ch.entree
		var aj: int = ch.ajustement
		# Faune de la carte : son niveau est affiché au-dessus d'elle, on le respecte.
		if groupe.get("niveau_fixe", false):
			aj = 0
		var fiches: Array
		if reveil:
			# Réveil : niveau de l'équipe (au moins), plus deux rangs ; le budget ne l'affaiblit plus.
			var niv_r := maxi(int(ch.niveau), niv_eq) + rangs_reveil * par_rang
			aj = 0
			if e is Dictionary and e.has("animal"):
				var er: Dictionary = e.duplicate()
				er.niveau = niv_r
				fiches = fiches([er])
			else:
				fiches = fiches([{"id": e.id if e is Dictionary else e, "niveau": niv_r}])
			for d in fiches:
				d.role = "%s · réveillé" % d.get("role", "")
		elif groupe.has("echo") or groupe.get("fosse_sans_fond", false):
			# Écho d'un gardien, Fosse sans fond : jamais sous le niveau de l'équipe (un rang au-dessus pour l'Écho).
			var niv_min := niv_eq + (par_rang if groupe.has("echo") else 0)
			var id_e = e.id if e is Dictionary else e
			fiches = fiches([{"id": id_e, "niveau": maxi(int(ch.niveau), niv_min)}])
			for d in fiches:
				var f := Rencontres.facteurs(aj)
				for st in f:
					if d.has(st):
						d[st] = maxi(1, int(round(float(d[st]) * float(f[st]))))
				if groupe.get("fosse_sans_fond", false) and manche > 1:
					var mf := 1.0 + float(Rencontres.regles().get("fosse_sans_fond", {}).get("par_manche", 0.05)) * (manche - 1)
					for st in ["pv_max", "attaque", "magie", "defense", "resistance"]:
						d[st] = maxi(1, int(round(float(d[st]) * mf)))
		elif e is Dictionary and e.has("animal"):
			# Bête : l'ajustement change vraiment son niveau.
			var e2: Dictionary = e.duplicate()
			e2.niveau = maxi(1, int(ch.niveau) + aj * par_rang)
			fiches = fiches([e2])
		else:
			fiches = fiches([e])
			for d in fiches:
				var f := Rencontres.facteurs(aj)
				for st in f:
					if d.has(st):
						d[st] = maxi(1, int(round(float(d[st]) * float(f[st]))))
		for d in fiches:
			if aj != 0:
				d.role = "%s · %s" % [d.get("role", ""), Rencontres.nom_ajustement(aj)]
			d.ajustement = aj
			liste.append(d)
	# Gardiens absorbés : l'Empire, aux abois, devient brutal (donnees/empire.json › brutal).
	if Empire.rendre_brutal(groupe, liste):
		Journal.info("Empire brutal (%d gardien(s) absorbé(s)) : %s." % [Empire.niveau_brutal(), groupe.get("nom", "?")])
	# Contrainte du Pacte « Cendre » : tous les ennemis, gardiens compris, en version élite.
	if Partie.contrainte("cendre"):
		var el: Dictionary = Donnees.valeur("contraintes", "elite", {})
		for d in liste:
			for st in el:
				if d.has(st):
					d[st] = maxi(1, int(round(float(d[st]) * float(el[st]))))
	# Bête de chasse (donnees/chasses.json) : le chef du groupe est un mini-boss, plus coriace, qui porte le nom de la chasse.
	if groupe.get("trophee", false) and not liste.is_empty():
		var chef: Dictionary = liste[0]
		var bonus: Dictionary = Donnees.valeur("chasses", "bonus_trophee", {})
		for st in bonus:
			if chef.has(st):
				chef[st] = maxi(1, int(round(float(chef[st]) * float(bonus[st]))))
		chef.nom = str(groupe.get("nom", chef.nom))
		chef.role = "bête de chasse"
		Journal.info("Rencontre « %s » : %.1f paires héros + créature, niveau %d, menace %s, budget %d, dépensé %d → %s" % [
		groupe.get("nom", "?"), nb_heros, niv_eq, groupe.get("menace", "moderee"), compo.budget, compo.depense,
		", ".join(liste.map(func(d): return "%s%s" % [d.nom, (" (%s)" % Rencontres.nom_ajustement(d.ajustement)) if d.ajustement != 0 else ""]))])
	return liste
