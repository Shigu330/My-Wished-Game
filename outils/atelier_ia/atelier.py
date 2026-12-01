"""Atelier IA — serveur ET ligne de commande.

  atelier.py                    démarre le serveur (page http://127.0.0.1:7860 + API /api)
  atelier.py serveur [--navigateur]

Ligne de commande (pour jonathan et les sessions Claude ; démarre le serveur en arrière-plan s'il ne tourne pas ;
n'utilise que la bibliothèque standard de Python, donc n'importe quel python fait l'affaire) :

  atelier.py sante
  atelier.py projets | atelier.py projet-nouveau "Mon projet"
  atelier.py modeles [--type modele3d]
  atelier.py demande <type> --description "..." [--projet ID] [--modele ID] [--comparer a,b] [--param cle=valeur]…
                           [--origine Claude] [--attendre]
      types : image, sol, modele3d, squelette, musique, bruitage, tout-en-un
      tout-en-un : --nature animal --mouvement quadrupede --taille moyen --element feu --etage 4
  atelier.py plan --nature animal --description "..."        (plan Tout-en-un proposé, rien n'est lancé)
  atelier.py demande … --apercu                              (prompt final assemblé, rien n'est lancé)
  Règle : on envoie le sujet, --categorie (creature, humain, volant, decor, objet, portrait, concept, icone…) et les
  critères (--nature, --element, --alignement, --taille, --details "yeux ambre, museau noir") ; l'Atelier assemble le
  prompt avec ses blocs. --prompt-brut est refusé, sauf avec --brut (noté dans l'historique).
  atelier.py file [--projet ID]
  atelier.py etat <id> [--attendre]
  atelier.py annuler <id>
  atelier.py lot fichier.json [--projet ID] [--attendre]     (liste de demandes, ou file_nuit.json)
  atelier.py galerie [--projet ID] [--type T] [--statut S] [--texte X]
  atelier.py validation [--projet ID] [--statut valide|rejete|a_refaire]
  atelier.py prompts [--projet ID] [--mettre fichier.json]

Sorties en JSON (une ligne lisible avec --lisible)."""
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)


# ====================================================================== client (bibliothèque standard seulement)
def _config():
    return json.load(open(os.environ.get("ATELIER_CONFIG") or os.path.join(ICI, "config.json"), encoding="utf-8"))


def _adresse():
    c = _config()
    return f"http://{c.get('hote', '127.0.0.1')}:{c.get('port', 7860)}"


def appel(methode, chemin, corps=None, delai=30):
    req = urllib.request.Request(_adresse() + chemin, method=methode,
                                 data=json.dumps(corps).encode("utf-8") if corps is not None else None,
                                 headers={"Content-Type": "application/json"})
    try:
        with urllib.request.urlopen(req, timeout=delai) as r:
            return json.loads(r.read().decode("utf-8"))
    except urllib.error.HTTPError as e:
        detail = e.read().decode("utf-8", "replace")
        try:
            detail = json.loads(detail).get("detail", detail)
        except Exception:
            pass
        raise SystemExit(f"Erreur {e.code} : {detail}")


def en_marche():
    try:
        return appel("GET", "/api/sante", delai=3).get("ok", False)
    except (SystemExit, OSError, urllib.error.URLError):
        return False


def demarrer_serveur():
    """Lance le serveur en arrière-plan (console réduite) s'il ne répond pas, et attend qu'il réponde."""
    if en_marche():
        return
    vbs = os.path.join(ICI, "lancer_atelier.vbs")
    subprocess.Popen(["wscript.exe", vbs], creationflags=0x08000000)
    for _ in range(120):
        time.sleep(1)
        if en_marche():
            return
    raise SystemExit("Le serveur de l'Atelier ne répond pas (voir lancer_atelier.bat).")


def _options(args):
    """--cle valeur / --drapeau -> dict ; le reste en positionnel. --param a=b peut se répéter."""
    opts, pos, params = {}, [], {}
    i = 0
    while i < len(args):
        a = args[i]
        if a.startswith("--"):
            cle = a[2:].replace("-", "_")
            val = args[i + 1] if i + 1 < len(args) and not args[i + 1].startswith("--") else True
            if val is not True:
                i += 1
            if cle == "param":
                k, _, v = str(val).partition("=")
                try:
                    v = json.loads(v)
                except Exception:
                    pass
                params[k] = v
            else:
                opts[cle] = val
        else:
            pos.append(a)
        i += 1
    return opts, pos, params


def attendre(ident, lisible=False):
    dernier = None
    while True:
        t = appel("GET", f"/api/demandes/{ident}")
        info = (t["etat"], t.get("etape"))
        if info != dernier:
            print(f"[{time.strftime('%H:%M:%S')}] {ident} : {t['etat']}"
                  f"{(' · ' + t['etape']) if t.get('etape') else ''}"
                  f"{(' · fin estimée dans ~' + str(t['fin_estimee_s']) + ' s') if t.get('fin_estimee_s') else ''}",
                  file=sys.stderr, flush=True)
            dernier = info
        if t["etat"] in ("fini", "échec", "annulé"):
            return t
        time.sleep(5)


def sortir(x, lisible=False):
    print(json.dumps(x, ensure_ascii=False, indent=None if not lisible else 1))


CRITERES = ("nature", "mouvement", "taille", "element", "alignement", "etage", "description", "details", "comparer_jeu")


def cli(argv):
    if not argv:
        return serveur(False)
    cmd, reste = argv[0], argv[1:]
    if cmd == "serveur":
        return serveur("--navigateur" in reste)
    o, pos, params = _options(reste)
    lisible = bool(o.pop("lisible", False))
    demarrer_serveur()
    projet = o.get("projet")
    if cmd == "sante":
        return sortir(appel("GET", "/api/sante"), lisible)
    if cmd == "projets":
        return sortir(appel("GET", "/api/projets"), lisible)
    if cmd == "projet-nouveau":
        return sortir(appel("POST", "/api/projets", {"nom": " ".join(pos), "description": o.get("description", "")}), lisible)
    if cmd == "modeles":
        return sortir(appel("GET", "/api/modeles" + (f"?type={o['type']}" if o.get("type") else "")), lisible)
    if cmd == "plan":
        return sortir(appel("POST", "/api/tout_en_un/plan", {"criteres": {k: o[k] for k in CRITERES if k in o}}), lisible)
    if cmd == "demande":
        type_ = (pos[0] if pos else o.get("type", "")).replace("-", "_")
        d = {"type": type_, "projet": projet, "modele": o.get("modele"), "origine": o.get("origine", "Claude"),
             "titre": o.get("titre")}
        if type_ == "tout_en_un":
            d["criteres"] = {k: o[k] for k in CRITERES if k in o}
            if o.get("reprendre"):
                d.update(reprendre=o["reprendre"], etapes=str(o.get("etapes", "")).split(","))
        else:
            for k in ("description", "duree", "format", "nombre", "image", "glb", "squelette", "prompt_brut", "graine",
                      "categorie"):
                if k in o:
                    params[k] = o[k]
            d["params"] = params
            crit = {k: o[k] for k in CRITERES if k in o and k != "description"}
            if crit:
                d["criteres"] = dict(crit, description=o.get("description", ""))
            if o.get("brut"):
                d["brut"] = True  # prompt brut voulu : noté dans l'historique
        if o.get("comparer"):
            d["comparer"] = str(o["comparer"]).split(",")
        if o.get("apercu"):  # rien n'est lancé : on montre le prompt final assemblé par l'Atelier
            return sortir(appel("POST", "/api/apercu", d), lisible)
        r = appel("POST", "/api/demandes", d)
        if o.get("attendre"):
            ids = r.get("ids") or [r["id"]]
            r["resultats"] = [attendre(i, lisible) for i in ids]
        return sortir(r, lisible)
    if cmd == "lot":
        lot = json.load(open(pos[0], encoding="utf-8"))
        demandes = lot.get("demandes") if isinstance(lot, dict) and "demandes" in lot else lot
        if isinstance(lot, dict) and "sujets" in lot:  # file_nuit.json : chaque sujet devient une demande
            demandes = convertir_file_nuit(lot, o.get("tout"))
        ids = []
        for d in demandes:
            d.setdefault("projet", projet)
            d.setdefault("origine", "lot")
            r = appel("POST", "/api/demandes", d)
            ids += r.get("ids") or [r["id"]]
        r = {"ids": ids, "nombre": len(ids)}
        if o.get("attendre"):
            r["resultats"] = [attendre(i, lisible) for i in ids]
        return sortir(r, lisible)
    if cmd == "file":
        return sortir(appel("GET", "/api/file" + (f"?projet={projet}" if projet else "")), lisible)
    if cmd == "etat":
        return sortir(attendre(pos[0], lisible) if o.get("attendre") else appel("GET", f"/api/demandes/{pos[0]}"), lisible)
    if cmd == "annuler":
        return sortir(appel("DELETE", f"/api/demandes/{pos[0]}"), lisible)
    if cmd == "galerie":
        from urllib.parse import urlencode
        q = urlencode({k: o[k] for k in ("projet", "type", "statut", "texte", "etage", "outil") if k in o})
        return sortir(appel("GET", "/api/galerie?" + q), lisible)
    if cmd == "validation":
        from urllib.parse import urlencode
        q = urlencode({k: o[k] for k in ("projet", "statut") if k in o})
        return sortir(appel("GET", "/api/validation?" + q), lisible)
    if cmd == "prompts":
        q = f"?projet={projet}" if projet else ""
        if o.get("mettre"):
            return sortir(appel("PUT", "/api/prompts" + q, json.load(open(o["mettre"], encoding="utf-8"))), lisible)
        return sortir(appel("GET", "/api/prompts" + q), lisible)
    raise SystemExit(__doc__)


def convertir_file_nuit(lot, tout=False):
    """Sujets de file_nuit.json -> demandes de la file unique (origine « nuit »). Seuls les sujets pas encore faits
    (d'après etat.json) sauf avec --tout."""
    etat = {}
    try:
        etat = json.load(open(os.path.join(_config_valeur("nuit"), "etat.json"), encoding="utf-8")).get("sujets", {})
    except Exception:
        pass
    out = []
    for s in lot["sujets"]:
        if not tout and etat.get(s["id"], {}).get("fini"):
            continue
        cat = s.get("categorie")
        if cat == "texture":
            out.append({"type": "sol", "origine": "nuit", "titre": s["id"], "modele": "zimage",
                        "params": {"description": s.get("description", s["id"]), "prompt_brut": s.get("prompt", ""),
                                   "graine": 7}})
        elif cat in ("concept", "portrait"):
            out.append({"type": "image", "origine": "nuit", "titre": s["id"],
                        "params": {"description": s.get("description", s["id"]), "prompt_brut": s.get("prompt", ""),
                                   "format": "paysage" if cat == "concept" else "carre", "graine": 7}})
        else:
            out.append({"type": "modele3d", "origine": "nuit", "titre": s["id"],
                        "params": {"description": s.get("description", s["id"]), "prompt_brut": s.get("prompt", ""),
                                   "squelette": s.get("squelette", ""), "hauteur": s.get("hauteur", 1.0),
                                   "comparer": s.get("actuel_nom", ""), "categorie": cat or "creature",
                                   "ident": s["id"], "graine": 7}})
    return out


def _config_valeur(cle):
    sys.path.insert(0, ICI)
    from noyau.config import C
    return C[cle]


# ====================================================================== serveur
def serveur(navigateur=False):
    import threading
    import webbrowser

    import gradio as gr
    import uvicorn
    from fastapi import FastAPI

    from noyau import file, projets
    from noyau.config import C
    from noyau.outils import IMAGES
    import travaux  # noqa: F401  (enregistre les exécuteurs dans la file)
    import web
    from web import api, interface

    from noyau import materiel
    materiel.poser_environnement()  # réglage automatique selon la VRAM, transmis aux sous-processus
    projets.initialiser()
    file.demarrer()

    def quitter():
        IMAGES.arreter()
        if os.path.exists(C["verrou_atelier"]):
            os.remove(C["verrou_atelier"])
        threading.Timer(0.5, lambda: os._exit(0)).start()
        return "Atelier fermé : la carte graphique est libre. Tu peux fermer cet onglet."

    def veille():
        """Arrêt après N minutes sans page ouverte, sans appel d'API et sans travail : la carte est libérée."""
        while True:
            time.sleep(30)
            if not file.occupee() and time.time() - api.ACTIVITE["t"] > C["veille_secondes"]:
                print("Veille : rien depuis", C["veille_secondes"], "s, arrêt.", flush=True)
                quitter()
                return

    app = FastAPI(title="Atelier IA")
    web.monter(app)
    page = interface.construire(quitter)
    app = gr.mount_gradio_app(app, page.queue(), path="/", allowed_paths=[C["nuit"], C["projets"], C["mes_images"]],
                              favicon_path=os.path.join(C["statique"], "favicon.ico"))
    if navigateur:
        threading.Timer(3.0, lambda: webbrowser.open(f"http://{C['hote']}:{C['port']}/")).start()
    threading.Thread(target=veille, daemon=True).start()
    uvicorn.run(app, host=C["hote"], port=int(C["port"]), log_level="warning")


if __name__ == "__main__":
    cli(sys.argv[1:])
