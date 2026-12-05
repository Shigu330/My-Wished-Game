"""API locale JSON de l'Atelier (même serveur que la page, http://127.0.0.1:7860/api/…). Les sessions Claude et
les scripts (atelier.py en ligne de commande, lots, file de nuit) passent par elle : une seule file pour tout.

  GET    /api/journal?lignes=300            journal du serveur + derniers travaux en échec
  GET    /api/sante                         l'Atelier répond ; file, carte, simulation (ne compte pas comme activité)
  GET    /api/actions                       chaque action, avec sa route et sa commande (web/actions.py)
  GET    /api/options                       les listes de choix (catégories, natures, formats, étapes, fiche, bornes)
  GET    /api/materiel                      carte graphique, mémoire, taux d'occupation de la carte
  GET    /api/projets                       projets (Pacte de Cendre par défaut, Essais libres, …)
  POST   /api/projets                       {nom, description}            -> nouveau projet
  GET    /api/modeles?type=image            registre des modèles (recommandé en premier)
  POST   /api/demandes                      une demande (voir plus bas)   -> {id} ou {comparaison, ids}
  POST   /api/apercu                        le prompt final qu'une demande utiliserait (rien n'est lancé)
  POST   /api/tout_en_un/plan               {criteres}                    -> plan proposé (rien n'est lancé)
  GET    /api/file?projet=…&limite=40       état de la file (en cours, en attente avec fin estimée, dernières terminées)
  GET    /api/suivi?depuis=<version>&projet=…&attente=25
                                            suivi en direct : répond dès que la file change (ou après `attente` s)
  GET    /api/demandes/<id>                 avancement (etat, etape, progression), contrôle et chemins des résultats
  GET    /api/demandes/<id>/journal?depuis=0  journal complet de la demande (programmes lancés, erreurs)
  POST   /api/demandes/<id>/relancer        relance une demande en échec ou annulée (étapes faites gardées)
  DELETE /api/demandes/<id>                 annule une demande en attente OU en cours (son programme est arrêté)
  POST   /api/lots                          {demandes: […], projet, origine, titre} -> {lot, ids} (tout ou rien)
  GET    /api/lots/<lot>                    bilan du lot : compteurs, alertes, demandes, clés de Galerie
  DELETE /api/lots/<lot>                    annule tout ce qui reste du lot
  GET    /api/comparaisons/<groupe>         les résultats côte à côte d'une comparaison
  POST   /api/comparaisons/<groupe>/garder  {id}                          -> validé ; les autres : rejetés
  GET    /api/galerie?projet&type&statut&texte&etage&outil&archives&depuis
  POST   /api/archives/galerie {projet, avant, essai, remettre}
  GET    /api/validation?projet&statut      choix et notes de jonathan (avec l'historique de chaque élément)
  POST   /api/validation                    {projet, cle, statut, note, auteur}
  GET    /api/reglages                      contrôle par vision et prompts : réglages, crédits restants, modèle local
  PUT    /api/reglages                      {controle: "api|local|desactive", prompts: "api|desactive"}
  GET    /api/trouvailles    PUT /api/trouvailles {cle: {actif, parametres}}   solutions utiles à la génération
  GET    /api/galerie/dossiers   PUT {dossiers: […]}   dossiers du jeu dont la Galerie montre les modèles (lecture seule)
  GET    /api/tout_en_un/etapes?projet&sujet  étape par étape : état de chaque étape d'un sujet, et la suivante
  POST   /api/tout_en_un/image              {projet, sujet, essai} : jonathan reprend un essai d'image, même refusé
  POST   /api/tout_en_un/affiner            {projet, sujet, essai} : refait cet essai d'image en qualité max (moteur lent)
  POST   /api/tout_en_un/taille             {projet, sujet, taille} : change la taille d'un sujet commencé (hauteur, squelette)
  POST   /api/outils/glb                    {glb, maillage_seul, sans_socle, hauteur_m} : outils sur un .glb, sans carte
  GET    /api/controles?projet&defauts=true verdicts du contrôle par vision, par clé de Galerie
  POST   /api/controles                     {projet, cle}                 -> contrôle cet élément maintenant
  GET    /api/prompts?projet=…   PUT /api/prompts?projet=…  {cle: texte, …}
  GET    /api/prompts/retard?projet=…       prompts du projet en retard sur l'exemple livré : {exemple, differents}
  POST   /api/arret                         {mode: "apres" | "maintenant" | "annuler", redemarrer: false}

Demande : {"type": "image|sol|modele3d|squelette|musique|bruitage|tout_en_un", "projet": "pacte_de_cendre",
           "modele": "spar3d" (facultatif : le recommandé sinon), "comparer": ["spar3d", "triposg"] (facultatif),
           "origine": "Claude" (défaut pour l'API), "titre": "…", "params": {…}}
Pour tout_en_un : "criteres": {nature, mouvement, taille, element, etage, description} ; "plan" facultatif (sinon
le plan proposé par les critères, éventuellement retouché par "plan_modifie").

Erreurs : 400 avec {"detail": "explication en français"} pour une demande mal formée, 404 pour un identifiant
inconnu, 409 pour une annulation impossible."""
import os
from urllib.parse import unquote
import random
import re
import time

from fastapi import APIRouter, Depends, HTTPException, Request

from noyau import archives, file, journal, materiel, projets, registre, simulation, vision
from noyau.stockage import lire_json, modifier_json
from travaux import image as t_image
from travaux import modele3d as t_modele3d
from travaux import tout_en_un
from . import galerie

routeur = APIRouter(prefix="/api")
ACTIVITE = {"t": time.time()}  # dernière requête d'une page ou d'un script (web/__init__.py la met à jour)

PARAMS_DEFAUT = {
    "image": {"description": "", "format": "carre", "nombre": 1, "eviter": ""},
    "sol": {"description": "", "palette": "", "froid": False},
    # Pas de catégorie imposée : sans choix, la description décide (essai du 04/12 : « une stèle » ou « un tonneau »
    # en « Modèle 3D seul » recevait la pose d'un quadrupède debout, « standing on all four legs »).
    "modele3d": {"description": "", "squelette": "", "hauteur": 1.0, "categorie": ""},
    "squelette": {"glb": "", "squelette": "fox"},
    "musique": {"description": "", "ambiance": "", "duree": 60, "bouclable": True},
    "bruitage": {"description": "", "duree": 2.0},
}
BORNES = {"nombre": (1, 4), "duree": (0.5, 240.0), "hauteur": (0.01, 50.0)}  # garde-fous des demandes


def _toucher():
    ACTIVITE["t"] = time.time()


CATEGORIES = ("creature", "humain", "volant", "nageur", "rampant", "elementaire", "plante", "eveil", "legendaire", "decor", "objet", "portrait", "concept", "icone")


def categorie_de(d, params):
    """La catégorie de prompt d'une image ou d'un modèle 3D : celle qui est envoyée, sinon celle que disent les
    critères (nature, déplacement), sinon celle que dit la description (tout_en_un.deviner_categorie). Sans aucun
    indice : « concept » pour une image (aucune pose de corps imposée), « creature » pour un modèle 3D. Rend "" pour
    une image demandée sans catégorie ni critères (prompt libre : la description seule)."""
    cat = d.get("categorie") or params.get("categorie") or ""
    crit = d.get("criteres") if isinstance(d.get("criteres"), dict) else {}
    desc = str(crit.get("description") or params.get("description") or "")
    espece = tout_en_un.categorie_prompt({"nature": "animal", "description": desc})
    if cat == "creature" and crit.get("nature") in ("animal", "", None) and espece != "creature":
        # Une grenouille, une rainette ou un crapaud (ou une salamandre) n'est pas un quadrupède debout : comme le
        # Tout-en-un, l'image ou le modèle 3D seul prend le modèle de son espèce, même si « creature » vient de la
        # catégorie par défaut d'un modèle 3D ou d'un choix fait sans y penser (essai du PC du 04/12).
        return espece
    if cat or (d.get("type") == "image" and not crit):
        return cat
    if crit.get("nature") or crit.get("mouvement"):
        return tout_en_un.categorie_prompt(dict(crit, description=desc))
    return tout_en_un.deviner_categorie(desc) or ("concept" if d.get("type") == "image" else "creature")


def prompt_final(d, params, p, traduire=False):
    """Prompt complet assemblé par l'Atelier à partir du sujet, de la catégorie et des critères (mêmes blocs que le
    site). Rend (prompt, negatif) ; prompt vide = le travail l'assemble lui-même (sols, sons)."""
    type_ = d.get("type")
    crit = dict(d.get("criteres") or {})
    crit.setdefault("description", params.get("description", ""))
    cat = d.get("categorie") or params.get("categorie")
    if cat and cat not in CATEGORIES:
        raise ValueError(f"catégorie inconnue : {cat} (catégories : {', '.join(CATEGORIES)})")
    pr = projets.prompts(p)
    if type_ in ("image", "modele3d"):
        cat = categorie_de(d, params)
        if not cat:
            from travaux import image as t_image
            return (t_image.prompt_image(p, crit["description"], params.get("format", "carre"), traduire),
                    pr.get("negatif_image", ""))
        return (tout_en_un.assembler(p, crit, cat, traduire),
                tout_en_un.negatif_de(p, crit, "negatif_3d" if type_ == "modele3d" else "negatif_image", cat))
    if type_ == "tout_en_un":
        return tout_en_un.assembler(p, crit, traduire=traduire), tout_en_un.negatif_de(p, crit)
    if type_ == "sol":
        from travaux import image as t_image
        return t_image.prompt_sol(p, crit["description"], params.get("palette", ""), params.get("froid", False)), ""
    return params.get("prompt_brut") or crit["description"], ""


async def corps_json(req: Request):
    """Corps JSON de la requête. Il est lu ici, à part, pour que les routes qui écrivent restent des fonctions
    ordinaires : le serveur les fait alors tourner hors de sa boucle, et une écriture un peu longue (gros fichier,
    antivirus qui tient un fichier, Blender) ne fige ni les pages ni le suivi en direct."""
    try:
        return await req.json()
    except ValueError:
        raise ValueError("le corps de la requête doit être du JSON")


def _objet(d, quoi="la demande"):
    if not isinstance(d, dict):
        raise ValueError(f"{quoi} doit être un objet JSON {{…}}")
    return d


def _verifier_fichier(genre, chemin):
    """Refuse tout de suite (et pas après une attente dans la file) un fichier absent ou qui n'est pas ce qu'il dit."""
    if not os.path.isfile(chemin):
        raise ValueError(f"{genre} : fichier introuvable sur le PC de l'Atelier ({chemin})")
    if genre == "glb":
        with open(chemin, "rb") as f:
            if f.read(4) != b"glTF":
                raise ValueError(f"glb : ce fichier n'est pas un modèle .glb ({chemin})")
    else:
        from PIL import Image
        try:
            with Image.open(chemin) as im:
                im.verify()
        except Exception:
            raise ValueError(f"image : ce fichier n'est pas une image lisible ({chemin})")


def _refus_du_prompt(d, type_, params):
    """Trouvailles « refuser_planche » et « refuser_arme_cape » : une demande qui demande une planche à plusieurs
    vues, ou un humain avec une arme ou une cape, est refusée AVANT d'occuper la carte. "forcer_prompt": true passe
    outre (noté dans la demande) ; un prompt brut voulu n'est pas regardé."""
    from noyau import trouvailles
    if type_ not in ("image", "modele3d", "tout_en_un") or d.get("reprendre") or d.get("brut") or params.get("image"):
        return
    crit = d.get("criteres") if isinstance(d.get("criteres"), dict) else (d.get("plan") or {}).get("criteres") or {}
    crit = dict(crit)
    crit.setdefault("description", params.get("description", ""))
    cat = d.get("categorie") or params.get("categorie") or ""
    for a in tout_en_un.avis_prompt(crit, cat):
        if a["niveau"] != "grave":
            continue
        cle = "refuser_planche" if "planche" in a["texte"] else "refuser_arme_cape"
        if not trouvailles.active(cle):
            continue
        if d.get("forcer_prompt"):
            params["prompt_force"] = True
            continue
        raise ValueError(a["texte"] + " — pour passer outre : \"forcer_prompt\": true (option --forcer-prompt), "
                         f"ou éteindre la trouvaille « {cle} »")


def creer_demande(d, origine_defaut="Claude", lot=None):
    """Valide et ajoute une demande (utilisé par l'API et par les onglets).
    Règle : hors de la page (Claude, lots, nuit), un prompt brut est REFUSÉ, sauf avec "brut": true (noté dans
    l'historique). On envoie le sujet, la catégorie et les critères : l'Atelier assemble le prompt avec ses blocs."""
    d = _objet(d)
    type_ = str(d.get("type") or "").replace("-", "_")
    if type_ not in file.types():
        raise ValueError(f"type inconnu : {type_ or '(vide)'} (types : {', '.join(file.types())})")
    if type_ == "controle_vision":  # demande interne : elle naît d'un résultat, par POST /api/controles
        raise ValueError("controle_vision ne se demande pas ainsi : POST /api/controles {projet, cle} "
                         "(ou « atelier.py controle <cle> »)")
    projet = d.get("projet") or None
    p = projets.charger(projet)  # projet inconnu : refusé tout de suite, avec la liste des projets
    origine = d.get("origine") or origine_defaut
    if origine == "Atelier":  # origine réservée aux contrôles que l'Atelier lance lui-même
        origine = origine_defaut if origine_defaut != "Atelier" else "Claude"
    recus = _objet(d.get("params") or {}, "params")
    params = dict(PARAMS_DEFAUT.get(type_, {}), **recus)
    for k in ("description", "glb", "squelette", "duree", "format", "nombre", "image", "prompt_brut", "graine",
              "categorie"):
        if k in d and k not in recus:
            params[k] = d[k]
    if not params.get("description") and isinstance(d.get("criteres"), dict) and d["criteres"].get("description"):
        params["description"] = d["criteres"]["description"]  # le sujet peut être donné dans les critères
    # Le sujet d'abord : sans lui, l'assemblage ne produirait que les blocs de style (une image de « rien »).
    if type_ in ("image", "sol", "modele3d", "musique", "bruitage") and not str(
            params.get("description") or params.get("prompt_brut") or params.get("image") or "").strip():
        raise ValueError(f"{type_} : il faut une description (ou un prompt_brut, ou une image pour la 3D)")
    if type_ == "image" and str(params.get("format") or "carre") not in t_image.FORMATS:
        raise ValueError(f"format inconnu : {params['format']} (formats : {', '.join(t_image.FORMATS)})")
    # Hors de la page : toujours assemblé ici. Depuis une page : seulement si elle envoie la catégorie ou les
    # critères (le Studio) ; les onglets de l'ancienne interface envoient leur prompt déjà assemblé.
    hors_page = origine != "page"
    if type_ in ("image", "sol", "modele3d") and (hors_page or d.get("criteres") or d.get("categorie")):
        if hors_page and params.get("prompt_brut") and not d.get("brut"):
            raise ValueError("prompt brut refusé : envoie la description, la catégorie et les critères (l'Atelier "
                             "assemble le prompt avec ses blocs), ou ajoute \"brut\": true (option --brut) si c'est voulu")
        if params.get("prompt_brut"):
            if hors_page:
                params["brut"] = True  # visible dans la file et l'historique
        elif not params.get("image"):
            # Assemblé ici SANS appel réseau (une traduction déjà gardée est reprise). Si le réglage « prompts »
            # demande une traduction, c'est le travail qui la fait (vision.prompt_traduit), pas cette requête.
            params["prompt_brut"], neg = prompt_final(d, params, p)
            params["prompt_assemble"] = True
            if neg:
                params["negatif_assemble"] = neg
            if type_ != "sol":
                crit = d.get("criteres") if isinstance(d.get("criteres"), dict) else {}
                cat = d.get("categorie") or params.get("categorie")
                params["sujet_fr"] = str(crit.get("description") or params.get("description") or "").strip()
                params["categorie_sujet"] = categorie_de(d, params)
                if type_ == "modele3d" and not cat:  # la finition suit la catégorie trouvée (décor, objet…)
                    params["categorie"] = params["categorie_sujet"]
    _refus_du_prompt(d, type_, params)
    params.setdefault("graine", random.randint(0, 2**31 - 1))
    # Les nombres peuvent arriver en texte (ligne de commande, formulaires) : on les convertit ici, une fois.
    for k, conv in (("duree", float), ("hauteur", float), ("nombre", int), ("graine", int)):
        if k in params and params[k] not in (None, ""):
            try:
                params[k] = conv(float(params[k])) if conv is int else conv(params[k])
            except (TypeError, ValueError):
                raise ValueError(f"{k} doit être un nombre (reçu : {params[k]!r})")
            if k in BORNES and not BORNES[k][0] <= params[k] <= BORNES[k][1]:
                raise ValueError(f"{k} doit être entre {BORNES[k][0]} et {BORNES[k][1]} (reçu : {params[k]})")
    for k in ("froid", "bouclable", "ajuster"):
        if isinstance(params.get(k), str):
            params[k] = params[k].lower() in ("1", "true", "oui", "vrai")
    if type_ == "modele3d":  # polygones visés et taille de texture : refusés ici s'ils sont hors bornes
        params.update(t_modele3d.reglages_finition(params))
    if params.get("dos") not in (None, ""):  # dos du modèle 3D : auto, toujours ou jamais (refusé ici si autre chose)
        params["dos"] = t_modele3d.mode_dos(params["dos"])
    if params.get("ident") and not re.fullmatch(r"[\w.-]{1,80}", str(params["ident"])):
        raise ValueError("ident : lettres, chiffres, « _ », « - » et « . » seulement (il nomme un dossier)")
    for k in ("image", "glb"):  # fichiers donnés par leur chemin : ils doivent exister sur ce PC et être du bon type
        if params.get(k):
            _verifier_fichier(k, str(params[k]))
    if type_ == "tout_en_un" and d.get("reprendre"):  # « Refaire seulement cette étape »
        sujet = str(d["reprendre"])
        if not re.fullmatch(r"[\w.-]{1,80}", sujet) or not os.path.exists(
                os.path.join(p["resultats"], "tout_en_un", sujet, "resultat.json")):
            raise ValueError(f"sujet Tout-en-un introuvable dans le projet {p['id']} : {sujet}")
        etapes = [e for e in (d.get("etapes") or []) if e]
        inconnues = [e for e in etapes if e not in tout_en_un.ETAPES]
        if inconnues or not etapes:
            raise ValueError(f"étapes à refaire : {', '.join(tout_en_un.ETAPES)} (reçu : {', '.join(inconnues) or 'rien'})")
        modif = _objet(d.get("plan_modifie") or {}, "plan_modifie")
        if modif.get("dos") not in (None, ""):
            modif = dict(modif, dos=t_modele3d.mode_dos(modif["dos"]))
        # Le moteur se choisit à chaque étape (jonathan, 04/12) : un moteur inconnu, du mauvais genre ou pas installé
        # est refusé ici, avant la file.
        for cle, genre in tout_en_un.MOTEURS_DU_PLAN.values():
            if modif.get(cle):
                modif = dict(modif, **{cle: registre.verifier(genre, modif[cle], pour_icone=(cle == "modele_icone"))})
        if d.get("dos_seul") and etapes != ["3d"]:
            raise ValueError("dos_seul (repeindre le dos sans refaire la forme) : avec \"etapes\": [\"3d\"] seulement")
        # « Avec la suite » : par défaut pour un bouton de la page seulement. Une demande de Claude ou d'une série ne
        # refait la suite que si elle le demande ("suite": true) : vu sur le PC, 13 sujets d'une série avaient refait
        # leur 3D pour un simple « refaire le prompt » (P-131).
        suite = bool(d["suite"]) if d.get("suite") is not None else origine == "page"
        res = lire_json(os.path.join(p["resultats"], "tout_en_un", sujet, "resultat.json"), {}) or {}
        plan = dict(res.get("plan") or {}, **modif)
        briques, _ = tout_en_un.etapes_de_reprise(res, plan, {"etapes": etapes, "suite": suite,
                                                              "dos_seul": bool(d.get("dos_seul"))}, modif)
        if not briques:  # vu le 02/12 : « Squelette » sur un bipède finissait « 0 étape(s) » sans rien dire
            raise ValueError("rien à faire pour ce sujet : " + (plan.get("raison_squelette") or "étape inconnue pour lui")
                             if "squelette" in etapes else "rien à faire pour ce sujet avec ces étapes")
        return {"briques": briques, "suite": suite,
                "id": file.ajouter("tout_en_un", d.get("titre") or f"{sujet} ("
                                   + ("repeindre le dos" if d.get("dos_seul") else f"refaire {', '.join(etapes)}") + ")",
                                   {"reprendre": sujet, "etapes": etapes, "plan_modifie": modif,
                                    "graine": params["graine"], "suite": suite,
                                    "sons_seuls": d.get("sons_seuls") or [], "forcer_3d": bool(d.get("forcer_3d")),
                                    "dos_seul": bool(d.get("dos_seul")),
                                    "premier_jet": None if d.get("premier_jet") is None else bool(d["premier_jet"]),
                                    "dos": t_modele3d.mode_dos(d["dos"]) if d.get("dos") not in (None, "") else "",
                                    "estimation_s": tout_en_un.estimer(briques or etapes, 1)}, p["id"], origine, lot=lot)}
    if type_ == "tout_en_un":
        criteres = _objet(d.get("criteres") or params.get("criteres") or (d.get("plan") or {}).get("criteres") or {},
                          "criteres")
        plan = tout_en_un.choisir(criteres)  # plan complet proposé, puis ce que la demande impose
        plan.update(_objet(d.get("plan") or {}, "plan"))
        plan.update(_objet(d.get("plan_modifie") or {}, "plan_modifie"))
        if d.get("modele"):
            plan["modele_3d"] = d["modele"]
        if d.get("dos") not in (None, ""):
            plan["dos"] = d["dos"]
        if plan.get("dos") not in (None, ""):
            plan["dos"] = t_modele3d.mode_dos(plan["dos"])
        for k in ("triangles", "texture"):  # polygones visés et taille de texture (Studio, --param) : vérifiés ici
            if d.get(k) not in (None, ""):
                plan[k] = d[k]
        plan.update(t_modele3d.reglages_finition(plan))
        for cle, genre in (("modele_image", "image"), ("modele_3d", "modele3d"), ("modele_icone", "image"),
                           ("modele_son", "bruitage")):
            plan[cle] = registre.verifier(genre, plan.get(cle), pour_icone=(cle == "modele_icone"))  # modèle inconnu ou indisponible : refusé ici
        if not str(_objet(plan.get("criteres"), "plan.criteres").get("description") or "").strip():
            raise ValueError("Tout-en-un : la description est vide (criteres.description)")
        inconnues = [e for e in plan.get("etapes") or [] if e not in tout_en_un.ETAPES]
        if inconnues or not plan.get("etapes"):
            raise ValueError(f"plan.etapes : {', '.join(tout_en_un.ETAPES)} (reçu : {', '.join(map(str, inconnues)) or 'rien'})")
        # `forcer_3d` : la 3D part même si l'image de référence est refusée par le contrôle (sinon elle attend).
        premier = tout_en_un.premier_jet({"origine": origine}, d, plan)
        params = {"plan": plan, "graine": params["graine"], "forcer_3d": bool(d.get("forcer_3d")),
                  "premier_jet": None if d.get("premier_jet") is None else bool(d["premier_jet"]),
                  "estimation_s": tout_en_un.estimer([e for e in plan["etapes"] if e in tout_en_un.PREMIER_JET], 1)
                  if premier else plan.get("estimation_s")}
        if recus.get("ident"):
            params["ident"] = recus["ident"]
        titre = d.get("titre") or ("Tout-en-un : " + plan["criteres"]["description"])
        return {"id": file.ajouter("tout_en_un", titre, params, p["id"], origine, lot=lot)}
    if type_ == "squelette":
        if not params.get("glb"):
            raise ValueError("squelette : il faut le chemin d'un .glb (params.glb)")
        from travaux import modele3d
        connus = [v for v in modele3d.SQUELETTES.values() if v]
        if params.get("squelette") not in connus:
            raise ValueError(f"squelette inconnu : {params.get('squelette')} (squelettes : {', '.join(connus)})")
    if type_ == "parties":  # PartCrafter, HoloPart, « Régénérer avec un prompt » : le moteur choisit le modèle
        from travaux import parties_ia
        modele = parties_ia.verifier(params, p)
        titre = d.get("titre") or f"Parties ({params['moteur']})"
        return {"id": file.ajouter("parties", titre, params, p["id"], origine, modele, lot=lot)}
    titre = d.get("titre") or params.get("description") or params.get("glb") or type_
    if d.get("comparer"):
        modeles = d["comparer"].split(",") if isinstance(d["comparer"], str) else list(d["comparer"])
        groupe, ids = file.ajouter_comparaison(type_, titre, params, [m.strip() for m in modeles if m.strip()],
                                               p["id"], origine, lot)
        return {"comparaison": groupe, "ids": ids, "page": f"/comparaison/{groupe}"}
    return {"id": file.ajouter(type_, titre, params, p["id"], origine, d.get("modele"), lot=lot)}


def creer_lot(d, origine_defaut="lot"):
    """Un lot = plusieurs demandes suivies ensemble. Tout ou rien : si une demande est refusée, celles déjà ajoutées
    sont retirées et l'erreur dit laquelle (numéro et raison)."""
    d = _objet(d, "le lot")
    demandes = d.get("demandes")
    if not isinstance(demandes, list) or not demandes:
        raise ValueError("lot : il faut une liste « demandes » non vide")
    lot = file.preparer_lot()  # les demandes s'ajoutent sans démarrer tant que le lot n'est pas complet
    ids = []
    try:
        for k, x in enumerate(demandes):
            x = dict(_objet(x, f"la demande n° {k + 1}"))
            x.setdefault("projet", d.get("projet"))
            x.setdefault("origine", d.get("origine") or origine_defaut)
            try:
                r = creer_demande(x, origine_defaut, lot)
            except (ValueError, KeyError) as e:
                raise ValueError(f"demande n° {k + 1} du lot refusée : {e}")
            ids += r.get("ids") or [r["id"]]
    except BaseException:
        file.abandonner_lot(lot)
        raise
    file.lancer_lot(lot)
    return {"lot": lot, "ids": ids, "nombre": len(ids)}


def bilan_lot(lot):
    """Où en est un lot : compteurs par état, alertes du contrôle automatique, et chaque demande en une ligne."""
    ts = file.du_lot(lot)
    if not ts:
        raise HTTPException(status_code=404, detail=f"lot {lot} introuvable")
    etats = {}
    for t in ts:
        etats[t["etat"]] = etats.get(t["etat"], 0) + 1
    finis = sum(n for e, n in etats.items() if e in file.FINAUX)
    reste = sum(file.estimation(t) for t in ts if t["etat"] not in file.FINAUX)
    return {"lot": lot, "nombre": len(ts), "etats": etats, "termine": finis == len(ts),
            "reussis": etats.get("fini", 0), "echecs": etats.get("échec", 0), "annules": etats.get("annulé", 0),
            "avec_alertes": sum(1 for t in ts if (t.get("controle") or {}).get("alertes")),
            "reste_estime_s": round(reste),
            "demandes": [{"id": t["id"], "type": t["type"], "titre": t["titre"], "etat": t["etat"],
                          "etape": t.get("etape", ""), "message": t.get("message", ""),
                          "alertes": (t.get("controle") or {}).get("alertes", []), "cle_galerie": cle_resultat(t),
                          "resultat": t.get("resultat")} for t in ts]}


def cle_resultat(t):
    """Clé de Galerie (validation) du résultat d'une demande terminée."""
    r = t.get("resultat") or {}
    if not isinstance(r, dict):
        return ""
    if r.get("cle"):
        return r["cle"]
    if r.get("images"):
        return "image:" + os.path.basename(r["images"][0])
    if r.get("apercu_3x3"):
        return "sol:atelier_" + os.path.basename(r["apercu_3x3"])
    if r.get("galerie") and str(r["galerie"]).endswith(".wav"):
        return "audio:" + os.path.basename(r["galerie"])
    return ""


def fichiers_resultat(t):
    """Ce qu'une demande finie a produit, en adresses que la page peut montrer tout de suite : {images, modeles, sons}.
    (jonathan, 04/12 : cliquer une demande finie doit montrer l'image, le modèle 3D ou le son, même quand la Galerie
    ne la connaît pas encore ou la range dans un autre projet.) Seuls les fichiers présents et servis sont rendus."""
    genres = {".png": "images", ".jpg": "images", ".jpeg": "images", ".webp": "images", ".glb": "modeles",
              ".wav": "sons", ".mp3": "sons", ".ogg": "sons", ".flac": "sons"}
    out = {"images": [], "modeles": [], "sons": []}

    def voir(x, niveau=0):
        if isinstance(x, dict) and niveau < 6:
            for v in x.values():
                voir(v, niveau + 1)
        elif isinstance(x, (list, tuple)) and niveau < 6:
            for v in x[:40]:
                voir(v, niveau + 1)
        elif isinstance(x, str) and 4 < len(x) < 600:
            genre = genres.get(os.path.splitext(x)[1].lower())
            if genre and os.path.isfile(x):
                u = galerie.url(x)
                if u and u not in out[genre]:
                    out[genre].append(u)
    voir(t.get("resultat"))
    return out


def _erreur(e):
    raise HTTPException(status_code=400, detail=str(e))


@routeur.get("/sante")
def sante():
    """L'Atelier répond. Ne compte PAS comme une activité : un script qui surveille l'Atelier ne l'empêche pas de
    se mettre en veille."""
    r = file.resume()
    dernier = (file.echecs(1, sauf=projets.prives()) or [None])[0]  # jamais le titre d'une demande privée
    return {"ok": True, "simulation": simulation.active(), "en_attente": r["en_attente"],
            "en_cours": (r["en_cours"] or [None])[0], "travaux_en_cours": r["en_cours"],
            "sur_la_carte": r["sur_la_carte"], "version": r["version"], "arret": r["arret"], "pause": r["pause"],
            "projets": [p["id"] for p in projets.lister() if not projets.est_prive(p)],  # jamais un projet privé
            "dernier_echec": ({k: dernier[k] for k in ("id", "titre", "fin")} if dernier else None),
            # prompts d'un projet en retard sur l'exemple livré (nombre de clés) : à regarder après une mise à jour
            "prompts_en_retard": {p["id"]: n for p in projets.lister() if not projets.est_prive(p)
                                  for n in [len(projets.prompts_en_retard(p)["differents"])] if n},
            **({"simulation_carte": simulation.sonde()} if simulation.active() else {})}


@routeur.get("/actions")
def api_actions():
    """Chaque action de l'Atelier, avec sa route et sa commande (web/actions.py)."""
    from . import actions
    return actions.ACTIONS


@routeur.get("/options")
def api_options():
    """Les listes de choix : catégories, natures, formats, squelettes, étapes, fiche du sujet, bornes."""
    from . import actions
    return actions.options()


@routeur.get("/journal")
def api_journal(lignes: int = 300, echecs: int = 20):
    """Journal du serveur (dernières lignes) et derniers travaux en échec : ce qu'affichait la fenêtre console."""
    return {"fichier": journal.SERVEUR, "texte": journal.lire_serveur(lignes, projets.prives()), "echecs": file.echecs(echecs, sauf=projets.prives())}


@routeur.get("/materiel")
def api_materiel():
    r = file.resume()
    return {"carte": materiel.nom_carte(), "vram_go": materiel.vram_go(), "memoire_vive_go": materiel.memoire_vive_go(),
            "profil": materiel.profil(), "etapes_processeur": file.places_processeur(),
            "travaux_simultanes": file.travaux_simultanes(), "occupation": r["occupation"],
            # Ce qu'une carte plus puissante permettrait (modèles inscrits à l'avance, voir modeles.json).
            "profils": materiel.PROFILS, "avec_une_carte_de": {str(v): registre.debloques_par(v) for v in (16, 24, 32)},
            "interdits": registre.interdits(),
            "simulation": simulation.active()}


@routeur.get("/projets")
def liste_projets(archives: int = 0):
    """Les projets ; `?archives=1` ajoute ceux qui sont archivés (clé « archive » : la date)."""
    _toucher()
    return [{"id": p["id"], "nom": p["nom"], "description": p.get("description", ""), "resultats": p["resultats"],
             "prive": projets.est_prive(p), **({"archive": p["archive"]} if p.get("archive") else {})}
            for p in projets.lister(archives=bool(archives))]


@routeur.post("/projets/{ident}/prive")
def projet_prive(ident: str, req: Request, corps=Depends(corps_json)):
    """{"prive": true} : le projet n'est plus nommé ni montré hors de sa propre vue (bandeau des nouveautés, « Tous
    les projets », titres de ses demandes dans la file) ; {"prive": false} le rend visible partout."""
    _toucher()
    d = _objet(corps)
    try:
        p = projets.rendre_prive(ident, bool(d.get("prive", True)))
    except ValueError as e:
        _erreur(e)
    galerie.oublier_cache()
    return {"id": p["id"], "nom": p["nom"], "prive": projets.est_prive(p)}


@routeur.post("/projets/{ident}/archiver")
def archiver_projet(ident: str, req: Request, corps=Depends(corps_json)):
    """Retire un projet des listes sans rien supprimer ; {"remettre": true} l'y remet. Refusé tant que la file a une
    demande en attente ou en cours pour ce projet."""
    _toucher()
    d = _objet(corps)
    try:
        if not d.get("remettre"):
            with file.verrou:
                occupe = [t for t in file.travaux if t.get("projet") == ident and t.get("etat") in ("en attente", "en cours")]
            if occupe:
                raise ValueError(f"{len(occupe)} demande(s) de ce projet sont encore dans la file : attends leur fin "
                                 "ou annule-les, puis archive")
        p = projets.archiver(ident, bool(d.get("remettre")))
    except ValueError as e:
        _erreur(e)
    galerie.oublier_cache()
    return {"id": p["id"], "nom": p["nom"], "archive": p.get("archive", "")}


@routeur.post("/projets")
def nouveau_projet(req: Request, corps=Depends(corps_json)):
    _toucher()
    d = _objet(corps)
    if not str(d.get("nom") or "").strip():
        _erreur("il faut un nom")
    p = projets.creer(str(d["nom"]).strip()[:80], str(d.get("description", ""))[:400])
    return {"id": p["id"], "nom": p["nom"], "resultats": p["resultats"]}


@routeur.get("/modeles")
def modeles(type: str = ""):
    _toucher()
    m = registre.du_type(type) if type else registre.tous()
    # « etat » et « raison » : utilisable, pas installé, préparé (pour une carte plus puissante), carte trop petite, interdit.
    return {k: dict(v, etiquette=registre.etiquette(k), etat=registre.etat(k)[0], raison=registre.etat(k)[1],
                    carte_demandee_go=registre.carte_demandee(v)) for k, v in m.items()}


@routeur.post("/lots")
def nouveau_lot(req: Request, corps=Depends(corps_json)):
    return creer_lot(corps)


@routeur.get("/lots/{lot}")
def un_lot(lot: str):
    return bilan_lot(lot)


@routeur.delete("/lots/{lot}")
def annuler_lot(lot: str):
    if not file.du_lot(lot):
        raise HTTPException(status_code=404, detail=f"lot {lot} introuvable")
    return {"ok": True, "annulees": file.annuler_lot(lot)}


@routeur.post("/demandes")
def demande(req: Request, corps=Depends(corps_json)):
    _toucher()
    try:
        return creer_demande(corps)
    except (ValueError, KeyError) as e:
        _erreur(e)


@routeur.post("/apercu")
def apercu(req: Request, corps=Depends(corps_json)):
    """Le prompt final (et le négatif) qu'une demande utiliserait, sans rien lancer."""
    _toucher()
    d = _objet(corps)
    try:
        params = dict(PARAMS_DEFAUT.get(d.get("type"), {}), **_objet(d.get("params") or {}, "params"))
        for k in ("description", "format", "categorie"):
            if k in d:
                params[k] = d[k]
        pr, neg = prompt_final(d, params, projets.charger(d.get("projet") or None))
        crit = dict(_objet(d.get("criteres") or {}, "criteres"))
        crit.setdefault("description", params.get("description", ""))
        cat = d.get("categorie") or params.get("categorie") or ""
        # « avis » : ce qui manque ou gêne dans ce prompt (fiche incomplète, arme, planche, longueur). Rien n'est bloqué.
        return {"prompt": pr, "negatif": neg, "mots": len(pr.split()),
                "categorie": categorie_de(d, params) if d.get("type") in ("image", "modele3d") else cat,
                "avis": tout_en_un.avis_prompt(crit, cat, pr) if d.get("type") in ("image", "modele3d", "tout_en_un") else []}
    except (ValueError, KeyError) as e:
        _erreur(e)


@routeur.post("/tout_en_un/plan")
def plan(req: Request, corps=Depends(corps_json)):
    _toucher()
    d = _objet(corps)
    return tout_en_un.choisir(_objet(d.get("criteres") or d, "criteres"))


def _element(projet, cle):
    """Élément de la Galerie (ou « jeu:<nom> » = modèle actuel du jeu, lu en lecture seule)."""
    if (galerie.element(projet, cle) or {}).get("lecture_seule"):
        raise ValueError("modèle du jeu en lecture seule : il est montré là où il est, l'Atelier ne le complète pas. "
                         "Pour en faire une nouvelle version, crée un sujet depuis l'accueil.")
    if cle.startswith("jeu:"):
        u = galerie.actuels().get(cle[4:])
        if not u:
            raise ValueError(f"modèle du jeu inconnu : {cle[4:]}")
        return {"cle": cle, "titre": cle[4:], "glb": u, "type": "créature", "comparer": cle[4:], "anime": False}
    # Archives comprises ; un élément SANS modèle 3D (image, concept, sujet à la 3D rangée…) part de son image, ou
    # de son prompt, ou de rien : le Tout-en-un fait alors l'image et la 3D (jonathan, 02/12).
    el = next((e for e in galerie.elements(projet) if e["cle"] == cle), None)
    if el is None:
        raise ValueError(f"élément inconnu de la Galerie : {cle}")
    if el.get("type") == "audio":
        raise ValueError(f"un son ne se complète pas avec le Tout-en-un : {cle}")
    return el


def _image_de(el):
    """L'image de départ d'un élément : son image de référence, sinon l'image elle-même (image, concept, portrait)."""
    ref = galerie.chemin_de(el.get("reference") or "")
    if not ref and el.get("type") in ("image", "concept", "portrait"):
        ref = galerie.chemin_de(el.get("extra") or "")
    return ref if ref and os.path.isfile(ref) else ""


def proposition_depuis(projet, cle):
    """Ce que le Tout-en-un garderait et ce qu'il lancerait pour un élément existant (rien n'est créé)."""
    el = _element(projet, cle)
    crit = tout_en_un.criteres_de(el)
    plan = tout_en_un.choisir(crit)
    faites = (["3d"] if el.get("glb") else []) + (["image"] if _image_de(el) else []) + \
        (["prompt"] if el.get("prompt") else []) + (["squelette"] if el.get("anime") and el.get("glb") else [])
    manquantes = [e for e in plan["etapes"] if e not in faites]
    return {"element": {k: el.get(k) for k in ("cle", "titre", "type", "glb", "reference", "prompt", "anime")},
            "criteres": crit, "faites": faites, "a_lancer": manquantes, "toutes": list(tout_en_un.ETAPES),
            "noms": tout_en_un.NOMS_ETAPES, "plan": plan}


def lancer_depuis(projet, cle, etapes, criteres=None, origine="Claude"):
    p = projets.charger(projet or None)
    el = _element(p["id"], cle)
    if criteres:
        el = dict(el, titre=criteres.get("description") or el.get("titre"))
    glb = galerie.chemin_de(el.get("glb") or "")
    ref = _image_de(el)
    ident, plan, faites = tout_en_un.preparer_depuis(p, el, glb, ref, el.get("prompt", ""),
                                                     bool(el.get("anime") and glb), source=cle)
    etapes = list(etapes)
    # Rien à garder pour ces briques : elles se font, même si on ne les a pas cochées (un Tout-en-un donne toujours
    # un modèle 3D ; sans image, il la fait ; sans image ni prompt, il écrit d'abord le prompt).
    if "3d" not in faites:
        etapes += [e for e in ("3d",) + (() if "image" in faites else ("image",))
                   + (() if "image" in faites or "prompt" in faites else ("prompt",)) if e not in etapes]
    etapes = [e for e in tout_en_un.ETAPES if e in etapes]
    if criteres:  # critères retouchés dans le formulaire
        def retoucher(r):
            r["plan"]["criteres"].update({k: v for k, v in criteres.items() if v is not None})
            nouveau = tout_en_un.choisir(r["plan"]["criteres"])
            for k in ("sons", "squelette", "raison_squelette", "categorie", "hauteur"):
                if not (k == "squelette" and r["plan"].get("squelette") == "existant"):
                    r["plan"][k] = nouveau[k]
        modifier_json(os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json"), {}, retoucher)
    d = creer_demande({"type": "tout_en_un", "projet": p["id"], "reprendre": ident, "etapes": etapes,
                       "suite": False, "origine": origine,
                       "titre": f"Tout-en-un depuis {cle} : {', '.join(etapes)}"}, origine)
    return {"ident": ident, "id": d["id"], "gardees": faites, "page": f"/tout_en_un/{ident}?projet={p['id']}"}


@routeur.get("/tout_en_un/etapes")
def etapes_du_sujet(projet: str = "", sujet: str = ""):
    """Mode « étape par étape » : où en est un sujet (état de chaque étape) et la prochaine étape à lancer, avec la
    demande et la commande qui la lancent. Rien n'est lancé."""
    _toucher()
    try:
        if not re.fullmatch(r"[\w.-]{1,80}", sujet or ""):
            raise ValueError("il faut le nom du sujet (sujet), tel que le rend la demande Tout-en-un")
        return tout_en_un.etat_etapes(projets.charger(projet or None), sujet)
    except ValueError as e:
        _erreur(e)


@routeur.post("/tout_en_un/image")
def choisir_image_du_sujet(req: Request, corps=Depends(corps_json)):
    """{projet, sujet, essai} : cet essai d'image (même refusé par le contrôle) devient l'image de référence du
    sujet, et la 3D peut partir de lui. Rien n'est lancé : la réponse est l'état des étapes (GET …/etapes), avec
    l'étape suivante. Refusé tant qu'une demande de ce sujet est dans la file."""
    _toucher()
    d = _objet(corps)
    sujet = str(d.get("sujet") or "")
    try:
        if not re.fullmatch(r"[\w.-]{1,80}", sujet):
            raise ValueError("il faut le nom du sujet (sujet), tel que le rend la demande Tout-en-un")
        p = projets.charger(d.get("projet") or None)
        with file.verrou:
            occupe = any(t.get("etat") in ("en attente", "en cours") and t.get("type") == "tout_en_un"
                         and t.get("projet") == p["id"]
                         and sujet in ((t.get("params") or {}).get("reprendre"), (t.get("faites") or {}).get("ident"))
                         for t in file.travaux)
        if occupe:
            raise ValueError("une étape de ce sujet est encore dans la file : attends sa fin (ou annule-la), puis "
                             "choisis l'image")
        r = tout_en_un.choisir_image(p, sujet, d.get("essai"), auteur_de(req, d.get("auteur"), "validé"))
    except ValueError as e:
        _erreur(e)
    galerie.oublier_cache()
    return r


@routeur.post("/tout_en_un/affiner")
def affiner_image_du_sujet(req: Request, corps=Depends(corps_json)):
    """{projet, sujet, essai} : « Affiner en qualité max ». Cet essai d'image est refait avec le moteur lent
    (Qwen-Image normal, 30 étapes), même prompt et même graine, et le résultat devient un essai de plus, jugé par le
    contrôle comme les autres. L'image du sujet ne change pas : « Utiliser cette image » la reprend si elle plaît.
    Rend {id} de la demande ajoutée à la file. Refusé tant qu'une demande de ce sujet est dans la file."""
    _toucher()
    d = _objet(corps)
    sujet = str(d.get("sujet") or "")
    try:
        if not re.fullmatch(r"[\w.-]{1,80}", sujet):
            raise ValueError("il faut le nom du sujet (sujet), tel que le rend la demande Tout-en-un")
        p = projets.charger(d.get("projet") or None)
        _sujet_libre(p, sujet, "affine l'image")
        _, _, fiche = tout_en_un.essai_a_affiner(p, sujet, d.get("essai"))
        modele = registre.verifier("image", tout_en_un.AFFINAGE_IMAGE)
        if modele != tout_en_un.AFFINAGE_IMAGE:
            raise ValueError("le moteur lent (Qwen-Image normal) n'est pas disponible sur ce PC : rien à affiner")
        estime = float(registre.entree(modele).get("temps_moyen_s") or 240) + 90  # chargement du modèle et contrôle
        origine = "page" if auteur_de(req) == "jonathan" else "Claude"
        ident = file.ajouter("tout_en_un", f"{sujet} (affiner l'essai {fiche['essai']} en qualité max)",
                             {"reprendre": sujet, "affiner": int(fiche["essai"]), "etapes": ["image"],
                              "estimation_s": round(estime)}, p["id"], origine)
    except ValueError as e:
        _erreur(e)
    return {"id": ident, "essai": int(fiche["essai"]), "modele": modele, "estimation_s": round(estime)}


def _sujet_libre(p, sujet, quoi):
    """Refuse de toucher à un sujet dont une étape est encore dans la file."""
    with file.verrou:
        occupe = any(t.get("etat") in ("en attente", "en cours") and t.get("type") == "tout_en_un"
                     and t.get("projet") == p["id"]
                     and sujet in ((t.get("params") or {}).get("reprendre"), (t.get("faites") or {}).get("ident"))
                     for t in file.travaux)
    if occupe:
        raise ValueError(f"une étape de ce sujet est encore dans la file : attends sa fin (ou annule-la), puis {quoi}")


@routeur.post("/tout_en_un/taille")
def changer_taille_du_sujet(corps=Depends(corps_json)):
    """{projet, sujet, taille} : change la taille d'un sujet déjà commencé (petit, moyen, grand, gigantesque). Le plan
    suit : hauteur dans le jeu et squelette de cette taille, de la même famille. Rien n'est lancé : la réponse est
    l'état des étapes. Refusé tant qu'une demande de ce sujet est dans la file."""
    _toucher()
    d = _objet(corps)
    sujet = str(d.get("sujet") or "")
    try:
        if not re.fullmatch(r"[\w.-]{1,80}", sujet):
            raise ValueError("il faut le nom du sujet (sujet), tel que le rend la demande Tout-en-un")
        p = projets.charger(d.get("projet") or None)
        _sujet_libre(p, sujet, "change la taille")
        r = tout_en_un.changer_taille(p, sujet, str(d.get("taille") or ""))
    except ValueError as e:
        _erreur(e)
    galerie.oublier_cache()
    return r


@routeur.get("/tout_en_un/depuis")
def get_depuis(projet: str = "", cle: str = ""):
    _toucher()
    try:
        return proposition_depuis(projet or None, cle)
    except ValueError as e:
        _erreur(e)


@routeur.post("/tout_en_un/depuis")
def post_depuis(req: Request, corps=Depends(corps_json)):
    _toucher()
    d = _objet(corps)
    if not d.get("cle"):
        _erreur("il faut la clé de l'élément de la Galerie (cle)")
    return lancer_depuis(d.get("projet"), str(d["cle"]), d.get("etapes") or [], d.get("criteres"), d.get("origine", "Claude"))


voiler = file.voiler


@routeur.get("/file")
def etat_file(projet: str = "", limite: int = 40, vue: str = ""):
    """En cours, en attente, puis les `limite` dernières terminées (40 par défaut, 500 au plus). Les demandes d'un
    projet privé sont voilées (titre « Demande d'un projet privé », sans paramètres ni résultat), sauf si on demande
    ce projet (`projet`) ou si on y est déjà (`vue`)."""
    _toucher()
    return voiler(file.etat_file(projet or None, max(1, min(int(limite), 500))), vue or projet)


@routeur.get("/suivi")
def suivi(depuis: int = -1, projet: str = "", attente: float = 25.0, limite: int = 40, vue: str = ""):
    """Suivi en direct sans interroger en boucle : la réponse arrive dès que la file a changé depuis la version
    `depuis` (ou après `attente` secondes, 60 au plus). Rend la nouvelle version, à renvoyer à l'appel suivant."""
    _toucher()
    v = file.attendre_changement(depuis, min(max(float(attente), 0.0), 60.0)) if depuis >= 0 else file.version()
    return {"version": v, "file": voiler(file.etat_file(projet or None, max(1, min(int(limite), 500))), vue or projet),
            "resume": file.resume()}


@routeur.get("/demandes/{ident}/journal")
def journal_demande(ident: str, depuis: int = 0):
    """Journal complet de la demande à partir de l'octet `depuis` ; `suite` est la position à redemander."""
    if file.trouver(ident) is None and not os.path.exists(journal.chemin(ident)):
        raise HTTPException(status_code=404, detail=f"demande {ident} introuvable")
    texte, suite = journal.lire(ident, depuis)
    return {"id": ident, "texte": texte, "suite": suite}


@routeur.get("/demandes/{ident}")
def une_demande(ident: str):
    _toucher()
    t = file.trouver(ident)
    if t is None:
        raise HTTPException(status_code=404, detail=f"demande {ident} introuvable")
    if t["etat"] in ("en attente", "en cours"):
        vu = next((x for x in file.etat_file() if x["id"] == ident), {})
        for k in ("fin_estimee_s", "position", "sur_la_carte", "attend_la_carte"):
            if k in vu:
                t[k] = vu[k]
    t["cle_galerie"] = cle_resultat(t)
    if t["etat"] == "fini":
        t["fichiers"] = fichiers_resultat(t)
    if t["etat"] == "échec":
        t["fin_du_journal"] = journal.fin(ident)
    return t


@routeur.post("/demandes/{ident}/relancer")
def relancer(ident: str):
    """Remet dans la file une demande en échec ou annulée, en gardant ses étapes déjà faites."""
    _toucher()
    try:
        file.relancer(ident)
    except KeyError:
        raise HTTPException(status_code=404, detail=f"demande {ident} introuvable")
    except ValueError as e:
        raise HTTPException(status_code=409, detail=str(e))
    return {"ok": True, "id": ident, "message": "relancée : elle reprend à l'étape qui avait échoué"}


@routeur.delete("/demandes/{ident}")
def annuler(ident: str):
    _toucher()
    ok, msg = file.annuler(ident)
    if not ok:
        raise HTTPException(status_code=409, detail=msg)
    return {"ok": True, "message": msg}


@routeur.get("/comparaisons/{groupe}")
def comparaison(groupe: str):
    _toucher()
    ts = file.du_groupe(groupe)
    if not ts:
        raise HTTPException(status_code=404, detail="comparaison introuvable")
    for t in ts:
        t["cle_galerie"] = cle_resultat(t)
        t["nom_modele"] = registre.tous().get(t.get("modele") or "", {}).get("nom", t.get("modele"))
    return ts


@routeur.post("/comparaisons/{groupe}/garder")
def garder(groupe: str, req: Request, corps=Depends(corps_json)):
    _toucher()
    d = _objet(corps)
    ts = file.du_groupe(groupe)
    if not ts:
        raise HTTPException(status_code=404, detail="comparaison introuvable")
    if not any(t["id"] == d.get("id") for t in ts):
        _erreur("cette demande ne fait pas partie de la comparaison")
    if next(t for t in ts if t["id"] == d["id"])["etat"] != "fini":
        _erreur("ce résultat n'est pas fini : on ne garde qu'un résultat qu'on a pu voir")
    auteur = auteur_de(req, d.get("auteur"), "validé")
    p = projets.charger(ts[0]["projet"])
    for t in ts:
        cle = cle_resultat(t)
        if not cle:
            continue
        if t["id"] == d["id"]:
            projets.valider(p, cle, "validé", f"gardé dans la comparaison {groupe} ({t.get('modele')})", auteur)
        else:
            projets.valider(p, cle, "rejeté", f"comparaison {groupe} : un autre modèle a été gardé", auteur)
    galerie.oublier_cache()
    return {"ok": True}


@routeur.get("/galerie")
def api_galerie(projet: str = "", type: str = "", statut: str = "", texte: str = "", etage: str = "", outil: str = "",
                trop_lourd: bool = False, archives: str = "", depuis: str = ""):
    """Les éléments de la Galerie, les plus récents d'abord, sans ceux qui sont rangés aux archives (`archives=seules`
    pour eux seulement, `archives=tout` pour les deux). `depuis` : une date (« 2026-12-02 05:00 »)."""
    _toucher()
    try:
        debut = galerie.lire_avant(depuis) if depuis else None
    except ValueError as e:
        _erreur(e)
    return galerie.filtrer(galerie.elements(projet or None), type, projets.statut_normal(statut), texte, etage,
                           outil, trop_lourd, archives, debut)


def auteur_de(req, donne=None, statut=None):
    """Qui pose cet avis. Une page de l'Atelier (le navigateur envoie Origin ou Sec-Fetch-Site) : c'est jonathan.
    Un script ou la ligne de commande : « Claude » par défaut. Seul jonathan valide : un script ne peut poser
    « validé » que s'il transmet un oui de jonathan (auteur « jonathan »), et l'historique garde la trace de ce relais."""
    if req.headers.get("origin") or req.headers.get("sec-fetch-site") == "same-origin":
        return "jonathan"
    auteur = " ".join(str(donne or "Claude").split())[:40] or "Claude"
    if auteur.lower() == "jonathan":
        return "jonathan (transmis par un script)"
    if projets.statut_normal(statut) == "validé":
        raise ValueError("seul jonathan valide : il le fait dans la Galerie. S'il l'a demandé dans la conversation, "
                         "envoie « auteur » : « jonathan » et recopie sa phrase dans la note.")
    return auteur


@routeur.get("/validation")
def api_validation(projet: str = "", statut: str = ""):
    _toucher()
    v = projets.validation(projets.charger(projet or None))
    statut = projets.statut_normal(statut)
    return {k: x for k, x in v.items() if not statut or x.get("statut") == statut}


@routeur.post("/validation")
def poser_validation(req: Request, corps=Depends(corps_json)):
    _toucher()
    d = _objet(corps)
    r = projets.valider(projets.charger(d.get("projet") or None), d.get("cle"), d.get("statut"), str(d.get("note") or ""),
                        auteur_de(req, d.get("auteur"), d.get("statut")))
    galerie.oublier_cache()
    return r


# ------------------------------------------------------------------ contrôle par vision et réglages (P-108)
@routeur.get("/reglages")
def lire_reglages():
    """Réglages « API / local / désactivé » du contrôle par vision et des prompts, crédits restants, modèle local."""
    return vision.etat()


@routeur.put("/reglages")
def ecrire_reglages(req: Request, corps=Depends(corps_json)):
    _toucher()
    d = _objet(corps)
    try:
        vision.regler({k: d.get(k) for k in vision.DEFAUT}, auteur_de(req, d.get("auteur")))
    except ValueError as e:
        _erreur(e)
    return vision.etat()


@routeur.get("/controles")
def lire_controles(projet: str = "", defauts: bool = False):
    """Verdicts du contrôle par vision, par clé de Galerie. `defauts=true` : seulement ceux qui en ont trouvé."""
    _toucher()
    v = vision.controles(projets.charger(projet or None))
    return {k: x for k, x in v.items() if not defauts or (x.get("fait") and not x.get("ok"))}


def images_de_element(e):
    """Les images qui montrent un élément de la Galerie : ses vues (face, dos, profil, dessus) s'il en a, sinon sa
    vignette, précédées de son image de référence."""
    f = unquote(str(e.get("vignette") or "").partition("?f=")[2])
    images = []
    if f and os.path.isfile(f):
        vues = [os.path.join(os.path.dirname(f), v + ".png") for v in vision.VUES]
        images = [v for v in vues if os.path.isfile(v)] or [f]
    ref = galerie.chemin_de(e.get("reference") or "")
    if ref and os.path.isfile(ref) and ref not in images:
        images.insert(0, ref)
    return images[:vision.MAX_IMAGES]


@routeur.post("/controles")
def controler_element(corps=Depends(corps_json)):
    """Contrôle maintenant un élément de la Galerie (un ancien résultat, ou un nouveau regard après une retouche)."""
    _toucher()
    d = _objet(corps)
    p = projets.charger(d.get("projet") or None)
    e = galerie.element(p["id"], str(d.get("cle") or ""))
    if e is None:
        raise HTTPException(status_code=404, detail=f"élément introuvable dans la Galerie du projet {p['id']} : {d.get('cle')}")
    if e.get("lecture_seule"):
        _erreur("modèle du jeu en lecture seule : le contrôle par vision (qui coûte des crédits) ne se lance pas dessus")
    if e["type"] == "audio":
        _erreur("un son n'a rien à montrer : le contrôle par vision ne regarde que les images et les modèles")
    images = images_de_element(e)
    if not images:
        _erreur("cet élément n'a ni vignette ni vue à montrer")
    noms = ", ".join(os.path.splitext(os.path.basename(f))[0] for f in images)
    # Mêmes témoins que le contrôle automatique (référence + modèle) : un nouveau regard ne fait pas repayer ensuite.
    glb, ref = galerie.chemin_de(e.get("glb") or ""), galerie.chemin_de(e.get("reference") or "")
    temoins = [f for f in (ref, glb) if f and os.path.isfile(f)] if e["cle"].startswith("3d:") and glb and os.path.isfile(
        glb) else None
    v = vision.controler(p, e["cle"], images, str(e.get("prompt") or e.get("titre") or "")[:600],
                         (f"Élément de la Galerie de l'Atelier IA ({e['type']}). Images montrées : {noms}. "
                          + vision.regles_du_projet(p, e["type"], images)).strip(),
                         temoins=temoins)
    file.rafraichir_vision(p["id"], e["cle"])  # les demandes qui ont produit cet élément portent le nouveau verdict
    return v


@routeur.get("/prompts")
def lire_prompts(projet: str = ""):
    _toucher()
    return projets.prompts(projets.charger(projet or None))


@routeur.get("/prompts/retard")
def prompts_en_retard(projet: str = ""):
    """Les prompts du projet qui ne sont plus ceux de l'exemple livré avec l'Atelier : {exemple, differents}. Pour
    les remettre à jour : PUT /api/prompts avec le contenu de l'exemple (`atelier.py prompts --mettre <exemple>`)."""
    return projets.prompts_en_retard(projets.charger(projet or None))


@routeur.put("/prompts")
def ecrire_prompts(req: Request, projet: str = "", corps=Depends(corps_json)):
    _toucher()
    return projets.ecrire_prompts(projets.charger(projet or None), corps)


@routeur.post("/archives/galerie")
def archiver_galerie(req: Request, corps=Depends(corps_json)):
    """Range aux archives de la Galerie tout ce qui est fait avant une date (SUIVI P-143) : {projet, avant, essai,
    remettre}. Rien n'est déplacé ni supprimé. Rend le bilan."""
    d = _objet(corps)
    try:
        avant = galerie.lire_avant(d.get("avant")) if d.get("avant") else None
        bilan = galerie.ranger(d.get("projet") or None, avant, essai=bool(d.get("essai")),
                               remettre=bool(d.get("remettre")))
    except (ValueError, OSError) as e:
        _erreur(e)
    if not bilan["essai"]:
        _toucher()
    return bilan


@routeur.post("/archives/3d")
def archiver_3d(req: Request, corps=Depends(corps_json)):
    """Range les modèles 3D déjà faits (SUIVI P-130), d'après l'inventaire des copies : {inventaire, essai,
    remettre}. Un fichier n'est retiré que si sa copie est là et a la bonne empreinte ; rend le bilan, refus compris."""
    d = _objet(corps)
    try:
        bilan = archives.archiver_3d(str(d.get("inventaire") or ""), essai=bool(d.get("essai")),
                                     remettre=bool(d.get("remettre")))
    except (ValueError, OSError) as e:
        _erreur(e)
    galerie.oublier_cache()
    if not bilan["essai"]:
        _toucher()
    return bilan


@routeur.get("/galerie/dossiers")
def lire_dossiers_jeu():
    """Les dossiers du jeu dont la Galerie montre les modèles 3D (lecture seule, rien n'est copié)."""
    from noyau import dossiers_jeu
    return dossiers_jeu.etat()


@routeur.get("/galerie/modele_jeu")
def fiche_modele_jeu(cle: str = ""):
    """La fiche d'un modèle du jeu montré par la Galerie (clé « jeu:<rang>/<chemin> ») : triangles, textures,
    matériaux, os, animations, poids et ligne d'origine du SOURCES.txt. Rien n'est écrit ni copié."""
    from noyau import dossiers_jeu
    try:
        if not cle.startswith("jeu:") or "/" not in cle:
            raise ValueError("il faut la clé d'un modèle du jeu : jeu:<rang>/<chemin> (voir GET /api/galerie?type=jeu)")
        rang, rel = cle[4:].split("/", 1)
        return dossiers_jeu.fiche(rang, rel)
    except (ValueError, OSError) as e:
        _erreur(e)


@routeur.put("/galerie/dossiers")
def regler_dossiers_jeu(req: Request, corps=Depends(corps_json)):
    """{"dossiers": ["C:\\…\\assets", …]} remplace la liste ; {"dossiers": null} remet le réglage de départ.
    {"miniatures": ["C:\\…\\miniatures", …]} : les dossiers où la Galerie cherche la vignette de chaque modèle,
    par son nom (les deux clés peuvent venir ensemble ; celle qui manque ne change pas)."""
    from noyau import dossiers_jeu
    _toucher()
    d = _objet(corps)
    if "dossiers" not in d and "miniatures" not in d:
        _erreur("il faut « dossiers » (une liste de dossiers, ou null pour le réglage de départ) ou « miniatures »")
    try:
        if "dossiers" in d and d["dossiers"] is None:
            r = dossiers_jeu.regler(None)
        else:
            r = dossiers_jeu.regler(d["dossiers"] if "dossiers" in d else dossiers_jeu.PAREIL,
                                    d["miniatures"] if "miniatures" in d else dossiers_jeu.PAREIL)
    except ValueError as e:
        _erreur(e)
    galerie.oublier_cache()
    return r


@routeur.get("/trouvailles")
def lire_trouvailles():
    """Les trouvailles (solutions utiles à la génération) : état et paramètres de chacune (noyau/trouvailles.py)."""
    from noyau import trouvailles
    return trouvailles.lire()


@routeur.put("/trouvailles")
def regler_trouvailles(req: Request, corps=Depends(corps_json)):
    """{cle: {"actif": bool, "parametres": {…}}} : allumer, éteindre, régler. {cle: null} : comme au départ."""
    from noyau import trouvailles
    _toucher()
    try:
        return trouvailles.regler(_objet(corps))
    except ValueError as e:
        _erreur(e)


@routeur.post("/outils/glb")
def outil_glb(req: Request, corps=Depends(corps_json)):
    """Outils sur un .glb du PC, sans carte graphique : {glb, sortie, maillage_seul, sans_socle, hauteur_m}. Sans
    aucune action : les mesures seules. Le fichier d'origine n'est jamais modifié (sortie : « …_maillage.glb »)."""
    from noyau import glb_outils, trouvailles
    d = _objet(corps)
    source = str(d.get("glb") or "")
    try:
        _verifier_fichier("glb", source)
        if not (d.get("maillage_seul") or d.get("sans_socle") or d.get("hauteur_m")):
            return {"source": source, "mesures": glb_outils.mesurer(source)}
        sortie = str(d.get("sortie") or source[:-4] + ("_maillage.glb" if d.get("maillage_seul") else "_sans_socle.glb"))
        if os.path.abspath(sortie) == os.path.abspath(source):
            raise ValueError("la sortie doit être un autre fichier que le modèle d'origine")
        hauteur = float(d.get("hauteur_m") or trouvailles.parametres("maillage_seul")["hauteur_m"] or 0)
        seuils = {k: v for k, v in trouvailles.parametres("retirer_socle").items()}
        # Trouvaille « retirer_socle » allumée : le socle part avec chaque « maillage seul », sans le demander.
        sans_socle = bool(d.get("sans_socle")) or (bool(d.get("maillage_seul")) and trouvailles.active("retirer_socle"))
        return glb_outils.traiter(source, sortie, bool(d.get("maillage_seul")), sans_socle, hauteur, seuils)
    except (ValueError, KeyError, OSError) as e:
        _erreur(e)


@routeur.post("/pause")
def pause(req: Request, corps=Depends(corps_json)):
    """{"pause": true} : la file s'arrête TOUT DE SUITE (travaux en cours coupés et rendus à la file, sans reprise
    comptée ; rien ne repart, même après un redémarrage). {"pause": false} : la file repart."""
    d = _objet(corps)
    _toucher()
    return file.mettre_en_pause(d.get("pause", True) is not False)


@routeur.post("/file/vider")
def vider(req: Request, corps=Depends(corps_json)):
    """Annule tout ce qui attend dans la file (pas les travaux en cours) ; {projet} pour un seul projet."""
    d = _objet(corps)
    _toucher()
    return {"annulees": file.vider_la_file(d.get("projet") or None)}


@routeur.post("/arret")
def arret(req: Request, corps=Depends(corps_json)):
    """Arrêt propre de l'Atelier. « apres » : les travaux commencés finissent, puis l'Atelier s'arrête. « maintenant » :
    les travaux en cours sont rendus à la file et reprendront au prochain démarrage. « annuler » : on ne s'arrête
    plus. Avec "redemarrer": true, l'Atelier se relance tout seul une fois arrêté (mise à jour du code)."""
    d = _objet(corps)
    mode = d.get("mode") or "apres"
    if mode == "annuler":
        file.annuler_arret()
        return {"arret": None}
    if mode not in ("apres", "maintenant"):
        _erreur("mode : apres, maintenant ou annuler")
    return file.demander_arret(mode, redemarrer=bool(d.get("redemarrer")))
