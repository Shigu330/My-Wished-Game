extends RefCounted
## Carte du temps (SUIVI P-17), le calcul : lit le journal du parcours automatisé (tests/parcours_tour.gd,
## journal.txt) et range le temps de chaque étage en sections : chargement, combats ordinaires, combats
## imprévus (bête ou ronde qui engage le héros), gardien, et le reste (exploration : visite des tronçons,
## déplacements, attentes). Les blocages sont comptés à part.
## Utilisé par tests/outil_carte_temps.gd (rapport) et tests/test_outils_rapports.gd (vérification).
## Remarque : le parcours se téléporte et joue les combats en automatique ; ses durées mesurent le jeu et le
## rythme des combats, pas le temps de marche d'un joueur.

const ETAGES := 7
const GARDIENS := ["mere_racine", "ondoire", "le_mur", "fosse_molosse", "haute_aile", "coeur_orage", "ainee"]


## Lit le texte du journal et rend une ligne par étage.
static func calculer(journal: String) -> Array:
	var lignes: Array = []
	for n in range(1, ETAGES + 1):
		lignes.append({"etage": n, "debut": -1.0, "fin": -1.0, "chargement": 0.0, "combats": 0.0, "nb_combats": 0, "actions": 0,
			"imprevus": 0.0, "nb_imprevus": 0, "gardien": 0.0, "actions_gardien": 0, "blocages": 0, "troncons": 0})
	var re_t := RegEx.create_from_string("^\\[\\s*([0-9.]+) s\\] (.*)$")
	var re_etage := RegEx.create_from_string("^Étage (\\d+) chargé en ([0-9.]+) s")
	var re_troncon := RegEx.create_from_string("^Étage (\\d+), tronçon")
	var re_combat := RegEx.create_from_string("^Combat (imprévu )?(\\S+)\\s+étage (\\d+)\\D.*en ([0-9.]+) s \\((\\d+) actions\\)")
	var re_blocage := RegEx.create_from_string("^BLOCAGE.*étage (\\d+)")
	var courant := 0
	var dernier_t := 0.0
	for brut in journal.split("\n"):
		var m := re_t.search(brut.strip_edges())
		if m == null:
			continue
		var t := float(m.get_string(1))
		var txt := m.get_string(2)
		dernier_t = t
		var me := re_etage.search(txt)
		if me:
			var n := int(me.get_string(1))
			if n < 1 or n > ETAGES:
				continue
			if courant >= 1 and lignes[courant - 1].fin < 0.0:
				lignes[courant - 1].fin = t - float(me.get_string(2))
			courant = n
			lignes[n - 1].debut = t - float(me.get_string(2))
			lignes[n - 1].chargement += float(me.get_string(2))
			continue
		var mt := re_troncon.search(txt)
		if mt:
			var nt := int(mt.get_string(1))
			if nt >= 1 and nt <= ETAGES:
				lignes[nt - 1].troncons += 1
			continue
		var mc := re_combat.search(txt)
		if mc:
			var n := int(mc.get_string(3))
			if n < 1 or n > ETAGES:
				continue
			var d := float(mc.get_string(4))
			var l: Dictionary = lignes[n - 1]
			if mc.get_string(1) != "":
				l.imprevus += d
				l.nb_imprevus += 1
			elif mc.get_string(2) in GARDIENS:
				l.gardien += d
				l.actions_gardien += int(mc.get_string(5))
			else:
				l.combats += d
				l.nb_combats += 1
				l.actions += int(mc.get_string(5))
			continue
		var mb := re_blocage.search(txt)
		if mb:
			var n := int(mb.get_string(1))
			if n >= 1 and n <= ETAGES:
				lignes[n - 1].blocages += 1
			continue
		if txt.begins_with("Écran de fin") or txt.begins_with("Bilan"):
			if courant >= 1 and lignes[courant - 1].fin < 0.0:
				lignes[courant - 1].fin = t
	if courant >= 1 and lignes[courant - 1].fin < 0.0:
		lignes[courant - 1].fin = dernier_t
	for l in lignes:
		l.total = maxf(0.0, l.fin - l.debut) if l.debut >= 0.0 else 0.0
		l.exploration = maxf(0.0, l.total - l.chargement - l.combats - l.imprevus - l.gardien)
	return lignes


## Écrit carte_temps.csv et carte_temps.md dans « dossier ». Rend les deux chemins.
static func ecrire(lignes: Array, dossier: String, source := "") -> Array:
	DirAccess.make_dir_recursive_absolute(dossier)
	var cols := ["etage", "total", "chargement", "exploration", "troncons", "combats", "nb_combats", "actions", "imprevus", "nb_imprevus", "gardien", "actions_gardien", "blocages"]
	var csv := ";".join(cols) + "\n"
	for l in lignes:
		csv += ";".join(cols.map(func(c): return (str(snappedf(float(l[c]), 0.1)) if l[c] is float else str(l[c])))) + "\n"
	var f := FileAccess.open(dossier.path_join("carte_temps.csv"), FileAccess.WRITE)
	f.store_string(csv)
	f.close()
	var plus_long := 1.0
	for l in lignes:
		plus_long = maxf(plus_long, float(l.total))
	var md := "# Carte du temps par étage (SUIVI P-17)\n\n"
	if source != "":
		md += "Source : %s\n\n" % source
	md += "Parcours automatisé complet (P-10), sans fenêtre : le héros se téléporte d'un tronçon à l'autre et les combats se jouent en automatique. Les durées comparent les étages entre eux et le poids des combats ; elles ne sont pas le temps d'un joueur qui marche.\n\n"
	md += "| Étage | Total | Carte | Chargement | Exploration (tronçons) | Combats ordinaires | Combats imprévus | Gardien | Blocages |\n|---|---|---|---|---|---|---|---|---|\n"
	for l in lignes:
		var barre := ""
		for k in [["chargement", "░"], ["exploration", "▒"], ["combats", "▓"], ["imprevus", "▚"], ["gardien", "█"]]:
			barre += k[1].repeat(int(round(float(l[k[0]]) / plus_long * 30.0)))
		md += "| %d | %d s | `%s` | %d s | %d s (%d) | %d s (%d combats, %d actions) | %d s (%d) | %d s (%d actions) | %d |\n" % [l.etage, int(l.total), barre,
			int(l.chargement), int(l.exploration), l.troncons, int(l.combats), l.nb_combats, l.actions, int(l.imprevus), l.nb_imprevus, int(l.gardien), l.actions_gardien, l.blocages]
	md += "\nCarte : ░ chargement, ▒ exploration, ▓ combats ordinaires, ▚ combats imprévus, █ gardien (30 signes = l'étage le plus long).\n"
	f = FileAccess.open(dossier.path_join("carte_temps.md"), FileAccess.WRITE)
	f.store_string(md)
	f.close()
	return [dossier.path_join("carte_temps.csv"), dossier.path_join("carte_temps.md")]
