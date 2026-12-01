"""API locale JSON de l'Atelier (même serveur que la page, http://127.0.0.1:7860/api/…). Les sessions Claude et
les scripts (atelier.py en ligne de commande, lots, file de nuit) passent par elle : une seule file pour tout.

  GET    /api/sante                         l'Atelier répond ; nombre de demandes en attente
  GET    /api/projets                       projets (Pacte de Cendre par défaut, Essais libres, …)
  POST   /api/projets                       {nom, description}            -> nouveau projet
  GET    /api/modeles?type=image            registre des modèles (recommandé en premier)
  POST   /api/demandes                      une demande (voir plus bas)   -> {id} ou {comparaison, ids}
  POST   /api/tout_en_un/plan               {criteres}                    -> plan proposé (rien n'est lancé)
  GET    /api/file?projet=…                 état de la file (en cours, en attente avec fin estimée, terminées)
  GET    /api/demandes/<id>                 avancement (etat, etape, progression) et chemins des résultats
  DELETE /api/demandes/<id>                 annule une demande en attente
  GET    /api/comparaisons/<groupe>         les résultats côte à côte d'une comparaison
  POST   /api/comparaisons/<groupe>/garder  {id}                          -> validé ; les autres : rejetés
  GET    /api/galerie?projet&type&statut&texte&etage&outil
  GET    /api/validation?projet&statut      choix et notes de jonathan
  POST   /api/validation                    {projet, cle, statut, note}
  GET    /api/prompts?projet=…   PUT /api/prompts?projet=…  {cle: texte, …}

Demande : {"type": "image|sol|modele3d|squelette|musique|bruitage|tout_en_un", "projet": "pacte_de_cendre",
           "modele": "spar3d" (facultatif : le recommandé sinon), "comparer": ["spar3d", "triposg"] (facultatif),
           "origine": "Claude" (défaut pour l'API), "titre": "…", "params": {…}}
Pour tout_en_un : "criteres": {nature, mouvement, taille, element, etage, description} ; "plan" facultatif (sinon
le plan proposé par les critères, éventuellement retouché par "plan_modifie")."""
import random
import time

from fastapi import APIRouter, HTTPException, Request

from noyau import file, projets, registre
from travaux import tout_en_un
from . import galerie

routeur = APIRouter(prefix="/api")
ACTIVITE = {"t": time.time()}

PARAMS_DEFAUT = {
    "image": {"description": "", "format": "carre", "nombre": 1, "eviter": ""},
    "sol": {"description": "", "palette": "", "froid": False},
    "modele3d": {"description": "", "squelette": "", "hauteur": 1.0, "categorie": "creature"},
    "squelette": {"glb": "", "squelette": "fox"},
    "musique": {"description": "", "ambiance": "", "duree": 60, "bouclable": True},
    "bruitage": {"description": "", "duree": 2.0},
}


def _toucher():
    ACTIVITE["t"] = time.time()


CATEGORIES = ("creature", "humain", "volant", "eveil", "legendaire", "decor", "objet", "portrait", "concept", "icone")


def prompt_final(d, params, p):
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
        if not cat and not d.get("criteres") and type_ == "image":
            from travaux import image as t_image
            return t_image.prompt_image(p, crit["description"], params.get("format", "carre")), pr.get("negatif_image", "")
        return tout_en_un.assembler(p, crit, cat), pr.get("negatif_3d" if type_ == "modele3d" else "negatif_image", "")
    if type_ == "tout_en_un":
        return tout_en_un.assembler(p, crit), pr.get("negatif_3d", "")
    if type_ == "sol":
        from travaux import image as t_image
        return t_image.prompt_sol(p, crit["description"], params.get("palette", ""), params.get("froid", False)), ""
    return params.get("prompt_brut") or crit["description"], ""


def creer_demande(d, origine_defaut="Claude"):
    """Valide et ajoute une demande (utilisé par l'API et par les onglets).
    Règle : hors de la page (Claude, lots, nuit), un prompt brut est REFUSÉ, sauf avec "brut": true (noté dans
    l'historique). On envoie le sujet, la catégorie et les critères : l'Atelier assemble le prompt avec ses blocs."""
    type_ = d.get("type")
    projet = d.get("projet") or None
    origine = d.get("origine") or origine_defaut
    params = dict(PARAMS_DEFAUT.get(type_, {}), **(d.get("params") or {}))
    for k in ("description", "glb", "squelette", "duree", "format", "nombre", "image", "prompt_brut", "graine",
              "categorie"):
        if k in d and k not in (d.get("params") or {}):
            params[k] = d[k]
    if origine != "page" and type_ in ("image", "sol", "modele3d") and not d.get("reprendre"):
        if params.get("prompt_brut") and not d.get("brut"):
            raise ValueError("prompt brut refusé : envoie la description, la catégorie et les critères (l'Atelier "
                             "assemble le prompt avec ses blocs), ou ajoute \"brut\": true (option --brut) si c'est voulu")
        if params.get("prompt_brut"):
            params["brut"] = True  # visible dans la file et l'historique
        elif not params.get("image"):
            params["prompt_brut"], neg = prompt_final(d, params, projets.charger(projet))
            params["prompt_assemble"] = True
    params.setdefault("graine", random.randint(0, 2**31 - 1))
    # Les nombres peuvent arriver en texte (ligne de commande, formulaires) : on les convertit ici, une fois.
    for k, conv in (("duree", float), ("hauteur", float), ("nombre", int), ("graine", int)):
        if k in params and params[k] not in (None, ""):
            try:
                params[k] = conv(float(params[k])) if conv is int else conv(params[k])
            except (TypeError, ValueError):
                raise ValueError(f"{k} doit être un nombre (reçu : {params[k]!r})")
    for k in ("froid", "bouclable"):
        if isinstance(params.get(k), str):
            params[k] = params[k].lower() in ("1", "true", "oui", "vrai")
    if type_ == "tout_en_un" and d.get("reprendre"):  # « Refaire seulement cette étape »
        return {"id": file.ajouter("tout_en_un", d.get("titre") or f"{d['reprendre']} (refaire {', '.join(d.get('etapes') or [])})",
                                   {"reprendre": d["reprendre"], "etapes": d.get("etapes") or [],
                                    "plan_modifie": d.get("plan_modifie") or {}, "graine": params["graine"],
                                    "suite": d.get("suite", True), "sons_seuls": d.get("sons_seuls") or [],
                                    "estimation_s": tout_en_un.estimer(d.get("etapes") or [], 1)}, projet, origine)}
    if type_ == "tout_en_un":
        plan = d.get("plan") or tout_en_un.choisir(d.get("criteres") or params.get("criteres") or {})
        plan.update(d.get("plan_modifie") or {})
        if d.get("modele"):
            plan["modele_3d"] = registre.verifier("modele3d", d["modele"])
        if not plan["criteres"].get("description"):
            raise ValueError("Tout-en-un : la description est vide (criteres.description)")
        params = {"plan": plan, "graine": params["graine"], "estimation_s": plan.get("estimation_s")}
        titre = d.get("titre") or ("Tout-en-un : " + plan["criteres"]["description"])
        return {"id": file.ajouter("tout_en_un", titre, params, projet, origine)}
    if type_ in ("image", "sol", "modele3d", "musique", "bruitage") and not str(params.get("description") or
                                                                               params.get("prompt_brut") or
                                                                               params.get("image") or "").strip():
        raise ValueError(f"{type_} : il faut une description (ou un prompt_brut, ou une image pour la 3D)")
    if type_ == "squelette" and not params.get("glb"):
        raise ValueError("squelette : il faut le chemin d'un .glb (params.glb)")
    titre = d.get("titre") or params.get("description") or params.get("glb") or type_
    if d.get("comparer"):
        groupe, ids = file.ajouter_comparaison(type_, titre, params, list(d["comparer"]), projet, origine)
        return {"comparaison": groupe, "ids": ids, "page": f"/comparaison/{groupe}"}
    return {"id": file.ajouter(type_, titre, params, projet, origine, d.get("modele"))}


def cle_resultat(t):
    """Clé de Galerie (validation) du résultat d'une demande terminée."""
    import os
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


def _erreur(e):
    raise HTTPException(status_code=400, detail=str(e))


@routeur.get("/sante")
def sante():
    _toucher()
    return {"ok": True, "en_attente": sum(1 for t in file.etat_file() if t["etat"] == "en attente"),
            "en_cours": next((t["id"] for t in file.etat_file() if t["etat"] == "en cours"), None),
            "projets": [p["id"] for p in projets.lister()]}


@routeur.get("/projets")
def liste_projets():
    _toucher()
    return [{"id": p["id"], "nom": p["nom"], "description": p.get("description", ""), "resultats": p["resultats"]}
            for p in projets.lister()]


@routeur.post("/projets")
async def nouveau_projet(req: Request):
    _toucher()
    d = await req.json()
    if not (d.get("nom") or "").strip():
        _erreur("il faut un nom")
    p = projets.creer(d["nom"].strip(), d.get("description", ""))
    return {"id": p["id"], "nom": p["nom"], "resultats": p["resultats"]}


@routeur.get("/modeles")
def modeles(type: str = ""):
    _toucher()
    m = registre.du_type(type) if type else registre.tous()
    return {k: dict(v, etiquette=registre.etiquette(k)) for k, v in m.items()}


@routeur.post("/demandes")
async def demande(req: Request):
    _toucher()
    try:
        return creer_demande(await req.json())
    except (ValueError, KeyError) as e:
        _erreur(e)


@routeur.post("/apercu")
async def apercu(req: Request):
    """Le prompt final (et le négatif) qu'une demande utiliserait, sans rien lancer."""
    _toucher()
    d = await req.json()
    try:
        params = dict(PARAMS_DEFAUT.get(d.get("type"), {}), **(d.get("params") or {}))
        for k in ("description", "format", "categorie"):
            if k in d:
                params[k] = d[k]
        pr, neg = prompt_final(d, params, projets.charger(d.get("projet") or None))
        return {"prompt": pr, "negatif": neg, "mots": len(pr.split())}
    except (ValueError, KeyError) as e:
        _erreur(e)


@routeur.post("/tout_en_un/plan")
async def plan(req: Request):
    _toucher()
    d = await req.json()
    return tout_en_un.choisir(d.get("criteres") or d)


def _element(projet, cle):
    """Élément de la Galerie (ou « jeu:<nom> » = modèle actuel du jeu, lu en lecture seule)."""
    if cle.startswith("jeu:"):
        u = galerie.actuels().get(cle[4:])
        if not u:
            raise ValueError(f"modèle du jeu inconnu : {cle[4:]}")
        return {"cle": cle, "titre": cle[4:], "glb": u, "type": "créature", "comparer": cle[4:], "anime": False}
    el = next((e for e in galerie.elements(projet) if e["cle"] == cle), None)
    if el is None or not el.get("glb"):
        raise ValueError(f"élément sans modèle 3D : {cle}")
    return el


def proposition_depuis(projet, cle):
    """Ce que le Tout-en-un garderait et ce qu'il lancerait pour un élément existant (rien n'est créé)."""
    el = _element(projet, cle)
    crit = tout_en_un.criteres_de(el)
    plan = tout_en_un.choisir(crit)
    faites = ["3d"] + (["image"] if el.get("reference") else []) + (["prompt"] if el.get("prompt") else []) + \
        (["squelette"] if el.get("anime") else [])
    manquantes = [e for e in plan["etapes"] if e not in faites]
    return {"element": {k: el.get(k) for k in ("cle", "titre", "type", "glb", "reference", "prompt", "anime")},
            "criteres": crit, "faites": faites, "a_lancer": manquantes, "toutes": list(tout_en_un.ETAPES),
            "noms": tout_en_un.NOMS_ETAPES, "plan": plan}


def lancer_depuis(projet, cle, etapes, criteres=None, origine="Claude"):
    p = projets.charger(projet or None)
    el = _element(p["id"], cle)
    if criteres:
        el = dict(el, titre=criteres.get("description") or el.get("titre"))
    glb = galerie.chemin_de(el["glb"])
    ref = galerie.chemin_de(el.get("reference") or "")
    ident, plan, faites = tout_en_un.preparer_depuis(p, el, glb, ref, el.get("prompt", ""), bool(el.get("anime")),
                                                     source=cle)
    if criteres:  # critères retouchés dans le formulaire
        import json, os
        f = os.path.join(p["resultats"], "tout_en_un", ident, "resultat.json")
        r = json.load(open(f, encoding="utf-8"))
        r["plan"]["criteres"].update({k: v for k, v in criteres.items() if v is not None})
        nouveau = tout_en_un.choisir(r["plan"]["criteres"])
        for k in ("sons", "squelette", "raison_squelette", "categorie", "hauteur"):
            if not (k == "squelette" and r["plan"].get("squelette") == "existant"):
                r["plan"][k] = nouveau[k]
        json.dump(r, open(f, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    d = creer_demande({"type": "tout_en_un", "projet": p["id"], "reprendre": ident, "etapes": list(etapes),
                       "suite": False, "origine": origine,
                       "titre": f"Tout-en-un depuis {cle} : {', '.join(etapes)}"}, origine)
    return {"ident": ident, "id": d["id"], "gardees": faites, "page": f"/tout_en_un/{ident}?projet={p['id']}"}


@routeur.get("/tout_en_un/depuis")
def get_depuis(projet: str = "", cle: str = ""):
    _toucher()
    try:
        return proposition_depuis(projet or None, cle)
    except ValueError as e:
        _erreur(e)


@routeur.post("/tout_en_un/depuis")
async def post_depuis(req: Request):
    _toucher()
    d = await req.json()
    try:
        return lancer_depuis(d.get("projet"), d["cle"], d.get("etapes") or [], d.get("criteres"), d.get("origine", "Claude"))
    except (ValueError, KeyError) as e:
        _erreur(e)


@routeur.get("/file")
def etat_file(projet: str = ""):
    _toucher()
    return file.etat_file(projet or None)


@routeur.get("/demandes/{ident}")
def une_demande(ident: str):
    _toucher()
    t = file.trouver(ident)
    if t is None:
        raise HTTPException(status_code=404, detail=f"demande {ident} introuvable")
    if t["etat"] in ("en attente", "en cours"):
        t["fin_estimee_s"] = next((x.get("fin_estimee_s") for x in file.etat_file() if x["id"] == ident), None)
    t["cle_galerie"] = cle_resultat(t)
    return t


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
async def garder(groupe: str, req: Request):
    _toucher()
    d = await req.json()
    ts = file.du_groupe(groupe)
    if not any(t["id"] == d.get("id") for t in ts):
        _erreur("cette demande ne fait pas partie de la comparaison")
    p = projets.charger(ts[0]["projet"])
    for t in ts:
        cle = cle_resultat(t)
        if not cle:
            continue
        if t["id"] == d["id"]:
            projets.valider(p, cle, "validé", f"gardé dans la comparaison {groupe} ({t.get('modele')})")
        else:
            projets.valider(p, cle, "rejeté", f"comparaison {groupe} : un autre modèle a été gardé")
    return {"ok": True}


@routeur.get("/galerie")
def api_galerie(projet: str = "", type: str = "", statut: str = "", texte: str = "", etage: str = "", outil: str = "",
                trop_lourd: bool = False):
    _toucher()
    try:
        return galerie.filtrer(galerie.elements(projet or None), type, projets.statut_normal(statut), texte, etage,
                               outil, trop_lourd)
    except ValueError as e:
        _erreur(e)


@routeur.get("/validation")
def api_validation(projet: str = "", statut: str = ""):
    _toucher()
    v = projets.validation(projets.charger(projet or None))
    statut = projets.statut_normal(statut)
    return {k: x for k, x in v.items() if not statut or x.get("statut") == statut}


@routeur.post("/validation")
async def poser_validation(req: Request):
    _toucher()
    d = await req.json()
    return projets.valider(projets.charger(d.get("projet") or None), d["cle"], d["statut"], d.get("note", ""))


@routeur.get("/prompts")
def lire_prompts(projet: str = ""):
    _toucher()
    return projets.prompts(projets.charger(projet or None))


@routeur.put("/prompts")
async def ecrire_prompts(req: Request, projet: str = ""):
    _toucher()
    return projets.ecrire_prompts(projets.charger(projet or None), await req.json())
