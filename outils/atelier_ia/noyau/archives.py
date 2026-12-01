"""Rangement des modèles 3D déjà faits, pour les refaire avec la chaîne 3D corrigée (SUIVI P-130).

Demande de jonathan (01/12) : « effacer tous les modèles 3D déjà faits pour les refaire avec le nouvel outil (ou les
ranger pour le moment) ». On range : rien n'est retiré sans une copie vérifiée, et tout peut être remis en place.

Étape A (faite à la main, par la session du PC) : copie de chaque .glb dans un dossier d'archive, avec un inventaire
`inventaire.csv` (UTF-8, séparateur « ; ») qui donne pour chaque fichier son chemin d'origine, celui de sa copie, son
empreinte SHA-256, « copie_verifiee » et « a_garder_en_place » (oui / non).

Étape B (ce module, commande `atelier.py archiver-3d <inventaire.csv>`) : pour chaque ligne de l'inventaire, le
fichier d'origine n'est retiré que si sa copie existe, a la bonne empreinte, et si l'original n'a pas changé depuis
la copie. Jamais retirés : ce qui est marqué « à garder en place », ce qui sert à une demande de la file, ce qui est
hors des dossiers de l'Atelier, les squelettes et les modèles du jeu. Les sujets touchés gardent tout le reste
(image de référence, prompts, graine, sons, icône, fiche, avis) : leurs briques 3D sont notées « archivées », la
Galerie les montre avec leur image et « 3D archivée, à refaire », et « Refaire » repart de l'image de référence.

`remettre=True` fait le chemin inverse : les copies reprennent leur place et les marques sont retirées."""
import csv
import glob
import hashlib
import os
import shutil
import time

from . import file, projets
from .config import C
from .outils import dans, horodate
from .stockage import ecrire_json, lire_json, modifier_json

COLONNES = ("chemin_origine", "chemin_archive", "sha256", "copie_verifiee", "a_garder_en_place")
BRIQUES_3D = ("3d", "parties", "squelette", "finition")
MARQUE = "3D archivée"  # début de la note « périmée » posée sur une brique archivée


def empreinte(fichier):
    h = hashlib.sha256()
    with open(fichier, "rb") as f:
        for bloc in iter(lambda: f.read(1 << 20), b""):
            h.update(bloc)
    return h.hexdigest()


def _cle(chemin):
    """Même fichier, même clé : l'inventaire vient de Windows (casse libre, « \\ »)."""
    return os.path.normcase(os.path.abspath(chemin))


def lire_inventaire(fichier):
    """Lignes de l'inventaire ({colonne: valeur}). Refuse un fichier qui n'en est pas un : on ne retire rien sur la
    foi d'un tableau mal lu."""
    if not fichier or not os.path.isfile(fichier):
        raise ValueError(f"inventaire introuvable : {fichier}")
    with open(fichier, encoding="utf-8-sig", newline="") as f:
        lecteur = csv.DictReader(f, delimiter=";")
        manque = [c for c in COLONNES if c not in (lecteur.fieldnames or [])]
        if manque:
            raise ValueError("inventaire illisible : colonne(s) absente(s) : " + ", ".join(manque)
                             + " (attendu : un CSV en UTF-8 séparé par « ; »)")
        return [dict(ligne) for ligne in lecteur]


def _copie(ligne, inventaire):
    """Chemin de la copie d'une ligne. L'inventaire le donne absolu, ou relatif au dossier qui contient le dossier
    « archives » (archives\\modeles_3d_<date>\\…)."""
    c = (ligne.get("chemin_archive") or "").strip().replace("\\", os.sep)
    if not c or os.path.isabs(c):
        return c
    dossier = os.path.dirname(os.path.abspath(inventaire))
    for racine in (os.path.dirname(os.path.dirname(dossier)), C["base"], dossier):
        if os.path.exists(os.path.join(racine, c)):
            return os.path.join(racine, c)
    return os.path.join(os.path.dirname(os.path.dirname(dossier)), c)


def _oui(valeur):
    return str(valeur or "").strip().lower() in ("oui", "o", "1", "true", "vrai")


def _chemins(x):
    if isinstance(x, str):
        if os.path.isabs(x):
            yield x
    elif isinstance(x, dict):
        for v in x.values():
            yield from _chemins(v)
    elif isinstance(x, (list, tuple)):
        for v in x:
            yield from _chemins(v)


def dans_la_file():
    """Ce que les demandes en cours ou en attente lisent : (fichiers, dossiers de sujets). Rien de tout cela n'est
    retiré, la demande en a besoin."""
    fichiers, dossiers = set(), []
    for t in file.etat_file():
        if t.get("etat") not in ("en cours", "en attente"):
            continue
        q = t.get("params") or {}
        fichiers |= {_cle(c) for c in _chemins(q)} | {_cle(c) for c in _chemins(t.get("resultat") or {})}
        sujet = q.get("reprendre") or q.get("ident")
        if sujet:
            try:
                p = projets.charger(t.get("projet"))
            except ValueError:
                continue
            dossiers.append(os.path.join(p["resultats"], "tout_en_un", str(sujet)))
    return fichiers, dossiers


def _decider(ligne, inventaire, occupes, remettre):
    """(état, détail) d'une ligne, sans rien toucher. États : « à retirer », « à remettre », ou un refus."""
    origine = (ligne.get("chemin_origine") or "").strip().replace("\\", os.sep)
    copie = _copie(ligne, inventaire)
    attendu = (ligne.get("sha256") or "").strip().lower()
    if not origine or not os.path.isabs(origine) or not origine.lower().endswith(".glb"):
        return "ligne illisible", "chemin d'origine absent ou qui n'est pas un .glb"
    if _oui(ligne.get("a_garder_en_place")):
        return "gardé en place", "marqué « à garder en place » dans l'inventaire"
    if not dans(origine, C["nuit"], C["projets"]) or dans(origine, C["jeu_galerie"], C["rig"]):
        return "hors de l'Atelier", "seuls les modèles des dossiers de l'Atelier se rangent (ni le jeu, ni les squelettes)"
    fichiers, dossiers = occupes
    if _cle(origine) in fichiers or any(dans(origine, d) for d in dossiers):
        return "dans la file", "une demande en cours ou en attente s'en sert"
    if remettre:
        if os.path.exists(origine):
            return "déjà en place", ""
        if not copie or not os.path.isfile(copie):
            return "copie absente", copie
        if empreinte(copie) != attendu:
            return "copie différente", "la copie n'a pas l'empreinte notée dans l'inventaire"
        return "à remettre", copie
    if not _oui(ligne.get("copie_verifiee")):
        return "copie non vérifiée", "« copie_verifiee » ne vaut pas « oui » dans l'inventaire"
    if not copie or not os.path.isfile(copie):
        return "copie absente", copie
    if _cle(copie) == _cle(origine):
        return "copie absente", "la copie et l'original sont le même fichier"
    if not attendu or empreinte(copie) != attendu:
        return "copie différente", "la copie n'a pas l'empreinte notée dans l'inventaire"
    if not os.path.exists(origine):
        return "déjà retiré", copie
    if empreinte(origine) != attendu:
        return "modifié depuis la copie", "le modèle a changé depuis l'inventaire : sa copie n'est plus la sienne"
    return "à retirer", copie


def _marquer(ranges, remis, date):
    """Note dans les catalogues 3D et dans les sujets Tout-en-un ce qui est rangé (ou remis). `ranges` et `remis` :
    {clé du fichier: chemin de la copie}. Rend le nombre d'éléments de Galerie et de sujets touchés."""
    touches = {"galerie": 0, "sujets": 0}

    jour = time.strftime("%d/%m/%Y")

    def fiche(chemin):
        return {"date": date, "jour": jour, "copie": ranges[_cle(chemin)]}

    def range_(chemin):
        return isinstance(chemin, str) and _cle(chemin) in ranges and not os.path.exists(chemin)

    def remis_(chemin):
        return isinstance(chemin, str) and _cle(chemin) in remis and os.path.exists(chemin)

    for p in projets.lister():
        def catalogue(c):
            for e in c.values():
                if not isinstance(e, dict):
                    continue
                if range_(e.get("fichier")) and not e.get("archive"):
                    e["archive"] = fiche(e["fichier"])
                    touches["galerie"] += 1
                elif e.get("archive") and remis_(e.get("fichier")):
                    del e["archive"]
                    touches["galerie"] += 1
        if os.path.exists(p["catalogue_3d"]):
            modifier_json(p["catalogue_3d"], {}, catalogue)
        for f in glob.glob(os.path.join(p["resultats"], "tout_en_un", "*", "resultat.json")):
            vu = [False]

            def sujet(r):
                en_place = [r.get("etapes", {}).get(e) for e in BRIQUES_3D]
                versions = [v for e in BRIQUES_3D for v in r.get("versions", {}).get(e, [])]
                for b in en_place + versions:
                    if not isinstance(b, dict):
                        continue
                    if range_(b.get("glb")) and not b.get("archivee"):
                        b["archivee"] = fiche(b["glb"])
                        if any(b is x for x in en_place):
                            # « périmée » : la page le montre, et rien ne se bâtit plus sur cette brique
                            b["perime"] = (f"{MARQUE} le {jour} : à refaire (« Modèle 3D » repart de l'image de "
                                           "référence)")
                        vu[0] = True
                    elif b.get("archivee") and remis_(b.get("glb")):
                        del b["archivee"]
                        if str(b.get("perime") or "").startswith(MARQUE):
                            del b["perime"]
                        vu[0] = True
            if isinstance(lire_json(f, None), dict):
                modifier_json(f, {}, sujet)
                touches["sujets"] += vu[0]
    return touches


def archiver_3d(inventaire, essai=False, remettre=False):
    """Range (ou remet en place) les modèles 3D de l'inventaire. `essai` : dit ce qui serait fait, sans rien toucher.
    Rend le bilan : {retires / remis, refus: [{fichier, raison, detail}], octets, galerie, sujets, …}."""
    lignes = lire_inventaire(inventaire)
    occupes = dans_la_file()
    date = horodate()
    faits, deja, refus, octets = {}, {}, [], 0
    compte, chemins = {}, []
    for ligne in lignes:
        origine = (ligne.get("chemin_origine") or "").strip().replace("\\", os.sep)
        etat, detail = _decider(ligne, inventaire, occupes, remettre)
        compte[etat] = compte.get(etat, 0) + 1
        if etat == "à retirer":
            octets += os.path.getsize(origine)
            if not essai:
                os.remove(origine)
            faits[_cle(origine)] = detail
            chemins.append(origine)
        elif etat == "à remettre":
            octets += os.path.getsize(detail)
            if not essai:
                os.makedirs(os.path.dirname(origine), exist_ok=True)
                shutil.copy(detail, origine)
            faits[_cle(origine)] = detail
            chemins.append(origine)
        elif etat in ("déjà retiré", "déjà en place"):
            deja[_cle(origine)] = detail  # une commande interrompue se relance : les marques sont (re)posées
        elif etat != "gardé en place":
            refus.append({"fichier": origine, "raison": etat, "detail": detail})
    touches = {"galerie": 0, "sujets": 0}
    if not essai:
        tous = dict(deja, **faits)
        touches = _marquer({} if remettre else tous, tous if remettre else {}, date)
    bilan = {"inventaire": os.path.abspath(inventaire), "lignes": len(lignes), "essai": bool(essai),
             "remettre": bool(remettre), "remis" if remettre else "retires": len(faits), "octets": octets,
             "compte": compte, "refus": refus, "galerie": touches["galerie"], "sujets": touches["sujets"], "date": date,
             # La liste des chemins retirés (ou remis, ou qui le seraient avec --essai), tels qu'écrits sur le disque
             # (P-131, vu sur le PC en V34 : le bilan ne donnait que leur nombre).
             "fichiers": sorted(chemins)}
    if not essai:
        # Trace de ce qui a été fait, à côté des autres fichiers de l'Atelier (qui, quand, quoi : la liste complète).
        trace = os.path.join(C["nuit"], "archivages", f"{'remise' if remettre else 'archivage'}_{date}.json")
        os.makedirs(os.path.dirname(trace), exist_ok=True)
        ecrire_json(trace, bilan)
        bilan["trace"] = trace
    return bilan
