"""LA file de travaux de l'Atelier : unique pour tous les projets et toutes les origines (page, Claude, file de
nuit, lots). Un seul travail sur la carte graphique à la fois.

Une demande = {id, type, titre, projet, origine, priorite, ordre, lot, modele, params, etat, cree, debut, fin,
               resultat, message, controle, comparaison, etape, progression, reprises}
États : « en attente », « en cours », « fini », « échec », « annulé ».

Ce que la file garantit :
- UNE SEULE génération sur la carte à la fois : toute étape qui utilise la carte passe par `carte()`, un jeton
  unique. Pendant qu'il est tenu, le fichier verrou commun existe (les vieux scripts le respectent) ;
- LA CARTE N'ATTEND PAS le processeur : un travail « découpé » rend la carte dès que sa génération est finie et
  poursuit ses étapes processeur (Blender : squelette, finition, miniatures) pendant que le travail suivant
  génère. Plusieurs travaux avancent donc en même temps, mais un seul tient la carte ;
- LES MODÈLES NE SONT PAS RECHARGÉS POUR RIEN : à priorité égale, la carte va d'abord au travail qui demande le
  modèle déjà chargé (dans un lot de créatures, les images de référence se suivent, puis les formes 3D) ;
- PRIORITÉ À JONATHAN : une demande de la page passe avant celles de Claude, qui passent avant les lots ;
- LES TÂCHES DE FOND ATTENDENT LE CALME (P-119) : un contrôle par vision local ne démarre qu'après
  `vision_file_vide_s` secondes sans autre travail ; les contrôles en attente passent alors à la suite (même
  modèle), et dès qu'une autre demande veut la carte, celui qui la tient la lui rend et retourne dans la file ;
- HEURE DE FIN : l'estimation s'appuie sur les durées mesurées (temps total et temps sur la carte de chaque sorte
  de travail) et tient compte de ce qui avance en même temps ; l'occupation de la carte est mesurée et affichée ;
- REPRISE : la file est sauvegardée à chaque changement (écriture d'un coup). Au redémarrage, ce qui attendait
  attend encore et ce qui tournait REPREND (les étapes déjà faites sont gardées). Un travail interrompu trois fois
  est mis en échec, pour ne pas bloquer la file ;
- ANNULATION, même en cours : le programme lancé pour la demande est arrêté ;
- ARRÊT PROPRE : `demander_arret()` (API, CLI, bouton Quitter) ou un fichier STOP dans le dossier des projets.
  « après » laisse finir les travaux commencés ; « maintenant » les rend à la file et ils reprendront ;
- JOURNAL : chaque demande a son journal complet (noyau/journal.py)."""
import contextlib
import os
import re
import subprocess
import threading
import time
import traceback
import uuid

from . import controle, journal, materiel, outils, projets, registre, simulation, vision
from .config import C
from .outils import IMAGES, SANS_FENETRE
from .stockage import ecrire_json, lire_json, modifier_json

FICHIER = os.path.join(C["projets"], "file.json")
FICHIER_STOP = os.path.join(C["projets"], "STOP")
FICHIER_DUREES = os.path.join(C["projets"], "durees_file.json")  # durées mesurées par sorte de travail (P-119)
TYPE_MODELE = {"image": "image", "sol": "image", "modele3d": "modele3d", "squelette": "squelette",
               "musique": "musique", "bruitage": "bruitage",
               "parties": "parties"}  # type de travail -> type de modèle du registre
ORIGINES = ("page", "Claude", "nuit", "lot", "Atelier")
# Plus petit = servi d'abord. « Atelier » : ses propres tâches de fond (contrôle par vision local), après tout le reste.
PRIORITE = {"page": 0, "Claude": 1, "lot": 2, "nuit": 2, "Atelier": 3}
FINAUX = ("fini", "échec", "annulé")
REPRISES_MAX = 2

verrou = threading.RLock()
_change = threading.Condition(verrou)  # réveillé à chaque changement de la file (suivi en direct, répartiteur)
travaux = []
_executeurs = {}  # type -> fonction(travail, projet) -> (resultat, message) ; rempli par travaux/__init__.py
_decoupes = set()  # types dont l'exécuteur prend lui-même la carte (carte()) autour de ses seules étapes GPU
_sans_carte = {}  # type -> fonction(travail) -> vrai si CE travail n'a aucun besoin de la carte
_actifs = {}  # id -> fil d'exécution des travaux « en cours »
_etat = {"version": 0, "ordre": 0, "arret": None, "redemarrer": False, "quitter": None, "demarree": False,
         "derniere_sauvegarde": 0.0, "dernier_travail": 0.0, "pause": None}
FOND = ("Atelier",)  # origines des tâches de fond : elles attendent le calme et cèdent la carte


def enregistrer_executeurs(d, decoupes=(), sans_carte=None):
    """Déclare des types de travaux. `decoupes` : types qui gèrent la carte eux-mêmes ; les autres la tiennent du
    début à la fin (comportement d'origine, toujours juste). `sans_carte` : {type: fonction(travail) -> bool}."""
    _executeurs.update(d)
    _decoupes.update(decoupes)
    _sans_carte.update(sans_carte or {})


def types():
    return tuple(_executeurs)


# ------------------------------------------------------------------ sauvegarde et reprise
def _signaler():
    """À appeler sous `verrou` après tout changement : réveille ceux qui attendent (page, CLI, répartiteur)."""
    _etat["version"] += 1
    _change.notify_all()


def sauver():
    with verrou:
        garder = int(C.get("historique_file", 500))
        finis = [t for t in travaux if t["etat"] in FINAUX]
        if len(finis) > garder:
            jeter = {id(t) for t in finis[:-garder]}
            travaux[:] = [t for t in travaux if id(t) not in jeter]
        ecrire_json(FICHIER, travaux, sauvegarde=False)
        _etat["derniere_sauvegarde"] = time.time()


def reprendre():
    """Relit la file sauvegardée. Ce qui tournait à l'arrêt reprend sa place en tête des demandes en attente."""
    donnees = lire_json(FICHIER, None)
    if donnees is None:
        donnees = []
        # Première fois : reprise de l'ancienne file de l'Atelier (avant les projets), rangée dans Pacte de Cendre.
        for t in lire_json(os.path.join(C["nuit"], "atelier", "file.json"), []) or []:
            if isinstance(t, dict) and t.get("id"):
                t.setdefault("projet", "pacte_de_cendre")
                donnees.append(t)
    with verrou:
        # Une demande « suspendue » vient d'un lot que l'arrêt a coupé en pleine préparation : il n'a jamais été
        # confirmé, on ne le lance pas à moitié.
        travaux[:] = [t for t in donnees if isinstance(t, dict) and t.get("id") and t.get("etat")
                      and not t.get("suspendu")]
        for k, t in enumerate(travaux):  # champs ajoutés depuis la première version
            t.setdefault("origine", "page")
            t.setdefault("modele", None)
            t.setdefault("comparaison", None)
            t.setdefault("lot", None)
            t.setdefault("priorite", PRIORITE.get(t["origine"], 1))
            t.setdefault("ordre", k)
            t.setdefault("reprises", 0)
            t.setdefault("params", {})
            t.setdefault("etape", "")
            t.setdefault("progression", 0.0)
            t.setdefault("faites", {})
            t.setdefault("controle", None)
            if t["etat"] in ("en attente", "en cours") and t["type"] in TYPE_MODELE and not t["modele"]:
                try:  # demande d'avant le choix du modèle : le modèle recommandé
                    t["modele"] = registre.verifier(TYPE_MODELE[t["type"]], "qwen_precis" if t["type"] == "sol" else None)
                except ValueError:
                    pass
            if t["etat"] == "en cours":
                t["reprises"] += 1
                if t["reprises"] > REPRISES_MAX:
                    t["etat"], t["fin"] = "échec", time.time()
                    t["message"] = f"interrompu {t['reprises']} fois par l'arrêt de l'Atelier : abandonné"
                else:
                    t["etat"], t["etape"] = "en attente", "reprise après l'arrêt de l'Atelier"
                    journal.ecrire(t["id"], f"--- l'Atelier a été arrêté pendant ce travail : reprise n° {t['reprises']} ---")
        _etat["ordre"] = max([t["ordre"] for t in travaux] + [0]) + 1


# ------------------------------------------------------------------ demandes
def ajouter(type_, titre, params, projet=None, origine="page", modele=None, comparaison=None, lot=None):
    """Ajoute une demande et rend son identifiant. Vérifie le type, le projet et le modèle tout de suite.
    Une demande d'un lot en préparation (preparer_lot) attend que le lot soit complet (lancer_lot)."""
    if type_ not in _executeurs:
        raise ValueError(f"type inconnu : {type_} (types : {', '.join(_executeurs)})")
    p = projets.charger(projet)
    if type_ in TYPE_MODELE:
        modele = registre.verifier(TYPE_MODELE[type_], modele if type_ != "sol" else (modele or "qwen_precis"))
    origine = origine if origine in ORIGINES else "Claude"
    with verrou:
        t = {"id": uuid.uuid4().hex[:8], "type": type_, "titre": str(titre or type_)[:90], "projet": p["id"],
             "origine": origine, "priorite": PRIORITE[origine], "ordre": _etat["ordre"], "lot": lot,
             "modele": modele, "params": params, "etat": "en attente", "cree": time.time(), "debut": None,
             "fin": None, "resultat": None, "message": "", "controle": None, "comparaison": comparaison,
             "etape": "", "progression": 0.0, "reprises": 0, "faites": {}}
        if lot and lot in _lots_en_preparation:
            t["suspendu"] = True
        _etat["ordre"] += 1
        travaux.append(t)
        if not t.get("suspendu"):  # un lot en préparation s'enregistre une seule fois, quand il est complet
            sauver()
        _signaler()
    journal.ecrire(t["id"], f"demande {t['id']} · {type_} · projet {p['id']} · origine {origine}"
                            f"{(' · modèle ' + str(modele)) if modele else ''} · {t['titre']}")
    return t["id"]


def ajouter_comparaison(type_, titre, params, modeles, projet=None, origine="page", lot=None):
    """La même demande sur plusieurs modèles, en série dans la file (toujours un seul à la fois)."""
    modeles = list(modeles)
    if type_ in TYPE_MODELE:  # tout vérifier avant d'ajouter quoi que ce soit : pas de comparaison à moitié créée
        for m in modeles:
            registre.verifier(TYPE_MODELE[type_], m)
    groupe = "cmp_" + uuid.uuid4().hex[:6]
    return groupe, [ajouter(type_, titre, dict(params), projet, origine, m, groupe, lot) for m in modeles]


_lots_en_preparation = set()


def preparer_lot():
    """Ouvre un lot : ses demandes s'ajoutent sans démarrer, jusqu'à lancer_lot (tout est bon) ou abandonner_lot
    (une demande a été refusée : aucune ne doit partir). C'est ce qui rend un lot « tout ou rien »."""
    lot = "lot_" + uuid.uuid4().hex[:6]
    with verrou:
        _lots_en_preparation.add(lot)
    return lot


def lancer_lot(lot):
    with verrou:
        _lots_en_preparation.discard(lot)
        for t in travaux:
            if t.get("lot") == lot:
                t.pop("suspendu", None)
        sauver()
        _signaler()


def abandonner_lot(lot):
    """Retire de la file toutes les demandes d'un lot en préparation (aucune n'a commencé) : il ne laisse rien."""
    with verrou:
        _lots_en_preparation.discard(lot)
        travaux[:] = [t for t in travaux if not (t.get("lot") == lot and t.get("suspendu"))]
        sauver()
        _signaler()


def annuler(ident):
    """Annule une demande en attente (tout de suite) ou en cours (son programme est arrêté)."""
    with verrou:
        t = _vivant(ident)
        if t is None:
            return False, f"Demande {ident} introuvable."
        if t["etat"] == "en attente":
            t["etat"], t["fin"], t["message"] = "annulé", time.time(), "annulée avant de commencer"
            sauver()
            _signaler()
            journal.ecrire(ident, "annulée avant de commencer")
            if t["type"] == "controle_vision":
                threading.Thread(target=vision.controle_local_sans_verdict, args=(dict(t),), daemon=True).start()
            return True, f"Demande {ident} annulée."
        if t["etat"] != "en cours":
            return False, f"La demande {ident} est déjà « {t['etat']} »."
        t["etape"] = "annulation en cours…"
        _signaler()
    journal.ecrire(ident, "annulation demandée : arrêt du programme en cours")
    outils.interrompre(ident, outils.Annule)
    with _carte.cond:
        _carte.cond.notify_all()
    return True, f"Demande {ident} : arrêt en cours."


# ------------------------------------------------------------------ pause et file vidée (jonathan, 02/12)
# « arrêter » laissait finir les sujets déjà commencés, et la carte continuait des minutes : jonathan a dû tout
# arrêter lui-même. « Pause » arrête TOUT DE SUITE : les travaux en cours sont coupés (programmes arrêtés) et
# retournent dans la file sans compter de reprise ; rien ne démarre tant que la file n'est pas relancée, même après
# un redémarrage de l'Atelier (fichier `pause.json` du dossier des projets). « Vider la file » annule tout ce qui
# attend. Les étapes déjà faites d'un travail coupé sont gardées : il reprend où il en était.
FICHIER_PAUSE = os.path.join(C["projets"], "pause.json")


def en_pause():
    if _etat["pause"] is None:
        _etat["pause"] = bool((lire_json(FICHIER_PAUSE, {}) or {}).get("pause"))
    return _etat["pause"]


def mettre_en_pause(pause=True):
    """Met la file en pause (tout de suite) ou la relance. Rend {pause, coupes}."""
    with verrou:
        _etat["pause"] = bool(pause)
        coupes = [t["id"] for t in travaux if t["etat"] == "en cours"] if pause else []
        _signaler()
    ecrire_json(FICHIER_PAUSE, {"pause": bool(pause), "depuis": time.strftime("%Y-%m-%d %H:%M:%S")})
    for ident in coupes:
        journal.ecrire(ident, "file mise en pause : travail coupé, il reprendra où il en était")
        outils.interrompre(ident, outils.EnPause)
    with _carte.cond:
        _carte.cond.notify_all()
    return {"pause": bool(pause), "coupes": coupes}


def vider_la_file(projet=None):
    """Annule tout ce qui attend (pas les travaux en cours, ni les tâches de fond). Rend les demandes annulées."""
    with verrou:
        ids = [t["id"] for t in travaux if t["etat"] == "en attente" and t.get("origine") not in FOND
               and (not projet or t.get("projet") == projet)]
    return [i for i in ids if annuler(i)[0]]


def annuler_lot(lot):
    with verrou:
        ids = [t["id"] for t in travaux if t.get("lot") == lot and t["etat"] not in FINAUX]
    return [i for i in ids if annuler(i)[0]]


def _vivant(ident):
    """La demande elle-même (pas une copie) ; à utiliser sous `verrou`."""
    return next((t for t in travaux if t["id"] == ident), None)


def trouver(ident):
    with verrou:
        t = _vivant(ident)
        return dict(t) if t else None


def du_groupe(groupe):
    with verrou:
        return [dict(t) for t in travaux if t.get("comparaison") == groupe]


def du_lot(lot):
    with verrou:
        return [dict(t) for t in travaux if t.get("lot") == lot]


_ESSAI = re.compile(r"^(.*?)\bessai (\d+) sur (\d+)")


def _compter_essai(t, etape):
    """Une étape qui recommence (« essai 2 sur 3 » : le contrôle a refusé l'essai d'avant) allonge la durée prévue
    du temps qu'a pris l'essai refusé (jonathan, 04/12 : la file disait « encore 81 s » depuis dix minutes, parce
    que l'estimation ne comptait qu'un essai). À appeler sous `verrou`."""
    m = _ESSAI.match(etape)
    if not m:
        return
    cle, maintenant = f"{m.group(1)}{m.group(2)}", time.time()
    avant = t.get("essai_en_cours") or {}
    if avant.get("cle") == cle:
        return
    if int(m.group(2)) > 1 and avant.get("debut") and avant.get("cle", "").startswith(m.group(1)):
        dure = max(0.0, maintenant - avant["debut"] - (_carte.attente_de(t["id"], maintenant) - avant.get("attente", 0.0)))
        t["rallonge_s"] = round(float(t.get("rallonge_s") or 0.0) + dure, 1)
        t["essais_refuses"] = int(t.get("essais_refuses") or 0) + 1
    t["essai_en_cours"] = {"cle": cle, "debut": maintenant, "attente": _carte.attente_de(t["id"], maintenant)}


def progresser(t, etape, progression):
    """Appelé par les travaux à plusieurs étapes : affiché dans la file et dans l'API."""
    with verrou:
        _compter_essai(t, str(etape))
        t["etape"], t["progression"] = etape, round(float(progression), 3)
        _signaler()
        if time.time() - _etat["derniere_sauvegarde"] > 2.0:  # l'avancement n'a pas besoin d'une écriture à chaque pas
            sauver()
    journal.ecrire(t["id"], f"étape : {etape}")
    outils.point_de_controle()


def etape(t, nom, fonction):
    """Une étape d'un travail, faite UNE SEULE FOIS par demande : son résultat (des chemins, des textes : du JSON) est
    noté dans la demande ; à la reprise après un arrêt de l'Atelier, il est rendu tel quel au lieu de tout refaire.
    Hors de la file (appel direct, test d'une fonction), l'étape est simplement exécutée."""
    if not t.get("id"):
        return fonction()
    with verrou:
        faites = t.setdefault("faites", {})
        if nom in faites:
            valeur = faites[nom]
            deja = True
        else:
            deja = False
    if deja:
        journal.ecrire(t["id"], f"étape « {nom} » déjà faite avant l'arrêt : gardée")
        return valeur
    outils.point_de_controle()
    valeur = fonction()
    with verrou:
        t.setdefault("faites", {})[nom] = valeur
        sauver()
    return valeur


def version():
    return _etat["version"]


def attendre_changement(depuis, delai=25.0):
    """Bloque jusqu'à ce que la file ait changé depuis la version `depuis` (ou `delai` secondes). Rend la version."""
    limite = time.time() + max(0.0, float(delai))
    with verrou:
        while _etat["version"] <= int(depuis):
            reste = limite - time.time()
            if reste <= 0:
                break
            _change.wait(min(reste, 5.0))
        return _etat["version"]


# ------------------------------------------------------------------ estimations
def _cle_duree(t):
    """La sorte de travail dont on mesure la durée : le type, plus le modèle quand il y en a un."""
    return t["type"] + ((":" + str(t["modele"])) if t.get("modele") and t["type"] != "tout_en_un" else "")


_durees = {"cache": None}


def durees():
    """Les durées mesurées (fichier `durees_file.json` du dossier des projets) : {sorte: {facteur, part_carte, n}}."""
    if _durees["cache"] is None:
        _durees["cache"] = lire_json(FICHIER_DUREES, {}) or {}
    return _durees["cache"]


def mesurer_duree(t, total_s, carte_s):
    """Après un travail réussi du premier coup : moyenne glissante (20 derniers) du rapport entre la durée réelle et
    l'estimation de départ (« facteur »), et de la part du temps passée sur la carte (« part_carte »)."""
    base = _estimation_brute(t)
    if total_s <= 0 or base <= 0:
        return

    def maj(d):
        m = d.setdefault(_cle_duree(t), {})
        # Moyenne qui suit vite les derniers travaux (P-119, série du 02/12 : une série plus lourde que les
        # précédentes gardait longtemps l'ancien facteur) : chaque mesure compte au moins pour un quart.
        n = min(int(m.get("n") or 0), 19)
        poids = max(1.0 / (n + 1), 0.25)
        for cle, valeur in (("facteur", total_s / base), ("part_carte", min(1.0, max(0.0, carte_s / total_s)))):
            m[cle] = round(float(m.get(cle, valeur)) * (1 - poids) + valeur * poids, 4)
        m["n"] = int(m.get("n") or 0) + 1
        m["dernier_s"] = round(total_s, 1)
    _durees["cache"] = modifier_json(FICHIER_DUREES, {}, maj)


def _estimation_brute(t):
    p = t.get("params", {})
    if t["type"] == "tout_en_un":
        return float(p.get("estimation_s") or 900)
    m = registre.tous().get(t.get("modele") or "", {})
    base = float(m.get("temps_moyen_s") or 120)
    if t["type"] == "image":
        base *= int(p.get("nombre", 1) or 1)
        if IMAGES.modele != (m.get("moteur")):
            base += 60  # chargement du modèle
    if t["type"] == "musique":
        base = 40 + float(p.get("duree", 60) or 60) * 1.1
    if t["type"] == "sol":
        base += 10
    if t["type"] == "parties":
        base = float(m.get("temps_moyen_s") or 180) + (90 if p.get("moteur") == "regenerer" else 0)
    return base


def estimation(t):
    """Durée prévue d'un travail : l'estimation de départ corrigée par ce qui a été mesuré pour cette sorte de
    travail (un Tout-en-un, dont l'estimation vient du plan, prend le facteur mesuré sur les précédents)."""
    m = durees().get(_cle_duree(t)) or {}
    facteur = float(m.get("facteur") or 1.0) if t["type"] == "tout_en_un" or not t.get("modele") else 1.0
    return _estimation_brute(t) * max(0.1, min(10.0, facteur))


def part_carte(t):
    """Part de son temps qu'un travail passe sur la carte (mesurée ; 1 pour un travail jamais découpé)."""
    m = durees().get(_cle_duree(t)) or {}
    if "part_carte" in m:
        return float(m["part_carte"])
    return 0.6 if t["type"] in _decoupes else (0.0 if _besoin_carte(t) is False else 1.0)


def _fins(en_cours, en_attente):
    """Fin estimée (en secondes depuis maintenant) de chaque travail en attente, dans l'ordre de passage.
    La carte ne sert qu'un travail à la fois, les étapes processeur `places_processeur()` à la fois, et les deux
    avancent en même temps : la file finit au plus tard des deux « goulots », plus la queue du dernier travail."""
    carte_s = processeur_s = 0.0
    for t, reste in en_cours:
        part = part_carte(t)
        carte_s += reste * part
        processeur_s += reste * (1 - part)
    places = max(1, places_processeur())
    fins = []
    for t in en_attente:
        e, part = estimation(t), part_carte(t)
        carte_s += e * part
        processeur_s += e * (1 - part)
        goulot = max(carte_s, processeur_s / places)
        fins.append(goulot + min(e * part, e * (1 - part)))
    return fins


def _fins_en_cours(en_cours):
    """Fin estimée de chaque travail en cours (même ordre) : ils se partagent la carte, ils ne finissent pas tous
    ensemble (P-119 : avec 3 travaux en cours, l'ancienne fin était le plus long des trois, comme s'ils avaient
    chacun leur carte)."""
    carte_s = processeur_s = 0.0
    places = max(1, places_processeur())
    fins = []
    for t, reste in en_cours:
        part = part_carte(t)
        carte_s += reste * part
        processeur_s += reste * (1 - part)
        fins.append(max(carte_s, processeur_s / places) + min(reste * part, reste * (1 - part)))
    return fins


def reste_estime(t, maintenant=None):
    """Ce qu'il reste à un travail en cours : son estimation moins le travail déjà fait. Le temps passé à ATTENDRE
    la carte n'est pas du travail fait (P-119 : en série, un sujet qui attend son tour tombait à « 5 s » restantes
    sans avoir commencé). Un travail qui dépasse son estimation garde au moins 15 % de celle-ci."""
    return avancement(t, maintenant)[0]


def avancement(t, maintenant=None):
    """(reste, écoulé, dépassé) d'un travail en cours, en secondes. La durée prévue compte les essais refusés et
    refaits (`rallonge_s`, voir _compter_essai). « dépassé » : le travail a déjà duré plus que prévu ; le reste n'est
    alors plus qu'un ordre de grandeur pour la suite de la file, et les pages ne l'affichent pas."""
    maintenant = maintenant or time.time()
    e = estimation(t) + float(t.get("rallonge_s") or 0.0)
    fait = max((maintenant - (t.get("debut") or maintenant)) - _carte.attente_de(t["id"], maintenant), 0.0)
    return max(e - fait, 0.15 * e, 5.0), fait, fait > e


def etat_file(projet=None, limite=40):
    """Liste ordonnée : en cours, puis en attente dans l'ordre de passage (avec l'heure de fin estimée), puis les
    dernières terminées."""
    with verrou:
        out, en_cours = [], []
        maintenant = time.time()
        # Celui qui tient la carte d'abord, puis les autres dans l'ordre où la carte les servira.
        actifs = sorted((x for x in travaux if x["etat"] == "en cours"),
                        key=lambda x: (_carte.tenue_par != x["id"], _rang(x)))
        for t in actifs:
            en_cours.append((t, reste_estime(t, maintenant)))
        for (t, reste), fin in zip(en_cours, _fins_en_cours(en_cours)):
            _, ecoule, depasse = avancement(t, maintenant)
            out.append(dict(t, reste_s=round(reste), fin_estimee_s=round(fin), ecoule_s=round(ecoule), depasse=depasse,
                            sur_la_carte=_carte.tenue_par == t["id"], attend_la_carte=t["id"] in _carte.attente))
        attente = sorted((x for x in travaux if x["etat"] == "en attente"), key=_rang)
        for pos, (t, fin) in enumerate(zip(attente, _fins(en_cours, attente)), 1):
            out.append(dict(t, position=pos, fin_estimee_s=round(fin)))
        # Le tri par projet se fait AVANT de garder les `limite` dernières : sinon les travaux d'un autre projet
        # font disparaître ceux qu'on demande.
        finis = [t for t in travaux if t["etat"] in FINAUX and (not projet or t["projet"] == projet)]
        finis.sort(key=lambda t: t.get("fin") or 0)
        out += [dict(t) for t in reversed(finis[-limite:])]
    if projet:
        out = [t for t in out if t["projet"] == projet]
    return out


def fin_de_la_file():
    """Secondes avant la fin de tout ce qui est demandé (hors tâches de fond), ou None si la file est vide."""
    fins = [t.get("fin_estimee_s") or 0 for t in etat_file(limite=0)
            if t["etat"] in ("en attente", "en cours") and t.get("origine") not in FOND]
    return max(fins) if fins else None


def resume():
    """Compteurs pour /api/sante et le tableau de bord."""
    with verrou:
        n = {}
        for t in travaux:
            n[t["etat"]] = n.get(t["etat"], 0) + 1
        return {"en_attente": n.get("en attente", 0), "en_cours": [t["id"] for t in travaux if t["etat"] == "en cours"],
                "sur_la_carte": _carte.tenue_par, "version": _etat["version"], "arret": _etat["arret"],
                "pause": en_pause(),
                "occupation": dict(_carte.occupation(), **sonde.mesures()), "fin_de_la_file_s": fin_de_la_file()}


def relancer(ident):
    """Remet dans la file une demande en échec ou annulée. Ses étapes déjà faites sont gardées : elle reprend à
    l'étape qui a échoué (après une panne de carte, un programme corrigé, un modèle réinstallé)."""
    with verrou:
        t = next((x for x in travaux if x["id"] == ident), None)
        if t is None:
            raise KeyError(ident)
        if t["etat"] not in ("échec", "annulé"):
            raise ValueError(f"seule une demande en échec ou annulée se relance (celle-ci : {t['etat']})")
        t.update(etat="en attente", fin=None, debut=None, message="", etape="relancée : reprend à l'étape en panne",
                 progression=0.0, reprises=0, ordre=_etat["ordre"])
        _etat["ordre"] += 1
        sauver()
        _signaler()
    journal.ecrire(ident, "--- relancée : les étapes déjà faites sont gardées ---")
    return ident


def noter_vision(ident, cles=None):
    """Le verdict du contrôle par vision arrive après la fin de la demande : il est recopié dans son contrôle (et
    dans ses alertes s'il a trouvé des défauts), pour que le suivi d'un lot et la ligne de commande le voient.
    `cles` : les éléments de la Galerie que la demande a produits (retenus pour les passages suivants). Les verdicts
    sont relus dans `controles.json` du projet, seule source : l'ordre d'arrivée ne peut pas les mélanger. Sans
    verdict à recopier, la marque « contrôle en cours » est seulement retirée."""
    with verrou:
        t = next((x for x in travaux if x["id"] == ident), None)
        if t is None:
            return False
        c = dict(t.get("controle") or {"ok": True, "alertes": [], "details": {}})
        cles = list(cles if cles is not None else c.get("vision_cles") or [])
        verdicts = []
        if cles:
            try:
                vus = vision.controles(projets.charger(t["projet"]))
                verdicts = [vus[k] for k in cles if isinstance(vus.get(k), dict)]
            except Exception:
                traceback.print_exc()
        if not verdicts:
            if not (c.get("vision") or {}).get("en_attente"):
                return False
            c.pop("vision")
        else:
            c["vision_cles"] = cles
            c["vision"] = verdicts[0] if len(verdicts) == 1 else {
                "fait": any(v.get("fait") for v in verdicts), "elements": verdicts,
                "ok": all(v.get("ok", True) for v in verdicts if v.get("fait"))}
            mauvais = [v for v in verdicts if v.get("fait") and v.get("ok") is False]
            alertes = [a for a in c.get("alertes", []) if not a.startswith("vision : ")]
            avait = len(alertes) != len(c.get("alertes", []))
            c["alertes"] = alertes + ["vision : " + (f"{v.get('cle')} : " if len(verdicts) > 1 else "")
                                      + vision.resume(v) + " · " + " ; ".join(v.get("defauts") or [])[:300]
                                      for v in mauvais]
            if mauvais:
                c["ok"] = False
            elif avait and not alertes:
                c["ok"] = True  # un nouveau regard ne trouve plus rien, et rien d'autre n'était signalé
        t["controle"] = c
        sauver()
        _signaler()
    return True


def rafraichir_vision(projet, cle):
    """Un élément a un nouveau verdict (nouveau regard demandé, contrôle local fini ou raté) : toutes les demandes qui
    l'ont produit le recopient."""
    with verrou:
        ids = [t["id"] for t in travaux if t["projet"] == projet
               and cle in ((t.get("controle") or {}).get("vision_cles") or [])]
    for ident in ids:
        noter_vision(ident)
    return ids


def cles_vision(ident):
    with verrou:
        t = next((x for x in travaux if x["id"] == ident), None)
        return list(((t or {}).get("controle") or {}).get("vision_cles") or [])


PRIVE = "Demande d'un projet privé"
_VISIBLE_EN_PRIVE = ("id", "type", "etat", "origine", "position", "reste_s", "ecoule_s", "depasse", "fin_estimee_s", "sur_la_carte",
                     "attend_la_carte", "progression", "cree", "debut", "fin")


def voiler(taches, vue=""):
    """Les demandes d'un projet privé, vues d'ailleurs que de ce projet (`vue`) : on garde leur place dans la file
    (type, état, durées) pour que la file reste juste, mais ni titre, ni projet, ni paramètres, ni résultat."""
    caches = projets.prives() - {vue}
    return [t if t.get("projet") not in caches else
            dict({k: t[k] for k in _VISIBLE_EN_PRIVE if k in t}, prive=True, projet="", titre=PRIVE, message="")
            for t in taches]


def echecs(nombre=20, sauf=()):
    """Les derniers travaux en échec, le plus récent d'abord (page « Journal », icône près de l'horloge), sans ceux
    des projets `sauf` (les projets privés ne sont pas cités dans un résumé commun)."""
    with verrou:
        ts = sorted((t for t in travaux if t["etat"] == "échec" and t.get("projet") not in sauf), key=lambda t: t.get("fin") or 0, reverse=True)
        return [{k: t.get(k) for k in ("id", "type", "titre", "projet", "modele", "origine", "fin", "message")}
                for t in ts[:max(0, int(nombre))]]


def occupee():
    with verrou:
        return any(t["etat"] in ("en attente", "en cours") for t in travaux)


def travaux_simultanes():
    return max(1, int(C.get("travaux_simultanes", 3)))


def places_processeur():
    return _places_processeur


def _rang(t):
    return (t.get("priorite", 1), t.get("ordre", 0))


# ------------------------------------------------------------------ la carte graphique : un jeton unique
_externe = {"t": 0.0, "occupe": False}
VERROU_NUIT_MAX = 6 * 3600  # secondes : au-delà, le verrou des vieux scripts est tenu pour oublié


def carte_occupee():
    """Vrai si un autre programme (pas l'Atelier) utilise la carte : vieux scripts de lots, essais à la main.
    La recherche dans les processus coûte une seconde ou plus : son résultat est gardé 15 s."""
    if simulation.active():
        return False
    if time.time() - _externe["t"] < 15:
        return _externe["occupe"]
    verrou_pose = False
    try:  # le verrou des vieux scripts ne compte que s'il est récent : un script planté ne bloque pas la file à vie
        verrou_pose = time.time() - os.path.getmtime(C["verrou_nuit"]) < VERROU_NUIT_MAX
    except OSError:
        pass
    try:
        sortie = subprocess.run(["powershell", "-NoProfile", "-Command",
                                 "Get-CimInstance Win32_Process -Filter \"Name='python.exe'\" | % { $_.CommandLine }"],
                                capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=30,
                                creationflags=SANS_FENETRE).stdout or ""
    except Exception:
        sortie = ""
    autres = ("file_nuit.py --ancien", "images_lot.py", "lot_images", "comparatif_3d.py", "outil_images\\app.py")
    # Ligne par ligne, et jamais la ligne de commande de l'Atelier lui-même (« atelier.py lot lot_images_x.json » :
    # elle attendrait la file, qui l'attendrait).
    programme = any(a in ligne for ligne in sortie.splitlines() if "atelier.py" not in ligne for a in autres)
    _externe["t"], _externe["occupe"] = time.time(), verrou_pose or programme
    return _externe["occupe"]


class _Carte:
    """Le jeton de la carte graphique. Servi par priorité puis ancienneté ; à priorité égale, on préfère le travail
    qui veut le modèle déjà chargé (moins de rechargements), sans jamais faire passer un travail plus de
    `PATIENCE` fois devant un plus ancien (réglage `carte_patience`). Avec beaucoup de travaux en cours à la fois
    (`travaux_simultanes`) et une grande patience, un lot d'images fait d'abord tous ses premiers essais avec le
    moteur rapide, puis ses essais refaits ensemble avec le moteur lent (02/12 : trois sujets menés de front faisaient
    recharger le modèle, 65 s, à chaque passage de l'un à l'autre)."""
    PATIENCE = max(1, int(C.get("carte_patience", 8)))

    def __init__(self):
        self.cond = threading.Condition()
        self.tenue_par = None
        self.moteur = None  # dernier modèle servi (celui qui est sans doute encore chargé)
        self.attente = {}  # id -> (rang, moteur voulu)
        self.doubles = {}  # id -> nombre de fois où un travail plus récent est passé devant
        self.depuis = None
        self.tenue_s = 0.0  # temps cumulé où la carte a été tenue
        self.active_depuis = None
        self.active_s = 0.0  # temps cumulé où la file avait du travail
        self.par_travail = {}  # id -> temps passé sur la carte par ce travail (pour les durées mesurées)
        self.attendu = {}  # id -> temps passé à attendre la carte (retiré de la durée mesurée)
        self.attend_depuis = {}  # id -> depuis quand il attend la carte, en ce moment
        self.cedable = False  # la carte est tenue par une tâche de fond qui la rend à toute autre demande
        self.cedees = 0  # nombre de fois où une tâche de fond a rendu la carte
        # Temps où la carte est restée libre alors qu'un travail l'attendait : c'est la part du temps perdu qui
        # revient à l'ordonnanceur (le reste vient des étapes processeur, plus ou moins lentes selon la machine).
        self.libre_convoitee_s = 0.0
        self._libre_convoitee_depuis = None
        self.periode = {"debut": None, "tenue_debut": 0.0, "fin": None, "taux": None, "duree_s": 0.0}

    def _suivre(self):
        """Sous `cond` : tient le chronomètre « carte libre alors qu'un travail l'attend »."""
        maintenant = time.time()
        libre_convoitee = self.tenue_par is None and bool(self.attente)
        if libre_convoitee and self._libre_convoitee_depuis is None:
            self._libre_convoitee_depuis = maintenant
        elif not libre_convoitee and self._libre_convoitee_depuis is not None:
            self.libre_convoitee_s += maintenant - self._libre_convoitee_depuis
            self._libre_convoitee_depuis = None

    def _elu(self):
        if not self.attente:
            return None
        rang_min = min(r[0][0] for r in self.attente.values())
        meme = {i: r for i, r in self.attente.items() if r[0][0] == rang_min}
        ancien = min(meme, key=lambda i: meme[i][0])
        if self.doubles.get(ancien, 0) < self.PATIENCE:
            affines = [i for i, r in meme.items() if r[1] is not None and r[1] == self.moteur]
            if affines:
                return min(affines, key=lambda i: meme[i][0])
        return ancien

    def prendre(self, t, moteur):
        ident = t["id"]
        with self.cond:
            self.attente[ident] = (_rang(t), moteur)
            self.attend_depuis[ident] = time.time()
            self._suivre()
            debut_attente = time.time()
            try:
                while self.tenue_par is not None or self._elu() != ident:
                    self._faire_ceder(t)
                    self.cond.wait(1.0 if not self.cedable else 0.2)
                    outils.point_de_controle()
            except BaseException:
                self.attente.pop(ident, None)
                self.attend_depuis.pop(ident, None)
                self._suivre()
                self.cond.notify_all()
                raise
            del self.attente[ident]
            self.attend_depuis.pop(ident, None)
            for autre, r in self.attente.items():
                if r[0] < _rang(t):
                    self.doubles[autre] = self.doubles.get(autre, 0) + 1
            self.doubles.pop(ident, None)
            self.attendu[ident] = self.attendu.get(ident, 0.0) + time.time() - debut_attente
            self.tenue_par = ident
            self._suivre()
            self.cedable = t.get("origine") in FOND
        try:
            while carte_occupee():  # un autre programme tient la carte : on patiente sans la lui disputer
                with verrou:
                    t["etape"] = "attend qu'un autre programme libère la carte graphique"
                    _signaler()
                for _ in range(10):
                    time.sleep(1)
                    outils.point_de_controle()
            if moteur is None or not str(moteur).startswith("image"):
                IMAGES.arreter()  # un seul modèle en mémoire de la carte à la fois
            os.makedirs(os.path.dirname(C["verrou_atelier"]), exist_ok=True)
            with open(C["verrou_atelier"], "w", encoding="utf-8") as f:
                f.write(f"Atelier IA, demande {ident}, {time.strftime('%Y-%m-%d %H:%M:%S')}\n")
        except BaseException:
            self.rendre(ident)
            raise
        with self.cond:
            self.moteur, self.depuis = moteur, time.time()

    def _faire_ceder(self, t):
        """Sous `cond` : une demande qui n'est pas une tâche de fond attend la carte, tenue par une tâche de fond
        (contrôle par vision local) : celle-ci est arrêtée et retourne dans la file (P-119)."""
        if self.tenue_par and self.cedable and t.get("origine") not in FOND:
            journal.ecrire(self.tenue_par, f"rend la carte à la demande {t['id']}, plus prioritaire")
            outils.interrompre(self.tenue_par, outils.Cede)
            self.cedable = False  # une seule fois
            self.cedees += 1

    def attente_de(self, ident, maintenant=None):
        """Temps total passé par ce travail à attendre la carte, attente en cours comprise (sans rien oublier)."""
        maintenant = maintenant or time.time()
        depuis = self.attend_depuis.get(ident)
        return self.attendu.get(ident, 0.0) + (maintenant - depuis if depuis else 0.0)

    def temps_de(self, ident):
        """(temps sur la carte, temps à l'attendre) de ce travail, puis oubliés."""
        with self.cond:
            return self.par_travail.pop(ident, 0.0), self.attendu.pop(ident, 0.0)

    def rendre(self, ident):
        with self.cond:
            if self.tenue_par != ident:
                return
            if self.depuis is not None:
                self.tenue_s += time.time() - self.depuis
                self.par_travail[ident] = self.par_travail.get(ident, 0.0) + time.time() - self.depuis
            self.tenue_par, self.depuis, self.cedable = None, None, False
            self._suivre()
            try:
                if os.path.exists(C["verrou_atelier"]):
                    os.remove(C["verrou_atelier"])
            except OSError:
                pass
            self.cond.notify_all()
        with verrou:
            _signaler()  # le répartiteur peut lancer le travail suivant

    def convoitee(self):
        with self.cond:
            return self.tenue_par is not None or bool(self.attente)

    def activite(self, active):
        """Chronomètre « la file a du travail » (pour le taux d'occupation de la carte)."""
        with self.cond:
            maintenant = time.time()
            tenue = self.tenue_s + (maintenant - self.depuis if self.depuis else 0.0)
            if active and self.active_depuis is None:
                self.active_depuis = maintenant
                self.periode = {"debut": maintenant, "tenue_debut": tenue, "fin": None, "taux": None, "duree_s": 0.0}
            elif not active and self.active_depuis is not None:
                self.active_s += maintenant - self.active_depuis
                self.active_depuis = None
                duree = maintenant - self.periode["debut"]
                self.periode.update(fin=maintenant, duree_s=round(duree, 1),
                                    taux=round(min(1.0, (tenue - self.periode["tenue_debut"]) / duree), 3)
                                    if duree > 1 else None)

    def occupation(self):
        """Part du temps où la carte était tenue par un travail, pendant que la file avait du travail (0 à 1)."""
        with self.cond:
            maintenant = time.time()
            active = self.active_s + (maintenant - self.active_depuis if self.active_depuis else 0.0)
            tenue = self.tenue_s + (maintenant - self.depuis if self.depuis else 0.0)
            per = dict(self.periode)
            if per["debut"] is not None and per["fin"] is None:  # période en cours
                duree = maintenant - per["debut"]
                per.update(duree_s=round(duree, 1), taux=round(min(1.0, (tenue - per["tenue_debut"]) / duree), 3)
                           if duree > 1 else None)
            return {"active_s": round(active, 1), "carte_s": round(tenue, 1),
                    "taux": round(min(1.0, tenue / active), 3) if active > 1 else None,
                    # La dernière période de travail (un lot, du premier travail jusqu'à la file vide) : c'est la
                    # mesure de P-119 (« carte occupée au moins 85 % du temps sur un lot »).
                    "periode": {"taux": per["taux"], "duree_s": per["duree_s"], "en_cours": per["fin"] is None
                                and per["debut"] is not None},
                    "cedees": self.cedees,
                    "libre_convoitee_s": round(self.libre_convoitee_s + (
                        maintenant - self._libre_convoitee_depuis if self._libre_convoitee_depuis else 0.0), 2)}


_carte = _Carte()
_places_processeur = max(1, int(C.get("etapes_processeur") or materiel.etapes_processeur()))
_processeur = threading.BoundedSemaphore(_places_processeur)
sonde = materiel.Sonde(lambda: occupee())


@contextlib.contextmanager
def carte(moteur=None):
    """Autour d'une étape qui utilise la carte graphique. `moteur` nomme le modèle voulu (« image:qwen_precis »,
    « 3d:spar3d », « audio:stable_audio_open »…) : il sert à éviter les rechargements. Hors de la file (essai
    direct, test d'une fonction), le bloc s'exécute sans rien attendre."""
    ident = journal.courant()
    with verrou:
        t = _vivant(ident) if ident else None
    if t is None or t["etat"] != "en cours" or _carte.tenue_par == ident:
        yield
        return
    _carte.prendre(t, moteur)
    try:
        yield
    finally:
        _carte.rendre(ident)


@contextlib.contextmanager
def processeur():
    """Autour d'une étape lourde pour le processeur et la mémoire vive (Blender) : `etapes_processeur` à la fois
    (1 par défaut : la mémoire vive est déjà bien prise par les modèles d'image)."""
    while not _processeur.acquire(timeout=1.0):
        outils.point_de_controle()
    try:
        outils.point_de_controle()
        yield
    finally:
        _processeur.release()


# ------------------------------------------------------------------ exécution
def _executer(t):
    """Fait un travail. Son état final n'est publié qu'à la toute fin, d'un seul coup et une fois tout rangé
    (heure de fin, historique, durée mesurée) : dès qu'une page ou un script voit « fini », tout est déjà là."""
    ident = t["id"]
    p = None
    final = {}
    with journal.demande(ident):
        try:
            journal.noter(f"début ({'reprise n° ' + str(t['reprises']) if t.get('reprises') else 'premier essai'})")
            p = projets.charger(t["projet"])
            fonction = _executeurs[t["type"]]
            if t["type"] in _decoupes or _besoin_carte(t) is False:
                res = fonction(t, p)
            else:
                with carte(None):
                    res = fonction(t, p)
            resultat, message = res
            verif = controle.resultat(t["type"], resultat, t.get("params"))
            for a in verif["alertes"]:
                journal.noter("ALERTE du contrôle automatique : " + a)
            if verif.get("refus"):
                # Un seul personnage par modèle (règle de jonathan, 03/12/2026) : refusé avant toute note.
                refus = RuntimeError("REFUS du contrôle : " + " ; ".join(verif["refus"]))
                refus.resultat = resultat  # le fichier reste trouvable pour comprendre le refus
                raise refus
            duree = time.time() - t["debut"]
            journal.noter(f"fini en {duree:.0f} s : {message}")
            if t.get("modele") and t["type"] != "tout_en_un" and not t.get("reprises"):
                n = int(t["params"].get("nombre", 1) or 1) if t["type"] == "image" else 1
                try:  # une mesure qui ne s'écrit pas ne transforme pas un travail réussi en échec
                    registre.mesurer(t["modele"], duree / max(n, 1))
                except Exception:
                    journal.noter("durée non mesurée :\n" + traceback.format_exc())
            if not t.get("reprises"):
                _carte.rendre(ident)
                try:  # durée réelle et temps sur la carte : l'heure de fin annoncée s'appuie dessus (P-119)
                    sur_carte, attendu = _carte.temps_de(ident)
                    mesurer_duree(t, max(1e-3, duree - attendu), sur_carte)  # sans le temps passé à attendre
                except Exception:
                    journal.noter("durée non mesurée :\n" + traceback.format_exc())
            if vision.a_controler(t["type"], resultat):  # enregistré avec « fini » : repris si un arrêt le coupe
                verif["vision"] = {"fait": False, "en_attente": True, "raison": "contrôle par vision en cours"}
            final = {"resultat": resultat, "message": message, "controle": verif, "etat": "fini", "progression": 1.0,
                     "etape": ""}
        except outils.Annule:
            final = {"etat": "annulé", "message": "annulée pendant le travail", "etape": ""}
            journal.noter("annulée")
        except outils.EnPause:
            final = {"etat": "en attente", "etape": "file en pause : reprendra où il en était", "debut": None}
            journal.noter("file en pause : retour dans la file, sans compter de reprise")
        except outils.Cede:
            # Tâche de fond qui a rendu la carte : retour dans la file, sans compter comme une reprise.
            final = {"etat": "en attente", "etape": "a rendu la carte à une demande plus prioritaire : repassera "
                                                    "quand la file sera calme", "debut": None}
            journal.noter("a rendu la carte à une demande plus prioritaire : retour dans la file")
        except outils.Interrompu:
            final = {"etat": "en attente", "etape": "reprendra au prochain démarrage de l'Atelier",
                     "reprises": t.get("reprises", 0) + 1}
            journal.noter("l'Atelier s'arrête : ce travail reprendra au prochain démarrage")
        except Exception as e:
            journal.noter(traceback.format_exc())
            final = {"etat": "échec", "etape": "", "message": f"{type(e).__name__} : {e}"[:600]}
            if isinstance(getattr(e, "resultat", None), dict):  # ce qui a été fait avant la panne reste trouvable
                final["resultat"] = e.resultat
            # Une ligne dans le journal du serveur (page « Journal ») ; la trace complète est dans celui de la demande.
            # D'un projet privé, ni titre ni message : le journal du serveur se lit hors du projet.
            print(f"ÉCHEC · demande {ident} · {t['type']} · " + ("projet privé (détail dans son journal)"
                  if t.get("projet") in projets.prives() else f"{t['titre']} : {final['message']}"), flush=True)
        finally:
            _carte.rendre(ident)
            _carte.temps_de(ident)  # oublié, mesuré ou non
            outils.oublier(ident)
            if not final:  # arrêt du programme en plein travail (exception hors norme) : il reprendra
                final = {"etat": "en attente", "etape": "reprendra au prochain démarrage de l'Atelier"}
            if final["etat"] in FINAUX:
                final["fin"] = time.time()
                if p is not None:
                    try:
                        projets.historiser(p, dict(t, **final))
                    except Exception:
                        journal.noter(traceback.format_exc())
            with verrou:
                t.update(final)
                _actifs.pop(ident, None)
                if t.get("origine") not in FOND:
                    # Le calme d'une tâche de fond se compte depuis la vraie fin du dernier travail, pas depuis le
                    # dernier passage du répartiteur qui l'a vu en cours (jusqu'à une seconde plus tôt).
                    _etat["dernier_travail"] = time.time()
                sauver()
                _signaler()
            try:  # contrôle par vision : à part, il ne retient ni ne casse la demande
                if final["etat"] == "fini":
                    vision.apres_travail(dict(t))
                elif final["etat"] in FINAUX:  # un contrôle local raté dit pourquoi l'élément n'a pas été regardé
                    vision.controle_local_sans_verdict(dict(t))
            except Exception:
                traceback.print_exc()


def _besoin_carte(t):
    """False si ce travail n'utilise jamais la carte (il peut alors démarrer même quand elle est prise)."""
    f = _sans_carte.get(t["type"])
    try:
        return not f(t) if f else True
    except Exception:
        return True


def _repartir():
    """Un pas du répartiteur : lance le prochain travail possible. Rend False s'il n'y avait rien à lancer.

    Plusieurs travaux sont « en cours » à la fois (`travaux_simultanes`), mais un seul tient la carte : les autres
    attendent leur tour pour la carte, ou avancent dans leurs étapes processeur. Les démarrer en avance permet de
    regrouper les étapes qui utilisent le même modèle (toutes les images de référence, puis toutes les formes 3D).
    Un travail ne compte que ceux de priorité égale ou supérieure : un lot en cours ne retarde jamais le démarrage
    d'une demande de jonathan."""
    _lire_fichier_stop()
    with verrou:
        _carte.activite(any(t["etat"] in ("en attente", "en cours") for t in travaux))
        if _etat["arret"]:
            if not _actifs:
                _fin_arret()
            return False
        if en_pause():
            return False
        maximum = travaux_simultanes()
        en_cours = [t for t in travaux if t["etat"] == "en cours"]
        if any(t["etat"] in ("en attente", "en cours") and t.get("origine") not in FOND and not t.get("suspendu")
               for t in travaux):
            _etat["dernier_travail"] = time.time()
        choisi = None
        sujets = {_sujet(a) for a in en_cours} - {None}
        for t in sorted((x for x in travaux if x["etat"] == "en attente" and not x.get("suspendu")), key=_rang):
            if _sujet(t) in sujets:
                continue  # un autre travail refait déjà ce sujet : celui-ci attend qu'il ait fini (mêmes fichiers)
            if t.get("origine") in FOND and time.time() - _etat["dernier_travail"] < float(C.get("vision_file_vide_s", 20)):
                break  # tâche de fond : elle attend que la file soit calme depuis un moment
            if sum(1 for a in en_cours if a.get("priorite", 1) <= t.get("priorite", 1)) < maximum:
                choisi = t
            break  # on ne regarde que le premier de la file : pas de dépassement à priorité égale
        if choisi is None:
            return False
        choisi["etat"], choisi["debut"], choisi["etape"], choisi["progression"] = "en cours", time.time(), "", 0.0
        choisi["fin"] = None
        fil = threading.Thread(target=_executer, args=(choisi,), daemon=True, name=f"travail-{choisi['id']}")
        _actifs[choisi["id"]] = fil
        try:
            sauver()
        except Exception:  # fichier tenu un instant par un autre programme : le travail part quand même
            traceback.print_exc()
        _signaler()
    fil.start()
    return True


def _sujet(t):
    """Le sujet (dossier de résultats) qu'un travail réécrit, s'il en reprend un : deux travaux sur le même sujet
    ne tournent jamais en même temps."""
    q = t.get("params") or {}
    nom = q.get("reprendre") or q.get("ident")
    return f"{t.get('projet')}:{nom}" if nom else None


def boucle():
    while True:
        try:
            if not _repartir():
                with verrou:
                    _change.wait(1.0)
        except Exception:
            traceback.print_exc()
            time.sleep(2)


# ------------------------------------------------------------------ arrêt propre
def definir_quitter(fonction):
    """Ce que fait l'Atelier une fois la file arrêtée (le serveur donne sa fonction de sortie)."""
    _etat["quitter"] = fonction


def demander_arret(mode="apres", redemarrer=False):
    """« apres » : les travaux commencés finissent, aucun autre ne démarre, puis l'Atelier s'arrête.
    « maintenant » : les travaux en cours sont interrompus et rendus à la file (ils reprendront).
    `redemarrer` : l'Atelier se relance tout seul une fois arrêté (après une mise à jour de son code)."""
    mode = "maintenant" if mode == "maintenant" else "apres"
    with verrou:
        _etat["arret"] = mode
        _etat["redemarrer"] = bool(redemarrer)
        en_cours = list(_actifs)
        _signaler()
    if mode == "maintenant":
        for ident in en_cours:
            journal.ecrire(ident, "arrêt immédiat de l'Atelier demandé")
            outils.interrompre(ident, outils.Interrompu)
        with _carte.cond:
            _carte.cond.notify_all()
    return {"arret": mode, "redemarrer": bool(redemarrer), "en_cours": en_cours}


def arret_immediat(delai=30.0):
    """Arrêt synchrone (le serveur se ferme : Ctrl+C, fin du programme) : les travaux en cours sont interrompus,
    leurs programmes arrêtés, et on attend qu'ils aient rendu la main avant d'enregistrer la file."""
    with verrou:
        _etat["arret"] = "maintenant"
        _etat["quitter"] = None
        fils = dict(_actifs)
        _signaler()
    for ident in fils:
        journal.ecrire(ident, "l'Atelier se ferme")
        outils.interrompre(ident, outils.Interrompu)
    with _carte.cond:
        _carte.cond.notify_all()
    limite = time.time() + delai
    for fil in fils.values():
        fil.join(max(0.1, limite - time.time()))
    IMAGES.arreter()
    sauver()


def annuler_arret():
    with verrou:
        _etat["arret"] = None
        _etat["redemarrer"] = False
        _signaler()


def _lire_fichier_stop():
    if os.path.exists(FICHIER_STOP) and not _etat["arret"]:
        try:
            with open(FICHIER_STOP, encoding="utf-8", errors="replace") as f:
                texte = f.read().lower()
        except OSError:
            texte = ""
        demander_arret("maintenant" if "maintenant" in texte else "apres", redemarrer="redemarrer" in texte)


def _fin_arret():
    """Plus aucun travail en cours : on enregistre et on rend la main au serveur."""
    sauver()
    try:
        if os.path.exists(FICHIER_STOP):
            os.remove(FICHIER_STOP)
    except OSError:
        pass
    quitter, _etat["quitter"] = _etat["quitter"], None
    if quitter:
        threading.Thread(target=quitter, kwargs={"redemarrer": bool(_etat.get("redemarrer"))}, daemon=True).start()


def demarrer():
    if _etat["demarree"]:
        return
    _etat["demarree"] = True
    try:
        if os.path.exists(FICHIER_STOP):  # un STOP resté d'une fois précédente ne doit pas empêcher de démarrer
            os.remove(FICHIER_STOP)
        if os.path.exists(C["verrou_atelier"]):  # verrou resté après un arrêt brutal
            os.remove(C["verrou_atelier"])
    except OSError:
        pass
    journal.nettoyer()
    reprendre()
    sauver()
    with verrou:
        copie = [dict(t) for t in travaux]
    vision.reprendre(copie)  # contrôles coupés par l'arrêt : ils repartent, ou disent pourquoi ils n'ont pas eu lieu
    sonde.demarrer()
    threading.Thread(target=boucle, daemon=True, name="repartiteur").start()
