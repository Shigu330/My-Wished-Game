extends RefCounted
## Empire (donnees/empire.json) : l'Empire des Cendres réagit au sort des gardiens.
## - Gardien Libéré : son escalier n'est plus gardé, une relève impériale monte et tient le haut des marches.
## - Gardien Honoré : il bloque l'escalier des soldats, ni relève ni chasseurs à l'étage au-dessus.
## - Gardien Absorbé : l'Empire a peur. Il envoie des chasseurs d'Appelés aux étages suivants, et ses
##   soldats deviennent plus brutaux (plus de dégâts, moins de PV) à chaque gardien absorbé.
## - Révolte de l'étage 3 menée jusqu'au bout : représailles, l'étage 4 est renforcé.

const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Arrondi := preload("res://scripts/systeme/arrondi.gd")


static func etages() -> Dictionary:
	return Donnees.table("empire", "etages")


## Sort du gardien qui garde l'escalier menant à cet étage (« libere », « honore », « absorbe » ou « »).
static func sort_dessous(id_etage: String) -> String:
	return str(Partie.drapeaux.get(str(etages().get(id_etage, {}).get("gardien", "")), ""))


## L'étage dont l'escalier débouche dans cette zone, ou « ».
static func etage_escalier(zone: String) -> String:
	var t := etages()
	for id in t:
		if str(t[id].get("zone_escalier", "")) == zone:
			return str(id)
	return ""


## L'étage dont les chasseurs rôdent dans cette zone, ou « ».
static func etage_chasseurs(zone: String) -> String:
	var t := etages()
	for id in t:
		if str(t[id].get("chasseurs", {}).get("zone", "")) == zone:
			return str(id)
	return ""


## Une relève monte : le gardien d'en dessous a été libéré.
static func releve_active(id_etage: String) -> bool:
	return sort_dessous(id_etage) == "libere"


## Des chasseurs d'Appelés rôdent : un gardien d'un étage inférieur a été absorbé, et le gardien
## d'en dessous n'est pas honoré (il les bloquerait).
static func chasseurs_actifs(id_etage: String) -> bool:
	if sort_dessous(id_etage) == "honore":
		return false
	var num := int(id_etage.get_slice("_", 1))
	for k in mini(num - 1, Partie.SORTS_GARDIENS.size()):
		if str(Partie.drapeaux.get(Partie.SORTS_GARDIENS[k], "")) == "absorbe":
			return true
	return false


static func represailles() -> Dictionary:
	return Donnees.valeur("empire", "represailles", {})


static func represailles_actives() -> bool:
	return bool(Partie.drapeaux.get(str(represailles().get("drapeau", "represailles_etage_4")), false))


## Nombre de gardiens absorbés qui rendent l'Empire brutal (borné).
static func niveau_brutal() -> int:
	var b: Dictionary = Donnees.valeur("empire", "brutal", {})
	return mini(Partie.compter_sorts("absorbe"), int(b.get("max_absorbes", 5)))


## Un groupe de soldats impériaux ordinaires (pas un boss, pas une bête de chasse).
static func groupe_imperial(groupe: Dictionary) -> bool:
	if groupe.get("boss", false) or groupe.get("trophee", false) or groupe.get("sauvage", false):
		return false
	for e in groupe.get("ennemis", []):
		var id = e.get("id", "") if e is Dictionary else e
		if str(id) != "" and str(Donnees.entree("combattants", "combattants", str(id)).get("apparence", "")) == "soldat":
			return true
	return false


## Applique la brutalité aux fiches d'un groupe impérial. Rend vrai si quelque chose a changé.
static func rendre_brutal(groupe: Dictionary, fiches: Array) -> bool:
	var n := niveau_brutal()
	if n <= 0 or not groupe_imperial(groupe):
		return false
	var par: Dictionary = Donnees.valeur("empire", "brutal", {}).get("par_absorbe", {})
	for d in fiches:
		if d.get("sauvage", false):
			continue
		for st in par:
			if d.has(st):
				d[st] = Arrondi.stat_pct(float(d[st]), float(par[st]) * n)  # P-144 : le renfort compte toujours
		if d.has("pv_max") and d.has("pv"):
			d.pv = mini(int(d.pv), int(d.pv_max))
		d.role = "%s · brutal" % d.get("role", "")
	return true


## Ce que l'Empire fait en ce moment, pour le journal : [texte, ...]. Vide tant qu'aucun gardien n'a de sort.
static func journal() -> Array:
	var lignes: Array = []
	var n := niveau_brutal()
	if n > 0:
		var par: Dictionary = Donnees.valeur("empire", "brutal", {}).get("par_absorbe", {})
		lignes.append("Plus brutal : %d gardien(s) absorbé(s). Ses soldats ordinaires ont ATQ et MAG +%d %%, mais PV −%d %%." % [
			n, int(round(float(par.get("attaque", 0.0)) * n * 100.0)), int(round(-float(par.get("pv_max", 0.0)) * n * 100.0))])
	var t := etages()
	var chasses: Array = []
	for id in t:
		var nom_e := str(Donnees.table("etages", "etages").get(id, {}).get("nom", id))
		var nom_g := str(t[id].get("nom_gardien", "le gardien"))
		match sort_dessous(str(id)):
			"libere":
				lignes.append("%s : %s est libre, son escalier n'est plus gardé. Une relève impériale tient le haut des marches." % [nom_e, nom_g])
			"honore":
				lignes.append("%s : %s bloque l'escalier des soldats. Ni relève ni chasseurs à cet étage." % [nom_e, nom_g])
		if chasseurs_actifs(str(id)):
			chasses.append(str(id).get_slice("_", 1))
	if not chasses.is_empty():
		lignes.append("Des chasseurs d'Appelés rôdent à l'étage %s." % ", ".join(chasses) if chasses.size() == 1 else "Des chasseurs d'Appelés rôdent aux étages %s." % ", ".join(chasses))
	if represailles_actives():
		lignes.append("%s : la garnison est doublée en représailles de la révolte des Cavés." % str(Donnees.table("etages", "etages").get("etage_4", {}).get("nom", "Étage 4")))
	return lignes
