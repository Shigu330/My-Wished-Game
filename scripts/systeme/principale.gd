extends RefCounted
## Fil principal (SUIVI P-72, donnees/quete_principale.json) : des étapes dans l'ordre, qui font découvrir
## les contenus sans tenir la main. Ni marqueur ni flèche : l'étape en cours est notée en tête du journal,
## des PNJ en parlent (indices), et elle se valide toute seule quand sa condition est remplie.
## État : Partie.drapeaux["principale"] = nombre d'étapes faites ; « principale_dates » garde l'ordre.

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")


static func etapes() -> Array:
	return Donnees.valeur("quete_principale", "etapes", [])


static func nb_faites() -> int:
	return int(Partie.drapeaux.get("principale", 0))


## L'étape en cours, ou {} quand tout est fait.
static func courante() -> Dictionary:
	var l := etapes()
	var i := nb_faites()
	return l[i] if i < l.size() else {}


static func faites() -> Array:
	return etapes().slice(0, nb_faites())


## La condition d'une étape est-elle remplie ?
static func remplie(e: Dictionary) -> bool:
	var c: Dictionary = e.get("condition", {})
	var V = load("res://scripts/systeme/voies.gd")
	match str(c.get("type", "")):
		"capture":
			var n := 0
			for a in Partie.bestiaire:
				n += int((Partie.bestiaire[a] as Dictionary).get("captures", 0))
			return n >= int(c.get("au_moins", 1))
		"besace":
			# Une besace réglée à la main (la besace par défaut ne compte pas : il faut l'avoir ouverte).
			for h in Partie.equipe_active():
				var eh: Dictionary = Partie.etat_heros(str(h))
				if eh.has("besace") and not (eh.besace as Array).is_empty():
					return true
			return false
		"rangee":
			for h in Partie.equipe_active():
				if Partie.etat_heros(str(h)).has("rangee"):
					return true
			return false
		"forge":
			for o in Partie.artisanat:
				if int((Partie.artisanat[o] as Dictionary).get("forge", 0)) >= int(c.get("au_moins", 1)):
					return true
			return false
		"drapeau":
			if c.has("valeur"):
				return Partie.drapeaux.get(str(c.cle)) == c.valeur
			return bool(Partie.drapeaux.get(str(c.cle), false))
		"gardien":
			var i := int(c.get("etage", 1)) - 1
			return i >= 0 and i < Partie.SORTS_GARDIENS.size() and str(Partie.drapeaux.get(Partie.SORTS_GARDIENS[i], "")) != ""
		"secondaire":
			for h in Partie.equipe_active():
				if not (V.etat(str(h)).get("secondaires", []) as Array).is_empty():
					return true
			return false
		"reserve":
			return Partie.reserve.size() >= int(c.get("au_moins", 1))
	return false


## Valide l'étape en cours (et les suivantes déjà remplies). Rend les titres des étapes validées.
## Avec « arbre », une notification (qui ne bloque pas) annonce chaque étape faite et la suivante.
static func avancer(arbre: SceneTree = null) -> Array:
	var validees: Array = []
	if not Partie.drapeaux.get("pacte_fait", false):
		return validees
	var l := etapes()
	while nb_faites() < l.size() and remplie(l[nb_faites()]):
		var e: Dictionary = l[nb_faites()]
		validees.append(str(e.get("titre", e.get("id", ""))))
		var dates: Dictionary = Partie.drapeaux.get("principale_dates", {})
		dates[str(e.get("id", ""))] = int(Time.get_unix_time_from_system())
		Partie.drapeaux["principale_dates"] = dates
		Partie.drapeaux["principale"] = nb_faites() + 1
	if arbre and not validees.is_empty():
		var suite := courante()
		load("res://scripts/interface/hud.gd").notifier(arbre, "Fil principal : %s" % ", ".join(validees),
			("Ensuite, au journal : %s." % suite.get("titre", "")) if not suite.is_empty() else "Le fil principal est au bout.")
	return validees


## Ce qu'un PNJ dit de l'étape en cours (début de son nom, avant la virgule), ou [].
static func indice(nom_pnj: String) -> Array:
	var e := courante()
	if e.is_empty() or not Partie.drapeaux.get("pacte_fait", false):
		return []
	var court := nom_pnj.get_slice(",", 0).strip_edges()
	return (e.get("indices", {}) as Dictionary).get(court, [])
