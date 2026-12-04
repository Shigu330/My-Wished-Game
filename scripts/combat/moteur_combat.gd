extends RefCounted
## Moteur de combat (audit du 03/12, C-1 ; plan studio é13 ; SUIVI P-204) : l'état et les règles du
## combat, sans aucun nœud ni écran. L'arène garde l'affichage : elle lit l'état ici et joue les
## événements que le moteur lui rend. C'est le socle des formations, de l'IA et de la coop.
## Lot 1 : ordre des tours, mise en place, Moral, statuts qui font perdre le tour, effets du début
## de tour, cibles valides, protection, bouclier, soins reçus, fin du combat.
## Lot 2a : la fusion héros + créature (jauge, fusion, fin de fusion) et les dégâts pris à la place d'un allié.
## Lot 2b : les actions sans jet de dés : soin, relever, passer, effet (bonus, malus, jauge, Moral, purge…).
## Lot 2c : ce qui suit un coup qui porte (Épines, Drain, Soif, Communion, Riposte, Dissipation, réveil, effets
## posés) et les réactions entre éléments (trace, Brasier, Orage, Vapeur, Floraison, Électrocution, Incendie).
## Lot 2d : le coup lui-même (confusion, dégâts portés, survies à 1 PV, furie, suites, vaincu) et l'apprivoisement.
## Les jets que la Fortune peut relancer restent tirés par l'arène, qui demande le choix au joueur.
## Lot 2e : les gardiens (charge annoncée, embrasement, règles et phases, repousse, renforts) et la repousse de la Flore.
## Lot 2f : l'IA des combattants joués par le jeu (actions possibles, choix, hasard, possession).
## Lot 3 : un combat entier joué sans écran (action, tour, boucle), Fortune, Blessure grave et objets compris :
## c'est ce que joue le simulateur, sans arène. L'arène garde son propre déroulé, qui affiche et attend le joueur.
## Un événement : {"quoi": "journal" | "bulle" | "bulle_effet" | "tombe" | "cache" | "secouer" | "son" | "info",
## "c": combattant, "texte": …, "teinte": …}. « tombe » : vaincu (son, journal, disparition) ; « cache » : disparaît
## sans rien dire ; « son » : {"nom"} ; « info » : une ligne pour le fichier journal du jeu.
## (« bulle_effet » porte l'effet posé, dans "effet" : l'arène en tire l'étiquette affichée).
## (teintes : "or", "buff", "debuff", "gris", "texte", "allie", "fusion", "moral", "reaction" ; l'arène choisit la couleur).
## Règle de ce fichier, vérifiée par tests/test_moteur_combat.gd : ni nœud, ni attente, ni son, ni écran.

const Combattant := preload("res://scripts/combat/combattant.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const IA := preload("res://scripts/combat/ia.gd")
const FicheCompetence := preload("res://scripts/systeme/fiche_competence.gd")
const Regles := preload("res://scripts/combat/regles.gd")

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
## Combattant dont c'est le tour (tenu par l'arène) : un effet posé sur lui pendant son tour n'est pas décompté.
var actif = null
## Hasard du combat à graine connue : même graine + mêmes actions = même combat.
var rng := RandomNumberGenerator.new()
## Compétences du combat (donnees/competences.json, mods compris), lues par l'arène au début du combat.
var competences := {}
## Charges de gardien brisées dans ce combat (condition d'Écho).
var charges_brisees := 0
## Fortune (Règles du Pacte) : points de relance restants par héros pour ce combat (sa créature y puise aussi).
var fortune := {}
## Actions jouées dans l'ordre (pour rejouer ou synchroniser un combat).
var historique: Array = []
## Composition du combat (composition.gd), pour les fiches des renforts quand le moteur joue seul.
var composition = null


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


# --- Après un coup qui porte (lot 2c) ---

## Premier temps : Épines, Drain, Soif, Communion, Riposte.
func apres_coup_a(acteur, cible, comp: Dictionary, montant: int) -> Array:
	var ev: Array = []
	var renvoi: float = cible.modificateur("renvoi")
	if renvoi > 0.0 and comp.get("portee", "") == "melee" and acteur.vivant():
		var r := int(round(montant * renvoi))
		if r > 0:
			acteur.pv = maxi(1, acteur.pv - r)  # les épines blessent, elles ne tuent pas
			ev.append({"quoi": "bulle", "c": acteur, "texte": "Épines −%d" % r, "teinte": "debuff", "hauteur": 0.9})
			ev.append({"quoi": "journal", "c": acteur, "texte": "Les épines de %s renvoient %d dégâts à %s." % [cible.nom, r, acteur.nom]})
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
			var gx := soin_recu(rx, part) if rx != acteur else part
			rx.pv = mini(rx.pv_max, rx.pv + gx)
			ev.append({"quoi": "bulle", "c": rx, "texte": "+%d" % gx, "teinte": "buff", "hauteur": 0.9})
		ev.append({"quoi": "journal", "c": acteur, "texte": "%s draine %d PV%s." % [acteur.nom, soin, "" if receveurs == [acteur] else " pour %s" % ", ".join(receveurs.map(func(x): return x.nom))]})
	# Fusion Soif : une part des dégâts revient en PV. Fusion Communion : soigne toute l'équipe.
	var vv: float = acteur.modificateur("vol_vie")
	if vv > 0.0 and acteur.vivant():
		var g := int(round(montant * vv))
		acteur.pv = mini(acteur.pv_max, acteur.pv + g)
		ev.append({"quoi": "bulle", "c": acteur, "texte": "+%d" % g, "teinte": "buff", "hauteur": 0.9})
		ev.append({"quoi": "journal", "c": acteur, "texte": "%s boit %d PV (Soif)." % [acteur.nom, g]})
	var cm: float = acteur.modificateur("communion")
	if cm > 0.0:
		var g2 := int(round(montant * cm))
		for x in combattants:
			if x.camp == acteur.camp and x.vivant() and x.pv < x.pv_max:
				var gx := soin_recu(x, g2)
				x.pv = mini(x.pv_max, x.pv + gx)
				ev.append({"quoi": "bulle", "c": x, "texte": "+%d" % gx, "teinte": "buff", "hauteur": 1.0})
		ev.append({"quoi": "journal", "c": acteur, "texte": "Communion : %d PV pour chaque allié." % g2})
	# Riposte (Briseur) : rend un coup de mêlée.
	var rip: float = cible.modificateur("riposte")
	if rip > 0.0 and comp.get("portee", "") == "melee" and cible.vivant() and acteur.vivant() and acteur.camp != cible.camp:
		var rr := Regles.prevoir(cible, acteur, {"type": "degats", "nature": "physique", "element": "neutre", "puissance": rip, "portee": "distance"})
		var dr := int(rr.min)
		acteur.pv = maxi(0, acteur.pv - dr)
		ev.append({"quoi": "bulle", "c": acteur, "texte": "Riposte −%d" % dr, "teinte": "debuff", "hauteur": 1.0})
		ev.append({"quoi": "journal", "c": cible, "texte": "%s riposte : %d dégâts à %s." % [cible.nom, dr, acteur.nom]})
		if not acteur.vivant():
			moral_chute(acteur)
			ev.append({"quoi": "cache", "c": acteur})
	return ev


## Second temps : Moral des alliés, Dissipation, recul de jauge, réveil, réactions d'éléments, effets posés.
func apres_coup_b(acteur, cible, comp: Dictionary, montant: int) -> Array:
	var ev: Array = []
	# Taillade vaillante : un coup qui porte redonne du cœur à toute l'équipe.
	if comp.has("moral_allies"):
		for x in combattants:
			if x.camp == acteur.camp and x.vivant():
				x.gagner_moral(float(comp.moral_allies))
		ev.append({"quoi": "journal", "c": acteur, "texte": "L'équipe de %s reprend courage (Moral +%d)." % [acteur.nom, int(comp.moral_allies)]})
	# Dissipation (Sort, face Bon) : retire le bonus le plus récent de la cible.
	if comp.get("dissipe", 0) and cible.vivant():
		for i in range(cible.effets.size() - 1, -1, -1):
			var e: Dictionary = cible.effets[i]
			if not Combattant.negatif(e) and int(e.get("tours", 0)) < 99 and not e.has("blessure") and e.stat != "fusion":
				cible.effets.remove_at(i)
				ev.append({"quoi": "bulle", "c": cible, "texte": "Dissipé", "teinte": "debuff", "hauteur": 1.0})
				ev.append({"quoi": "journal", "c": cible, "texte": "%s perd %s." % [cible.nom, Combattant.texte_effet(e)]})
				break
	if comp.has("jauge") and cible.vivant():
		cible.jauge = maxf(0.0, cible.jauge + float(comp.jauge))
		ev.append({"quoi": "journal", "c": cible, "texte": "La jauge de %s recule de %d." % [cible.nom, -int(comp.jauge)]})
	# Un coup réveille la cible endormie.
	ev.append_array(reveiller(cible))
	# Réactions entre éléments : la trace laissée par un élément, puis le second qui la fait réagir.
	ev.append_array(impregner(acteur, cible, comp, montant))
	# Effets posés par le coup (brûlure, lenteur…) : seulement s'il a porté.
	if cible.vivant():
		for e in comp.get("effets_cible", []):
			cible.ajouter_effet(e, false)
			ev.append({"quoi": "bulle_effet", "c": cible, "effet": e, "teinte": "debuff" if float(e.valeur) < 0.0 or e.stat == "brulure" else "buff", "hauteur": 1.1})
			ev.append({"quoi": "journal", "c": cible, "texte": "%s : %s." % [cible.nom, Combattant.texte_effet(e)]})
	return ev


## Un coup réveille un combattant endormi.
func reveiller(c) -> Array:
	if c.modificateur("sommeil") > 0.0 and c.vivant():
		c.effets = c.effets.filter(func(e): return e.stat != "sommeil")
		return [{"quoi": "bulle", "c": c, "texte": "Réveillé", "teinte": "texte", "hauteur": 1.2}]
	return []


# --- Réactions entre éléments (donnees/elements.json › reactions) ---

func regles_reactions() -> Dictionary:
	return Donnees.valeur("elements", "reactions", {})


func reaction_de(a: String, b: String) -> Dictionary:
	var l := [a, b]
	l.sort()
	var r = regles_reactions().get("+".join(l), {})
	return r if r is Dictionary else {}


## L'élément dont la cible garde la trace (« » si aucune).
static func trace_de(c) -> String:
	for e in c.effets:
		if e.stat == "trace":
			return str(e.get("element", ""))
	return ""


static func effacer_trace(c) -> void:
	c.effets = c.effets.filter(func(e): return e.stat != "trace")


## Un coup d'élément porte : soit il réagit avec la trace d'un autre élément, soit il laisse la sienne.
## Une créature de forme Alliée déclenche seule la réaction de ses deux éléments.
func impregner(acteur, cible, comp: Dictionary, montant: int) -> Array:
	var el := str(comp.get("element", "neutre"))
	if el in ["", "neutre", "heros", "faune"] or not cible.vivant() or acteur.camp == cible.camp:
		return []
	var reac := {}
	var trace := trace_de(cible)
	if trace != "" and trace != el:
		reac = reaction_de(el, trace)
	if reac.is_empty() and acteur.creature and acteur.elements.size() >= 2 and el in acteur.elements \
			and int(acteur.get_meta("reaction_recharge", 0)) <= 0:
		var autre: String = str(acteur.elements[1] if acteur.elements[0] == el else acteur.elements[0])
		if Creature.type_paire(el, autre) == "alliee":
			reac = reaction_de(el, autre)
			if not reac.is_empty():
				acteur.set_meta("reaction_recharge", int(regles_reactions().get("recharge_alliee", 3)))
	if reac.is_empty():
		if el in ["feu", "vent", "foudre", "eau", "flore", "terre"]:
			cible.ajouter_effet({"id": "trace", "stat": "trace", "valeur": 0.0, "tours": int(regles_reactions().get("duree_trace", 2)),
				"element": el, "nom_element": Elements.nom(el)}, false)
		return []
	effacer_trace(cible)
	return declencher_reaction(reac, acteur, cible, montant)


func declencher_reaction(reac: Dictionary, acteur, cible, montant: int) -> Array:
	var nom := str(reac.get("nom", "Réaction"))
	var ev: Array = [{"quoi": "bulle", "c": cible, "texte": nom + " !", "teinte": "reaction", "hauteur": 1.5}, {"quoi": "son", "nom": "critique"}]
	match str(reac.get("id", "")):
		"brasier":
			var part := int(round(montant * float(reac.get("propagation", 0.5))))
			var touches: PackedStringArray = []
			for x in combattants:
				if x != cible and x.camp == cible.camp and x.vivant() and x.rangee == cible.rangee:
					ev.append_array(blesser_reaction(x, maxi(1, part)))
					touches.append(x.nom)
			ev.append({"quoi": "journal", "c": cible, "teinte": "reaction", "texte": "Brasier : le feu se propage à la rangée%s." % [(" (%s, %d chacun)" % [", ".join(touches), part]) if not touches.is_empty() else ", personne d'autre n'y est"]})
		"orage":
			var d := degats_reaction(acteur, cible, "foudre", float(reac.get("eclair", 0.9)))
			ev.append_array(blesser_reaction(cible, d))
			ev.append({"quoi": "journal", "c": cible, "teinte": "reaction", "texte": "Orage : un éclair tombe sur %s, %d dégâts." % [cible.nom, d]})
		"vapeur":
			for x in combattants:
				if x.vivant():
					x.ajouter_effet({"id": "vapeur", "stat": "precision", "valeur": float(reac.get("precision", -15)), "tours": int(reac.get("tours", 2))}, x == actif)
			ev.append({"quoi": "journal", "c": cible, "teinte": "reaction", "texte": "Vapeur : un brouillard couvre le terrain, Précision %d pour tous pendant %d tours." % [int(reac.get("precision", -15)), int(reac.get("tours", 2))]})
		"floraison":
			cible.ajouter_effet({"id": "lianes", "stat": "sonne", "valeur": -1.0, "tours": 1}, false)
			ev.append({"quoi": "journal", "c": cible, "teinte": "reaction", "texte": "Floraison : des lianes immobilisent %s, qui perd son prochain tour." % cible.nom})
		"electrocution":
			var noms: PackedStringArray = []
			var cibles := [cible]
			for x in combattants:
				if x != cible and x.vivant() and trace_de(x) == "eau":
					cibles.append(x)
			for x in cibles:
				var d2 := degats_reaction(acteur, x, "foudre", float(reac.get("puissance", 0.7)))
				if x != cible:
					effacer_trace(x)
				ev.append_array(blesser_reaction(x, d2))
				noms.append("%s %d" % [x.nom, d2])
			ev.append({"quoi": "journal", "c": cible, "teinte": "reaction", "texte": "Électrocution : la décharge court dans l'eau (%s)." % ", ".join(noms)})
		"incendie":
			cible.ajouter_effet({"id": "incendie", "stat": "brulure", "valeur": float(reac.get("brulure", 0.03)), "tours": int(reac.get("tours", 4)),
				"croissance": float(reac.get("croissance", 0.02))}, false)
			ev.append({"quoi": "journal", "c": cible, "teinte": "reaction", "texte": "Incendie : %s brûle, et le feu grossit à chaque tour." % cible.nom})
	ev.append({"quoi": "info", "texte": "Réaction %s sur %s." % [nom, cible.nom]})
	return ev


## Dégâts d'une réaction : magiques, de l'élément, comparés à la RÉS de la cible (au moins 1, 0 si l'élément la nourrit).
func degats_reaction(acteur, cible, element: String, puissance: float) -> int:
	var r := Regles.prevoir(acteur, cible, {"type": "degats", "nature": "magique", "element": element, "puissance": puissance, "portee": "distance"})
	if r.nourrit:
		return 0
	return maxi(1, int(r.min))


func blesser_reaction(x, d: int) -> Array:
	if d <= 0 or not x.vivant():
		return []
	if Partie.dieu and x.camp == "heros":
		return []
	var ev: Array = reveiller(x)
	var en := encaisser(x, d)
	ev.append_array(en.evenements)
	d = int(en.reste)
	x.pv = maxi(0, x.pv - d)
	ev.append({"quoi": "bulle", "c": x, "texte": "−%d" % d, "teinte": "reaction", "hauteur": 1.0})
	ev.append({"quoi": "secouer", "c": x})
	if not x.vivant():
		moral_chute(x)
		ev.append({"quoi": "tombe", "c": x})
	return ev


## Floraison sur un allié : un soin d'Eau ou de Flore sur un allié qui porte la trace de l'autre élément.
func floraison_alliee(acteur, cible, comp: Dictionary) -> Array:
	var el := str(comp.get("element", "neutre"))
	var trace := trace_de(cible)
	if trace == "" or trace == el:
		return []
	var reac := reaction_de(el, trace)
	if str(reac.get("id", "")) != "floraison":
		return []
	effacer_trace(cible)
	cible.ajouter_effet({"id": "floraison", "stat": "regen", "valeur": float(reac.get("regen", 0.06)), "tours": int(reac.get("tours", 3))}, cible == acteur)
	return [{"quoi": "bulle", "c": cible, "texte": "Floraison !", "teinte": "buff", "hauteur": 1.4},
		{"quoi": "journal", "c": cible, "teinte": "buff", "texte": "Floraison : %s se couvre de fleurs, %d %% des PV par tour pendant %d tours." % [cible.nom, int(round(float(reac.get("regen", 0.06)) * 100.0)), int(reac.get("tours", 3))]}]


# --- Le coup et l'apprivoisement (lot 2d) ---

## Confusion : une vraie chance (affichée) de frapper n'importe qui, alliés compris. Renvoie {cible, evenements}.
func confusion(acteur, comp: Dictionary, cible) -> Dictionary:
	if comp.get("type", "") != "degats" or acteur.modificateur("confusion") <= 0.0:
		return {"cible": cible, "evenements": []}
	var chance := float(regles_statuts().get("confusion_chance", 40))
	if rng.randf() * 100.0 >= chance:
		return {"cible": cible, "evenements": []}
	var autres := combattants.filter(func(x): return x != acteur and x.vivant() and not x.enfui)
	if autres.is_empty():
		return {"cible": cible, "evenements": []}
	var nouvelle = autres[rng.randi_range(0, autres.size() - 1)]
	return {"cible": nouvelle, "evenements": [{"quoi": "bulle", "c": acteur, "texte": "Confus", "teinte": "debuff", "hauteur": 0.8},
		{"quoi": "journal", "c": acteur, "teinte": "debuff", "texte": "%s est confus (%d %%) et frappe %s." % [acteur.nom, int(chance), nouvelle.nom]}]}


## Un coup qui touche (jet déjà tiré, Fortune comprise) : mode dieu, élément qui nourrit, Citadelle,
## dégâts pris par un allié, bouclier, PV, survies à 1 PV (Égide, Serment, Renaissance, Tenir bon), furie.
## Renvoie {cas : "dieu" | "nourrit" | "intouchable" | "coup", montant, evenements}.
func porter_coup(acteur, cible, r: Dictionary, res: Dictionary) -> Dictionary:
	var montant := int(res.montant)
	var ev: Array = []
	if Partie.dieu and cible.camp == "heros" and not r.nourrit:
		return {"cas": "dieu", "montant": 0, "evenements": [{"quoi": "bulle", "c": cible, "texte": "0", "teinte": "gris"}]}
	if r.nourrit:
		cible.pv = mini(cible.pv_max, cible.pv + montant)
		# Nourri : sa prochaine action est renforcée.
		cible.ajouter_effet({"id": "nourri", "stat": "nourri", "valeur": float(Donnees.valeur("elements", "nourri_elan", {}).get("bonus", 0.15)), "tours": 1}, false)
		return {"cas": "nourrit", "montant": montant, "evenements": [{"quoi": "son", "nom": "soin"},
			{"quoi": "bulle", "c": cible, "texte": "+%d" % montant, "teinte": "buff"}]}
	if cible.modificateur("invulnerable") > 0.0:
		return {"cas": "intouchable", "montant": 0, "evenements": [{"quoi": "bulle", "c": cible, "texte": "Intouchable", "teinte": "allie", "hauteur": 1.0}]}
	# Citadelle (fusion) : un allié fusionné prend une part du coup à la place de la cible.
	var en := encaisser(cible, montant)
	ev.append_array(en.evenements)
	montant = int(en.reste)
	# Bouclier (Soin béni) : absorbe d'abord.
	var absorbe := absorber(cible, montant)
	montant -= absorbe
	if absorbe > 0:
		ev.append({"quoi": "bulle", "c": cible, "texte": "Bouclier −%d" % absorbe, "teinte": "allie", "hauteur": 1.2})
	cible.pv = maxi(0, cible.pv - montant)
	# Tenir bon (passif du Rempart) : une fois par combat, il reste à 1 PV.
	if cible.pv <= 0 and cible.modificateur("egide") > 0.0:
		cible.pv = 1
		ev.append({"quoi": "bulle", "c": cible, "texte": "Égide", "teinte": "or", "hauteur": 1.3})
	elif cible.pv <= 0 and serment_tenu(cible):
		cible.pv = 1
		ev.append({"quoi": "bulle", "c": cible, "texte": "Serment tenu", "teinte": "or", "hauteur": 1.3})
		ev.append({"quoi": "journal", "c": cible, "teinte": "or", "texte": "Le serment tient %s debout, à 1 PV." % cible.nom})
	elif cible.pv <= 0 and float(cible.speciaux.get("renaissance", 0.0)) > 0.0 and not cible.has_meta("renaissance_prise"):
		# Forme légendaire (Tanngrisnir, Bennu) : une fois par combat, revient avec une part de ses PV.
		cible.set_meta("renaissance_prise", true)
		cible.pv = maxi(1, int(round(cible.pv_max * float(cible.speciaux.renaissance))))
		ev.append({"quoi": "bulle", "c": cible, "texte": "Renaît", "teinte": "or", "hauteur": 1.3})
		ev.append({"quoi": "journal", "c": cible, "teinte": "or", "texte": "%s renaît avec %d PV !" % [cible.nom, cible.pv]})
	elif cible.pv <= 0 and float(cible.speciaux.get("tenir_bon", 0.0)) > 0.0 and not cible.has_meta("tenir_bon_pris"):
		cible.pv = 1
		cible.set_meta("tenir_bon_pris", true)
		ev.append({"quoi": "bulle", "c": cible, "texte": "Tient bon", "teinte": "or", "hauteur": 1.3})
		ev.append({"quoi": "journal", "c": cible, "teinte": "or", "texte": "%s tient bon, à 1 PV !" % cible.nom})
	# Bjarki (ours) : la première fois sous 50 % de ses PV, il entre en furie.
	if cible.vivant() and float(cible.speciaux.get("furie", 0.0)) > 0.0 and not cible.has_meta("furie_prise") and cible.pv < cible.pv_max * 0.5:
		cible.set_meta("furie_prise", true)
		cible.ajouter_effet({"id": "furie", "stat": "attaque", "valeur": 0.3, "tours": 3}, false)
		cible.ajouter_effet({"id": "furie_egide", "stat": "egide", "valeur": 1, "tours": 2}, false)
		ev.append({"quoi": "bulle", "c": cible, "texte": "Furie", "teinte": "debuff", "hauteur": 1.3})
		ev.append({"quoi": "journal", "c": cible, "teinte": "or", "texte": "%s entre en furie : ATQ +30 %%, et il ne peut plus tomber pendant 2 tours !" % cible.nom})
	return {"cas": "coup", "montant": montant, "evenements": ev}


## Après l'après-coup : jauges de fusion (infligé, subi), Moral perdu sur un critique, effets sur soi.
func suites_coup(acteur, cible, comp: Dictionary, montant: int, critique: bool) -> Array:
	var ev: Array = gagner_fusion(acteur, float(montant) / maxf(1.0, cible.pv_max), "inflige")
	ev.append_array(gagner_fusion(cible, float(montant) / maxf(1.0, cible.pv_max), "subi"))
	if critique:
		cible.perdre_moral(5.0)
	for e in comp.get("effets_soi", []):
		acteur.ajouter_effet(e, true)
	return ev


## Blessure grave possible : un critique ennemi qui enlève plus que le seuil (blessures.json) à une cible encore debout.
## Le tirage reste à l'arène, la Fortune pouvant le relancer.
func blessure_possible(acteur, cible, montant: int, critique: bool) -> bool:
	return critique and cible.vivant() and acteur.camp != cible.camp \
		and float(montant) > cible.pv_max * float(Donnees.valeur("blessures", "seuil_pct", 25)) / 100.0


## Une cible vaincue par un coup : Moral, Faim et Second souffle de l'acteur. L'arène joue la chute.
func vaincu(acteur, cible) -> Array:
	var ev: Array = []
	moral_chute(cible)
	var faim := float(acteur.speciaux.get("faim", 0.0))
	if faim > 0.0 and acteur.camp != cible.camp and acteur.vivant():
		var gf := int(round(acteur.pv_max * faim))
		acteur.pv = mini(acteur.pv_max, acteur.pv + gf)
		ev.append({"quoi": "bulle", "c": acteur, "texte": "Faim +%d" % gf, "teinte": "debuff", "hauteur": 1.2})
	var souffle := float(acteur.speciaux.get("second_souffle", 0.0))
	if souffle > 0.0 and acteur.camp != cible.camp:
		acteur.jauge += souffle
		ev.append({"quoi": "bulle", "c": acteur, "texte": "Second souffle", "teinte": "buff", "hauteur": 1.2})
	return ev


## Jet d'apprivoisement (vraie chance affichée, r.touche en %).
func jet_capture(r: Dictionary) -> bool:
	return rng.randf() * 100.0 < float(r.touche)


## Apprivoisement réussi : la bête quitte le combat et rejoint les créatures (portées ou réserve).
## Elle connaît toute sa liste jusqu'à son niveau (P-79). Légendaire unique : liée pour toute la partie.
## Renvoie {ou : "portees" | "reserve", evenements}.
func apprivoiser(acteur, cible, touche: float) -> Dictionary:
	cible.enfui = true
	var etat := Creature.nouvelle(cible.animal, int(cible.niveau))
	etat.eveil = cible.eveil
	etat.traits = cible.traits.duplicate()
	if cible.variante != "":
		etat.variante = cible.variante
	var ou := str(Partie.capturer(etat))
	if Creature.est_unique(etat):
		Partie.drapeaux["legendaire_" + str(cible.animal)] = "liee"
		# Elle reprend sa pierre d'épreuve.
		var obj_ep := str(Creature.animal(cible.animal).get("epreuve", {}).get("objet", ""))
		if obj_ep != "" and not Partie.simulation:
			Partie.ajouter_objet(obj_ep, -int(Partie.inventaire.get(obj_ep, 0)))
	return {"ou": ou, "evenements": [{"quoi": "bulle", "c": cible, "texte": "Apprivoisé !", "teinte": "or"},
		{"quoi": "journal", "c": acteur, "teinte": "or", "texte": "%s apprivoise %s (%d %%). %s" % [acteur.nom, cible.nom, int(round(touche)),
			"Il rejoint les créatures portées." if ou == "portees" else "Les créatures portées sont au complet : il part dans la réserve."]},
		{"quoi": "info", "texte": "Capture : %s niv. %d." % [cible.animal, cible.niveau]}]}


# --- Gardiens (lot 2e) ---

## Embrasement par défaut d'un gardien (combattants.json › gardien › embrasement pour le changer).
const EMBRASEMENT := {"apres_tours": 90, "bonus_par_tour": 0.10}
const VITESSE_REFERENCE := 10.0
const ACTIONS_COMMUNES := ["defendre", "passer"]


## Compétence telle que l'acteur la lance : une arme gravée donne son élément aux attaques physiques neutres.
func comp_de(acteur, id: String) -> Dictionary:
	return FicheCompetence.pour_lanceur(acteur, id, competences[id])


## Silence : ni sort (magique), ni soin, ni chant ou effet élémentaire. Restent les coups physiques et les actions de base.
func silence_bloque(c, id: String) -> bool:
	if c.modificateur("silence") <= 0.0 or id in ACTIONS_COMMUNES or id == "attaque":
		return false
	var comp: Dictionary = competences.get(id, {})
	if comp.is_empty():
		return false
	if comp.get("type", "") == "degats":
		return comp.get("nature", "physique") == "magique"
	return comp.get("type", "") in ["soin", "effet", "relever"]


func nb_heros() -> int:
	return combattants.filter(func(x): return x.camp == "heros" and not x.creature).size()


func phase_de(c) -> Dictionary:
	var phases: Array = c.gardien.get("phases", [])
	return phases[c.phase] if c.phase < phases.size() else {}


func reglage_embrasement(c) -> Dictionary:
	var r := EMBRASEMENT.duplicate()
	r.merge(c.gardien.get("embrasement", {}), true)
	return r


## Tours que le gardien a commencés dans ce combat.
func tours_gardien(c) -> int:
	return int(c.get_meta("tours_gardien", 0))


## Nombre de ses propres tours après lequel le gardien s'embrase (selon sa Vitesse de base).
func seuil_embrasement(c) -> int:
	var vit := maxf(1.0, float(c.vitesse))
	return int(ceil(float(reglage_embrasement(c).apres_tours) * vit / VITESSE_REFERENCE))


func embrase(c) -> bool:
	return not c.gardien.is_empty() and tours_gardien(c) > seuil_embrasement(c)


## Au début du tour du gardien : compte ses tours, puis l'embrase une fois le seuil passé.
func embraser(c) -> Array:
	if not c.vivant():
		return []
	var n := tours_gardien(c) + 1
	c.set_meta("tours_gardien", n)
	var r := reglage_embrasement(c)
	var seuil := seuil_embrasement(c)
	var k := n - seuil
	if k <= 0:
		return []
	var bonus := float(r.bonus_par_tour) * k
	for st in ["attaque", "magie"]:
		c.ajouter_effet({"id": "embrasement_" + st, "nom": "Embrasé", "stat": st, "valeur": bonus, "tours": 999}, true)
	var ev: Array = [{"quoi": "bulle", "c": c, "texte": "Embrasé +%d %%" % int(round(bonus * 100.0)), "teinte": "debuff"}]
	if k == 1:
		ev.append({"quoi": "journal", "c": c, "teinte": "feu", "texte": "%s s'embrase : le combat dure depuis %d de ses tours. Plus de repousse, et +%d %% d'Attaque et de Magie à chacun de ses tours." % [
			c.nom, seuil, int(round(float(r.bonus_par_tour) * 100.0))]})
	else:
		ev.append({"quoi": "journal", "c": c, "texte": "%s · Embrasé : Attaque et Magie +%d %%." % [c.nom, int(round(bonus * 100.0))]})
	return ev


## Règles de la phase en cours (celles du gardien entier, puis celles de la phase par-dessus).
## Clés : voir arene_gardiens.gd (reduction, esquive_bonus, charge_sans_esquive, charge_vulnerable, annonce_charge,
## cible_rangee, cible_priorite, coupe_repousse, ajoute_competences, premiere_action).
func regles_gardien(c) -> Dictionary:
	if c == null or c.gardien.is_empty():
		return {}
	var r: Dictionary = (c.gardien.get("regles", {}) as Dictionary).duplicate()
	r.merge(phase_de(c).get("regles", {}), true)
	return r


## Applique les règles de la phase (au début du combat et à chaque changement de phase).
func appliquer_regles(c) -> void:
	var r := regles_gardien(c)
	var red: Dictionary = r.get("reduction", {})
	c.speciaux = c.speciaux.duplicate()  # jamais le dictionnaire partagé des données
	c.speciaux["reduc_physique"] = float(red.get("physique", 0.0))
	c.speciaux["reduc_magique"] = float(red.get("magique", 0.0))
	c.speciaux["charge_sans_esquive"] = 1.0 if r.get("charge_sans_esquive", false) else 0.0
	c.speciaux["charge_vulnerable"] = float(r.get("charge_vulnerable", 0.0))
	c.effets = c.effets.filter(func(e): return str(e.get("id", "")) != "regle_esquive")
	if float(r.get("esquive_bonus", 0.0)) != 0.0:
		c.ajouter_effet({"id": "regle_esquive", "nom": "En vol", "stat": "esquive", "valeur": float(r.esquive_bonus), "tours": 999}, false)
	# P-149 : action jouée au premier tour de la phase (une fois par phase).
	if str(r.get("premiere_action", "")) != "" and int(c.get_meta("phase_action_faite", -1)) != int(c.phase):
		c.set_meta("phase_action_faite", int(c.phase))
		c.set_meta("action_entree", str(r.premiere_action))
	# Compétences ajoutées pendant la phase (le brame de l'Aînée).
	for id in r.get("ajoute_competences", []):
		if competences.has(str(id)) and not str(id) in c.competences:
			c.competences = c.competences + [str(id)]


## Renforts d'une phase, limités en solo (gardien › solo › renforts_max).
func renforts_de(c, ph: Dictionary) -> Array:
	var renforts: Array = ph.get("renforts", [])
	if nb_heros() <= 1:
		renforts = renforts.slice(0, int(c.gardien.get("solo", {}).get("renforts_max", renforts.size())))
	return renforts


## Au début du combat : règles de la première phase de chaque gardien.
## Renvoie [{c, phase, renforts}] : l'arène fait entrer les renforts (« renforts_debut ») et annonce la phase.
func debut_gardiens() -> Array:
	var l: Array = []
	for c in combattants.duplicate():
		if c.gardien.is_empty() or not c.vivant():
			continue
		appliquer_regles(c)
		var ph := phase_de(c)
		var renforts: Array = renforts_de(c, ph) if ph.get("renforts_debut", false) else []
		l.append({"c": c, "phase": ph, "renforts": renforts})
	return l


## Passe à la phase suivante quand les PV du gardien descendent sous son seuil.
## Renvoie [{c, phase, renforts}] pour chaque phase franchie : l'arène l'annonce et fait entrer les renforts.
func phases_franchies() -> Array:
	var l: Array = []
	for c in combattants.duplicate():
		if c.gardien.is_empty() or not c.vivant():
			continue
		var phases: Array = c.gardien.get("phases", [])
		while c.phase + 1 < phases.size() and float(c.pv) / float(c.pv_max) <= float(phases[c.phase + 1].get("seuil", 0.0)):
			c.phase += 1
			var ph: Dictionary = phases[c.phase]
			var comps: Array = ph.get("competences", [])
			comps = comps.filter(func(x): return competences.has(x))
			if not comps.is_empty():
				c.competences = comps
			appliquer_regles(c)
			l.append({"c": c, "phase": ph, "renforts": renforts_de(c, ph)})
	return l


## Renforts qui entrent dans le camp d'un combattant, en rangée avant, à partir de leurs fiches.
## Renvoie les nouveaux combattants (déjà dans le combat) ; l'arène leur donne un corps.
func ajouter_renforts(source, fiches: Array) -> Array:
	var lettres := "ABCDEFGH"
	var nouveaux: Array = []
	for d in fiches:
		var c = Combattant.creer(d)
		c.camp = source.camp
		c.invocation = true
		c.rangee = "avant"
		c.couleur = Elements.couleur(c.element_principal())
		if fiches.size() > 1:
			c.nom = "%s %s" % [c.nom, lettres[nouveaux.size()]]
		c.jauge = 0.0
		combattants.append(c)
		nouveaux.append(c)
	return nouveaux


## Filtre les actions d'un gardien selon sa règle de cibles (rangée avant seule, ou rangée arrière d'abord).
func filtrer_cibles_regles(c, options: Array) -> Array:
	var r := regles_gardien(c)
	var seule := str(r.get("cible_rangee", ""))
	var prio := str(r.get("cible_priorite", ""))
	if seule != "":
		var f := options.filter(func(o): return o.cible.camp == c.camp or o.cible.rangee == seule)
		if not f.is_empty():
			options = f
	if prio != "":
		var p := options.filter(func(o): return o.cible.camp != c.camp and o.cible.rangee == prio)
		if not p.is_empty():
			options = p
	return options


## Coupe de la repousse (Ondoire) : saignement ou soins reçus réduits, ou trop de dégâts en un tour.
func repousse_coupee(c) -> String:
	var r: Dictionary = regles_gardien(c).get("coupe_repousse", {})
	if r.is_empty():
		return ""
	if r.get("alterations", false):
		for e in c.effets:
			if e.get("saignement", false):
				return "il saigne"
			if str(e.get("stat", "")) == "soins_recus" and float(e.get("valeur", 0.0)) < 0.0:
				return "ses soins sont réduits"
	var part := float(r.get("degats_part", 0.0))
	var avant := int(c.get_meta("pv_tour_precedent", c.pv))
	if part > 0.0 and avant - c.pv >= int(round(c.pv_max * part)):
		return "il a perdu %d PV depuis son dernier tour (%d %% de ses PV max au moins)" % [avant - c.pv, int(round(part * 100.0))]
	return ""


## Repousse au début du tour du gardien. Renvoie {coupee : raison ou "", gain, part, nourrie (par ses renforts)}.
func repousse(c) -> Dictionary:
	var coupe := repousse_coupee(c) if c.vivant() else ""
	c.set_meta("pv_tour_precedent", c.pv)
	if coupe != "":
		return {"coupee": coupe, "gain": 0, "part": 0.0, "nourrie": false}
	if not c.vivant() or embrase(c):
		return {"coupee": "", "gain": 0, "part": 0.0, "nourrie": false}
	var ph := phase_de(c)
	var part := float(ph.get("repousse", 0.0))
	var renforts_vivants := combattants.any(func(x): return x.invocation and x.vivant() and x.camp == c.camp)
	var nourrie := renforts_vivants and ph.has("repousse_renforts")
	if nourrie:
		part = float(ph.repousse_renforts)
	if nb_heros() <= 1:
		part *= float(c.gardien.get("solo", {}).get("repousse_facteur", 1.0))
	if part <= 0.0 or c.pv >= c.pv_max:
		return {"coupee": "", "gain": 0, "part": part, "nourrie": nourrie}
	var gain := mini(c.pv_max - c.pv, int(round(c.pv_max * part)))
	c.pv += gain
	return {"coupee": "", "gain": gain, "part": part, "nourrie": nourrie}


## Repousse de la Flore (Boussole des éléments) : +5 % des PV max au début de chaque tour. Renvoie {gain, part}.
func repousse_flore(c) -> Dictionary:
	if not c.vivant() or c.pv >= c.pv_max or not ("flore" in c.elements):
		return {"gain": 0, "part": 0.0}
	var part := float(Donnees.valeur("elements", "repousse_flore", {}).get("part", 0.05))
	var gain := mini(c.pv_max - c.pv, maxi(1, int(round(c.pv_max * part))))
	c.pv += gain
	return {"gain": gain, "part": part}


# Charge du gardien : il passe un tour à charger son coup le plus fort, annoncé avec ses chiffres.
# Au tour suivant, il frappe toute l'équipe (puissance × mult), sauf si des dégâts de l'élément affiché
# ont brisé la charge entre-temps : il est alors sonné.

func coup_le_plus_fort(c) -> String:
	var meilleur := ""
	var p_max := -1.0
	for id in c.competences:
		var comp: Dictionary = competences.get(id, {})
		if comp.get("type", "") != "degats" or silence_bloque(c, id):
			continue
		var p := float(comp.get("puissance", 0.0))
		if p > p_max:
			p_max = p
			meilleur = str(id)
	return meilleur


## Au tour du gardien. Renvoie {} (il joue normalement), {"dechaine": {id, mult, element…}} (la charge part
## ce tour : l'arène frappe toute l'équipe) ou {"charge": {id, mult, element, seuil}} (il commence à charger).
func charge_gardien(c) -> Dictionary:
	var reg := IA.reglage_charge(c)
	if reg.is_empty():
		return {}
	if c.has_meta("charge"):
		var ch: Dictionary = c.get_meta("charge")
		c.remove_meta("charge")
		c.effets = c.effets.filter(func(e): return str(e.get("id", "")) != "charge")
		return {"dechaine": ch}
	var n := int(c.get_meta("tours_sans_charge", 0)) + 1
	c.set_meta("tours_sans_charge", n)
	var seuil := int(reg.get("premier", 3)) if not c.has_meta("deja_charge") else int(reg.get("tous_les", 4))
	if n < seuil:
		return {}
	var id := coup_le_plus_fort(c)
	if id == "":
		return {}
	var part := float(reg.get("part_solo", reg.get("part", 0.1))) if nb_heros() <= 1 else float(reg.get("part", 0.1))
	var ch := {"id": id, "mult": float(reg.get("mult", 1.6)), "element": str(reg.get("element", "")),
		"seuil": maxi(1, int(round(c.pv_max * part))), "cumul": 0}
	c.set_meta("charge", ch)
	# Visible partout où s'affichent les effets : icône à la couleur de l'élément, chiffre = dégâts qui manquent pour la briser.
	c.ajouter_effet({"id": "charge", "stat": "charge", "valeur": 0.0, "tours": 3, "cumul": 0, "seuil": int(ch.seuil), "element": str(ch.element),
		"nom_element": Elements.nom(str(ch.element)) if str(ch.element) != "" else ""}, false)
	c.set_meta("deja_charge", true)
	c.set_meta("tours_sans_charge", 0)
	return {"charge": ch}


## Dégâts reçus pendant une charge : ceux de l'élément affiché la brisent (le gardien est sonné).
## Renvoie true si la charge vient d'être brisée.
func suivre_charge(cible, comp: Dictionary, montant: int) -> bool:
	if not cible.has_meta("charge") or montant <= 0:
		return false
	var ch: Dictionary = cible.get_meta("charge")
	if str(ch.element) == "" or str(comp.get("element", "")) != str(ch.element):
		return false
	ch.cumul = int(ch.cumul) + montant
	for e in cible.effets:
		if str(e.get("id", "")) == "charge":
			e.cumul = mini(int(ch.cumul), int(ch.seuil))
	if int(ch.cumul) < int(ch.seuil):
		return false
	cible.remove_meta("charge")
	cible.effets = cible.effets.filter(func(e): return str(e.get("id", "")) != "charge")
	cible.ajouter_effet({"id": "charge_brisee", "stat": "sonne", "valeur": -1.0, "tours": 1}, false)
	charges_brisees += 1
	return true


# --- IA des combattants joués par le jeu (lot 2f) ---

## Toutes les actions possibles d'un combattant joué par l'ordinateur : [{id, comp, cible, zone}].
func options_ia(c) -> Array:
	var options: Array = []
	for id in c.competences:
		if not competences.has(id) or silence_bloque(c, id) or id in ["passer", "apprivoiser"]:
			continue
		var comp: Dictionary = comp_de(c, str(id))
		if comp.get("type", "") == "capture":
			continue
		var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
		var cibles := [c] if comp.cible == "soi" else cibles_valides(c, comp, camp)
		for x in cibles:
			var zone: Array = []
			if comp.get("zone", false):
				zone = combattants.filter(func(y): return y != x and y.camp == x.camp and y.vivant())
				if comp.has("zone_rangee"):
					zone = zone.filter(func(y): return y.rangee == str(comp.zone_rangee))
			options.append({"id": str(id), "comp": comp, "cible": x, "zone": zone})
	return options


## Choix de l'IA pour ce tour (profil de donnees/ia.json, règles de cibles du gardien, première action d'une phase).
## Renvoie {id, cible, …} ou {} : l'arène joue alors au hasard (choix_aleatoire).
func choisir_ia(c) -> Dictionary:
	var options := options_ia(c)
	if not c.gardien.is_empty():
		options = filtrer_cibles_regles(c, options)
	var choix := IA.choisir(c, options, rng)
	# P-149 : « premiere_action » d'une phase (le brame de l'Aînée, annoncé par le texte de phase) : jouée à son
	# premier tour de la phase, sur la meilleure cible ; ensuite l'IA choisit seule.
	if not c.gardien.is_empty() and c.has_meta("action_entree"):
		var id_e := str(c.get_meta("action_entree"))
		c.remove_meta("action_entree")
		var forcees := options.filter(func(o): return str(o.id) == id_e)
		if not forcees.is_empty():
			choix = forcees[0]
	return choix


## Compétence et cible au hasard (possession, confusion, secours) ; évite de nourrir une cible si une autre est possible.
## Renvoie {id, cible} ou {} s'il n'y a aucune cible.
func choix_aleatoire(c) -> Dictionary:
	var possibles: Array = c.competences.filter(func(x): return not silence_bloque(c, x))
	if possibles.is_empty():
		possibles = ["attaque"] if competences.has("attaque") else c.competences
	var id: String = possibles[rng.randi_range(0, possibles.size() - 1)]
	var comp: Dictionary = competences[id]
	var camp: String = c.camp if comp.cible in ["allie", "allie_ko"] else ("ennemis" if c.camp == "heros" else "heros")
	var cibles := cibles_valides(c, comp, camp)
	if comp.cible == "soi":
		cibles = [c]
	if cibles.is_empty():
		return {}
	if comp.type == "degats":
		var utiles := cibles.filter(func(x): return not Regles.prevoir(c, x, comp).nourrit)
		if not utiles.is_empty():
			cibles = utiles
	return {"id": id, "cible": cibles[rng.randi_range(0, cibles.size() - 1)]}


## Possédé (Emprise 100) : une vraie chance, affichée, d'agir seul ce tour. Renvoie {possede, evenements}.
func possession(c) -> Dictionary:
	var chance := float(c.speciaux.get("possede", 0.0))
	if chance <= 0.0 or rng.randf() * 100.0 >= chance:
		return {"possede": false, "evenements": []}
	return {"possede": true, "evenements": [{"quoi": "bulle", "c": c, "texte": "Possédé", "teinte": "debuff", "hauteur": 0.8},
		{"quoi": "journal", "c": c, "teinte": "debuff", "texte": "%s est possédé (%d %%) et agit seul ce tour." % [c.nom, int(chance)]}]}


# --- Combat joué sans écran (lot 3) ---

## Héros dont la Fortune couvre ce combattant (lui-même, ou le maître d'une créature) ; "" pour l'ennemi.
func proprio_fortune(c) -> String:
	if c.camp != "heros":
		return ""
	return str(c.maitre) if c.creature else str(c.id)


## Points de Fortune au début du combat : 1 par héros, 0 avec la contrainte « Fortune éteinte ».
func preparer_fortune() -> void:
	for c in combattants:
		if c.camp == "heros" and not c.creature:
			fortune[str(c.id)] = 0 if Partie.contrainte("fortune_eteinte") else 1


## Fortune jouée sans écran (simulation) : le point est toujours dépensé s'il en reste. Renvoie true si on relance.
func fortune_auto(c) -> bool:
	var h := proprio_fortune(c)
	if h == "" or int(fortune.get(h, 0)) <= 0:
		return false
	fortune[h] = int(fortune[h]) - 1
	return true


## Blessure grave : tirage d'une blessure (donnees/blessures.json), chacune avec la même chance. "" si aucune.
func tirer_blessure() -> String:
	var table := Donnees.table("blessures", "blessures")
	if table.is_empty():
		return ""
	var ids: Array = table.keys()
	return str(ids[rng.randi() % ids.size()])


## Pose la Blessure grave tirée : ses effets (qui restent après le combat) et −10 de Moral.
## Renvoie {nom, desc, pct, evenements}.
func appliquer_blessure(cible, id: String) -> Dictionary:
	var table := Donnees.table("blessures", "blessures")
	var b: Dictionary = table.get(id, {})
	var k := 0
	for e in b.get("effets", []):
		var eff: Dictionary = (e as Dictionary).duplicate()
		eff["id"] = "blessure_%s_%d" % [id, k]
		eff["blessure"] = id
		cible.ajouter_effet(eff, cible == actif)
		k += 1
	cible.perdre_moral(10.0)
	return {"nom": str(b.get("nom", id)), "desc": str(b.get("desc", "")), "pct": 100.0 / maxf(1.0, table.size()),
		"evenements": [{"quoi": "son", "nom": "critique"}, {"quoi": "bulle", "c": cible, "texte": str(b.get("nom", id)), "teinte": "debuff", "hauteur": 1.6}]}


## Effet d'un objet utilisé en combat (donnees/objets.json › effet) : soin, Moral, bandage, purge, calme, toniques,
## Phénix, bombe d'élément. Le sac (Partie) reste à l'arène. Renvoie {textes, evenements}.
func effet_objet(acteur, effet: Dictionary, cible) -> Dictionary:
	var textes: PackedStringArray = []
	var ev: Array = []
	var mult := 1.0 + float(acteur.speciaux.get("objets_mult", 0.0))
	if effet.has("soin_pct"):
		var soin := soin_recu(cible, cible.pv_max * float(effet.soin_pct) / 100.0 * mult)
		cible.pv = mini(cible.pv_max, cible.pv + soin)
		ev.append({"quoi": "bulle", "c": cible, "texte": "+%d" % soin, "teinte": "buff"})
		textes.append("+%d PV" % soin)
	if effet.has("moral"):
		cible.gagner_moral(float(effet.moral))
		ev.append({"quoi": "bulle", "c": cible, "texte": "Moral +%d" % int(effet.moral), "teinte": "moral", "hauteur": 0.6})
		textes.append("Moral +%d" % int(effet.moral))
	if effet.get("bandage", false):
		var bl: Array = cible.blessures()
		if bl.is_empty():
			textes.append("aucune blessure grave à panser")
		else:
			var dern: String = str(bl[-1])
			cible.effets = cible.effets.filter(func(e): return str(e.get("blessure", "")) != dern)
			ev.append({"quoi": "bulle", "c": cible, "texte": "Pansé", "teinte": "buff", "hauteur": 0.95})
			textes.append("%s pansée" % Donnees.entree("blessures", "blessures", dern).get("nom", dern))
	if effet.get("purge", false):
		cible.effets = cible.effets.filter(func(e): return not Combattant.negatif(e) or e.has("blessure"))
		ev.append({"quoi": "bulle", "c": cible, "texte": "Purgé", "teinte": "buff", "hauteur": 0.95})
		textes.append("effets négatifs retirés")
	# Sel de courage : sort de la Panique (Moral remonté au seuil d'Ébranlé au moins).
	if effet.get("calme", false) and cible.etat_moral() == "panique":
		cible.moral = maxf(cible.moral, 25.0)
		textes.append("sort de la Panique")
	# Toniques : bonus de stat pendant quelques tours.
	for e in effet.get("effets", []):
		cible.ajouter_effet(e, cible == acteur)
		ev.append({"quoi": "bulle_effet", "c": cible, "effet": e, "teinte": "buff", "hauteur": 1.1})
		textes.append(Combattant.texte_effet(e))
	# Phénix de cendre : ranime un allié à terre.
	if effet.has("ranime_pct"):
		cible.pv = maxi(1, int(round(cible.pv_max * float(effet.ranime_pct) / 100.0)))
		cible.effets = cible.effets.filter(func(e): return e.has("blessure"))
		cible.moral = maxf(cible.moral, 50.0)
		cible.jauge = 0.0
		ev.append({"quoi": "releve", "c": cible})
		ev.append({"quoi": "bulle", "c": cible, "texte": "Ranimé", "teinte": "buff", "hauteur": 0.95})
		textes.append("ranimé à %d PV" % cible.pv)
	# Bombe d'élément : dégâts fixes sur la rangée de la cible, sans DÉF ni RÉS, multiplicateur de la Boussole.
	if effet.has("bombe"):
		var bo: Dictionary = effet.bombe
		var el := str(bo.get("element", "neutre"))
		ev.append({"quoi": "son", "nom": "impact"})
		for x in combattants.filter(func(y): return y.camp == cible.camp and y.vivant() and y.rangee == cible.rangee):
			var m := Elements.multiplicateur(el, x.elements)
			var d := int(round(float(bo.get("degats", 0)) * absf(m) * mult))
			if m < 0.0:
				var g := soin_recu(x, float(d) * Regles.PART_NOURRIT)
				x.pv = mini(x.pv_max, x.pv + g)
				ev.append({"quoi": "bulle", "c": x, "texte": "+%d" % g, "teinte": "buff"})
				textes.append("%s nourri +%d" % [x.nom, g])
				continue
			x.pv = maxi(0, x.pv - d)
			ev.append({"quoi": "bulle", "c": x, "texte": str(d), "teinte": "debuff"})
			ev.append({"quoi": "secouer", "c": x})
			textes.append("%s −%d (×%s)" % [x.nom, d, str(snappedf(m, 0.01)).replace(".", ",")])
			if not x.vivant():
				moral_chute(x)
				ev.append({"quoi": "son", "nom": "ko"})
				ev.append({"quoi": "cache", "c": x})
	return {"textes": textes, "evenements": ev}


## Une compétence jouée sans écran, comme _executer dans l'arène : confusion, protection, jet (Fortune automatique),
## coup, après-coup, suites, Blessure grave, chute ; soin, relever, passer, effet. (Dérober et l'alignement ne
## jouent pas en simulation ; l'apprivoisement non plus : le simulateur ne capture pas.)
func executer(acteur, id: String, cible, puissance_mult := 1.0, suffixe := "écho") -> void:
	var comp: Dictionary = comp_de(acteur, id)
	cible = confusion(acteur, comp, cible).cible
	if puissance_mult != 1.0:
		comp = comp.duplicate()
		comp.puissance = float(comp.get("puissance", 0.0)) * puissance_mult
		comp.nom = "%s (%s)" % [comp.nom, suffixe]
	if comp.type == "degats" and acteur.camp != cible.camp:
		var p = protecteur(cible)
		if p != null:
			cible = p
	var r := Regles.prevoir(acteur, cible, comp)
	match comp.type:
		"degats":
			var res := Regles.resoudre(r, rng)
			if not res.touche and not r.nourrit:
				if fortune_auto(acteur):
					res = Regles.resoudre(r, rng)
			elif res.critique and acteur.camp != cible.camp:
				if fortune_auto(cible):
					res = Regles.resoudre(r, rng)
			if not res.touche:
				return
			var coup: Dictionary = porter_coup(acteur, cible, r, res)
			if str(coup.cas) != "coup":
				return
			var montant := int(coup.montant)
			if montant > 0:
				suivre_charge(cible, comp, montant)
				apres_coup_a(acteur, cible, comp, montant)
				apres_coup_b(acteur, cible, comp, montant)
			suites_coup(acteur, cible, comp, montant, bool(res.critique))
			if blessure_possible(acteur, cible, montant, bool(res.critique)):
				var bid := tirer_blessure()
				if bid != "" and fortune_auto(cible):
					bid = tirer_blessure()
				if bid != "":
					appliquer_blessure(cible, bid)
			if not cible.vivant():
				vaincu(acteur, cible)
		"soin":
			soigner(acteur, cible, r)
			floraison_alliee(acteur, cible, comp)
			soin_suite(acteur, cible, comp, r)
		"relever":
			relever(cible, comp)
		"passer":
			passer(acteur, comp)
		"effet":
			appliquer_effet(acteur, cible, comp)


## Compétence lourde : le prochain tour du lanceur arrive plus tard (jauge −300, moitié avec Fil de cristal).
func lourde(acteur, comp: Dictionary) -> void:
	if comp.get("lourde", false) and acteur.vivant():
		acteur.jauge -= 300.0 * (1.0 - clampf(float(acteur.speciaux.get("lourde_reduite", 0.0)), 0.0, 1.0))


## Une action validée {acteur, competence, cible} (index dans combattants), jouée sans écran : objet, zone,
## Double frappe, Écho, compétence lourde. (Relais et appel d'un gardien : seulement dans l'arène.)
func executer_action(action: Dictionary) -> void:
	historique.append(action)
	var acteur = combattants[action.acteur]
	var id := String(action.competence)
	if id.begins_with("objet_"):
		var id_objet := id.trim_prefix("objet_")
		Partie.ajouter_objet(id_objet, -1)
		effet_objet(acteur, Donnees.entree("objets", "objets", id_objet).get("effet", {}), combattants[action.cible])
		return
	var comp: Dictionary = competences.get(id, {})
	if comp.get("zone", false):
		var cible0 = combattants[action.cible]
		var toutes := combattants.filter(func(x): return x.camp == cible0.camp and x.vivant())
		if comp.has("zone_rangee"):
			var rang := toutes.filter(func(x): return x.rangee == str(comp.zone_rangee))
			if not rang.is_empty():
				toutes = rang
		toutes.erase(cible0)
		toutes.push_front(cible0)
		for x in toutes:
			if x.vivant():
				executer(acteur, id, x)
		lourde(acteur, comp)
		return
	var cible = combattants[action.cible]
	executer(acteur, id, cible)
	# Double frappe (passif de la Lame) : l'attaque de base frappe parfois deux fois.
	var df := float(acteur.speciaux.get("double_frappe", 0.0))
	if df > 0.0 and id == "attaque" and cible.vivant() and acteur.vivant() and rng.randf() < df:
		executer(acteur, "attaque", cible)
	# Écho (passif de l'Évocateur) : un sort à cible unique se relance parfois, à 50 % de puissance.
	var echo := float(acteur.speciaux.get("echo", 0.0))
	if echo > 0.0 and comp.get("type", "") == "degats" and comp.get("nature", "") == "magique" and cible.vivant() and acteur.vivant() \
			and rng.randf() < echo:
		executer(acteur, id, cible, 0.5)
	lourde(acteur, comp)


## Renforts joués sans écran : fiches par la composition du combat, puis ajoutés au moteur.
func invoquer(source, ids: Array) -> Array:
	if composition == null or ids.is_empty():
		return []
	return ajouter_renforts(source, composition.fiches(ids))


## Tour d'un combattant joué par le jeu, sans écran : charge du gardien, IA, ou hasard (héros confus ou possédé).
func tour_ia(c) -> void:
	if c.camp == "heros" and not c.allie:
		var ha := choix_aleatoire(c)
		if not ha.is_empty():
			executer_action({"acteur": combattants.find(c), "competence": str(ha.id), "cible": combattants.find(ha.cible)})
		return
	if not c.gardien.is_empty():
		var ch: Dictionary = charge_gardien(c)
		if ch.has("dechaine"):
			historique.append({"acteur": combattants.find(c), "competence": str(ch.dechaine.id), "cible": -1, "charge": true})
			var camp := "ennemis" if c.camp == "heros" else "heros"
			for x in combattants.filter(func(y): return y.camp == camp and y.vivant()):
				if x.vivant() and c.vivant():
					executer(c, str(ch.dechaine.id), x, float(ch.dechaine.mult), "chargé")
			return
		if ch.has("charge"):
			return
	var choix := choisir_ia(c)
	if choix.is_empty():
		choix = choix_aleatoire(c)
		if choix.is_empty():
			return
	executer_action({"acteur": combattants.find(c), "competence": str(choix.id), "cible": combattants.find(choix.cible)})


## Moral au début du tour, sans écran : sous-nombre, puis Panique (vraie chance, Fortune automatique).
## Renvoie false si le combattant ne joue pas ce tour (une bête sauvage paniquée s'enfuit).
func moral_debut_tour(c) -> bool:
	sous_nombre(c)
	if c.etat_moral() != "panique":
		return true
	if rng.randf() * 100.0 >= Combattant.CHANCE_PANIQUE:
		return true
	if fortune_auto(c) and rng.randf() * 100.0 >= Combattant.CHANCE_PANIQUE:
		return true
	if c.sauvage:
		c.enfui = true
	return false


## Un combat entier joué sans écran, comme la boucle de l'arène. choix_heros(c) -> {competence, cible} (index) pour
## les héros et créatures du joueur ; {} = tour au hasard. S'arrête à l'issue ou après max_actions actions.
## Renvoie "victoire", "defaite" ou "" (trop long : compté comme une défaite par le simulateur).
func jouer(choix_heros: Callable, groupe_boss_ := false, max_actions := 600) -> String:
	for g in debut_gardiens():
		if not (g.renforts as Array).is_empty():
			invoquer(g.c, g.renforts)
	groupe_boss = groupe_boss_
	preparer(false)
	preparer_fortune()
	while issue() == "" and historique.size() <= max_actions:
		var c = prochain()
		if c == null:
			break
		c.debut_tour()
		effets_debut(c)
		if not c.vivant():
			for id in fusions_finies():
				fin_fusion(str(id))
			continue
		gagner_fusion(c, 1.0, "par_tour")
		actif = c
		if not c.gardien.is_empty():
			embraser(c)
			repousse(c)
		else:
			repousse_flore(c)
		var perd_tour: bool = sonne(c) or statut_bloque(c) != ""
		if not perd_tour and moral_debut_tour(c):
			if c.camp == "heros" and not c.allie and not possession(c).possede:
				var a: Dictionary = choix_heros.call(c)
				if a.is_empty():
					tour_ia(c)
				else:
					a.acteur = combattants.find(c)
					executer_action(a)
			else:
				tour_ia(c)
		c.fin_tour()
		for id in fusions_finies():
			fin_fusion(str(id))
		for f in phases_franchies():
			if not (f.renforts as Array).is_empty():
				invoquer(f.c, f.renforts)
	return issue()
