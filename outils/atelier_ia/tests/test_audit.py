"""Constats de l'audit du passage professionnel (P-107) : un test par défaut corrigé, pour qu'il ne revienne pas.
Briques d'un sujet qui dépendent les unes des autres, versions remises en place, deux demandes sur le même sujet,
relance après une panne, sols vraiment répétables, Galerie qui survit à un fichier abîmé."""
import json
import os

import numpy as np
from PIL import Image

from conftest import Refus
from noyau import controle, outils

PAGE = {"origine": "page"}
CERF = {"nature": "animal", "mouvement": "quadrupede", "taille": "grand", "description": "un cerf des cendres"}
COFFRE = {"nature": "objet", "mouvement": "immobile", "taille": "petit", "description": "un coffre de voyage"}


def sujet_de(t):
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        return json.load(f)


def octets(chemin):
    with open(chemin, "rb") as f:
        return f.read()


# ------------------------------------------------------------------ briques d'un sujet Tout-en-un
def test_refaire_la_forme_seule_perime_ce_qui_etait_bati_dessus(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, criteres=CERF)
    avant = sujet_de(t)
    ident, forme_1 = avant["ident"], octets(avant["etapes"]["3d"]["glb"])
    assert avant["etapes"]["squelette"]["glb"] and not avant["etapes"]["finition"].get("perime")

    # « Refaire seulement cette étape » sur la forme 3D : le squelette et la finition étaient bâtis sur l'ancienne.
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"], suite=False, params={"graine": 99})
    apres = sujet_de(t2)
    et = apres["etapes"]
    assert "à refaire" in et["squelette"]["perime"] and "à refaire" in et["finition"]["perime"]
    assert not et["3d"].get("perime") and not et["sons"].get("perime"), "les sons ne dépendent pas de la forme"
    e = next(e for e in atelier.appel("GET", "/api/galerie?type=tout-en-un") if e["cle"] == "3d:" + ident)
    assert not e["anime"], "la Galerie ne montre plus l'ancien modèle animé comme s'il était à jour"
    montre = os.path.join(atelier.nuit, "modeles", os.path.basename(e["glb"]))
    assert octets(montre) == octets(et["3d"]["glb"]), "le modèle montré est la forme, pas l'ancienne finition"
    assert octets(apres["versions"]["3d"][0]["glb"]) == forme_1, "l'ancienne forme est archivée avec son fichier"

    # Remettre l'ancienne version : son fichier reprend SA PLACE (là où les briques suivantes le lisent), et la
    # version qu'elle remplace part aux archives.
    with open(et["3d"]["glb"], "ab") as f:  # le faux moteur rend toujours la même forme : on marque la nouvelle
        f.write(b"    ")
    forme_2 = octets(et["3d"]["glb"])
    assert forme_2 != forme_1
    atelier.clic(f"/tout_en_un/{ident}/version", {"projet": "pacte_de_cendre", "etape": "3d", "n": 1})
    remis = sujet_de(t2)
    assert remis["etapes"]["3d"]["glb"] == et["3d"]["glb"] and octets(et["3d"]["glb"]) == forme_1
    assert len(remis["versions"]["3d"]) == 2 and octets(remis["versions"]["3d"][1]["glb"]) == forme_2
    try:
        atelier.clic(f"/tout_en_un/{ident}/version", {"projet": "pacte_de_cendre", "etape": "3d", "n": 9})
        raise AssertionError("une version qui n'existe pas doit être refusée")
    except Refus as r:
        assert r.code == 400


def test_retirer_le_squelette_refait_la_finition_sans_os(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(CERF, description="un daim des cendres"))
    ident = sujet_de(t)["ident"]
    assert controle.modele(t["resultat"]["glb"], anime=True)["ok"]
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["squelette"], plan_modifie={"squelette": ""})
    apres = sujet_de(t2)
    assert "saute" in apres["etapes"]["squelette"] and len(apres["versions"]["squelette"]) == 1
    assert not apres["etapes"]["finition"].get("perime"), "la finition a été refaite sur le modèle sans squelette"
    assert controle.modele(apres["etapes"]["finition"]["glb"])["mesures"]["os"] == 0
    e = next(e for e in atelier.appel("GET", "/api/galerie?type=tout-en-un") if e["cle"] == "3d:" + ident)
    assert not e["anime"]


def test_deux_demandes_sur_le_meme_sujet_ne_tournent_jamais_ensemble(atelier_neuf):
    """Trois travaux peuvent avancer de front, mais deux reprises du MÊME sujet écrivent le même resultat.json."""
    s = atelier_neuf(delai=0.15).demarrer()
    t = s.reussir("tout_en_un", **PAGE, criteres=COFFRE, plan={"etapes": ["prompt", "image", "sons", "icone", "carte"]})
    ident = sujet_de(t)["ident"]
    a = s.demander("tout_en_un", attendre=False, **PAGE, reprendre=ident, etapes=["sons"], suite=False)["id"]
    b = s.demander("tout_en_un", attendre=False, **PAGE, reprendre=ident, etapes=["icone"], suite=False)["id"]
    autre = s.demander("image", attendre=False, **PAGE, params={"description": "une lanterne"})["id"]
    ta, tb, _ = s.attendre(a), s.attendre(b), s.attendre(autre)
    assert ta["etat"] == tb["etat"] == "fini", (ta["message"], tb["message"])
    premier, second = sorted((ta, tb), key=lambda x: x["debut"])
    assert premier["fin"] <= second["debut"], "la seconde reprise a commencé avant la fin de la première"
    apres = sujet_de(tb)
    assert len(apres["versions"]["sons"]) == 1 and len(apres["versions"]["icone"]) == 1, "aucune écriture perdue"


def test_panne_en_route_resultat_partiel_puis_relance(atelier):
    """Une brique plante : ce qui est fait reste trouvable, et « relancer » reprend à la brique en panne."""
    t = atelier.demander("tout_en_un", **PAGE, criteres=dict(COFFRE, description="un tonneau, panne passagère n° 1"))
    assert t["etat"] == "échec" and "panne passagère" in t["message"]
    assert t["resultat"]["partiel"] and os.path.exists(t["resultat"]["resultat"])
    assert "prompt" in sujet_de(t)["etapes"], "la brique déjà faite est gardée"
    assert "tonneau" in atelier.page(t["resultat"]["page"])
    code, r, err = atelier.cli("relancer", t["id"], "--attendre")
    assert code == 0 and r["etat"] == "fini" and r["id"] == t["id"], err
    fini = sujet_de(r)
    assert fini["fini"] and os.path.exists(fini["etapes"]["image"]["reference"])
    # Une demande finie ne se relance pas ; une demande inconnue non plus.
    code, _, err = atelier.cli("relancer", t["id"])
    assert code == 1 and "en échec ou annulée" in err
    code, _, err = atelier.cli("relancer", "00000000")
    assert code == 1 and "404" in err


def test_feminin_seulement_si_le_sujet_l_est():
    from travaux import tout_en_un
    assert tout_en_un.est_feminin("une forgeronne aux bras nus") and tout_en_un.est_feminin("Reine des cendres")
    assert tout_en_un.est_feminin("deux sorcières jumelles")
    assert not tout_en_un.est_feminin("un forgeron avec une hache"), "« une » au milieu de la phrase ne compte pas"
    assert not tout_en_un.est_feminin("un marchand de reinettes"), "un mot qui en contient un autre ne compte pas"


# ------------------------------------------------------------------ texture de sol
def test_sol_repetable_sans_couture(tmp_path):
    """Le pire cas : un dégradé (bord gauche noir, bord droit blanc). Posée en carrelage, l'image ne doit montrer
    aucune marche, ni aux bords ni au milieu (l'ancien fondu en laissait une au milieu de chaque bord)."""
    from travaux import image
    y, x = np.mgrid[0:1024, 0:1024]
    src, dst = str(tmp_path / "degrade.png"), str(tmp_path / "sol.png")
    Image.fromarray(np.dstack([x // 4, y // 4, (x + y) // 8]).astype(np.uint8)).save(src)
    image.rendre_repetable(src, dst)
    a = np.asarray(Image.open(dst).convert("RGB"), np.int16)
    for axe in (0, 1):
        marche = np.abs(a - np.roll(a, 1, axe)).max()  # voisin de chaque point, bord opposé compris
        assert marche <= 3, f"couture visible le long de l'axe {axe} : saut de {marche} sur 255"
    assert a.std() > 5, "le fondu n'a pas tout aplati"
    assert os.path.exists(dst.replace(".png", "_normale.png"))


# ------------------------------------------------------------------ chemins et origines
def test_chemin_hors_des_racines_refuse_sans_toucher_au_disque(tmp_path, monkeypatch):
    racine = str(tmp_path / "servi")
    os.makedirs(racine)
    dedans = os.path.join(racine, "a.png")
    open(dedans, "wb").close()
    assert outils.dans(dedans, racine)
    vus = []
    monkeypatch.setattr(os.path, "realpath", lambda c, *a, **k: vus.append(c) or os.path.abspath(c))
    for dehors in (os.path.join(racine, "..", "secret.txt"), racine + "_voisin" + os.sep + "a.png",
                   os.sep + os.sep + "serveur" + os.sep + "partage" + os.sep + "a.png"):
        assert not outils.dans(dehors, racine), dehors
    assert vus == [], "un chemin hors des dossiers servis (réseau compris) est refusé avant toute lecture du disque"


def test_requete_d_un_autre_site_refusee(atelier):
    """Le navigateur dit lui-même d'où vient une requête (Sec-Fetch-Site) : une page d'un autre site ne lit rien."""
    try:
        atelier.appel("GET", "/api/file", entetes={"Sec-Fetch-Site": "cross-site", "Sec-Fetch-Mode": "no-cors"})
        raise AssertionError("une lecture depuis un autre site doit être refusée")
    except Refus as r:
        assert r.code == 403 and "autre site" in r.detail
    # Un lien cliqué vers l'Atelier depuis ailleurs reste une navigation permise.
    page = atelier.appel("GET", "/galerie", entetes={"Sec-Fetch-Site": "cross-site", "Sec-Fetch-Mode": "navigate"},
                         brut=True)
    assert b"<html" in page.lower()
    assert atelier.appel("GET", "/api/sante", entetes={"Sec-Fetch-Site": "same-origin"})["ok"]


# ------------------------------------------------------------------ demandes mal écrites
def test_format_inconnu_et_comparaison_pas_finie(atelier_neuf):
    s = atelier_neuf(delai=0.4).demarrer()
    try:
        s.demander("image", params={"description": "un seau", "format": "immense"})
        raise AssertionError("un format inconnu doit être refusé")
    except Refus as r:
        assert r.code == 400 and "format inconnu" in r.detail and "paysage" in r.detail
    # « Garder celui-ci » dans une comparaison : seulement un résultat fini (qu'on a pu voir).
    r = s.demander("image", attendre=False, **PAGE, comparer=["qwen_precis", "qwen_normal"], params={"description": "un seau"})
    try:
        s.clic(f"/api/comparaisons/{r['comparaison']}/garder", {"id": r["ids"][1]})
        raise AssertionError("on ne garde pas un résultat pas encore fini")
    except Refus as refus:
        assert refus.code == 400 and "pas fini" in refus.detail
    for i in r["ids"]:
        s.attendre(i)
    assert s.clic(f"/api/comparaisons/{r['comparaison']}/garder", {"id": r["ids"][1]})["ok"]


def test_commande_inconnue_ne_demarre_pas_l_atelier(atelier_neuf):
    s = atelier_neuf()  # pas démarré : une faute de frappe ne doit pas le lancer en arrière-plan
    code, _, err = s.cli("danser")
    assert code == 2 and "commande inconnue" in err
    try:
        s.appel("GET", "/api/sante", delai=2)
        raise AssertionError("la commande inconnue a démarré un Atelier")
    except OSError:
        pass


# ------------------------------------------------------------------ Galerie
def test_galerie_survit_a_un_catalogue_abime(atelier_neuf):
    """Une ligne abîmée d'un catalogue ou un dossier mal nommé ne doit pas vider toute la Galerie (erreur 500)."""
    s = atelier_neuf()
    for d in ("modeles", "audio", os.path.join("images", "sols", "etage_x"), os.path.join("images", "concept")):
        os.makedirs(os.path.join(s.nuit, d), exist_ok=True)
    with open(os.path.join(s.nuit, "modeles", "catalogue.json"), "w", encoding="utf-8") as f:
        json.dump({"abime": "pas une fiche", "sans_fichier": {"fichier": None}, "vide": {}}, f)
    with open(os.path.join(s.nuit, "audio", "catalogue_audio.json"), "w", encoding="utf-8") as f:
        json.dump({"abime": 3}, f)
    petite = Image.new("RGB", (8, 8), "gray")
    petite.save(os.path.join(s.nuit, "images", "sols", "etage_x", "herbe_planche3x3.png"))
    petite.save(os.path.join(s.nuit, "images", "concept", "etage_final.png"))
    s.demarrer()
    t = s.reussir("image", **PAGE, params={"description": "une enclume"})
    cles = {e["cle"]: e for e in s.appel("GET", "/api/galerie")}
    assert t["cle_galerie"] in cles
    if "concept:etage_final" in cles:  # sources de la nuit lues : le nom inattendu donne un étage vide, pas une erreur
        assert cles["concept:etage_final"]["etage"] == ""
    assert "<html" in s.page("/galerie").lower()


# ------------------------------------------------------------------ constats de la vérification sur le PC (01/12)
def test_la_file_se_lit_en_entier_sur_demande(atelier_neuf):
    """Sur le PC, `file.json` gardait 41 demandes et « atelier.py file » en montrait 40 : la limite par défaut
    n'était écrite nulle part et ne se levait pas."""
    s = atelier_neuf().demarrer()
    r = s.appel("POST", "/api/lots", {"demandes": [{"type": "image", "description": f"caillou n° {i}"}
                                                    for i in range(43)]})
    for ident in r["ids"]:
        s.attendre(ident)
    images = lambda liste: [t for t in liste if t["type"] == "image"]
    assert len(images(s.appel("GET", "/api/file?limite=40"))) == 40
    assert len(images(s.appel("GET", "/api/file?limite=500"))) == 43
    code, sortie, _ = s.cli("file", "--tout")
    assert code == 0 and len(images(sortie)) == 43
    code, sortie, _ = s.cli("file", "--limite", "5")
    assert code == 0 and len(sortie) == 5


def test_une_page_fermee_ne_salit_pas_le_journal():
    """Sous Windows, fermer une page pendant un échange laissait une trace « ConnectionResetError [WinError 10054] »
    dans le journal du serveur. Elle est tue ; une vraie erreur, elle, passe toujours."""
    import logging

    import atelier
    atelier._taire_les_pages_fermees()
    atelier._taire_les_pages_fermees()  # posé une seule fois
    journal_asyncio = logging.getLogger("asyncio")
    assert sum(isinstance(f, atelier._PageFermee) for f in journal_asyncio.filters) == 1

    def passe(erreur):
        r = logging.LogRecord("asyncio", logging.ERROR, __file__, 1, "Exception in callback", None,
                              (type(erreur), erreur, None))
        return journal_asyncio.filter(r)
    assert not passe(ConnectionResetError(10054, "connexion fermée par l'hôte distant"))
    assert not passe(ConnectionAbortedError(10053, "connexion abandonnée"))
    assert passe(RuntimeError("une vraie panne"))
    assert journal_asyncio.filter(logging.LogRecord("asyncio", logging.WARNING, __file__, 1, "sans exception", None, None))
