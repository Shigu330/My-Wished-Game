extends RefCounted
## Moteur de combat (audit du 03/12, C-1 ; plan studio é13 ; SUIVI P-204) : l'état et les règles du
## combat, sans aucun nœud ni écran. L'arène garde l'affichage : elle lit l'état ici et joue les
## événements que le moteur lui rend. C'est le socle des formations, de l'IA et de la coop.
## Lot 1 : ordre des tours, mise en place, Moral, statuts qui font perdre le tour, effets du début
## de tour, cibles valides, protection, bouclier, soins reçus, fin du combat.
## Un événement : {"quoi": "journal" | "bulle" | "tombe", "c": combattant, "texte": …, "teinte": …}
## (teintes : "or", "buff", "debuff", "gris", "texte" ; l'arène choisit la couleur).
## Règle de ce fichier, vérifiée par tests/test_moteur_combat.gd : ni nœud, ni attente, ni son, ni écran.

const Combattant := preload("res://scripts/combat/combattant.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

## Jauge de tour (Règles du Pacte) : chaque instant, jauge += VIT ; à 1000, on joue et on repart à 0.
const JAUGE_TOUR := 1000.0
## Sous-nombre : un combattant dont le camp est moins nombreux perd 5 de Moral au début de son tour (par défaut ;
## voir sous_nombre).
const MORAL_SOUS_NOMBRE := 5.0

var combattants: Array = []
## Le groupe ennemi est un groupe « boss » (groupes.json) : son premier ennemi est le chef (C-6). L'arène le règle.
var groupe_boss := false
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
