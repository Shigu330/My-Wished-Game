extends SceneTree
## Effets appliqués ET affichés (SUIVI P-67, P-68) : ce qui change l'élément, une stat ou un
## comportement d'un héros (passifs, panoplies…) doit être dans sa fiche (Voies.fiche), que lisent
## le menu Équipe, les infobulles et le combat. Avant : la panoplie « Écorce des Racines » à
## 4 pièces rendait Aren Flore en combat seulement ; sa fiche disait toujours « Terre » (vu en jeu
## par jonathan le 30/11).
## Lancer : godot --headless --path . -s tests/test_effets_affiches.gd
## Affiche chaque test « OK » ou « ÉCHEC », puis le total ; code de sortie 1 s'il y a un échec.
## N'écrit ni la sauvegarde ni options.json.

var ok := 0
var echecs: PackedStringArray = []


func verifier(nom: String, condition: bool, detail := "") -> void:
	if condition:
		ok += 1
		print("OK     ", nom)
	else:
		echecs.append(nom)
		print("ÉCHEC  ", nom, "  (", detail, ")")


func _initialize() -> void:
	var P = load("res://scripts/systeme/partie.gd")
	P.sans_sauvegarde = true
	var D = load("res://scripts/systeme/donnees.gd")
	D.assurer()
	load("res://scripts/combat/elements.gd").charger()
	P.reinitialiser()
	var V = load("res://scripts/systeme/voies.gd")
	var C = load("res://scripts/combat/combattant.gd")
	var A = load("res://scripts/systeme/artisanat.gd")
	# --- Panoplies à 4 pièces qui changent l'élément : toutes celles de artisanat.json ---
	var table: Dictionary = A.regles("panoplies")
	var vues := 0
	for pid in table:
		var q: Dictionary = table[pid].get("quatre", {})
		var pieces: Array = table[pid].get("pieces", [])
		if pieces.size() < 4:
			continue
		var eq := {}
		var places := {"tete": "tete", "corps": "corps", "main_gauche": "main_gauche", "arme": "arme"}
		var acc := 1
		for o in pieces:
			var em := str(A.objet(str(o)).get("equipement", {}).get("emplacement", ""))
			if em == "accessoire":
				em = "accessoire_%d" % acc
				acc += 1
			eq[em] = str(o)
		V.etat("aren").equipement = eq
		var f: Dictionary = V.fiche("aren")
		var c = C.creer(f)
		var nom := str(table[pid].get("nom", pid))
		if q.has("element"):
			vues += 1
			verifier("%s (4 pièces) : la fiche d'Aren prend l'élément %s" % [nom, q.element], str(c.element_principal()) == str(q.element), str(c.element_principal()))
		for k in q.get("speciaux", {}):
			verifier("%s (4 pièces) : l'effet « %s » est dans la fiche" % [nom, k], float(c.speciaux.get(k, 0.0)) >= float(q.speciaux[k]), str(c.speciaux.get(k, 0.0)))
		# Une pièce en moins : rien des 4 pièces.
		eq.erase(eq.keys()[0])
		V.etat("aren").equipement = eq
		var c3 = C.creer(V.fiche("aren"))
		if q.has("element"):
			verifier("%s (3 pièces) : Aren reste Terre" % nom, str(c3.element_principal()) == "terre", str(c3.element_principal()))
	verifier("Des panoplies qui changent l'élément ont été vues", vues >= 1, str(vues))
	V.etat("aren").equipement = {}
	# En combat, l'élément et les effets spéciaux ne sont pas posés une deuxième fois.
	# Depuis C-1 lot 3, les panoplies sont posées par composition.gd : les deux fichiers sont lus.
	var src := FileAccess.get_file_as_string("res://scripts/combat/arene_visuels.gd") + FileAccess.get_file_as_string("res://scripts/combat/composition.gd")
	verifier("En combat, la panoplie n'ajoute pas ses effets spéciaux une deuxième fois", not src.contains("c.speciaux[k] = float(c.speciaux.get(k, 0.0)) + float(pe.speciaux[k])"))
	# --- Fiche complète (P-69) : chaque effet spécial des données a son nom et son sens à l'écran ---
	var Es = load("res://scripts/systeme/effets_speciaux.gd")
	var cles := {}
	for t in ["voies", "artisanat", "objets", "familles", "alignement"]:
		_cles_speciales(_json(t), cles)
	var sans_texte: PackedStringArray = []
	for k in cles:
		if k in ["focus_element", "fichier"]:
			continue  # le focus devient un bonus d'élément ; « fichier » n'est pas un effet de combat
		if not Es.TEXTES.has(k):
			sans_texte.append(k)
	verifier("Chaque effet spécial des données (%d) a son nom et son sens dans la fiche" % cles.size(), sans_texte.is_empty() and cles.size() >= 30, ", ".join(sans_texte))
	# Les sources : d'où vient chaque effet et chaque bonus d'élément.
	P.reinitialiser()
	V.etat("kael")["passifs"] = ["attaques_elementaires"]
	var fk: Dictionary = V.fiche("kael")
	verifier("Source d'un effet : le passif Lame vive est nommé", str(fk.get("_sources", {}).get("attaque_elementaire", [])).contains("Lame vive"), str(fk.get("_sources", {})))
	# La créature liée donne +10 % dans son élément : la source est notée.
	var a_bonus := false
	for k2 in fk.get("_sources", {}):
		if str(k2).begins_with("el_"):
			a_bonus = true
	verifier("Bonus d'élément : la source est notée (créature liée)", a_bonus == not fk.get("bonus_elements", {}).is_empty(), str(fk.get("bonus_elements", {})))
	# Le menu Équipe montre les 7 éléments et les effets spéciaux.
	var menu: String = load("res://scripts/menu/menu_equipe.gd").source_complete()  # toutes les couches (découpage P-47)
	verifier("Menu Équipe › Stats : section « Par élément » (dégâts infligés et reçus)", menu.contains("func _stats_par_element()") and menu.contains("_stats_par_element()\n"))
	verifier("Menu Équipe › Stats : section « Effets spéciaux »", menu.contains("func _stats_speciales()") and menu.contains("_stats_speciales()\n"))
	verifier("Effet affiché en clair : Perforation 15 %", Es.valeur("perforation", 0.15) == "+15 %" and Es.nom("perforation") == "Perforation", Es.valeur("perforation", 0.15))
	# --- Maîtrise au-dessus du seuil sans le niveau (« 462 / 240 », vu par jonathan le 30/11) ---
	P.reinitialiser()
	var ev: Dictionary = V.etat("aren")
	ev.niveau = 20
	ev.maitrise["lame"] = 462.0
	verifier("Lame 462 de Maîtrise au niveau 20 : rang Initié (Maître demande le niveau 25)", V.nom_rang(V.rang("aren", "lame")) == "Initié", V.nom_rang(V.rang("aren", "lame")))
	verifier("Le niveau qui manque est donné (25)", V.attente_niveau("aren", "lame") == 25, str(V.attente_niveau("aren", "lame")))
	verifier("Menu Équipe › Voies : « niveau N requis » affiché", menu.contains("niveau %d requis") and menu.contains("Voies.attente_niveau("))
	ev.niveau = 25
	verifier("Au niveau 25 : Maître, plus rien en attente", V.nom_rang(V.rang("aren", "lame")) == "Maître" and V.attente_niveau("aren", "lame") == 0)
	# --- P-68 : toutes les sources (passifs, serments, Marques, Équilibre, équipement, affixes) ---
	# Chaque effet doit CHANGER la fiche (Voies.fiche : lue par le menu Équipe, les infobulles et le combat)
	# et avoir un nom à l'écran. Un effet connu pour ne pas s'appliquer est listé dans A_CORRIGER (SUIVI) :
	# il est affiché « À CORRIGER », sans faire échouer la suite ; un NOUVEL effet muet fait échouer le test.
	_toutes_les_sources(P, V, C, Es)
	P.reinitialiser()
	# --- P-144 : un % ne vaut jamais 0 point (Pieds légers VIT +6 % au niveau 1) ---
	var Ar = load("res://scripts/systeme/arrondi.gd")
	verifier("P-144 · Arrondi : +6 % sur 8 donne 9 (pas 8), −6 % sur 8 donne 7, +6 % sur 100 donne 106",
		Ar.stat_pct(8.0, 0.06) == 9 and Ar.stat_pct(8.0, -0.06) == 7 and Ar.stat_pct(100.0, 0.06) == 106 and Ar.stat_pct(8.0, 0.0) == 8 and Ar.stat_pct(1.0, -0.5) == 1,
		"%d %d %d %d %d" % [Ar.stat_pct(8.0, 0.06), Ar.stat_pct(8.0, -0.06), Ar.stat_pct(100.0, 0.06), Ar.stat_pct(8.0, 0.0), Ar.stat_pct(1.0, -0.5)])
	P.reinitialiser()
	var vit0 := int(V.fiche("kael").vitesse)
	V.etat("kael")["passifs"] = ["pieds_legers"]
	var fpl: Dictionary = V.fiche("kael")
	var lignes_vit: Array = fpl.get("_origines", {}).get("vitesse", {}).get("lignes", [])
	verifier("P-144 · Pieds légers au niveau 1 : la VIT de Kael monte (%d → %d) et le calcul nomme le passif" % [vit0, int(fpl.vitesse)],
		int(fpl.vitesse) > vit0 and str(lignes_vit).contains("Pieds légers"), str(lignes_vit))
	V.etat("kael")["passifs"] = []
	# Les renforts de l'Empire et les traits des créatures passent par le même arrondi (aucune baisse de difficulté).
	verifier("P-144 · Créatures (traits, équipement) et renforts de l'Empire utilisent le même arrondi",
		FileAccess.get_file_as_string("res://scripts/creatures/creature.gd").count("Arrondi.stat_pct(") >= 2
		and FileAccess.get_file_as_string("res://scripts/systeme/empire.gd").contains("Arrondi.stat_pct("))
	# --- P-145 : chaque effet donné par un affixe a son nom à l'écran ---
	var sans_nom: PackedStringArray = []
	for k in V.AFFIXES_SPECIAUX:
		if not Es.TEXTES.has(str(V.AFFIXES_SPECIAUX[k])):
			sans_nom.append(str(V.AFFIXES_SPECIAUX[k]))
	verifier("P-145 · Chaque effet donné par un affixe (%d) a son nom et son sens (dont « Maîtrise gagnée »)" % V.AFFIXES_SPECIAUX.size(),
		sans_nom.is_empty() and Es.nom("maitrise_bonus") == "Maîtrise gagnée", ", ".join(sans_nom))
	P.reinitialiser()
	# --- Passif Lame vive : voir aussi test_lame_vive.gd ---
	P.reinitialiser()
	print("\n%d tests OK, %d échec(s)." % [ok, echecs.size()])
	quit(1 if echecs.size() > 0 else 0)


func _json(nom: String) -> Variant:
	return JSON.parse_string(FileAccess.get_file_as_string("res://donnees/%s.json" % nom))


## Les clés des blocs « combat » et « speciaux » des données.
func _cles_speciales(o: Variant, cles: Dictionary) -> void:
	if o is Dictionary:
		for k in o:
			if str(k) in ["combat", "speciaux"] and o[k] is Dictionary:
				for kk in o[k]:
					cles[str(kk)] = true
			_cles_speciales(o[k], cles)
	elif o is Array:
		for x in o:
			_cles_speciales(x, cles)


# --- P-68 : chaque source d'effet ---

## Effets connus pour ne pas s'appliquer ou ne pas s'afficher : « source:clé » (correction à faire, SUIVI).
const A_CORRIGER := []  # P-144 et P-145 corrigés le 02/12 : plus rien à corriger


## Ce qu'on compare d'une fiche : stats, effets spéciaux, bonus d'élément, éléments.
func _signature(f: Dictionary) -> Dictionary:
	var s := {}
	for k in ["pv_max", "attaque", "defense", "magie", "resistance", "vitesse", "precision", "esquive", "critique", "degats_crit", "parade", "volonte"]:
		s[k] = snappedf(float(f.get(k, 0.0)), 0.001)
	for k in f.get("speciaux", {}):
		s["sp:" + str(k)] = snappedf(float(f.speciaux[k]), 0.001)
	for k in f.get("bonus_elements", {}):
		s["el:" + str(k)] = snappedf(float(f.bonus_elements[k]), 0.001)
	s["elements"] = str(f.get("elements", []))
	return s


func _differe(a: Dictionary, b: Dictionary) -> PackedStringArray:
	var d: PackedStringArray = []
	for k in a.keys() + b.keys():
		if str(a.get(k, 0.0)) != str(b.get(k, 0.0)) and not k in d:
			d.append(str(k))
	return d


## Le nom d'un effet ou d'une stat est connu de l'interface.
func _a_un_nom(cle: String, Es, C) -> bool:
	var k := cle.trim_suffix("_pct")
	if Es.TEXTES.has(cle) or Es.TEXTES.has(k) or C.NOMS_STATS.has(k) or C.NOMS_STATS.has(cle):
		return true
	if k.begins_with("degats_"):
		return true  # dégâts d'élément : section « Par élément » du menu Équipe
	return false


## Note le résultat d'un effet : appliqué (la fiche change) et nommé (texte à l'écran).
func _noter(source: String, cle: String, change: bool, nomme: bool, muets: Dictionary, detail := "") -> void:
	var id := "%s:%s" % [source, cle]
	if change and nomme:
		return
	if id in A_CORRIGER:
		print("À CORRIGER  %s (%s%s)" % [id, "ne s'applique pas" if not change else "sans nom à l'écran", (", " + detail) if detail != "" else ""])
		return
	muets[id] = ("ne s'applique pas" if not change else "sans nom à l'écran") + ((" · " + detail) if detail != "" else "")


func _toutes_les_sources(P, V, C, Es) -> void:
	var D = load("res://scripts/systeme/donnees.gd")
	var Al = load("res://scripts/systeme/alignement.gd")
	var h := "kael"
	var muets := {}
	# Passifs (voies.json) : mods (stats) et combat (effets spéciaux).
	P.reinitialiser()
	var base := _signature(V.fiche(h))
	var passifs: Dictionary = D.valeur("voies", "passifs", {})
	var nb_passifs := 0
	for pid in passifs:
		var pa: Dictionary = passifs[pid]
		var cles: Array = pa.get("mods", {}).keys() + pa.get("combat", {}).keys()
		if cles.is_empty():
			continue
		nb_passifs += 1
		V.etat(h)["passifs"] = [pid]
		var d := _differe(base, _signature(V.fiche(h)))
		for k in pa.get("mods", {}):
			_noter("passif " + str(pid), str(k), str(k) in d, _a_un_nom(str(k), Es, C), muets)
		for k in pa.get("combat", {}):
			_noter("passif " + str(pid), str(k), ("sp:" + str(k)) in d, _a_un_nom(str(k), Es, C), muets)
	V.etat(h)["passifs"] = []
	verifier("P-68 · Passifs de voies.json : chaque effet (%d passifs) change la fiche et a un nom" % nb_passifs,
		nb_passifs >= 30 and muets.keys().filter(func(x): return str(x).begins_with("passif")).is_empty(),
		", ".join(muets.keys().filter(func(x): return str(x).begins_with("passif")).slice(0, 6)))
	# Serments (Bon).
	P.reinitialiser()
	base = _signature(V.fiche(h))
	var serments: Dictionary = Al.regles("serments").get("liste", {})
	for sid in serments:
		P.etat_heros(h)["serments"] = [sid]
		var d := _differe(base, _signature(V.fiche(h)))
		for k in serments[sid].get("combat", {}):
			_noter("serment " + str(sid), str(k), ("sp:" + str(k)) in d, _a_un_nom(str(k), Es, C), muets)
	P.etat_heros(h)["serments"] = []
	verifier("P-68 · Serments : chaque bonus (%d serments) change la fiche et a un nom" % serments.size(),
		serments.size() >= 3 and muets.keys().filter(func(x): return str(x).begins_with("serment")).is_empty(),
		", ".join(muets.keys().filter(func(x): return str(x).begins_with("serment")).slice(0, 6)))
	# Marques (Chaos).
	P.reinitialiser()
	base = _signature(V.fiche(h))
	var marques: Dictionary = Al.regles("emprise").get("marques", {})
	for mid in marques:
		if str(mid).begins_with("_"):
			continue
		P.etat_heros(h)["marques"] = [mid]
		var d := _differe(base, _signature(V.fiche(h)))
		for k in marques[mid].get("mods", {}):
			_noter("marque " + str(mid), str(k), str(k) in d, _a_un_nom(str(k), Es, C), muets)
		for k in marques[mid].get("combat", {}):
			_noter("marque " + str(mid), str(k), ("sp:" + str(k)) in d, _a_un_nom(str(k), Es, C), muets)
	P.etat_heros(h)["marques"] = []
	verifier("P-68 · Marques du Chaos : chaque effet (%d marques) change la fiche et a un nom" % marques.size(),
		muets.keys().filter(func(x): return str(x).begins_with("marque")).is_empty(),
		", ".join(muets.keys().filter(func(x): return str(x).begins_with("marque")).slice(0, 6)))
	# Équilibre (Neutre) : effets toujours là pour un héros Neutre.
	P.reinitialiser()
	var fn: Dictionary = V.fiche(h)
	var neutre := str(P.alignement(h)) == "neutre"
	verifier("P-68 · Équilibre (héros Neutre) : Moral protégé et faces Bon / Chaos dans la fiche",
		not neutre or (float(fn.get("speciaux", {}).get("equilibre_moral", 0.0)) > 0.0 and float(fn.get("speciaux", {}).get("equilibre_faces", 0.0)) > 0.0
			and _a_un_nom("equilibre_moral", Es, C) and _a_un_nom("equilibre_faces", Es, C)), str(fn.get("speciaux", {})))
	# Équipement (objets.json) : chaque pièce change la fiche du héros qui la porte (stats, effets, élément).
	P.reinitialiser()
	V.etat(h).equipement = {}
	base = _signature(V.fiche(h))
	var objets: Dictionary = D.table("objets", "objets")
	var nb_pieces := 0
	for oid in objets:
		var o: Dictionary = objets[oid]
		var eq: Dictionary = o.get("equipement", {})
		if eq.is_empty() or str(oid).contains("~") or eq.get("creature", false):
			continue
		var em := str(eq.get("emplacement", ""))
		if em == "accessoire":
			em = "accessoire_1"
		if not em in V.EMPLACEMENTS:
			continue
		nb_pieces += 1
		V.etat(h).equipement = {em: str(oid)}
		var d := _differe(base, _signature(V.fiche(h)))
		for k in eq.get("stats", {}):
			if float(eq.stats[k]) != 0.0:
				_noter("objet " + str(oid), str(k), str(k) in d, _a_un_nom(str(k), Es, C), muets)
		var cb: Dictionary = o.get("combat", eq.get("combat", {}))
		for k in cb:
			_noter("objet " + str(oid), str(k), ("sp:" + str(k)) in d or d.size() > 0, _a_un_nom(str(k), Es, C), muets)
	V.etat(h).equipement = {}
	var m_obj: Array = muets.keys().filter(func(x): return str(x).begins_with("objet"))
	verifier("P-68 · Équipement d'objets.json : chaque stat et effet (%d pièces) change la fiche et a un nom" % nb_pieces,
		nb_pieces >= 150 and m_obj.is_empty(), "%d muets : %s" % [m_obj.size(), ", ".join(m_obj.slice(0, 6))])
	# Affixes (artisanat.json) : une pièce de test portant l'affixe au plafond.
	P.reinitialiser()
	V.etat(h).equipement = {}
	var affixes: Dictionary = D.valeur("artisanat", "affixes", {})
	var gabarits := {"arme": "epee_fer", "accessoire": "anneau_seve", "corps": "broigne", "tete": "casque_fer", "main_gauche": "bouclier_bois"}
	var nb_aff := 0
	for k in affixes:
		var ems: Array = affixes[k].get("emplacements", [])
		var em := ""
		for e2 in ems:
			if gabarits.has(str(e2)) and not D.entree("objets", "objets", gabarits[str(e2)]).is_empty():
				em = str(e2)
				break
		if em == "":
			continue
		nb_aff += 1
		var piece: Dictionary = D.entree("objets", "objets", gabarits[em]).duplicate(true)
		var tid := "essai_affixe~%s" % k
		var valeur := float(affixes[k].get("plafond", 0.1))
		piece.equipement["affixes"] = {k: valeur if str(k).ends_with("_pct") else maxf(1.0, round(valeur))}
		D.ajouter("objets", "objets", tid, piece)
		var place := "accessoire_1" if em == "accessoire" else em
		V.etat(h).equipement = {place: gabarits[em]}
		var sans := _signature(V.fiche(h))
		V.etat(h).equipement = {place: tid}
		var d := _differe(sans, _signature(V.fiche(h)))
		# Nommé : chaque clé que l'affixe change dans la fiche a son nom à l'écran.
		var nomme := not d.is_empty()
		for x in d:
			if not _a_un_nom(str(x).trim_prefix("sp:").trim_prefix("el:"), Es, C) and not str(x).begins_with("el:"):
				nomme = false
		_noter("affixe", str(k), not d.is_empty(), nomme, muets, ", ".join(d))
	V.etat(h).equipement = {}
	var m_aff: Array = muets.keys().filter(func(x): return str(x).begins_with("affixe"))
	verifier("P-68 · Affixes d'artisanat.json : chaque affixe (%d) change la fiche et a un nom" % nb_aff,
		nb_aff >= 20 and m_aff.is_empty(), "%d muets : %s" % [m_aff.size(), ", ".join(m_aff.slice(0, 8))])
	for id in muets:
		print("MUET  %s : %s" % [id, muets[id]])
