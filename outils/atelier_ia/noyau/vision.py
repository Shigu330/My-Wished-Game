"""Contrôle par vision de chaque résultat, et traduction des descriptions en anglais (P-108).

Règle : l'Atelier n'appelle JAMAIS l'API Claude lui-même. Tout passe par le module commun `outils/credits_api`, qui
vérifie l'enveloppe validée par jonathan avant chaque appel et s'arrête seul au plafond (un test le vérifie).

Réglage par usage (`reglages.json`, dans le dossier des projets ; page « Tableau de bord » ou `atelier.py reglages`) :
- « api »       : l'API Claude tant que l'enveloppe le permet, puis le modèle local quand elle est vide ;
- « local »     : le modèle de vision local, sur la carte graphique, sans crédit ;
- « desactive » : rien.

Le contrôle se fait APRÈS le travail, à part : il ne retarde aucune demande et ne peut pas la faire échouer. Par
l'API, il part tout de suite (il n'utilise pas la carte). Par le modèle local, c'est une demande « controle_vision »
de la file, servie après tout le reste : la carte reste à un seul modèle à la fois. Chaque élément de la Galerie porte
ensuite sa note et ses défauts, ou « non contrôlé » avec la raison (`controles.json` du projet)."""
import hashlib
import os
import queue
import sys
import threading
import time
import traceback

from . import projets, registre, simulation
from .config import C
from .stockage import lire_json, modifier_json

FICHIER = os.path.join(C["projets"], "reglages.json")
USAGES = {"controle": "controle_atelier", "prompts": "prompts_atelier"}  # réglage -> usage du barème des crédits
CHOIX = {"api": "API (crédits ; modèle local quand l'enveloppe est vide)", "local": "Modèle local (sans crédit)",
         "desactive": "Désactivé"}
NOMS = {"controle": "Contrôle par vision de chaque résultat", "prompts": "Descriptions traduites en anglais"}
# La traduction change le prompt de chaque génération : elle reste éteinte tant que jonathan ne l'a pas comparée.
DEFAUT = {"controle": "api", "prompts": "desactive"}
# Pas de traducteur local : sans crédit, la description part telle quelle (le modèle d'image lit le français).
CHOIX_DE = {"controle": ("api", "local", "desactive"), "prompts": ("api", "desactive")}
MODE_CREDITS = {"api": "auto", "local": "local", "desactive": "desactive"}
MAX_IMAGES = 5  # image de référence + 4 vues
VUES = ("face", "dos", "profil", "dessus")
_local = threading.local()  # ce que le contrôle en cours concerne (lu par le fournisseur local)
_attente = queue.Queue()
_fil = {"lance": False}
_credits = {"module": None, "cherche": False, "raison": ""}
_verrou = threading.Lock()


# ------------------------------------------------------------------ le module des crédits
def credits():
    """Le module commun `credits_api`, ou None s'il est introuvable (copie de l'Atelier sans le dépôt du jeu)."""
    with _verrou:
        if _credits["cherche"]:
            return _credits["module"]
        _credits["cherche"] = True
        if simulation.active():  # tests et essais : aucun appel réseau, et un journal à part du vrai mois
            os.environ.setdefault("CREDITS_API_SIMULATION", "1")
            os.environ.setdefault("CREDITS_API_DOSSIER", os.path.join(C["projets"], "credits_simulation"))
        racines = [os.path.dirname(C["atelier"])]  # dans le dépôt : outils/atelier_ia à côté de outils/credits_api
        if C.get("depot_jeu"):
            racines.append(os.path.join(str(C["depot_jeu"]), "outils"))  # copie du PC : le dépôt du jeu
        for racine in racines:
            if not os.path.isfile(os.path.join(racine, "credits_api", "__init__.py")):
                continue
            if racine not in sys.path:
                sys.path.append(racine)  # en dernier : rien de l'Atelier n'est masqué par un autre outil du dépôt
            try:
                import credits_api
                credits_api.definir_fournisseur_local(controle_visuel=_controle_local, traduire_prompt=None)
                _credits["module"] = credits_api
                break
            except Exception as e:
                _credits["raison"] = f"module des crédits illisible ({type(e).__name__} : {e})"
        if _credits["module"] is None and not _credits["raison"]:
            _credits["raison"] = ("module des crédits introuvable (outils/credits_api : mettre à jour le dépôt du jeu "
                                  "sur le PC)")
        return _credits["module"]


# ------------------------------------------------------------------ réglages
def reglages():
    r = lire_json(FICHIER, {})
    r = r if isinstance(r, dict) else {}
    return {k: r[k] if r.get(k) in CHOIX_DE[k] else DEFAUT[k] for k in DEFAUT}


def regler(valeurs, auteur=""):
    """Change un ou plusieurs réglages ({"controle": "local"}). Rend les réglages en vigueur."""
    valeurs = {k: v for k, v in (valeurs or {}).items() if v not in (None, "")}
    for k, v in valeurs.items():
        if k not in DEFAUT:
            raise ValueError(f"réglage inconnu : {k} (réglages : {', '.join(DEFAUT)})")
        if v not in CHOIX_DE[k]:
            raise ValueError(f"{k} : {v!r} n'est pas un choix (choix : {', '.join(CHOIX_DE[k])})")
    if valeurs:
        def changer(r):
            r = r if isinstance(r, dict) else {}
            r.update(valeurs)
            r["modifie"] = time.strftime("%Y-%m-%d %H:%M") + (f" par {auteur}" if auteur else "")
            return r
        modifier_json(FICHIER, {}, changer)
        print("Réglages : " + ", ".join(f"{k} = {v}" for k, v in valeurs.items())
              + (f" (par {auteur})" if auteur else ""), flush=True)
    return reglages()


def modele_local():
    """(identifiant, fiche) du modèle de vision local utilisable, ou (None, raison)."""
    if simulation.active():
        return ("vision_simulee", {"nom": "vision simulée", "moteur": "simulation"}) \
            if C.get("simulation_vision_locale") else (None, "modèle local non installé (simulation)")
    ident = registre.recommande("vision")
    if not ident:
        fiches = registre.du_type("vision")
        return None, ("modèle local non installé : " + next(iter(fiches.values())).get("forces", "")
                      if fiches else "aucun modèle de vision local dans modeles.json")
    return ident, registre.entree(ident)


def etat():
    """Réglages, choix possibles, crédits restants et modèle local : pour la page et pour Claude."""
    c = credits()
    usages, actif, simule = {}, None, None
    if c is not None:
        try:
            r = c.rapport()
            actif, simule = r.get("actif"), r.get("simulation")
            for reglage, usage in USAGES.items():
                u = (r.get("usages") or {}).get(usage) or {}
                usages[reglage] = {"usage": usage, "plafond": u.get("plafond"), "depense": u.get("depense"),
                                   "appels": u.get("appels"), "disponible": round(float(c.disponible(usage)), 2)}
        except Exception as e:
            usages = {"erreur": f"{type(e).__name__} : {e}"}
    ident, fiche = modele_local()
    return {"reglages": reglages(), "choix": CHOIX, "choix_de": CHOIX_DE, "noms": NOMS, "defaut": DEFAUT,
            "credits": {"module": c is not None, "raison": _credits["raison"], "actif": actif, "simulation": simule,
                        "usages": usages},
            "local": {"modele": ident, "nom": fiche.get("nom") if ident else "", "disponible": bool(ident),
                      "raison": "" if ident else fiche}}


# ------------------------------------------------------------------ verdicts rangés par élément de la Galerie
def fichier_controles(p):
    return os.path.join(os.path.dirname(p["validation"]), "controles.json")


def controles(p):
    v = lire_json(fichier_controles(p), {})
    return v if isinstance(v, dict) else {}


def _empreinte(fichiers):
    """Ce qui a été regardé, par son CONTENU : si un fichier change (élément refait), l'ancien verdict ne vaut plus ;
    s'il est seulement réécrit à l'identique (vues recalculées à chaque passage), il vaut toujours."""
    out = []
    for f in fichiers:
        try:
            h = hashlib.sha1()
            with open(f, "rb") as fic:
                for bloc in iter(lambda: fic.read(1 << 20), b""):
                    h.update(bloc)
            out.append(f"{os.path.basename(str(f))}:{h.hexdigest()[:16]}")
        except OSError:
            out.append(os.path.basename(str(f)) + ":absent")
    return "|".join(out)


def temoins(r, images):
    """Les fichiers qui disent si un résultat a changé. Pour un modèle 3D : le modèle lui-même et son image de
    référence (ses vues sont recalculées à chaque passage, même quand on ne refait que ses sons)."""
    if isinstance(r, dict) and str(r.get("cle") or "").startswith("3d:") and os.path.isfile(str(r.get("glb") or "")):
        return [f for f in (r.get("reference"), r["glb"]) if f and os.path.isfile(str(f))]
    return list(images)


def noter(p, cle, verdict):
    """Range le verdict d'un élément (le dernier remplace le précédent) et rend celui qui est en vigueur."""
    verdict = dict(verdict, cle=cle, date=time.strftime("%Y-%m-%d %H:%M"))
    def ranger(v):
        v = v if isinstance(v, dict) else {}
        ancien = v.get(cle) if isinstance(v.get(cle), dict) else {}
        # « en file » arrivé après le verdict du contrôle local qu'il annonce : le verdict reste.
        if not (verdict.get("en_file") and ancien.get("demande_controle") == verdict["en_file"]):
            v[cle] = verdict
        return v
    garde = modifier_json(fichier_controles(p), {}, ranger)[cle]
    try:
        from web import galerie  # la Galerie garde sa liste quelques secondes : elle doit voir le nouveau verdict
        galerie.oublier_cache()
    except Exception:
        pass
    return garde


def resume(v):
    """Une ligne lisible pour un verdict : « 8/10 », « 4/10 · 2 défauts », « non contrôlé : … »."""
    if not v:
        return "non contrôlé"
    if not v.get("fait"):
        return "non contrôlé : " + str(v.get("raison") or "raison inconnue")
    n = len(v.get("defauts") or [])
    return f"{v.get('note')}/10" + (f" · {n} défaut{'s' if n > 1 else ''}" if n else "")


# ------------------------------------------------------------------ quoi regarder
def cibles(type_, r):
    """[(clé de Galerie, [images à montrer])] pour le résultat d'une demande finie. Un son n'a rien à montrer."""
    if not isinstance(r, dict) or r.get("partiel"):
        return []
    if r.get("images"):
        return [("image:" + os.path.basename(f), [f]) for f in r["images"] if os.path.isfile(str(f))]
    if r.get("apercu_3x3"):
        return [("sol:atelier_" + os.path.basename(r["apercu_3x3"]),
                 [f for f in (r.get("texture"), r["apercu_3x3"]) if f and os.path.isfile(f)])]
    cle = str(r.get("cle") or "")
    if not cle.startswith("3d:"):
        return []
    dossiers = [os.path.dirname(str(r["miniature"]))] if r.get("miniature") else []
    for base in (r.get("dossier"), os.path.dirname(str(r.get("resultat") or ""))):
        if base:
            dossiers.append(os.path.join(str(base), "vues"))
    images = []
    for d in dossiers:
        images = [os.path.join(d, v + ".png") for v in VUES if os.path.isfile(os.path.join(d, v + ".png"))]
        if images:
            break
    if not images and r.get("vues") and os.path.isfile(str(r["vues"])):
        images = [r["vues"]]  # planche de contrôle (parties)
    if not images:
        return []
    if r.get("reference") and os.path.isfile(str(r["reference"])):
        images.insert(0, r["reference"])
    return [(cle, images[:MAX_IMAGES])]


def _sujet(t):
    q = t.get("params") or {}
    plan = q.get("plan") if isinstance(q.get("plan"), dict) else {}
    return str(q.get("description") or (plan.get("criteres") or {}).get("description") or q.get("prompt")
               or t.get("titre") or "")[:600]


def _contexte(t, images):
    noms = ", ".join(os.path.splitext(os.path.basename(f))[0] for f in images)
    genre = {"image": "image générée", "sol": "texture de sol répétable (la seconde image la montre posée 3 × 3 : "
             "chercher les coutures)", "modele3d": "modèle 3D", "tout_en_un": "modèle 3D d'un sujet du jeu",
             "squelette": "modèle 3D avec squelette", "parties": "modèle 3D découpé en parties"}.get(t["type"], t["type"])
    return (f"Résultat de l'Atelier IA : {genre}. Images montrées : {noms}."
            + (" La première est l'image de référence, les autres sont des vues du modèle 3D." if "reference" in noms
               and len(images) > 1 else ""))


# ------------------------------------------------------------------ le contrôle
def controler(p, cle, images, description="", contexte="", demande="", reglage=None, force=True, temoins=None):
    """Contrôle un élément maintenant et range le verdict. Ne lève jamais d'exception.
    Rend le verdict : {fait, ok, note, defauts, resume, fournisseur, modele, cout} ou {fait: False, raison, cause}.
    Sans `force`, un élément déjà contrôlé dont les fichiers n'ont pas changé garde son verdict (refaire seulement
    les sons d'un sujet ne repaie pas le contrôle de son modèle)."""
    reglage = reglage or reglages()["controle"]
    base = {"demande": demande, "empreinte": _empreinte(temoins or images), "reglage": reglage,
            "images": [os.path.basename(str(f)) for f in images]}
    if not force and reglage != "desactive":
        ancien = controles(p).get(cle)
        if isinstance(ancien, dict) and ancien.get("fait") and ancien.get("empreinte") == base["empreinte"]:
            return ancien
    try:
        if reglage == "desactive":
            v = {"fait": False, "raison": "contrôle désactivé dans les réglages", "cause": "desactive"}
        elif not images:
            v = {"fait": False, "raison": "aucune image à montrer", "cause": "autre"}
        else:
            c = credits()
            if c is None:
                v = {"fait": False, "raison": _credits["raison"], "cause": "module_absent"}
            else:
                _local.cible = {"projet": p["id"], "cle": cle, "demande": demande, "empreinte": base["empreinte"]}
                try:
                    v = c.controle_visuel([str(f) for f in images], description, usage=USAGES["controle"],
                                          contexte=contexte, mode=MODE_CREDITS[reglage])
                finally:
                    _local.cible = None
    except Exception as e:  # le contrôle ne doit jamais rien casser
        traceback.print_exc()
        v = {"fait": False, "raison": f"contrôle en erreur : {type(e).__name__} : {e}", "cause": "autre"}
    if v.get("cause") == "en_file":
        base["en_file"] = v.get("demande_controle")
    return noter(p, cle, dict({k: x for k, x in v.items() if k != "simulation"}, **base))


def _controle_local(images, description="", usage="", contexte=""):
    """Fournisseur local donné à `credits_api` : met le contrôle dans la file de la carte (servi après tout le
    reste) et répond « en file » ; le verdict est rangé quand la demande « controle_vision » a tourné."""
    ident, fiche = modele_local()
    if not ident:
        return {"fait": False, "raison": fiche, "cause": "local_absent"}
    cible = getattr(_local, "cible", None)
    if not cible:
        return {"fait": False, "raison": "contrôle local demandé hors de l'Atelier", "cause": "autre"}
    from . import file
    numero = file.ajouter("controle_vision", "Contrôle par vision : " + cible["cle"],
                          {"images": [str(i) for i in images], "description": description, "contexte": contexte,
                           "cle": cible["cle"], "pour": cible.get("demande") or "", "modele_vision": ident,
                           "empreinte": cible.get("empreinte") or ""},
                          cible["projet"], "Atelier")
    return {"fait": False, "raison": f"en file : le modèle local passera après les travaux (demande {numero})",
            "cause": "en_file", "demande_controle": numero}


def apres_travail(t):
    """Appelé par la file quand une demande finit bien : le contrôle part à part, sans la retenir."""
    if t.get("type") == "controle_vision" or t.get("etat") != "fini":
        return
    _attente.put({k: t.get(k) for k in ("id", "type", "titre", "projet", "params", "resultat")})
    with _verrou:
        if not _fil["lance"]:
            _fil["lance"] = True
            threading.Thread(target=_boucle, daemon=True, name="controle-vision").start()


def _boucle():
    while True:
        t = _attente.get()
        try:
            _controler_travail(t)
        except Exception:
            traceback.print_exc()
        finally:
            _attente.task_done()


def _controler_travail(t):
    reglage = reglages()["controle"]
    p = projets.charger(t["projet"])
    verdicts = [controler(p, cle, images, _sujet(t), _contexte(t, images), t["id"], reglage, force=False,
                          temoins=temoins(t.get("resultat"), images))
                for cle, images in cibles(t["type"], t.get("resultat"))]
    if verdicts:
        from . import file
        file.noter_vision(t["id"], [v["cle"] for v in verdicts])
        for v in verdicts:
            if v.get("fait") and not v.get("ok"):
                print(f"CONTRÔLE · demande {t['id']} · {t.get('titre')} : {resume(v)} · "
                      + " ; ".join(v.get("defauts") or [])[:300], flush=True)


def attendre_fin(delai=30.0):
    """Attend que les contrôles partis à part soient rangés (tests, arrêt propre). Rend False si le délai passe."""
    limite = time.time() + delai
    while _attente.unfinished_tasks:
        if time.time() > limite:
            return False
        time.sleep(0.05)
    return True


def en_attente():
    return _attente.unfinished_tasks


# ------------------------------------------------------------------ descriptions en anglais
FICHIER_TRADUCTIONS = os.path.join(C["projets"], "traductions_prompts.json")


def sujet_anglais(description, categorie="", appeler=False):
    """La description en anglais (sujet court) si le réglage « prompts » le demande, sinon la description telle
    quelle. Chaque traduction est gardée : la même description ne coûte qu'une fois. Sans `appeler` (aperçus, saisie
    en direct), seule une traduction déjà faite est reprise : aucun appel, aucun coût. Ne lève jamais d'exception."""
    description = (description or "").strip()
    reglage = reglages()["prompts"]
    if not description or reglage == "desactive":
        return description
    try:
        cle = f"{categorie}|{description}"
        connu = lire_json(FICHIER_TRADUCTIONS, {})
        if isinstance(connu, dict) and connu.get(cle, {}).get("texte_en"):
            return connu[cle]["texte_en"]
        c = credits() if appeler else None
        if c is None:
            return description
        r = c.traduire_prompt(description, categorie, usage=USAGES["prompts"], mode=MODE_CREDITS[reglage])
        if not r.get("fait") or not str(r.get("texte_en") or "").strip():
            return description
        texte = str(r["texte_en"]).strip()
        def garder(d):
            d = d if isinstance(d, dict) else {}
            d[cle] = {"texte_en": texte, "fournisseur": r.get("fournisseur"), "date": time.strftime("%Y-%m-%d %H:%M")}
            return d
        modifier_json(FICHIER_TRADUCTIONS, {}, garder)
        return texte
    except Exception:
        traceback.print_exc()
        return description
