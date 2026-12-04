extends RefCounted
## Textes d'affichage des pièces d'équipement (audit du 03/12, P-2 ; SUIVI P-223, lot P-2) :
## résumé d'une pièce, nom avec sa forge, panoplie, écarts de stats. Rien que des textes lus dans
## les données : aucune règle ici (les règles restent dans voies.gd, qui renvoie vers ce fichier).

const Donnees := preload("res://scripts/systeme/donnees.gd")
const Artisanat := preload("res://scripts/systeme/artisanat.gd")

const NOMS_FAMILLES := {"epee": "Épée", "hache": "Hache", "masse": "Masse", "lance": "Lance", "dague": "Dague",
	"arc": "Arc", "baton": "Bâton", "focus": "Focus", "instrument": "Instrument", "bouclier": "Bouclier",
	"legere": "Légère", "moyenne": "Moyenne", "lourde": "Lourde", "accessoire": "Accessoire"}
const RARETES := {"commun": "Commun · fer", "soigne": "Soigné · bronze", "rare": "Rare · argent",
	"epique": "Épique · or", "relique": "Relique · cristal"}
const NOMS_STATS_COURTS := {"pv_max": "PV", "attaque": "ATQ", "defense": "DÉF", "magie": "MAG", "resistance": "RÉS", "vitesse": "VIT",
	"precision": "PRÉ", "esquive": "ESQ", "critique": "CRIT", "degats_crit": "DCRIT", "parade": "Garde", "volonte": "VOL"}


static func objet(id: String) -> Dictionary:
	return Donnees.entree("objets", "objets", id)


## Règles d'une famille d'arme (ou d'un poids d'armure) : donnees/familles.json.
static func famille(cle: String) -> Dictionary:
	var f := Donnees.entree("familles", "familles", cle)
	return f if not f.is_empty() else Donnees.entree("familles", "poids", cle)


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


static func texte_deltas(deltas: Dictionary) -> String:
	var noms := NOMS_STATS_COURTS
	var parts: PackedStringArray = []
	for s in deltas:
		var col := "9ee6b0" if deltas[s] > 0 else "f29a8f"
		parts.append("[color=#%s]%s %+d[/color]" % [col, noms.get(s, s), int(round(deltas[s]))])
	return ", ".join(parts) if not parts.is_empty() else "aucun changement"
