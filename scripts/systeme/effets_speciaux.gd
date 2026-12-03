extends RefCounted
## Les effets spéciaux d'un combattant (fiche › speciaux : passifs, objets, panoplies, alignement),
## en clair : nom, valeur et ce qu'ils font. Sert à la fiche de stats complète (SUIVI P-69).
## Chaque clé lue par l'arène dans « speciaux » doit avoir sa ligne ici (tests/test_effets_affiches.gd).
## Format : [nom, forme de la valeur, sens]. Forme : « pct » (0,1 = 10 %), « plat » (nombre),
## « oui » (effet actif, sans valeur).

const TEXTES := {
	"allonge": ["Allonge", "pct", "ses coups au corps à corps atteignent la rangée arrière, à ce pourcentage des dégâts"],
	"attaque_elementaire": ["Lame vive", "oui", "son attaque de base prend l'élément du héros"],
	"buffs_plus": ["Bonus prolongés", "plat", "tours de plus aux bonus qu'il lance sur un allié"],
	"chance_objet": ["Chance d'objet", "pct", "chance d'objet en plus après un combat"],
	"couverture": ["Couverture", "pct", "part des coups portés à un allié sous 30 % de ses PV qu'il encaisse à sa place"],
	"defense_avant": ["Jamais en arrière", "pct", "DÉF en plus tant qu'il est en rangée avant"],
	"degats_bonus": ["Dégâts en plus", "pct", "dégâts infligés en plus"],
	"double_frappe": ["Double frappe", "pct", "chance que son attaque de base frappe deux fois"],
	"drain_bonus": ["Drains renforcés", "pct", "PV rendus en plus par ses drains"],
	"echo": ["Écho", "pct", "chance qu'un sort magique à cible unique se relance seul, à 50 % de puissance"],
	"equilibre_faces": ["Faces Bon / Chaos", "plat", "fois par combat où il peut lancer la face Bon ou Chaos d'une compétence"],
	"equilibre_moral": ["Équilibre", "pct", "Moral perdu en moins"],
	"faces_bonus": ["Double face", "plat", "face Bon ou Chaos de plus par combat"],
	"faim": ["Faim", "pct", "de ses PV max rendus à chaque ennemi qu'il abat"],
	"furie": ["Furie", "oui", "sous 50 % de ses PV : ATQ +30 % 3 tours et ne tombe pas sous 1 PV pendant 2 tours (une fois)"],
	"garde_adverse": ["Brise-garde", "pct", "Garde de la cible en moins contre ses coups"],
	"immunite_moral": ["Cœur d'acier", "oui", "ne peut être ni Ébranlé ni paniquer"],
	"jauge_depart": ["Départ rapide", "plat", "points de jauge de tour au début du combat (on joue à 1000)"],
	"jauge_fusion": ["Lien profond", "pct", "jauge de fusion gagnée en plus"],
	"lourde_reduite": ["Fil de cristal", "pct", "retard des compétences lourdes en moins"],
	"maitrise_bonus": ["Maîtrise gagnée", "pct", "Maîtrise de Voie gagnée en plus à chaque combat"],
	"moral_affixe": ["Moral protégé", "pct", "Moral perdu en moins"],
	"moral_voisins": ["Cœur ferme", "pct", "Moral perdu en moins pour toute sa rangée"],
	"objets_mult": ["Dosage", "pct", "effet en plus des objets qu'il utilise en combat"],
	"parole_gardee": ["Parole gardée", "oui", "un Serment rompu ne coûte qu'un combat de pénitence au lieu de trois"],
	"perforation": ["Perforation", "pct", "DÉF ou RÉS de la cible ignorée"],
	"poings_nus": ["Poings nus", "plat", "Critique en plus sans arme"],
	"possede": ["Possession", "plat", "chance (en %) d'agir seul à chaque tour, Emprise au plus haut"],
	"possession_maitrisee": ["Faim maîtrisée", "oui", "possédé, il n'agit seul que 5 % des tours au lieu de 10 %"],
	"presence": ["Présence", "pct", "Moral perdu en moins pour toute l'équipe"],
	"reduc_magique": ["Peau runique", "pct", "dégâts magiques reçus en moins"],
	"regen_permanent": ["Repousse", "pct", "de ses PV max regagnés à chaque tour"],
	"renaissance": ["Renaissance", "pct", "de ses PV quand il revient à la vie, une fois par combat"],
	"second_souffle": ["Second souffle", "plat", "points de jauge de tour après avoir abattu un ennemi"],
	"soin_bas": ["Nul ne tombe seul", "pct", "soins en plus sur un allié sous 30 % de ses PV"],
	"soin_moral": ["Économe", "plat", "Moral rendu à l'allié par chacun de ses soins"],
	"soin_repousse": ["Sève-Mère", "pct", "de ses PV max regagnés par tour (2 tours) par l'allié qu'il soigne"],
	"soins_donnes": ["Soins donnés", "pct", "soins donnés en plus"],
	"soins_recus": ["Soins reçus", "pct", "soins reçus en plus"],
	"tenir_bon": ["Tenir bon", "oui", "une fois par combat, un coup mortel le laisse à 1 PV"],
	"vision": ["Vision", "plat", "tours vus à l'avance dans l'ordre des tours (8 sans lui)"],
	"volume": ["Discrétion", "plat", "bruit qu'il fait en marchant (moins = moins de bêtes qui l'entendent)"],
	"perforation_pct": ["Perforation", "pct", "DÉF ou RÉS de la cible ignorée"],
}


## « Perforation : 15 % » ; une clé inconnue garde son nom brut (rien n'est caché).
static func valeur(cle: String, v: float) -> String:
	var t: Array = TEXTES.get(cle, [cle, "plat", ""])
	match str(t[1]):
		"pct":
			return "%+d %%" % int(round(v * 100.0)) if absf(v) < 10.0 else "%d" % int(round(v))
		"oui":
			return "actif"
	return ("%+d" % int(round(v))) if is_equal_approx(v, round(v)) else ("%+.2f" % v).replace(".", ",")


static func nom(cle: String) -> String:
	return str(TEXTES.get(cle, [cle])[0])


static func sens(cle: String) -> String:
	return str(TEXTES.get(cle, ["", "", ""])[2])
