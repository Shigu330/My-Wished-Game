"""Projets de l'Atelier. Chaque projet a son dossier <projets>\\<id>\\ avec projet.json, qui dit où vont ses
résultats, ses prompts (styles par défaut propres au projet), sa galerie, sa validation et son historique.

- « pacte_de_cendre » : le jeu, projet par défaut ; ses fichiers restent là où ils étaient (nuit_3d\\…), projet.json
  ne fait qu'y pointer (avec ${nuit}, ${jeu_galerie}… repris de config.json) ;
- « essais_libres » : toujours présent, pour des tests sans rapport avec le jeu (styles neutres) ;
- les autres : créés par « Nouveau projet » (page, API ou CLI), rangés entièrement dans leur dossier.

La file GPU reste unique : chaque demande porte seulement l'identifiant de son projet."""
import os
import re
import shutil
import threading
import time

from .config import C, separateurs
from .stockage import ecrire_json, lire_json, modifier_json

_verrou = threading.Lock()
SOUS_DOSSIERS = ("images", "sols", "modeles", "squelettes", "musiques", "bruitages", "travail", "tout_en_un")

STYLES_NEUTRES = {
    "_doc": "Modèles de prompt du projet (le prompt final = description + suite de la catégorie). Styles neutres : "
            "rien d'imposé, à régler dans l'onglet Prompts.",
    "creature": "full body, single subject centered and fully visible, three-quarter front view, plain pure white "
                "background, no ground, no shadow, no text",
    "eveil": "", "legendaire": "",
    "decor": "single object centered and fully visible, three-quarter view from slightly above, plain pure white "
             "background, no ground, no shadow, no text",
    "sol": "seen from directly above, flat ground, uniform coverage edge to edge, even soft lighting, no shadows, "
           "no horizon, no objects",
    "concept": "", "portrait": "", "icone": "single object centered, plain flat background, no text",
    "negatif_3d": "", "negatif_image": ""}


def _resoudre(v):
    if isinstance(v, str):
        return separateurs(re.sub(r"\$\{(\w+)\}", lambda m: str(C.get(m.group(1), m.group(0))), v))
    if isinstance(v, dict):
        return {k: _resoudre(x) for k, x in v.items()}
    if isinstance(v, list):
        return [_resoudre(x) for x in v]
    return v


def _dossier(ident):
    return os.path.join(C["projets"], ident)


def _modele_projet(ident, nom, description=""):
    """projet.json d'un nouveau projet : tout dans son dossier."""
    d = "${projets}\\" + ident
    return {"id": ident, "nom": nom, "description": description, "cree": time.strftime("%Y-%m-%d %H:%M"),
            "resultats": d + "\\resultats", "galerie_modeles": d + "\\resultats\\modeles_galerie",
            "catalogue_3d": d + "\\resultats\\modeles_galerie\\catalogue.json",
            "audio": d + "\\resultats\\audio", "prompts": d + "\\prompts.json", "prompts_origine": d + "\\prompts_origine.json",
            "validation": d + "\\validation.json", "historique": d + "\\historique.json",
            "sources_nuit": False, "tableau": None}


def initialiser():
    """Crée les projets indispensables s'ils n'existent pas (appelé au démarrage du serveur)."""
    os.makedirs(C["projets"], exist_ok=True)
    pacte = _dossier("pacte_de_cendre")
    if not os.path.exists(os.path.join(pacte, "projet.json")):
        os.makedirs(pacte, exist_ok=True)
        p = {"id": "pacte_de_cendre", "nom": "Pacte de Cendre", "cree": time.strftime("%Y-%m-%d %H:%M"),
             "description": "Le jeu : créatures, décors, sols, portraits, sons. Projet principal.",
             "resultats": "${nuit}\\atelier", "galerie_modeles": "${nuit}\\modeles",
             "catalogue_3d": "${nuit}\\modeles\\catalogue.json", "audio": "${nuit}\\audio",
             "prompts": "${nuit}\\prompts.json", "prompts_origine": "${nuit}\\prompts_origine.json",
             "validation": "${nuit}\\validation.json", "historique": "${projets}\\pacte_de_cendre\\historique.json",
             "sources_nuit": True, "tableau": "pacte_de_cendre"}
        ecrire_json(os.path.join(pacte, "projet.json"), p)
    if not os.path.exists(os.path.join(_dossier("essais_libres"), "projet.json")):
        creer("Essais libres", "Tests sans rapport avec le jeu (styles neutres).", ident="essais_libres")
    for p in lister():
        preparer(p)


def preparer(p):
    for s in SOUS_DOSSIERS:
        os.makedirs(os.path.join(p["resultats"], s), exist_ok=True)
    os.makedirs(p["galerie_modeles"], exist_ok=True)
    os.makedirs(os.path.join(p["audio"], "musiques"), exist_ok=True)
    os.makedirs(os.path.join(p["audio"], "bruitages"), exist_ok=True)


def lister(archives=False):
    """Les projets, sans ceux qui sont archivés (voir archiver) ; `archives=True` les donne tous."""
    out = []
    if not os.path.isdir(C["projets"]):
        return out
    for n in sorted(os.listdir(C["projets"])):
        f = os.path.join(C["projets"], n, "projet.json")
        p = lire_json(f, None) if os.path.exists(f) else None
        if isinstance(p, dict) and p.get("id") and (archives or not p.get("archive")):
            out.append(_resoudre(p))
    # Le projet par défaut en premier, puis Essais libres, puis les autres.
    rang = {C.get("projet_defaut", "pacte_de_cendre"): 0, "essais_libres": 1}
    return sorted(out, key=lambda p: (rang.get(p["id"], 2), p["nom"].lower()))


def charger(ident=None):
    ident = ident or C.get("projet_defaut", "pacte_de_cendre")
    # L'identifiant vient de la page ou de l'API : jamais de séparateur ni de « .. » (il nomme un dossier).
    if not re.fullmatch(r"[a-z0-9_]+", str(ident)):
        raise ValueError(f"projet inconnu : {ident} (projets : {', '.join(p['id'] for p in lister())})")
    f = os.path.join(_dossier(ident), "projet.json")
    p = lire_json(f, None) if os.path.exists(f) else None
    if not isinstance(p, dict):
        raise ValueError(f"projet inconnu : {ident} (projets : {', '.join(p['id'] for p in lister())})")
    return _resoudre(p)


def ident_de(nom):
    s = re.sub(r"[^a-z0-9]+", "_", nom.lower().translate(str.maketrans("àâäéèêëîïôöùûüç", "aaaeeeeiioouuuc"))).strip("_")
    return s or "projet"


def creer(nom, description="", ident=None):
    with _verrou:
        ident = ident or ident_de(nom)
        base, k = ident, 2
        while os.path.exists(os.path.join(_dossier(ident), "projet.json")):
            ident, k = f"{base}_{k}", k + 1
        d = _dossier(ident)
        os.makedirs(d, exist_ok=True)
        p = _modele_projet(ident, nom, description)
        ecrire_json(os.path.join(d, "projet.json"), p)
        for f in ("prompts.json", "prompts_origine.json"):
            ecrire_json(os.path.join(d, f), STYLES_NEUTRES)
        ecrire_json(os.path.join(d, "validation.json"), {})
    p = charger(ident)
    preparer(p)
    return p


def est_prive(p):
    """Un projet privé n'est nommé et montré que dans sa propre vue : ni bandeau « nouveaux dans… », ni « Tous les
    projets », ni titres de ses demandes dans la file vue d'un autre projet. « Essais libres » (les essais personnels
    de jonathan) est privé d'office ; la clé « prive » de projet.json le règle pour chaque projet."""
    v = p.get("prive")
    return bool(v) if v is not None else p.get("id") == "essais_libres"


def prives():
    """Les identifiants des projets privés (archivés compris)."""
    return {p["id"] for p in lister(archives=True) if est_prive(p)}


def rendre_prive(ident, prive=True):
    """Règle la clé « prive » d'un projet et rend le projet."""
    p = charger(ident)
    with _verrou:
        modifier_json(os.path.join(_dossier(p["id"]), "projet.json"), {}, lambda v: dict(v, prive=bool(prive)))
    return charger(p["id"])


def archiver(ident, remettre=False):
    """Retire un projet des listes (ou l'y remet) SANS rien supprimer : son dossier, ses résultats et sa Galerie
    restent en place, et il se rouvre par son identifiant. Le projet par défaut et « Essais libres » ne s'archivent
    pas. Rend le projet."""
    p = charger(ident)
    if not remettre and p["id"] in (C.get("projet_defaut", "pacte_de_cendre"), "essais_libres"):
        raise ValueError(f"le projet « {p['nom']} » ne s'archive pas : l'Atelier en a toujours besoin")
    f = os.path.join(_dossier(p["id"]), "projet.json")

    def maj(v):
        if remettre:
            v.pop("archive", None)
        else:
            v["archive"] = time.strftime("%Y-%m-%d %H:%M")
        return v
    with _verrou:
        modifier_json(f, {}, maj)
    return charger(p["id"])


# ------------------------------------------------------------------ prompts, validation, historique
def prompts_bruts(p):
    """prompts.json tel quel (avec ses {blocs}) : c'est ce que l'onglet Prompts montre et modifie."""
    for f in (p["prompts"], p["prompts_origine"]):
        d = lire_json(f, None)
        if isinstance(d, dict):
            return d
    return dict(STYLES_NEUTRES)


def resoudre_blocs(texte, blocs, profondeur=0):
    """Remplace {nom} par le bloc du même nom (un bloc peut en reprendre un autre)."""
    if not isinstance(texte, str) or profondeur > 4:
        return texte
    nouveau = re.sub(r"\{(\w+)\}", lambda m: blocs.get(m.group(1), m.group(0)), texte)
    return resoudre_blocs(nouveau, blocs, profondeur + 1) if nouveau != texte else nouveau


def prompts(p):
    """Modèles de prompt prêts à l'emploi : les {blocs} sont remplacés par leur texte."""
    d = prompts_bruts(p)
    blocs = d.get("blocs", {}) if isinstance(d.get("blocs"), dict) else {}
    return {k: (resoudre_blocs(v, blocs) if isinstance(v, str) else v) for k, v in d.items()}


def ecrire_prompts(p, valeurs):
    if not isinstance(valeurs, dict):
        raise ValueError("prompts : il faut un objet {clé: texte}")
    with _verrou:
        d = prompts_bruts(p)
        for k, v in valeurs.items():
            if k.startswith("bloc:") and isinstance(v, str):
                d.setdefault("blocs", {})[k[5:]] = v
            elif isinstance(v, (str, dict)):
                d[k] = v
        ecrire_json(p["prompts"], d, sauvegarde=True)
    return d


def prompts_origine(p):
    if os.path.exists(p["prompts_origine"]):
        shutil.copy(p["prompts_origine"], p["prompts"])
    return prompts_bruts(p)


# Le projet du jeu travaille sur SA copie des prompts (prompts.json de son dossier). Vu sur le PC le 04/12 : après
# une mise à jour de l'Atelier, cette copie gardait les anciens textes (la grenouille « en plein saut », les prompts
# trop longs) sans que rien ne le dise. L'exemple livré avec l'Atelier est la référence de ce projet.
EXEMPLES_PROMPTS = {"pacte_de_cendre": "prompts_pacte_de_cendre.json"}


def prompts_en_retard(p):
    """Ce qui sépare les prompts du projet de l'exemple livré avec l'Atelier : {exemple, differents: [clés]}
    (« bloc:nom » pour un bloc). Sans exemple pour ce projet : exemple vide, rien de différent. Une clé que le
    projet a en plus n'est pas un retard."""
    nom = EXEMPLES_PROMPTS.get(p.get("id"))
    exemple = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "exemples", nom) if nom else ""
    reference = lire_json(exemple, None) if exemple else None
    if not isinstance(reference, dict):
        return {"exemple": "", "differents": []}
    actuel = prompts_bruts(p)
    blocs_ref = reference.get("blocs") if isinstance(reference.get("blocs"), dict) else {}
    blocs = actuel.get("blocs") if isinstance(actuel.get("blocs"), dict) else {}
    differents = ["bloc:" + k for k, v in blocs_ref.items() if blocs.get(k) != v]
    differents += [k for k, v in reference.items() if k != "blocs" and not k.startswith("_") and actuel.get(k) != v]
    return {"exemple": exemple, "differents": sorted(differents)}


def validation(p):
    v = lire_json(p["validation"], {})
    return v if isinstance(v, dict) else {}


STATUTS = {"valide": "validé", "validé": "validé", "rejete": "rejeté", "rejeté": "rejeté", "a_refaire": "à refaire",
           "à refaire": "à refaire", "a refaire": "à refaire", "refaire": "à refaire", "a_juger": "à juger",
           "à juger": "à juger", "efface": "à juger"}


def statut_normal(s):
    """« valide », « a_refaire »… (sans accents, pour la ligne de commande) -> statut de la Galerie."""
    if not s:
        return s
    if s.lower() not in STATUTS:
        raise ValueError(f"statut inconnu : {s} (validé, rejeté, à refaire, à juger)")
    return STATUTS[s.lower()]


def valider(p, cle, statut, note="", auteur="jonathan"):
    """Pose un avis sur un élément de la Galerie. Chaque avis s'ajoute à l'historique de l'élément (qui, quand,
    quel statut, quelle note) : on voit par où un élément est passé avant d'être validé. « à juger » retire l'avis
    courant mais garde l'historique."""
    statut = statut_normal(statut)
    if not statut:
        raise ValueError("statut manquant (validé, rejeté, à refaire, à juger)")
    if not cle or not isinstance(cle, str):
        raise ValueError("clé de Galerie manquante")
    date = time.strftime("%Y-%m-%d %H:%M")

    def maj(v):
        ancien = v.get(cle) if isinstance(v.get(cle), dict) else {}
        histo = list(ancien.get("historique") or [])
        if not histo and ancien.get("statut"):  # avis d'avant l'historique : il devient sa première ligne
            histo.append({"statut": ancien["statut"], "note": ancien.get("note", ""), "date": ancien.get("date", ""),
                          "auteur": ancien.get("auteur", "jonathan")})
        histo.append({"statut": statut, "note": note or "", "date": date, "auteur": auteur})
        v[cle] = {"statut": statut, "note": note or "", "date": date, "auteur": auteur, "historique": histo[-30:]}
    v = modifier_json(p["validation"], {}, maj, sauvegarde=True)
    return v[cle]


def historiser(p, travail):
    """Une ligne par travail terminé dans l'historique du projet."""
    ligne = {k: travail.get(k) for k in ("id", "type", "titre", "modele", "etat", "origine", "lot", "debut", "fin",
                                         "resultat", "message", "controle", "comparaison")}
    if (travail.get("params") or {}).get("brut"):
        ligne["brut"] = True  # prompt brut voulu : visible dans l'historique
    modifier_json(p["historique"], [], lambda h: (h if isinstance(h, list) else [])[-1999:] + [ligne], indent=0)
