extends "res://scripts/combat/arene_visuels.gd"
## Arène de combat, couche gardiens : coups chargés, phases, repousse et renforts, alignement en combat.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).
## Ce fichier ne se charge pas seul : la scène et les tests chargent arene.gd.

# --- Talons (appels vers une couche du dessus) ---

## Talon : la vraie fonction est dans arene_regles.gd (couche du dessus).
func _executer(acteur, id: String, cible, puissance_mult := 1.0, suffixe := "écho") -> void:
	pass

## Talon : la vraie fonction est dans arene_regles.gd (couche du dessus).
func _fin_fusion(id_heros: String) -> void:
	pass

## Talon : la vraie fonction est dans arene.gd (couche du dessus).
func _experience() -> void:
	pass


# --- Coups chargés des gardiens (donnees/ia.json › charge) ---
# Le gardien passe un tour à charger son coup le plus fort, annoncé avec ses chiffres.
# Au tour suivant, il frappe toute l'équipe (puissance × mult), sauf si des dégâts
# de l'élément affiché ont brisé la charge entre-temps : il est alors sonné.

## Gère la charge au tour du gardien. Renvoie true si le tour est pris par la charge.
func _charge_gardien(c) -> bool:
	var reg := IA.reglage_charge(c)
	if reg.is_empty():
		return false
	if c.has_meta("charge"):
		await _dechainer(c)
		return true
	var n := int(c.get_meta("tours_sans_charge", 0)) + 1
	c.set_meta("tours_sans_charge", n)
	var seuil := int(reg.get("premier", 3)) if not c.has_meta("deja_charge") else int(reg.get("tous_les", 4))
	if n < seuil:
		return false
	var id := _coup_le_plus_fort(c)
	if id == "":
		return false
	var part := float(reg.get("part_solo", reg.get("part", 0.1))) if _nb_heros() <= 1 else float(reg.get("part", 0.1))
	var ch := {"id": id, "mult": float(reg.get("mult", 1.6)), "element": str(reg.get("element", "")),
		"seuil": maxi(1, int(round(c.pv_max * part))), "cumul": 0}
	c.set_meta("charge", ch)
	# Visible partout où s'affichent les effets : icône à la couleur de l'élément, chiffre = dégâts qui manquent pour la briser.
	c.ajouter_effet({"id": "charge", "stat": "charge", "valeur": 0.0, "tours": 3, "cumul": 0, "seuil": int(ch.seuil), "element": str(ch.element),
		"nom_element": Elements.nom(str(ch.element)) if str(ch.element) != "" else ""}, false)
	c.set_meta("deja_charge", true)
	c.set_meta("tours_sans_charge", 0)
	var comp: Dictionary = _comp_de(c, id)
	var el := str(ch.element)
	_ecrire("[color=#%s][b]%s charge %s[/b] (puissance ×%s, toute l'équipe, à son prochain tour).[/color]" % [C_ENNEMI.to_html(false), c.nom, comp.get("nom", id), str(ch.mult).replace(".", ",")])
	if el != "":
		_ecrire("[color=#%s]Pour briser la charge : %d dégâts %s avant son tour.[/color]" % [Elements.couleur(el).to_html(false), int(ch.seuil), Elements.nom(el)])
	var annonce := str(regles_gardien(c).get("annonce_charge", ""))
	if annonce != "":
		_ecrire("[color=#%s][b]%s[/b][/color]" % [C_OR.to_html(false), annonce])
	_bulle(c, "Charge !" if annonce == "" else "Piqué au prochain tour !", C_ENNEMI, 1.2)
	_secouer(c)
	_maj_interface()
	await _attendre(1.2)
	return true


func _coup_le_plus_fort(c) -> String:
	var meilleur := ""
	var p_max := -1.0
	for id in c.competences:
		var comp: Dictionary = COMPETENCES.get(id, {})
		if comp.get("type", "") != "degats" or _silence_bloque(c, id):
			continue
		var p := float(comp.get("puissance", 0.0))
		if p > p_max:
			p_max = p
			meilleur = str(id)
	return meilleur


func _dechainer(c) -> void:
	var ch: Dictionary = c.get_meta("charge")
	c.remove_meta("charge")
	c.effets = c.effets.filter(func(e): return str(e.get("id", "")) != "charge")
	var comp: Dictionary = _comp_de(c, str(ch.id))
	_ecrire("[color=#%s][b]%s déchaîne %s ![/b][/color]" % [C_ENNEMI.to_html(false), c.nom, comp.get("nom", ch.id)])
	_secouer(c)
	historique.append({"acteur": combattants.find(c), "competence": str(ch.id), "cible": -1, "charge": true})
	var camp := "ennemis" if c.camp == "heros" else "heros"
	# P-151 : le coup chargé frappe toute l'équipe si sa portée le dit (ia.json › charge › toute_equipe, vrai par défaut :
	# c'est ce que l'annonce promet) ; sinon il garde la portée de sa compétence. La règle du gardien passe avant
	# (le Molosse ne frappe qu'une rangée : l'avant enchaîné, l'arrière d'abord une fois libre).
	var visees: Array = combattants.filter(func(y): return y.camp == camp and y.vivant())
	var rang_vise := str(regles_gardien(c).get("cible_rangee", regles_gardien(c).get("cible_priorite", "avant")))
	var repere = null
	for y in visees:
		if y.rangee == rang_vise:
			repere = y
			break
	if not IA.reglage_charge(c).get("toute_equipe", true) or regles_gardien(c).get("zone_une_rangee", false):
		visees = zone_permise(c, comp, visees, repere if repere != null else (visees[0] if not visees.is_empty() else null))
	for x in visees:
		if x.vivant() and c.vivant():
			await _executer(c, str(ch.id), x, float(ch.mult), "chargé")


## Dégâts reçus pendant une charge : ceux de l'élément affiché la brisent.
func _suivre_charge(cible, comp: Dictionary, montant: int) -> void:
	if not cible.has_meta("charge") or montant <= 0:
		return
	var ch: Dictionary = cible.get_meta("charge")
	if str(ch.element) == "" or str(comp.get("element", "")) != str(ch.element):
		return
	ch.cumul = int(ch.cumul) + montant
	for e in cible.effets:
		if str(e.get("id", "")) == "charge":
			e.cumul = mini(int(ch.cumul), int(ch.seuil))
	if int(ch.cumul) >= int(ch.seuil):
		cible.remove_meta("charge")
		cible.effets = cible.effets.filter(func(e): return str(e.get("id", "")) != "charge")
		cible.ajouter_effet({"id": "charge_brisee", "stat": "sonne", "valeur": -1.0, "tours": 1}, false)
		_echo_charges += 1
		_bulle(cible, "Charge brisée !", C_OR, 1.4)
		if not Partie.simulation:
			Partie.Plateforme.debloquer_succes("charge_brisee")
		_ecrire("[color=#%s][b]La charge de %s est brisée ![/b] Sonné, il perd son prochain tour.[/color]" % [C_OR.to_html(false), cible.nom])
		Sons.jouer("critique")


func _verifier_fin() -> void:
	if _fini:
		return
	var heros_debout := combattants.any(func(c): return c.camp == "heros" and c.vivant())
	var ennemis_debout := combattants.any(func(c): return c.camp == "ennemis" and c.vivant())
	if not ennemis_debout:
		_fin_combat(true)
	elif not heros_debout:
		_fin_combat(false)


func _fin_combat(victoire: bool) -> void:
	_fini = true
	for id in _fusions.keys():
		_fin_fusion(str(id))
	_pacte_de_sang()
	if victoire:
		_garder_pv()
	var fin_echo := _resultat_echo(victoire)
	var fin_fosse := _resultat_fosse(victoire)
	var fin_defis := _defis_maitrise(victoire)
	if Partie.simulation:
		return
	Sons.musique("victoire" if victoire else "defaite")
	_vider_menu()
	_anneau_actif.visible = false
	if victoire and combattants.any(func(x): return not x.gardien.is_empty()):
		Partie.Plateforme.debloquer_succes("gardienne_vaincue")
	if victoire and combattants.any(func(x): return str(x.id).get_slice("#", 0) == "champion_fosse"):
		Partie.Plateforme.debloquer_succes("champion_fosse")
	if victoire and combattants.any(func(x): return str(x.id).get_slice("#", 0) == "coeur_des_racines"):
		Partie.drapeaux["titre_racines"] = true
		Partie.Plateforme.debloquer_succes("coeur_des_racines")
	_banniere.text = "Victoire" if victoire else "Défaite"
	_banniere.add_theme_color_override("font_color", C_OR if victoire else C_ENNEMI)
	_banniere.visible = true
	_banniere.modulate.a = 0.0
	create_tween().tween_property(_banniere, "modulate:a", 1.0, 0.4)
	_ecrire("Le groupe l'emporte." if victoire else "Le groupe se replie au dernier refuge.")
	for t in [fin_echo, fin_fosse] + fin_defis:
		if t != "":
			_ecrire(t)
	await _attendre(1.5)
	if victoire:
		await _experience()
	else:
		await _attendre(1.0)
	await _alignement_fin()
	if Partie.exigeant and not await _exigeant_fin(victoire):
		Partie.rompre_pacte(get_tree())
		return
	Partie.terminer_combat(get_tree(), victoire)


## Victoire immédiate (Metaphor, DQ) : contre des ennemis ordinaires tous à 3 rangs ou plus sous
## l'équipe, le combat se règle d'un coup. L'XP reste réduite par l'écart : un gain de temps, rien de plus.
## Vaut aussi pour les bêtes sauvages ordinaires (faune, groupes « sauvage ») : bien trop faibles, elles fuient.
## Jamais contre un gardien, un boss, un combat d'histoire (« unique »), un rôdeur, une élite (eveille_…),
## une bête de chasse ou une bête rare. Réglage « passer_combats_gagnes » (Options) pour tout combattre.
func _victoire_immediate() -> bool:
	if Partie.simulation or not bool(Options.valeur("passer_combats_gagnes", true)):
		return false
	if combat_special(Partie.combat_groupe, Partie.combat_ennemi):
		return false
	var groupe := Donnees.entree("groupes", "groupes", Partie.combat_groupe)
	var ennemis := combattants.filter(func(x): return x.camp == "ennemis")
	if ennemis.is_empty() or ennemis.any(func(x): return not x.gardien.is_empty()):
		return false
	var par_rang := maxi(1, int(Rencontres.regles().get("niveaux_par_rang", 3)))
	var rangs := int(Rencontres.regles().get("victoire_immediate_rangs", 3))
	var niv_eq := _niveau_equipe()
	if ennemis.any(func(x): return int(x.niveau) > niv_eq - rangs * par_rang):
		return false
	for x in ennemis:
		x.pv = 0
		if x.noeud:
			x.noeud.visible = false
	var fuite := "les bêtes s'enfuient" if ennemis.all(func(x): return x.sauvage) else "les ennemis n'osent pas se battre"
	_ecrire("[color=#%s]Bien plus faibles que vous, %s : victoire immédiate.[/color]" % [C_OR.to_html(false), fuite])
	Journal.info("Victoire immédiate : %s (équipe niveau %d)." % [groupe.get("nom", "?"), niv_eq])
	_maj_interface()
	_fin_combat(true)
	return true


## Combat spécial : gardien, boss, combat d'histoire, rôdeur, élite, bête de chasse, bête rare ou légendaire.
## Jamais passé d'avance (victoire immédiate).
static func combat_special(id_groupe: String, id_ennemi: String) -> bool:
	var g := Donnees.entree("groupes", "groupes", id_groupe)
	if g.get("boss", false) or g.get("unique", false) or g.get("trophee", false) or g.get("rodeur", false):
		return true
	return id_groupe.begins_with("eveille_") or id_groupe.begins_with("legendaire_") or id_groupe.begins_with("rare_") or id_groupe.begins_with("rodeur_") \
		or id_ennemi.begins_with("rare_") or id_ennemi.begins_with("chasse_") or id_ennemi.begins_with("elite_")


## Combat automatique interdit (P-86) : contre un combat spécial ou dès qu'un gardien est en face.
## Les outils de test qui forcent _auto directement ne passent pas par ici.
func auto_interdit() -> bool:
	if Partie.simulation:
		return false
	if combat_special(Partie.combat_groupe, Partie.combat_ennemi):
		return true
	return combattants.any(func(x): return x.camp == "ennemis" and not x.gardien.is_empty())


func _auto_interdit_ici() -> bool:
	return auto_interdit()


## Écho d'un gardien : la condition est-elle tenue ? Oui : Relique d'Écho (une seule fois) et succès.
## Renvoie la ligne à écrire au journal ("" hors Écho).
func _resultat_echo(victoire: bool) -> String:
	if _echo.is_empty() or not victoire:
		return ""
	var cond: Dictionary = _echo.get("condition", {})
	var ok := echo_tenu(cond)
	var g := str(_echo.get("gardien", ""))
	if not ok:
		Journal.info("Écho %s : condition rompue (%s)." % [g, cond.get("type", "")])
		return "[color=#%s]Condition rompue : l'Écho se dissipe sans rien laisser. Il reviendra.[/color]" % C_GRIS.to_html(false)
	var deja := str(Partie.drapeaux.get("echo_" + g, "")) == "apaise"
	Partie.drapeaux["echo_" + g] = "apaise"
	var rel := str(_echo.get("relique", ""))
	Journal.info("Écho %s apaisé (%s)." % [g, cond.get("type", "")])
	var n := 0
	for k in Donnees.table("groupes", "groupes"):
		var e: Dictionary = Donnees.entree("groupes", "groupes", str(k)).get("echo", {})
		if not e.is_empty() and str(Partie.drapeaux.get("echo_" + str(e.get("gardien", "")), "")) == "apaise":
			n += 1
	if n >= 7 and not Partie.simulation:
		Partie.Plateforme.debloquer_succes("echos_apaises")
	if deja or rel == "" or Partie.simulation:
		return "[color=#%s]Condition tenue. L'Écho s'apaise.[/color]" % C_OR.to_html(false)
	Partie.ajouter_objet(rel, 1)
	return "[color=#%s]Condition tenue. L'Écho s'apaise et laisse une Relique d'Écho : %s.[/color]" % [C_OR.to_html(false), Donnees.entree("objets", "objets", rel).get("nom", rel)]


## Condition d'un Écho (groupes.json › echo › condition) d'après ce que le combat a compté.
func echo_tenu(cond: Dictionary) -> bool:
	match str(cond.get("type", "")):
		"sans_objet":
			return _echo_objets == 0
		"sans_soin":
			return _echo_soins == 0
		"sans_ko":
			return not _echo_ko
		"tours_max":
			# Tours joués par l'Écho lui-même (pas ceux de l'équipe : le compte ne dépend pas de sa taille).
			return _echo_tours <= int(cond.get("valeur", 99))
		"briser_charge":
			return _echo_charges >= int(cond.get("valeur", 1))
	return true


## Défis de Maîtrise : suivi par combattant (coups, soins, dégâts reçus, chutes, charges brisées).
func _suivi_de(c) -> Dictionary:
	var id := str(c.id)
	if not _suivi.has(id):
		_suivi[id] = {"coup_pct": 0.0, "soins": 0, "recu": 0, "tombe": false, "charges": 0, "coup_final": false}
	return _suivi[id]


func _suivre_coup(acteur, cible, montant: int, charge_brisee: bool) -> void:
	var a := _suivi_de(acteur)
	if not cible.gardien.is_empty():
		a.coup_pct = maxf(float(a.coup_pct), 100.0 * montant / maxf(1.0, float(cible.pv_max)))
		if not cible.vivant():
			a.coup_final = true
	if charge_brisee:
		a.charges += 1
	if cible.camp == "heros":
		var b := _suivi_de(cible)
		b.recu += montant
		if not cible.vivant():
			b.tombe = true


## Une condition de défi (defis.json) tenue par ce combattant ? Jugée à la victoire contre un gardien.
func defi_tenu(c, cond: Dictionary) -> bool:
	var s := _suivi_de(c)
	var allies := combattants.filter(func(x): return x.camp == "heros" and not x.invocation)
	match str(cond.get("type", "")):
		"coup":
			return float(s.coup_pct) >= float(cond.get("valeur", 100))
		"coup_final":
			return bool(s.coup_final)
		"soins":
			var pv_eq := 0
			for x in allies:
				pv_eq += int(x.pv_max)
			return 100.0 * int(s.soins) / maxf(1.0, pv_eq) >= float(cond.get("valeur", 100))
		"encaisse":
			var total := 0
			for x in allies:
				total += int(_suivi_de(x).recu)
			return total > 0 and not s.tombe and c.vivant() and 100.0 * int(s.recu) / total >= float(cond.get("valeur", 100))
		"debout":
			return not s.tombe and c.vivant()
		"equipe_debout":
			return not _echo_ko and allies.all(func(x): return x.vivant())
		"sans_objet":
			return _echo_objets == 0
		"charge":
			return int(s.charges) >= int(cond.get("valeur", 1))
		"tours_max":
			return _echo_tours <= int(cond.get("valeur", 99))
	return false


## Juge les défis de Maîtrise des héros à la victoire contre un gardien. Récompense : un titre (Voies.etat › titres).
## Renvoie les lignes à écrire au journal de combat.
func _defis_maitrise(victoire: bool) -> Array:
	var lignes: Array = []
	if not victoire or not combattants.any(func(x): return x.camp == "ennemis" and not x.gardien.is_empty()):
		return lignes
	var defis := Donnees.table("defis", "defis")
	for c in combattants:
		if c.camp != "heros" or c.creature or c.invocation or str(c.voie) == "":
			continue
		for k in defis:
			var d: Dictionary = defis[k]
			if str(d.get("voie", "")) != str(c.voie):
				continue
			var conds: Array = d.get("conditions", [])
			if conds.is_empty() or not conds.all(func(cond): return defi_tenu(c, cond)):
				continue
			if Partie.simulation:
				lignes.append(str(k))
				continue
			var e := Voies.etat(str(c.id))
			var titres: Array = e.get("titres", [])
			if str(k) in titres:
				continue
			titres.append(str(k))
			e["titres"] = titres
			Journal.info("Défi de Maîtrise : %s gagne le titre « %s »." % [c.nom, d.get("titre", k)])
			lignes.append("[color=#%s]Défi de Maîtrise tenu : %s gagne le titre « %s ».[/color]" % [C_OR.to_html(false), c.nom, d.get("titre", k)])
	return lignes


## Fosse sans fond : une victoire passe à la manche suivante (record gardé), une défaite remet à zéro.
func _resultat_fosse(victoire: bool) -> String:
	if not Donnees.entree("groupes", "groupes", Partie.combat_groupe).get("fosse_sans_fond", false):
		return ""
	if not victoire:
		Partie.drapeaux["fosse_sf_manche"] = 0
		return ""
	var m := int(Partie.drapeaux.get("fosse_sf_manche", 0)) + 1
	Partie.drapeaux["fosse_sf_manche"] = m
	var record := maxi(m, int(Partie.drapeaux.get("fosse_sf_record", 0)))
	Partie.drapeaux["fosse_sf_record"] = record
	if m >= int(Rencontres.regles().get("fosse_sans_fond", {}).get("succes", 10)) and not Partie.simulation:
		Partie.Plateforme.debloquer_succes("fosse_sans_fond")
	return "[color=#%s]Manche %d gagnée (record : %d). La suivante t'attend, sans repos.[/color]" % [C_OR.to_html(false), m, record]


## Contrainte du Pacte « Pacte de sang » : une bête apprivoisée à terre en fin de combat est perdue.
## La créature du Pacte de chaque héros n'est jamais perdue : elle reprend sa place si elle était dans les portées.
func _pacte_de_sang() -> void:
	if not Partie.contrainte("pacte_de_sang") or Partie.simulation:
		return
	for c in combattants:
		if not c.creature or c.camp != "heros" or c.allie or c.vivant() or c.enfui:
			continue
		var etat := Partie.creature(str(c.maitre))
		if not bool(etat.get("apprivoisee", false)):
			continue
		var remplacante := {}
		for i in Partie.portees.size():
			if not bool(Partie.portees[i].get("apprivoisee", false)):
				remplacante = Partie.portees[i]
				Partie.portees.remove_at(i)
				break
		Partie.etat_heros(str(c.maitre)).creature = remplacante
		_ecrire("[color=#%s][b]Pacte de sang :[/b] %s est perdu.[/color]" % [C_ENNEMI.to_html(false), c.nom])


## Mode Exigeant : un héros à terre meurt pour de bon, sauf si un point de Destin le retient.
## Une défaite coûte un point de Destin ; sans Destin, le Pacte est rompu (renvoie false).
func _exigeant_fin(victoire: bool) -> bool:
	var lignes: PackedStringArray = []
	var gardien := combattants.any(func(x): return not x.gardien.is_empty())
	if victoire and gardien and Partie.destin < Partie.DESTIN_MAX:
		Partie.destin += 1
		lignes.append(Icones.bb("destin", 18, C_OR) + "[color=#%s]Un gardien de moins : +1 point de Destin (%d).[/color]" % [C_OR.to_html(false), Partie.destin])
	if victoire:
		for c in combattants:
			if c.camp != "heros" or c.creature or c.allie or c.invocation or c.vivant():
				continue
			if Partie.destin > 0:
				Partie.destin -= 1
				Partie.pv_manquants[c.id] = c.pv_max - 1
				lignes.append(Icones.bb("destin", 18, C_OR) + "[color=#%s]Le Destin retient %s au bord du gouffre (Destin restant : %d).[/color]" % [C_OR.to_html(false), c.nom, Partie.destin])
			else:
				Partie.mourir(str(c.id))
				lignes.append(Icones.bb("mort", 18, C_ENNEMI) + "[color=#%s][b]%s est mort.[/b] Il n'y a plus de Destin pour le retenir.[/color]" % [C_ENNEMI.to_html(false), c.nom])
		if Partie.equipe.is_empty():
			victoire = false
		else:
			if not lignes.is_empty():
				await _annonce_exigeant(lignes)
			return true
	if Partie.destin > 0 and not Partie.equipe.is_empty():
		Partie.destin -= 1
		lignes.append(Icones.bb("destin", 18, C_OR) + "[color=#%s]Le Destin vous ramène au refuge (Destin restant : %d).[/color]" % [C_OR.to_html(false), Partie.destin])
		await _annonce_exigeant(lignes)
		return true
	lignes.append(Icones.bb("mort", 18, C_ENNEMI) + "[color=#%s][b]Le Pacte est rompu.[/b] Sans Destin, personne ne revient de cette défaite.[/color]" % C_ENNEMI.to_html(false))
	_banniere.text = "Le Pacte est rompu"
	_banniere.add_theme_color_override("font_color", C_ENNEMI)
	await _annonce_exigeant(lignes)
	await _attendre(2.0)
	return false


func _annonce_exigeant(lignes: PackedStringArray) -> void:
	for l in lignes:
		_ecrire(l)
	await _attendre(1.2 + 0.6 * lignes.size())


## Après une victoire, le groupe garde ses blessures. Un héros à terre se relève à 1 PV.
func _garder_pv() -> void:
	for c in combattants:
		if c.camp == "heros" and not c.invocation and not c.allie:
			var manque: int = c.pv_max - maxi(1, c.pv)
			if manque > 0:
				Partie.pv_manquants[c.id] = manque
			else:
				Partie.pv_manquants.erase(c.id)


# --- Gardiens (boss) : phases, repousse, renforts ---
# Tout est décrit dans combattants.json › <gardien> › gardien :
#   phases : [{nom, seuil (part des PV où la phase commence), repousse (part des PV max
#            regagnée au début de son tour), repousse_renforts (tant qu'un renfort vit),
#            competences, renforts: [ids], texte}]
#   solo : {repousse_facteur, renforts_max} pour un héros seul.

## Nombre de héros (sans les créatures) : le gardien s'adapte au solo.
func _nb_heros() -> int:
	return combattants.filter(func(x): return x.camp == "heros" and not x.creature).size()


func _phase_de(c) -> Dictionary:
	var phases: Array = c.gardien.get("phases", [])
	return phases[c.phase] if c.phase < phases.size() else {}


func _reglage_embrasement(c) -> Dictionary:
	var r := EMBRASEMENT.duplicate()
	r.merge(c.gardien.get("embrasement", {}), true)
	return r


## Tours que le gardien a commencés dans ce combat.
func _tours_gardien(c) -> int:
	return int(c.get_meta("tours_gardien", 0))


## Nombre de ses propres tours après lequel le gardien s'embrase (selon sa Vitesse de base).
func seuil_embrasement(c) -> int:
	var vit := maxf(1.0, float(c.vitesse))
	return int(ceil(float(_reglage_embrasement(c).apres_tours) * vit / VITESSE_REFERENCE))


func embrase(c) -> bool:
	return not c.gardien.is_empty() and _tours_gardien(c) > seuil_embrasement(c)


## Au début du tour du gardien : compte ses tours, puis l'embrase une fois le seuil passé.
func _embraser(c) -> void:
	if not c.vivant():
		return
	var n := _tours_gardien(c) + 1
	c.set_meta("tours_gardien", n)
	var r := _reglage_embrasement(c)
	var seuil := seuil_embrasement(c)
	var k := n - seuil
	if k <= 0:
		return
	var bonus := float(r.bonus_par_tour) * k
	for st in ["attaque", "magie"]:
		c.ajouter_effet({"id": "embrasement_" + st, "nom": "Embrasé", "stat": st, "valeur": bonus, "tours": 999}, true)
	_bulle(c, "Embrasé +%d %%" % int(round(bonus * 100.0)), C_DEBUFF)
	if k == 1:
		_ecrire("[color=#%s]%s s'embrase : le combat dure depuis %d de ses tours. Plus de repousse, et +%d %% d'Attaque et de Magie à chacun de ses tours.[/color]" % [
			Elements.couleur("feu").to_html(false), c.nom, seuil, int(round(float(r.bonus_par_tour) * 100.0))])
	else:
		_ecrire("%s · Embrasé : Attaque et Magie +%d %%." % [c.nom, int(round(bonus * 100.0))])
	_maj_interface()


## Talon : la vraie fonction est dans arene_regles.gd (couche du dessus), P-151.
func zone_permise(_acteur, _comp: Dictionary, liste: Array, _cible = null) -> Array:
	return liste


# --- Règles propres des gardiens (P-146), lues dans combattants.json › gardien › phases › regles ---
## Clés (toutes facultatives, valables pour un mod) :
## - reduction : {physique: part, magique: part} des dégâts reçus de cette nature retirée ;
## - esquive_bonus : Esquive ajoutée pendant la phase ;
## - charge_sans_esquive / charge_vulnerable : pendant sa charge annoncée, plus d'esquive et dégâts reçus × (1 + valeur) ;
## - annonce_charge : texte qui annonce la charge (l'intention, un tour avant) ;
## - cible_rangee : « avant » = ne frappe que la rangée avant ; cible_priorite : « arriere » = vise d'abord la rangée arrière ;
## - coupe_repousse : {alterations: vrai (saignement ou soins reçus réduits), degats_part: part des PV max perdue en un tour} ;
## - ajoute_competences : compétences ajoutées pendant la phase (le brame de l'Aînée) ;
## - premiere_action : compétence jouée au premier tour du gardien dans la phase (le brame annoncé) ;
## - renforts_debut (dans la phase, pas dans regles) : les renforts de la première phase arrivent dès le début.

## Règles de la phase en cours (celles du gardien entier, puis celles de la phase par-dessus).
func regles_gardien(c) -> Dictionary:
	if c == null or c.gardien.is_empty():
		return {}
	var r: Dictionary = (c.gardien.get("regles", {}) as Dictionary).duplicate()
	r.merge(_phase_de(c).get("regles", {}), true)
	return r


## Applique les règles de la phase (au début du combat et à chaque changement de phase).
func _appliquer_regles(c) -> void:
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
		if COMPETENCES.has(str(id)) and not str(id) in c.competences:
			c.competences = c.competences + [str(id)]


## Au début du combat : règles de la première phase, et ses renforts (le Cœur-d'Orage arrive avec ses tuyaux).
func _debut_gardiens() -> void:
	for c in combattants.duplicate():
		if c.gardien.is_empty() or not c.vivant():
			continue
		_appliquer_regles(c)
		var ph := _phase_de(c)
		if ph.get("renforts_debut", false) and not (ph.get("renforts", []) as Array).is_empty():
			var renforts: Array = ph.renforts
			if _nb_heros() <= 1:
				renforts = renforts.slice(0, int(c.gardien.get("solo", {}).get("renforts_max", renforts.size())))
			_invoquer(c, renforts)
		if str(ph.get("texte", "")) != "":
			_ecrire("[color=#%s][b]%s — %s[/b][/color] %s" % [C_OR.to_html(false), c.nom, ph.get("nom", ""), ph.get("texte", "")])


## Filtre les actions d'un gardien selon sa règle de cibles (rangée avant seule, ou rangée arrière d'abord).
func _filtrer_cibles_regles(c, options: Array) -> Array:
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
func _repousse_coupee(c) -> String:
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


## Repousse au début du tour du gardien, en clair : « Repousse +31 PV (5 %) ».
func _repousse(c) -> void:
	var coupe := _repousse_coupee(c) if c.vivant() else ""
	c.set_meta("pv_tour_precedent", c.pv)
	if coupe != "":
		_bulle(c, "Repousse coupée", C_GRIS)
		_ecrire("%s · [color=#%s]Repousse coupée[/color] : %s." % [c.nom, C_GRIS.to_html(false), coupe])
		return
	if not c.vivant() or embrase(c):
		return
	var ph := _phase_de(c)
	var part := float(ph.get("repousse", 0.0))
	var renforts_vivants := combattants.any(func(x): return x.invocation and x.vivant() and x.camp == c.camp)
	if renforts_vivants and ph.has("repousse_renforts"):
		part = float(ph.repousse_renforts)
	if _nb_heros() <= 1:
		part *= float(c.gardien.get("solo", {}).get("repousse_facteur", 1.0))
	if part <= 0.0 or c.pv >= c.pv_max:
		return
	var gain := mini(c.pv_max - c.pv, int(round(c.pv_max * part)))
	c.pv += gain
	_bulle(c, "+%d" % gain, C_BUFF)
	_ecrire("%s · [color=#%s]Repousse[/color] : +%d PV (%s %% de ses PV max%s)." % [c.nom, Elements.couleur("flore").to_html(false),
		gain, _virgule(part * 100.0), ", nourrie par ses racines" if renforts_vivants and ph.has("repousse_renforts") else ""])
	_maj_interface()
	await _attendre(0.5)


# --- Alignement en combat (donnees/alignement.json) ---

## Un héros joueur (pas une créature, un allié invité ni une invocation) dont l'état d'alignement compte.
func _heros_aligne(c) -> bool:
	return c.camp == "heros" and not c.creature and not c.allie and not c.invocation and not Partie.simulation \
		and not Donnees.entree("combattants", "combattants", str(c.id)).is_empty()


## Rompt un Serment tenu (son bonus disparaît pour quelques combats), et le dit.
func _rompre_serment(c, id_serment: String) -> void:
	if not _heros_aligne(c) or not id_serment in Alignement.serments_tenus(str(c.id)):
		return
	var rompus: Array = c.get_meta("serments_rompus", [])
	if id_serment in rompus:
		return
	rompus.append(id_serment)
	c.set_meta("serments_rompus", rompus)
	Alignement.rompre(str(c.id), id_serment)
	var fs := Alignement.serment(id_serment)
	_bulle(c, "Serment rompu", C_DEBUFF, 1.0)
	_ecrire("[color=#%s]%s rompt son Serment « %s » (%s) : bonus perdu pendant %d combats.[/color]" % [C_DEBUFF.to_html(false), c.nom,
		fs.get("nom", id_serment), fs.get("regle", ""), Alignement.rompu(str(c.id), id_serment)])


## « Jamais en arrière » : commencer son tour en rangée arrière rompt le Serment.
func _serment_rangee(c) -> void:
	if c.rangee == "arriere":
		_rompre_serment(c, "jamais_en_arriere")
		c.effets = c.effets.filter(func(e): return str(e.get("id", "")) != "serment_avant")


## Possédé (Emprise 100) : une vraie chance, affichée, d'agir seul ce tour.
func _possession(c) -> bool:
	var chance := float(c.speciaux.get("possede", 0.0))
	if chance <= 0.0 or rng.randf() * 100.0 >= chance:
		return false
	_bulle(c, "Possédé", C_DEBUFF, 0.8)
	_ecrire("[color=#%s]%s est possédé (%d %%) et agit seul ce tour.[/color]" % [C_DEBUFF.to_html(false), c.nom, int(chance)])
	return true


## Ce qu'une action change à l'alignement : Emprise (face Chaos), Serment « Pas de coup bas », Équilibre.
func _alignement_action(acteur, id: String, comp: Dictionary, cible) -> void:
	if not _heros_aligne(acteur):
		return
	var hid := str(acteur.id)
	var face := Alignement.face_de(id)
	# Équilibre : la face Bon ou Chaos d'une compétence, une fois par combat.
	if face in ["bon", "chaos"] and not id in acteur.competences and float(acteur.speciaux.get("equilibre_faces", 0.0)) > 0.0:
		acteur.set_meta("equilibre_pris", int(acteur.get_meta("equilibre_pris", 0)) + 1)
		_ecrire("[color=#%s]%s use de l'Équilibre : face %s.[/color]" % [C_OR.to_html(false), acteur.nom, "Bon" if face == "bon" else "Chaos"])
	var gain := 0.0
	if face == "chaos":
		gain += Alignement.gain_competence(acteur.stat("volonte"))
	gain += float(comp.get("emprise", 0.0))
	if gain > 0.0:
		var g := Alignement.ajouter_emprise(hid, gain)
		if g > 0.0:
			_ecrire("[color=#%s]%s : Emprise +%s (%d / 100).[/color]" % [Color("a66bd6").to_html(false), acteur.nom,
				str(snappedf(g, 0.1)).replace(".", ","), int(Alignement.emprise(hid))])
	if comp.get("type", "") == "degats" and cible != null and cible.camp != acteur.camp and cible.etat_moral() == "panique":
		_rompre_serment(acteur, "pas_de_coup_bas")


## Faces Bon et Chaos qu'un héros neutre peut encore jouer ce combat (Équilibre).
func _faces_equilibre(c, id: String) -> Array:
	if float(c.speciaux.get("equilibre_faces", 0.0)) <= int(c.get_meta("equilibre_pris", 0)):
		return []
	var f: Dictionary = COMPETENCES.get(id, {}).get("faces", {})
	var l: Array = []
	for al in ["bon", "chaos"]:
		if f.has(al) and COMPETENCES.has(str(f[al])) and str(f[al]) != id:
			l.append(str(f[al]))
	return l


## Fin du combat : « Nul ne tombe seul », pénitences qui avancent, Marques et Serments à choisir.
func _alignement_fin() -> void:
	var heros := combattants.filter(func(x): return _heros_aligne(x))
	var tombe := heros.any(func(x): return not x.vivant())
	for c in heros:
		if tombe:
			_rompre_serment(c, "nul_ne_tombe_seul")
	for c in heros:
		Alignement.fin_combat(str(c.id), c.get_meta("serments_rompus", []))
	for c in heros:
		var hid := str(c.id)
		while Alignement.marques_dues(hid) > 0:
			var props := Alignement.tirer_marques(hid, rng)
			if props.is_empty():
				break
			var opts: Array = []
			for m in props:
				var fm := Alignement.marque(str(m))
				opts.append({"texte": str(fm.get("nom", m)), "detail": str(fm.get("texte", ""))})
			var i: int = await BoiteChoix.demander(self, "%s · Marque de l'Emprise" % c.nom,
				"L'Emprise de %s atteint %d. Le Chaos laisse une Marque : un bonus fort et un défaut, pour toujours (sauf rite)." % [c.nom, int(Alignement.emprise(hid))], opts)
			Alignement.prendre_marque(hid, str(props[maxi(0, i)]))
		while Alignement.serments_dus(hid) > 0 and not Alignement.serments_libres(hid).is_empty():
			var libres := Alignement.serments_libres(hid)
			var opts: Array = []
			for sm in libres:
				var fs := Alignement.serment(str(sm))
				opts.append({"texte": str(fs.get("nom", sm)), "detail": "%s · Règle : %s" % [fs.get("bonus", ""), fs.get("regle", "")]})
			var i: int = await BoiteChoix.demander(self, "%s · Serment" % c.nom,
				"L'alignement de %s atteint %+d. Il peut prêter un Serment : un bonus tant qu'il tient sa règle. Rompu, le bonus se perd pendant %d combats." % [c.nom,
				Partie.jauge_alignement(hid), int(Alignement.regles("serments").get("rupture_combats", 3))], opts)
			Alignement.preter_serment(hid, str(libres[maxi(0, i)]))


## Repousse de la Flore (Boussole des éléments) : +5 % des PV max au début de chaque tour.
func _repousse_flore(c) -> void:
	if not c.vivant() or c.pv >= c.pv_max or not ("flore" in c.elements):
		return
	var part := float(Donnees.valeur("elements", "repousse_flore", {}).get("part", 0.05))
	var gain := mini(c.pv_max - c.pv, maxi(1, int(round(c.pv_max * part))))
	c.pv += gain
	_bulle(c, "+%d" % gain, C_BUFF)
	_ecrire("%s · [color=#%s]Repousse[/color] : +%d PV (%d %% de ses PV max, Flore)." % [c.nom, Elements.couleur("flore").to_html(false), gain, int(round(part * 100.0))])
	_maj_interface()


## Passe à la phase suivante quand les PV du gardien descendent sous son seuil.
func _verifier_phases() -> void:
	for c in combattants.duplicate():
		if c.gardien.is_empty() or not c.vivant():
			continue
		var phases: Array = c.gardien.get("phases", [])
		while c.phase + 1 < phases.size() and float(c.pv) / float(c.pv_max) <= float(phases[c.phase + 1].get("seuil", 0.0)):
			c.phase += 1
			var ph: Dictionary = phases[c.phase]
			var comps: Array = ph.get("competences", [])
			comps = comps.filter(func(x): return COMPETENCES.has(x))
			if not comps.is_empty():
				c.competences = comps
			_banniere.text = str(ph.get("nom", "Phase %d" % (c.phase + 1)))
			_banniere.add_theme_color_override("font_color", C_OR_PALE)
			_banniere.visible = true
			_banniere.modulate.a = 1.0
			_ecrire("[color=#%s][b]%s — %s[/b][/color] %s" % [C_OR.to_html(false), c.nom, ph.get("nom", ""), ph.get("texte", "")])
			_appliquer_regles(c)
			_secouer(c)
			var renforts: Array = ph.get("renforts", [])
			if _nb_heros() <= 1:
				renforts = renforts.slice(0, int(c.gardien.get("solo", {}).get("renforts_max", renforts.size())))
			if not renforts.is_empty():
				_invoquer(c, renforts)
			_maj_interface()
			await _attendre(1.4)
			var t := create_tween()
			t.tween_property(_banniere, "modulate:a", 0.0, 0.4)
			t.tween_callback(func(): _banniere.visible = false)


## Fait entrer des renforts dans le camp d'un combattant, en rangée avant.
func _invoquer(source, ids: Array) -> void:
	var fiches := _fiches(ids)
	var lettres := "ABCDEFGH"
	var n := 0
	for d in fiches:
		var c = Combattant.creer(d)
		c.camp = source.camp
		c.invocation = true
		c.rangee = "avant"
		c.couleur = Elements.couleur(c.element_principal())
		if fiches.size() > 1:
			c.nom = "%s %s" % [c.nom, lettres[n]]
		var cote := -1.0 if source.camp == "ennemis" else 1.0
		var z := (3.6 + 1.2 * (n / 2)) * (1.0 if n % 2 == 0 else -1.0)
		var pos := Vector3(cote * 1.6, 0.0, z)
		combattants.append(c)
		_creer_visuel(c, pos)
		# P-150 : posé selon la taille réelle des corps, à la place libre la plus proche du gardien.
		if c.noeud:
			var pres: Vector3 = (source.noeud as Node3D).position if source.noeud else pos
			c.noeud.position = place_libre(c.noeud, c.camp, pres, c.rangee)
		c.noeud.scale = Vector3(1.0, 0.05, 1.0)
		var pousse := create_tween()
		pousse.tween_property(c.noeud, "scale", Vector3.ONE, 0.5).set_trans(Tween.TRANS_BACK)
		# Les nouveaux corps restent dans le cadre : la caméra recule au besoin (même angle), une fois sortis du sol.
		if _camera != null and n == fiches.size() - 1:
			pousse.finished.connect(func(): cadrer_camera())
		c.jauge = 0.0
		if _liste_ennemis and c.camp == "ennemis":
			_liste_ennemis.add_child(_creer_ligne_ennemi(c))
		_ecrire("%s surgit du sol." % c.nom)
		n += 1



# --- Règles ---

## Compétence telle que l'acteur la lance : une arme gravée donne son élément aux attaques physiques neutres.
func _comp_de(acteur, id: String) -> Dictionary:
	return FicheCompetence.pour_lanceur(acteur, id, COMPETENCES[id])


# --- Statuts (Règles du Pacte) : sommeil, paralysie, confusion, silence, aveuglé ---

## Silence : ni sort (magique), ni soin, ni chant ou effet élémentaire. Restent les coups physiques et les actions de base.
func _silence_bloque(c, id: String) -> bool:
	if c.modificateur("silence") <= 0.0 or id in ACTIONS_COMMUNES or id == "attaque":
		return false
	var comp: Dictionary = COMPETENCES.get(id, {})
	if comp.is_empty():
		return false
	if comp.get("type", "") == "degats":
		return comp.get("nature", "physique") == "magique"
	return comp.get("type", "") in ["soin", "effet", "relever"]
