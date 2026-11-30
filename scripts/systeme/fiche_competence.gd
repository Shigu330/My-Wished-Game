extends RefCounted
## Toutes les règles chiffrées d'une compétence, en phrases courtes : rien de caché ni à deviner.
## Utilisé par la fiche du menu Équipe et par la prévision en combat.
## Chaque clé de donnees/competences.json qui change le résultat doit avoir sa phrase ici.

const Combattant := preload("res://scripts/combat/combattant.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

const CIBLES := {"ennemi": "un ennemi", "allie": "un allié", "soi": "soi-même", "allie_ko": "un allié à terre"}
const CIBLES_ZONE := {"ennemi": "tous les ennemis", "allie": "tous les alliés"}


static func _pct(v: float) -> String:
	return "%d %%" % int(round(v * 100.0))


static func _effets(liste: Array) -> String:
	var t: PackedStringArray = []
	for e in liste:
		t.append(Combattant.texte_effet(e))
	return ", ".join(t)


## La compétence telle que ce combattant la lance (combat et menu Équipe, mêmes règles) :
## « heros » = l'élément du lanceur (Évocateur, Lame-sort) ; Lame vive : l'attaque de base prend
## l'élément du héros ; une arme gravée donne son élément aux attaques physiques neutres.
static func pour_lanceur(acteur, id: String, comp: Dictionary) -> Dictionary:
	if acteur == null:
		return comp
	var el: String = acteur.element_principal()
	if str(comp.get("element", "")) == "heros":
		comp = comp.duplicate(true)
		comp.element = el
		for e in comp.get("effets", []) + comp.get("effets_cible", []):
			if str(e.get("element", "")) == "heros":
				e.element = el
				e.nom_element = load("res://scripts/combat/elements.gd").nom(el)
	if id == "attaque" and float(acteur.speciaux.get("attaque_elementaire", 0.0)) > 0.0 and el != "neutre":
		comp = comp.duplicate()
		comp.element = el
	if acteur.element_arme != "" and comp.get("type", "") == "degats" and comp.get("nature", "physique") == "physique" \
			and str(comp.get("element", "neutre")) == "neutre":
		comp = comp.duplicate()
		comp.element = acteur.element_arme
	return comp


## Nature et cible : la première ligne de toute fiche.
static func genre(comp: Dictionary) -> String:
	var g: String = {"degats": "Dégâts %s" % ("magiques (MAG contre RÉS)" if comp.get("nature", "") == "magique" else "physiques (ATQ contre DÉF)"),
		"soin": "Soin (selon MAG)", "effet": "Effet", "capture": "Apprivoiser", "passer": "Passer", "relever": "Relever"}.get(str(comp.get("type", "")), str(comp.get("type", "")))
	if comp.has("puissance"):
		g += " · puissance ×%s" % str(comp.puissance).replace(".", ",")
	return g


static func cible(comp: Dictionary) -> String:
	var c := str(comp.get("cible", ""))
	if comp.has("zone_rangee"):
		return "la rangée %s de l'équipe" % ("avant" if str(comp.zone_rangee) == "avant" else "arrière")
	if comp.get("zone", false):
		return CIBLES_ZONE.get(c, CIBLES.get(c, c)) + (" sauf soi" if comp.get("exclut_soi", false) else "")
	return CIBLES.get(c, c)


## Liste de règles précises (une par mécanique présente).
static func regles(comp: Dictionary) -> PackedStringArray:
	var r: PackedStringArray = []
	r.append("Cible : " + cible(comp))
	if comp.has("portee"):
		r.append("Portée : %s" % ("corps à corps, touche d'abord la rangée avant" if comp.portee == "melee" else "distance, n'importe quelle rangée"))
	if comp.has("precision_bonus"):
		r.append("Précision %+d" % int(comp.precision_bonus))
	if comp.has("critique_bonus"):
		r.append("Critique %+d %%" % int(comp.critique_bonus))
	if float(comp.get("ignore_res", 0.0)) > 0.0:
		r.append("Ignore %s de la %s" % [_pct(float(comp.ignore_res)), "RÉS" if comp.get("nature", "") == "magique" else "DÉF"])
	if comp.has("bonus_marque"):
		r.append("×%s sur une cible marquée" % str(1.0 + float(comp.bonus_marque)).replace(".", ","))
	if comp.has("execution"):
		var ex: Dictionary = comp.execution
		r.append("×%s si la cible a moins de %s de ses PV" % [str(ex.get("mult", 1.5)).replace(".", ","), _pct(float(ex.get("seuil", 0.3)))])
	if comp.get("balance", false):
		r.append("×(PV de la cible ÷ PV du lanceur), entre ×1 et ×2")
	if comp.has("drain"):
		r.append("Rend au lanceur %s des dégâts infligés" % _pct(float(comp.drain)))
	if comp.has("jauge"):
		r.append("Jauge de tour de la cible %+d (un tour = 1000)" % int(comp.jauge))
	if comp.get("lourde", false):
		r.append("Lourde : la jauge du lanceur recule de 300 après l'action (150 avec Fil de cristal)")
	if not comp.get("effets", []).is_empty():
		var ou := "sur la cible" if str(comp.get("type", "")) == "effet" else "posé par le coup"
		r.append("Effet %s : %s" % [ou, _effets(comp.effets)])
	if not comp.get("effets_cible", []).is_empty():
		r.append("Si le coup porte, sur la cible : " + _effets(comp.effets_cible))
	if not comp.get("effets_soi", []).is_empty():
		r.append("Sur le lanceur : " + _effets(comp.effets_soi))
	if not comp.get("effets_soin", []).is_empty():
		r.append("Avec le soin : " + _effets(comp.effets_soin))
	if comp.get("avec_creature", false):
		r.append("Les mêmes effets sur sa créature")
	if comp.has("bouclier_pct"):
		r.append("Bouclier de %d %% des PV max de la cible" % int(comp.bouclier_pct))
	if comp.has("pv_pct"):
		r.append("Ranime avec %d %% des PV max" % int(comp.pv_pct))
	if comp.get("purge", false) or comp.get("purge_soin", false):
		r.append("Retire tous les effets négatifs (pas les blessures)")
	if int(comp.get("dissipe", 0)) > 0:
		r.append("Retire le bonus le plus récent de la cible")
	if comp.has("moral"):
		r.append("Moral de la cible %+d" % int(comp.moral))
	if comp.has("moral_soin"):
		r.append("Moral du soigné %+d" % int(comp.moral_soin))
	if comp.has("moral_allies"):
		r.append("Si le coup porte : Moral de toute l'équipe %+d" % int(comp.moral_allies))
	if comp.has("amplifie"):
		r.append("Bonus en cours ×%s (une fois par bonus, durée inchangée)" % str(comp.amplifie).replace(".", ","))
	if comp.has("absorption"):
		r.append("Pendant %d tours, l'équipe est soignée au lieu d'être blessée par l'élément de la cible" % int(comp.absorption))
	if comp.get("inversion", false):
		r.append("Échange la jauge de la cible avec celle de l'allié le plus en retard")
	if comp.has("ordre_creature"):
		r.append("Sa créature joue tout de suite, ATQ et MAG %+d %% pour ce tour" % int(round(float(comp.ordre_creature) * 100.0)))
	if comp.get("soin_creature", false):
		r.append("Soigne aussi sa créature du même montant")
	if comp.get("remplit_fusion", false):
		r.append("Remplit la jauge de fusion")
	if comp.get("vol", false):
		r.append("Vol : 35 % de chances de prendre 10 + 3 × niveau Éclats, sinon un objet (Baume 40 %, Remède, Grand baume, Poussière de cristal 20 % chacun)")
	if comp.has("garde_jauge"):
		r.append("Garde %s de sa jauge pour le tour suivant" % _pct(float(comp.garde_jauge)))
	if comp.has("faces"):
		var f: PackedStringArray = []
		for al in comp.faces:
			f.append("%s : %s" % [{"bon": "Bon", "chaos": "Chaos", "neutre": "Neutre"}.get(al, al),
				Donnees.entree("competences", "competences", str(comp.faces[al])).get("nom", comp.faces[al])])
		r.append("Change selon l'alignement (" + ", ".join(f) + ")")
	if comp.get("signature", false):
		r.append("Signature de créature (combinaison de deux éléments)")
	return r
