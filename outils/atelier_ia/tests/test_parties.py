"""Le travail « parties » (PartCrafter, HoloPart, « Régénérer avec un prompt ») passe par la file comme les autres :
une seule génération sur la carte, étapes reprenables, demandes mal écrites refusées tout de suite. En simulation,
les deux moteurs sont remplacés par de faux moteurs qui écrivent de vrais .glb ; l'essai réel se fait sur le PC."""
import json
import os

import pytest

from conftest import Refus
from noyau import controle

PAGE = {"origine": "page"}
BELIER = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen", "description": "un bélier aux cornes de fer"}
ETAPES = ["prompt", "image", "3d", "parties", "squelette", "finition", "carte"]


def sujet_de(chemin):
    with open(chemin, encoding="utf-8") as f:
        return json.load(f)


def test_partcrafter_puis_holopart(atelier):
    image = atelier.reussir("image", **PAGE, params={"description": "un bélier"})["resultat"]["images"][0]
    t = atelier.reussir("parties", params={"moteur": "partcrafter", "image": image, "nombre_parties": 5})
    assert t["modele"] == "partcrafter" and t["origine"] == "Claude"
    r = t["resultat"]
    assert controle.modele(r["glb"])["mesures"]["materiaux"] == 5, "une matière par partie demandée"
    assert len(r["rapport"]["parties"]) == 5 and os.path.exists(r["vues"])
    assert "PartCrafter : 5 parties" in t["message"]
    # HoloPart complète chaque partie d'un modèle déjà découpé.
    t2 = atelier.reussir("parties", params={"moteur": "holopart", "glb": r["glb"]})
    assert t2["modele"] == "holopart" and controle.modele(t2["resultat"]["glb"])["mesures"]["materiaux"] == 5
    # Par la ligne de commande, comme l'écrit le README.
    code, r3, err = atelier.cli("demande", "parties", "--param", "moteur=partcrafter", "--param", f"image={image}",
                                "--param", "nombre_parties=3", "--attendre")
    assert code == 0 and r3["resultats"][0]["etat"] == "fini", err


def test_regenerer_une_partie_d_un_sujet(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, criteres=BELIER, plan={"etapes": ETAPES})
    fichier = t["resultat"]["resultat"]
    avant = sujet_de(fichier)
    ident, decoupe = avant["ident"], avant["etapes"]["parties"]["glb"]
    with open(decoupe, "rb") as f:
        ancienne = f.read()
    t2 = atelier.reussir("parties", **PAGE, params={"moteur": "regenerer", "ident": ident, "partie": "sabots",
                                                    "prompt": "iron hooves", "couleur": "#404040"})
    assert "sabots" in t2["message"] and t2["resultat"]["glb"] == decoupe and t2["cle_galerie"] == "3d:" + ident
    apres = sujet_de(fichier)
    brique = apres["etapes"]["parties"]
    assert brique["regenerations"][0]["partie"] == "sabots" and brique["regenerations"][0]["prompt"] == "iron hooves"
    assert "PartCrafter (sabots)" in brique["outil"]
    version = apres["versions"]["parties"][0]
    with open(version["glb"], "rb") as f:
        assert f.read() == ancienne, "l'ancienne découpe est gardée avec son fichier"
    with open(decoupe, "rb") as f:
        assert f.read() != ancienne, "la nouvelle découpe a pris la place de l'ancienne"
    assert controle.modele(decoupe)["ok"]
    assert "à refaire" in apres["etapes"]["finition"]["perime"], "la finition était bâtie sur l'ancienne découpe"
    assert apres["etapes"]["carte"] == avant["etapes"]["carte"], "le reste du sujet n'a pas bougé"


@pytest.mark.parametrize("params, raison", [
    ({"moteur": "magique"}, "moteur de parties inconnu"),
    ({"moteur": "partcrafter"}, "il faut une image"),
    ({"moteur": "partcrafter", "image": "absente.png"}, "absente.png"),
    ({"moteur": "holopart"}, "il faut un modèle par parties"),
    ({"moteur": "regenerer", "ident": "tout_inconnu", "partie": "yeux", "prompt": "amber eyes"}, "introuvable"),
    ({"moteur": "regenerer", "ident": "tout_inconnu", "partie": "yeux"}, "il manque params.prompt"),
    ({"moteur": "regenerer", "ident": "x", "partie": "../yeux", "prompt": "a"}, "partie :"),
])
def test_demandes_de_parties_refusees_avant_la_file(atelier, params, raison):
    avant = len(atelier.appel("GET", "/api/file"))
    with pytest.raises(Refus) as e:
        atelier.demander("parties", params=params)
    assert e.value.code == 400 and raison in e.value.detail
    assert len(atelier.appel("GET", "/api/file")) == avant


def test_nombre_de_parties_borne_et_sujet_sans_parties(atelier):
    image = atelier.reussir("image", **PAGE, params={"description": "un tabouret"})["resultat"]["images"][0]
    with pytest.raises(Refus) as e:
        atelier.demander("parties", params={"moteur": "partcrafter", "image": image, "nombre_parties": 40})
    assert "entre 2 et 16" in e.value.detail
    t = atelier.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "carte"]},
                        criteres={"nature": "objet", "mouvement": "immobile", "description": "un tabouret"})
    with pytest.raises(Refus) as e:
        atelier.demander("parties", params={"moteur": "regenerer", "ident": sujet_de(t["resultat"]["resultat"])["ident"],
                                            "partie": "pieds", "prompt": "carved legs"})
    assert "lance d'abord la brique « Parties »" in e.value.detail


def test_la_carte_n_est_tenue_que_par_une_generation_a_la_fois(atelier_neuf):
    """PartCrafter et une image demandés ensemble : le faux moteur lève une erreur si deux générations se
    chevauchent sur la carte (simulation._sur_la_carte)."""
    s = atelier_neuf(delai=0.2).demarrer()
    image = s.reussir("image", **PAGE, params={"description": "une amphore"})["resultat"]["images"][0]
    ids = [s.demander("parties", attendre=False, params={"moteur": "partcrafter", "image": image})["id"],
           s.demander("image", attendre=False, **PAGE, params={"description": "une jarre"})["id"],
           s.demander("parties", attendre=False, params={"moteur": "partcrafter", "image": image, "nombre_parties": 3})["id"]]
    for i in ids:
        t = s.attendre(i)
        assert t["etat"] == "fini", t["message"]
