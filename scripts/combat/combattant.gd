extends RefCounted
## Données d'un combattant (héros, créature ou ennemi) : stats de base,
## effets actifs (buffs / débuffs) et stats finales calculées.

## Stats en pourcentage : les effets s'y ajoutent en points (+10 = +10 points).
## Les autres stats sont multipliées : +0,30 = +30 %.
const STATS_PLATES := ["precision", "esquive", "critique", "degats_crit", "parade"]

const NOMS_STATS := {
	"pv_max": "PV", "attaque": "ATQ", "defense": "DÉF", "magie": "MAG", "resistance": "RÉS",
	"vitesse": "VIT", "precision": "Précision", "esquive": "Esquive", "critique": "Critique",
	"degats_crit": "Dégâts crit.", "parade": "Garde", "provoque": "Provocation", "volonte": "VOL",
	"protege": "Protégé", "renvoi": "Épines", "bouclier": "Bouclier",
	"sonne": "Sonné", "soins_recus": "Soins reçus",
	"marque": "Marque", "vol_vie": "Vol de vie", "communion": "Communion", "encaisse": "Citadelle",
	"invulnerable": "Intouchable", "fusion": "Fusion", "immunite": "Immunité",
	"riposte": "Riposte", "lien": "Lien vital", "absorbe": "Absorption", "banniere": "Bannière", "egide": "Égide", "bascule": "Bascule",
	"trace": "Imprégné", "sommeil": "Sommeil", "paralysie": "Paralysie", "confusion": "Confusion", "silence": "Silence", "aveugle": "Aveuglé",
}
const ORDRE_STATS := ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse",
	"precision", "esquive", "parade", "critique", "degats_crit", "volonte"]

## Moral (Règles du Pacte) : 100 au départ ; Ébranlé sous 50, Panique sous 25.
const MORAL_EBRANLE := 50.0
const MORAL_PANIQUE := 25.0
## Ébranlé : ATQ et MAG −10 %, Précision −10 points.
const MALUS_EBRANLE := 0.10
## Panique : chance de perdre son tour (une bête sauvage tente plutôt de fuir).
const CHANCE_PANIQUE := 30.0

## Identifiant dans donnees/combattants.json.
var id := ""
var nom := ""
var camp := "heros"  # "heros" ou "ennemis"
var role := ""  # tank, soin, degats, soutien
var elements: Array = ["neutre"]
var rangee := "avant"  # "avant" ou "arriere"
var couvert := false  # rangée arrière derrière une rangée avant debout (tenu à jour par l'arène)
var pv_max := 100
var pv := 100
var attaque := 10
var defense := 5
var magie := 5
var resistance := 5
var vitesse := 10
var precision := 95.0  # % de base pour toucher
var esquive := 5.0  # % retranché à la précision de l'attaquant
var critique := 5.0  # % de chance de coup critique
var parade := 0.0  # Garde : % de chance (40 au plus) de diviser un coup par deux
var degats_crit := 50.0  # % de dégâts en plus sur un critique
var volonte := 10  # protège le Moral : perte réelle = perte × 100 / (100 + VOL)
var competences: Array = []  # identifiants de compétences
var couleur := Color.WHITE
## Bonus de puissance par élément (affinité, forme) : {"feu": 0.10}.
var bonus_elements := {}
## Moral actuel (0 à 100) et jauge de tour (on joue à 1000).
var moral := 100.0
var jauge := 0.0
## Bête sauvage (capturable) et animal correspondant ; « enfui » = a quitté le combat.
var sauvage := false
## Bête sauvage déjà éveillée (« flore ») : elle le reste une fois apprivoisée.
var eveil := ""
var stade := 1  # créature : 1 Spécimen, 2 Éveil, 3 Forme (apparence en combat)
var animal := ""
var enfui := false
## Traits individuels (traits.json) et variante de pelage d'une bête : gardés quand on l'apprivoise.
var traits: Array = []
var variante := ""
## Créatures : niveau et héros lié.
var creature := false
var niveau := 1
var maitre := ""
## Élément gravé sur l'arme (artisanat) : les attaques physiques neutres le prennent.
var element_arme := ""
## Voie principale du héros, et effets de combat de ses passifs (donnees/voies.json › passifs › combat).
var voie := ""
var speciaux := {}
## Pouvoir de forme légendaire (donnees/animaux.json › legendaire › pouvoir), appliqué au début du combat.
var pouvoir := {}
## Pertes de Moral réduites (Présence du Héraut dans l'équipe) : 0,15 = −15 %.
var reduction_moral := 0.0
## Gardien (boss) : phases, repousse, invocations (voir combattants.json › mere_racine).
var gardien := {}
## Phase actuelle du gardien (index dans gardien.phases).
var phase := 0
## Silhouette 3D à dessiner faute de modèle : "arbre_gardien", "racine"… ("" = capsule).
var silhouette := ""
## Modèle 3D du catalogue (donnees/modeles.json) pour une bête ou un monstre ; sinon l'animal.
var modele := ""
## Combattant appelé en renfort pendant le combat (par un gardien).
var invocation := false
## Allié invité (Sorin, les gardiens libérés…) : il se bat dans le camp des héros, joué par le jeu.
var allie := false

## Effets actifs. Chaque effet : {id, nom, stat, valeur, tours, neuf, jusqu_au_tour}.
## « tours » = nombre d'actions du porteur pendant lesquelles l'effet reste actif.
var effets: Array = []
var noeud: Node3D = null  # visuel dans l'arène
var etiquette: Label3D = null


func vivant() -> bool:
	return pv > 0 and not enfui


func etat_moral() -> String:
	if moral < MORAL_PANIQUE:
		return "panique"
	if moral < MORAL_EBRANLE:
		return "ebranle"
	return "normal"


## Applique une perte de moral, réduite par la Volonté. Renvoie la perte réelle.
func perdre_moral(perte: float) -> float:
	# Cœur d'acier (Porte-Étendard) et Bannière : le Moral ne baisse pas.
	if float(speciaux.get("immunite_moral", 0.0)) > 0.0 or modificateur("banniere") > 0.0:
		return 0.0
	var reelle := perte * 100.0 / (100.0 + stat("volonte")) * (1.0 - reduction_moral)
	moral = clampf(moral - reelle, 0.0, 100.0)
	return reelle


func gagner_moral(gain: float) -> void:
	moral = clampf(moral + gain, 0.0, 100.0)


func element_principal() -> String:
	return elements[0]


func base(nom_stat: String) -> float:
	return float(get(nom_stat))


## Somme des modificateurs actifs sur une stat.
func modificateur(nom_stat: String) -> float:
	var total := 0.0
	for e in effets:
		if e.stat == nom_stat:
			total += e.valeur
	return total


## Valeur finale d'une stat, effets compris.
func stat(nom_stat: String) -> float:
	if nom_stat == "provoque":
		return modificateur("provoque")
	var b := base(nom_stat)
	var m := modificateur(nom_stat)
	var ebranle := moral < MORAL_EBRANLE
	if nom_stat in STATS_PLATES:
		if ebranle and nom_stat == "precision":
			m -= MALUS_EBRANLE * 100.0
		if nom_stat == "precision" and modificateur("aveugle") > 0.0:
			return (b + m) * 0.7  # Aveuglé : Précision −30 %
		return b + m
	if ebranle and nom_stat in ["attaque", "magie"]:
		m -= MALUS_EBRANLE
	return maxf(b * 0.1, b * (1.0 + m))


## Un effet est-il négatif ? Brûlure, poison, saignement et Sonné le sont malgré leur valeur.
static func negatif(e: Dictionary) -> bool:
	if e.stat in ["brulure", "sonne", "marque", "bascule", "trace", "sommeil", "paralysie", "confusion", "silence", "aveugle"]:
		return true
	if e.stat in ["regen", "bouclier", "protege", "renvoi", "provoque", "vol_vie", "communion", "encaisse", "invulnerable", "fusion", "immunite", "riposte", "lien", "absorbe", "banniere", "egide"]:
		return false
	return float(e.valeur) < 0.0


## Blessures graves en cours (identifiants de donnees/blessures.json), de la plus ancienne à la plus récente.
func blessures() -> Array:
	var liste: Array = []
	for e in effets:
		var b: String = str(e.get("blessure", ""))
		if b != "" and not b in liste:
			liste.append(b)
	return liste


func provoque() -> bool:
	return modificateur("provoque") > 0.0


## Pose un effet. Le même effet (même id) est rafraîchi au lieu de se cumuler.
func ajouter_effet(effet: Dictionary, pendant_son_tour: bool) -> void:
	# Immunité (Sanctuaire) : les effets négatifs ne prennent pas, sauf les blessures graves.
	if negatif(effet) and not effet.has("blessure") and modificateur("immunite") > 0.0:
		return
	var id: String = effet.get("id", effet.get("stat", ""))
	for e in effets:
		if e.id == id:
			effets.erase(e)
			break
	var copie := effet.duplicate()
	copie.id = id
	copie.neuf = pendant_son_tour
	# Un effet venu d'un mod sans durée (« tours ») ne doit pas faire planter le combat (audit C-5) :
	# il dure alors une action, comme le plus court des effets du jeu.
	if not copie.get("jusqu_au_tour", false):
		copie.tours = int(copie.get("tours", 1))
	effets.append(copie)


## Début du tour du porteur : retire les effets « jusqu'au prochain tour » (Défendre).
func debut_tour() -> void:
	effets = effets.filter(func(e): return not e.get("jusqu_au_tour", false))


## Fin du tour du porteur : décompte d'une action ; un effet posé pendant ce tour n'est pas décompté.
func fin_tour() -> void:
	for e in effets:
		if e.get("jusqu_au_tour", false):
			continue
		if e.neuf:
			e.neuf = false
		else:
			e.tours = int(e.get("tours", 1)) - 1
	effets = effets.filter(func(e): return e.get("jusqu_au_tour", false) or int(e.get("tours", 0)) > 0)


## Texte court d'un effet, ex. « ATQ +30 % (3) ».
static func texte_effet(e: Dictionary) -> String:
	var nom_stat: String = NOMS_STATS.get(e.stat, e.stat)
	var duree := "jusqu'à son tour" if e.get("jusqu_au_tour", false) else ("tout le combat" if int(e.tours) >= 99 else "%d t." % e.tours)
	if e.stat == "provoque":
		return "Provoque (%s)" % duree
	if e.stat == "nourri":
		return "Nourri : prochaine action +%d %%" % int(round(e.valeur * 100.0))
	if e.stat == "protege":
		return "Protégé (%s)" % duree
	if e.stat == "renvoi":
		return "Épines %d %% (%s)" % [int(round(e.valeur * 100.0)), duree]
	if e.stat == "sonne":
		return "Sonné : perd son prochain tour"
	if e.stat == "sommeil":
		return "Sommeil (%s) : ne joue pas, un coup le réveille" % duree
	if e.stat == "paralysie":
		return "Paralysie (%s) : 50 %% de chances de perdre son tour" % duree
	if e.stat == "confusion":
		return "Confusion (%s) : 40 %% de chances de frapper n'importe qui" % duree
	if e.stat == "silence":
		return "Silence (%s) : ni sort, ni soin, ni chant" % duree
	if e.stat == "aveugle":
		return "Aveuglé (%s) : Précision −30 %%" % duree
	if e.stat == "trace":
		return "%s (%s) : un second élément déclenchera une réaction" % ["Mouillé" if str(e.get("element", "")) == "eau" else "Imprégné de %s" % str(e.get("nom_element", "")), duree]
	if e.stat == "brulure":
		var quoi := "Saignement" if e.get("saignement", false) else ("Poison" if e.get("id", "") == "poison" else "Brûlure")
		return "%s %d %% PV/tour (%s)" % [quoi, int(round(e.valeur * 100.0)), duree]
	if e.stat == "regen":
		return "Régénération %d %% PV/tour (%s)" % [int(round(e.valeur * 100.0)), duree]
	if e.stat == "bouclier":
		return "Bouclier %d PV (%s)" % [int(e.valeur), duree]
	if e.stat == "marque":
		return "Marque %s : +%d %% de dégâts de cet élément (%s)" % [str(e.get("nom_element", e.get("element", ""))), int(round(e.valeur * 100.0)), duree]
	if e.stat == "invulnerable":
		return "Intouchable : aucun dégât (%s)" % duree
	if e.stat == "immunite":
		return "Immunité aux effets négatifs (%s)" % duree
	if e.stat == "absorbe":
		return "Absorbe l'élément %s en soin (%s)" % [str(e.get("nom_element", e.get("element", ""))), duree]
	if e.stat == "banniere":
		return "Bannière : Moral +%d par tour, pas de perte de Moral (%s)" % [int(e.valeur), duree]
	if e.stat == "egide":
		return "Égide : ne tombe pas sous 1 PV (%s)" % duree
	if e.stat == "bascule":
		return "Bascule : faiblesses et résistances inversées (%s)" % duree
	if e.stat == "riposte":
		return "Riposte P %d sur chaque coup de mêlée reçu (%s)" % [int(round(e.valeur * 10)), duree]
	if e.stat == "fusion":
		return "Fusion %s (%s)" % [str(e.get("nom", "")), duree]
	if e.stat in ["vol_vie", "communion", "encaisse"]:
		return "%s %d %% (%s)" % [nom_stat, int(round(e.valeur * 100.0)), duree]
	if e.stat in STATS_PLATES:
		return "%s %+d pts (%s)" % [nom_stat, int(e.valeur), duree]
	return "%s %+d %% (%s)" % [nom_stat, int(round(e.valeur * 100.0)), duree]


static func creer(donnees: Dictionary) -> RefCounted:
	var c = load("res://scripts/combat/combattant.gd").new()
	for cle in donnees:
		if cle.begins_with("_") or not cle in c:
			continue
		var v = donnees[cle]
		match typeof(c.get(cle)):
			TYPE_INT:
				v = int(v)
			TYPE_FLOAT:
				v = float(v)
		c.set(cle, v)
	c.pv = c.pv_max
	return c
