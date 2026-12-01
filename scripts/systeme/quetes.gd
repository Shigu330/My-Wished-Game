extends RefCounted
## Quêtes courtes (donnees/quetes.json). Pas de flèche : le donneur dit ce qu'il veut, le journal
## (menu Équipe, onglet Journal) note ce qu'on a entendu, et une marque au-dessus de lui dit seulement
## qu'il a quelque chose (marque(), SUIVI P-78).
## État d'une quête : Partie.drapeaux["quete_<id>"] = "" | "en_cours" | "finie".
## Usage, dans l'action d'un PNJ : await Quetes.parler(self, "baies_pernelle", "Pernelle, marchande")

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const Hud := preload("res://scripts/interface/hud.gd")


static func quete(id: String) -> Dictionary:
	return Donnees.entree("quetes", "quetes", id)


static func etat(id: String) -> String:
	return str(Partie.drapeaux.get("quete_" + id, ""))


static func finie(id: String) -> bool:
	return etat(id) == "finie"


## Quêtes commencées, les plus récentes d'abord : [{id, nom, etat, texte}].
static func journal() -> Array:
	var liste: Array = []
	for id in Donnees.table("quetes", "quetes"):
		var e := etat(str(id))
		if e == "":
			continue
		var q := quete(str(id))
		liste.append({"id": id, "nom": q.get("nom", id), "etat": e, "texte": q.get("journal", {}).get(e, ""),
			"ordre": int(Partie.drapeaux.get("quete_ordre_" + str(id), 0))})
	liste.sort_custom(func(a, b):
		if (a.etat == "finie") != (b.etat == "finie"):
			return a.etat != "finie"
		return a.ordre > b.ordre)
	return liste


## La marque au-dessus d'un PNJ (début de son nom, avant la virgule) : « rendre » (il attend ce qu'on a),
## « prendre » (un service à demander), « en_cours » (il attend encore), « fil » (il a un mot sur l'étape
## en cours du fil principal) ou "" (rien). On montre qui, jamais où aller.
static func marque(nom_pnj: String) -> String:
	var court := nom_pnj.get_slice(",", 0).strip_edges()
	if court == "":
		return ""
	var prio := {"": 0, "en_cours": 1, "prendre": 2, "rendre": 3}
	var m := ""
	for id in Donnees.table("quetes", "quetes"):
		var q := quete(str(id))
		if str(q.get("donneur", "")).get_slice(",", 0).strip_edges() != court or _muet(q):
			continue
		var ici := ""
		match etat(str(id)):
			"":
				# Une quête confiée par quelqu'un d'autre (debut vide) ne se prend pas chez lui.
				if not (q.get("debut", []) as Array).is_empty() and (not q.has("suite_de") or finie(str(q.suite_de))):
					ici = "prendre"
			"en_cours":
				ici = "rendre" if (q.get("objectif", {}) as Dictionary).has("objet") and objectif_rempli(str(id)) else "en_cours"
		if int(prio[ici]) > int(prio[m]):
			m = ici
	if m == "" and not load("res://scripts/systeme/principale.gd").indice(nom_pnj).is_empty():
		m = "fil"
	return m


## Le style d'une marque : {signe, couleur, texte} (donnees/quetes.json › marques).
static func style_marque(m: String) -> Dictionary:
	return (Donnees.valeur("quetes", "marques", {}) as Dictionary).get(m, {})


## Un drapeau de « sauf » fait taire le donneur (il refuse de parler de sa quête).
static func _muet(q: Dictionary) -> bool:
	var sauf: Dictionary = q.get("sauf", {})
	for cle in sauf:
		var v := str(Partie.drapeaux.get(str(cle), ""))
		if (str(sauf[cle]) == "*" and v != "") or (v != "" and v == str(sauf[cle])):
			return true
	return false


static func objectif_rempli(id: String) -> bool:
	var o: Dictionary = quete(id).get("objectif", {})
	if o.has("objet"):
		return int(Partie.inventaire.get(str(o.objet), 0)) >= int(o.get("nombre", 1))
	return false


## Le donneur parle : début, rappel, fin (récompense) ou après, selon l'état de la quête.
static func parler(zone: Node, id: String, nom_pnj: String) -> void:
	var q := quete(id)
	var boite = zone.get_tree().get_first_node_in_group("boite_dialogue")
	if q.is_empty() or boite == null:
		return
	match etat(id):
		"":
			Partie.drapeaux["quete_" + id] = "en_cours"
			Partie.drapeaux["quete_ordre_" + id] = Time.get_unix_time_from_system()
			Journal.info("Quête commencée : %s." % q.get("nom", id))
			await _dire(boite, nom_pnj, q.get("debut", []))
			Hud.notifier(zone.get_tree(), "Noté dans le journal : %s" % q.get("nom", id))
		"en_cours":
			var o: Dictionary = q.get("objectif", {})
			if o.has("question"):
				await _dire(boite, nom_pnj, q.get("rappel", []))
				var opts: Array = o.get("reponses", []).map(func(r): return {"texte": str(r), "detail": ""})
				var i := await BoiteChoix.demander(zone, q.get("nom", ""), str(o.question), opts)
				if i == int(o.get("bonne", -1)):
					await _finir(zone, boite, id, nom_pnj)
				else:
					await _dire(boite, nom_pnj, q.get("faux", ["Non… recompte."]))
			elif objectif_rempli(id):
				Partie.ajouter_objet(str(o.objet), -int(o.get("nombre", 1)))
				await _finir(zone, boite, id, nom_pnj)
			else:
				await _dire(boite, nom_pnj, q.get("rappel", []))
		_:
			await _dire(boite, nom_pnj, q.get("apres", []))


static func _finir(_zone: Node, boite, id: String, nom_pnj: String) -> void:
	var q := quete(id)
	Partie.drapeaux["quete_" + id] = "finie"
	var r: Dictionary = q.get("recompense", {})
	var gains: PackedStringArray = []
	if int(r.get("eclats", 0)) > 0:
		Partie.ajouter_argent(int(r.eclats))
		gains.append("%d Éclats" % int(r.eclats))
	for o in r.get("objets", {}):
		var n := int(r.objets[o])
		Partie.ajouter_objet(str(o), n)
		gains.append("%s × %d" % [nom_objet(str(o)), n])
	Journal.info("Quête finie : %s (%s)." % [q.get("nom", id), ", ".join(gains)])
	var fin: Array = q.get("fin", []).duplicate()
	if not gains.is_empty():
		fin.append("Reçu : %s." % ", ".join(gains))
	await _dire(boite, nom_pnj, fin)


static func _dire(boite, nom: String, lignes: Array, en_plus: Array = []) -> void:
	var l := PackedStringArray(lignes + en_plus)
	if l.is_empty():
		return
	boite.ouvrir(nom, l)
	await boite.termine


static func nom_objet(id: String) -> String:
	return str(Donnees.entree("objets", "objets", id).get("nom", id))


## Un objet à ramasser dans le monde (baie, hache…). Ramassé une seule fois (drapeau).
## Une notification en bas de l'écran, qui ne bloque pas : on continue de marcher.
static func ramasser(zone: Node, id_lieu: String, objet: String, nombre := 1, texte := "") -> void:
	Partie.drapeaux["ramasse_" + id_lieu] = true
	Partie.ajouter_objet(objet, nombre)
	if zone.get_tree().get_first_node_in_group("hud") == null:
		# Pas de HUD (scène à part) : l'ancienne boîte de dialogue.
		var boite = zone.get_tree().get_first_node_in_group("boite_dialogue")
		if boite:
			var l := PackedStringArray([texte]) if texte != "" else PackedStringArray()
			l.append("Reçu : %s × %d." % [nom_objet(objet), nombre])
			boite.ouvrir(nom_objet(objet), l)
			await boite.termine
		return
	Hud.notifier(zone.get_tree(), "Reçu : %s × %d" % [nom_objet(objet), nombre], texte)


static func ramasse(id_lieu: String) -> bool:
	return bool(Partie.drapeaux.get("ramasse_" + id_lieu, false))
