extends RefCounted
## Formules de combat. Tout est ici pour que l'écran puisse afficher
## exactement ce qui sera calculé (prévision = vrai calcul, sans le hasard).

## Garde (Règles du Pacte) : chance de diviser un coup par deux, 40 % au plus.
const GARDE_MAX := 40.0
const GARDE_MULT := 0.5
const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")

## Dégâts = Puissance × ATQ (ou MAG) × 2 × K / (K + DÉF (ou RÉS)) × élément.
const K_DEFENSE := 30.0
## Écart aléatoire autour de la moyenne : ±5 %.
const ECART := 0.05
## Une cible « nourrie » par l'élément récupère la moitié des dégâts bruts en PV.
const PART_NOURRIT := 0.5
## Soin = Puissance × MAG × 1,5 + 10.
const SOIN_FACTEUR := 1.5
const SOIN_FIXE := 10.0


static func prevoir(a, c, comp: Dictionary) -> Dictionary:
	var r := {"type": comp.type, "touche": 100.0, "crit": 0.0, "mult_crit": 1.0, "min": 0, "max": 0, "nourrit": false}
	match comp.type:
		"degats":
			var magique: bool = comp.get("nature", "physique") == "magique"
			r.s_att = "magie" if magique else "attaque"
			r.s_def = "resistance" if magique else "defense"
			r.att = a.stat(r.s_att)
			r.def = c.stat(r.s_def) * (1.0 - clampf(float(comp.get("ignore_res", 0.0)) + float(a.speciaux.get("perforation", 0.0)), 0.0, 1.0))
			r.reduction = K_DEFENSE / (K_DEFENSE + r.def)
			r.bonus = float(a.bonus_elements.get(comp.element, 0.0))
			# Serment « Pas de coup bas » : +10 % de dégâts.
			r.bonus += float(a.speciaux.get("degats_bonus", 0.0))
			# Nourri par un coup d'élément : la prochaine action est renforcée.
			r.bonus += a.modificateur("nourri")
			# Marque élémentaire (Évocateur) : les coups de l'élément marqué font plus ; Cataclysme frappe plus fort les cibles marquées.
			r.marque = 0.0
			var marquee := false
			for e in c.effets:
				if e.stat == "marque":
					marquee = true
					if str(e.get("element", "")) == str(comp.element):
						r.marque += float(e.valeur)
			if marquee:
				r.marque += float(comp.get("bonus_marque", 0.0))
			r.brut = comp.puissance * r.att * 2.0 * r.reduction * (1.0 + r.bonus) * (1.0 + r.marque)
			# Akupāra (tortue) et autres protections : dégâts reçus réduits.
			r.brut *= 1.0 - clampf(c.modificateur("degats_recus_moins"), 0.0, 0.9)
			# Peau runique : dégâts magiques reçus réduits.
			if magique:
				r.brut *= 1.0 - float(c.speciaux.get("reduc_magique", 0.0))
			else:
				# P-146 : règle de gardien (le Mur en Rempart) : dégâts physiques reçus réduits.
				r.brut *= 1.0 - float(c.speciaux.get("reduc_physique", 0.0))
			# P-146 : pendant sa charge annoncée (Haute-Aile en piqué), le gardien est exposé.
			if c.has_meta("charge"):
				r.brut *= 1.0 + float(c.speciaux.get("charge_vulnerable", 0.0))
			# P-146 : bêtes de l'Aînée : plus fortes contre une cible au Moral bas (Ébranlé ou Panique).
			if float(a.speciaux.get("degats_moral_bas", 0.0)) > 0.0 and c.etat_moral() != "normal":
				r.brut *= 1.0 + float(a.speciaux.degats_moral_bas)
			# Fléau de la balance : plus la cible a de PV que le lanceur, plus le coup est fort (jusqu'à ×2).
			if comp.get("balance", false):
				r.brut *= clampf(float(c.pv) / maxf(1.0, float(a.pv)), 1.0, 2.0)
			# Coup de grâce : plus fort sur une cible affaiblie.
			var ex: Dictionary = comp.get("execution", {})
			r.execution = not ex.is_empty() and float(c.pv) < c.pv_max * float(ex.get("seuil", 0.3))
			if r.execution:
				r.brut *= float(ex.get("mult", 1.5))
			# Allonge (lance, arc) : un coup au corps à corps qui passe la rangée avant debout.
			r.allonge = 1.0
			if str(comp.get("portee", "")) == "melee" and c.couvert and float(a.speciaux.get("allonge", 0.0)) > 0.0:
				r.allonge = minf(1.0, float(a.speciaux.allonge))
				r.brut *= r.allonge
			r.points = Elements.points(comp.element, c.elements) if comp.element != "neutre" else 0.0
			r.mult = Elements.multiplicateur(comp.element, c.elements)
			# Bascule (Arpenteur) : faiblesses et résistances s'inversent.
			if c.modificateur("bascule") > 0.0 and r.mult > 0.0 and r.mult != 1.0:
				r.mult = 1.0 / r.mult
			# Rune d'absorption : l'élément absorbé soigne au lieu de blesser.
			for e in c.effets:
				if e.stat == "absorbe" and str(e.get("element", "")) == str(comp.element) and str(comp.element) != "neutre":
					r.mult = -1.0
			# P-146 : pendant sa charge annoncée, un gardien « charge_sans_esquive » (Haute-Aile en piqué) n'esquive plus.
			var esq: float = 0.0 if (c.has_meta("charge") and float(c.speciaux.get("charge_sans_esquive", 0.0)) > 0.0) else c.stat("esquive")
			r.touche = clampf(a.stat("precision") + float(comp.get("precision_bonus", 0.0)) - esq, 5.0, 100.0)
			r.crit = clampf(a.stat("critique") + float(comp.get("critique_bonus", 0.0)), 0.0, 100.0)
			# Garde : contre tout coup, chance (40 % au plus) de diviser les dégâts par deux.
			r.parade = clampf(c.stat("parade"), 0.0, GARDE_MAX)
			# Masse : la Garde de la cible baisse contre ses coups.
			r.parade *= 1.0 - clampf(float(a.speciaux.get("garde_adverse", 0.0)), 0.0, 1.0)
			r.mult_crit = 1.0 + a.stat("degats_crit") / 100.0
			if r.mult < 0.0:
				r.nourrit = true
				r.min = int(round(r.brut * PART_NOURRIT))
				r.max = r.min
				r.crit = 0.0
			else:
				var moy: float = r.brut * r.mult
				r.moyenne = moy
				r.min = maxi(1, int(floor(moy * (1.0 - ECART))))
				r.max = maxi(1, int(ceil(moy * (1.0 + ECART))))
		"capture":
			# Chance d'apprivoiser une bête sauvage (vrai %, affiché tel quel).
			var cap: Dictionary = Donnees.valeur("creatures", "capture", {})
			var perdu := 1.0 - float(c.pv) / float(c.pv_max)
			var bonus_moral := 0.0
			match c.etat_moral():
				"panique":
					bonus_moral = float(cap.get("bonus_panique", 30))
				"ebranle":
					bonus_moral = float(cap.get("bonus_ebranle", 10))
			r.part_pv = perdu
			r.bonus_moral = bonus_moral
			# Sceau de Pacte : points en plus (sans sceau, un malus).
			r.sceau = str(comp.get("sceau", ""))
			r.bonus_sceau = points_sceau(r.sceau, c.elements)
			# Légendaire unique (legendaires.json) : sa propre règle, sans aide du moral, et rien sans l'objet de son épreuve.
			var lg := Donnees.entree("legendaires", "legendaires", str(c.animal))
			r.unique = bool(lg.get("unique", false))
			if r.unique:
				cap = lg.get("capture", cap)
				bonus_moral = 0.0
				r.bonus_moral = 0.0
				r.epreuve = str(lg.get("epreuve", {}).get("objet", ""))
				var P = load("res://scripts/systeme/partie.gd")
				r.epreuve_ok = r.epreuve == "" or int(P.inventaire.get(r.epreuve, 0)) > 0
				r.cap_unique = cap
			r.touche = clampf(float(cap.get("base", 10)) + float(cap.get("par_pv_perdu", 50)) * perdu + bonus_moral + r.bonus_sceau,
				float(cap.get("min", 5)), float(cap.get("max", 95)))
			if r.get("unique", false) and not r.epreuve_ok:
				r.touche = 0.0
			# Contrainte du Pacte « Pacte de sang » : une seule bête par étage.
			var refus := str(load("res://scripts/systeme/partie.gd").capture_refusee())
			if refus != "":
				r.touche = 0.0
				r.refus = refus
		"soin":
			r.att = a.stat("magie")
			r.bonus = float(a.bonus_elements.get(comp.get("element", "neutre"), 0.0)) + a.modificateur("nourri")
			# Serment « Nul ne tombe seul » : soins plus forts sur un allié sous 30 % de ses PV.
			if c != null and c.pv_max > 0 and float(c.pv) < c.pv_max * 0.3:
				r.bonus += float(a.speciaux.get("soin_bas", 0.0))
			r.min = int(round((comp.puissance * r.att * SOIN_FACTEUR + SOIN_FIXE) * (1.0 + r.bonus) * (1.0 + float(a.speciaux.get("soins_donnes", 0.0)))))
			r.max = r.min
	return r


## Points de capture d'un sceau (Voies et arsenal › Sceaux de Pacte) ; "" = à mains nues.
static func points_sceau(id_sceau: String, elements_cible: Array) -> float:
	if id_sceau == "":
		return float(Donnees.valeur("creatures", "capture", {}).get("sans_sceau", -10))
	var sc: Dictionary = Donnees.entree("objets", "objets", id_sceau).get("sceau", {})
	var p := float(sc.get("points", 0))
	if sc.has("element") and str(sc.element) in elements_cible:
		p += float(sc.get("points_element", 0))
	return p


## Tire le résultat réel à partir d'une prévision.
## rng : générateur du combat, à graine connue, pour qu'un combat puisse être rejoué
## à l'identique (indispensable pour le jeu en ligne).
static func resoudre(r: Dictionary, rng: RandomNumberGenerator) -> Dictionary:
	var res := {"touche": true, "critique": false, "montant": r.min, "pare": false}
	if r.type != "degats":
		return res
	if rng.randf() * 100.0 >= r.touche:
		res.touche = false
		res.montant = 0
		return res
	if r.nourrit:
		return res
	var m: float = r.moyenne * rng.randf_range(1.0 - ECART, 1.0 + ECART)
	if rng.randf() * 100.0 < r.crit:
		res.critique = true
		m *= r.mult_crit
	if float(r.get("parade", 0.0)) > 0.0 and rng.randf() * 100.0 < float(r.parade):
		res.pare = true
		m *= GARDE_MULT
	res.montant = maxi(1, int(round(m)))
	return res


## Explication complète d'une prévision, en BBCode, pour la fiche.
## Le détail affiché en combat, nombres à la française (« ×1,5 », SUIVI P-139).
static func detail(a, c, comp: Dictionary, r: Dictionary) -> String:
	return virgules(_detail_brut(a, c, comp, r))


## Les nombres décimaux d'un texte avec une virgule : « ×1.5 » devient « ×1,5 » (les points de phrase restent).
static func virgules(t: String) -> String:
	var re := RegEx.create_from_string("(\\d)\\.(\\d)")
	return re.sub(t, "$1,$2", true)


static func _detail_brut(a, c, comp: Dictionary, r: Dictionary) -> String:
	var t := ""
	match comp.type:
		"degats":
			var n_att: String = Combattant.NOMS_STATS[r.s_att]
			var n_def: String = Combattant.NOMS_STATS[r.s_def]
			t += "[b]Prévision sur %s[/b]\n" % c.nom
			if r.nourrit:
				t += "[color=#7fe08a]%s nourrit %s : soin de %d PV au lieu de dégâts.[/color]\n" % [Elements.nom(comp.element), c.nom, r.min]
			else:
				t += "Dégâts : [b]%d à %d[/b]" % [r.min, r.max]
				if r.crit > 0.0:
					t += "   critique : %d à %d" % [int(r.min * r.mult_crit), int(ceil(r.max * r.mult_crit))]
				t += "\n"
			t += "Touche : [b]%d %%[/b]   Critique : [b]%d %%[/b] (×%.2f)\n" % [int(r.touche), int(r.crit), r.mult_crit]
			if r.get("parade", 0.0) > 0.0:
				t += "[color=#e0b060]Garde de %s : [b]%d %%[/b] de chances de diviser les dégâts par deux.[/color]\n" % [c.nom, int(r.parade)]
			t += "[color=#a9a3b5]Calcul : %.1f × %s %.0f × 2 × %d/(%d + %s %.0f)%s%s = %.1f" % [
				comp.puissance, n_att, r.att, int(K_DEFENSE), int(K_DEFENSE), n_def, r.def,
				(" × (1 + %d %% affinité/forme)" % int(round(r.bonus * 100))) if r.bonus != 0.0 else "",
				(" × (1 + %d %% marque)" % int(round(float(r.get("marque", 0.0)) * 100))) if float(r.get("marque", 0.0)) != 0.0 else "", r.brut]
			if r.get("execution", false):
				t += "\nCible sous %d %% de ses PV : ×%.1f." % [int(float(comp.execution.get("seuil", 0.3)) * 100), float(comp.execution.get("mult", 1.5))]
			if float(comp.get("ignore_res", 0.0)) > 0.0:
				t += "\n%s ignore %d %% de la %s." % [comp.nom, int(round(float(comp.ignore_res) * 100)), n_def]
			if float(a.speciaux.get("perforation", 0.0)) > 0.0:
				t += "\nPerforation de %s : ignore %d %% de la %s." % [a.nom, int(round(float(a.speciaux.perforation) * 100)), n_def]
			if float(r.get("allonge", 1.0)) < 1.0:
				t += "\nAllonge : rangée arrière atteinte malgré la rangée avant, ×%s." % str(r.allonge).replace(".", ",")
			if float(a.speciaux.get("garde_adverse", 0.0)) > 0.0:
				t += "\nMasse : la Garde de la cible baisse de %d %%." % int(round(float(a.speciaux.garde_adverse) * 100))
			if comp.element != "neutre":
				t += "\nÉlément %s → %s : %+.1f pt → %s" % [
					Elements.nom(comp.element), ", ".join(c.elements.map(func(e): return Elements.nom(e))),
					r.points, ("nourrit" if r.nourrit else "×%.1f" % r.mult)]
			t += "\nTouche = Précision %.0f − Esquive %.0f[/color]" % [a.stat("precision"), c.stat("esquive")]
		"soin":
			t += "[b]Soin sur %s : +%d PV[/b]\n" % [c.nom, r.min]
			t += "[color=#a9a3b5]Calcul : %.1f × MAG %.0f × %.1f + %d[/color]" % [comp.puissance, r.att, SOIN_FACTEUR, int(SOIN_FIXE)]
		"capture":
			var cap: Dictionary = r.get("cap_unique", Donnees.valeur("creatures", "capture", {}))
			t += "[b]Apprivoiser %s : %d %% de réussite[/b]\n" % [c.nom, int(round(r.touche))]
			if r.get("unique", false):
				var lg := Donnees.entree("legendaires", "legendaires", str(c.animal))
				if not r.epreuve_ok:
					return t + "[color=#a9a3b5]%s[/color]" % str(lg.get("epreuve", {}).get("texte", "Il lui manque quelque chose."))
				t += "[color=#a9a3b5]Légendaire unique : la panique et l'ébranlement n'aident pas.[/color]\n"
			var nom_sc := "sans sceau" if str(r.get("sceau", "")) == "" else str(Donnees.entree("objets", "objets", str(r.sceau)).get("nom", r.sceau))
			t += "[color=#a9a3b5]Calcul : base %d %% + %d %% × PV perdus (%d %%) + moral %+d %% (%s) %+d (%s), entre %d et %d %%.[/color]" % [
				int(cap.get("base", 10)), int(cap.get("par_pv_perdu", 50)), int(round(r.part_pv * 100)), int(r.bonus_moral),
				{"normal": "normal", "ebranle": "Ébranlé", "panique": "Panique"}[c.etat_moral()], int(r.get("bonus_sceau", 0)), nom_sc,
				int(cap.get("min", 5)), int(cap.get("max", 95))]
		"effet":
			t += "[b]Effets sur %s[/b]\n" % c.nom
			for e in comp.effets:
				t += "• %s\n" % Combattant.texte_effet(e)
			t += "[color=#a9a3b5]Même effet relancé = durée rafraîchie, pas de cumul.[/color]"
	return t
