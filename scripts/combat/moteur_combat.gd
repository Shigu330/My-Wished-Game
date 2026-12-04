extends RefCounted
## Moteur de combat (audit du 03/12, C-1 ; plan studio é13 ; SUIVI P-204) : l'état et les règles du
## combat, sans aucun nœud ni écran. L'arène garde l'affichage : elle lit l'état ici et joue les
## événements que le moteur lui rend. C'est le socle des formations, de l'IA et de la coop.
## Lot 1 : ordre des tours, mise en place, Moral, statuts qui font perdre le tour, effets du début
## de tour, cibles valides, protection, bouclier, soins reçus, fin du combat.
## Lot 2a : la fusion héros + créature (jauge, fusion, fin de fusion) et les dégâts pris à la place d'un allié.
## Lot 2b : les actions sans jet de dés : soin, relever, passer, effet (bonus, malus, jauge, Moral, purge…).
## Un événement : {"quoi": "journal" | "bulle" | "bulle_effet" | "tombe", "c": combattant, "texte": …, "teinte": …}
## (« bulle_effet » porte l'effet posé, dans "effet" : l'arène en tire l'étiquette affichée).
## (teintes : "or", "buff", "debuff", "gris", "texte", "allie", "fusion" ; l'arène choisit la couleur).
## Règle de ce fichier, vérifiée par tests/test_moteur_combat.gd : ni nœud, ni attente, ni son, ni écran.

const Combattant := preload("res://scripts/combat/combattant.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const Elements := preload("res://scripts/combat/elements.gd")

## Jauge de tour (Règles du Pacte) : chaque instant, jauge += VIT ; à 1000, on joue et on repart à 0.
const JAUGE_TOUR := 1000.0
## Sous-nombre : un combattant dont le camp est moins nombreux perd 5 de Moral au début de son tour (par défaut ;
## voir sous_nombre).
const MORAL_SOUS_NOMBRE := 5.0

var combattants: Array = []
## Le groupe ennemi est un groupe « boss » (groupes.json) : son premier ennemi est le chef (C-6). L'arène le règle.
var groupe_boss := false
## Fusion héros + créature : jauge par héros (0 à max) et fusions en cours {creature, cle, nom}.
var jauge_fusion := {}
var fusions := {}
## Hasard du combat à graine connue : même graine + mêmes actions = même combat.
var rng := RandomNumberGenerator.new()


# --- Mise en place ---

## Début du combat : jauges de départ (VIT × 10, les plus rapides ouvrent), pouvoirs des formes
## légendaires et passifs qui durent tout le combat. « surprise » : tout le groupe agit avant l'ennemi.
func preparer(surprise := false) -> Array:
	var ev: Array = []
	for c in combattants:
		c.jauge = c.stat("vitesse") * 10.0 + float(c.get_meta("jauge_panoplie", 0.0)) + float(c.speciaux.get("jauge_depart", 0.0))
		ev.append_array(pouvoir_legendaire(c))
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
	if surprise:
		for c in combattants:
			if c.camp == "heros":
				c.jauge = JAUGE_TOUR - 1.0 - (100.0 - c.stat("vitesse"))
			else:
				c.jauge = 0.0
		ev.append({"quoi": "journal", "texte": "Attaque surprise ! Le groupe frappe le premier.", "teinte": "or"})
	return ev


## Forme légendaire : effets de son pouvoir posés au début du combat (lui, l'équipe, sa rangée, la rangée avant).
func pouvoir_legendaire(c) -> Array:
	var pw: Dictionary = c.pouvoir
	if pw.is_empty():
		return []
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
	return [{"quoi": "journal", "c": c, "texte": "%s : %s" % [c.nom, str(pw.get("texte", ""))], "teinte": "or"}]


# --- Ordre des tours ---

## Avance le temps jusqu'au prochain combattant prêt et le renvoie (sa jauge repart à 0).
func prochain():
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


## Les n prochains tours, simulés sans rien changer (pour la barre du haut).
func prevision_tours(n: int) -> Array:
	var vivants := combattants.filter(func(x): return x.vivant())
	var jauges := {}
	for x in vivants:
		jauges[x] = x.jauge
	var liste: Array = []
	while liste.size() < n and not vivants.is_empty():
		var choisi = null
		var t_min := INF
		for x in vivants:
			var t: float = maxf(0.0, JAUGE_TOUR - jauges[x]) / maxf(1.0, x.stat("vitesse"))
			if t < t_min - 0.000001:
				t_min = t
				choisi = x
		for x in vivants:
			jauges[x] += x.stat("vitesse") * t_min
		jauges[choisi] = 0.0
		liste.append(choisi)
	return liste


# --- Moral ---

## Sous-nombre : renvoie true si le camp du combattant est moins nombreux (il perd alors du Moral).
## Règle dans groupes.json › rencontres › moral_sous_nombre (C-6) : « perte » (MORAL_SOUS_NOMBRE par défaut) ;
## « epargne_chefs » : un gardien ou le chef d'un groupe « boss », faits pour tenir seuls contre l'équipe,
## n'en perdent pas (le reste, Cri d'effroi, Brame, coups, les touche toujours). Un allié n'est jamais épargné.
## Renvoie true si le combattant a perdu du Moral.
func sous_nombre(c) -> bool:
	var miens := combattants.filter(func(x): return x.camp == c.camp and x.vivant()).size()
	var autres := combattants.filter(func(x): return x.camp != c.camp and x.vivant()).size()
	if miens >= autres:
		return false
	var regle: Dictionary = Donnees.valeur("groupes", "rencontres", {}).get("moral_sous_nombre", {})
	if bool(regle.get("epargne_chefs", true)) and chef_ennemi(c):
		return false
	c.perdre_moral(float(regle.get("perte", MORAL_SOUS_NOMBRE)))
	return true


## Chef ennemi (C-6) : un gardien ennemi, ou le premier ennemi d'un groupe « boss » (groupe_boss).
func chef_ennemi(c) -> bool:
	if c.camp != "ennemis":
		return false
	if not c.gardien.is_empty():
		return true
	if not groupe_boss:
		return false
	var ennemis := combattants.filter(func(x): return x.camp == "ennemis")
	return not ennemis.is_empty() and ennemis[0] == c


## Moral quand un combattant tombe : −15 pour ses alliés (−30 de plus pour sa créature), +10 pour ses ennemis.
func moral_chute(tombe) -> void:
	for x in combattants:
		if x == tombe or not x.vivant():
			continue
		if x.camp == tombe.camp:
			x.perdre_moral(15.0)
			if x.creature and x.maitre == tombe.id:
				x.perdre_moral(30.0)
		else:
			x.gagner_moral(10.0)


# --- Statuts (Règles du Pacte) ---

func regles_statuts() -> Dictionary:
	return Donnees.valeur("blessures", "statuts", {})


## Sonné : le combattant perd ce tour, puis se reprend (l'effet est retiré). Renvoie true s'il perd le tour.
func sonne(c) -> bool:
	if c.modificateur("sonne") >= 0.0:
		return false
	c.effets = c.effets.filter(func(e): return e.stat != "sonne")
	return true


## Sommeil (perd ses tours jusqu'au réveil) ou paralysie (vraie chance de perdre le tour, tirée ici).
## Renvoie "sommeil", "paralysie" (tour perdu) ou "" (il joue).
func statut_bloque(c) -> String:
	if c.modificateur("sommeil") > 0.0:
		return "sommeil"
	if c.modificateur("paralysie") > 0.0:
		if rng.randf() * 100.0 < chance_paralysie():
			return "paralysie"
	return ""


func chance_paralysie() -> float:
	return float(regles_statuts().get("paralysie_chance", 50))


## Effets du début de tour : brûlure, poison et saignement (PV perdus), Bannière (Moral), régénération.
func effets_debut(c) -> Array:
	var ev: Array = []
	if int(c.get_meta("reaction_recharge", 0)) > 0:
		c.set_meta("reaction_recharge", int(c.get_meta("reaction_recharge", 0)) - 1)
	for e in c.effets.duplicate():
		if not c.vivant():
			break
		if e.stat == "brulure":
			var d := maxi(1, int(round(c.pv_max * float(e.valeur))))
			if e.has("croissance"):
				e.valeur = float(e.valeur) + float(e.croissance)  # Incendie : le feu grossit
			c.pv = maxi(0, c.pv - d)
			ev.append({"quoi": "bulle", "c": c, "texte": "−%d" % d, "teinte": "debuff", "hauteur": 0.8})
			ev.append({"quoi": "journal", "c": c, "texte": "%s souffre (%s) : %d dégâts." % [c.nom, "saignement" if e.get("saignement", false) else ("poison" if e.id == "poison" else "brûlure"), d]})
			if not c.vivant():
				moral_chute(c)
				ev.append({"quoi": "tombe", "c": c})
		elif e.stat == "banniere":
			c.gagner_moral(float(e.valeur))
		elif e.stat == "regen":
			var g := maxi(1, soin_recu(c, c.pv_max * float(e.valeur)))
			c.pv = mini(c.pv_max, c.pv + g)
			ev.append({"quoi": "bulle", "c": c, "texte": "+%d" % g, "teinte": "buff", "hauteur": 0.8})
	return ev


# --- Cibles et défense ---

func cibles_valides(acteur, comp: Dictionary, camp_cible: String) -> Array:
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


## Qui protège ce combattant (effet « protege » posé par un allié encore debout), sinon null.
func protecteur(cible):
	for e in cible.effets:
		if e.stat == "protege":
			for x in combattants:
				if x.id == e.get("par", "") and x != cible and x.vivant() and x.camp == cible.camp:
					return x
	return null


## Le bouclier absorbe une partie des dégâts. Renvoie ce qui a été absorbé.
func absorber(cible, montant: int) -> int:
	for e in cible.effets:
		if e.stat == "bouclier" and e.valeur > 0.0:
			var a := mini(montant, int(e.valeur))
			e.valeur -= a
			if e.valeur <= 0.0:
				cible.effets.erase(e)
			return a
	return 0


## Soin réellement reçu (Soins reçus, effets et passifs compris), 1 au moins.
func soin_recu(c, montant: float) -> int:
	return maxi(1, int(round(montant * maxf(0.0, 1.0 + c.modificateur("soins_recus") + float(c.speciaux.get("soins_recus", 0.0))))))


## Serment tenu (Porte-Serment) : une fois par combat, un allié qui devrait tomber reste à 1 PV.
func serment_tenu(cible) -> bool:
	for x in combattants:
		if x.camp == cible.camp and x.vivant() and float(x.speciaux.get("serment_tenu", 0.0)) > 0.0 and not x.has_meta("serment_pris"):
			x.set_meta("serment_pris", true)
			return true
	return false


# --- Fin ---

## "victoire" (plus aucun ennemi debout), "defaite" (plus aucun héros debout) ou "" (le combat continue).
func issue() -> String:
	if not combattants.any(func(c): return c.camp == "ennemis" and c.vivant()):
		return "victoire"
	if not combattants.any(func(c): return c.camp == "heros" and c.vivant()):
		return "defaite"
	return ""


# --- Fusion héros + créature (donnees/fusion.json) ---
# La jauge se remplit quand le héros ou sa créature frappe, est frappé ou soigne. Pleine, le héros
# fusionne au début de son tour (sans perdre le tour) : la créature se fond en lui pendant 3 actions.
# Le couple de rôles (Voie principale du héros + rôle de la créature) choisit la fusion.

func cfg_fusion() -> Dictionary:
	return Donnees.table("fusion", "jauge")


func creature_de(h):
	for x in combattants:
		if x.creature and str(x.maitre) == str(h.id) and x.camp == h.camp and not x.allie:
			return x
	return null


func heros_de(id_heros: String):
	for x in combattants:
		if str(x.id) == id_heros and not x.creature and x.camp == "heros":
			return x
	return null


static func role_norme(r: String) -> String:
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


static func role_fusion(c) -> String:
	if c.creature:
		return role_norme(str(Creature.animal(c.animal).get("role", c.role)))
	return role_norme(str(Voies.voie(c.voie).get("role", c.role)) if c.voie != "" else str(c.role))


## Héros dont la jauge de fusion compte ce combattant (lui, ou le maître d'une créature) ; "" sinon.
static func proprio_fusion(c) -> String:
	if c == null or c.camp != "heros" or c.allie or c.invocation:
		return ""
	return str(c.maitre) if c.creature else str(c.id)


static func cle_fusion(h, cr) -> String:
	return "%s+%s" % [role_fusion(h), role_fusion(cr)]


## Gain de jauge : part (0 à 1) × points de la règle (inflige, subi, soin, par_tour). Rôles différents : +15 %.
func gagner_fusion(c, part: float, regle: String) -> Array:
	var id := proprio_fusion(c)
	if id == "" or fusions.has(id) or part <= 0.0:
		return []
	var h = heros_de(id)
	if h == null or not h.vivant():
		return []
	var cr = creature_de(h)
	if cr == null:
		return []
	var cfg := cfg_fusion()
	var mx := float(cfg.get("max", 100))
	var mult := 1.0 + float(h.speciaux.get("jauge_fusion", 0.0))
	# Charme du lien (porté par la créature) : la jauge de fusion monte plus vite.
	if not Partie.creature(str(h.id)).is_empty():
		mult += Creature.bonus_charme(Partie.creature(str(h.id)), "jauge_fusion")
	if role_fusion(h) != role_fusion(cr):
		mult += float(Donnees.valeur("fusion", "roles_differents", 0.15))
	var avant := float(jauge_fusion.get(id, 0.0))
	var apres := minf(mx, avant + part * float(cfg.get(regle, 0.0)) * mult)
	jauge_fusion[id] = apres
	if avant < mx and apres >= mx:
		return [{"quoi": "bulle", "c": h, "texte": "Fusion prête", "teinte": "fusion", "hauteur": 1.3},
			{"quoi": "journal", "c": h, "texte": "La jauge de fusion de %s et %s est pleine." % [h.nom, cr.nom], "teinte": "fusion"}]
	return []


func fusion_possible(c) -> bool:
	if c.creature or c.camp != "heros" or c.allie or c.invocation or fusions.has(str(c.id)):
		return false
	var cr = creature_de(c)
	return cr != null and cr.vivant() and float(jauge_fusion.get(str(c.id), 0.0)) >= float(cfg_fusion().get("max", 100))


## Ce que donnerait la fusion de ce héros, pour la fiche : {cle, nom, desc, meme}.
func apercu_fusion(h) -> Dictionary:
	var cr = creature_de(h)
	if cr == null:
		return {}
	var cle := cle_fusion(h, cr)
	var f: Dictionary = Donnees.table("fusion", "fusions").get(cle, {})
	return {"cle": cle, "nom": f.get("nom", cle), "desc": f.get("desc", ""), "meme": role_fusion(h) == role_fusion(cr), "creature": cr.nom}


## Fusion du héros et de sa créature : pose les effets (héros et équipe) et retire la créature du terrain.
## Renvoie {} si rien ne se passe, sinon {creature, nom, desc, k (bonus de même rôle), evenements}.
func fusionner(h) -> Dictionary:
	var cr = creature_de(h)
	if cr == null:
		return {}
	var cle := cle_fusion(h, cr)
	var f: Dictionary = Donnees.table("fusion", "fusions").get(cle, {})
	if f.is_empty():
		return {}
	var ev: Array = []
	var k := 1.0 + (float(Donnees.valeur("fusion", "meme_role", 0.2)) if role_fusion(h) == role_fusion(cr) else 0.0)
	var duree := int(Donnees.valeur("fusion", "duree", 3))
	var nom := str(f.get("nom", cle))
	jauge_fusion[str(h.id)] = 0.0
	fusions[str(h.id)] = {"creature": cr, "cle": cle, "nom": nom}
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
			ev.append({"quoi": "bulle", "c": x, "texte": "Bouclier %d" % int(pts), "teinte": "allie", "hauteur": 1.0})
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
	return {"creature": cr, "nom": nom, "desc": str(f.get("desc", "")), "k": k, "evenements": ev}


## Fin d'une fusion (durée écoulée, héros vaincu, fin du combat) : la créature revient sur le terrain.
## Renvoie {} s'il n'y avait pas de fusion, sinon {creature, nom, heros (ou null)}.
func fin_fusion(id_heros: String) -> Dictionary:
	var fu: Dictionary = fusions.get(id_heros, {})
	if fu.is_empty():
		return {}
	fusions.erase(id_heros)
	var cr = fu.creature
	cr.enfui = false
	cr.jauge = 0.0
	var h = heros_de(id_heros)
	if h:
		h.effets = h.effets.filter(func(e): return not str(e.get("id", "")).begins_with("fusion_") and e.stat != "fusion")
	return {"creature": cr, "nom": str(fu.nom), "heros": h}


## Fusions à défaire après un tour : celles dont l'effet « fusion » est fini ou dont le héros est tombé.
func fusions_finies() -> Array:
	var l: Array = []
	for id in fusions.keys():
		var h = heros_de(str(id))
		if h == null or not h.vivant() or h.modificateur("fusion") <= 0.0:
			l.append(str(id))
	return l


## Lien vital (Sentinelle) et Citadelle ou Couverture (Rempart) : un allié prend une part des dégâts
## visant la cible. Renvoie {reste : ce que prend encore la cible, evenements}.
func encaisser(cible, montant: int) -> Dictionary:
	# Lien vital (Sentinelle) : le lanceur prend une part des dégâts de l'allié lié.
	for e in cible.effets:
		if e.stat == "lien":
			for x in combattants:
				if str(x.id) == str(e.get("par", "")) and x != cible and x.vivant():
					var pris_l := int(round(montant * clampf(float(e.valeur), 0.0, 1.0)))
					x.pv = maxi(1, x.pv - pris_l)
					return {"reste": montant - pris_l, "evenements": [{"quoi": "bulle", "c": x, "texte": "Lien −%d" % pris_l, "teinte": "allie", "hauteur": 1.1},
						{"quoi": "journal", "c": x, "texte": "%s prend %d dégâts à la place de %s (Lien vital)." % [x.nom, pris_l, cible.nom]}]}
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
				return {"reste": montant - pris, "evenements": [{"quoi": "bulle", "c": x, "texte": "Citadelle −%d" % pris, "teinte": "fusion", "hauteur": 1.1},
					{"quoi": "journal", "c": x, "texte": "%s encaisse %d dégâts à la place de %s." % [x.nom, pris, cible.nom]}]}
	return {"reste": montant, "evenements": []}


# --- Actions sans jet (lot 2b) : soin, relever, passer, effet ---

## Soin, premier temps : PV rendus (Soins reçus compris) et jauge de fusion du soigneur.
## Renvoie {soigne, utile (PV réellement manquants rendus), evenements}.
func soigner(acteur, cible, r: Dictionary) -> Dictionary:
	var soigne := soin_recu(cible, float(r.min))
	var utile := mini(soigne, cible.pv_max - cible.pv)
	var ev: Array = gagner_fusion(acteur, float(utile) / maxf(1.0, cible.pv_max), "soin")
	cible.pv = mini(cible.pv_max, cible.pv + soigne)
	ev.append({"quoi": "bulle", "c": cible, "texte": "+%d" % soigne, "teinte": "buff"})
	return {"soigne": soigne, "utile": utile, "evenements": ev}


## Soin, second temps : Sève-Mère, purge, Moral, jauge du lanceur, soin de sa créature, effets, bouclier.
func soin_suite(acteur, cible, comp: Dictionary, r: Dictionary) -> Array:
	var ev: Array = []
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
		var crs = creature_de(acteur)
		if crs and crs.vivant():
			var gs := soin_recu(crs, float(r.min))
			crs.pv = mini(crs.pv_max, crs.pv + gs)
			ev.append({"quoi": "bulle", "c": crs, "texte": "+%d" % gs, "teinte": "buff"})
	var sm := float(acteur.speciaux.get("soin_moral", 0.0))
	if sm > 0.0:
		cible.gagner_moral(sm)
	for e in comp.get("effets_soin", []):
		cible.ajouter_effet(e, cible == acteur)
		ev.append({"quoi": "bulle_effet", "c": cible, "effet": e, "teinte": "buff", "hauteur": 1.1})
	if comp.has("bouclier_pct"):
		var pts := int(round(cible.pv_max * float(comp.bouclier_pct) / 100.0))
		cible.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": float(pts), "tours": 2}, cible == acteur)
		ev.append({"quoi": "bulle", "c": cible, "texte": "Bouclier %d" % pts, "teinte": "allie", "hauteur": 0.9})
	return ev


## Relever : un allié à terre revient avec une part de ses PV, sans ses effets (sauf ses blessures).
func relever(cible, comp: Dictionary) -> void:
	cible.pv = maxi(1, int(round(cible.pv_max * float(comp.get("pv_pct", 30)) / 100.0)))
	cible.effets = cible.effets.filter(func(e): return e.has("blessure"))
	cible.moral = maxf(cible.moral, 50.0)
	cible.jauge = 0.0
	for e in comp.get("effets", []):
		cible.ajouter_effet(e, false)
	if comp.has("bouclier_pct"):
		cible.ajouter_effet({"id": "bouclier", "stat": "bouclier", "valeur": round(cible.pv_max * float(comp.bouclier_pct) / 100.0), "tours": 2}, false)


## Passer : le combattant garde une part de sa jauge (la moitié par défaut). Renvoie cette part.
func passer(acteur, comp: Dictionary) -> float:
	var garde := float(comp.get("garde_jauge", 0.5))
	acteur.jauge = JAUGE_TOUR * garde
	return garde


## Effet (bonus, malus, absorption, échange de jauge, ordre à la créature, Moral, purge…).
## Renvoie {textes : ce qui s'est passé, pour le journal ; evenements}.
func appliquer_effet(acteur, cible, comp: Dictionary) -> Dictionary:
	var ev: Array = []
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
		var cro = creature_de(acteur)
		if cro and cro.vivant():
			cro.jauge = JAUGE_TOUR
			cro.ajouter_effet({"id": "ordre_atq", "stat": "attaque", "valeur": float(comp.ordre_creature), "tours": 1}, false)
			cro.ajouter_effet({"id": "ordre_mag", "stat": "magie", "valeur": float(comp.ordre_creature), "tours": 1}, false)
			textes.append("%s joue tout de suite" % cro.nom)
	if comp.get("avec_creature", false):
		var crw = creature_de(acteur)
		if crw and crw.vivant():
			for e in comp.effets:
				crw.ajouter_effet(e, false)
	if comp.get("remplit_fusion", false) and creature_de(acteur) != null:
		jauge_fusion[str(acteur.id)] = float(cfg_fusion().get("max", 100))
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
		ev.append({"quoi": "bulle_effet", "c": cible, "effet": e, "teinte": "buff" if positif else "debuff", "hauteur": 0.6 + textes.size() * 0.35})
	if comp.has("moral"):
		var m := float(comp.moral)
		if m >= 0.0:
			cible.gagner_moral(m)
		else:
			cible.perdre_moral(-m)
		textes.append("Moral %+d" % int(m))
		ev.append({"quoi": "bulle", "c": cible, "texte": "Moral %+d" % int(m), "teinte": "moral" if m > 0 else "debuff", "hauteur": 0.6 + textes.size() * 0.35})
	if comp.has("jauge"):
		cible.jauge = maxf(0.0, cible.jauge + float(comp.jauge))
		textes.append("jauge %+d" % int(comp.jauge))
	if comp.get("purge", false):
		var n_avant: int = cible.effets.size()
		cible.effets = cible.effets.filter(func(x): return not Combattant.negatif(x) or x.has("blessure"))
		textes.append("%d effet(s) négatif(s) retiré(s)" % (n_avant - cible.effets.size()))
		ev.append({"quoi": "bulle", "c": cible, "texte": "Purifié", "teinte": "buff", "hauteur": 0.9})
	return {"textes": textes, "evenements": ev}
