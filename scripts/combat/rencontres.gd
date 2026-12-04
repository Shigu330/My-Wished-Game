extends RefCounted
## Composition des rencontres selon la taille de l'équipe (1 à 4 héros).
##
## Inspiré du « budget de menace » des jeux de rôle sur table (Pathfinder 2e) :
## - une rencontre a une menace (trivial, faible, modérée, sévère, extrême) ;
## - la menace donne un budget, pensé pour 4 héros, qui monte ou descend pour chaque héros
##   en plus ou en moins ;
## - chaque ennemi coûte selon son écart de rang avec l'équipe ;
## - un ennemi trop cher passe en version « affaiblie », il reste du budget, il devient « élite ».
## Chez nous, un héros compte avec sa créature : une paire = un personnage de JDR.
## L'expérience reste la même pour chaque créature, quelle que soit la taille de l'équipe.
## Tous les nombres sont dans donnees/groupes.json › rencontres (moddables).

const Donnees := preload("res://scripts/systeme/donnees.gd")


static func regles() -> Dictionary:
	return Donnees.valeur("groupes", "rencontres", {})


## Budget de la rencontre pour nb_heros héros.
## nb_heros peut être fractionnaire : un héros sans créature compte pour une demi-paire.
static func budget(menace: String, nb_heros: float) -> int:
	var r := regles()
	var b: Array = r.get("budget", {}).get(menace, [80, 20])
	var ref := int(r.get("heros_de_reference", 4))
	return maxi(0, int(round(float(b[0]) + float(b[1]) * (nb_heros - ref))))


## Coût d'un ennemi de rang « ecart » par rapport à l'équipe (bornes -4 à +4).
static func cout(ecart: int) -> int:
	var t: Dictionary = regles().get("cout_par_ecart", {})
	return int(t.get(str(clampi(ecart, -4, 4)), 40))


## Écart de rang entre un niveau d'ennemi et le niveau de l'équipe.
static func ecart(niveau_ennemi: int, niveau_equipe: int) -> int:
	var par_rang := maxi(1, int(regles().get("niveaux_par_rang", 3)))
	return int(round(float(niveau_ennemi - niveau_equipe) / par_rang))


## Choisit les ennemis. entrees : liste du groupe (dans l'ordre de priorité), chacune avec
## son niveau déjà connu : [{entree, niveau}]. Renvoie [{entree, ajustement}] où ajustement
## vaut -2 (très affaibli), -1 (affaibli), 0 ou +1 (élite), plus le détail du calcul.
static func composer(entrees: Array, menace: String, nb_heros: float, niveau_equipe: int, maximum := 0) -> Dictionary:
	var total := budget(menace, nb_heros)
	var reste := total
	var choisis: Array = []
	if entrees.is_empty():
		return {"ennemis": choisis, "budget": total, "depense": 0}
	var plafond := maximum if maximum > 0 else 6
	# On parcourt la liste en boucle : un ennemi trop cher est d'abord affaibli (jusqu'à -2).
	var i := 0
	var essais_vides := 0
	while choisis.size() < plafond and essais_vides < entrees.size():
		var e: Dictionary = entrees[i % entrees.size()]
		var base := ecart(int(e.niveau), niveau_equipe)
		var pris := false
		for aj in [0, -1, -2]:
			var c := cout(base + aj)
			if c <= reste:
				choisis.append({"entree": e.entree, "niveau": int(e.niveau), "ajustement": aj, "cout": c})
				reste -= c
				pris = true
				break
		essais_vides = 0 if pris else essais_vides + 1
		i += 1
	# Toujours au moins un ennemi, même hors budget (le plus affaibli possible).
	if choisis.is_empty():
		var e0: Dictionary = entrees[0]
		var c0 := cout(ecart(int(e0.niveau), niveau_equipe) - 2)
		choisis.append({"entree": e0.entree, "niveau": int(e0.niveau), "ajustement": -2, "cout": c0})
		reste -= c0
	# Budget restant : on renforce, un cran à la fois (affaibli → normal → élite).
	var renforce := true
	while renforce:
		renforce = false
		for ch in choisis:
			if ch.ajustement >= 1:
				continue
			var base: int = ecart(int(ch.niveau), niveau_equipe)
			var plus: int = cout(base + int(ch.ajustement) + 1) - int(ch.cout)
			if plus <= reste:
				reste -= plus
				ch.ajustement += 1
				ch.cout += plus
				renforce = true
	return {"ennemis": choisis, "budget": total, "depense": total - reste}


## Facteurs de stats d'un ajustement (-2, -1, +1) pour un combattant ordinaire.
static func facteurs(ajustement: int) -> Dictionary:
	var r := regles()
	match ajustement:
		-2:
			return r.get("tres_affaibli", {})
		-1:
			return r.get("affaibli", {})
		1:
			return r.get("elite", {})
	return {}


static func nom_ajustement(ajustement: int) -> String:
	return {-2: "très affaibli", -1: "affaibli", 0: "", 1: "élite"}.get(ajustement, "")


## Expérience réduite contre des ennemis plus faibles (comme Pokémon ou Dragon Quest) :
## −part_par_palier par palier d'avance (niveaux_par_palier niveaux) sur le niveau moyen des ennemis, jamais sous « min ».
## Aucun bonus quand on est en retard : le jeu ne rattrape pas un groupe sous-niveau.
## Réglages : groupes.json › rencontres › xp_ecart.
static func facteur_xp(niveau: int, niveau_ennemis: float) -> float:
	var r: Dictionary = regles().get("xp_ecart", {})
	if r.is_empty():
		return 1.0
	var palier := maxf(1.0, float(r.get("niveaux_par_palier", regles().get("niveaux_par_rang", 3))))
	var avance := floorf((float(niveau) - niveau_ennemis) / palier)
	if avance <= 0.0:
		return 1.0
	return clampf(1.0 - float(r.get("part_par_palier", r.get("part_par_rang", 0.25))) * avance, float(r.get("min", 0.1)), 1.0)


## Tour réveillée : la tour a été terminée (une fin vue), ses ennemis ordinaires montent de deux rangs.
static func reveil_actif() -> bool:
	return load("res://scripts/systeme/partie.gd").drapeaux.has("fin_tour")


# --- Niveaux affichés au-dessus des ennemis (SUIVI P-171) ---

## Niveau de l'équipe : moyenne des niveaux des créatures du Pacte (1 sans créature).
static func niveau_equipe() -> int:
	var P = load("res://scripts/systeme/partie.gd")
	var niveaux: Array = []
	for id in P.equipe_active():
		if P.a_une_creature(id):
			niveaux.append(int(P.creature(id).get("niveau", 1)))
	if niveaux.is_empty():
		return 1
	return maxi(1, int(round(niveaux.reduce(func(a, x): return a + x, 0) / float(niveaux.size()))))


## Nombre de héros pour le budget de menace : une paire héros + créature compte 1, un héros seul 1/2
## (même compte que l'arène ; les alliés invités ne comptent pas).
static func nb_heros_equipe() -> float:
	var P = load("res://scripts/systeme/partie.gd")
	var n := 0
	for id in P.equipe_active():
		n += 2 if P.a_une_creature(id) else 1
	return n / 2.0


## Niveau d'une entrée de groupe (bête de la carte, combattant avec niveau imposé, ou combattant des données).
static func niveau_entree(e) -> int:
	if e is Dictionary and e.has("animal"):
		return int(e.get("niveau", 1))
	if e is Dictionary and e.has("niveau"):
		return int(e.niveau)
	var id = e.id if e is Dictionary else e
	return int(Donnees.entree("combattants", "combattants", str(id)).get("niveau", 1))


## Niveaux qu'auront les ennemis du groupe en combat, dans l'ordre, avec l'équipe d'aujourd'hui : même
## composition et mêmes règles que l'arène (budget de menace, bête affaiblie ou élite, tour réveillée,
## Écho, Fosse sans fond). Un test compare ce calcul à l'arène pour chaque groupe.
static func niveaux_prevus(groupe: Dictionary, nb_heros := -1.0, niv_eq := -1) -> Array:
	var P = load("res://scripts/systeme/partie.gd")
	if niv_eq < 0:
		niv_eq = niveau_equipe()
	if nb_heros < 0.0:
		nb_heros = nb_heros_equipe()
	var entrees: Array = groupe.get("ennemis", []).map(func(e): return {"entree": e, "niveau": niveau_entree(e)})
	var par_rang := maxi(1, int(regles().get("niveaux_par_rang", 3)))
	var menace := str(groupe.get("menace", "moderee"))
	var manche := int(P.drapeaux.get("fosse_sf_manche", 0)) + 1
	if groupe.get("fosse_sans_fond", false):
		menace = "severe" if manche <= 3 else "extreme"
		entrees = entrees.map(func(x): return {"entree": x.entree, "niveau": maxi(int(x.niveau), niv_eq) + (manche - 1)})
	var compo := composer(entrees, menace, nb_heros, niv_eq, int(groupe.get("max", 0)))
	var reveil: bool = reveil_actif() and not groupe.get("boss", false)
	var rangs_reveil := int(regles().get("reveil", {}).get("rangs", 2))
	var niveaux: Array = []
	for ch in compo.ennemis:
		var e = ch.entree
		var aj: int = ch.ajustement
		if groupe.get("niveau_fixe", false):
			aj = 0
		if reveil:
			niveaux.append(maxi(int(ch.niveau), niv_eq) + rangs_reveil * par_rang)
		elif groupe.has("echo") or groupe.get("fosse_sans_fond", false):
			niveaux.append(maxi(int(ch.niveau), niv_eq + (par_rang if groupe.has("echo") else 0)))
		elif e is Dictionary and e.has("animal"):
			niveaux.append(maxi(1, int(ch.niveau) + aj * par_rang))
		else:
			niveaux.append(int(ch.niveau))
	return niveaux


## Écart de niveau avec l'équipe, en quatre paliers (donnees/groupes.json › rencontres › ecart_etiquette) :
## « bien_plus_fort », « plus_fort », « egal », « plus_faible ».
static func palier_ecart(niveau: int, niv_eq := -1) -> String:
	if niv_eq < 0:
		niv_eq = niveau_equipe()
	var t: Dictionary = regles().get("ecart_etiquette", {})
	var d := niveau - niv_eq
	if d >= int(t.get("bien_plus_fort", 6)):
		return "bien_plus_fort"
	if d >= int(t.get("plus_fort", 3)):
		return "plus_fort"
	if d <= int(t.get("plus_faible", -3)):
		return "plus_faible"
	return "egal"
