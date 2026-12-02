extends RefCounted
## Voies (jobs), niveaux, Maîtrise et équipement des héros (donnees/voies.json, objets.json).
##
## L'état vit dans Partie.etat_heros(id) : niveau, xp, voie, secondaires, passifs,
## maitrise {voie: points}, equipement {emplacement: objet}. fiche() calcule la fiche
## de combat complète, avec l'origine de chaque stat (base, équipement, bonus) pour
## les menus : tout est affiché, rien n'est caché.

const Partie := preload("res://scripts/systeme/partie.gd")
const Arrondi := preload("res://scripts/systeme/arrondi.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Artisanat := preload("res://scripts/systeme/artisanat.gd")

const EMPLACEMENTS := ["arme", "main_gauche", "tete", "corps", "accessoire_1", "accessoire_2"]
const NOMS_EMPLACEMENTS := {"arme": "Arme", "main_gauche": "Main gauche", "tete": "Tête", "corps": "Corps",
	"accessoire_1": "Accessoire", "accessoire_2": "Accessoire"}
const STATS_PLATES := ["precision", "esquive", "critique", "degats_crit", "parade"]
const STATS := ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse", "precision", "esquive",
	"critique", "degats_crit", "parade", "volonte"]
const NOMS_FAMILLES := {"epee": "Épée", "hache": "Hache", "masse": "Masse", "lance": "Lance", "dague": "Dague",
	"arc": "Arc", "baton": "Bâton", "focus": "Focus", "instrument": "Instrument", "bouclier": "Bouclier",
	"legere": "Légère", "moyenne": "Moyenne", "lourde": "Lourde", "accessoire": "Accessoire"}
const RARETES := {"commun": "Commun · fer", "soigne": "Soigné · bronze", "rare": "Rare · argent",
	"epique": "Épique · or", "relique": "Relique · cristal"}


static func regles() -> Dictionary:
	return Donnees.valeur("voies", "regles", {})


static func voie(id: String) -> Dictionary:
	return Donnees.entree("voies", "voies", id)


## Une Voie est-elle ouverte à ce héros ? Conditions (voies.json › condition) :
## drapeau (ex. palier de l'étage 2 atteint), parents au rang « rang_parents » et « objet » au sac (Voies avancées),
## alignement + une Voie avancée au rang Maître (Voies du Pacte, une seule par héros).
static func disponible(id_voie: String, id_heros := "") -> bool:
	var v := voie(id_voie)
	var cond: Dictionary = v.get("condition", {})
	# Déjà essayée par ce héros (de la Maîtrise dedans) : elle reste ouverte.
	if id_heros != "" and (maitrise(id_heros, id_voie) > 0.0 or str(etat(id_heros).get("voie", "")) == id_voie):
		return true
	if cond.has("drapeau") and not Partie.drapeaux.get(str(cond.drapeau), false):
		return false
	if id_heros == "":
		return cond.is_empty() or (cond.keys() == ["drapeau", "texte"] or cond.keys() == ["texte", "drapeau"])
	var e := etat(id_heros)
	for p in cond.get("parents", []):
		if rang(id_heros, str(p)) < int(cond.get("rang_parents", 1)):
			return false
	if cond.has("objet") and int(Partie.inventaire.get(str(cond.objet), 0)) <= 0:
		return false
	if cond.has("alignement") and Partie.alignement(id_heros) != str(cond.alignement):
		return false
	if cond.get("avancee_maitre", false):
		var ok := false
		for k in voies():
			if voies()[k].get("condition", {}).has("parents") and rang(id_heros, str(k)) >= 2:
				ok = true
		if not ok:
			return false
	if v.get("pacte", false) and str(e.get("voie_pacte", "")) not in ["", id_voie]:
		return false
	return true


static func voies() -> Dictionary:
	return Donnees.table("voies", "voies")


static func passif(id: String) -> Dictionary:
	return Donnees.entree("voies", "passifs", id)


static func objet(id: String) -> Dictionary:
	return Donnees.entree("objets", "objets", id)


## Règles d'une famille d'arme (ou d'un poids d'armure) : donnees/familles.json.
static func famille(cle: String) -> Dictionary:
	var f := Donnees.entree("familles", "familles", cle)
	return f if not f.is_empty() else Donnees.entree("familles", "poids", cle)


static func equipable(id_objet: String) -> bool:
	return objet(id_objet).has("equipement")


## État du héros, complété la première fois (Voie et équipement de départ).
static func etat(id: String) -> Dictionary:
	var e := Partie.etat_heros(id)
	if not e.has("voie"):
		var depart: Dictionary = Donnees.entree("voies", "heros", id)
		var role := str(Donnees.entree("combattants", "combattants", id).get("role", ""))
		var v := str(depart.get("voie", ""))
		if v == "":
			for k in voies():
				if str(voies()[k].get("role", "")) == role and voies()[k].get("condition", {}).is_empty() and v == "":
					v = k
		e.voie = v
		e.secondaires = []
		e.passifs = []
		e.maitrise = {}
		e.equipement = depart.get("equipement", {}).duplicate()
	for k in ["niveau", "xp"]:
		if not e.has(k):
			e[k] = 1 if k == "niveau" else 0
	return e


static func niveau(id: String) -> int:
	return int(etat(id).get("niveau", 1))


static func nb_secondaires() -> int:
	var r := regles()
	return int(r.get("secondaires_solitaire", 2)) if Partie.mode_solo == "seul" and Partie.equipe_active().size() <= 1 else int(r.get("secondaires", 1))


static func budget_passifs(id: String) -> int:
	var r := regles()
	return int(r.get("budget_passifs", 3)) + int(r.get("budget_par_10_niveaux", 1)) * (niveau(id) / 10)


static func cout_passifs(id: String) -> int:
	var total := 0
	for p in etat(id).get("passifs", []):
		total += int(passif(str(p)).get("cout", 1))
	return total


# --- Rangs et Maîtrise ---

static func maitrise(id: String, id_voie: String) -> float:
	return float(etat(id).get("maitrise", {}).get(id_voie, 0.0))


## Indice du rang atteint dans regles.rangs (0 = Novice) : Maîtrise ET niveau.
static func rang(id: String, id_voie: String) -> int:
	var rangs: Array = regles().get("rangs", [])
	var m := maitrise(id, id_voie)
	var n := niveau(id)
	var r := 0
	for i in rangs.size():
		if m >= float(rangs[i].maitrise) and n >= int(rangs[i].niveau):
			r = i
	return r


static func nom_rang(i: int) -> String:
	var rangs: Array = regles().get("rangs", [])
	return str(rangs[i].nom) if i >= 0 and i < rangs.size() else ""


## Niveau du héros qui manque pour le rang suivant alors que la Maîtrise y est (0 sinon).
static func attente_niveau(id: String, id_voie: String) -> int:
	var suiv := rang_suivant(id, id_voie)
	if suiv.is_empty() or maitrise(id, id_voie) < float(suiv.maitrise) or niveau(id) >= int(suiv.niveau):
		return 0
	return int(suiv.niveau)


## Prochain rang : {nom, maitrise, niveau} ou {} au maximum.
static func rang_suivant(id: String, id_voie: String) -> Dictionary:
	var rangs: Array = regles().get("rangs", [])
	var i := rang(id, id_voie) + 1
	return rangs[i] if i < rangs.size() else {}


## Compétences actives et passifs ouverts par une Voie jusqu'au rang atteint.
static func ouvert(id: String, id_voie: String) -> Dictionary:
	var v := voie(id_voie)
	# Voie du Pacte d'un autre alignement que celui du héros : en sommeil, rien d'utilisable.
	if en_sommeil(id, id_voie):
		return {"actives": [], "passifs": []}
	var rangs: Array = regles().get("rangs", [])
	var r := rang(id, id_voie)
	var actives: Array = []
	var passifs: Array = []
	for i in r + 1:
		var bloc: Dictionary = v.get("rangs", {}).get(str(rangs[i].id), {})
		actives.append_array(bloc.get("actives", []))
		if bloc.has("passif"):
			passifs.append(bloc.passif)
	return {"actives": actives, "passifs": passifs}


## Voie du Pacte dont l'alignement n'est plus celui du héros : elle reste acquise (Maîtrise, rang),
## mais ses compétences et ses passifs dorment jusqu'à ce que le héros retrouve cet alignement.
static func en_sommeil(id: String, id_voie: String) -> bool:
	var v := voie(id_voie)
	if id == "" or not v.get("pacte", false):
		return false
	var al := str(v.get("condition", {}).get("alignement", ""))
	return al != "" and Partie.alignement(id) != al


## Passifs qu'on peut équiper (rangs atteints des autres Voies). Une Voie encore fermée à ce héros
## (Voie avancée sans ses parents ni son Éclat, Voie du Pacte d'un autre alignement) ne donne rien,
## pas même son passif de Novice (SUIVI P-138 : Lame vive s'équipait dès le niveau 1).
static func passifs_disponibles(id: String) -> Array:
	var e := etat(id)
	var liste: Array = []
	for k in voies():
		if k == e.voie or not disponible(k, id):
			continue
		for p in ouvert(id, k).passifs:
			liste.append(p)
	return liste


## Gagne de la Maîtrise après un combat. Renvoie [{voie, avant, apres, rang_monte}].
static func gagner_maitrise(id: String, points: float) -> Array:
	var e := etat(id)
	var part := float(regles().get("part_secondaire", 0.25))
	var res: Array = []
	var liste: Array = [[e.voie, 1.0]]
	for s in e.get("secondaires", []):
		liste.append([s, part])
	for x in liste:
		var v: String = x[0]
		if v == "":
			continue
		var rang_avant := rang(id, v)
		var avant := maitrise(id, v)
		# Affixe « Maîtrise gagnée » : plus de points.
		e.maitrise[v] = avant + points * float(x[1]) * (1.0 + affixe_special(id, "maitrise_pct"))
		res.append({"voie": v, "avant": avant, "apres": e.maitrise[v], "rang_monte": rang(id, v) > rang_avant})
	return res


static func points_maitrise(etage: int, elite: bool, gardien: bool) -> float:
	var r := regles()
	var p := float(r.get("maitrise_base", 2)) + float(r.get("maitrise_par_etage", 1)) * etage
	if gardien:
		p *= float(r.get("maitrise_gardien", 10))
	elif elite:
		p *= float(r.get("maitrise_elite", 3))
	return p


# --- Niveaux ---

static func xp_pour_niveau_suivant(n: int) -> int:
	return int(Donnees.valeur("creatures", "xp_base", 30)) + int(Donnees.valeur("creatures", "xp_par_niveau", 10)) * n \
		+ int(Donnees.valeur("creatures", "xp_par_niveau_carre", 0)) * n * n


## Ajoute de l'expérience. Renvoie [{niveau, gains: {stat: +x}}] pour chaque niveau gagné.
static func gagner_xp(id: String, xp: int) -> Array:
	var e := etat(id)
	var res: Array = []
	var nmax := int(regles().get("niveau_max", 50))
	e.xp = int(e.xp) + xp
	while int(e.niveau) < nmax and int(e.xp) >= xp_pour_niveau_suivant(int(e.niveau)):
		var avant := fiche(id)
		e.xp = int(e.xp) - xp_pour_niveau_suivant(int(e.niveau))
		e.niveau = int(e.niveau) + 1
		var apres := fiche(id)
		var gains := {}
		for s in ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse", "volonte"]:
			var d := int(apres[s]) - int(avant[s])
			if d != 0:
				gains[s] = d
		res.append({"niveau": int(e.niveau), "gains": gains})
	return res


# --- Améliorations (Règles du Pacte) ---
# 3 points par niveau gagné. La n-ième amélioration d'une même stat coûte n points,
# moitié prix (arrondi au-dessus) si une Voie du héros au rang Initié ou plus compte cette stat.

static func regles_amelio() -> Dictionary:
	return regles().get("ameliorations", {})


static func ameliorations(id: String) -> Dictionary:
	var e := etat(id)
	if not e.has("ameliorations"):
		e.ameliorations = {}
	return e.ameliorations


static func points_gagnes(id: String) -> int:
	return (niveau(id) - 1) * int(regles_amelio().get("par_niveau", 3))


static func points_depenses(id: String) -> int:
	var t := 0
	var a := ameliorations(id)
	for s in a:
		for k in int(a[s]):
			t += _cout_n(id, str(s), k + 1)
	return t


static func points_libres(id: String) -> int:
	return points_gagnes(id) - points_depenses(id)


## Une stat est-elle à moitié prix ? (Voie principale ou secondaire au rang Initié ou plus qui la compte)
static func moitie_prix(id: String, stat: String) -> bool:
	var e := etat(id)
	var seuil := int(regles_amelio().get("rang_moitie_prix", 1))
	for v in [str(e.voie)] + e.get("secondaires", []):
		if stat in voie(str(v)).get("stats_voie", []) and rang(id, str(v)) >= seuil:
			return true
	return false


static func _cout_n(id: String, stat: String, n: int) -> int:
	return int(ceil(n / 2.0)) if moitie_prix(id, stat) else n


## Coût de la prochaine amélioration de cette stat.
static func cout_amelio(id: String, stat: String) -> int:
	return _cout_n(id, stat, int(ameliorations(id).get(stat, 0)) + 1)


static func ameliorable(stat: String) -> bool:
	return regles_amelio().get("taille", {}).has(stat)


static func ameliorer(id: String, stat: String) -> bool:
	if not ameliorable(stat) or cout_amelio(id, stat) > points_libres(id):
		return false
	var a := ameliorations(id)
	a[stat] = int(a.get(stat, 0)) + 1
	return true


## Annule la dernière amélioration de cette stat (hors combat, à volonté : on peut tout revoir).
static func annuler_amelio(id: String, stat: String) -> bool:
	var a := ameliorations(id)
	if int(a.get(stat, 0)) <= 0:
		return false
	a[stat] = int(a[stat]) - 1
	if int(a[stat]) == 0:
		a.erase(stat)
	return true


# --- Équipement ---

## Le héros manie-t-il cette pièce sans perte ? (Voie principale ou passif Maniement)
static func manie(id: String, id_objet: String) -> bool:
	var eq: Dictionary = objet(id_objet).get("equipement", {})
	var e := etat(id)
	var v := voie(str(e.voie))
	var cle := str(eq.get("famille", eq.get("poids", "")))
	if cle == "" or cle == "accessoire":
		return true
	if cle in v.get("armes", []) or cle in v.get("armures", []):
		return true
	var mes_passifs: Array = ouvert(id, str(e.voie)).passifs + e.get("passifs", [])
	for p in mes_passifs:
		if cle in passif(str(p)).get("maniement", []):
			return true
	return false


## Stats d'une pièce pour ce héros : {plates: {stat: v}, pct: {stat: v}, perte: bool}.
static func stats_piece(id: String, id_objet: String) -> Dictionary:
	var eq: Dictionary = objet(id_objet).get("equipement", {})
	var perte := not manie(id, id_objet)
	var f := 1.0 - (float(regles().get("perte_hors_voie", 0.15)) if perte else 0.0)
	# La forge augmente les stats de base (+4 % par niveau).
	f *= Artisanat.mult_forge(id_objet)
	var plates := {}
	for s in eq.get("stats", {}):
		plates[s] = float(eq.stats[s]) * f
	# Affixes et propriétés : jamais réduits par la perte (seules les stats de base le sont).
	var affixes := Artisanat.affixes(id_objet)
	for k in affixes.keys():
		if k in AFFIXES_SPECIAUX or element_affixe(str(k)) != "":
			affixes.erase(k)
	for s in affixes:
		if not str(s).ends_with("_pct"):
			plates[s] = float(plates.get(s, 0.0)) + float(affixes[s])
	var pct := {}
	for src in [eq.get("mods", {}), affixes]:
		for s in src:
			if str(s).ends_with("_pct"):
				var st := str(s).trim_suffix("_pct")
				pct[st] = float(pct.get(st, 0.0)) + float(src[s])
	return {"plates": plates, "pct": pct, "perte": perte}


## Emplacements où cette pièce peut aller.
static func emplacements_de(id_objet: String) -> Array:
	var em := str(objet(id_objet).get("equipement", {}).get("emplacement", ""))
	if em == "accessoire":
		return ["accessoire_1", "accessoire_2"]
	return [em] if em != "" else []


## Équipe une pièce du sac (l'ancienne retourne au sac). "" retire.
static func equiper(id: String, emplacement: String, id_objet: String) -> bool:
	var e := etat(id)
	if id_objet != "":
		if int(Partie.inventaire.get(id_objet, 0)) <= 0 or not emplacement in emplacements_de(id_objet):
			return false
	var ancien := str(e.equipement.get(emplacement, ""))
	if ancien != "":
		Partie.ajouter_objet(ancien, 1)
		e.equipement.erase(emplacement)
	if id_objet != "":
		Partie.ajouter_objet(id_objet, -1)
		e.equipement[emplacement] = id_objet
		# Arme à deux mains : la main gauche se libère.
		if emplacement == "arme" and int(objet(id_objet).equipement.get("mains", 1)) == 2 and e.equipement.has("main_gauche"):
			Partie.ajouter_objet(str(e.equipement.main_gauche), 1)
			e.equipement.erase("main_gauche")
		if emplacement == "main_gauche":
			var arme := str(e.equipement.get("arme", ""))
			if arme != "" and int(objet(arme).get("equipement", {}).get("mains", 1)) == 2:
				Partie.ajouter_objet(arme, 1)
				e.equipement.erase("arme")
	return true


# --- Voies ---

static func choisir_voie(id: String, id_voie: String) -> void:
	var e := etat(id)
	if voie(id_voie).is_empty() or not disponible(id_voie, id):
		return
	if voie(id_voie).get("pacte", false):
		e["voie_pacte"] = id_voie
	var ancienne := str(e.voie)
	e.voie = id_voie
	e.secondaires.erase(id_voie)
	# Les passifs de la nouvelle Voie sont gratuits : on les retire des équipés.
	for p in ouvert(id, id_voie).passifs:
		e.passifs.erase(p)
	if ancienne != "" and ancienne != id_voie and e.secondaires.size() < nb_secondaires() and not ancienne in e.secondaires:
		pass  # on ne la remet pas d'office : le joueur choisit


static func basculer_secondaire(id: String, id_voie: String) -> bool:
	var e := etat(id)
	if id_voie == e.voie or (not disponible(id_voie, id) and not id_voie in e.secondaires):
		return false
	if id_voie in e.secondaires:
		e.secondaires.erase(id_voie)
		return true
	if e.secondaires.size() >= nb_secondaires():
		return false
	e.secondaires.append(id_voie)
	return true


static func basculer_passif(id: String, id_passif: String) -> bool:
	var e := etat(id)
	if id_passif in e.passifs:
		e.passifs.erase(id_passif)
		return true
	if not id_passif in passifs_disponibles(id):
		return false
	if cout_passifs(id) + int(passif(id_passif).get("cout", 1)) > budget_passifs(id):
		return false
	e.passifs.append(id_passif)
	return true


## Une compétence à faces prend la face de l'alignement du héros. Une face Bon ou Chaos apprise
## directement (Écho de légendaire, mod…) n'échappe pas à la règle : elle revient à sa compétence
## de base, puis prend la face de l'alignement actuel (Sable mouvant devient Argile chez un héros Bon).
static func face(id_comp: String, id_heros: String) -> String:
	var base := base_de_face(id_comp)
	var id_base := base if base != "" else id_comp
	var comp := Donnees.entree("competences", "competences", id_base)
	var al := Partie.alignement(id_heros)
	return str(comp.get("faces", {}).get(al, id_base))


static var _bases_faces := {}


## La compétence neutre dont id_comp est la face Bon ou Chaos ("" si ce n'est pas une face).
static func base_de_face(id_comp: String) -> String:
	if _bases_faces.is_empty():
		for k in Donnees.table("competences", "competences"):
			var f: Dictionary = Donnees.entree("competences", "competences", str(k)).get("faces", {})
			for al in f:
				_bases_faces[str(f[al])] = str(k)
		_bases_faces["_"] = ""
	return str(_bases_faces.get(id_comp, ""))


# --- Fiche complète ---

## Fiche de combat du héros (données + niveau + Voie + passifs + équipement + modifs),
## avec "_origines" : {stat: {base, equip, bonus, total, lignes: [texte]}}.
static func fiche(id: String) -> Dictionary:
	var d := Donnees.entree("combattants", "combattants", id).duplicate(true)
	if d.is_empty():
		return d
	d.id = id
	d.nom = Partie.nom_heros(id)
	var e := etat(id)
	# Formation : la rangée choisie dans le menu Équipe (SUIVI P-62), sinon celle de combattants.json.
	d.rangee = str(e.get("rangee", d.get("rangee", "avant")))
	var n := int(e.niveau)
	d.niveau = n
	var croissance: Dictionary = regles().get("croissance", {})
	var modele = load("res://scripts/combat/combattant.gd").new()
	var origines := {}
	var pct := {}      # stat -> somme des % (additifs, Règles du Pacte)
	var plates_bonus := {}
	var lignes := {}   # stat -> [texte]
	for s in STATS:
		var b := float(d.get(s, modele.get(s)))
		var lv := float(croissance.get(s, 0.0)) * (n - 1)
		origines[s] = {"base": b + lv, "equip": 0.0}
		lignes[s] = ["%s de départ" % _fmt(s, b)]
		if lv != 0.0:
			lignes[s].append("%s par les niveaux (%d × %s)" % [_fmt(s, lv, true), n - 1, str(croissance[s]).replace(".", ",")])
		var nb_am := int(e.get("ameliorations", {}).get(s, 0))
		if nb_am > 0:
			var am := float(regles_amelio().get("taille", {}).get(s, 0.0)) * nb_am
			origines[s].base += am
			lignes[s].append("%s par les améliorations (%d)" % [_fmt(s, am, true), nb_am])
	# Voie principale.
	var v := voie(str(e.voie))
	if not v.is_empty():
		d.role = v.get("role", d.get("role", ""))
		for s in v.get("mods", {}):
			_ajouter(s, float(v.mods[s]), "Voie %s" % v.nom, pct, plates_bonus, lignes)
	# Seul dans l'équipe : il n'a personne pour le couvrir (le jeu s'équilibre de 1 à 4).
	if Partie.equipe_active().size() == 1:
		var so: Dictionary = regles().get("solitaire", {})
		for s in so:
			_ajouter(s, float(so[s]), "Solitaire (héros seul)", pct, plates_bonus, lignes)
	# Passifs : ceux de la Voie (gratuits) et les équipés.
	var mes_passifs: Array = ouvert(id, str(e.voie)).passifs + e.get("passifs", [])
	for p in mes_passifs:
		var ps := passif(str(p))
		for s in ps.get("mods", {}):
			_ajouter(s, float(ps.mods[s]), "passif %s" % ps.get("nom", p), pct, plates_bonus, lignes)
	# Effets de combat des passifs (Écho, Fil de cristal…) : additionnés, lus par l'arène.
	var speciaux := {}
	# D'où vient chaque effet spécial et chaque bonus d'élément (« el_feu ») : affiché dans la fiche (P-69).
	var sources := {}
	for el0 in d.get("bonus_elements", {}):
		_source(sources, "el_" + str(el0), float(d.bonus_elements[el0]), "de naissance")
	for p in mes_passifs:
		var cb: Dictionary = passif(str(p)).get("combat", {})
		for k in cb:
			speciaux[k] = float(speciaux.get(k, 0.0)) + float(cb[k])
			_source(sources, k, float(cb[k]), "passif %s" % passif(str(p)).get("nom", p))
	# Alignement : Marques et Possession (Chaos), Serments tenus (Bon), Équilibre (Neutre).
	var bal: Dictionary = load("res://scripts/systeme/alignement.gd").bonus(id)
	for m in bal.mods:
		_ajouter(str(m[0]), float(m[1]), str(m[2]), pct, plates_bonus, lignes)
	for k in bal.speciaux:
		speciaux[k] = float(speciaux.get(k, 0.0)) + float(bal.speciaux[k])
		_source(sources, k, float(bal.speciaux[k]), "alignement")
	d.speciaux = speciaux
	d.voie = str(e.voie)
	# Équipement.
	for em in EMPLACEMENTS:
		var o := str(e.equipement.get(em, ""))
		if o == "" or objet(o).is_empty():
			continue
		var sp := stats_piece(id, o)
		var nf := Artisanat.niveau_forge(o)
		var nom_o := str(objet(o).get("nom", o)) + (" +%d" % nf if nf > 0 else "") + (" (hors Voie, −15 %)" if sp.perte else "")
		for s in sp.plates:
			if origines.has(s):
				origines[s].equip += sp.plates[s]
				lignes[s].append("%s par %s" % [_fmt(s, sp.plates[s], true), nom_o])
		for s in sp.pct:
			_ajouter(s, sp.pct[s], nom_o, pct, plates_bonus, lignes)
		# Propriété d'une Relique (ou d'une pièce spéciale) : effets de combat, lus par l'arène.
		var cb_o: Dictionary = objet(o).get("equipement", {}).get("combat", {}).duplicate()
		var af_o := Artisanat.affixes(o)
		for k in AFFIXES_SPECIAUX:
			if af_o.has(k):
				cb_o[AFFIXES_SPECIAUX[k]] = float(cb_o.get(AFFIXES_SPECIAUX[k], 0.0)) + float(af_o[k])
		for k in cb_o:
			speciaux[k] = float(speciaux.get(k, 0.0)) + float(cb_o[k])
			_source(sources, k, float(cb_o[k]), nom_o)
		# Affixe « Dégâts de <élément> » : bonus dans cet élément.
		for k in af_o:
			var el_af := element_affixe(str(k))
			if el_af != "":
				var be_af: Dictionary = d.get("bonus_elements", {})
				be_af[el_af] = float(be_af.get(el_af, 0.0)) + float(af_o[k])
				d.bonus_elements = be_af
				_source(sources, "el_" + el_af, float(af_o[k]), nom_o)
		# Famille de l'arme ou de la main gauche (donnees/familles.json) : Perforation de la hache, Allonge de la lance…
		if em in ["arme", "main_gauche"]:
			var fam := famille(str(objet(o).get("equipement", {}).get("famille", "")))
			for k in fam.get("combat", {}):
				if k == "focus_element":
					var el := str(objet(o).equipement.get("element", ""))
					if el != "":
						var be: Dictionary = d.get("bonus_elements", {})
						be[el] = float(be.get(el, 0.0)) + float(fam.combat[k])
						d.bonus_elements = be
						_source(sources, "el_" + el, float(fam.combat[k]), "%s (famille %s)" % [nom_o, fam.get("nom", "")])
				else:
					speciaux[k] = float(speciaux.get(k, 0.0)) + float(fam.combat[k])
					_source(sources, k, float(fam.combat[k]), "%s (famille %s)" % [nom_o, fam.get("nom", "")])
	# Panoplies : bonus des 2 pièces. À 4 pièces, l'élément et les effets spéciaux sont dans la fiche
	# (menu Équipe, infobulles, combat : SUIVI P-67) ; les effets de tour (repousse…), le bouclier
	# et la jauge se posent au début du combat (arene_visuels.gd › _effets_panoplies).
	for p in Artisanat.panoplies_portees(e.equipement):
		for s in p.fiche.get("deux", {}):
			_ajouter(str(s).trim_suffix("_pct"), float(p.fiche.deux[s]), "panoplie %s (%d pièces)" % [p.fiche.get("nom", p.id), p.nb], pct, plates_bonus, lignes)
	var pano4 := Artisanat.effets_combat(e.equipement)
	if str(pano4.element) != "":
		d.elements = [str(pano4.element)]
		d.element_origine = "panoplie"
	for k in pano4.speciaux:
		speciaux[k] = float(speciaux.get(k, 0.0)) + float(pano4.speciaux[k])
		_source(sources, k, float(pano4.speciaux[k]), "panoplie (4 pièces)")
	# Poings nus (Ascète) : sans arme, Critique en plus.
	if str(e.equipement.get("arme", "")) == "" and speciaux.has("poings_nus"):
		_ajouter("critique", float(speciaux.poings_nus), "Poings nus (sans arme)", pct, plates_bonus, lignes)
	# Héros spécialiste : +10 % dans chaque élément de sa créature liée.
	var cr_h := Partie.creature(id)
	if not cr_h.is_empty():
		var sp_b := float(Donnees.valeur("elements", "specialiste", {}).get("bonus", 0.1))
		var be_h: Dictionary = d.get("bonus_elements", {})
		for el in load("res://scripts/creatures/creature.gd").elements(cr_h):
			if str(el) != "neutre":
				be_h[str(el)] = float(be_h.get(str(el), 0.0)) + sp_b
				_source(sources, "el_" + str(el), sp_b, "spécialiste (créature liée %s)" % _nom_element(str(el)))
		d.bonus_elements = be_h
	d._sources = sources
	# Arme gravée : ses attaques physiques neutres prennent l'élément du noyau.
	d.element_arme = Artisanat.gravure(str(e.equipement.get("arme", "")))
	# Récompenses permanentes (gardiens, quêtes) : des points ajoutés à la base.
	var bs: Dictionary = Partie.etat_heros(id).get("bonus_stats", {})
	for s in bs:
		if origines.has(s):
			origines[s].equip += float(bs[s])
			if lignes.has(s):
				lignes[s].append("%+d pts par les récompenses (gardiens, quêtes)" % int(round(float(bs[s]))))
	# Total : (base + équipement) × (1 + somme des %), + points pour les stats plates.
	for s in STATS:
		var o: Dictionary = origines[s]
		var brut: float = o.base + o.equip
		var total: float
		if s in STATS_PLATES:
			total = brut + float(plates_bonus.get(s, 0.0))
		elif s in ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse", "volonte"]:
			# P-144 : un % ne vaut jamais 0 point (Pieds légers VIT +6 % sur une VIT de 8 : +1, pas 0).
			var parts: Array = pct.get("§" + s, [])
			var pts: Array = Arrondi.parts(brut, parts.map(func(x): return float(x[0])))
			total = float(maxi(1, int(round(brut)) + pts.reduce(func(a, b): return a + b, 0)))
			# Le calcul dit combien de points vaut chaque % : « +6 % (+1) par passif Pieds légers ».
			for i in parts.size():
				var li: int = int(parts[i][1])
				if li >= 0 and li < lignes[s].size():
					lignes[s][li] = str(lignes[s][li]).replace(" % par ", " %% (%+d) par " % pts[i])
		else:
			total = maxf(1.0, brut * (1.0 + float(pct.get(s, 0.0))))
		o.bonus = total - brut
		o.total = total
		o.lignes = lignes[s]
		d[s] = int(total) if typeof(modele.get(s)) == TYPE_INT else total
	# Stats changées par la triche (console) : elles remplacent tout.
	var modifs: Dictionary = Partie.modifs_combattants.get(id, {})
	for s in modifs:
		d[s] = modifs[s]
		if origines.has(s):
			origines[s].bonus = float(modifs[s]) - origines[s].base - origines[s].equip
			origines[s].total = float(modifs[s])
			origines[s].lignes.append("remplacé par la console : %s" % str(modifs[s]))
	# Compétences : propres au héros, puis Voie principale, puis secondaires (faces selon l'alignement).
	var comps: Array = []
	var ajouter_comp := func(c):
		var f := face(str(c), id)
		if not f in comps:
			comps.append(f)
	for c in d.get("competences", []):
		if c != "defendre":
			ajouter_comp.call(c)
	# Compétences apprises en route (Méthode des bâtisseurs…).
	for c in Partie.etat_heros(id).get("competences_apprises", []):
		ajouter_comp.call(c)
	if not v.is_empty():
		for c in ouvert(id, str(e.voie)).actives:
			ajouter_comp.call(c)
	for sv in e.get("secondaires", []):
		for c in ouvert(id, str(sv)).actives:
			ajouter_comp.call(c)
	if "defendre" in d.get("competences", []):
		comps.append("defendre")
	# Compétences rangées par le joueur (menu Équipe) : connues, mais absentes du menu de combat.
	d.competences_toutes = comps.duplicate()
	d.competences = filtrer_rangees(comps, Partie.etat_heros(id).get("rangees", []))
	d._origines = origines
	return d


static func _ajouter(s: String, val: float, source: String, pct: Dictionary, plates: Dictionary, lignes: Dictionary) -> void:
	if not lignes.has(s):
		return
	if s in STATS_PLATES:
		plates[s] = float(plates.get(s, 0.0)) + val
		lignes[s].append("%+d pts par %s" % [int(round(val)), source])
	else:
		pct[s] = float(pct.get(s, 0.0)) + val
		lignes[s].append("%+d %% par %s" % [int(round(val * 100.0)), source])
		# P-144 : chaque source de % garde sa part, pour qu'aucune ne vaille 0 point (voir arrondi.gd).
		var parts: Array = pct.get("§" + s, [])
		parts.append([val, lignes[s].size() - 1])
		pct["§" + s] = parts


static func _fmt(s: String, v: float, signe := false) -> String:
	var t := ("%+d" % int(round(v))) if signe else ("%d" % int(round(v)))
	if absf(v - round(v)) > 0.05:
		t = ("%+.1f" % v) if signe else ("%.1f" % v)
		t = t.replace(".", ",")
	return t + (" %" if s in STATS_PLATES else "")


## Texte court d'une pièce : « Épée · Commun · fer · ATQ +8, PRÉ +5 ».
static func resume_piece(id_objet: String) -> String:
	var o := objet(id_objet)
	var eq: Dictionary = o.get("equipement", {})
	var noms := NOMS_STATS_COURTS
	var parts: PackedStringArray = []
	var forgees := {}
	for s in eq.get("stats", {}):
		forgees[s] = float(eq.stats[s]) * Artisanat.mult_forge(id_objet)
	for src in [forgees, eq.get("mods", {}), Artisanat.affixes(id_objet)]:
		for s in src:
			var st := str(s).trim_suffix("_pct")
			var nom: String = noms.get(st, str(Artisanat.regles("affixes").get(str(s), {}).get("nom", st)))
			if str(s).ends_with("_pct"):
				parts.append("%s %+d %%" % [nom, int(round(float(src[s]) * 100.0))])
			else:
				parts.append("%s %+d" % [nom, int(round(float(src[s])))])
	var genre := str(NOMS_FAMILLES.get(str(eq.get("famille", eq.get("poids", ""))), ""))
	if str(eq.get("element", "")) != "":
		genre += " " + str(eq.element).capitalize()
	if int(eq.get("mains", 1)) == 2:
		genre += " · 2 mains"
	if genre == "" and str(eq.get("emplacement", "")) in ["harnais", "charme"]:
		genre = "Harnais" if eq.emplacement == "harnais" else "Charme"
	var morceaux_t: PackedStringArray = []
	for x in [genre, RARETES.get(str(eq.get("rarete", "commun")), ""), ", ".join(parts)]:
		if str(x) != "":
			morceaux_t.append(str(x))
	var t := " · ".join(morceaux_t)
	var nf := Artisanat.niveau_forge(id_objet)
	if nf > 0:
		t += " · forgée +%d" % nf
	var g := Artisanat.gravure(id_objet)
	if g != "":
		t += " · gravée %s" % g.capitalize()
	if str(o.get("propriete", "")) != "":
		t += " · Propriété : %s" % o.propriete
	var fam := famille(str(eq.get("famille", eq.get("poids", ""))))
	if str(fam.get("texte", "")) != "":
		t += " · %s : %s" % [fam.get("nom", ""), fam.texte]
	return t


## Nom d'une pièce avec son niveau de forge : « Épée de fer +3 ».
static func nom_piece(id_objet: String) -> String:
	var nf := Artisanat.niveau_forge(id_objet)
	return str(objet(id_objet).get("nom", id_objet)) + (" +%d" % nf if nf > 0 else "")


## Texte d'une panoplie : pièces portées et bonus à 2 et 4 pièces.
static func texte_panoplie(id_pano: String, portees: int) -> String:
	var p := Donnees.entree("artisanat", "panoplies", id_pano)
	if p.is_empty():
		return ""
	var deux: PackedStringArray = []
	for s in p.get("deux", {}):
		var st := str(s).trim_suffix("_pct")
		deux.append("%s %+d %%" % [NOMS_STATS_COURTS.get(st, st), int(round(float(p.deux[s]) * 100.0))])
	var vert := "9ee6b0"
	var gris := "93a0ab"
	return "Panoplie [b]%s[/b] · %d / 4 pièces\n[color=#%s]2 pièces : %s[/color]\n[color=#%s]4 pièces : %s[/color]" % [p.get("nom", id_pano), portees,
		vert if portees >= 2 else gris, ", ".join(deux), vert if portees >= 4 else gris, p.get("quatre", {}).get("texte", "")]


## Affixes qui ne sont pas des stats : effets de combat (clé d'affixe → clé lue par l'arène).
const AFFIXES_SPECIAUX := {"perforation_pct": "perforation", "soins_donnes_pct": "soins_donnes", "maitrise_pct": "maitrise_bonus",
	"moral_pct": "moral_affixe", "jauge_depart": "jauge_depart"}


# --- Besace de combat (donnees/objets.json, « besace ») ---

static func besace_regles() -> Dictionary:
	return Donnees.valeur("objets", "besace", {"emplacements": 6, "par_emplacement": 5})


## Objets de combat qu'emporte le héros. Jamais réglée : les premiers objets de combat du sac.
static func besace(id: String) -> Array:
	var e := Partie.etat_heros(id)
	if e.has("besace"):
		return e.besace
	var l: Array = []
	var ids: Array = Partie.inventaire.keys()
	ids.sort()
	for o in ids:
		if objet(str(o)).get("combat", false) and l.size() < int(besace_regles().get("emplacements", 6)):
			l.append(str(o))
	return l


## Met l'objet dans la besace du héros, ou l'en retire. Renvoie faux si la besace est pleine.
static func basculer_besace(id: String, id_objet: String) -> bool:
	var l: Array = besace(id).duplicate()
	if id_objet in l:
		l.erase(id_objet)
	elif l.size() >= int(besace_regles().get("emplacements", 6)):
		return false
	else:
		l.append(id_objet)
	Partie.etat_heros(id).besace = l
	return true


## Note d'où vient un effet (fiche complète, P-69) : sources[cle] = [[valeur, texte], …].
static func _source(sources: Dictionary, cle: String, valeur: float, texte: String) -> void:
	if not sources.has(cle):
		sources[cle] = []
	sources[cle].append([valeur, texte])


static func _nom_element(el: String) -> String:
	return load("res://scripts/combat/elements.gd").nom(el)


## « degats_feu_pct » → « feu » ; « » si ce n'est pas un affixe d'élément.
static func element_affixe(cle: String) -> String:
	if cle.begins_with("degats_") and cle.ends_with("_pct") and cle != "degats_crit":
		return cle.trim_prefix("degats_").trim_suffix("_pct")
	return ""


## Somme d'un affixe spécial sur tout ce que porte le héros.
static func affixe_special(id: String, cle: String) -> float:
	var t := 0.0
	for em in EMPLACEMENTS:
		var o := str(etat(id).get("equipement", {}).get(em, ""))
		if o != "":
			t += float(Artisanat.affixes(o).get(cle, 0.0))
	return t


const NOMS_STATS_COURTS := {"pv_max": "PV", "attaque": "ATQ", "defense": "DÉF", "magie": "MAG", "resistance": "RÉS", "vitesse": "VIT",
	"precision": "PRÉ", "esquive": "ESQ", "critique": "CRIT", "degats_crit": "DCRIT", "parade": "Garde", "volonte": "VOL"}


## Écarts de stats si le héros portait cette pièce dans cet emplacement : {stat: ±x}.
static func comparer_sur(id: String, id_objet: String, em: String) -> Dictionary:
	var e := etat(id)
	var sauve: Dictionary = e.equipement.duplicate()
	var avant := fiche(id)
	e.equipement[em] = id_objet
	if em == "arme" and int(objet(id_objet).get("equipement", {}).get("mains", 1)) == 2:
		e.equipement.erase("main_gauche")
	if em == "main_gauche" and int(objet(str(e.equipement.get("arme", ""))).get("equipement", {}).get("mains", 1)) == 2:
		e.equipement.erase("arme")
	var apres := fiche(id)
	e.equipement = sauve
	var deltas := {}
	for s in STATS:
		var dlt := float(apres[s]) - float(avant[s])
		if absf(dlt) >= 0.5:
			deltas[s] = dlt
	return deltas


## Ce que changerait cette pièce si le héros la portait (à la place de celle de l'emplacement) :
## {emplacement, ancien, deltas: {stat: ±x}, perte}. Ne touche ni au sac ni à l'équipement.
static func comparer(id: String, id_objet: String) -> Dictionary:
	var ems := emplacements_de(id_objet)
	if ems.is_empty():
		return {}
	var e := etat(id)
	var em: String = ems[0]
	if ems.size() > 1 and e.equipement.has(ems[0]) and not e.equipement.has(ems[1]):
		em = ems[1]
	return {"emplacement": em, "ancien": str(e.equipement.get(em, "")), "deltas": comparer_sur(id, id_objet, em), "perte": not manie(id, id_objet)}


static func texte_deltas(deltas: Dictionary) -> String:
	var noms := NOMS_STATS_COURTS
	var parts: PackedStringArray = []
	for s in deltas:
		var col := "9ee6b0" if deltas[s] > 0 else "f29a8f"
		parts.append("[color=#%s]%s %+d[/color]" % [col, noms.get(s, s), int(round(deltas[s]))])
	return ", ".join(parts) if not parts.is_empty() else "aucun changement"


## Retire les compétences rangées, en gardant toujours au moins une compétence à jouer.
static func filtrer_rangees(comps: Array, rangees: Array) -> Array:
	var reste := comps.filter(func(c): return not c in rangees or c == "defendre")
	if reste.filter(func(c): return c != "defendre").is_empty():
		return comps.duplicate()
	return reste
