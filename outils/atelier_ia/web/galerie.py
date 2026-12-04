"""Galerie d'un projet : tout ce qu'il a produit (pour Pacte de Cendre : aussi la file de nuit et le comparatif),
lu automatiquement, avec la validation du projet.

Routes (montées par web/__init__.py) :
  /galerie?projet=…               page HTML
  /galerie/donnees?projet=…       liste JSON des éléments (gardée quelques secondes : voir elements())
  /galerie/vignette?f=…           miniature JPEG 256 px (cache dans <nuit>\\vignettes)
  /galerie/valider (POST)         {projet, cle, statut, note}
  /galerie/relancer (POST)        {projet, cle, prompt} -> nouvelle version dans la file
  /galerie/orienter (POST)        {glb, lacet} -> correction manuelle de l'axe avant
  /api/archives/galerie (POST)    {projet, avant, essai, remettre} -> range ce qui est ancien (voir ranger())
  /nuit/…, /jeu/…, /projets/…, /statique/…   fichiers servis"""
import datetime
import glob
import hashlib
import os
import random
import subprocess
import threading
import time
from urllib.parse import quote, unquote

from PIL import Image

from noyau import dossiers_jeu, file, projets, registre, simulation, vision
from noyau.config import C
from noyau.outils import SANS_FENETRE, dans, horodate, lire_json
from noyau.stockage import ecrire_json, modifier_json
from travaux import boucle

NUIT = C["nuit"]
JEU = C["jeu_galerie"]
PROJETS = C["projets"]
VIGNETTES = os.path.join(NUIT, "vignettes")
BOITES = os.path.join(NUIT, "boites.json")
ORIENT = os.path.join(NUIT, "orientations.json")
ORIENT_MANUEL = os.path.join(NUIT, "orientations_manuelles.json")
PERF = os.path.join(NUIT, "perf.json")  # rapport de performance par fichier (finition/perf_lot.py)
os.makedirs(VIGNETTES, exist_ok=True)
_verrou = threading.Lock()

GARDIENS = {"mere_racine": 1, "ondoire": 2, "le_mur": 3, "molosse_de_braise": 4, "haute_aile": 5, "coeur_orage": 6,
            "ainee": 7}
ETAGE_DE = {"renard_roux": 1, "cerf_elaphe": 1, "biche": 1, "loup_gris": 1, "sanglier": 1, "blaireau": 1,
            "ecureuil_roux": 1, "lapin": 1, "hermine": 1, "chouette_effraie": 1, "rainette": 1, "racine_vive": 1,
            "racine_mere": 1, "souche_moussue": 1, "tronc_couche": 1, "racines_geantes_1": 1, "racines_geantes_2": 1,
            "racines_geantes_3": 1, "remous_vivant": 2, "loutre": 2, "heron_cendre": 2, "anguille_electrique": 2,
            "eboulis_vivant": 3, "fane": 3, "pangolin": 3, "braise_vivante": 4, "taureau": 4, "rafale_vivante": 5,
            "aigle_royal": 5, "milan_noir": 5, "martinet_noir": 5, "automate": 6, "etincelle_vivante": 6, "bouc": 7,
            "ours_brun": 7}
RACINES = [(JEU, "/jeu/"), (NUIT, "/nuit/"), (PROJETS, "/projets/")]


def url(chemin):
    """Chemin disque -> URL servie par l'Atelier (ou '' si hors des dossiers servis)."""
    if not chemin:
        return ""
    c = os.path.abspath(chemin)
    for racine, pre in RACINES:  # JEU est dans NUIT : il passe avant
        if os.path.normcase(c).startswith(os.path.normcase(os.path.abspath(racine)) + os.sep):
            return pre + quote(os.path.relpath(c, racine).replace("\\", "/"))
    return dossiers_jeu.url(c)  # modèle du jeu, montré là où il est (lecture seule)


def chemin_de(u):
    """URL servie par l'Atelier -> chemin disque ('' si elle ne désigne pas un fichier des dossiers servis : une
    URL avec des « .. » ne sort jamais de ces dossiers)."""
    for racine, pre in RACINES:
        if u and u.startswith(pre):
            c = os.path.abspath(os.path.join(racine, unquote(u[len(pre):]).replace("/", os.sep)))
            return c if dans(c, racine) else ""
    if u and u.startswith("/externe/"):
        rang, _, rel = u[len("/externe/"):].partition("/")
        return dossiers_jeu.chemin(rang, unquote(rel))
    return ""


def actuels():
    """Modèles actuels du jeu (lecture seule) : nom -> URL."""
    m = lire_json(os.path.join(JEU, "donnees", "modeles.json"), {}).get("modeles", {})
    return {k: url(os.path.join(JEU, v["fichiers"][0].replace("res://", "").replace("/", os.sep)))
            for k, v in m.items() if isinstance(v, dict) and v.get("fichiers")}


# ------------------------------------------------------------------ calculs en arrière-plan (boîtes, axe avant)
_calcul = {"boites": False, "orient": False, "perf": False}


def _en_fond(nom, cmd):
    if _calcul[nom] or simulation.active():
        return
    _calcul[nom] = True

    def travail():
        try:
            subprocess.run(cmd, capture_output=True, timeout=7200, creationflags=SANS_FENETRE)
        finally:
            _calcul[nom] = False
    threading.Thread(target=travail, daemon=True).start()


def calculer_boites(fichiers):
    """Boîtes réelles (Blender, pose de repos) des fichiers qui n'en ont pas encore."""
    connues = lire_json(BOITES, {})
    manquants = [f for f in fichiers if f and os.path.exists(f) and f not in connues]
    if not manquants or _calcul["boites"] or simulation.active():
        return
    lst, out = os.path.join(NUIT, "boites_a_faire.json"), os.path.join(NUIT, "boites_nouvelles.json")
    ecrire_json(lst, manquants)
    ici = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    _calcul["boites"] = True

    def travail():
        try:
            subprocess.run([C["blender"], "-b", "--factory-startup", "-P", os.path.join(ici, "boites.py"), "--", lst,
                            out], capture_output=True, timeout=7200, creationflags=SANS_FENETRE)
            modifier_json(BOITES, {}, lambda b: b.update(lire_json(out, {}) or {}), indent=None)
            oublier_cache()
        finally:
            _calcul["boites"] = False
    threading.Thread(target=travail, daemon=True).start()

def categorie_perf(e):
    """Budget de la Galerie : gardiens et formes légendaires = boss ; décors ; le reste = créature commune."""
    t = e.get("type", "")
    if t in ("gardien", "forme légendaire"):
        return "boss"
    if t in ("décor",) or e.get("categorie") == "decor":
        return "decor"
    return "creature"


def calculer_perf(paires):
    """Rapport de performance (triangles, mémoire, os…) des fichiers qui n'en ont pas encore ; en arrière-plan."""
    connus = lire_json(PERF, {})
    manquants = [[f, c] for f, c in paires if f and os.path.exists(f) and f not in connus]
    if not manquants or _calcul["perf"] or simulation.active():
        return
    lst, out = os.path.join(NUIT, "perf_a_faire.json"), os.path.join(NUIT, "perf_nouveaux.json")
    ecrire_json(lst, manquants)
    ici = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    _calcul["perf"] = True

    def travail():
        try:
            subprocess.run([C["blender"], "-b", "--factory-startup", "-P", os.path.join(ici, "finition", "perf_lot.py"),
                            "--", lst, out], capture_output=True, timeout=7200, creationflags=SANS_FENETRE)
            modifier_json(PERF, {}, lambda b: b.update(lire_json(out, {}) or {}), indent=None)
            oublier_cache()
        finally:
            _calcul["perf"] = False
    threading.Thread(target=travail, daemon=True).start()


def orientations():
    """{chemin: {tangage, lacet, source}} : corrections manuelles d'abord, sinon le calcul (orientations.py)."""
    o = lire_json(ORIENT, {})
    for f, v in lire_json(ORIENT_MANUEL, {}).items():
        o[f] = dict(v, source="manuel")
    return o


def calculer_orientations(fichiers):
    connues = lire_json(ORIENT, {})
    if [f for f in fichiers if f and os.path.exists(f) and f not in connues]:
        ici = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
        _en_fond("orient", [C["python_outils"], os.path.join(ici, "orientations.py")])


def orienter(u, lacet):
    f = chemin_de(u)
    if not f:
        return {"ok": False}
    t = orientations().get(f, {}).get("tangage", 0.0)
    m = modifier_json(ORIENT_MANUEL, {}, lambda m: m.update({f: {"tangage": t, "lacet": float(lacet) % 360}}), indent=0)
    oublier_cache()
    return {"ok": True, "orient": dict(m[f], source="manuel")}


# ------------------------------------------------------------------ éléments
def sujets_nuit():
    return {s["id"]: s for s in lire_json(os.path.join(NUIT, "file_nuit.json"), {}).get("sujets", [])}


# ------------------------------------------------------------------ dates et archives de la Galerie (SUIVI P-143)
RANGES = "galerie_archives.json"  # dans les résultats du projet : {clé: {date, avant, vu, statut, note, titre, type}}
REFAIT_APRES = 3600  # secondes entre la création d'un sujet et sa dernière brique : au-delà, il est « refait »


def fichier_ranges(p):
    return os.path.join(p["resultats"], RANGES)


def _date_fichiers(chemins):
    """Date (secondes) du plus récent de ces fichiers ; None si aucun n'existe."""
    dates = []
    for c in chemins:
        try:
            if c and os.path.isfile(c):
                dates.append(os.path.getmtime(c))
        except OSError:
            pass
    return max(dates) if dates else None


def _fichiers_de(x, d):
    """Tous les fichiers du dossier `d` nommés dans une fiche (les briques d'un sujet), versions remplacées à part."""
    if isinstance(x, str):
        return [x] if x and dans(x, d) and not dans(x, os.path.join(d, "versions")) else []
    if isinstance(x, dict):
        return [f for k, v in x.items() if k not in ("versions", "_origines") for f in _fichiers_de(v, d)]
    if isinstance(x, list):
        return [f for v in x for f in _fichiers_de(v, d)]
    return []


def _date_horodate(texte):
    """« 2026-12-02_05-28-10 » (noyau.outils.horodate, avec ou sans suffixe) -> secondes ; None si illisible."""
    try:
        return datetime.datetime.strptime(str(texte)[:19], "%Y-%m-%d_%H-%M-%S").timestamp()
    except ValueError:
        return None


def date_sujet(d, r):
    """(date de la dernière brique faite, refait ?) d'un sujet Tout-en-un : le plus récent des fichiers de ses
    briques (une reprise en écrit de nouveaux dans le même dossier, daté du premier jour), sinon son resultat.json.
    « Refait » : la dernière brique est faite bien après la création du sujet."""
    date = _date_fichiers(_fichiers_de(r.get("etapes", {}), d)) or _date_fichiers([os.path.join(d, "resultat.json")])
    cree = _date_horodate(str(r.get("ident") or os.path.basename(d)).replace("tout_", "", 1))
    return date, bool(date and cree and date - cree > REFAIT_APRES)


def lire_avant(texte):
    """« 2026-12-02 05:00 » (ou « 2026-12-02 », « 2026-12-02T05:00:00 », « 02/12/2026 05:00 ») -> secondes, à l'heure
    de l'ordinateur. ValueError si ce n'est pas une date."""
    t = str(texte or "").strip().replace("T", " ")
    for forme in ("%Y-%m-%d %H:%M:%S", "%Y-%m-%d %H:%M", "%Y-%m-%d", "%d/%m/%Y %H:%M", "%d/%m/%Y"):
        try:
            return datetime.datetime.strptime(t, forme).timestamp()
        except ValueError:
            pass
    raise ValueError(f"« {texte} » n'est pas une date : écrire par exemple --avant \"2026-12-02 05:00\".")


def ranger(projet=None, avant=None, essai=False, remettre=False):
    """Range dans les archives de la Galerie tout ce qui a été fait avant `avant` (secondes), quel que soit son type
    et son avis : rien n'est déplacé ni supprimé, les fichiers restent à leur place (l'intégration au jeu s'en sert)
    et l'avis reste noté. La Galerie ne montre plus ces éléments, sauf avec le filtre « archives ». Un élément rangé
    qui est refait ensuite revient tout seul (sa date dépasse celle vue au rangement). `remettre` : tout ressort.
    `essai` : rien n'est écrit. Rend le bilan."""
    p = projets.charger(projet)
    oublier_cache()
    elems = elements(p["id"])
    par_type = {}
    if remettre:
        fiches = lire_json(fichier_ranges(p), {})
        touches = [e for e in elems if e["cle"] in fiches]
        if not essai:
            def rendre_avis(v):  # l'avis gardé dans l'archive revient, sauf si un plus récent a été posé depuis
                for c, f in fiches.items():
                    if isinstance(f, dict) and isinstance(f.get("avis"), dict) and not v.get(c):
                        v[c] = f["avis"]
            modifier_json(p["validation"], {}, rendre_avis, sauvegarde=True)
            modifier_json(fichier_ranges(p), {}, lambda m: m.clear())
    else:
        if avant is None:
            raise ValueError("Il manque la date : --avant \"2026-12-02 05:00\" (tout ce qui est fait avant est rangé).")
        # Les modèles du jeu ne se rangent pas : ce ne sont pas des résultats de l'Atelier.
        touches = [e for e in elems if not e["rangee"] and not e.get("lecture_seule")
                   and (e["date_s"] is None or e["date_s"] < avant)]
        date = horodate()
        fiches = {e["cle"]: {"date": date, "avant": avant, "vu": e["date_s"], "statut": e["statut"], "note": e["note"],
                             "titre": e["titre"], "type": e["type"]} for e in touches}
        if not essai:
            modifier_json(fichier_ranges(p), {}, lambda m: m.update(fiches))
            # L'avis part avec l'élément dans l'archive (trace) : un élément refait sous la même clé revient « à
            # juger », jamais validé d'avance (« même les validés, on va les refaire », jonathan, 02/12).
            def prendre_avis(v):
                for c in fiches:
                    if isinstance(v.get(c), dict):
                        fiches[c]["avis"] = v.pop(c)
            modifier_json(p["validation"], {}, prendre_avis, sauvegarde=True)
            modifier_json(fichier_ranges(p), {}, lambda m: m.update(fiches))
    for e in touches:
        par_type[e["type"]] = par_type.get(e["type"], 0) + 1
    oublier_cache()
    elems = [e for e in elems if not e.get("lecture_seule")]  # les modèles du jeu ne comptent pas : ils ne se rangent pas
    visibles = sum(1 for e in elems if not e["rangee"])
    return {"essai": bool(essai), "remettre": bool(remettre), "projet": p["id"],
            "avant": time.strftime("%d/%m/%Y %H:%M", time.localtime(avant)) if avant is not None else "",
            "elements": len(touches), "par_type": dict(sorted(par_type.items())),
            "valides": sum(1 for e in touches if e["statut"] == "validé"),
            "deja_ranges": len(elems) - visibles,
            "restent_dans_la_galerie": visibles - (0 if remettre else len(touches)),
            "cles": [e["cle"] for e in touches]}


_cache = {}  # projet -> (heure, version de la file, éléments)
DUREE_CACHE = 4.0  # secondes ; la liste est aussi recalculée dès que la file change ou qu'un avis est posé


def oublier_cache():
    _cache.clear()


def elements(projet=None):
    """Tous les éléments de la Galerie du projet. La lecture des catalogues et des dossiers coûte cher (des
    centaines de fichiers) : le résultat est gardé quelques secondes, tant que la file n'a pas bougé."""
    p = projets.charger(projet)
    vu = _cache.get(p["id"])
    if vu and time.time() - vu[0] < DUREE_CACHE and vu[1] == file.version():
        return [dict(e) for e in vu[2]]
    out = _elements(p)
    _cache[p["id"]] = (time.time(), file.version(), out)
    return [dict(e) for e in out]


TOUS = "*"  # « Tous les projets » dans la Galerie


def elements_de_tous():
    """Les éléments de tous les projets, chacun marqué de son projet (projet, projet_nom). Un projet privé n'en fait
    pas partie : il ne se regarde que dans sa propre vue (projets.est_prive)."""
    out = []
    for p in projets.lister():
        if projets.est_prive(p):
            continue
        for e in elements(p["id"]):
            e["projet"], e["projet_nom"] = p["id"], p.get("nom", p["id"])
            out.append(e)
    return out


def nouveaux_ailleurs(projet=None):
    """Pour chaque AUTRE projet : le nombre d'éléments « à juger » visibles (pas rangés aux archives). C'est ce que
    la Galerie et le tableau de bord signalent en bandeau. Rend [{projet, nom, nouveaux}] (projets à 0 retirés ;
    projets privés jamais cités)."""
    ici = projets.charger(projet)["id"]
    out = []
    for p in projets.lister():
        if p["id"] == ici or projets.est_prive(p):  # un projet privé n'est jamais nommé ailleurs que chez lui
            continue
        n = sum(1 for e in elements(p["id"]) if not e.get("rangee") and e.get("statut") == "à juger"
                and not e.get("lecture_seule"))  # un modèle du jeu n'est pas une nouveauté à juger
        if n:
            out.append({"projet": p["id"], "nom": p.get("nom", p["id"]), "nouveaux": n})
    return out


def element(projet, cle):
    return next((e for e in elements(projet) if e["cle"] == cle), None)


def _numero_etage(nom):
    """« etage_3 » ou « etage_3_cour » → 3 ; un nom inattendu ne casse pas la Galerie (étage vide)."""
    try:
        return int(nom.split("_")[1])
    except (IndexError, ValueError):
        return ""


def _elements(p):
    nuit_ok = bool(p.get("sources_nuit"))
    act = actuels()
    boites = lire_json(BOITES, {})
    orients = orientations()
    perf = lire_json(PERF, {})
    nuit = sujets_nuit() if nuit_ok else {}
    valid = projets.validation(p)
    vus = vision.controles(p)
    cat = lire_json(p["catalogue_3d"], {})
    res = p["resultats"]
    ranges = lire_json(fichier_ranges(p), {})
    out = []

    def ajouter(cle, type_, titre, etage, outil, vignette, glb="", actuel="", reference="", anime=False, audio="",
                extra="", prompt="", graine="", modele="", chaine="", version_de="", page="", icone="",
                archive=None, sans_modele="", essais="", date_s=None, refait=False, faites=None):
        v = valid.get(cle) or {}
        if date_s is None:  # date du plus récent de ses fichiers
            date_s = _date_fichiers([chemin_de(glb), vignette, chemin_de(audio), chemin_de(reference),
                                     chemin_de(extra) if str(extra).startswith("/") else ""])
        # Rangé aux archives de la Galerie (ranger()), ou modèle 3D rangé (noyau/archives.py) : hors de la Galerie
        # tant que rien n'a été refait depuis.
        fiche = ranges.get(cle)
        rangee = bool(fiche and (date_s is None or date_s <= (fiche.get("vu") or fiche.get("avant") or 0) + 1))
        if archive and not rangee:
            rangement = _date_horodate(archive.get("date"))
            rangee = not (rangement and date_s and date_s > rangement + 60)
        if rangee and not v and fiche:  # avis rangé avec l'élément : montré dans le filtre « archives »
            v = fiche.get("avis") or {"statut": fiche.get("statut", "à juger"), "note": fiche.get("note", "")}
        out.append({"cle": cle, "type": type_, "titre": titre, "etage": etage, "outil": outil,
                    "date_s": date_s, "refait": bool(refait), "rangee": rangee,
                    "date": time.strftime("%d/%m/%Y %H:%M", time.localtime(date_s)) if date_s else "",
                    "vignette": "/galerie/vignette?f=" + quote(vignette) if vignette else "", "glb": glb,
                    "actuel": actuel, "reference": reference, "anime": anime, "audio": audio, "extra": extra,
                    "statut": v.get("statut", "à juger"), "note": v.get("note", ""),
                    "boite": boites.get(chemin_de(glb)), "boite_actuel": boites.get(chemin_de(actuel)),
                    "orient": orients.get(chemin_de(glb)), "orient_actuel": orients.get(chemin_de(actuel)),
                    "prompt": prompt, "graine": graine, "modele": modele, "chaine": chaine, "version_de": version_de,
                    "page": page, "icone": icone, "perf": perf.get(chemin_de(glb)) if glb else None,
                    "archive": archive, "sans_modele": sans_modele, "essais": essais,
                    "faites": faites,  # sujet complet : ses étapes faites (le Studio les montre en haut de l'aperçu)
                    "vision": vus.get(cle) if type_ != "audio" else None,
                    "vision_resume": vision.resume(vus.get(cle)) if type_ != "audio" else "",
                    "hauteur": cat.get(cle.split(":", 1)[-1], {}).get("hauteur") if cle.startswith("3d:") else None})

    # Modèles 3D du catalogue du projet (Atelier, Tout-en-un, et pour le jeu : la file de nuit).
    for k, e in cat.items():
        if not isinstance(e, dict):  # une ligne abîmée du catalogue ne vide pas toute la Galerie
            continue
        f = e.get("fichier") or ""
        # Modèle rangé (noyau/archives.py) : l'élément reste dans la Galerie, avec son image de référence et son
        # avis, sans modèle à montrer ; « 3D archivée, à refaire ».
        archive = e.get("archive") if isinstance(e.get("archive"), dict) else None
        # Sujet sans modèle (image de référence refusée : la 3D attend l'avis de jonathan) : montré lui aussi.
        sans = str(e.get("sans_modele") or "")
        if not isinstance(f, str) or not ((f and os.path.exists(f)) or archive or sans):
            continue
        if f and os.path.exists(f):
            archive, sans = None, ""

        def modele_ou_image(reference):
            """(modèle à montrer, image plein cadre, animé) : le modèle s'il est là, sinon son image de référence."""
            if archive or sans:
                return {"glb": "", "extra": url(reference) if os.path.exists(reference) else "", "anime": False,
                        "archive": archive, "sans_modele": sans}
            return {"glb": url(f), "anime": bool(e.get("anime"))}
        comparer = e.get("comparer") or ""
        if e.get("tout_en_un"):
            r = lire_json(e["tout_en_un"], {})
            d = os.path.dirname(e["tout_en_un"])
            et = r.get("etapes", {})
            son = (et.get("sons", {}).get("sons") or [{}])[0].get("fichier", "")
            titre = et.get("carte", {}).get("nom") or (e.get("prompt") or k)[:60]
            mini = os.path.join(d, "vues", "miniature.png")  # un sujet sans modèle n'en a pas : son image à la place
            date_s, refait = date_sujet(d, r)
            ajouter("3d:" + k, "tout-en-un", titre, r.get("plan", {}).get("criteres", {}).get("etage", ""),
                    e.get("outil", ""), mini if os.path.exists(mini) else os.path.join(d, "reference.png"),
                    actuel=act.get(comparer, ""),
                    reference=url(os.path.join(d, "reference.png")), audio=url(son),
                    **modele_ou_image(os.path.join(d, "reference.png")), essais=boucle.resume_sujet(et),
                    prompt=et.get("prompt", {}).get("prompt", ""), modele=registre.tous().get(e.get("chaine", ""), {}).get("nom", ""),
                    chaine=e.get("chaine", ""), page=f"/tout_en_un/{k}?projet={p['id']}",
                    icone=url(et.get("icone", {}).get("icone", "")), date_s=date_s, refait=refait,
                    faites=[k for k, v in et.items() if v and not (isinstance(v, dict) and v.get("perime"))])
            continue
        if k.startswith("atelier_") or e.get("projet"):
            d = os.path.join(res, "modeles", k)
            ajouter("3d:" + k, "atelier", (e.get("prompt") or k)[:60], ETAGE_DE.get(comparer, ""), e.get("outil", ""),
                    os.path.join(d, "vues", "miniature.png"), actuel=act.get(comparer, ""),
                    reference=url(os.path.join(d, "reference.png")),
                    **modele_ou_image(os.path.join(d, "reference.png")), prompt=e.get("prompt", ""),
                    graine=e.get("graine", ""), modele=registre.tous().get(e.get("chaine", ""), {}).get("nom", ""),
                    chaine=e.get("chaine", ""), version_de=e.get("version_de", ""))
            continue
        if not nuit_ok:
            continue
        base = comparer or k
        if k.startswith("legendaire_"):
            type_ = "forme légendaire"
        elif k.startswith("eveil_"):
            type_ = "éveil"
        elif k in GARDIENS:
            type_ = "gardien"
        else:
            type_ = e.get("categorie", "creature").replace("creature", "créature").replace("decor", "décor")
        etage = GARDIENS.get(k) or ETAGE_DE.get(base, "")
        ajouter("3d:" + k, type_, k.replace("_", " "), etage, e.get("outil", "").replace("Qwen-Image + ", ""),
                os.path.join(NUIT, "miniatures", k + ".png"), actuel=act.get(base, ""),
                reference=url(os.path.join(NUIT, "images", "creature" if e.get("categorie") == "creature" else "decor",
                                           k + ".png")),
                **modele_ou_image(os.path.join(NUIT, "images", "creature" if e.get("categorie") == "creature"
                                               else "decor", k + ".png")),
                prompt=nuit.get(k, {}).get("prompt", ""), graine=7,
                modele="Qwen-Image Lightning", chaine="triposg")
    if nuit_ok:
        for f in sorted(glob.glob(os.path.join(NUIT, "comparatif_3d", "*_*.glb"))):
            nom = os.path.basename(f)[:-4]
            sujet, chaine = nom.rsplit("_", 1)
            vue = os.path.join(NUIT, "comparatif_3d", "vues", nom, "face.png")
            ajouter("comparatif:" + nom, "comparatif", sujet.replace("_", " "), ETAGE_DE.get(sujet, ""),
                    {"spar3d": "SPAR3D", "hybride": "hybride (forme TripoSG + texture SPAR3D)",
                     "trellis2": "TRELLIS.2"}.get(chaine, chaine), vue if os.path.exists(vue) else "", url(f),
                    act.get(sujet, ""), url(os.path.join(NUIT, "images", "creature", sujet + ".png")))
        for f in sorted(glob.glob(os.path.join(NUIT, "essais_parties", "*_parties*.glb"))):  # essais « par parties »
            nom = os.path.basename(f)[:-4]
            sujet = nom.split("_parties")[0]
            r = lire_json(f[:-4] + ".json", {})
            ajouter("parties:" + nom, "par parties", sujet.replace("_", " "), ETAGE_DE.get(sujet, ""),
                    r.get("outil", "Blender (découpe par couleur)"), os.path.join(NUIT, "miniatures", sujet + ".png"),
                    url(f), act.get(sujet, ""), url(os.path.join(NUIT, "images", "creature", sujet + ".png")),
                    extra="parties : " + ", ".join(f"{k} ({v} faces)" for k, v in r.get("parties", {}).items()))
        for f in sorted(glob.glob(os.path.join(NUIT, "images", "sols", "etage_*", "*_planche3x3.png"))):
            etage = _numero_etage(os.path.basename(os.path.dirname(f)))
            couche = os.path.basename(f).replace("_planche3x3.png", "")
            ajouter(f"sol:e{etage}_{couche}", "sol", couche.replace("_", " "), etage, "Z-Image + répétable", f,
                    reference=url(f.replace("_planche3x3.png", ".png")), extra=url(f),
                    prompt=nuit.get(f"sol_e{etage}_{couche}", {}).get("prompt", ""), graine=7, modele="Z-Image-Turbo")
        for type_, dossier in (("concept", "concept"), ("portrait", "portrait")):
            for f in sorted(glob.glob(os.path.join(NUIT, "images", dossier, "*.png"))):
                n = os.path.basename(f)[:-4]
                etage = _numero_etage(n) if n.startswith("etage_") else \
                    GARDIENS.get(n.replace("gardien_", "").replace("molosse", "molosse_de_braise"), "")
                ajouter(f"{type_}:{n}", type_, n.replace("_", " "), etage, "Qwen-Image Lightning", f, extra=url(f),
                        prompt=nuit.get(n, {}).get("prompt", ""), graine=7, modele="Qwen-Image Lightning")
    for f in sorted(glob.glob(os.path.join(res, "sols", "*_3x3.png"))):
        j = lire_json(f.replace("_3x3.png", ".json"), {})
        ajouter("sol:atelier_" + os.path.basename(f), "sol", (j.get("Description") or os.path.basename(f))[:60], "",
                "Atelier : " + j.get("Modele", "Z-Image") + " + répétable", f,
                reference=url(f.replace("_3x3.png", ".png")), extra=url(f), prompt=j.get("Prompt", ""),
                graine=j.get("Graine", ""), modele=j.get("Modele", ""), version_de=j.get("Version_de", ""))
    for f in sorted(glob.glob(os.path.join(res, "images", "*.png")), reverse=True)[:120]:
        j = lire_json(f[:-4] + ".json", {})
        ajouter("image:" + os.path.basename(f), "image", (j.get("Description") or os.path.basename(f))[:60], "",
                j.get("Modele", ""), f, extra=url(f), prompt=j.get("Prompt", j.get("Description", "")),
                graine=j.get("Graine", ""), modele=j.get("Modele", ""), version_de=j.get("Version_de", ""))
    for k, v in lire_json(os.path.join(p["audio"], "catalogue_audio.json"), {}).items():
        if not isinstance(v, dict):
            continue
        ajouter("audio:" + k, "audio", v.get("description", k)[:70], "",
                "ACE-Step" if v.get("type") == "musique" else "Stable Audio Open", "", audio=url(v.get("fichier", "")),
                extra=v.get("type", "") + " — " + str(v.get("infos", ""))[:120], prompt=v.get("description", ""))
    # Les plus récents d'abord (à date égale ou sans date : l'ordre de lecture, les sans date à la fin).
    out.sort(key=lambda e: -(e["date_s"] or 0))
    # Les modèles 3D du jeu (type « jeu »), après tout ce que l'Atelier a produit : montrés là où ils sont, sans
    # copie, en lecture seule. Seulement pour le projet du jeu (celui qui lit aussi la file de nuit).
    if nuit_ok:
        for m in dossiers_jeu.modeles():
            partie = m["rel"].rsplit("/", 1)[0] if "/" in m["rel"] else ""
            ajouter(f"jeu:{m['rang']}/{m['rel']}", "jeu", os.path.splitext(os.path.basename(m["rel"]))[0], "",
                    "jeu : " + (partie or "racine"), dossiers_jeu.miniature(m["rel"]), glb=f"/externe/{m['rang']}/" + quote(m["rel"]),
                    date_s=m["date_s"])
            out[-1].update(lecture_seule=True, chemin=m["chemin"], octets=m["octets"], dossier_jeu=partie)
    par_base = {}
    for e in out:
        if e["version_de"] and not e["archive"]:  # une version rangée aux archives n'a plus de modèle à comparer
            par_base.setdefault(e["version_de"], []).append({"cle": e["cle"], "glb": e["glb"], "boite": e["boite"],
                                                              "orient": e["orient"], "vignette": e["vignette"],
                                                              "anime": e["anime"]})
    noms_jeu = {u: k for k, u in act.items()}
    for e in out:
        e["versions"] = par_base.get(e["cle"], [])
        e["actuel_nom"] = noms_jeu.get(e["actuel"], "")
    # Les modèles du jeu ne passent pas par Blender ici (boîtes, sens, mesures) : ils sont des centaines, et la
    # Galerie ne fait que les montrer.
    faits = [e for e in out if not e.get("lecture_seule")]
    tous = sorted({chemin_de(e["glb"]) for e in faits if e["glb"]} | {chemin_de(e["actuel"]) for e in faits if e["actuel"]})
    calculer_boites(tous)
    calculer_orientations(tous)
    calculer_perf([[chemin_de(e["glb"]), categorie_perf(e)] for e in faits if e["glb"]])
    return out


def filtrer(elems, type_=None, statut=None, texte=None, etage=None, outil=None, trop_lourd=False, archives="",
            depuis=None):
    """`archives` : « » = sans les éléments rangés (comme la page), « seules » = eux seulement, « tout » = les deux.
    `depuis` : secondes ; seulement ce qui est fait à partir de cette date."""
    q = (texte or "").lower()
    seules, tout = archives in ("seules", "1", "oui"), archives == "tout"
    return [e for e in elems if (tout or bool(e.get("rangee")) == seules)
            and (depuis is None or (e.get("date_s") or 0) >= depuis)
            and (not type_ or e["type"] == type_) and (not statut or e["statut"] == statut)
            and (not trop_lourd or (e.get("perf") or {}).get("badge") in ("orange", "rouge"))
            and (not q or q in e["titre"].lower() or q in e["cle"].lower())
            and (not etage or str(e["etage"]) == str(etage)) and (not outil or e["outil"] == outil)]


def vignette(f):
    """Miniature JPEG 256 px, en cache (le nom dépend du chemin et de la date du fichier) ; None si impossible."""
    return vignette_ou_raison(f)[0]


def vignette_ou_raison(f):
    """(chemin de la miniature, None) ou (None, pourquoi il n'y en a pas)."""
    # confiné AVANT de toucher au disque : les dossiers de l'Atelier, et ceux des miniatures des modèles du jeu
    if not f or not dans(f, NUIT, PROJETS, *dossiers_jeu.miniatures()) or not f.lower().endswith((".png", ".jpg", ".jpeg", ".webp")):
        return None, "fichier hors des dossiers de l'Atelier"
    if not os.path.exists(f):
        return None, "fichier absent : " + os.path.basename(f)
    h = hashlib.md5(f"{f}|{os.path.getmtime(f)}".encode()).hexdigest()
    sortie = os.path.join(VIGNETTES, h + ".jpg")
    if not os.path.exists(sortie):
        tmp = f"{sortie}.{os.getpid()}.{threading.get_ident()}.tmp"
        try:
            os.makedirs(VIGNETTES, exist_ok=True)
            with Image.open(f) as im:
                im = im.convert("RGB")
                im.thumbnail((256, 256))
                im.save(tmp, "JPEG", quality=82)
        except (OSError, ValueError) as e:
            _retirer(tmp)
            return None, f"image illisible : {type(e).__name__} : {e}"
        try:
            os.replace(tmp, sortie)  # d'un coup : deux pages qui demandent la même vignette ne se gênent pas
        except OSError as e:
            # Sous Windows, remplacer un fichier qu'une autre requête est en train d'envoyer est refusé : si la
            # vignette est déjà là (faite par l'autre requête), c'est elle qu'on sert, au lieu d'une case blanche.
            _retirer(tmp)
            if not os.path.exists(sortie):
                return None, f"vignette non écrite : {type(e).__name__} : {e}"
    return sortie, None


def _retirer(f):
    try:
        os.remove(f)
    except OSError:
        pass


def sans_vignette(projet=None):
    """Éléments de la Galerie dont la vignette ne peut pas être faite, avec la raison (diagnostic)."""
    out = []
    for e in elements(projet):
        f = unquote(str(e.get("vignette") or "").partition("?f=")[2])
        if not f:
            continue
        _, raison = vignette_ou_raison(f)
        if raison:
            out.append({"cle": e["cle"], "titre": e["titre"], "fichier": f, "raison": raison})
    return out


def relancer(projet, cle, prompt, origine="page"):
    """Nouvelle version d'un élément avec un prompt modifié : une demande dans la file commune."""
    p = projets.charger(projet)
    if ":" not in str(cle) or not str(prompt or "").strip():
        raise ValueError("il faut la clé de l'élément (genre:nom) et un prompt")
    genre, nom = cle.split(":", 1)
    if genre == "jeu":
        raise ValueError("modèle du jeu : la Galerie le montre en lecture seule, il ne se refait pas d'ici")
    g = random.randint(0, 2**31 - 1)
    if genre == "3d" and lire_json(p["catalogue_3d"], {}).get(nom, {}).get("tout_en_un"):
        # Sujet Tout-en-un : on refait son image (et la 3D, le squelette, la finition) avec le nouveau prompt.
        return file.ajouter("tout_en_un", f"{nom} (refaire avec un prompt modifié)",
                            {"reprendre": nom, "etapes": ["prompt"], "plan_modifie": {"prompt": prompt}, "graine": g,
                             "estimation_s": 400}, p["id"], origine)
    if genre in ("3d", "comparatif"):
        base = nom.rsplit("_", 1)[0] if genre == "comparatif" else nom
        s = sujets_nuit().get(base, {})
        modele = {"spar3d": "spar3d", "hybride": "hybride", "trellis2": "trellis2"}.get(nom.rsplit("_", 1)[-1]) \
            if genre == "comparatif" else lire_json(p["catalogue_3d"], {}).get(base, {}).get("chaine")
        if modele not in registre.du_type("modele3d", True):
            modele = None
        h = lire_json(p["catalogue_3d"], {}).get(base, {}).get("hauteur", 1.0) or 1.0
        return file.ajouter("modele3d", f"{base} (nouvelle version)",
                            {"description": base, "prompt_brut": prompt, "squelette": s.get("squelette", ""),
                             "hauteur": float(h), "graine": g, "version_de": cle, "comparer": base},
                            p["id"], origine, modele)
    if genre == "audio":
        v = lire_json(os.path.join(p["audio"], "catalogue_audio.json"), {}).get(nom, {})
        type_ = v.get("type", "bruitage")
        infos = lire_json(os.path.join(p["resultats"], type_ + "s", nom[:-4] + ".json"), {})
        duree = float(infos.get("Duree") or (60 if type_ == "musique" else 2))
        return file.ajouter(type_, f"{nom} (nouvelle version)", {"description": prompt, "prompt_brut": prompt,
                                                                  "duree": duree, "bouclable": True, "graine": g},
                            p["id"], origine)
    if genre == "sol":
        return file.ajouter("sol", f"{nom} (nouvelle version)",
                            {"description": nom, "palette": "", "froid": nom.endswith("froid"), "graine": g,
                             "prompt_brut": prompt, "version_de": cle}, p["id"], origine, "qwen_precis")
    fmt = "paysage" if genre == "concept" else "carre"
    return file.ajouter("image", f"{nom} (nouvelle version)",
                        {"description": nom, "eviter": "", "format": fmt, "nombre": 1, "graine": g,
                         "prompt_brut": prompt, "version_de": cle}, p["id"], origine)
