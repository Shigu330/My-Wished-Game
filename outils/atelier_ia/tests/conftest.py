"""Tests automatiques de l'Atelier IA, en MODE SIMULATION : aucun modèle d'IA, pas de carte graphique, pas de
Blender. Tout le reste est le vrai code (file, projets, prompts, API, pages, ligne de commande).

    pip install -r outils/atelier_ia/tests/requirements.txt
    python -m pytest outils/atelier_ia/tests -q

Deux façons de tester :
- « en direct » : les modules du noyau importés dans le processus des tests (écritures sûres, contrôle…) ;
- « de bout en bout » : un VRAI serveur de l'Atelier lancé à part (atelier.py serveur --sans-interface), auquel les
  tests parlent par l'API et par la ligne de commande, comme le font la page et les sessions Claude.
Chaque serveur a son dossier temporaire : rien n'est écrit dans le dépôt ni dans C:\\MyGame."""
import json
import os
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request

import pytest

ATELIER = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DEPOT = os.path.dirname(os.path.dirname(ATELIER))
FINAUX = ("fini", "échec", "annulé")


def port_libre():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def ecrire_config(dossier, port, **plus):
    """config.json d'essai, écrit comme celui du PC (chemins à la façon de Windows, ${clé})."""
    c = {"base": dossier, "local": "${base}\\local", "nuit": "${base}\\nuit_3d", "projets": "${base}\\projets",
         "mes_images": "${base}\\Mes images IA", "rig": "${base}\\rig", "blender": "blender-absent",
         "python_outils": sys.executable, "python_serveur": sys.executable,
         "jeton_hf_fichier": "${base}\\hf_token.txt", "jeu_galerie": "${nuit}\\jeu_galerie", "depot_jeu": DEPOT,
         "navigateur": "", "hote": "127.0.0.1", "port": port,
         # Pas de mise en veille pendant les essais : l'Atelier d'essai de la séance reste sans visite pendant les
         # tests avec Blender (plus de 10 minutes), et à 600 s il s'arrêtait avant les tests suivants.
         "veille_secondes": 86400,
         "verrou_atelier": "${local}\\outil_images\\generation_en_cours.lock",
         "verrou_nuit": "${base}\\generation_en_cours.lock", "projet_defaut": "pacte_de_cendre", "simulation": True,
         # Le contrôle par vision local attend 20 s de file calme sur le PC (P-119) ; les essais n'attendent pas.
         "vision_file_vide_s": 0,
         # Les modèles 3D du jeu dans la Galerie (noyau/dossiers_jeu.py) : aucun dossier au départ pendant les
         # essais, sinon les vrais modèles du dépôt se mêlent aux résultats que les tests comptent.
         "dossiers_jeu": []}
    c.update(plus)
    f = os.path.join(dossier, "config.json")
    with open(f, "w", encoding="utf-8") as fic:
        json.dump(c, fic, indent=1)
    return f


# Les modules du noyau lisent la configuration à l'import : elle est posée ici, avant tout import de test.
_DIRECT = tempfile.mkdtemp(prefix="atelier_direct_")
os.environ["ATELIER_CONFIG"] = ecrire_config(_DIRECT, port_libre())
os.environ["ATELIER_SIMULATION"] = "1"
os.environ.setdefault("ATELIER_SIMULATION_DELAI", "0.02")
sys.path.insert(0, ATELIER)


class Refus(Exception):
    """L'API a répondu par une erreur : code HTTP et explication."""

    def __init__(self, code, detail):
        super().__init__(f"{code} : {detail}")
        self.code, self.detail = code, detail


class Serveur:
    """Un Atelier complet dans un processus à part, sur son dossier et son port."""

    def __init__(self, dossier, delai="0.02", **config):
        self.dossier, self.port = dossier, port_libre()
        self.config = ecrire_config(dossier, self.port, **config)
        self.env = dict(os.environ, ATELIER_CONFIG=self.config, ATELIER_SIMULATION="1", ATELIER_SANS_INTERFACE="1",
                        ATELIER_SIMULATION_DELAI=str(delai), PYTHONIOENCODING="utf-8")
        self.proc = None
        self.projets = os.path.join(dossier, "projets")
        self.nuit = os.path.join(dossier, "nuit_3d")

    # ------------------------------------------------------------ vie du serveur
    def demarrer(self):
        journal = open(os.path.join(self.dossier, "serveur.log"), "a", encoding="utf-8")
        self.proc = subprocess.Popen([sys.executable, os.path.join(ATELIER, "atelier.py"), "serveur", "--sans-interface"],
                                     cwd=ATELIER, env=self.env, stdout=journal, stderr=subprocess.STDOUT)
        limite = time.time() + 40
        while time.time() < limite:
            if self.proc.poll() is not None:
                break
            try:
                if self.appel("GET", "/api/sante", delai=2)["ok"]:
                    return self
            except (Refus, OSError):
                time.sleep(0.2)
        raise RuntimeError("le serveur d'essai n'a pas démarré :\n" + self.journal_serveur())

    def journal_serveur(self):
        try:
            with open(os.path.join(self.dossier, "serveur.log"), encoding="utf-8", errors="replace") as f:
                return f.read()[-4000:]
        except OSError:
            return ""

    def tuer(self):
        """Arrêt brutal, comme une coupure de courant ou un plantage : rien n'est enregistré à la sortie."""
        if self.proc and self.proc.poll() is None:
            self.proc.kill()
            self.proc.wait(20)

    def attendre_arret(self, delai=30):
        self.proc.wait(delai)
        return self.proc.returncode

    # ------------------------------------------------------------ API
    def appel(self, methode, chemin, corps=None, delai=30, entetes=None, brut=False):
        req = urllib.request.Request(f"http://127.0.0.1:{self.port}{chemin}", method=methode,
                                     data=json.dumps(corps).encode("utf-8") if corps is not None else None,
                                     headers=dict({"Content-Type": "application/json"}, **(entetes or {})))
        try:
            with urllib.request.urlopen(req, timeout=delai) as r:
                donnees = r.read()
                return donnees if brut else json.loads(donnees.decode("utf-8"))
        except urllib.error.HTTPError as e:
            texte = e.read().decode("utf-8", "replace")
            try:
                texte = json.loads(texte).get("detail", texte)
            except ValueError:
                pass
            raise Refus(e.code, texte)

    def clic(self, chemin, corps=None, **plus):
        """Comme un bouton d'une page de l'Atelier : le navigateur joint l'origine de la page (c'est jonathan)."""
        return self.appel("POST", chemin, corps, entetes={"Origin": f"http://127.0.0.1:{self.port}"}, **plus)

    def page(self, chemin):
        return self.appel("GET", chemin, brut=True).decode("utf-8")

    def demander(self, type_, attendre=True, **d):
        r = self.appel("POST", "/api/demandes", dict(d, type=type_))
        if not attendre:
            return r
        return self.attendre(r["id"]) if "id" in r else [self.attendre(i) for i in r["ids"]]

    def attendre(self, ident, delai=60, etats=FINAUX):
        """Attend qu'une demande atteigne un des états (par le suivi en direct de l'API), et la rend."""
        limite, version = time.time() + delai, 0
        while True:
            t = self.appel("GET", f"/api/demandes/{ident}")
            if t["etat"] in etats:
                return t
            if time.time() > limite:
                raise AssertionError(f"la demande {ident} est restée « {t['etat']} » ({t.get('etape')}) :\n"
                                     + self.appel("GET", f"/api/demandes/{ident}/journal")["texte"][-2000:])
            version = self.appel("GET", f"/api/suivi?depuis={version}&attente=2&limite=1")["version"]

    def reussir(self, type_, **d):
        """Une demande qui doit finir sans échec ni alerte du contrôle automatique."""
        t = self.demander(type_, **d)
        assert t["etat"] == "fini", f"{t['etat']} : {t.get('message')}\n{t.get('fin_du_journal', '')}"
        assert t["controle"]["ok"], t["controle"]["alertes"]
        return t

    # ------------------------------------------------------------ ligne de commande
    def cli(self, *args, delai=120):
        """Lance « atelier.py … » ; rend (code de retour, sortie JSON ou texte, sortie d'erreur)."""
        r = subprocess.run([sys.executable, os.path.join(ATELIER, "atelier.py"), *args], cwd=self.dossier, env=self.env,
                           capture_output=True, text=True, encoding="utf-8", timeout=delai)
        try:
            sortie = json.loads(r.stdout)
        except ValueError:
            sortie = r.stdout
        return r.returncode, sortie, r.stderr


@pytest.fixture(scope="session")
def atelier(tmp_path_factory):
    """L'Atelier d'essai partagé par les tests de bout en bout (un seul démarrage pour toute la séance)."""
    s = Serveur(str(tmp_path_factory.mktemp("atelier"))).demarrer()
    yield s
    s.tuer()


@pytest.fixture
def atelier_neuf(tmp_path):
    """Fabrique d'Ateliers d'essai jetables (tests d'arrêt, de reprise, de priorité) : atelier_neuf(delai=0.5)."""
    lances = []

    def fabriquer(**options):
        s = Serveur(str(tmp_path), **options)
        lances.append(s)
        return s
    yield fabriquer
    for s in lances:
        s.tuer()
