extends RefCounted
## Ce que l'alignement change, d'après donnees/alignement.json (Règles du Pacte › L'alignement) :
## Emprise et Marques (Chaos), Serments (Bon), Équilibre (Neutre), accueil des marchands.
## L'état vit dans Partie.etat_heros(id) : emprise, marques, serments, serments_rompus, faces_choisies.

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")


static func regles(section: String) -> Dictionary:
	return Donnees.valeur("alignement", section, {})


# --- Emprise (Chaos) ---

static func emprise(id: String) -> float:
	return float(Partie.etat_heros(id).get("emprise", 0.0))


static func possede(id: String) -> bool:
	return emprise(id) >= float(regles("emprise").get("possede", 100))


static func marques(id: String) -> Array:
	return Partie.etat_heros(id).get("marques", [])


static func marque(id_marque: String) -> Dictionary:
	return regles("emprise").get("marques", {}).get(id_marque, {})


## Ajoute de l'Emprise (bornée 0-100). Renvoie la valeur gagnée.
static func ajouter_emprise(id: String, valeur: float) -> float:
	var e := Partie.etat_heros(id)
	var avant := float(e.get("emprise", 0.0))
	e.emprise = clampf(avant + valeur, 0.0, 100.0)
	return float(e.emprise) - avant


## Emprise gagnée en lançant une compétence de face Chaos : réduite par la Volonté.
static func gain_competence(volonte: float) -> float:
	return float(regles("emprise").get("par_competence", 1.0)) * 100.0 / (100.0 + maxf(0.0, volonte))


## Nombre de Marques dues (paliers franchis) moins celles déjà prises.
static func marques_dues(id: String) -> int:
	var n := 0
	for p in regles("emprise").get("paliers", []):
		if emprise(id) >= float(p):
			n += 1
	return maxi(0, n - marques(id).size())


## Deux Marques au hasard parmi celles qu'il n'a pas encore.
static func tirer_marques(id: String, rng: RandomNumberGenerator) -> Array:
	var libres: Array = []
	for m in regles("emprise").get("marques", {}):
		if not m in marques(id):
			libres.append(str(m))
	var choix: Array = []
	while choix.size() < 2 and not libres.is_empty():
		choix.append(libres.pop_at(rng.randi_range(0, libres.size() - 1)))
	return choix


static func prendre_marque(id: String, id_marque: String) -> void:
	var e := Partie.etat_heros(id)
	var l: Array = e.get("marques", [])
	if not id_marque in l:
		l.append(id_marque)
	e.marques = l


# --- Compétences : quelle face est Bon, laquelle est Chaos ---

static var _faces := {}


static func face_de(id_comp: String) -> String:
	if _faces.is_empty():
		for k in Donnees.table("competences", "competences"):
			var f: Dictionary = Donnees.entree("competences", "competences", str(k)).get("faces", {})
			for al in f:
				_faces[str(f[al])] = str(al)
		_faces["_"] = ""
	return str(_faces.get(id_comp, ""))


# --- Serments (Bon) ---

static func serments(id: String) -> Array:
	return Partie.etat_heros(id).get("serments", [])


static func serment(id_serment: String) -> Dictionary:
	return regles("serments").get("liste", {}).get(id_serment, {})


## Combats restants avant de retrouver le bonus d'un Serment rompu (0 = tenu).
static func rompu(id: String, id_serment: String) -> int:
	return int(Partie.etat_heros(id).get("serments_rompus", {}).get(id_serment, 0))


static func serments_tenus(id: String) -> Array:
	return serments(id).filter(func(s): return rompu(id, str(s)) <= 0)


static func serments_dus(id: String) -> int:
	var n := 0
	for p in regles("serments").get("paliers", []):
		if Partie.jauge_alignement(id) >= int(p):
			n += 1
	return maxi(0, n - serments(id).size())


static func serments_libres(id: String) -> Array:
	var l: Array = []
	for s in regles("serments").get("liste", {}):
		if not s in serments(id):
			l.append(str(s))
	return l


static func preter_serment(id: String, id_serment: String) -> void:
	var e := Partie.etat_heros(id)
	var l: Array = e.get("serments", [])
	if not id_serment in l:
		l.append(id_serment)
	e.serments = l


## Rompre un Serment : son bonus est perdu pendant N combats (1 seul avec Parole gardée, passif du Porte-Serment).
static func rompre(id: String, id_serment: String, combats := -1) -> void:
	var e := Partie.etat_heros(id)
	var r: Dictionary = e.get("serments_rompus", {})
	if combats <= 0:
		combats = int(regles("serments").get("rupture_combats", 3))
		if a_passif(id, "serment_tenu"):
			combats = int(regles("voies_pacte").get("porte_serment", {}).get("rupture_combats", 1))
	r[id_serment] = combats
	e.serments_rompus = r


## Le héros a ce passif : celui de sa Voie (gratuit) ou un équipé.
static func a_passif(id: String, id_passif: String) -> bool:
	var V = load("res://scripts/systeme/voies.gd")
	var e: Dictionary = V.etat(id)
	return id_passif in (V.ouvert(id, str(e.get("voie", ""))).get("passifs", []) + e.get("passifs", []))


## Après chaque combat : un combat de pénitence en moins pour les Serments rompus avant ce combat.
static func fin_combat(id: String, rompus_ce_combat: Array) -> void:
	var r: Dictionary = Partie.etat_heros(id).get("serments_rompus", {})
	for s in r.keys():
		if not s in rompus_ce_combat:
			r[s] = maxi(0, int(r[s]) - 1)


# --- Équilibre (Neutre) ---

static func dans_equilibre(id: String) -> bool:
	return absi(Partie.jauge_alignement(id)) <= int(regles("equilibre").get("zone", 20))


# --- Fiche : ce que l'alignement ajoute aux stats et aux effets de combat ---

## [[stat, valeur, source]] et {clé spéciale: valeur}.
static func bonus(id: String) -> Dictionary:
	var mods: Array = []
	var speciaux := {}
	var al := Partie.alignement(id)
	for m in marques(id):
		var fm := marque(str(m))
		for s in fm.get("mods", {}):
			mods.append([str(s), float(fm.mods[s]), "Marque %s" % fm.get("nom", m)])
		for k in fm.get("combat", {}):
			speciaux[k] = float(speciaux.get(k, 0.0)) + float(fm.combat[k])
	if possede(id):
		var pm: Dictionary = regles("emprise").get("possede_mods", {})
		for s in pm:
			mods.append([str(s), float(pm[s]), "Possédé (Emprise 100)"])
		speciaux["possede"] = float(regles("emprise").get("possede_chance", 10))
	var V = load("res://scripts/systeme/voies.gd")
	var voie := str(V.etat(id).get("voie", ""))
	# Voie du Pacte en sommeil (l'alignement du héros a changé) : ses bonus aussi.
	if V.en_sommeil(id, voie):
		voie = ""
	var pacte: Dictionary = regles("voies_pacte")
	# Porte-Serment : les Serments donnent 50 % de plus.
	var mult_serment := 1.0 + (float(pacte.get("porte_serment", {}).get("serments_bonus", 0.5)) if voie == "porte_serment" else 0.0)
	for s in serments_tenus(id):
		var fs := serment(str(s))
		for k in fs.get("combat", {}):
			speciaux[k] = float(speciaux.get(k, 0.0)) + float(fs.combat[k]) * mult_serment
	# Dévoreur : chaque tranche de 10 d'Emprise donne ATQ et MAG +3 %.
	if voie == "devoreur":
		var dv: Dictionary = pacte.get("devoreur", {})
		var tranches := int(emprise(id) / 10.0)
		if tranches > 0:
			for st in ["attaque", "magie"]:
				mods.append([st, tranches * float(dv.get("par_tranche", 0.03)), "Dévoreur (Emprise %d)" % int(emprise(id))])
	# Faim maîtrisée (passif du Dévoreur) : la possession agit seule moins souvent.
	if speciaux.has("possede") and a_passif(id, "faim_sans_fin"):
		speciaux["possede"] = float(pacte.get("devoreur", {}).get("possede_chance", 5))
	if al == "neutre":
		var eq := regles("equilibre")
		speciaux["equilibre_moral"] = float(eq.get("reduction_moral", 0.1))
		# Double face (passif de l'Arpenteur) : une face de plus par combat.
		speciaux["equilibre_faces"] = float(eq.get("faces_par_combat", 1)) + (float(pacte.get("arpenteur", {}).get("faces_bonus", 1)) if a_passif(id, "equilibre_parfait") else 0.0)
		if dans_equilibre(id):
			for s in eq.get("mods", {}):
				mods.append([str(s), float(eq.mods[s]), "Équilibre (entre −%d et +%d)" % [int(eq.get("zone", 20)), int(eq.get("zone", 20))]])
	return {"mods": mods, "speciaux": speciaux}


# --- Marchands ---

## Alignement qui compte pour les marchands : celui du héros en tête de l'équipe.
static func alignement_chef() -> String:
	var eq: Array = Partie.equipe_active()
	return Partie.alignement(str(eq[0])) if not eq.is_empty() else "neutre"


static func marchand() -> Dictionary:
	return regles("marchands").get(alignement_chef(), {})
