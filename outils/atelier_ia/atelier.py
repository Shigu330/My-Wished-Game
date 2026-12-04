"""Atelier IA — serveur ET ligne de commande.

  atelier.py                    démarre le serveur (page http://127.0.0.1:7860 + API /api)
  atelier.py serveur [--navigateur] [--sans-interface]

Ligne de commande (pour jonathan et les sessions Claude ; démarre le serveur en arrière-plan s'il ne tourne pas ;
n'utilise que la bibliothèque standard de Python, donc n'importe quel python fait l'affaire) :

  atelier.py sante | materiel
  atelier.py actions                                         (chaque action du site, avec sa route d'API et sa commande)
  atelier.py options                                         (les listes de choix : catégories, natures, étapes, fiche…)
  atelier.py appel METHODE /chemin [--json "{…}"]            (n'importe quelle route de l'API, telle quelle)
  atelier.py etapes SUJET [--projet p] [--suivante]          (étape par étape : où en est un sujet complet et quelle
      est l'étape suivante ; --suivante la lance. Pour commencer : demande tout-en-un … --etapes prompt,image ;
      --affiner N refait l'essai d'image N en qualité max, avec le moteur lent : un essai de plus, à garder ou non)
  atelier.py dossiers-jeu [--ajouter DOSSIER] [--retirer DOSSIER] [--remettre] [--miniatures DOSSIER]
  atelier.py modele-jeu <cle>                      fiche d'un modèle du jeu (triangles, textures, os, origine)
      (les dossiers du jeu dont la Galerie montre les modèles 3D, .glb et .gltf, là où ils sont : lecture seule,
       rien n'est copié ; --miniatures : le dossier des vignettes déjà faites, retrouvées par le nom du modèle ;
       ensuite : atelier.py galerie --type jeu)
  atelier.py trouvailles [--regler cle.actif=oui,cle.parametre=valeur] [--remettre cle]
      (solutions utiles à la génération : chacune s'allume, s'éteint et se règle ; --remettre : comme au départ)
  atelier.py glb modele.glb [--maillage-seul] [--sans-socle] [--hauteur 1.7] [--sortie autre.glb]
      (sans option : les mesures ; --maillage-seul retire squelette, animations et poids, pour refaire le squelette
       ailleurs à la vraie taille ; --sans-socle retire un socle plat sous les pieds ; l'original n'est jamais modifié)
  atelier.py garder <groupe> <id>                            (comparaison : garder ce résultat, les autres sont rejetés)
  atelier.py demarrer                                        (lance l'Atelier en arrière-plan, sans fenêtre, s'il ne tourne pas)
  atelier.py projets [--archives] | atelier.py projet-nouveau "Mon projet"
  atelier.py projet-archiver <id> [--remettre]     retire un projet des listes sans rien supprimer (ou l'y remet)
  atelier.py projet-prive <id> [--non]             projet privé : jamais nommé ni montré hors de sa propre vue
  atelier.py modeles [--type modele3d]
  atelier.py demande <type> --description "..." [--projet ID] [--modele ID] [--comparer a,b] [--param cle=valeur]…
                           [--origine Claude] [--attendre]
      types : image, sol, modele3d, squelette, musique, bruitage, tout-en-un
      squelette : --glb modele.glb --squelette quadrupede [--lacet 90] [--retourner] (sens du modèle en degrés, et
                  demi-tour si l'animal marchait à reculons)
      tout-en-un : --nature animal --mouvement quadrupede --taille moyen --element feu --etage 4
                   [--modele-image qwen_normal] [--modele-3d triposg] [--etapes prompt,image,3d] (moteurs et étapes)
                   [--triangles 40000] [--texture 2048] (finition : polygones visés et côté des textures en pixels ;
                   sans eux, le budget de la catégorie ; pour un modele3d : les mêmes options)
                   [--forcer-3d] (la 3D part même si l'image de référence est refusée par le contrôle)
                   [--dos auto|toujours|jamais] (dos du modèle 3D : repeint s'il jure avec l'avant, toujours, jamais)
                   --reprendre SUJET --etapes 3d --dos-seul --dos toujours|jamais [--sans-suite] (repeindre le dos,
                   ou remettre celui du moteur, sans refaire la forme ; sans --dos : repeint seulement s'il jure)
                   --reprendre SUJET --etapes prompt,image [--suite] : refaire ces briques ; avec --suite, aussi
                   celles qui en dépendent ; la réponse dit les briques qui seront refaites (« briques »)
  atelier.py plan --nature animal --description "..."        (plan Tout-en-un proposé, rien n'est lancé)
  atelier.py demande … --apercu                              (prompt final assemblé, rien n'est lancé)
  Règle : on envoie le sujet, --categorie (creature, humain, volant, nageur, rampant, decor, objet, portrait, concept,
  icone…) et les critères (--nature, --element, --alignement, --taille, --details "yeux ambre, museau noir") ;
  l'Atelier assemble le prompt avec ses blocs. --prompt-brut est refusé, sauf avec --brut (noté dans l'historique).
  Fiche du sujet (surtout pour un humain), une section du prompt par option : --age 24 --carrure "athletic"
  --visage "…" --cheveux "…" --tenue "…" --matieres "…" --couleurs "…" --signes "…". --apercu rend aussi « avis » :
  ce qui manque ou gêne (fiche incomplète, arme ou cape, planche à plusieurs vues, prompt trop long).
  atelier.py file [--projet ID] [--limite N | --tout]         (en cours, en attente, puis les 40 dernières terminées)
  atelier.py etat <id> [--attendre]
  atelier.py journal <id> [--suivre]                         (tout ce que la demande a fait : programmes, erreurs)
  atelier.py annuler <id>                                    (en attente ou en cours)
  atelier.py relancer <id> [--attendre]                      (demande en échec ou annulée : reprend à l'étape en panne)
  atelier.py lot fichier.json [--projet ID] [--attendre]     (liste de demandes, ou file_nuit.json ; tout ou rien)
  atelier.py lot-etat <lot> [--attendre] | atelier.py lot-annuler <lot>
  atelier.py galerie [--projet ID] [--type T] [--statut S] [--texte X] [--depuis "AAAA-MM-JJ HH:MM"] [--archives seules|tout]
      (les plus récents d'abord, sans ce qui est rangé aux archives de la Galerie)
  atelier.py validation [--projet ID] [--statut valide|rejete|a_refaire]
  atelier.py avis <cle> --statut a_refaire|rejete|a_juger [--note "..."] [--projet ID]
      (l'avis de Claude, noté sous son nom ; « valide » est réservé à jonathan : --auteur jonathan ne sert qu'à
       transmettre un oui qu'il a écrit dans la conversation, avec sa phrase en --note)
  atelier.py prompts [--projet ID] [--mettre fichier.json]
  atelier.py reglages [--controle api|local|desactive] [--prompts api|desactive]
      (contrôle par vision de chaque résultat et descriptions traduites ; crédits restants, modèle local)
  atelier.py controles [--projet ID] [--defauts]             (note et défauts de chaque élément, ou la raison)
  atelier.py controle <cle> [--projet ID]                    (regarder de nouveau un élément de la Galerie)
  atelier.py archiver-3d <inventaire.csv> [--essai] [--remettre]
      (range les modèles 3D déjà faits, d'après l'inventaire de leurs copies : un fichier n'est retiré que si sa
       copie est vérifiée ; --essai dit ce qui serait fait sans rien toucher ; --remettre remet les copies en place ;
       --lisible liste aussi les chemins des fichiers retirés ou remis)
  atelier.py archiver-galerie --avant "AAAA-MM-JJ HH:MM" [--projet ID] [--essai] [--remettre]
      (range aux archives de la Galerie tout ce qui a été fait avant cette date, quel que soit son type et son avis :
       rien n'est déplacé ni supprimé, la Galerie ne le montre plus hors du filtre « archives », et un élément refait
       revient tout seul ; --essai dit ce qui serait rangé ; --remettre fait tout ressortir ; --lisible liste les clés)
  atelier.py pause | reprendre                               (pause immédiate de la file : le travail en cours
      s'interrompt tout de suite et reprendra où il en était ; « reprendre » relance la file)
  atelier.py vider [--projet ID]                             (annule tout ce qui attend dans la file)
  atelier.py arreter [--maintenant]                          (arrêt propre : rien n'est perdu, la file reprendra)
  atelier.py redemarrer [--maintenant]                       (après une mise à jour du code de l'Atelier)

Sorties en JSON sur la sortie standard (indenté avec --lisible) ; l'avancement et les erreurs vont sur la sortie
d'erreur. Code de retour : 0 = tout va bien ; 1 = l'Atelier a refusé ou un travail attendu a échoué ; 2 = commande
mal écrite ; 3 = le serveur de l'Atelier ne répond pas."""
import json
import os
import subprocess
import sys
import time
import urllib.error
import urllib.request
from urllib.parse import urlencode

ICI = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, ICI)
FINAUX = ("fini", "échec", "annulé")


class Erreur(Exception):
    """Erreur à montrer telle quelle à l'utilisateur de la ligne de commande, avec son code de retour."""

    def __init__(self, message, code=1):
        super().__init__(message)
        self.code = code


# ====================================================================== client (bibliothèque standard seulement)
def _config():
    with open(os.environ.get("ATELIER_CONFIG") or os.path.join(ICI, "config.json"), encoding="utf-8-sig") as f:
        return json.load(f)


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
        raise Erreur(f"Erreur {e.code} : {detail}", 1)
    except (urllib.error.URLError, OSError) as e:
        raise Erreur(f"Le serveur de l'Atelier ne répond pas ({getattr(e, 'reason', e)}).", 3)


def en_marche():
    try:
        return bool(appel("GET", "/api/sante", delai=3).get("ok"))
    except Erreur:
        return False


OPTIONS_SERVEUR = []  # options du serveur en marche (« --sans-interface »), reprises quand il se relance lui-même


def demarrer_serveur():
    """Lance le serveur en arrière-plan s'il ne répond pas, et attend qu'il réponde."""
    if en_marche():
        return
    lancer_serveur_detache()
    for _ in range(180):
        time.sleep(1)
        if en_marche():
            return
    raise Erreur("Le serveur de l'Atelier n'a pas démarré. Fin de son journal de démarrage :\n"
                 + _fin_fichier(_journal_demarrage()), 3)


def _journal_demarrage():
    from noyau.config import C
    return os.path.join(C["projets"], "atelier_demarrage.log")


def _fin_fichier(chemin, lignes=25):
    try:
        with open(chemin, encoding="utf-8", errors="replace") as f:
            return "".join(f.readlines()[-lignes:]) or "(vide)"
    except OSError:
        return "(pas de journal)"


def lancer_serveur_detache():
    """Démarre « atelier.py serveur » dans un processus à part, SANS fenêtre. Ce qu'il écrit va dans
    <projets>/atelier_serveur.log (page « Journal » du site) ; ce qui casserait avant même que ce journal soit
    branché (module manquant…) se lit dans <projets>/atelier_demarrage.log, récrit à chaque lancement."""
    from noyau.config import C
    python = C.get("python_serveur") if os.path.exists(str(C.get("python_serveur"))) else sys.executable
    os.makedirs(C["projets"], exist_ok=True)
    options = {"creationflags": 0x08000000 | 0x00000200} if os.name == "nt" else {"start_new_session": True}
    with open(_journal_demarrage(), "w", encoding="utf-8") as journal:
        subprocess.Popen([python, os.path.join(ICI, "atelier.py"), "serveur"] + list(OPTIONS_SERVEUR), cwd=ICI,
                         stdout=journal, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, **options)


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


def _dire(texte):
    print(f"[{time.strftime('%H:%M:%S')}] {texte}", file=sys.stderr, flush=True)


def _ligne(t):
    return (f"{t['id']} : {t['etat']}{(' · ' + t['etape']) if t.get('etape') else ''}"
            f"{(' · fin estimée dans ~' + str(t['fin_estimee_s']) + ' s') if t.get('fin_estimee_s') else ''}")


def attendre(ids, lot=None):
    """Suit une ou plusieurs demandes jusqu'à leur fin, sans interroger en boucle : /api/suivi répond dès que la file
    change. Rend les demandes terminées, dans l'ordre demandé."""
    ids = list(ids)
    dernier, version, finis = {}, 0, {}
    while True:
        for i in ids:
            if i in finis:
                continue
            t = appel("GET", f"/api/demandes/{i}")
            info = (t["etat"], t.get("etape"))
            if info != dernier.get(i):
                _dire(_ligne(t))
                dernier[i] = info
            if t["etat"] in FINAUX:
                finis[i] = t
                for a in (t.get("controle") or {}).get("alertes", []):
                    _dire(f"{i} : ALERTE du contrôle automatique : {a}")
                if t["etat"] == "échec":
                    _dire(f"{i} : ÉCHEC : {t.get('message', '')}\n{t.get('fin_du_journal', '')}")
        if len(finis) == len(ids):
            return _avec_verdicts([finis[i] for i in ids])
        version = appel("GET", f"/api/suivi?depuis={version}&attente=25&limite=1", delai=40)["version"]


def _avec_verdicts(finis, delai=120):
    """Le contrôle par vision part APRÈS la fin d'une demande : on attend son verdict (2 minutes au plus) pour que la
    sortie de la commande porte la note et les défauts, pas seulement « contrôle en cours »."""
    attendu = lambda t: t["etat"] == "fini" and ((t.get("controle") or {}).get("vision") or {}).get("en_attente")
    limite, version, dit = time.time() + delai, 0, False
    while any(attendu(t) for t in finis) and time.time() < limite:
        if not dit:
            _dire("contrôle par vision en cours…")
            dit = True
        version = appel("GET", f"/api/suivi?depuis={version}&attente=5&limite=1", delai=20)["version"]
        finis = [appel("GET", f"/api/demandes/{t['id']}") if attendu(t) else t for t in finis]
    for t in finis:
        v = (t.get("controle") or {}).get("vision") or {}
        for a in (t.get("controle") or {}).get("alertes", []):
            if a.startswith("vision : "):
                _dire(f"{t['id']} : ALERTE du contrôle par vision : {a[9:]}")
        if v.get("en_attente"):
            _dire(f"{t['id']} : le verdict du contrôle par vision n'est pas encore arrivé (atelier.py etat {t['id']})")
    return finis


def sortir(x, lisible=False):
    print(json.dumps(x, ensure_ascii=False, indent=None if not lisible else 1))


def _code(resultats):
    """Code de retour d'une commande qui a attendu des travaux : 1 si l'un d'eux n'a pas fini normalement."""
    return 0 if all(t.get("etat") == "fini" for t in resultats) else 1


CRITERES = ("nature", "mouvement", "taille", "element", "alignement", "etage", "description", "details", "comparer_jeu",
            # la fiche du sujet (travaux/tout_en_un.py, FICHE) : une section du prompt par option
            "age", "carrure", "visage", "cheveux", "tenue", "matieres", "couleurs", "signes")


def _lire_json(chemin):
    try:
        with open(chemin, encoding="utf-8-sig") as f:
            return json.load(f)
    except OSError as e:
        raise Erreur(f"fichier illisible : {chemin} ({e.strerror})", 2)
    except ValueError as e:
        raise Erreur(f"{chemin} n'est pas du JSON valide : {e}", 2)


def _un(pos, quoi):
    if not pos:
        raise Erreur(f"il manque {quoi}\n\n{__doc__}", 2)
    return pos[0]


COMMANDES = ("dossiers-jeu", "modele-jeu", "projet-archiver", "projet-prive", "etapes", "trouvailles", "glb", "actions", "options", "appel", "garder", "sante", "demarrer", "materiel", "projets", "projet-nouveau", "modeles", "plan", "demande", "lot",
             "lot-etat", "lot-annuler", "file", "etat", "journal", "annuler", "relancer", "galerie", "validation", "avis",
             "prompts", "reglages", "controles", "controle", "archiver-3d", "archiver-galerie", "pause", "reprendre", "vider",
             "arreter", "redemarrer")


def cli(argv):
    """Exécute une commande et rend son code de retour."""
    if not argv:
        return serveur(False)
    cmd, reste = argv[0], argv[1:]
    if cmd == "serveur":
        OPTIONS_SERVEUR[:] = [x for x in reste if x == "--sans-interface"]
        return serveur("--navigateur" in reste, "--sans-interface" not in reste)
    if cmd in ("-h", "--help", "aide"):
        print(__doc__)
        return 0
    if cmd not in COMMANDES:  # avant de démarrer quoi que ce soit : une faute de frappe ne lance pas l'Atelier
        raise Erreur(f"commande inconnue : {cmd}\n\n{__doc__}", 2)
    o, pos, params = _options(reste)
    lisible = bool(o.pop("lisible", False))
    if cmd in ("arreter", "redemarrer") and not en_marche():
        if cmd == "redemarrer":
            demarrer_serveur()
        sortir({"arret": "l'Atelier était déjà arrêté", "redemarre": cmd == "redemarrer"}, lisible)
        return 0
    demarrer_serveur()
    projet = o.get("projet")
    q_projet = "?" + urlencode({"projet": projet}) if projet else ""
    if cmd in ("sante", "demarrer"):  # « demarrer » : lance l'Atelier en arrière-plan s'il ne tourne pas (fait ci-dessus)
        return sortir(appel("GET", "/api/sante"), lisible)
    if cmd in ("actions", "options"):  # le catalogue des actions, les listes de choix
        return sortir(appel("GET", "/api/" + cmd), lisible)
    if cmd == "etapes":  # étape par étape : l'état du sujet ; --suivante lance la prochaine étape
        sujet = _un(pos, "le nom du sujet")
        etat = appel("GET", "/api/tout_en_un/etapes?" + urlencode(
            {"sujet": sujet, "projet": o["projet"] if isinstance(o.get("projet"), str) else ""}))
        if o.get("image"):  # reprendre un essai d'image (même refusé par le contrôle) comme image de référence
            etat = appel("POST", "/api/tout_en_un/image", {"sujet": sujet, "essai": o["image"],
                                                           "projet": o["projet"] if isinstance(o.get("projet"), str) else ""})
        if o.get("affiner"):  # refaire un essai d'image en qualité max (moteur lent) : un essai de plus dans la file
            return sortir(appel("POST", "/api/tout_en_un/affiner", {
                "sujet": sujet, "essai": o["affiner"], "projet": o["projet"] if isinstance(o.get("projet"), str) else ""}),
                lisible)
        if isinstance(o.get("taille"), str):  # changer la taille d'un sujet commencé (hauteur et squelette suivent)
            etat = appel("POST", "/api/tout_en_un/taille", {"sujet": sujet, "taille": o["taille"],
                                                            "projet": o["projet"] if isinstance(o.get("projet"), str) else ""})
        if not o.get("suivante"):
            return sortir(etat, lisible)
        if not etat.get("suivante"):
            raise Erreur(f"{sujet} : toutes les étapes sont faites", 1)
        return sortir(dict(appel("POST", "/api/demandes", etat["demande"]), etape=etat["suivante"]), lisible)
    if cmd == "dossiers-jeu":
        if o.get("remettre"):
            return sortir(appel("PUT", "/api/galerie/dossiers", {"dossiers": None}), lisible)
        if isinstance(o.get("ajouter"), str) or isinstance(o.get("retirer"), str):
            liste = [d["chemin"] for d in appel("GET", "/api/galerie/dossiers")["dossiers"]]
            if isinstance(o.get("retirer"), str):
                voulu = os.path.normcase(os.path.abspath(o["retirer"]))
                liste = [d for d in liste if os.path.normcase(os.path.abspath(d)) != voulu]
            if isinstance(o.get("ajouter"), str):
                liste.append(os.path.abspath(o["ajouter"]))
            return sortir(appel("PUT", "/api/galerie/dossiers", {"dossiers": liste}), lisible)
        if "miniatures" in o:  # --miniatures DOSSIER (plusieurs : séparés par « ; ») ; --miniatures seul : plus aucun
            voulu = [os.path.abspath(x) for x in str(o["miniatures"]).split(";") if x.strip()] if isinstance(o["miniatures"], str) else []
            return sortir(appel("PUT", "/api/galerie/dossiers", {"miniatures": voulu}), lisible)
        return sortir(appel("GET", "/api/galerie/dossiers"), lisible)
    if cmd == "trouvailles":  # --regler cle.actif=oui|non, --regler cle.parametre=valeur (répétable par des virgules)
        if o.get("regler"):
            voulu = {}
            for morceau in str(o["regler"]).split(","):
                chemin, _, v = morceau.partition("=")
                cle, _, champ = chemin.strip().partition(".")
                if not cle or not champ or not _:
                    raise Erreur("trouvailles --regler : cle.actif=oui ou cle.parametre=valeur", 2)
                if champ == "actif":
                    voulu.setdefault(cle, {})["actif"] = v.strip()
                else:
                    voulu.setdefault(cle, {}).setdefault("parametres", {})[champ] = v.strip()
            return sortir(appel("PUT", "/api/trouvailles", voulu), lisible)
        if o.get("remettre"):
            return sortir(appel("PUT", "/api/trouvailles", {str(o["remettre"]): None}), lisible)
        return sortir(appel("GET", "/api/trouvailles"), lisible)
    if cmd == "glb":  # mesures seules, ou --maillage-seul, --sans-socle, --hauteur 1.7 [--sortie fichier.glb]
        fichier = os.path.abspath(_un(pos, "le fichier .glb"))
        return sortir(appel("POST", "/api/outils/glb", {
            "glb": fichier, "sortie": os.path.abspath(o["sortie"]) if isinstance(o.get("sortie"), str) else "",
            "maillage_seul": bool(o.get("maillage_seul")), "sans_socle": bool(o.get("sans_socle")),
            "hauteur_m": o.get("hauteur") if isinstance(o.get("hauteur"), str) else 0}, delai=300), lisible)
    if cmd == "appel":  # n'importe quelle route : atelier.py appel POST /api/pause --json "{\"pause\": true}"
        if len(pos) < 2 or pos[0].upper() not in ("GET", "POST", "PUT", "DELETE"):
            raise Erreur("appel : il manque la méthode (GET, POST, PUT, DELETE) et le chemin (/api/…)", 2)
        try:
            corps = json.loads(o["json"]) if isinstance(o.get("json"), str) else None
        except ValueError:
            raise Erreur("appel : --json doit être du JSON", 2)
        return sortir(appel(pos[0].upper(), pos[1], corps if corps is not None or pos[0].upper() == "GET" else {}), lisible)
    if cmd == "garder":  # comparaison : garder ce résultat (validé au nom de jonathan s'il l'a écrit : --auteur jonathan)
        if len(pos) < 2:
            raise Erreur("garder : il manque le groupe de la comparaison et le numéro de la demande à garder", 2)
        return sortir(appel("POST", f"/api/comparaisons/{pos[0]}/garder", {"id": pos[1], "auteur": o.get("auteur")}), lisible)
    if cmd == "materiel":
        return sortir(appel("GET", "/api/materiel"), lisible)
    if cmd == "modele-jeu":
        from urllib.parse import quote
        if not pos:
            sys.exit("usage : atelier.py modele-jeu <cle>   (clé « jeu:<rang>/<chemin> », voir : atelier.py galerie --type jeu)")
        return sortir(appel("GET", "/api/galerie/modele_jeu?cle=" + quote(pos[0])), lisible)
    if cmd == "projets":
        return sortir(appel("GET", "/api/projets" + ("?archives=1" if o.get("archives") else "")), lisible)
    if cmd == "projet-prive":
        pos = pos + [v for v in (o.get("non"),) if isinstance(v, str)]
        if not pos:
            sys.exit("usage : atelier.py projet-prive <id> [--non]   (privé : jamais nommé hors de sa propre vue)")
        return sortir(appel("POST", f"/api/projets/{pos[0]}/prive", {"prive": not o.get("non")}), lisible)
    if cmd == "projet-archiver":
        pos = pos + [v for v in (o.get("remettre"),) if isinstance(v, str)]
        if not pos:
            sys.exit("usage : atelier.py projet-archiver <id> [--remettre]   (identifiants : atelier.py projets --archives)")
        return sortir(appel("POST", f"/api/projets/{pos[0]}/archiver", {"remettre": bool(o.get("remettre"))}), lisible)
    if cmd == "projet-nouveau":
        return sortir(appel("POST", "/api/projets", {"nom": " ".join(pos), "description": o.get("description", "")}), lisible)
    if cmd == "modeles":
        return sortir(appel("GET", "/api/modeles" + (f"?type={o['type']}" if o.get("type") else "")), lisible)
    if cmd == "plan":
        return sortir(appel("POST", "/api/tout_en_un/plan", {"criteres": {k: o[k] for k in CRITERES if k in o}}), lisible)
    if cmd == "demande":
        type_ = str(pos[0] if pos else o.get("type", "")).replace("-", "_")
        d = {"type": type_, "projet": projet, "modele": o.get("modele"), "origine": o.get("origine", "Claude"),
             "titre": o.get("titre")}
        if type_ == "tout_en_un":
            d["criteres"] = {k: o[k] for k in CRITERES if k in o}
            if params:
                d["params"] = params
            if o.get("reprendre"):
                d.update(reprendre=o["reprendre"], etapes=[e for e in str(o.get("etapes", "")).split(",") if e])
            # Moteurs et étapes d'un sujet neuf (ce que le Studio règle) : ils vont dans plan_modifie.
            pm = {k: o[k] for k in ("modele_image", "modele_3d", "modele_squelette", "modele_son", "modele_icone")
                  if o.get(k)}  # avec --reprendre aussi : le moteur se choisit à chaque étape
            if o.get("etapes") and not o.get("reprendre"):
                pm["etapes"] = [e for e in str(o["etapes"]).split(",") if e]
            if pm:
                d["plan_modifie"] = pm
            for k in ("triangles", "texture"):  # polygones visés et taille de texture de la finition
                if k in o:
                    d[k] = o[k]
            if o.get("forcer_3d"):  # la 3D part même sur une image de référence refusée par le contrôle
                d["forcer_3d"] = True
            if o.get("dos"):  # dos du modèle 3D : auto (repeint s'il jure avec l'avant), toujours, jamais
                d["dos"] = o["dos"]
            if o.get("dos_seul"):  # avec --reprendre … --etapes 3d : la forme est gardée, seul le dos est repris
                d["dos_seul"] = True
            if o.get("sans_suite"):  # avec --reprendre : la brique seule, sans celles bâties dessus
                d["suite"] = False
            if o.get("suite"):  # avec --reprendre : aussi les briques bâties dessus (sans lui, la brique seule)
                d["suite"] = True
        else:
            for k in ("description", "duree", "format", "nombre", "image", "glb", "squelette", "prompt_brut", "graine",
                      "categorie", "dos", "lacet", "triangles", "texture"):
                if k in o:
                    params[k] = o[k]
            if o.get("retourner"):  # squelette : demi-tour (l'animal marchait à reculons)
                params["retourner"] = True
            d["params"] = params
            crit = {k: o[k] for k in CRITERES if k in o and k != "description"}
            if crit:
                d["criteres"] = dict(crit, description=o.get("description", ""))
            if o.get("brut"):
                d["brut"] = True  # prompt brut voulu : noté dans l'historique
        if o.get("forcer_prompt"):  # passer outre un refus des trouvailles (planche, arme ou cape d'un humain)
            d["forcer_prompt"] = True
        if o.get("comparer"):
            d["comparer"] = str(o["comparer"]).split(",")
        if o.get("apercu"):  # rien n'est lancé : on montre le prompt final assemblé par l'Atelier
            return sortir(appel("POST", "/api/apercu", d), lisible)
        r = appel("POST", "/api/demandes", d)
        if o.get("attendre"):
            r["resultats"] = attendre(r.get("ids") or [r["id"]])
            sortir(r, lisible)
            return _code(r["resultats"])
        return sortir(r, lisible)
    if cmd == "lot":
        lot = _lire_json(_un(pos, "le fichier du lot"))
        demandes = lot.get("demandes") if isinstance(lot, dict) and "demandes" in lot else lot
        if isinstance(lot, dict) and "sujets" in lot:  # file_nuit.json : chaque sujet devient une demande
            demandes = convertir_file_nuit(lot, o.get("tout"))
        if not isinstance(demandes, list) or not demandes:
            raise Erreur("le lot ne contient aucune demande (liste JSON, ou {\"demandes\": […]})", 2)
        r = appel("POST", "/api/lots", {"demandes": demandes, "projet": projet, "origine": o.get("origine", "lot")},
                  delai=120)
        _dire(f"lot {r['lot']} : {r['nombre']} demande(s) dans la file")
        if o.get("attendre"):
            attendre(r["ids"])
            r = appel("GET", f"/api/lots/{r['lot']}")
            sortir(r, lisible)
            return 0 if r["reussis"] == r["nombre"] else 1
        return sortir(r, lisible)
    if cmd == "lot-etat":
        lot = _un(pos, "l'identifiant du lot")
        r = appel("GET", f"/api/lots/{lot}")
        if o.get("attendre") and not r["termine"]:
            attendre([t["id"] for t in r["demandes"] if t["etat"] not in FINAUX])
            r = appel("GET", f"/api/lots/{lot}")
        sortir(r, lisible)
        return 0 if not r["termine"] or r["reussis"] == r["nombre"] else 1
    if cmd == "lot-annuler":
        return sortir(appel("DELETE", f"/api/lots/{_un(pos, 'le lot')}"), lisible)
    if cmd == "file":  # en cours, en attente, puis les dernières terminées (40 par défaut ; --tout : jusqu'à 500)
        q = urlencode(dict({k: o[k] for k in ("projet",) if k in o},
                           **({"limite": 500 if o.get("tout") else o["limite"]} if o.get("tout") or o.get("limite") else {})))
        return sortir(appel("GET", "/api/file" + ("?" + q if q else "")), lisible)
    if cmd == "etat":
        ident = _un(pos, "le numéro de la demande")
        if o.get("attendre"):
            t = attendre([ident])[0]
            sortir(t, lisible)
            return _code([t])
        return sortir(appel("GET", f"/api/demandes/{ident}"), lisible)
    if cmd == "journal":
        ident = _un(pos, "le numéro de la demande")
        suite = 0
        while True:
            r = appel("GET", f"/api/demandes/{ident}/journal?depuis={suite}")
            sys.stdout.write(r["texte"])
            sys.stdout.flush()
            suite = r["suite"]
            if not o.get("suivre") or (not r["texte"] and appel("GET", f"/api/demandes/{ident}")["etat"] in FINAUX):
                return 0
            if not r["texte"]:
                time.sleep(2)
    if cmd == "annuler":
        return sortir(appel("DELETE", f"/api/demandes/{_un(pos, 'le numéro de la demande')}"), lisible)
    if cmd == "relancer":
        ident = _un(pos, "le numéro de la demande")
        r = appel("POST", f"/api/demandes/{ident}/relancer")
        if not o.get("attendre"):
            return sortir(r, lisible)
        t = attendre([ident])[0]
        sortir(t, lisible)
        return _code([t])
    if cmd == "galerie":
        q = urlencode({k: o[k] for k in ("projet", "type", "statut", "texte", "etage", "outil", "archives", "depuis")
                       if k in o})
        return sortir(appel("GET", "/api/galerie?" + q), lisible)
    if cmd == "archiver-galerie":
        bilan = appel("POST", "/api/archives/galerie", {"projet": o.get("projet"), "avant": o.get("avant"),
                                                        "essai": bool(o.get("essai")),
                                                        "remettre": bool(o.get("remettre"))}, delai=600)
        if not lisible:  # la liste des clés (des centaines) seulement avec --lisible
            bilan.pop("cles", None)
        return sortir(bilan, lisible)
    if cmd in ("pause", "reprendre"):
        return sortir(appel("POST", "/api/pause", {"pause": cmd == "pause"}), lisible)
    if cmd == "vider":
        return sortir(appel("POST", "/api/file/vider", {"projet": projet}), lisible)
    if cmd == "validation":
        q = urlencode({k: o[k] for k in ("projet", "statut") if k in o})
        return sortir(appel("GET", "/api/validation?" + q), lisible)
    if cmd == "avis":  # l'avis de Claude sur un résultat (« à refaire », « rejeté ») ; valider reste à jonathan
        if not o.get("statut"):
            raise Erreur("Il manque --statut (a_refaire, rejete, a_juger ; valide : seulement avec --auteur jonathan).", 2)
        corps = {"projet": o.get("projet"), "cle": _un(pos, "la clé de Galerie (colonne « cle » de « atelier.py galerie »)"),
                 "statut": o["statut"], "note": o.get("note", ""), "auteur": o.get("auteur", "Claude")}
        return sortir(appel("POST", "/api/validation", corps), lisible)
    if cmd == "prompts":
        if o.get("mettre"):
            return sortir(appel("PUT", "/api/prompts" + q_projet, _lire_json(o["mettre"])), lisible)
        if o.get("retard"):  # ce qui sépare les prompts du projet de l'exemple livré avec l'Atelier
            return sortir(appel("GET", "/api/prompts/retard" + q_projet), lisible)
        return sortir(appel("GET", "/api/prompts" + q_projet), lisible)
    if cmd == "reglages":
        voulu = {k: o[k] for k in ("controle", "prompts") if k in o}
        if voulu:
            return sortir(appel("PUT", "/api/reglages", dict(voulu, auteur=o.get("auteur", "Claude"))), lisible)
        return sortir(appel("GET", "/api/reglages"), lisible)
    if cmd == "controles":
        q = urlencode(dict({k: o[k] for k in ("projet",) if k in o}, **({"defauts": 1} if o.get("defauts") else {})))
        return sortir(appel("GET", "/api/controles?" + q), lisible)
    if cmd == "controle":
        cle = _un(pos, "la clé de Galerie (colonne « cle » de « atelier.py galerie »)")
        return sortir(appel("POST", "/api/controles", {"projet": o.get("projet"), "cle": cle}, delai=180), lisible)
    if cmd == "archiver-3d":
        # « --essai inventaire.csv » : le fichier a été pris pour la valeur de l'option, on le reprend
        pos = pos + [v for v in (o.get("essai"), o.get("remettre")) if isinstance(v, str)]
        inventaire = os.path.abspath(_un(pos, "le fichier inventaire.csv des copies"))
        bilan = appel("POST", "/api/archives/3d", {"inventaire": inventaire, "essai": bool(o.get("essai")),
                                                   "remettre": bool(o.get("remettre"))}, delai=3600)
        if not lisible:  # la liste des chemins (des centaines) seulement avec --lisible ; elle est aussi dans la trace
            bilan.pop("fichiers", None)
        sortir(bilan, lisible)
        return 1 if bilan.get("refus") else 0
    if cmd in ("arreter", "redemarrer"):
        r = appel("POST", "/api/arret", {"mode": "maintenant" if o.get("maintenant") else "apres",
                                         "redemarrer": cmd == "redemarrer"})
        _dire("arrêt demandé" + (" : les travaux commencés finissent d'abord" if r["arret"] == "apres" and r["en_cours"]
                                 else ""))
        if o.get("attendre") or cmd == "redemarrer":
            vu_arrete = False
            for _ in range(int(o.get("delai", 3600))):
                time.sleep(1)
                marche = en_marche()
                vu_arrete |= not marche
                if cmd == "arreter" and not marche:
                    break
                if cmd == "redemarrer" and vu_arrete and marche:
                    r["redemarre"] = True
                    break
            else:
                raise Erreur("l'Atelier ne s'est pas arrêté dans le délai (un travail long est peut-être en cours)", 1)
        return sortir(r, lisible)
    raise Erreur(f"commande inconnue : {cmd}\n\n{__doc__}", 2)


def convertir_file_nuit(lot, tout=False):
    """Sujets de file_nuit.json -> demandes de la file unique (origine « nuit »). Seuls les sujets pas encore faits
    (d'après etat.json) sauf avec --tout."""
    etat = {}
    try:
        with open(os.path.join(_config_valeur("nuit"), "etat.json"), encoding="utf-8-sig") as f:
            etat = json.load(f).get("sujets", {})
    except Exception:
        pass
    out = []
    for s in lot["sujets"]:
        if not tout and etat.get(s["id"], {}).get("fini"):
            continue
        cat = s.get("categorie")
        # Les sujets de la file de nuit portent leur prompt complet, écrit et validé à l'époque : prompt brut voulu.
        if cat == "texture":
            out.append({"type": "sol", "origine": "nuit", "titre": s["id"], "modele": "qwen_precis", "brut": True,
                        "params": {"description": s.get("description", s["id"]), "prompt_brut": s.get("prompt", ""),
                                   "graine": 7}})
        elif cat in ("concept", "portrait"):
            out.append({"type": "image", "origine": "nuit", "titre": s["id"], "brut": True,
                        "params": {"description": s.get("description", s["id"]), "prompt_brut": s.get("prompt", ""),
                                   "format": "paysage" if cat == "concept" else "carre", "graine": 7}})
        else:
            out.append({"type": "modele3d", "origine": "nuit", "titre": s["id"], "brut": True,
                        "params": {"description": s.get("description", s["id"]), "prompt_brut": s.get("prompt", ""),
                                   "squelette": s.get("squelette", ""), "hauteur": s.get("hauteur", 1.0),
                                   "comparer": s.get("actuel_nom", ""), "categorie": cat or "creature",
                                   "ident": s["id"], "graine": 7}})
    return out


def _config_valeur(cle):
    from noyau.config import C
    return C[cle]


# ====================================================================== serveur
def creer_application(avec_interface=True):
    """L'application web de l'Atelier (API, pages, et l'interface Gradio si `avec_interface`). Ne démarre rien :
    les tests l'utilisent telle quelle, sans Gradio."""
    from fastapi import FastAPI

    import travaux  # noqa: F401  (enregistre les exécuteurs dans la file)
    import web
    from noyau import file
    from noyau.config import C

    app = FastAPI(title="Atelier IA")
    # « / » mène à l'accueil de la nouvelle interface ; l'ancienne (Gradio, avec ses onglets) reste entière sous /ancien.
    web.monter(app, accueil="/accueil", ancienne=avec_interface)
    if avec_interface:
        import gradio as gr
        from web import interface

        def quitter_depuis_la_page():
            file.demander_arret("maintenant")
            return ("L'Atelier se ferme : les travaux en cours sont rendus à la file (ils reprendront au prochain "
                    "démarrage) et la carte graphique est libérée. Tu peux fermer cet onglet.")
        page = interface.construire(quitter_depuis_la_page)
        app = gr.mount_gradio_app(app, page.queue(), path="/ancien", allowed_paths=[C["nuit"], C["projets"], C["mes_images"]],
                                  favicon_path=os.path.join(C["statique"], "favicon.ico"))
    return app


def _prendre_port(hote, port, delai=90):
    """Prend le port d'écoute AVANT de toucher à la file : si un autre Atelier tourne déjà, celui-ci s'arrête sans
    avoir rien modifié (sinon il remettrait « en attente » les travaux que l'autre est en train de faire).
    Après un redémarrage, l'ancien serveur peut tenir le port encore un instant : on attend qu'il le rende."""
    import socket
    limite = time.time() + delai
    while True:
        s = socket.socket(socket.AF_INET6 if ":" in str(hote) else socket.AF_INET, socket.SOCK_STREAM)
        if os.name == "nt":  # Windows : interdit à un deuxième programme de se mettre sur le même port
            s.setsockopt(socket.SOL_SOCKET, socket.SO_EXCLUSIVEADDRUSE, 1)
        else:
            s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
        try:
            s.bind((hote, int(port)))
            s.set_inheritable(False)  # les programmes lancés par l'Atelier (Blender, moteurs) n'en héritent pas
            return s
        except OSError:
            s.close()
        try:  # le port est pris : par un Atelier en marche (on s'arrête) ou par un Atelier qui s'éteint (on attend)
            autre = appel("GET", "/api/sante", delai=3)
        except Erreur:
            autre = None
        if autre and not autre.get("arret"):
            raise SystemExit(f"Un Atelier tourne déjà sur le port {port} : celui-ci s'arrête sans rien toucher. "
                             f"Ouvre http://{hote}:{port}/ ou arrête l'autre avec « atelier.py arreter ».")
        if time.time() > limite:
            raise SystemExit(f"Le port {port} est pris depuis {delai} s par un autre programme : l'Atelier ne démarre pas.")
        time.sleep(1)


class _PageFermee:
    """Filtre du journal « asyncio » : sous Windows, une page qu'on ferme pendant un échange laisse une trace
    « ConnectionResetError [WinError 10054] » (ou ConnectionAbortedError) sans aucun effet. Elle salissait le journal
    du serveur et faisait croire à une panne. Toute autre erreur passe."""

    def filter(self, record):
        erreur = record.exc_info[1] if record.exc_info else None
        return not isinstance(erreur, (ConnectionResetError, ConnectionAbortedError, BrokenPipeError))


def _taire_les_pages_fermees():
    import logging
    journal_asyncio = logging.getLogger("asyncio")
    if not any(isinstance(f, _PageFermee) for f in journal_asyncio.filters):
        journal_asyncio.addFilter(_PageFermee())


def serveur(navigateur=False, avec_interface=True):
    if os.environ.get("ATELIER_SANS_INTERFACE"):  # tests et essais : l'API et les pages, sans les onglets Gradio
        avec_interface = False
    import threading
    import webbrowser

    import uvicorn

    from noyau import file, journal, materiel, projets, vision
    from noyau.config import C
    from noyau.outils import IMAGES
    from web import api

    prise = _prendre_port(C["hote"], C["port"])  # un seul Atelier à la fois : avant toute écriture
    # Réglages que posait lancer_atelier.bat : ils valent maintenant quel que soit le lancement (icône, CLI, console).
    for cle, valeur in (("HF_HUB_DISABLE_SYMLINKS_WARNING", "1"), ("HF_HUB_DISABLE_PROGRESS_BARS", "1"),
                        ("HF_HUB_OFFLINE", "1"), ("GRADIO_ANALYTICS_ENABLED", "False")):
        os.environ.setdefault(cle, valeur)
    journal.brancher_serveur()  # tout ce que le serveur écrit va aussi dans son journal, lisible depuis le site
    _taire_les_pages_fermees()
    materiel.poser_environnement()  # réglage automatique selon la VRAM, transmis aux sous-processus
    projets.initialiser()
    app = creer_application(avec_interface)

    def quitter(redemarrer=False):
        """Appelé par la file une fois arrêtée proprement : plus aucun travail ne tourne."""
        if not vision.attendre_fin(45):  # les contrôles par vision partis finissent ; sinon ils reprendront
            print("Arrêt : un contrôle par vision n'a pas fini, il reprendra au prochain démarrage.", flush=True)
        IMAGES.arreter()
        try:
            if os.path.exists(C["verrou_atelier"]):
                os.remove(C["verrou_atelier"])
        except OSError:
            pass
        if redemarrer:
            print("Redémarrage de l'Atelier…", flush=True)
            lancer_serveur_detache()
        threading.Timer(0.5, lambda: os._exit(0)).start()

    def veille():
        """Arrêt après N minutes sans page ouverte, sans appel d'API et sans travail : la carte est libérée."""
        while True:
            time.sleep(30)
            if not file.occupee() and not vision.en_attente() and time.time() - api.ACTIVITE["t"] > C["veille_secondes"]:
                print("Veille : rien depuis", C["veille_secondes"], "s, arrêt.", flush=True)
                file.demander_arret("apres")
                return

    file.definir_quitter(quitter)
    file.demarrer()
    if navigateur:
        threading.Timer(3.0, lambda: webbrowser.open(f"http://{C['hote']}:{C['port']}/accueil")).start()
    threading.Thread(target=veille, daemon=True).start()
    try:
        uvicorn.Server(uvicorn.Config(app, log_level="warning")).run(sockets=[prise])
    finally:
        file.arret_immediat()  # Ctrl+C ou fin du serveur : programmes arrêtés, file enregistrée, rien de perdu
    return 0


def main(argv=None):
    for flux in (sys.stdout, sys.stderr):  # console Windows ou redirection : toujours de l'UTF-8, jamais de plantage
        try:
            flux.reconfigure(encoding="utf-8", errors="replace")
        except (AttributeError, ValueError):
            pass
    try:
        return cli(sys.argv[1:] if argv is None else argv) or 0
    except Erreur as e:
        print(str(e), file=sys.stderr)
        return e.code
    except KeyboardInterrupt:
        return 130


if __name__ == "__main__":
    sys.exit(main())
