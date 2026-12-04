"""Moteurs inscrits à l'avance pour une carte plus puissante (jonathan, 03/12 : « prévoir aussi des modèles pour
carte graphique plus puissante comme une 4090 »). Rien ne s'installe, ne se télécharge ni ne se lance sans son
accord ; licences claires et commerciales seulement ; les modèles écartés sont refusés.

    python -m pytest outils/atelier_ia/tests/test_cartes_puissantes.py -q"""
import json
import os

import pytest

from conftest import ATELIER

LICENCES_CLAIRES = ("MIT", "Apache 2.0")


def _registre():
    with open(os.path.join(ATELIER, "modeles.json"), encoding="utf-8") as f:
        return json.load(f)


def test_les_moteurs_prepares_sont_eteints_avec_une_licence_claire_et_leur_source():
    d = _registre()
    prepares = {k: m for k, m in d["modeles"].items() if m.get("prepare")}
    assert {"direct3d_s2", "skintokens"} <= set(prepares)
    for k, m in prepares.items():
        assert m["disponible"] is False and m["recommande"] is False, f"{k} : préparé veut dire éteint"
        assert m["licence"] in LICENCES_CLAIRES, f"{k} : licence {m['licence']}"
        assert m["source"].startswith("https://") and m.get("licence_lue"), f"{k} : où et quand la licence a été lue"
        assert m.get("vram_min_go"), f"{k} : la taille de carte demandée"
    # L'installeur ne connaît aucun moteur préparé : rien ne peut se télécharger par lui.
    for nom in os.listdir(os.path.join(ATELIER, "installation")):
        chemin = os.path.join(ATELIER, "installation", nom)
        if os.path.isfile(chemin):
            with open(chemin, encoding="utf-8", errors="replace") as f:
                texte = f.read().lower()
            for k, m in prepares.items():
                assert m["venv"].lower() not in texte, f"{nom} installe {k} alors qu'il n'est que préparé"


def test_les_modeles_ecartes_ne_sont_jamais_utilisables():
    d = _registre()
    assert {"hunyuan3d", "musicgen", "trellis"} <= set(d["interdits"])
    # jonathan, 03/12 : TRELLIS.2 est permis, à condition d'un détourage libre (jamais RMBG-2.0).
    t2 = d["modeles"]["trellis2"]
    assert "trellis2" not in d["interdits"] and t2["prepare"] and t2["vram_min_go"] == 24
    assert "rembg u2net" in t2["detourage"] and "Apache" in t2["detourage"]
    for k, m in d["modeles"].items():
        if k in d["interdits"]:
            assert not m["disponible"] and not m.get("prepare"), f"{k} est écarté"
        for mot in ("hunyuan", "musicgen"):
            assert mot not in (k + m["nom"]).lower()


def test_sur_la_carte_de_12_go_ils_sont_grises_et_refuses(atelier):
    m = atelier.appel("GET", "/api/modeles?type=modele3d")
    assert m["direct3d_s2"]["etat"] == "carte trop petite" and m["direct3d_s2"]["carte_demandee_go"] == 24
    assert "24 Go" in m["direct3d_s2"]["raison"] and m["spar3d"]["etat"] == "utilisable"
    assert m["trellis2"]["etat"] == "carte trop petite" and m["trellis2"]["carte_demandee_go"] == 24
    assert atelier.appel("GET", "/api/modeles?type=squelette")["skintokens"]["etat"] == "carte trop petite"
    for modele, mot in (("direct3d_s2", "préparé pour une carte de 24 Go"), ("trellis2", "préparé pour une carte de 24 Go")):
        with pytest.raises(Exception) as e:
            atelier.appel("POST", "/api/demandes", {"type": "tout_en_un", "projet": "essais_libres", "modele": modele,
                                                    "criteres": {"description": "un renard"}})
        assert e.value.code == 400 and mot in e.value.detail
    mat = atelier.appel("GET", "/api/materiel")
    assert "skintokens" in mat["avec_une_carte_de"]["16"] and "direct3d_s2" in mat["avec_une_carte_de"]["24"]
    assert "direct3d_s2" not in mat["avec_une_carte_de"]["16"] and "step1x3d" in mat["avec_une_carte_de"]["32"]
    assert set(mat["profils"]) == {"petite", "moyenne", "grande"} and "trellis" in mat["interdits"]
    assert "trellis2" not in mat["interdits"] and "trellis2" in mat["avec_une_carte_de"]["24"]


def test_sur_une_carte_de_24_go_ils_attendent_encore_l_accord(atelier_neuf):
    """La détection est automatique, mais une carte assez grande ne suffit pas : pas installé = pas lancé."""
    a = atelier_neuf()
    a.env["ATELIER_SIMULATION_VRAM"] = "24"
    a.demarrer()
    mat = a.appel("GET", "/api/materiel")
    assert mat["vram_go"] == 24 and mat["profil"] == "grande" and mat["avec_une_carte_de"]["24"] == []
    m = a.appel("GET", "/api/modeles?type=modele3d")
    assert m["direct3d_s2"]["etat"] == "préparé" and "accord de jonathan" in m["direct3d_s2"]["raison"]
    assert m["step1x3d"]["etat"] == "carte trop petite" and m["trellis2"]["etat"] == "préparé"
    with pytest.raises(Exception) as e:
        a.appel("POST", "/api/demandes", {"type": "tout_en_un", "projet": "essais_libres", "modele": "direct3d_s2",
                                          "criteres": {"description": "un renard"}})
    assert e.value.code == 400 and "n'est pas disponible" in e.value.detail
