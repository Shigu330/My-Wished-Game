"""Projets de l'Atelier. Chaque projet a son dossier <projets>\\<id>\\ avec projet.json, qui dit où vont ses
résultats, ses prompts (styles par défaut propres au projet), sa galerie, sa validation et son historique.

- « pacte_de_cendre » : le jeu, projet par défaut ; ses fichiers restent là où ils étaient (nuit_3d\\…), projet.json
  ne fait qu'y pointer (avec ${nuit}, ${jeu_galerie}… repris de config.json) ;
- « essais_libres » : toujours présent, pour des tests sans rapport avec le jeu (styles neutres) ;
- les autres : créés par « Nouveau projet » (page, API ou CLI), rangés entièrement dans leur dossier.

La file GPU reste unique : chaque demande porte seulement l'identifiant de son projet."""
import json
import os
import re
import shutil
import threading
import time

from .config import C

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
        return re.sub(r"\$\{(\w+)\}", lambda m: str(C.get(m.group(1), m.group(0))), v)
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
        json.dump(p, open(os.path.join(pacte, "projet.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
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


def lister():
    out = []
    if not os.path.isdir(C["projets"]):
        return out
    for n in sorted(os.listdir(C["projets"])):
        f = os.path.join(C["projets"], n, "projet.json")
        if os.path.exists(f):
            out.append(_resoudre(json.load(open(f, encoding="utf-8"))))
    # Le projet par défaut en premier, puis Essais libres, puis les autres.
    rang = {C.get("projet_defaut", "pacte_de_cendre"): 0, "essais_libres": 1}
    return sorted(out, key=lambda p: (rang.get(p["id"], 2), p["nom"].lower()))


def charger(ident=None):
    ident = ident or C.get("projet_defaut", "pacte_de_cendre")
    f = os.path.join(_dossier(ident), "projet.json")
    if not os.path.exists(f):
        raise ValueError(f"projet inconnu : {ident} (projets : {', '.join(p['id'] for p in lister())})")
    return _resoudre(json.load(open(f, encoding="utf-8")))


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
        json.dump(p, open(os.path.join(d, "projet.json"), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        for f in ("prompts.json", "prompts_origine.json"):
            json.dump(STYLES_NEUTRES, open(os.path.join(d, f), "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        json.dump({}, open(os.path.join(d, "validation.json"), "w", encoding="utf-8"))
    p = charger(ident)
    preparer(p)
    return p


# ------------------------------------------------------------------ prompts, validation, historique
def prompts_bruts(p):
    """prompts.json tel quel (avec ses {blocs}) : c'est ce que l'onglet Prompts montre et modifie."""
    for f in (p["prompts"], p["prompts_origine"]):
        try:
            return json.load(open(f, encoding="utf-8"))
        except Exception:
            pass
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
    d = prompts_bruts(p)
    for k, v in valeurs.items():
        if k.startswith("bloc:") and isinstance(v, str):
            d.setdefault("blocs", {})[k[5:]] = v
        elif isinstance(v, (str, dict)):
            d[k] = v
    json.dump(d, open(p["prompts"], "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return d


def prompts_origine(p):
    if os.path.exists(p["prompts_origine"]):
        shutil.copy(p["prompts_origine"], p["prompts"])
    return prompts_bruts(p)


def validation(p):
    try:
        return json.load(open(p["validation"], encoding="utf-8"))
    except Exception:
        return {}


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


def valider(p, cle, statut, note=""):
    statut = statut_normal(statut)
    with _verrou:
        v = validation(p)
        if statut == "à juger":
            v.pop(cle, None)
        else:
            v[cle] = {"statut": statut, "note": note, "date": time.strftime("%Y-%m-%d %H:%M")}
        json.dump(v, open(p["validation"], "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    return v.get(cle, {"statut": "à juger"})


def historiser(p, travail):
    """Une ligne par travail terminé dans l'historique du projet."""
    with _verrou:
        try:
            h = json.load(open(p["historique"], encoding="utf-8"))
        except Exception:
            h = []
        h.append({k: travail.get(k) for k in ("id", "type", "titre", "modele", "etat", "origine", "debut", "fin",
                                               "resultat", "message", "comparaison")})
        os.makedirs(os.path.dirname(p["historique"]), exist_ok=True)
        json.dump(h[-2000:], open(p["historique"], "w", encoding="utf-8"), ensure_ascii=False, indent=0)
