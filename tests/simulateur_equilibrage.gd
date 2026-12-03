## Simulateur d'équilibrage (outil, pas une partie du jeu) : un héros seul + sa créature affrontent
## les groupes du chemin principal, avec une IA simple, 5 graines par cas (SIM_GRAINES=1000 pour 1 000 combats par cas). Ne touche pas à la sauvegarde.
## Lancer : godot --path . -s tests/simulateur_equilibrage.gd  (SIM_GROUPE=a,b et SIM_HEROS=x,y pour filtrer).
## SIM_MORAL=1 (C-6) : Moral du gardien (ou du chef d'un groupe « boss ») à chacun de ses 25 premiers tours, moyenne des graines.
## SIM_CHAINE=1 : les PV restent d'un combat à l'autre, par tronçon entre deux repos (sanctuaire → Poste,
## feu de camp → Mère-Racine, puis pour chaque étage 2 à 7 les deux derniers combats et le gardien ;
## SIM_TRONCONS=3,4 pour n'en jouer que certains, comptés à partir de 1), avec SIM_BAUMES baumes par tronçon (3 par défaut), donnés hors combat sous 50 %.
extends SceneTree
## Simulateur d'équilibrage : un héros seul + sa créature sur le chemin principal, IA simple.
var P; var V; var Cr; var R
var arene = null
var n := 0
var cas: Array = []
var idx := 0
var res := {}
var chaine := false
var baumes := 3
const TRONCONS := [["renard_sauvage", "sangliers_sauvages", "patrouille_imperiale", "garde_poste", "sergent_dabrel"],
	["montee_palier_1", "montee_palier_2", "montee_palier_3", "mere_racine"],
	# Étages 2 à 7 : les deux derniers combats avant le gardien, puis le gardien, sans repos entre eux.
	["eveille_rives", "assaut_mareuil", "ondoire"],
	["revolte_caves", "sorin", "le_mur"],
	["fosse_sorin", "fosse_finale", "fosse_molosse"],
	["archivistes", "eveille_archive", "haute_aile"],
	["eveille_station", "garnison_pompes", "coeur_orage"],
	["garnison_qg", "ainee", "legate_morne"]]
const SEC := {"aren": ["lame", "guerisseur"], "kael": ["rempart", "guerisseur"], "lys": ["lame", "heraut"], "sena": ["lame", "guerisseur"]}
const HEROS := {"aren": "tortue", "kael": "renard_roux", "lys": "rainette", "sena": "aigle_royal"}
# [groupe, niveau héros, niveau créature]
var CHEMIN := [["renard_sauvage", 1, 1], ["sangliers_sauvages", 2, 2], ["patrouille_imperiale", 2, 2], ["garde_poste", 3, 3],
	["sergent_dabrel", 4, 4], ["montee_palier_1", 4, 4], ["montee_palier_2", 5, 5], ["montee_palier_3", 5, 5], ["mere_racine", 6, 6],
	["eclaireurs_bassins", 7, 7], ["camp_ecluse", 8, 8], ["eveille_rives", 8, 8], ["assaut_mareuil", 9, 9], ["ondoire", 10, 10],
	["garnison_carreau", 11, 11], ["eveille_carreau", 11, 11], ["ronde_galeries", 11, 11], ["contremaitre_varn", 12, 12], ["eveille_galeries", 12, 12], ["revolte_caves", 12, 12], ["sorin", 13, 13], ["le_mur", 13, 13],
	["patrouille_forges", 14, 14], ["eveille_forges", 14, 14], ["garde_coulees", 14, 14], ["capitaine_coulees", 15, 15], ["eveille_coulees", 15, 15], ["fosse_manche_1", 15, 15], ["fosse_sorin", 15, 15], ["fosse_finale", 16, 16], ["fosse_molosse", 16, 16],
	["matelots_quai", 17, 17], ["barge_hald", 17, 17], ["eveille_veilleurs", 17, 17], ["archivistes", 18, 18], ["eveille_archive", 18, 18], ["haute_aile", 19, 19],
	["gardes_passerelles", 20, 20], ["automates", 20, 20], ["eveille_station", 21, 21], ["garnison_pompes", 21, 21], ["coeur_orage", 22, 22],
	["gardes_faite", 23, 23], ["dompteurs_faite", 23, 23], ["eveille_faite", 23, 23], ["garnison_qg", 24, 24], ["ainee", 24, 24], ["faite_sorin", 24, 24], ["legate_morne", 25, 25],
	# Bêtes de chasse (donnees/chasses.json), une par étage, au niveau de la fin de l'étage.
	["chasse_ecorce_corps", 6, 6], ["chasse_maree_tete", 10, 10], ["chasse_roc_tete", 13, 13], ["chasse_braise_corps", 16, 16],
	["chasse_plume_tete", 19, 19], ["chasse_orage_tete", 22, 22], ["chasse_fourrure_corps", 25, 25],
	# Réactions de l'Empire (donnees/empire.json) : relève au haut des escaliers, chasseurs d'Appelés, représailles.
	["renfort_escalier_2", 7, 7], ["renfort_escalier_3", 11, 11], ["renfort_escalier_4", 14, 14], ["renfort_escalier_5", 17, 17], ["renfort_escalier_6", 20, 20], ["renfort_escalier_7", 23, 23],
	["chasseurs_appeles_2", 8, 8], ["chasseurs_appeles_3", 12, 12], ["chasseurs_appeles_4", 15, 15], ["chasseurs_appeles_5", 18, 18], ["chasseurs_appeles_6", 21, 21], ["chasseurs_appeles_7", 23, 23],
	["represailles_forges", 14, 14],
	# Tour réveillée (après la fin, donnees/reveil.json) : Échos des gardiens, Fosse sans fond, Cœur des racines.
	["echo_mere_racine", 28, 28], ["echo_ondoire", 28, 28], ["echo_le_mur", 28, 28], ["echo_molosse_de_braise", 28, 28],
	["echo_haute_aile", 28, 28], ["echo_coeur_orage", 28, 28], ["echo_ainee", 28, 28], ["fosse_sans_fond", 28, 28], ["coeur_des_racines", 30, 30]]
func _initialize():
	P = load("res://scripts/systeme/partie.gd"); V = load("res://scripts/systeme/voies.gd"); Cr = load("res://scripts/creatures/creature.gd")
	R = load("res://scripts/combat/regles.gd")
	P._charge = true; P.sans_sauvegarde = true; P.mode_solo = "seul"; P.simulation = true
	# SIM_DRAPEAUX=sorin_sauve=true,sort_mur=libere : choix de l'histoire (alliés du combat final…).
	for kv in OS.get_environment("SIM_DRAPEAUX").split(",", false):
		var k = kv.get_slice("=", 0); var v = kv.get_slice("=", 1)
		P.drapeaux[k] = true if v == "true" else v
	var filtre = OS.get_environment("SIM_GROUPE")
	chaine = OS.get_environment("SIM_CHAINE") != ""
	if OS.get_environment("SIM_BAUMES") != "": baumes = int(OS.get_environment("SIM_BAUMES"))
	if chaine:
		var niv := {}
		for c in CHEMIN: niv[c[0]] = c
		for h in (OS.get_environment("SIM_HEROS").split(",") if OS.get_environment("SIM_HEROS") != "" else HEROS.keys()):
			var choisis := []
			for x in OS.get_environment("SIM_TRONCONS").split(",", false): choisis.append(int(x) - 1)
			for t in TRONCONS.size():
				if not choisis.is_empty() and not t in choisis: continue
				for g in range(1, int(OS.get_environment("SIM_GRAINES")) + 1 if OS.get_environment("SIM_GRAINES") != "" else 6):
					for i in TRONCONS[t].size():
						var c = niv[TRONCONS[t][i]]
						cas.append([h, c[0], c[1], c[2], g, t, i])
		Engine.time_scale = 30.0
		_lancer()
		return
	for h in (OS.get_environment("SIM_HEROS").split(",") if OS.get_environment("SIM_HEROS") != "" else HEROS.keys()):
		for c in CHEMIN:
			if filtre != "" and not c[0] in filtre.split(","): continue
			for g in range(1, int(OS.get_environment("SIM_GRAINES")) + 1 if OS.get_environment("SIM_GRAINES") != "" else 6):
				cas.append([h, c[0], c[1], c[2], g])
	Engine.time_scale = 30.0
	_lancer()
func _lancer():
	var c = cas[idx]
	P.heros = {}
	P.equipe = [c[0]]
	var e = V.etat(c[0])
	e.niveau = c[2]
	e.secondaires = SEC[c[0]].duplicate()
	if c[0] == "lys" and c[1] == "mere_racine":
		e.voie = "lame"; e.secondaires = ["guerisseur", "heraut"]
	if c[2] >= 4:
		e.equipement["corps"] = "broigne"
	if c[2] >= 5:
		e.equipement["accessoire_1"] = "anneau_seve"
	if c[2] >= 7:
		e.equipement["corps"] = "veste_ecailles"
		e.equipement["accessoire_1"] = "anneau_maree"
	if c[2] >= 11:
		e.equipement["corps"] = "cuir_cave"
		e.equipement["accessoire_1"] = "anneau_geode"
	if c[2] >= 14:
		e.equipement["corps"] = "tablier_forgeron"
		e.equipement["accessoire_1"] = "anneau_braise"
	if c[2] >= 17:
		e.equipement["corps"] = "veste_marin"
		e.equipement["accessoire_1"] = "anneau_plume"
	if c[2] >= 20:
		e.equipement["corps"] = "combinaison_isolee"
		e.equipement["accessoire_1"] = "anneau_bobine"
	if c[2] >= 23:
		e.equipement["corps"] = "veste_faitiere"
		e.equipement["accessoire_1"] = "anneau_aube"
	var cr = Cr.nouvelle(HEROS[c[0]])
	for k in c[3] - 1: Cr.monter_niveau(cr)
	# SIM_FORME=feu+vent (paire), pure:feu, legendaire:feu ou voie_neutre : impose la Forme du stade 3.
	var sf := OS.get_environment("SIM_FORME")
	if sf != "":
		if sf == "voie_neutre":
			cr.eveil = "neutre"; cr.forme = {"type": "voie_neutre"}
		elif ":" in sf:
			cr.eveil = sf.get_slice(":", 1); cr.forme = {"type": sf.get_slice(":", 0), "elements": [cr.eveil]}
		else:
			var els := sf.split("+")
			cr.eveil = els[0]; cr.forme = {"type": Cr.type_paire(els[0], els[1]), "elements": [els[0], els[1]]}
	P.etat_heros(c[0]).creature = cr
	if not chaine:
		P.inventaire = {"baume": 2}
		P.pv_manquants = {}
	elif c[6] == 0:
		P.inventaire = {"baume": baumes}
		P.pv_manquants = {}  # repos : sanctuaire ou feu de camp
	else:
		# Hors combat : un Baume sur qui est sous la moitié de ses PV.
		var hf = V.fiche(c[0])
		var cles := {c[0]: int(hf.get("pv_max", 100)), "creature_" + c[0]: int(Cr.fiche_combat(cr, c[0], "avant").get("pv_max", 100))}
		for k in cles:
			while int(P.pv_manquants.get(k, 0)) > cles[k] / 2 and int(P.inventaire.get("baume", 0)) > 0:
				P.inventaire.baume -= 1
				P.pv_manquants[k] = max(0, int(P.pv_manquants[k]) - int(round(cles[k] * 0.3)))
	P.combat_groupe = c[1]
	P.combat_graine = c[4]
	arene = load("res://scenes/combat/arene.tscn").instantiate()
	root.add_child(arene)
	n = 0
func _score(a, comp, cible) -> float:
	var r = R.prevoir(a, cible, comp)
	match comp.type:
		"degats":
			if r.nourrit: return -50.0
			var moy = (r.min + r.max) / 2.0 * r.touche / 100.0
			if comp.get("zone", false): moy *= 1.6
			# Gardien qui charge : un joueur attentif frappe avec l'élément qui brise la charge.
			if cible.has_meta("charge") and str(comp.get("element", "")) == str(cible.get_meta("charge").element): moy *= 2.5
			return moy + (30.0 if cible.pv <= r.max else 0.0)
		"soin":
			var manque = cible.pv_max - cible.pv
			return min(r.min, manque) * (2.0 if cible.pv < cible.pv_max * 0.4 else 0.6)
		"effet":
			for e in cible.effets:
				for ce in comp.get("effets", []):
					if e.id == ce.get("id", ""): return 0.0
			if comp.get("purge", false): return 25.0 if cible.effets.any(func(x): return x.valeur < 0.0) else -5.0
			if comp.has("jauge") or comp.has("moral"): return 8.0
			return 9.0 if a.camp == cible.camp else 8.0
	return 0.0
func _jouer(c):
	var meilleur = null; var sc := -999.0
	for id in c.competences:
		if id == "apprivoiser" or id == "passer": continue
		if arene._silence_bloque(c, id): continue
		var comp = arene.COMPETENCES.get(id, {})
		if comp.is_empty(): continue
		var camp = c.camp if comp.cible == "allie" else "ennemis"
		var cibles = [c] if comp.cible == "soi" else arene._cibles_valides(c, comp, camp)
		for x in cibles:
			var s = _score(c, comp, x) + randf() * 3.0
			if id == "defendre": s = 2.0
			if s > sc: sc = s; meilleur = [id, x]
	# Objet : un Baume si le héros est bas et qu'il en reste.
	if not c.creature and c.pv < c.pv_max * 0.3 and int(P.inventaire.get("baume", 0)) > 0:
		arene.soumettre_action(arene._action(c, "objet_baume", c)); return
	arene.soumettre_action(arene._action(c, meilleur[0], meilleur[1]))
var usage := {}
var _vu_hist := 0
var _moral_tours: Array = []
## Le gardien du combat, ou le chef d'un groupe « boss » (premier ennemi), sinon null.
func _chef():
	var ennemis = arene.combattants.filter(func(x): return x.camp == "ennemis")
	for x in ennemis:
		if not x.gardien.is_empty(): return x
	if bool(load("res://scripts/systeme/donnees.gd").entree("groupes", "groupes", P.combat_groupe).get("boss", false)) and not ennemis.is_empty():
		return ennemis[0]
	return null
func _suivre_moral():
	var h = arene.historique
	while _vu_hist < h.size():
		var act = h[_vu_hist]
		_vu_hist += 1
		var ch = _chef()
		var ia_ := int(act.get("acteur", -1))
		if ch != null and ia_ >= 0 and ia_ < arene.combattants.size() and arene.combattants[ia_] == ch and _moral_tours.size() < 25:
			_moral_tours.append(ch.moral)
func _process(_d):
	n += 1
	if OS.get_environment("SIM_MORAL") != "" and arene != null:
		_suivre_moral()
	if arene._c_au_menu != null and not arene._fini:
		_jouer(arene._c_au_menu)
	# Combat sans fin (repousse plus forte que les dégâts) : compté comme une défaite après 600 actions.
	if arene._fini or n > 20000 or arene.historique.size() > 600:
		var c = cas[idx]
		var cle = ("%s T%d %d. %-22s niv %d" % [c[0], c[5] + 1, c[6] + 1, c[1], c[2]]) if chaine else "%s %-22s niv %d" % [c[0], c[1], c[2]]
		var gagne = arene.combattants.filter(func(x): return x.camp == "ennemis" and x.vivant()).is_empty()
		var hp = arene.combattants.filter(func(x): return x.camp == "heros" and not x.creature)[0]
		if not res.has(cle): res[cle] = {"v": 0, "n": 0, "pv": 0.0, "tours": 0, "compo": arene.combattants.filter(func(x): return x.camp == "ennemis").map(func(x): return "%s%d" % [x.nom.left(6), x.niveau])}
		if OS.get_environment("SIM_MORAL") != "":
			_suivre_moral()
			if not res[cle].has("moral"): res[cle]["moral"] = []
			for t in _moral_tours.size():
				if res[cle].moral.size() <= t: res[cle].moral.append([0.0, 0])
				res[cle].moral[t][0] += _moral_tours[t]; res[cle].moral[t][1] += 1
			_moral_tours = []
			_vu_hist = 0
		res[cle].n += 1; res[cle].v += 1 if gagne else 0
		res[cle].pv += max(0, hp.pv) / float(hp.pv_max)
		res[cle].tours += arene.historique.size()
		if gagne and not arene._echo.is_empty():
			res[cle]["echo"] = int(res[cle].get("echo", 0)) + (1 if arene.echo_tenu(arene._echo.get("condition", {})) else 0)
			res[cle]["nb_tours"] = int(res[cle].get("nb_tours", 0)) + arene._echo_tours
		if gagne and arene.has_method("_defis_maitrise"):
			if not res[cle].has("defis"): res[cle]["defis"] = {}
			for k in arene._defis_maitrise(true):
				res[cle].defis[k] = int(res[cle].defis.get(k, 0)) + 1
		# SIM_USAGE=1 (P-149) : combien de fois chaque compétence est jouée par les ennemis, sur tous les combats.
		if OS.get_environment("SIM_USAGE") != "":
			for act in arene.historique:
				var ia_ := int(act.get("acteur", -1))
				if ia_ >= 0 and ia_ < arene.combattants.size() and arene.combattants[ia_].camp == "ennemis":
					usage[str(act.competence)] = int(usage.get(str(act.competence), 0)) + 1
		if OS.get_environment("SIM_FORME") != "":
			var sigs = arene.historique.filter(func(a): return str(a.competence).begins_with("sig_")).map(func(a): return a.competence)
			print("SIGNATURE %s : %s" % [OS.get_environment("SIM_FORME"), sigs])
		if chaine:
			print("PAS %s graine %d : %s, PV héros %d %%" % [cle, c[4], "gagné" if gagne else "PERDU", int(100.0 * max(0, hp.pv) / hp.pv_max)])
		if chaine and arene.has_method("_garder_pv"):
			arene._garder_pv()
		arene.queue_free()
		idx += 1
		if chaine and not gagne:
			# Défaite : le reste du tronçon n'est pas joué (compté comme non atteint).
			while idx < cas.size() and cas[idx][6] != 0:
				var cc = cas[idx]
				var k2 = "%s T%d %d. %-22s niv %d" % [cc[0], cc[5] + 1, cc[6] + 1, cc[1], cc[2]]
				if not res.has(k2): res[k2] = {"v": 0, "n": 0, "pv": 0.0, "tours": 0, "compo": []}
				res[k2].n += 1
				idx += 1
		if idx >= cas.size():
			var total_u := 0
			for u in usage:
				total_u += int(usage[u])
			for u in usage:
				print("USAGE %-24s %6d  %5.1f %%" % [u, int(usage[u]), 100.0 * int(usage[u]) / maxf(1.0, total_u)])
			for k in res:
				var r = res[k]
				print("SIM %s  victoires %d/%d  PV héros %3d %%  actions %3d  %s" % [k, r.v, r.n, int(100 * r.pv / r.n), r.tours / r.n, r.compo])
				if r.has("echo"):
					print("    condition de l'Écho tenue %d/%d victoires, tours moyens %d" % [r.echo, r.v, r.nb_tours / maxi(1, r.v)])
				if r.has("moral") and not r.moral.is_empty():
					print("    MORAL du chef, tour par tour (moyenne) : %s" % " ".join(r.moral.map(func(m): return str(int(round(m[0] / maxf(1, m[1])))))))
				if not r.get("defis", {}).is_empty():
					print("    défis de Maîtrise tenus : %s" % r.defis)
			quit(); return false
		_lancer()
	return false
