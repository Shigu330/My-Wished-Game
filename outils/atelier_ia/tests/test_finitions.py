"""Petites remarques de la relecture croisée et des essais du PC (SUIVI P-131), en simulation. Chaque test échoue
sans sa correction. Lancement : python -m pytest outils/atelier_ia/tests/test_finitions.py -q"""
import json

from test_chaine3d import BELIER, ETAPES, PAGE, sujet_de

CLAUDE = {"origine": "Claude"}




def test_une_serie_ne_refait_pas_la_suite_sans_le_demander(atelier):
    """Vu sur le PC (première passe de régénération) : « refaire le prompt » par l'API refaisait toute la suite par
    défaut, et 13 sujets d'une série avaient refait leur 3D pour rien. Hors de la page, la suite se demande ; la
    réponse dit quelles briques seront refaites, et ce sont bien celles-là."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un bouquetin"), plan={"etapes": ETAPES})
    ident = sujet_de(t)["ident"]
    glb_3d = sujet_de(t)["etapes"]["3d"]["glb"]
    r = atelier.appel("POST", "/api/demandes", dict(CLAUDE, type="tout_en_un", reprendre=ident, etapes=["prompt"]))
    assert r["briques"] == ["prompt"] and r["suite"] is False, r
    t2 = atelier.attendre(r["id"])
    assert t2["etat"] == "fini" and sujet_de(t2)["etapes"]["3d"]["glb"] == glb_3d, "la 3D n'a pas été refaite"
    assert "versions" not in sujet_de(t2) or "3d" not in sujet_de(t2)["versions"]
    # Demandée, la suite part, et la réponse l'annonce avant.
    r = atelier.appel("POST", "/api/demandes", dict(CLAUDE, type="tout_en_un", reprendre=ident, etapes=["squelette"],
                                                     suite=True))
    assert r["briques"] == ["squelette", "finition"] and r["suite"] is True
    assert atelier.attendre(r["id"])["etat"] == "fini"
    # Le bouton de la page garde son comportement : il dit lui-même « seule » ou « avec la suite ».
    r = atelier.appel("POST", "/api/demandes", dict(PAGE, type="tout_en_un", reprendre=ident, etapes=["squelette"]))
    assert r["briques"] == ["squelette", "finition"] and r["suite"] is True
    assert atelier.attendre(r["id"])["etat"] == "fini"
    # En ligne de commande : --suite.
    code, r, err = atelier.cli("demande", "tout-en-un", "--reprendre", ident, "--etapes", "squelette", "--suite")
    assert code == 0 and r["briques"] == ["squelette", "finition"], err
    atelier.attendre(r["id"])


def test_la_suite_suit_les_etapes_du_plan_demande(atelier):
    """V37 sur le PC : « refaire avec la suite » refaisait la finition alors que `plan_modifie.etapes` ne la
    contenait pas. La suite se limite aux étapes du plan quand la demande les donne, sinon à celles du sujet."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un isard"), plan={"etapes": ETAPES})
    ident = sujet_de(t)["ident"]
    fin = sujet_de(t)["etapes"]["finition"]["glb"]
    plan = ["prompt", "image", "3d", "squelette", "carte"]
    r = atelier.appel("POST", "/api/demandes", dict(PAGE, type="tout_en_un", reprendre=ident, etapes=["3d"],
                                                     plan_modifie={"etapes": plan}))
    assert r["briques"] == ["3d", "squelette"], r
    t2 = atelier.attendre(r["id"])
    assert t2["etat"] == "fini", t2.get("message")
    et = sujet_de(t2)["etapes"]
    assert et["finition"]["glb"] == fin and "à refaire" in et["finition"]["perime"], "finition pas refaite, périmée"
    # Sans étapes données, la suite prend ce que le sujet a : un sujet sans finition n'en reçoit pas.
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un mouflon corse"),
                        plan={"etapes": ["prompt", "image", "3d", "squelette", "carte"]})
    ident = sujet_de(t)["ident"]
    r = atelier.appel("POST", "/api/demandes", dict(PAGE, type="tout_en_un", reprendre=ident, etapes=["3d"]))
    assert r["briques"] == ["3d", "squelette"], r
    assert "finition" not in sujet_de(atelier.attendre(r["id"]))["etapes"]


def test_recolorer_une_partie_perime_le_squelette_et_la_finition(atelier):
    """Recolorer une partie change le modèle découpé ; le squelette et la finition, bâtis sur l'ancien, gardaient
    l'ancienne couleur sans le dire. Ils sont maintenant marqués « à refaire », et la Galerie montre les parties
    recolorées."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un chevreuil"), plan={"etapes": ETAPES})
    ident = sujet_de(t)["ident"]
    r = atelier.clic(f"/tout_en_un/{ident}/partie", {"projet": "pacte_de_cendre", "partie": "yeux", "couleur": "#ffaa00"})
    assert r["ok"] and r["perimees"] == ["squelette", "finition"]
    et = sujet_de(t)["etapes"]
    assert "« Parties (" in et["squelette"]["perime"] and "à refaire" in et["finition"]["perime"]
    e = next(x for x in atelier.appel("GET", "/api/galerie?type=tout-en-un") if x["cle"] == "3d:" + ident)
    assert not e["anime"], "la Galerie montre le modèle découpé recoloré, plus l'ancien modèle animé"


def lancer_texte_du_sens(cas):
    """La fonction texteDuSens de la page du sujet, lancée par Node sur chaque cas (pas de navigateur)."""
    import os
    import re
    import shutil
    import subprocess
    import pytest
    from conftest import ATELIER
    node = shutil.which("node")
    if not node:
        pytest.skip("Node absent : la fonction de la page ne peut pas être lancée seule")
    with open(os.path.join(ATELIER, "statique", "tout_en_un.html"), encoding="utf-8") as f:
        page = f.read()
    code = re.search(r"const ORIGINES_SENS = .*?// fin de texteDuSens", page, re.S).group(0)
    script = code + "\nconsole.log(JSON.stringify(" + json.dumps(cas) + ".map(texteDuSens)));"
    r = subprocess.run([node, "-e", script], capture_output=True, text=True, encoding="utf-8")
    assert r.returncode == 0, r.stderr
    return json.loads(r.stdout)


def test_page_du_sujet_dit_d_ou_vient_le_sens_et_l_etirement():
    """P-131 : la page écrivait « lu sur l'image de référence » même quand le sens venait d'une correction à la main
    dans la Galerie, et « Modèle allongé × N » même pour N sous 1 (le modèle était raccourci)."""
    base = {"glb": "x.glb", "source": "parties"}
    textes = lancer_texte_du_sens([
        dict(base, sens={"source": "lacet", "verifie": True, "origine": "manuel"}),
        dict(base, sens={"source": "lacet", "verifie": True, "origine": "image", "retourne": True}, etirement=1.18),
        dict(base, sens={"source": "lacet", "verifie": True, "origine": "jeu"}, etirement=1.0),
        dict(base, sens={"source": "lacet", "verifie": True}, etirement=0.9),
        dict(base, sens={"source": "supposition", "verifie": False}),
        {"glb": ""},
    ])
    assert textes[0].startswith("Sens tête / queue corrigé à la main dans la Galerie.") and "image" not in textes[0]
    assert textes[1].startswith("Sens tête / queue lu sur l'image de référence, puis retourné à ta demande.")
    assert textes[1].endswith("Modèle allongé × 1.18 pour tenir sur le squelette.")
    assert "repris de la fiche du modèle dans le jeu" in textes[2] and "×" not in textes[2]
    assert "donné dans la demande" in textes[3] and "raccourci × 0.90" in textes[3] and "allongé" not in textes[3]
    assert textes[4].startswith("Sens tête / queue supposé.") and textes[5] == ""


def test_decouper_en_parties_seulement_propose_quand_il_y_a_une_suite():
    """P-131 : le bouton « Découper en parties » refaisait toujours la suite. Quand un squelette ou une finition
    existe, la page propose aussi « Découper seulement » (sans la suite), et n'annonce la suite que dans ce cas."""
    import os
    from conftest import ATELIER
    with open(os.path.join(ATELIER, "statique", "tout_en_un.html"), encoding="utf-8") as f:
        page = f.read()
    ligne = next(x for x in page.splitlines() if "refaire('parties', true)" in x)
    assert "refaire('parties', false)" in ligne and "Découper'} seulement" in ligne
    assert ligne.count("(B.squelette || {}).glb || (B.finition || {}).glb") == 2, "suite annoncée seulement s'il y en a une"
