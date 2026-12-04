extends Node3D
## Arène de combat, couche socle : constantes, variables et signaux partagés par toutes les couches.
## L'arène est découpée en couches qui s'étendent l'une l'autre (SUIVI P-47, audit A-12) :
## arene_base → arene_interface → arene_visuels → arene_gardiens → arene_regles → arene_menus → arene.
## Une couche n'appelle que ce qui est défini dans sa couche ou au-dessous. Les rares appels vers le
## haut passent par un « talon » vide, redéfini dans la couche du dessus (commentaire « Talon »).

const FicheCompetence := preload("res://scripts/systeme/fiche_competence.gd")
const Elements := preload("res://scripts/combat/elements.gd")
const Combattant := preload("res://scripts/combat/combattant.gd")
const Regles := preload("res://scripts/combat/regles.gd")
const Partie := preload("res://scripts/systeme/partie.gd")
const Donnees := preload("res://scripts/systeme/donnees.gd")
const Empire := preload("res://scripts/systeme/empire.gd")
const Outils := preload("res://scripts/systeme/outils.gd")
const Creature := preload("res://scripts/creatures/creature.gd")
const Rencontres := preload("res://scripts/combat/rencontres.gd")
const IA := preload("res://scripts/combat/ia.gd")
const Controles := preload("res://scripts/systeme/controles.gd")
const Options := preload("res://scripts/systeme/options.gd")
const Voies := preload("res://scripts/systeme/voies.gd")
const SHADER_TOON := preload("res://shaders/toon.gdshader")
const SHADER_CONTOUR := preload("res://shaders/contour.gdshader")


# Palette de l'interface : celle de la Charte du Reliquaire (donnees/charte.json), lue au début du combat
# (audit I-2) : elle suit donc le mode contraste élevé et les mods qui changent la charte.
const Charte := preload("res://scripts/systeme/charte.gd")
const Icones := preload("res://scripts/interface/icones.gd")
const Alterations := preload("res://scripts/interface/alterations.gd")
const InfobulleRiche := preload("res://scripts/interface/infobulle.gd")
const PanneauInfobulle := preload("res://scripts/interface/panneau_infobulle.gd")
const Alignement := preload("res://scripts/systeme/alignement.gd")
const BoiteChoix := preload("res://scripts/systeme/boite_choix.gd")
const Etages := preload("res://scripts/monde/etages.gd")
const Personnages := preload("res://scripts/monde/personnages.gd")
const Modeles := preload("res://scripts/monde/modeles.gd")
const Sons := preload("res://scripts/systeme/sons.gd")
const EvolutionVisuel := preload("res://scripts/combat/evolution_visuel.gd")
const Artisanat := preload("res://scripts/systeme/artisanat.gd")
var C_FOND := Color(Charte.couleur("pierre"), 0.92)
var C_FOND_CLAIR := Color(Charte.couleur("pierre_claire"), 0.95)
var C_BRONZE := Charte.couleur("or").darkened(0.31)  # or éteint (filets au repos)
var C_OR := Charte.couleur("or")
var C_OR_PALE := Charte.couleur("or_pale")
var C_TEXTE := Charte.couleur("ivoire")
var C_GRIS := Charte.couleur("brume")
var C_ALLIE := Charte.couleur("cristal")
var C_ENNEMI := Charte.couleur("empire")  # sang impérial
var C_MORAL := Charte.couleur("moral")
const EffetsSorts := preload("res://scripts/combat/effets_sorts.gd")
var C_BUFF := Charte.couleur("bonus")
var C_DEBUFF := Charte.couleur("malus")
var C_FUSION := Charte.couleur("fusion")  # cristal vif : jauge et fusion

## Une action validée : {acteur, competence, cible} (acteur et cible = index dans combattants).
## Toutes les actions passent par soumettre_action(), qu'elles viennent de l'écran,
## d'un autre joueur (plus tard, en ligne) ou de l'IA : c'est ce qui permettra la coop et le PvP.
signal _action_validee(action: Dictionary)

## Moteur de combat (C-1) : l'état et les règles, sans nœud ni écran. L'arène l'affiche.
const MoteurCombat := preload("res://scripts/combat/moteur_combat.gd")
var moteur = MoteurCombat.new()
## Composition du combat (qui se bat, avec quelles fiches), sans nœud : partagée avec le simulateur (C-1 lot 3).
const Composition := preload("res://scripts/combat/composition.gd")
var composition = Composition.new(moteur)
## Hasard du combat à graine connue : même graine + mêmes actions = même combat. Il vit dans le moteur.
var rng: RandomNumberGenerator:
	get:
		return moteur.rng
	set(v):
		moteur.rng = v
var graine := 0
## Compétences, héros et ennemis : lus dans donnees/*.json (voir docs/MODDING.md). Les compétences vivent dans le moteur.
var COMPETENCES: Dictionary:
	get:
		return moteur.competences
	set(v):
		moteur.competences = v
## Actions jouées dans l'ordre (pour rejouer ou synchroniser un combat) : tenues dans le moteur.
var historique: Array:
	get:
		return moteur.historique
	set(v):
		moteur.historique = v

## Les combattants vivent dans le moteur ; l'arène les lit et les affiche.
var combattants: Array:
	get:
		return moteur.combattants
	set(v):
		moteur.combattants = v
var _fini := false
## Combattant dont c'est le tour : tenu dans le moteur (une règle en a besoin, la Vapeur).
var _actif:
	get:
		return moteur.actif
	set(v):
		moteur.actif = v
var _ordre_box: HBoxContainer
var _menu: VBoxContainer
var _titre_menu: Label
var _journal: RichTextLabel
var _fiche: RichTextLabel
var _fiche_panneau: PanelContainer
var _banniere: Label
var _lignes_journal: PackedStringArray = []
var _cartes := {}  # combattant -> {panneau, barre, pv, effets}
var _anneau_actif: MeshInstance3D
var _anneau_cible: MeshInstance3D
var _liste_ennemis: VBoxContainer
## Hauteur du bandeau de l'équipe, en bas de l'écran.
const HAUTEUR_BANDEAU := 132.0
## Fortune (Règles du Pacte) : points de relance restants par héros pour ce combat (sa créature y puise aussi).
var fortune: Dictionary:
	get:
		return moteur.fortune
	set(v):
		moteur.fortune = v
signal _fortune_choisie(oui: bool)


# --- Déroulement ---

## Jauge de tour (Règles du Pacte) : chaque instant, jauge += VIT ; à 1000, on joue et on repart à 0.
const JAUGE_TOUR := MoteurCombat.JAUGE_TOUR
## Actions de base, pour tous (héros et créatures) : Se défendre et Passer.
const ACTIONS_COMMUNES := MoteurCombat.ACTIONS_COMMUNES

## Objet du sac : un héros seulement (pas une créature), sur un allié debout, s'il en reste.
var _gardiens_appeles: Array = []


# --- Gardiens (boss) : phases, repousse, renforts ---
# Tout est décrit dans combattants.json › <gardien> › gardien :
#   phases : [{nom, seuil (part des PV où la phase commence), repousse (part des PV max
#            regagnée au début de son tour), repousse_renforts (tant qu'un renfort vit),
#            competences, renforts: [ids], texte}]
#   solo : {repousse_facteur, renforts_max} pour un héros seul.

## Embrasement (choix de jonathan du 30/11, SUIVI P-35) : un combat de gardien ne dure jamais sans fin.
## Passé un certain temps de combat, la repousse du gardien s'arrête, et à chacun de ses tours suivants il gagne
## « bonus_par_tour » d'Attaque et de Magie, cumulés. Le combat finit toujours, et il devient plus dur,
## jamais plus facile. Le temps se compte en tours d'un combattant de Vitesse 10 (« apres_tours ») : un
## gardien rapide joue plus souvent, il lui faut donc plus de tours (Haute-Aile, Vitesse 20 : deux fois plus).
## Réglable par gardien : combattants.json › <gardien> › gardien › embrasement.
const EMBRASEMENT := MoteurCombat.EMBRASEMENT
const VITESSE_REFERENCE := MoteurCombat.VITESSE_REFERENCE


# --- Expérience et apprentissage (après une victoire) ---

signal _choix_fin(valeur: String)


# --- Fusion héros + créature (donnees/fusion.json) ---
# La jauge se remplit quand le héros ou sa créature frappe, est frappé ou soigne. Pleine, le héros
# fusionne au début de son tour (sans perdre le tour) : la créature se fond en lui pendant 3 actions.
# Le couple de rôles (Voie principale du héros + rôle de la créature) choisit la fusion.

## Fusion : état tenu par le moteur (id du héros -> points ; id du héros -> {creature, cle, nom}).
var _jauge_fusion: Dictionary:
	get:
		return moteur.jauge_fusion
	set(v):
		moteur.jauge_fusion = v
var _fusions: Dictionary:
	get:
		return moteur.fusions
	set(v):
		moteur.fusions = v


# --- Menus ---

## Catégories du menu de combat, dans l'ordre (comme les commandes d'un FF : on choisit le genre, puis l'action).
const CATEGORIES := ["Attaques", "Sorts", "Soins", "Soutien", "Entraves", "Défense"]
const SENS_CATEGORIES := {
	"Attaques": "Coups physiques : ATQ contre la DÉF de la cible. La mêlée ne vise que la rangée avant tant qu'elle tient.",
	"Sorts": "Sorts : MAG contre la RÉS de la cible. Portée à distance.",
	"Soins": "Soins et relevés : rendent des PV (MAG), relèvent un allié à terre.",
	"Soutien": "Bonus pour soi ou les alliés : stats, jauge, moral, boucliers.",
	"Entraves": "Malus et statuts sur l'ennemi : stats, jauge, sommeil, paralysie, confusion, silence, aveuglement.",
	"Défense": "Se protéger : se défendre, lever sa Garde, provoquer, passer son tour.",
}
## Catégorie ouverte dans le menu (« » : la liste des catégories).
var _cat_menu := ""

## Retour au menu précédent (Échap, B, clic droit). Vide = pas de retour possible.
var _retour := Callable()

## Combattant dont le menu d'actions est ouvert (pour les raccourcis), sinon null.
var _c_au_menu = null

## Vitesse ×2 et combat automatique (gardés dans les options).
var _auto := false
## P-14 « Répéter le tour » : dernier ordre de chaque combattant (index → action), mode actif, qui a déjà rejoué.
var _derniers_ordres := {}
var _repeter := false
var _repetes := {}
## Besace : objets déjà utilisés ce combat, par héros et par objet (« héros|objet » → nombre).
var _besace_utilises := {}

## Combat automatique sans issue (l'ennemi regagne tout ce qu'on lui prend, on se soigne en boucle) :
## après AUTO_TOURS_SANS_PROGRES tours sans que les PV ennemis descendent sous leur plus bas,
## l'automatique rend la main au joueur. Confort seulement : rien ne change dans le combat.
const AUTO_TOURS_SANS_PROGRES := 12
var _auto_pv_min := INF
var _auto_sans_progres := 0


# --- Visuels 3D ---

## Ressenti d'un coup : un très court arrêt sur image (plus long sur un critique),
## et sur un critique une petite secousse de la caméra (coupée par « tremblements réduits »).
var _camera: Camera3D
var _arret_en_cours := false


# --- Interface (maquette « Écran de combat » de la Charte du Reliquaire) ---
#
# En haut : le lieu et le tour à gauche, les 8 prochains tours au centre, la fiche de la cible
# à droite (multiplicateurs par élément), puis les autres ennemis.
# En bas : la liste d'actions à gauche (couleur de l'élément) avec la prévision au-dessus,
# le journal au centre, l'équipe à droite. La touche « carte » (Tab) ouvre le calcul complet.

var _zone_info: Label
var _apercu_panneau: PanelContainer
var _apercu_style: StyleBoxFlat
var _apercu_titre: Label
var _apercu_icone: TextureRect
var _apercu_lignes: GridContainer
var _apercu_desc: RichTextLabel
var _cible_panneau: PanelContainer
var _cible_style: StyleBoxFlat
var _cible_nom: Label
var _cible_niv: Label
var _cible_pastilles: HFlowContainer
var _cible_pv: Label
var _cible_barre: ProgressBar
var _cible_barre_style: StyleBoxFlat
var _cible_res: HFlowContainer
var _cible_alterations: HFlowContainer
var _cible_actuelle = null
var _aide: Label
var _details := false
var _nb_tours := 0
## Échos des gardiens (groupes.json › echo) : de quoi juger la condition à la fin du combat.
var _echo := {}
var _echo_objets := 0
var _echo_soins := 0
var _echo_ko := false
## Charges de gardien brisées (condition d'Écho) : comptées par le moteur.
var _echo_charges: int:
	get:
		return moteur.charges_brisees
	set(v):
		moteur.charges_brisees = v
var _echo_tours := 0
## Défis de Maîtrise (donnees/defis.json) : ce que chaque combattant a fait, par id.
var _suivi := {}

## Initiales d'un jeton d'ordre : « K », « Ro » pour une créature, « É·A » pour l'éclaireur A.
var _miniatures := {}
var _rond: Shader

## Ordre des tours au survol d'une compétence qui change le prochain tour du lanceur
## (compétence lourde, « jauge_lanceur ») : la barre montre l'ordre qu'on aurait APRÈS l'action.
var _ordre_titre: Label
var _ordre_apercu := false
