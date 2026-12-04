"""Contrôle par vision de chaque résultat, et traduction des descriptions en anglais (P-108).

Règle : l'Atelier n'appelle JAMAIS l'API Claude lui-même. Tout passe par le module commun `outils/credits_api`, qui
vérifie l'enveloppe validée par jonathan avant chaque appel et s'arrête seul au plafond (un test le vérifie).

Réglage par usage (`reglages.json`, dans le dossier des projets ; page « Tableau de bord » ou `atelier.py reglages`) :
- « api »       : l'API Claude tant que l'enveloppe le permet, puis le modèle local quand elle est vide ;
- « local »     : le modèle de vision local, sur la carte graphique, sans crédit ;
- « desactive » : rien.

Le contrôle se fait APRÈS le travail, à part : il ne peut pas faire échouer une demande. Par l'API, il part tout de
suite et ne retarde rien (il n'utilise pas la carte). Par le modèle local, c'est une demande « controle_vision » de
la file, servie après toutes celles qui attendent : la carte reste à un seul modèle à la fois. Limite connue : si la
file est vide, il prend la carte aussitôt, et la demande suivante attend la fin de ce contrôle (à revoir avec
l'ordonnanceur, P-119). Chaque élément de la Galerie porte
ensuite sa note et ses défauts, ou « non contrôlé » avec la raison (`controles.json` du projet)."""
import hashlib
import os
import queue
import sys
import threading
import time
import traceback

from . import projets, registre, simulation
from .config import C, separateurs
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
MAX_IMAGES = 6  # image de référence + 4 vues + les gros plans de la tête
VUES = ("face", "dos", "profil", "dessus", "tete")
_local = threading.local()  # ce que le contrôle en cours concerne (lu par le fournisseur local)
_attente = queue.Queue()
_fil = {"lance": False}
_credits = {"module": None, "raison": ""}
# Un appel payant à la fois. Le module des crédits réserve désormais lui-même le montant avant l'appel (P-122) ; ce
# verrou reste pour une copie plus ancienne du module sur le PC, et pour ne pas charger l'API de contrôles en rafale.
_verrou_appel = threading.Lock()
_verrou = threading.Lock()


# ------------------------------------------------------------------ le module des crédits
def credits():
    """Le module commun `credits_api`, ou None s'il est introuvable (copie de l'Atelier sans le dépôt du jeu).
    Seule une réussite est retenue : un dépôt mis à jour sur le PC est vu sans redémarrer l'Atelier."""
    with _verrou:
        if _credits["module"] is not None:
            return _credits["module"]
        if simulation.active():  # tests et essais : aucun appel réseau, et un journal à part du vrai mois.
            # Imposé, pas « par défaut » : une variable déjà posée sur la machine ne doit pas rendre l'appel réel.
            os.environ["CREDITS_API_SIMULATION"] = "1"
            os.environ["CREDITS_API_DOSSIER"] = os.path.join(C["projets"], "credits_simulation")
        racines = [os.path.dirname(C["atelier"])]  # dans le dépôt : outils/atelier_ia à côté de outils/credits_api
        if C.get("depot_jeu"):
            racines.append(os.path.join(str(C["depot_jeu"]), "outils"))  # copie du PC : le dépôt du jeu
        _credits["raison"] = ""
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
                sys.modules.pop("credits_api", None)  # un import raté ne reste pas en mémoire à moitié fait
                _credits["raison"] = (f"module des crédits illisible ou trop ancien ({type(e).__name__} : {e}) : "
                                      "mettre à jour le dépôt du jeu sur le PC")
        if _credits["module"] is None and not _credits["raison"]:
            _credits["raison"] = ("module des crédits introuvable (outils/credits_api : mettre à jour le dépôt du jeu "
                                  "sur le PC)")
        return _credits["module"]


def _mode(c, reglage, usage):
    """Le mode demandé au module des crédits. Le réglage « API » de l'Atelier veut dire « API puis local » (auto),
    SAUF si le barème de jonathan dit autre chose pour cet usage (manuel, désactivé, local) : le barème l'emporte."""
    if reglage != "api":
        return MODE_CREDITS[reglage]
    try:
        bareme = c.modes.mode_de(usage, None)
    except Exception:
        bareme = "auto"
    return None if bareme in ("manuel", "desactive", "local") else "auto"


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


def fichiers_locaux(fiche):
    """Où sont, sur ce PC, le programme, les poids et le projecteur d'images du modèle local : ({nom: chemin},
    [noms introuvables]). config.json peut les remplacer (vision_programme, vision_poids, vision_projecteur) :
    changer de version du modèle ou du moteur ne demande pas de toucher à modeles.json."""
    def chemin(cle):
        v = separateurs(str(C.get("vision_" + cle) or fiche.get(cle) or ""))
        return v if not v or os.path.isabs(v) else os.path.join(C["local"], v)
    f = {cle: chemin(cle) for cle in ("programme", "poids", "projecteur")}
    return f, [cle for cle, v in f.items() if not v or not os.path.isfile(v)]


def modele_local():
    """(identifiant, fiche) du modèle de vision local utilisable, ou (None, raison). En simulation le modèle est
    simulé, sauf si la configuration demande le vrai lanceur (simulation_vision_locale = « reel », pour les tests)."""
    if simulation.active() and C.get("simulation_vision_locale") != "reel":
        return ("vision_simulee", {"nom": "vision simulée", "moteur": "simulation"}) \
            if C.get("simulation_vision_locale") else (None, "modèle local non installé (simulation)")
    ident = registre.recommande("vision")
    if not ident:
        return None, "aucun modèle de vision local disponible dans modeles.json"
    fiche = registre.entree(ident)
    chemins, manquants = fichiers_locaux(fiche)
    if manquants:
        return None, ("modèle local non installé sur ce PC : " + ", ".join(
            f"{cle} introuvable ({chemins[cle] or 'chemin non donné'})" for cle in manquants))
    return ident, fiche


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
                usages[reglage] = {"usage": usage, "mode_bareme": c.modes.mode_de(usage, None),
                                   "plafond": u.get("plafond"), "depense": u.get("depense"),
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
    """Ce qui a été regardé, par son CONTENU seul (ni nom ni date : la Galerie montre une copie du modèle sous un
    autre nom) : si un fichier change (élément refait), l'ancien verdict ne vaut plus ; s'il est seulement réécrit à
    l'identique, il vaut toujours."""
    out = []
    for f in fichiers:
        try:
            h = hashlib.sha1()
            with open(f, "rb") as fic:
                for bloc in iter(lambda: fic.read(1 << 20), b""):
                    h.update(bloc)
            out.append(h.hexdigest()[:16])
        except OSError:
            out.append("absent")
    return "|".join(out)


def temoins(r, images):
    """Les fichiers qui disent si un résultat a changé. Pour un modèle 3D : le modèle lui-même et son image de
    référence (ses vues sont recalculées à chaque passage, même quand on ne refait que ses sons)."""
    if isinstance(r, dict) and str(r.get("cle") or "").startswith("3d:") and os.path.isfile(str(r.get("glb") or "")):
        return [f for f in (r.get("reference"), r["glb"]) if f and os.path.isfile(str(f))]
    return list(images)


def noter(p, cle, verdict):
    """Range le verdict d'un élément et rend celui qui est en vigueur. Le dernier remplace le précédent, sauf deux cas
    où l'ancien reste : l'annonce « en file » arrivée après le verdict qu'elle annonce, et un « non contrôlé »
    (désactivé, enveloppe vide, panne) sur des fichiers inchangés déjà notés (un verdict payé ne se perd pas ; l'essai
    manqué est gardé à côté, dans `dernier_essai`)."""
    verdict = dict(verdict, cle=cle, date=time.strftime("%Y-%m-%d %H:%M"))
    def ranger(v):
        v = v if isinstance(v, dict) else {}
        ancien = v.get(cle) if isinstance(v.get(cle), dict) else {}
        if verdict.get("en_file") and ancien.get("demande_controle") == verdict["en_file"]:
            return v
        if ancien.get("fait") and not verdict.get("fait") and ancien.get("empreinte") == verdict.get("empreinte"):
            essai = {k: verdict.get(k) for k in ("raison", "cause", "date", "en_file") if verdict.get(k)}
            v[cle] = dict(ancien, dernier_essai=essai)
            return v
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
    if modele_perime(r):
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


def modele_perime(r):
    """Vrai si le modèle 3D d'un sujet Tout-en-un est périmé : son image de référence vient d'être refaite sans que
    la 3D suive. Le recontrôler jugerait l'ancien modèle face à la nouvelle image (vu sur le PC le 01/12 : 10
    contrôles payés pour rien)."""
    fichier = str((r or {}).get("resultat") or "")
    if not fichier.lower().endswith(".json") or not os.path.isfile(fichier):
        return False
    fiche = lire_json(fichier, {})
    etapes = fiche.get("etapes") if isinstance(fiche, dict) else None
    return isinstance(etapes, dict) and bool((etapes.get("3d") or {}).get("perime"))


def _sujet(t):
    """Ce qui était demandé, pour que le contrôle compare le résultat à la bonne description."""
    q = t.get("params") or {}
    r = t.get("resultat") if isinstance(t.get("resultat"), dict) else {}
    plan = q.get("plan") if isinstance(q.get("plan"), dict) else {}
    sujet = (plan.get("criteres") or {}).get("description") or ""
    if not sujet and q.get("version_de"):  # « nouvelle version » depuis la Galerie : la description est un nom de fichier
        sujet = q.get("prompt_brut") or ""
    if not sujet and r.get("resultat"):  # reprise d'un Tout-en-un : la description est dans le fichier du sujet
        fiche = lire_json(str(r["resultat"]), {})
        if isinstance(fiche, dict):
            sujet = ((fiche.get("plan") or {}).get("criteres") or {}).get("description") or ""
    return str(sujet or q.get("description") or q.get("prompt_brut") or r.get("prompt") or t.get("titre") or "")[:600]


PROJET_DU_JEU = "pacte_de_cendre"  # la grille du contrôle (credits_api) est écrite pour ce projet


def regle_pose(description="", criteres=None):
    """La règle « pose la plus allongée » (jonathan, 03/12/2026), dite au contrôle par vision d'une image de
    référence : la règle commune, puis celle de chaque type de corps reconnu dans la description (toutes, si aucun ne
    l'est). Une pose repliée est un défaut BLOQUANT qui commence par « pose : » : l'image est refusée et la raison se
    lit dans la Galerie (« image de référence refusée après 3 essais (pose : corps enroulé) »)."""
    from . import controle
    types = controle.types_de_corps(description, criteres)
    regles = types or [(nom, regle) for nom, _, regle in controle.TYPES_DE_CORPS]
    debut = ("Pose (si c'est une créature ou un personnage) : " if not types else "Pose : ")
    if types and all(nom in controle.ACCROUPIS for nom, _ in types):
        # Grenouille, rainette, crapaud (jonathan, 04/12) : la pose neutre légèrement accroupie est la bonne.
        return (debut + f"{types[0][0][0].upper()}{types[0][0][1:]} : {types[0][1]}. Un seul animal, aucun socle ni "
                "support. Des pattes arrière pliées à côté du corps sont normales et ne sont PAS un défaut. Si "
                "l'animal est en plein saut, aplati au sol, ou si une patte est cachée sous le ventre, collée au "
                "corps ou croisée avec une autre, écris un défaut qui commence par « [BLOQUANT] pose : » et dis "
                "quelle patte, même si tout le reste est parfait. Dans ton résumé, dis la pose avec des mots "
                "simples (accroupie ou en plein saut ; pattes visibles ou cachées). Une tête un peu tournée ou une "
                "vue un peu de biais n'est pas un défaut de pose.")
    return (debut + controle.POSE_COMMUNE + ". "
            + " ".join(f"{nom[0].upper()}{nom[1:]} : {regle}." for nom, regle in regles)
            + " Si la pose n'est pas celle-là (corps enroulé, lové ou en boule, assis, accroupi ou couché, ailes "
              "repliées, pattes repliées sous le corps, membres croisés ou qui touchent le corps, queue enroulée), "
              "écris un défaut qui commence par « [BLOQUANT] pose : » et dis ce qui est replié, même si tout le "
              "reste est parfait : une pose repliée n'est jamais acceptable, même « légèrement ». Dans ton résumé, "
              "dis la pose avec des mots simples (corps droit ou enroulé ; debout, couché, assis ou en plein saut ; "
              "ailes ouvertes ou repliées). Une tête un peu tournée ou une vue un peu de biais n'est pas un défaut "
              "de pose.")


def regles_du_projet(p, type_="", images=(), description=None, criteres=None):
    """Ce que le contrôleur doit savoir du projet et de l'Atelier pour ne pas inventer de défauts : le style du
    PROJET (la grille commune parle du jeu, elle ne vaut pas pour « Essais libres »), et ce qui est voulu.
    `description` (image de référence d'un sujet à modéliser en 3D seulement) : ajoute la règle de pose."""
    r = []
    if p and p.get("id") != PROJET_DU_JEU:
        blocs = projets.prompts_bruts(p).get("blocs")
        style = str((blocs if isinstance(blocs, dict) else {}).get("style") or "").strip()
        r.append(f"Ce résultat appartient au projet « {p.get('nom') or p.get('id')} », qui n'est PAS le jeu Pacte de "
                 "Cendre : ne juge ni le style anime ni les règles du monde de ce jeu. "
                 + (f"Style demandé pour ce projet : {style[:300]}." if style
                    else "Aucun style n'est imposé : juge la qualité, pas le style."))
    if type_ not in ("sol", "audio"):
        r.append("Le fond blanc uni est voulu (l'Atelier travaille sur fond blanc) : ce n'est pas un défaut.")
    if any(os.path.splitext(os.path.basename(str(f)))[0] == "reference" for f in images) and len(images) > 1:
        r.append("L'image de référence doit montrer le sujet seul et entier, sans sol, sans décor et sans ombre "
                 "portée : un sol ou un décor dans la référence est un défaut à signaler.")
    if type_ == "image" and description is not None:
        r.append(regle_pose(description, criteres))
    return " ".join(r)


def _contexte(t, images, p=None):
    noms = ", ".join(os.path.splitext(os.path.basename(f))[0] for f in images)
    genre = {"image": "image générée", "sol": "texture de sol répétable (la seconde image la montre posée 3 × 3 : "
             "chercher les coutures)", "modele3d": "modèle 3D", "tout_en_un": "modèle 3D d'un sujet du jeu",
             "squelette": "modèle 3D avec squelette", "parties": "modèle 3D découpé en parties"}.get(t["type"], t["type"])
    if p is not None and p.get("id") != PROJET_DU_JEU:
        genre = genre.replace(" d'un sujet du jeu", "")
    return (f"Résultat de l'Atelier IA : {genre}. Images montrées : {noms}."
            + (" La première est l'image de référence, les autres sont des vues du modèle 3D." if "reference" in noms
               and len(images) > 1 else "") + consigne_dos(noms) + " " + regles_du_projet(p, t["type"], images)).strip()


def consigne_dos(noms):
    """Un modèle fait depuis une seule image de face a un dos inventé par le moteur : le contrôle doit le regarder."""
    if "dos" not in noms.split(", "):
        return ""
    return (" Regarde aussi la vue « dos » : l'arrière doit continuer l'avant (mêmes couleurs, mêmes matières, "
            "vêtements, pelage ou armure qui se prolongent). Un dos en taches floues, aux couleurs sans rapport avec "
            "l'avant, ou vide là où l'avant est détaillé, est un défaut : écris « dos incohérent avec l'avant ».")


# ------------------------------------------------------------------ le contrôle
def a_controler(type_, r):
    """Vrai si ce résultat sera regardé : la file le note avec l'état « fini », pour qu'un contrôle coupé par un arrêt
    soit repris au démarrage et que la ligne de commande sache qu'un verdict va suivre."""
    try:
        return type_ != "controle_vision" and reglages()["controle"] != "desactive" and bool(cibles(type_, r))
    except Exception:
        return False


def controler(p, cle, images, description="", contexte="", demande="", reglage=None, force=True, temoins=None,
              direct=None):
    """Contrôle un élément maintenant et range le verdict. Ne lève jamais d'exception.
    `direct` (fonction(images, description, contexte) -> verdict) : quand le contrôle revient au modèle LOCAL, il
    tourne tout de suite par cette fonction, dans le travail en cours, au lieu d'attendre son tour dans la file (la
    boucle « contrôler, corriger, recontrôler » a besoin du verdict pour continuer).
    Rend le verdict : {fait, ok, note, defauts, resume, fournisseur, modele, cout} ou {fait: False, raison, cause}.
    Sans `force`, un élément déjà contrôlé dont les fichiers n'ont pas changé garde son verdict (refaire seulement
    les sons d'un sujet ne repaie pas le contrôle de son modèle)."""
    reglage = reglage or reglages()["controle"]
    base = {"demande": demande, "empreinte": _empreinte(temoins or images), "reglage": reglage,
            "images": [os.path.basename(str(f)) for f in images]}
    if not force:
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
                _local.cible = {"projet": p["id"], "cle": cle, "demande": demande, "empreinte": base["empreinte"],
                                "direct": direct}
                try:
                    with _verrou_appel:
                        if simulation.active() and reglage == "api":
                            simulation.attendre_controle()
                        v = c.controle_visuel([str(f) for f in images], description, usage=USAGES["controle"],
                                              contexte=contexte, mode=_mode(c, reglage, USAGES["controle"]),
                                              simulation=True if simulation.active() else None)
                finally:
                    _local.cible = None
    except (AttributeError, TypeError) as e:  # le module du dépôt du jeu n'a pas (encore) cette fonction
        traceback.print_exc()
        v = {"fait": False, "cause": "module_absent",
             "raison": f"module des crédits trop ancien ({e}) : mettre à jour le dépôt du jeu sur le PC"}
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
    if cible.get("direct"):
        try:
            v = cible["direct"]([str(i) for i in images], description, contexte)
        except Exception as e:
            return {"fait": False, "raison": f"contrôle local en erreur : {type(e).__name__} : {e}", "cause": "local_erreur"}
        return dict(v, fait=True, fournisseur="local", modele=fiche.get("nom") or ident, cout=0.0)
    from . import file
    numero = file.ajouter("controle_vision", "Contrôle par vision : " + cible["cle"],
                          {"images": [str(i) for i in images], "description": description, "contexte": contexte,
                           "cle": cible["cle"], "pour": cible.get("demande") or "", "modele_vision": ident,
                           "empreinte": cible.get("empreinte") or ""},
                          cible["projet"], "Atelier")
    return {"fait": False, "raison": f"en file : le modèle local passera après les travaux (demande {numero})",
            "cause": "en_file", "demande_controle": numero}


def controle_local_sans_verdict(t):
    """Une demande « controle_vision » a fini en échec ou annulée : l'élément ne reste pas « en file » pour toujours,
    il dit pourquoi il n'a pas été regardé."""
    q = t.get("params") or {}
    if t.get("type") != "controle_vision" or not q.get("cle"):
        return
    try:
        p = projets.charger(t["projet"])
        en_vigueur = controles(p).get(q["cle"]) or {}
        annonce = en_vigueur.get("en_file") or (en_vigueur.get("dernier_essai") or {}).get("en_file")
        if annonce != t["id"]:
            return  # un autre verdict est arrivé depuis
        quoi = "annulé" if t.get("etat") == "annulé" else "en échec"
        noter(p, q["cle"], {"fait": False, "cause": "local_erreur", "demande": q.get("pour") or "",
                            "empreinte": q.get("empreinte") or "", "reglage": reglages()["controle"],
                            "raison": f"contrôle local {quoi} : {str(t.get('message') or '')[:300]} (demande {t['id']})"})
        from . import file
        file.rafraichir_vision(t["projet"], q["cle"])
    except Exception:
        traceback.print_exc()


def reprendre(travaux):
    """Au démarrage de l'Atelier : les contrôles qu'un arrêt a coupés repartent (demandes finies dont le verdict
    était encore attendu), et les contrôles locaux abandonnés pendant l'arrêt disent pourquoi."""
    for t in travaux:
        try:
            if t.get("type") == "controle_vision":
                if t.get("etat") in ("échec", "annulé"):
                    controle_local_sans_verdict(t)
            elif t.get("etat") == "fini" and ((t.get("controle") or {}).get("vision") or {}).get("en_attente"):
                apres_travail(t)
        except Exception:
            traceback.print_exc()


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
    verdicts = [controler(p, cle, images, _sujet(t), _contexte(t, images, p), t["id"], reglage, force=False,
                          temoins=temoins(t.get("resultat"), images))
                for cle, images in cibles(t["type"], t.get("resultat"))]
    from . import file
    file.noter_vision(t["id"], [v["cle"] for v in verdicts])  # sans verdict : retire seulement la marque d'attente
    for v in verdicts:
        if v.get("fait") and not v.get("ok") and v.get("demande") == t["id"]:
            if projets.est_prive(p):  # le journal du serveur se lit hors du projet : ni titre ni défauts
                print(f"CONTRÔLE · demande {t['id']} · projet privé : défauts vus (détail dans son projet)", flush=True)
                continue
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
        with _verrou_appel:
            r = c.traduire_prompt(description, categorie, usage=USAGES["prompts"],
                                  mode=_mode(c, reglage, USAGES["prompts"]),
                                  simulation=True if simulation.active() else None)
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


def prompt_traduit(q, prompt):
    """Dans le TRAVAIL (jamais dans la requête qui crée la demande : un appel réseau n'y a pas sa place) : remplace
    le sujet français en tête d'un prompt assemblé par l'Atelier par sa traduction, si le réglage le demande."""
    sujet = str(q.get("sujet_fr") or "")
    if not sujet or not q.get("prompt_assemble") or not str(prompt).startswith(sujet):
        return prompt
    return sujet_anglais(sujet, str(q.get("categorie_sujet") or ""), appeler=True) + str(prompt)[len(sujet):]
