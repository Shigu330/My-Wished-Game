"""La chaîne 3D d'un sujet (SUIVI P-121), en simulation : ce que chaque brique lit et écrit.

Les parties (yeux, sabots) ne se perdent plus au squelette ni à la finition ; le sens tête / queue du squelette vient
de l'image de référence, sinon la demande le signale ; un demi-tour se demande ; un squelette ne s'écrit jamais sur
le modèle qu'il lit (cas du blaireau de jonathan, 01/12 : 32 animations de deux squelettes dans le même fichier).
Les scripts Blender eux-mêmes sont essayés dans test_blender.py, avec le vrai Blender."""
import contextlib
import json
import os
import time

import pytest
from PIL import Image

from conftest import ATELIER, Refus
from noyau import controle, simulation

PAGE = {"origine": "page"}
BELIER = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen", "description": "un bélier des cendres"}
ETAPES = ["prompt", "image", "3d", "parties", "squelette", "finition", "carte"]


def sujet_de(t):
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        return json.load(f)


def octets(chemin):
    with open(chemin, "rb") as f:
        return f.read()


def materiaux(glb):
    return [m.get("name") for m in controle.lire_glb(glb).get("materials", [])]


def element(atelier, ident):
    return next(e for e in atelier.appel("GET", "/api/galerie?type=tout-en-un") if e["cle"] == "3d:" + ident)


# ------------------------------------------------------------------ les parties vont jusqu'au bout
def test_les_parties_sont_gardees_par_le_squelette_et_la_finition(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, criteres=BELIER, plan={"etapes": ETAPES})
    et = sujet_de(t)["etapes"]
    assert materiaux(et["parties"]["glb"]) == ["corps", "yeux", "sabots"]
    assert et["squelette"]["source"] == "parties", "le squelette est posé sur le modèle découpé, pas sur la forme brute"
    assert et["squelette"]["materiaux"] == ["corps", "yeux", "sabots"]
    assert materiaux(et["squelette"]["glb"]) == ["corps", "yeux", "sabots"], "chaque partie garde son matériau"
    assert et["finition"]["source"] == "squelette" and et["finition"]["hd"] == et["squelette"]["glb"]
    assert materiaux(et["finition"]["glb"]) == ["corps", "yeux", "sabots"]
    m = controle.modele(t["resultat"]["glb"], anime=True)
    assert t["resultat"]["glb"] == et["finition"]["glb"] and m["ok"] and m["mesures"]["materiaux"] == 3
    # Le sens tête / queue vient de l'image de référence du sujet : rien à signaler.
    assert et["squelette"]["sens"]["verifie"] and et["squelette"]["sens"]["origine"] == "image"
    assert et["squelette"]["alertes"] == [] and t["resultat"]["alertes"] == []


def test_sans_squelette_la_finition_part_du_modele_decoupe(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "parties", "finition", "carte"]},
                        criteres={"nature": "objet", "mouvement": "immobile", "description": "une statue de hibou"})
    et = sujet_de(t)["etapes"]
    assert "squelette" not in et and et["finition"]["source"] == "parties"
    assert materiaux(et["finition"]["glb"]) == materiaux(et["parties"]["glb"]) and len(materiaux(et["finition"]["glb"])) > 1


def test_redecouper_perime_le_squelette_et_la_finition(atelier):
    """Les parties refaites seules : le squelette et la finition étaient bâtis sur l'ancienne découpe. La Galerie
    montre le modèle découpé (à jour) plutôt que l'ancien modèle animé ; « avec la suite » refait tout."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un mouflon"), plan={"etapes": ETAPES})
    ident = sujet_de(t)["ident"]
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["parties"], suite=False)
    et = sujet_de(t2)["etapes"]
    assert "« Parties (" in et["squelette"]["perime"] and "à refaire" in et["finition"]["perime"]
    assert t2["resultat"]["glb"] == et["parties"]["glb"] and not element(atelier, ident)["anime"]
    t3 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["parties"])
    et = sujet_de(t3)["etapes"]
    assert not et["squelette"].get("perime") and not et["finition"].get("perime")
    assert et["squelette"]["source"] == "parties" and t3["resultat"]["glb"] == et["finition"]["glb"]
    assert element(atelier, ident)["anime"] and len(sujet_de(t3)["versions"]["squelette"]) == 1
    # Sans découpe (jamais demandée), le squelette part de la forme, comme avant.
    t4 = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un chamois"))
    assert sujet_de(t4)["etapes"]["squelette"]["source"] == "3d"


# ------------------------------------------------------------------ sens du squelette
def test_demi_tour_du_squelette(atelier):
    """« Il marche à reculons : retourner » : le squelette est reposé avec un demi-tour, la finition suit, et le
    demi-tour est oublié quand la forme 3D est refaite (il valait pour l'ancienne)."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un bouquetin"))
    ident = sujet_de(t)["ident"]
    assert sujet_de(t)["etapes"]["squelette"]["sens"]["retourne"] is False
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["squelette"], plan_modifie={"retourner": True})
    s = sujet_de(t2)
    assert s["plan"]["retourner"] is True and s["etapes"]["squelette"]["sens"]["retourne"] is True
    assert not s["etapes"]["finition"].get("perime"), "la finition est refaite avec le squelette retourné"
    assert len(s["versions"]["squelette"]) == 1, "l'ancien squelette est gardé dans les versions"
    t3 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"])
    s = sujet_de(t3)
    assert "retourner" not in s["plan"] and s["etapes"]["squelette"]["sens"]["retourne"] is False
    page = atelier.page(f"/tout_en_un/{ident}?projet=pacte_de_cendre")
    assert "Il marche à reculons : retourner" in page and "retourner: ${!D.plan.retourner}" in page


def test_squelette_seul_sens_non_verifie_signale(atelier, tmp_path):
    """Un .glb venu d'ailleurs, sans image de référence : le sens tête / queue n'est que supposé, la demande le dit
    (elle reste « fini » : c'est à regarder, pas un échec). Avec le sens donné, plus d'alerte."""
    glb = simulation.ecrire_glb(str(tmp_path / "ailleurs.glb"))
    t = atelier.demander("squelette", **PAGE, params={"glb": glb, "squelette": "wolf"})
    assert t["etat"] == "fini" and not t["controle"]["ok"]
    assert any("sens tête / queue non vérifié" in a for a in t["controle"]["alertes"]), t["controle"]["alertes"]
    assert t["resultat"]["rig"]["sens"] == {"source": "supposition", "verifie": False, "retourne": False}
    t = atelier.reussir("squelette", **PAGE, params={"glb": glb, "squelette": "wolf", "lacet": 90, "retourner": True})
    assert t["resultat"]["rig"]["sens"] == {"source": "lacet", "lacet": 90.0, "verifie": True, "retourne": True}
    assert t["resultat"]["alertes"] == []
    # Un modèle fait par l'Atelier a son image de référence à côté de lui : son sens est connu.
    statique = atelier.reussir("modele3d", **PAGE, params={"description": "un lynx", "finition": False})
    t = atelier.reussir("squelette", **PAGE, params={"glb": statique["resultat"]["glb"], "squelette": "fox"})
    assert t["resultat"]["rig"]["sens"]["verifie"]


# ------------------------------------------------------------------ sujet bâti sur un modèle déjà animé
def test_nouveau_squelette_sur_un_modele_deja_anime(atelier):
    """Le cas du blaireau : « Tout-en-un depuis » un modèle animé, puis un autre squelette. Le modèle d'origine
    (copié sous le nom modele_anime.glb) n'est plus écrasé par le squelette qui le lit."""
    anime = atelier.reussir("modele3d", **PAGE, params={"description": "un blaireau", "squelette": "wolf",
                                                        "categorie": "creature"})
    r = atelier.appel("POST", "/api/tout_en_un/depuis", {
        "cle": anime["resultat"]["cle"], "etapes": ["squelette", "finition"],
        "criteres": {"nature": "animal", "mouvement": "quadrupede", "taille": "petit", "description": "blaireau"}})
    t = atelier.attendre(r["id"])
    assert t["etat"] == "fini", t.get("message")
    s = sujet_de(t)
    origine, rig = s["etapes"]["3d"]["glb"], s["etapes"]["squelette"]["glb"]
    assert os.path.basename(origine) == "modele_anime.glb" and s["plan"]["squelette"] == "fox"
    assert os.path.basename(rig) == "modele_squelette.glb" and rig != origine
    assert octets(origine) == octets(s["versions"]["squelette"][0]["glb"]), "le modèle d'origine est resté tel quel"
    assert "rig fox" in json.dumps(controle.lire_glb(rig).get("extras")), "le nouveau squelette est dans SON fichier"
    assert s["etapes"]["finition"]["hd"] == rig and controle.modele(t["resultat"]["glb"], anime=True)["ok"]


def test_decouper_un_modele_deja_anime_garde_le_modele_d_origine(atelier):
    """Relecture croisée du lot 3 : sur un sujet bâti sur un modèle déjà animé, « Découper en parties et refaire la
    suite » pose le squelette depuis le modèle découpé. Il ne s'écrit pas pour autant sur le modèle d'origine du
    sujet (modele_anime.glb, le fichier de la brique « 3D ») : avant, il le remplaçait, et le sujet n'avait plus
    de modèle du tout si le squelette échouait."""
    anime = atelier.reussir("modele3d", **PAGE, params={"description": "un raton", "squelette": "wolf",
                                                        "categorie": "creature"})
    r = atelier.appel("POST", "/api/tout_en_un/depuis", {
        "cle": anime["resultat"]["cle"], "etapes": ["squelette", "finition"],
        "criteres": {"nature": "animal", "mouvement": "quadrupede", "taille": "petit", "description": "raton"}})
    t = atelier.attendre(r["id"])
    assert t["etat"] == "fini", t.get("message")
    s = sujet_de(t)
    origine, avant = s["etapes"]["3d"]["glb"], octets(s["etapes"]["3d"]["glb"])
    assert os.path.basename(origine) == "modele_anime.glb"
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["parties"])
    et = sujet_de(t2)["etapes"]
    assert et["squelette"]["source"] == "parties" and et["3d"]["glb"] == origine
    assert os.path.basename(et["squelette"]["glb"]) == "modele_squelette.glb"
    assert octets(origine) == avant, "le modèle d'origine du sujet n'est pas remplacé par le nouveau squelette"
    assert et["finition"]["hd"] == et["squelette"]["glb"] and t2["resultat"]["glb"] == et["finition"]["glb"]


def test_le_tout_en_un_remonte_ses_alertes_et_donne_le_sens_a_la_finition(atelier):
    """Les alertes des briques arrivent jusqu'à la demande (c'est elle que la Galerie et Claude lisent), et la
    finition d'un sujet SANS squelette reçoit le sens du modèle (pour garder les détails de la tête)."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un isard"), plan={"etapes": ETAPES})
    s = sujet_de(t)
    assert s["etapes"]["finition"]["lacet"] is None, "modèle animé : ses os de tête suffisent, pas de lacet"
    # L'image de référence disparaît : le sens tête / queue n'est plus que supposé, et la demande le dit.
    # Le contrôle par vision tourne encore après « fini » (il ne retarde rien) : sous Windows, il peut tenir
    # l'image ouverte un instant, et la supprimer échoue alors (WinError 32). On réessaie le temps qu'il la lâche.
    limite = time.time() + 15
    while True:
        try:
            os.remove(s["etapes"]["image"]["reference"])
            break
        except PermissionError:
            if time.time() > limite:
                raise
            time.sleep(0.2)
    t2 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["squelette"])
    assert t2["etat"] == "fini", t2.get("message")
    assert any("sens tête / queue non vérifié" in a for a in t2["resultat"]["alertes"]), t2["resultat"]["alertes"]
    assert any("sens tête / queue non vérifié" in a for a in t2["controle"]["alertes"]) and not t2["controle"]["ok"]
    statue = atelier.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "finition", "carte"]},
                             criteres={"nature": "objet", "mouvement": "immobile", "description": "une statue d'ours"})
    assert sujet_de(statue)["etapes"]["finition"]["lacet"] == 0.0, "le sens lu sur l'image part à la finition"


def test_le_tout_en_un_mesure_le_dos_et_le_repeint_sans_refaire_la_forme(atelier):
    """La brique « Modèle 3D » mesure le dos (P-125). « Repeindre le dos » garde la forme (pas de carte graphique),
    vaut pour cette demande seulement, et rend périmé ce qui était bâti sur l'ancienne texture."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un chamois"), plan={"etapes": ETAPES})
    s = sujet_de(t)
    brique = s["etapes"]["3d"]
    assert brique["dos"]["fait"] and not brique["dos"]["repeint"] and brique["dos"]["mode"] == "auto"
    assert brique["alertes"] == [] and os.path.isfile(brique["dos"]["rapport"])
    page = atelier.page(t["resultat"]["page"])
    assert "Repeindre le dos" in page and '"dos": {"fait": true' in page, "la page du sujet reçoit la mesure du dos"
    # « Il marche à reculons : retourner », puis « Repeindre le dos » : le demi-tour valait pour cette forme, il reste.
    atelier.reussir("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["squelette"], plan_modifie={"retourner": True})
    with open(brique["glb"], "ab") as f:
        f.write(b"\nmarque du test")  # une forme refaite l'effacerait
    du_moteur = octets(brique["glb"])
    # Le bouton de la page du sujet (sa route, pas l'API) : c'est elle qui passe « dos seul » à la demande.
    r = atelier.clic(f"/tout_en_un/{s['ident']}/refaire", {**PAGE, "etapes": ["3d"], "dos_seul": True,
                                                            "dos": "toujours", "suite": False})
    t2 = atelier.attendre(r["id"])
    assert t2["etat"] == "fini", t2.get("message")
    assert "repeindre le dos" in t2["titre"]
    s2 = sujet_de(t2)
    dos = s2["etapes"]["3d"]["dos"]
    assert dos["repeint"] and dos["mode"] == "toujours" and s2["etapes"]["3d"]["chaine"] == brique["chaine"]
    assert b"marque du test" in octets(brique["glb"]), "la forme n'est pas refaite"
    assert octets(dos["avant"]) == du_moteur and octets(brique["glb"]) != du_moteur, "le modèle du moteur est gardé"
    assert "dos" not in s2["plan"], "le réglage du bouton ne vaut que pour cette demande"
    assert s2["plan"]["retourner"] is True, "la forme n'a pas changé : le demi-tour du squelette reste"
    assert len(s2["versions"]["3d"]) == 1 and s2["etapes"]["squelette"]["perime"] and s2["etapes"]["finition"]["perime"]
    # « Remettre le dos du moteur » : le modèle du moteur reprend sa place.
    r = atelier.clic(f"/tout_en_un/{s['ident']}/refaire", {**PAGE, "etapes": ["3d"], "dos_seul": True,
                                                            "dos": "jamais", "suite": False})
    assert atelier.attendre(r["id"])["etat"] == "fini"
    assert octets(brique["glb"]) == du_moteur and not os.path.exists(dos["avant"])
    # Un « modèle du moteur » resté d'une autre version de la brique n'est pas celui de ce modèle : il ne revient pas.
    with open(brique["glb"][:-4] + "_avant_dos.glb", "wb") as f:
        f.write(b"un autre modele")
    t2 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["3d"], dos_seul=True, suite=False)
    assert t2["etat"] == "fini" and octets(brique["glb"]) == du_moteur
    assert not os.path.exists(brique["glb"][:-4] + "_avant_dos.glb")
    # Un réglage du plan, lui, reste : la prochaine forme de ce sujet ne sera ni mesurée ni repeinte.
    t3 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["3d"], plan_modifie={"dos": "non"})
    s3 = sujet_de(t3)
    assert t3["etat"] == "fini" and s3["plan"]["dos"] == "jamais"
    assert s3["etapes"]["3d"]["dos"] == {"fait": False, "repeint": False, "mode": "jamais", "non_fait": "non demandé",
                                         "alertes": []}
    assert b"marque du test" not in octets(s3["etapes"]["3d"]["glb"]), "sans dos_seul, la forme est refaite"
    assert "retourner" not in s3["plan"], "une nouvelle forme : le demi-tour ne vaut plus"
    # Refusé avant d'entrer dans la file : un réglage inconnu, « dos seul » avec d'autres briques.
    for corps in ({"etapes": ["3d"], "dos": "peut-être"}, {"etapes": ["3d", "finition"], "dos_seul": True}):
        with pytest.raises(Refus) as refus:
            atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], **corps)
        assert refus.value.code == 400 and "dos" in str(refus.value.detail)
    # Demande « modele3d » seule : même mesure, gardée dans le résultat.
    m = atelier.reussir("modele3d", **PAGE, description="un chamois", params={"dos": "auto"})
    assert m["resultat"]["dos"]["fait"] and m["resultat"]["dos"]["alertes"] == []


def test_une_vraie_vue_de_dos_posee_dans_le_sujet_sert_a_repeindre_le_dos(atelier):
    """P-125, étape 2b : une vue de dos fabriquée par un modèle d'images est posée dans `vues_dos\\` du sujet.
    « Repeindre le dos » la donne au script du dos, la page dit où elle a été calée, une vue laissée de côté est
    dite avec sa raison, et une vue plus vieille que l'image de référence (elle montre l'ancienne image) ne sert pas."""
    from PIL import Image
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un isard"), plan={"etapes": ETAPES})
    s = sujet_de(t)
    brique = s["etapes"]["3d"]
    assert "vues" not in brique["dos"], "sans vue de dos, rien ne change"
    dossier = os.path.join(os.path.dirname(brique["glb"]), "vues_dos")
    os.makedirs(dossier)
    for nom in ("dos.png", "vue_ratee.png", "vieille.png", "notes.txt"):
        Image.new("RGB", (64, 64), "white").save(os.path.join(dossier, nom), "PNG")
    ref = os.path.getmtime(s["etapes"]["image"]["reference"])
    os.utime(os.path.join(dossier, "vieille.png"), (ref - 60, ref - 60))
    r = atelier.clic(f"/tout_en_un/{s['ident']}/refaire", {**PAGE, "etapes": ["3d"], "dos_seul": True,
                                                            "dos": "toujours", "suite": False})
    t2 = atelier.attendre(r["id"])
    assert t2["etat"] == "fini", t2.get("message")
    dos = sujet_de(t2)["etapes"]["3d"]["dos"]
    vues = {v["nom"]: v for v in dos["vues"]}
    assert set(vues) == {"dos.png", "vue_ratee.png", "vieille.png"}, "seules les images comptent"
    assert vues["dos.png"]["lacet"] == 180.0 and "ecartee" not in vues["dos.png"]
    assert "silhouette" in vues["vue_ratee.png"]["ecartee"] and "avant l'image de référence" in vues["vieille.png"]["ecartee"]
    assert dos["repeint"] and dos["parts"]["vues"] == 0.5 and dos["alertes"] == [], dos
    page = atelier.page(t2["resultat"]["page"])
    assert "Vraie vue de dos" in page and '"nom": "dos.png"' in page
    # Sans vue utilisable, le dos est repeint comme avant ce lot.
    os.remove(os.path.join(dossier, "dos.png"))
    t3 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["3d"], dos_seul=True, dos="toujours",
                          suite=False)
    dos = sujet_de(t3)["etapes"]["3d"]["dos"]
    assert t3["etat"] == "fini" and dos["parts"]["vues"] == 0.0 and all("ecartee" in v for v in dos["vues"])


def test_repeindre_le_dos_est_refuse_sans_toucher_au_sujet(atelier):
    """« Repeindre le dos » ne vaut que pour un modèle fait par la brique, sur l'image de référence du moment. Le
    refus arrive avant que le sujet soit touché : son plan, son squelette et ses versions restent comme ils étaient."""
    # 1) Le modèle est bâti sur l'ancienne image de référence (l'image a été refaite seule).
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un isard"), plan={"etapes": ETAPES})
    ident = sujet_de(t)["ident"]
    atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["image"], suite=False)
    avant = sujet_de(t)
    assert avant["etapes"]["3d"]["perime"]
    refus = atelier.demander("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"], dos_seul=True, dos="toujours")
    assert refus["etat"] == "échec" and "ancienne image de référence" in refus["message"], refus
    assert sujet_de(t) == avant
    # 2) Le sujet part d'un modèle existant, gardé avec son squelette d'origine.
    anime = atelier.reussir("modele3d", **PAGE, params={"description": "un milan", "squelette": "wolf",
                                                        "categorie": "creature"})
    r = atelier.appel("POST", "/api/tout_en_un/depuis", {
        "cle": anime["resultat"]["cle"], "etapes": ["finition"],
        "criteres": {"nature": "animal", "mouvement": "quadrupede", "taille": "petit", "description": "milan"}})
    garde = atelier.attendre(r["id"])
    assert garde["etat"] == "fini", garde.get("message")
    avant = sujet_de(garde)
    assert avant["etapes"]["3d"]["garde"] and avant["etapes"]["squelette"]["garde"]
    refus = atelier.demander("tout_en_un", **PAGE, reprendre=avant["ident"], etapes=["3d"], dos_seul=True,
                             dos="toujours")
    assert refus["etat"] == "échec" and "modèle existant" in refus["message"], refus
    assert sujet_de(garde) == avant, "le squelette d'origine et les versions du sujet n'ont pas bougé"


def test_les_alertes_du_dos_arrivent_a_la_demande(atelier):
    """Un dos repeint qui jure encore, un dos qui n'a pas pu être mesuré : la demande le dit (elle reste « fini »),
    pour un modèle 3D seul comme pour un Tout-en-un. Un dos repeint et cohérent ne dit rien."""
    t = atelier.demander("modele3d", **PAGE, description="un tétras, dos simulé tenace", params={"finition": False})
    assert t["etat"] == "fini" and t["resultat"]["dos"]["repeint"], t.get("message")
    assert any("dos : repeint, mais il jure encore avec l'avant (dos délavé)" in a for a in t["controle"]["alertes"]), \
        t["controle"]["alertes"]
    t = atelier.demander("tout_en_un", **PAGE, criteres=dict(BELIER, description="un lagopède, dos simulé illisible"),
                         plan={"etapes": ["prompt", "image", "3d"]})
    assert t["etat"] == "fini", t.get("message")
    brique = sujet_de(t)["etapes"]["3d"]
    assert brique["dos"]["fait"] is False and brique["alertes"] and brique["alertes"][0].startswith("dos : non mesuré (")
    assert any(a.endswith(brique["alertes"][0]) for a in t["controle"]["alertes"]), t["controle"]["alertes"]
    t = atelier.demander("tout_en_un", **PAGE, criteres=dict(BELIER, description="une perdrix, dos simulé délavé"),
                         plan={"etapes": ["prompt", "image", "3d"]})
    brique = sujet_de(t)["etapes"]["3d"]
    assert brique["dos"]["repeint"] and brique["dos"]["raisons"] == ["dos délavé"] and brique["alertes"] == []
    assert not any("dos :" in a for a in t["controle"]["alertes"]), t["controle"]["alertes"]



# ------------------------------------------------------------------ en direct (sans serveur) : ce qui part à Blender
@pytest.fixture
def blender_note(monkeypatch, tmp_path):
    """modele3d hors simulation, avec un faux `lancer` qui note la commande et répond comme les scripts."""
    from noyau.config import C
    from travaux import modele3d
    os.makedirs(C["rig"], exist_ok=True)
    simulation.ecrire_glb(os.path.join(C["rig"], "fox_copie.glb"), os_=1)
    # `queues` : ce que chaque étendue de queue ferait au modèle ; `mesures` : les mesures d'animations de chacune ;
    # `echec` : l'étendue pour laquelle le faux script du squelette s'arrête en erreur.
    etat = {"commandes": [], "sortie": "RIG OK {}", "ecrire": True, "queues": {}, "mesures": {}, "echec": "",
            "queue_de": {}}
    calme = {"animations": {"Walk": {"sol": 0.0, "flotte": 0.0, "decolle": 0.0, "etire": 0.0}}}

    def lancer(cmd, delai=3600, **_):
        etat["commandes"].append([str(c) for c in cmd])
        args = [str(c) for c in cmd[cmd.index("--") + 1:]]
        if "animations.py" in " ".join(map(str, cmd)):
            if not etat["ecrire"]:
                return etat["sortie"]
            with open(args[1], "w", encoding="utf-8") as f:
                json.dump(etat["mesures"].get(etat["queue_de"].get(args[0])) or calme, f)
            return "ANIMATIONS OK"
        if etat["ecrire"]:
            if "rigger.py" in " ".join(map(str, cmd)):
                queue = args[6] if args[6] != "auto" else "moyenne"
                if queue == etat["echec"]:
                    return "ERREUR RIG : poids impossibles avec cette queue"
                etat["queue_de"][args[2]] = queue
                simulation.ecrire_glb(args[2], os_=1)
                with open(args[2], "ab") as f:  # marque du test : de quelle étendue de queue vient ce fichier
                    f.write(b"\nqueue " + queue.encode())
                with open(args[args.index("--rapport") + 1], "w", encoding="utf-8") as f:
                    json.dump({"sens": {"source": "lacet" if "--lacet" in args else "supposition",
                                        "verifie": "--lacet" in args, "retourne": "--retourner" in args},
                               "etirement": etat["queues"].get(queue, 1.9), "queue": queue,
                               "queues": etat["queues"]}, f)
            elif "finition_jeu.py" in " ".join(map(str, cmd)):
                simulation.ecrire_glb(args[1])
                with open(args[2], "w", encoding="utf-8") as f:
                    json.dump({"avant": {"triangles": 24}, "apres": {"triangles": 12}}, f)
            elif "peindre_dos.py" in " ".join(map(str, cmd)):
                # `dos` : le rapport que le faux script écrit ; s'il dit « repeint », il écrit aussi le modèle.
                r = etat.get("dos") or {"fait": False, "non_fait": "silhouette trop différente"}
                with open(args[3], "w", encoding="utf-8") as f:
                    json.dump(r, f)
                if r.get("repeint"):
                    simulation.ecrire_glb(args[2], (0.1, 0.9, 0.1), nom="repeint")
                return "DOS OK" if r.get("fait") else "ERREUR DOS : " + r["non_fait"]
        return etat["sortie"]
    monkeypatch.setattr(simulation, "active", lambda: False)
    monkeypatch.setattr(modele3d, "lancer", lancer)
    return modele3d, etat, tmp_path


def test_la_commande_du_squelette(blender_note):
    modele3d, etat, d = blender_note
    from noyau.config import C
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    rapport = modele3d.riguer(glb, "fox", sortie, lacet=-37.5, retourner=True)
    cmd, mesure = etat["commandes"]
    assert cmd[:6] == [C["blender"], "-b", "--factory-startup", "--python-exit-code", "1", "-P"]
    assert cmd[6] == os.path.join(ATELIER, "externes", "rig", "rigger.py"), "le script de l'Atelier, mis à jour avec lui"
    assert os.path.isfile(cmd[6]) and cmd[7] == "--"
    # « auto », « auto » : l'échelle des déplacements est lue dans le fichier du squelette, la queue est choisie par
    # le script (P-124 ; avant : « 1 » et « longue », la cause des pieds immobiles et de l'arrière-train tiré).
    assert cmd[8:15] == [os.path.join(C["rig"], "fox_copie.glb"), glb, sortie, "0", "auto", "auto", "auto"]
    # Puis les animations du modèle animé sont mesurées, avec l'animal d'origine du squelette pour référence.
    assert mesure[6] == os.path.join(ATELIER, "externes", "rig", "animations.py") and os.path.isfile(mesure[6])
    assert mesure[7:] == ["--", sortie, str(d / "modele_anime_animations.json"), "--reference",
                          os.path.join(C["rig"], "fox_copie.glb")]
    assert cmd[15:] == ["--rapport", str(d / "modele_anime_rig.json"), "--lacet", "-37.5", "--retourner"]
    assert rapport["sens"] == {"source": "lacet", "verifie": True, "retourne": True}
    assert modele3d.alertes_rig(rapport) == [
        "squelette : modèle étiré en longueur (× 1.90) pour tenir sur ce squelette : essaie un squelette d'une autre taille"]
    # Sans lacet : ni --lacet ni --retourner, et le rapport fait naître l'alerte « sens non vérifié ».
    rapport = modele3d.riguer(glb, "fox", sortie)
    assert "--lacet" not in etat["commandes"][-2] and "--retourner" not in etat["commandes"][-2]
    assert "sens tête / queue non vérifié" in modele3d.alertes_rig(rapport)[0]


def test_les_options_et_l_alerte_de_l_ajustement(blender_note):
    """Le squelette est ajusté aux pattes du modèle et recalé au sol sans rien demander ; les deux se coupent. Quand
    les pattes ne se lisent pas sur le modèle, la demande le dit."""
    modele3d, etat, d = blender_note
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    modele3d.riguer(glb, "fox", sortie, lacet=0)
    assert "--sans-ajustement" not in etat["commandes"][0] and "--sans-recalage" not in etat["commandes"][0]
    del etat["commandes"][:]
    modele3d.riguer(glb, "fox", sortie, lacet=0, ajuster=False, recaler=False)
    assert etat["commandes"][0][-2:] == ["--sans-ajustement", "--sans-recalage"]
    assert modele3d.alertes_rig({"ajustement": {"methode": "pattes", "pattes": [0.3, 0.4]}, "etirement": 1.0}) == []
    assert modele3d.alertes_rig({"ajustement": {"methode": "boite", "raison": "squelette : pas de pieds trouvés"}}) == []
    assert modele3d.alertes_rig({"ajustement": {"methode": "boite", "raison": "modèle : corps au ras du sol"}}) == [
        "squelette : pattes non lues sur le modèle (corps au ras du sol) : squelette posé sans être ajusté à ses "
        "pattes, regarde les animations de près"]
    # Le réglage arrive parfois en texte (ligne de commande, formulaire) : « faux », « non », 0 coupent aussi.
    assert [modele3d.voulu(v) for v in (None, "", True, "oui", "vrai", 1)] == [True] * 6
    assert [modele3d.voulu(v) for v in (False, "faux", "Faux", "non", "false", "0", 0)] == [False] * 7


def test_le_dos_est_mesure_puis_repeint(blender_note, monkeypatch):
    """Dos cohérent (P-125) : la commande, le modèle repeint à la place de celui du moteur (gardé à côté), le retour
    en arrière, et ce qui est dit à la demande. Rien de tout cela ne fait échouer la chaîne 3D."""
    modele3d, etat, d = blender_note
    from noyau.config import C
    glb = simulation.ecrire_glb(str(d / "modele.glb"), (0.9, 0.1, 0.1), nom="moteur")
    image = str(d / "reference.png")
    Image.new("RGB", (64, 64), "white").save(image)
    du_moteur = octets(glb)
    coherent = {"incoherent": False, "raisons": [], "part_cachee": 0.6}
    jure = {"incoherent": True, "raisons": ["dos délavé"], "part_cachee": 0.6}
    # 1) Dos cohérent : mesuré, rien n'est repeint, aucune alerte, le modèle du moteur n'a pas bougé.
    etat["dos"] = {"fait": True, "repeint": False, "dos_avant": coherent, "dos_apres": coherent}
    r = modele3d.peindre_dos(glb, image)
    cmd = etat["commandes"][-1]
    assert cmd[:6] == [C["blender"], "-b", "--factory-startup", "--python-exit-code", "1", "-P"]
    assert cmd[6] == os.path.join(ATELIER, "externes", "dos", "peindre_dos.py") and os.path.isfile(cmd[6])
    assert cmd[7:] == ["--", glb, image, str(d / "modele_dos.glb"), str(d / "modele_dos.json"), "--mode", "auto"]
    assert r["fait"] and not r["repeint"] and r["rapport"] == str(d / "modele_dos.json")
    assert octets(glb) == du_moteur and not os.path.exists(d / "modele_avant_dos.glb")
    resume = modele3d.resume_dos(r)
    assert resume["alertes"] == [] and resume["incoherent"] is False and "avant" not in resume
    # 2) Dos qui jure : repeint. Le modèle repeint prend la place, celui du moteur reste à côté.
    etat["dos"] = {"fait": True, "repeint": True, "dos_avant": jure, "dos_apres": coherent,
                   "parts": {"vue": 0.4, "vues": 0.0, "miroir": 0.3, "moteur": 0.25, "recolore": 0.05}}
    r = modele3d.peindre_dos(glb, image, "toujours", vues=["dos.png:180:10"])
    assert etat["commandes"][-1][-4:] == ["--mode", "toujours", "--vue", "dos.png:180:10"]
    assert r["repeint"] and r["avant"] == str(d / "modele_avant_dos.glb")
    assert octets(r["avant"]) == du_moteur and octets(glb) != du_moteur and not os.path.exists(d / "modele_dos.glb")
    resume = modele3d.resume_dos(r)
    assert resume["alertes"] == [] and resume["raisons"] == ["dos délavé"] and resume["reste"] == []
    # 3) Repeint une deuxième fois : le script relit le modèle du moteur, pas le modèle déjà repeint.
    lus, faux_lancer = [], modele3d.lancer
    monkeypatch.setattr(modele3d, "lancer", lambda cmd, *a, **k: (lus.append(octets(cmd[8])), faux_lancer(cmd, *a, **k))[1])
    modele3d.peindre_dos(glb, image)
    monkeypatch.setattr(modele3d, "lancer", faux_lancer)
    assert lus == [du_moteur] and octets(str(d / "modele_avant_dos.glb")) == du_moteur
    # Annulé pendant la peinture d'un modèle déjà repeint : rien ne bouge, le modèle en place reste le repeint (la
    # fiche du sujet dit toujours « Dos repeint », elle dit vrai).
    from noyau.outils import Annule
    repeint = octets(glb)

    def annuler(cmd, *a, **k):
        raise Annule("demande annulée")
    monkeypatch.setattr(modele3d, "lancer", annuler)
    with pytest.raises(Annule):
        modele3d.peindre_dos(glb, image, "toujours")
    monkeypatch.setattr(modele3d, "lancer", faux_lancer)
    assert octets(glb) == repeint and octets(str(d / "modele_avant_dos.glb")) == du_moteur
    # 4) Ce qui reste à regarder : un dos encore différent après peinture.
    etat["dos"] = {"fait": True, "repeint": True, "dos_avant": jure, "dos_apres": jure,
                   "parts": {"vue": 0.4, "vues": 0.0, "miroir": 0.1, "moteur": 0.2, "recolore": 0.3}}
    alertes = modele3d.resume_dos(modele3d.peindre_dos(glb, image))["alertes"]
    assert len(alertes) == 1 and "jure encore avec l'avant (dos délavé)" in alertes[0], alertes
    # 5) « jamais » : aucun programme lancé, le modèle du moteur reprend sa place, rien n'est dit.
    n = len(etat["commandes"])
    r = modele3d.peindre_dos(glb, image, "jamais")
    assert len(etat["commandes"]) == n and octets(glb) == du_moteur and not os.path.exists(d / "modele_avant_dos.glb")
    assert r["fait"] is False and modele3d.resume_dos(r)["alertes"] == []
    # 6) Mesure impossible (silhouette trop différente, script en panne…) : le modèle reste, la demande le dit.
    etat["dos"] = None
    r = modele3d.peindre_dos(glb, image)
    assert r["fait"] is False and r["non_fait"] == "silhouette trop différente" and octets(glb) == du_moteur
    assert modele3d.resume_dos(r)["alertes"] == [
        "dos : non mesuré (silhouette trop différente) : regarde le dos du modèle"]
    r = modele3d.peindre_dos(glb, str(d / "absente.png"))
    assert r["non_fait"] == "pas d'image de référence" and octets(glb) == du_moteur
    # Une nouvelle forme efface ce que la peinture avait gardé de l'ancienne (sinon l'ancien modèle reviendrait),
    # mais seulement une fois la carte graphique obtenue : annulée dans la file d'attente, elle ne touche à rien.
    etat["dos"] = {"fait": True, "repeint": True, "dos_avant": jure, "dos_apres": coherent}
    modele3d.peindre_dos(glb, image)
    assert os.path.exists(d / "modele_avant_dos.glb")
    monkeypatch.setattr(simulation, "active", lambda: True)

    @contextlib.contextmanager
    def carte_jamais_libre(moteur=None):
        raise Annule("demande annulée dans la file d'attente")
        yield
    with monkeypatch.context() as m:
        m.setattr(modele3d.file, "carte", carte_jamais_libre)
        with pytest.raises(Annule):
            modele3d.forme("spar3d", image, str(d))
    assert octets(str(d / "modele_avant_dos.glb")) == du_moteur and os.path.exists(d / "modele_dos.json")
    modele3d.forme("spar3d", image, str(d))
    assert not os.path.exists(d / "modele_avant_dos.glb") and not os.path.exists(d / "modele_dos.json")
    # La vraie chaîne les retire avec l'ancien modèle, au même moment.
    assert set(modele3d.restes_du_dos(glb)) == {str(d / "modele_avant_dos.glb"), str(d / "modele_dos.glb"),
                                                str(d / "modele_dos.json")}
    # Le réglage : auto par défaut ; « non », 0, false = jamais ; autre chose est refusé (par l'API, avant de lancer).
    assert [modele3d.mode_dos(v) for v in (None, "", "auto", True, "Toujours", "non", 0, False, "jamais")] == [
        "auto", "auto", "auto", "auto", "toujours", "jamais", "jamais", "jamais", "jamais"]
    with pytest.raises(ValueError):
        modele3d.mode_dos("peut-être")


def test_l_image_que_le_moteur_a_lue(tmp_path):
    """Le dos se mesure sur l'image que le moteur 3D a lue : détourée par lui s'il la garde, sinon la référence."""
    from travaux import modele3d
    d, ref = str(tmp_path), str(tmp_path / "reference.png")
    assert modele3d.image_lue(d, ref) == ""
    for nom in ("reference.png", os.path.join("spar3d", "0", "input.png"), "forme.glb.rgba.png"):
        os.makedirs(os.path.dirname(os.path.join(d, nom)), exist_ok=True)
        open(os.path.join(d, nom), "wb").close()
        assert modele3d.image_lue(d, ref) == os.path.join(d, nom)


def test_le_squelette_essaie_d_autres_queues(blender_note):
    """Contrôler, corriger, recontrôler (P-124) : si les animations font moins bien que l'animal d'origine, les autres
    étendues de queue qui déforment peu le modèle sont essayées, et la plus juste est gardée (le blaireau de jonathan
    sur le renard : galop sous le sol de 20 % avec « moyenne », de 3 % avec « courte »)."""
    modele3d, etat, d = blender_note
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    rapport_fichier, mesures_fichier = str(d / "modele_anime_rig.json"), str(d / "modele_anime_animations.json")

    def mesure(sol, origine=0.02):
        return {"animations": {"Walk": {"sol": sol, "flotte": 0.0, "decolle": 0.0, "etire": 0.0}},
                "reference": {"animations": {"Walk": {"sol": origine, "flotte": 0.0, "decolle": 0.0, "etire": 0.0}}}}

    def scripts():
        return [(os.path.basename(c[6]), c[14] if "rigger" in c[6] else "") for c in etat["commandes"]]

    def restes():
        return sorted(f for f in os.listdir(d) if "essai" in f)
    # « longue » déformerait le modèle de 40 % : jamais essayée. « courte » fait mieux : elle est gardée.
    etat.update(queues={"courte": 0.86, "moyenne": 1.01, "longue": 1.40},
                mesures={"moyenne": mesure(0.20), "courte": mesure(0.08)})
    r = modele3d.riguer(glb, "fox", sortie, lacet=0)
    assert scripts() == [("rigger.py", "auto"), ("animations.py", ""), ("rigger.py", "courte"), ("animations.py", "")]
    assert r["queue"] == "courte" and r["etirement"] == 0.86 and restes() == [], restes()
    assert r["essais_queue"] == [{"queue": "moyenne", "etirement": 1.01, "defaut": 0.18},
                                 {"queue": "courte", "etirement": 0.86, "defaut": 0.06}]
    with open(rapport_fichier, encoding="utf-8") as f:
        assert json.load(f) == r, "le rapport écrit est celui de l'essai gardé"
    with open(mesures_fichier, encoding="utf-8") as f:
        assert json.load(f) == mesure(0.08) == r["mesures_animations"]
    assert octets(sortie).endswith(b"queue courte"), "le fichier gardé est celui de l'essai gardé"
    assert modele3d.alertes_rig(r) == [
        "animations : le corps passe sous le sol (Walk 8 %, en part de la hauteur) : le squelette n'a pas les "
        "proportions du modèle, essaie-en un autre"]
    # L'autre étendue fait moins bien : le premier résultat reste, avec la trace de l'essai.
    del etat["commandes"][:]
    etat["mesures"] = {"moyenne": mesure(0.20), "courte": mesure(0.30)}
    r = modele3d.riguer(glb, "fox", sortie, lacet=0)
    assert r["queue"] == "moyenne" and [e["defaut"] for e in r["essais_queue"]] == [0.18, 0.28] and restes() == []
    assert octets(sortie).endswith(b"queue moyenne")
    with open(mesures_fichier, encoding="utf-8") as f:
        assert json.load(f) == mesure(0.20)
    # Un gain trop petit (moins de 2 % de la hauteur) ne change rien non plus.
    etat["mesures"] = {"moyenne": mesure(0.20), "courte": mesure(0.19)}
    assert modele3d.riguer(glb, "fox", sortie, lacet=0)["queue"] == "moyenne"
    # L'essai d'une autre étendue échoue : le premier résultat reste entier, l'échec est noté.
    etat.update(mesures={"moyenne": mesure(0.20), "courte": mesure(0.08)}, echec="courte")
    r = modele3d.riguer(glb, "fox", sortie, lacet=0)
    assert r["queue"] == "moyenne" and octets(sortie).endswith(b"queue moyenne") and restes() == []
    assert r["essais_queue"][1] == {"queue": "courte", "etirement": 0.86,
                                    "erreur": "squelette : poids impossibles avec cette queue"}
    # Pas de défaut de plus que l'animal d'origine (lui aussi passe un peu sous le sol) : un seul passage.
    del etat["commandes"][:]
    etat.update(mesures={"moyenne": mesure(0.20, origine=0.17)}, echec="")
    r = modele3d.riguer(glb, "fox", sortie, lacet=0)
    assert scripts() == [("rigger.py", "auto"), ("animations.py", "")] and "essais_queue" not in r
    assert modele3d.alertes_rig(r) == []


def test_un_squelette_rate_ne_laisse_pas_de_faux_resultat(blender_note):
    modele3d, etat, d = blender_note
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    # Le script s'arrête en erreur APRÈS avoir écrit un fichier (ou un vieux fichier traîne) : pas de « RIG OK ».
    etat["sortie"] = "Blender 5.3\nERREUR RIG : 12 sommets sans poids sur 300\nBlender quit"
    with pytest.raises(RuntimeError) as e:
        modele3d.riguer(glb, "fox", sortie)
    assert str(e.value) == "squelette : 12 sommets sans poids sur 300" and not os.path.exists(sortie)
    etat.update(sortie="RIG OK {}", ecrire=False)
    simulation.ecrire_glb(sortie)  # résultat d'un essai précédent
    with pytest.raises(RuntimeError):
        modele3d.riguer(glb, "fox", sortie)
    assert not os.path.exists(sortie), "le fichier d'un essai précédent ne passe pas pour le nouveau squelette"
    with pytest.raises(RuntimeError) as e:
        modele3d.riguer(glb, "licorne", sortie)
    assert "squelette « licorne » introuvable sur ce PC" in str(e.value) and "licorne_copie.glb" in str(e.value)
    with pytest.raises(ValueError) as e:
        modele3d.riguer(glb, "fox", glb)
    assert "écrasé par son propre rig" in str(e.value) and os.path.exists(glb)


def test_un_squelette_introuvable_garde_l_ancien_resultat(blender_note):
    """Le squelette demandé n'est pas sur ce PC : l'erreur arrive AVANT d'effacer quoi que ce soit, le squelette
    posé à l'essai précédent reste là."""
    modele3d, etat, d = blender_note
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    modele3d.riguer(glb, "fox", sortie)
    avant, rapport = octets(sortie), octets(str(d / "modele_anime_rig.json"))
    with pytest.raises(RuntimeError) as e:
        modele3d.riguer(glb, "licorne", sortie)
    assert "introuvable sur ce PC" in str(e.value) and len(etat["commandes"]) == 2, "Blender n'est même pas lancé"
    assert octets(sortie) == avant and octets(str(d / "modele_anime_rig.json")) == rapport


def test_le_sens_deja_connu_n_est_pas_recalcule_sans_image(blender_note, monkeypatch):
    """Une demande de squelette sur un modèle de la Galerie, sans image : le sens lu autrefois sur l'image de
    référence est gardé. Avant, il était recalculé à l'aveugle : orientations.py effaçait l'entrée et la remplaçait
    par le lacet 0 « par défaut », le squelette était posé au jugé et la Galerie perdait le bon sens du modèle."""
    modele3d, _, d = blender_note
    from noyau.config import C
    from noyau.stockage import ecrire_json
    glb, image = simulation.ecrire_glb(str(d / "galerie.glb")), str(d / "reference.png")
    fichier, appels = os.path.join(C["nuit"], "orientations.json"), []
    ancien = octets(fichier) if os.path.exists(fichier) else None
    monkeypatch.setattr(modele3d, "orienter", lambda f, i="": appels.append((f, i)))
    try:
        os.makedirs(C["nuit"], exist_ok=True)
        ecrire_json(fichier, {glb: {"lacet": 90.0, "source": "image"}})
        assert modele3d.lacet_connu(glb, "") == (90.0, "image") and appels == []
        assert modele3d.lacet_connu(glb, str(d / "absente.png")) == (90.0, "image") and appels == []
        # Avec une image qui existe, il est recalculé (elle a pu changer) ; sans rien de connu, il est calculé.
        with open(image, "wb") as f:
            f.write(b"png")
        modele3d.lacet_connu(glb, image)
        assert appels == [(glb, image)]
        ecrire_json(fichier, {})
        assert modele3d.lacet_connu(glb, "") == (None, "") and appels[-1] == (glb, "")
        # Un lacet 0 « par défaut » ou déduit d'un ancien squelette ne compte pas comme un sens connu.
        ecrire_json(fichier, {glb: {"lacet": 0.0, "source": "défaut"}})
        assert modele3d.lacet_connu(glb, "") == (None, "")
        # Le modèle a été remplacé après le calcul : le sens connu était celui de l'ancien, il est recalculé.
        ecrire_json(fichier, {glb: {"lacet": 90.0, "source": "image"}})
        plus_tard = os.path.getmtime(fichier) + 5
        os.utime(glb, (plus_tard, plus_tard))
        del appels[:]
        modele3d.lacet_connu(glb, "")
        assert appels == [(glb, "")]
    finally:
        if ancien is None:
            os.remove(fichier)
        else:
            with open(fichier, "wb") as f:
                f.write(ancien)


def test_la_commande_de_la_finition_et_des_alertes(blender_note):
    modele3d, etat, d = blender_note
    glb = simulation.ecrire_glb(str(d / "modele.glb"))
    etat["sortie"] = "FINITION OK {}"
    sortie, rapport = modele3d.finir(glb, "creature", "3", lacet=90.0)
    cmd = etat["commandes"][-1]
    assert cmd[6] == os.path.join(ATELIER, "finition", "finition_jeu.py")
    assert cmd[8:] == [glb, sortie, str(d / "modele_jeu_rapport.json"), "creature", "--etage", "3", "--lacet", "90.0"]
    assert rapport["apres"]["triangles"] == 12
    sortie, _ = modele3d.finir(glb, "decor")
    assert "--lacet" not in etat["commandes"][-1] and "--etage" not in etat["commandes"][-1]
    etat["sortie"] = "Traceback (most recent call last):\nValueError: texture absente"
    with pytest.raises(RuntimeError) as e:
        modele3d.finir(glb, "creature")
    assert "texture absente" in str(e.value) and not os.path.exists(sortie)
    # Les alertes du rapport du squelette.
    assert modele3d.alertes_rig({}) == [] and modele3d.alertes_rig({"sens": {"verifie": True}, "etirement": 1.2}) == []
    assert "tassé en longueur (× 0.50)" in modele3d.alertes_rig({"etirement": 0.5})[0]
    assert "poids automatiques en échec" in modele3d.alertes_rig({"poids": {"methode": "automatique + transfert (repli)"}})[0]
    assert modele3d.alertes_rig({"poids": {"methode": "automatique + voisins"}}) == [], "quelques sommets complétés : normal"


# ---------------------------------------------------------------- contrôle des trous (sans Blender)
def _glb(fichier, points, triangles):
    """Un .glb minimal : une liste de points et de triangles, rien d'autre."""
    import struct
    pos = b"".join(struct.pack("<3f", *p) for p in points)
    ind = struct.pack(f"<{len(triangles) * 3}H", *[i for t in triangles for i in t])
    ind += b"\0" * (-len(ind) % 4)
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
         "nodes": [{"mesh": 0, "scale": [2, 2, 2]}],
         "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]}],
         "buffers": [{"byteLength": len(pos) + len(ind)}],
         "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": len(pos)},
                         {"buffer": 0, "byteOffset": len(pos), "byteLength": len(triangles) * 6}],
         "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(points), "type": "VEC3"},
                       {"bufferView": 1, "componentType": 5123, "count": len(triangles) * 3, "type": "SCALAR"}]}
    texte = json.dumps(g).encode()
    texte += b" " * (-len(texte) % 4)
    with open(fichier, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(pos) + len(ind)))
        f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte)
        f.write(struct.pack("<II", len(pos) + len(ind), 0x004E4942) + pos + ind)
    return str(fichier)


def _cube_coupe(sans=()):
    """Un cube dont chaque face a ses propres sommets (comme un .glb coupé aux coutures de texture)."""
    points, triangles = [], []
    for axe in range(3):
        for cote in (0.0, 1.0):
            if (axe, cote) in sans:
                continue
            u, v = [k for k in range(3) if k != axe]
            coins = []
            for a, b in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = [0.0, 0.0, 0.0]
                p[axe], p[u], p[v] = cote, a, b
                coins.append(p)
            n = len(points)
            points += coins
            triangles += [(n, n + 1, n + 2), (n, n + 2, n + 3)]
    return points, triangles


def test_le_controle_compte_les_trous_pas_les_coutures(tmp_path):
    """Chaque résultat 3D est contrôlé : un modèle déchiré est signalé, des sommets doublés aux coutures non."""
    ferme = _glb(tmp_path / "ferme.glb", *_cube_coupe())
    assert controle.trous(ferme) == {"bords_ouverts": 0, "bords_longueur": 0.0}
    r = controle.resultat("modele3d", {"glb": ferme})
    assert r["ok"] and r["details"]["modele"]["mesures"]["bords_ouverts"] == 0
    # Une face en moins : un trou carré, 4 arêtes de la taille du modèle.
    ouvert = _glb(tmp_path / "ouvert.glb", *_cube_coupe(sans={(2, 1.0)}))
    assert controle.trous(ouvert) == {"bords_ouverts": 4, "bords_longueur": 4.0}
    r = controle.resultat("modele3d", {"glb": ouvert})
    troue = [a for a in r["alertes"] if "troué" in a]  # (ce cube de 10 triangles est aussi dit « presque vide »)
    assert not r["ok"] and len(troue) == 1 and troue[0].startswith("modele : modèle troué : 4 bords ouverts")
    # Un petit trou (un triangle retiré sur une face finement découpée) ne déclenche pas l'alerte.
    points, triangles = _cube_coupe()
    points += [[0.5, 0.5, 1.0], [0.52, 0.5, 1.0], [0.5, 0.52, 1.0]]
    petit = _glb(tmp_path / "petit.glb", points, triangles + [(24, 25, 26)])
    t = controle.trous(petit)
    assert t["bords_ouverts"] == 3 and t["bords_longueur"] < 0.1
    assert controle.resultat("modele3d", {"glb": petit})["ok"]
    # Un fichier illisible ou sans géométrie lisible : pas de mesure, pas de plantage.
    (tmp_path / "faux.glb").write_bytes(b"glTF" + b"\0" * 40)
    assert "bords_ouverts" not in controle.resultat("modele3d", {"glb": str(tmp_path / "faux.glb")})["details"]["modele"]["mesures"]
    assert controle.resultat("modele3d", {"glb": simulation.ecrire_glb(str(tmp_path / "simu.glb"), parties=("yeux",))})["ok"]


def test_les_alertes_des_animations():
    """Mesures des animations (SUIVI P-124) : ce qui dépasse l'animal d'origine du squelette devient une alerte, au
    plus fort d'abord ; un défaut que l'animal d'origine a déjà dans la même animation n'en est pas une."""
    from travaux import modele3d
    ref = {"animations": {"Death": {"sol": 0.11, "flotte": 0.0, "etire": 0.0}, "Walk": {"sol": 0.015, "flotte": 0.0, "etire": 0.0},
                          "Idle": {"sol": 0.0, "flotte": 0.0, "etire": 0.0}}}
    propre = {"animations": {"Death": {"sol": 0.13, "flotte": 0.0, "etire": 0.004}, "Walk": {"sol": 0.03, "flotte": 0.0, "etire": 0.0},
                             "Idle": {"sol": 0.0, "flotte": 0.01, "etire": 0.0}}, "reference": ref}
    assert modele3d.alertes_animations(propre) == [], "« Death » couché passe déjà sous le sol chez l'animal d'origine"
    mauvais = {"animations": {"Death": {"sol": 0.25, "flotte": 0.0, "etire": 0.006}, "Walk": {"sol": 0.14, "flotte": 0.0, "etire": 0.021},
                              "Idle": {"sol": 0.0, "flotte": 0.38, "etire": 0.0}}, "reference": ref}
    sol, flotte, etire = modele3d.alertes_animations(mauvais)
    assert sol.startswith("animations : le corps passe sous le sol (Death 25 %, Walk 14 %, en part de la hauteur)")
    assert flotte == "animations : le modèle ne touche pas le sol (Idle 38 %, en part de la hauteur)"
    assert etire.startswith("animations : maillage étiré (Walk 2,1 % des arêtes)")
    # Sans animal d'origine, les mesures comptent telles quelles ; plus de quatre animations : le reste est compté.
    seul = {"animations": {f"A{k}": {"sol": 0.06 + k / 100, "flotte": 0.0, "etire": 0.0} for k in range(6)}}
    assert modele3d.alertes_animations(seul)[0].startswith(
        "animations : le corps passe sous le sol (A5 11 %, A4 10 %, A3 9 %, A2 8 % et 2 autre(s), en part")
    # Une mesure impossible se dit, et ne coûte pas le squelette ; pas de mesure du tout (simulation) : rien.
    assert modele3d.alertes_animations({"non_mesure": "Blender introuvable"}) == ["animations : non mesurées (Blender introuvable)"]
    assert modele3d.alertes_animations(None) == [] and modele3d.alertes_animations({}) == []
    assert modele3d.alertes_rig({"sens": {"verifie": True}, "etirement": 1.0, "mesures_animations": mauvais})[0] == sol
    # Un saut ne touche pas le sol, exprès : ce n'est pas une alerte (le recalage au sol garde sa hauteur).
    saut = {"animations": {"Gallop_Jump": {"sol": 0.0, "flotte": 0.07, "etire": 0.0}, "Jump_Loop": {"sol": 0.0, "flotte": 0.3, "etire": 0.0}}}
    assert modele3d.alertes_animations(saut) == []
    # La queue qui passe sous le sol alors que le corps est juste : dit à part, et seulement si elle dépasse à la fois
    # le corps et la queue de l'animal d'origine.
    ref_q = {"animations": {"Walk": {"sol": 0.01, "queue": 0.02}, "Attack": {"sol": 0.0, "queue": 0.30}}}
    queue = {"animations": {"Walk": {"sol": 0.02, "queue": 0.19, "flotte": 0.0, "etire": 0.0},
                            "Attack": {"sol": 0.02, "queue": 0.33, "flotte": 0.0, "etire": 0.0},
                            "Death": {"sol": 0.02, "queue": 0.058, "flotte": 0.0, "etire": 0.0}}, "reference": ref_q}
    assert modele3d.alertes_animations(queue) == [
        "animations : la queue passe sous le sol (Walk 19 %, en part de la hauteur) : le corps et les pattes sont "
        "justes, c'est la queue du modèle qui est plus basse que celle du squelette"]


def test_le_sens_mesure_par_le_script_du_dos_passe_avant_la_silhouette(blender_note, monkeypatch, tmp_path):
    """Les modèles SPAR3D du PC avaient leurs vues « face » et « dos » échangées (01/12) : le sens lu par la seule
    silhouette se trompait d'un demi-tour. Quand le script du dos a mesuré l'avant du modèle (plan de symétrie, côté
    de la caméra de l'image) et le dit sûr, c'est ce sens qui sert ; une correction faite à la main passe devant ;
    un sens pas sûr (image de profil) laisse l'ancienne façon."""
    modele3d, _, d = blender_note
    from noyau.config import C
    from noyau.stockage import ecrire_json
    monkeypatch.setitem(C, "nuit", str(tmp_path / "nuit"))
    os.makedirs(C["nuit"])
    cache, manuel = os.path.join(C["nuit"], "orientations.json"), os.path.join(C["nuit"], "orientations_manuelles.json")
    glb, image, appels = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "reference.png"), []
    with open(image, "wb") as f:
        f.write(b"png")
    rapport = modele3d.restes_du_dos(glb)[2]

    def orienter(fichier, image="", avant=None):  # comme orientations.py : --avant passe avant la silhouette
        appels.append((fichier, image, avant))
        ecrire_json(cache, {fichier: {"lacet": avant, "source": "image", "par": "symétrie"} if avant is not None
                            else {"lacet": 20.0, "source": "image"}})
    monkeypatch.setattr(modele3d, "orienter", orienter)
    assert modele3d.avant_du_dos(glb) is None and modele3d.avant_du_dos("") is None
    assert modele3d.lacet_connu(glb, image) == (20.0, "image") and appels == [(glb, image, None)]
    # Le dos est mesuré : l'avant du modèle est à 141 degrés, loin de ce que disait la silhouette.
    ecrire_json(rapport, {"fait": True, "avant": {"lacet": 141.0, "symetrie": 0.44, "angle_camera": 60.0, "sur": True}})
    assert modele3d.avant_du_dos(glb) == 141.0
    assert modele3d.lacet_connu(glb, image) == (141.0, "image") and appels[-1] == (glb, "", 141.0)
    assert modele3d.lacet_connu(glb, image) == (141.0, "image") and len(appels) == 2, "déjà noté : pas recalculé"
    # Une nouvelle mesure (dos repeint depuis une autre image) change le sens : il est noté de nouveau.
    ecrire_json(rapport, {"fait": True, "avant": {"lacet": -39.0, "sur": True}})
    assert modele3d.lacet_connu(glb, "") == (-39.0, "image") and appels[-1] == (glb, "", -39.0)
    # Image de profil, ou dos pas mesuré : le sens du script n'est pas pris, la silhouette reprend la main.
    for pas_sur in ({"fait": True, "avant": {"lacet": -39.0, "sur": False}}, {"fait": False, "non_fait": "aucun sujet",
                                                                              "avant": {"lacet": 5.0, "sur": True}}):
        ecrire_json(rapport, pas_sur)
        assert modele3d.avant_du_dos(glb) is None
        assert modele3d.lacet_connu(glb, image) == (20.0, "image") and appels[-1] == (glb, image, None)
    # Sans image, un sens « par symétrie » resté dans le cache n'est plus celui de la mesure : il est recalculé.
    ecrire_json(cache, {glb: {"lacet": -39.0, "source": "image", "par": "symétrie"}})
    assert modele3d.lacet_connu(glb, "") == (20.0, "image") and appels[-1] == (glb, "", None)
    # La correction faite à la main dans la Galerie passe devant la mesure.
    ecrire_json(rapport, {"fait": True, "avant": {"lacet": 141.0, "sur": True}})
    ecrire_json(manuel, {glb: {"lacet": 90.0}})
    assert modele3d.lacet_connu(glb, image) == (90.0, "manuel")


def test_orientations_note_l_avant_mesure(tmp_path):
    """orientations.py --avant : le sens mesuré par le script du dos est rangé tel quel dans le cache de la Galerie
    (source « image », par « symétrie »), sans caler de silhouette."""
    import subprocess
    import sys
    from conftest import ecrire_config, port_libre
    config = ecrire_config(str(tmp_path), port_libre())
    glb = simulation.ecrire_glb(str(tmp_path / "modele.glb"))
    r = subprocess.run([sys.executable, os.path.join(ATELIER, "orientations.py"), "--fichier", glb, "--avant", "141.04"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=120,
                       env=dict(os.environ, ATELIER_CONFIG=config, PYTHONIOENCODING="utf-8"))
    assert r.returncode == 0, r.stdout + r.stderr
    with open(os.path.join(str(tmp_path), "nuit_3d", "orientations.json"), encoding="utf-8") as f:
        note = json.load(f)[glb]
    assert note == {"tangage": 0.0, "lacet": 141.0, "source": "image", "par": "symétrie"}, note
