"""La file de l'Atelier : refus des demandes mal formées, lots, priorité à jonathan, une seule génération sur la carte
à la fois, annulation (même en cours), journal par demande, suivi en direct."""
import os
import time

import pytest

from conftest import Refus

PAGE = {"origine": "page"}


def refus(atelier, corps, chemin="/api/demandes"):
    with pytest.raises(Refus) as e:
        atelier.appel("POST", chemin, corps)
    return e.value


# ------------------------------------------------------------------ demandes refusées avec une explication
@pytest.mark.parametrize("corps, mot", [
    ({"type": "hologramme", "params": {"description": "x"}}, "type inconnu"),
    ({"type": "image", "params": {"description": ""}}, "description"),
    ({"type": "image", "projet": "projet_fantome", "params": {"description": "x"}}, "projet inconnu"),
    ({"type": "image", "projet": "../../etc", "params": {"description": "x"}}, "projet inconnu"),
    ({"type": "image", "modele": "spar3d", "categorie": "creature", "params": {"description": "x"}}, "modele3d"),
    ({"type": "image", "modele": "inconnu", "categorie": "creature", "params": {"description": "x"}}, "inconnu"),
    ({"type": "modele3d", "modele": "trellis2", "categorie": "creature", "params": {"description": "x"}}, "préparé pour une carte de 24 Go"),  # trellis2 : préparé depuis le 03/12 (avant : « pas disponible »)
    ({"type": "image", "categorie": "creature", "params": {"description": "x", "nombre": "beaucoup"}}, "nombre"),
    ({"type": "image", "categorie": "creature", "params": {"description": "x", "nombre": 500}}, "entre 1 et 4"),
    ({"type": "image", "categorie": "licorne", "params": {"description": "x"}}, "catégorie inconnue"),
    ({"type": "image", "params": {"description": "x", "prompt_brut": "a fox"}}, "prompt brut refusé"),
    ({"type": "modele3d", "origine": "page", "params": {"image": "/chemin/absent.png"}}, "introuvable"),
    ({"type": "modele3d", "categorie": "creature", "params": {"description": "x", "ident": "../ailleurs"}}, "ident"),
    ({"type": "squelette", "params": {"glb": ""}}, "glb"),
    ({"type": "tout_en_un", "criteres": {"description": ""}}, "description"),
    ({"type": "tout_en_un", "reprendre": "sujet_absent", "etapes": ["sons"]}, "introuvable"),
    ({"type": "image", "params": ["pas", "un", "objet"]}, "objet JSON"),
])
def test_demande_refusee_avec_explication(atelier, corps, mot):
    avant = len(atelier.appel("GET", "/api/file"))
    e = refus(atelier, corps)
    assert e.code == 400 and mot in e.detail, e.detail
    assert len(atelier.appel("GET", "/api/file")) == avant, "une demande refusée ne laisse rien dans la file"


def test_prompt_brut_accepte_seulement_si_voulu(atelier):
    t = atelier.reussir("image", origine="Claude", brut=True, params={"description": "x", "prompt_brut": "a red fox"})
    assert t["params"]["brut"] is True and t["resultat"]["prompt"] == "a red fox"
    t = atelier.reussir("image", origine="Claude", categorie="creature", params={"description": "un renard"})
    assert t["params"]["prompt_assemble"] and t["resultat"]["prompt"].startswith("un renard, ")


def test_identifiants_inconnus(atelier):
    for methode, chemin in (("GET", "/api/demandes/00000000"), ("DELETE", "/api/demandes/00000000"),
                            ("GET", "/api/demandes/00000000/journal"), ("GET", "/api/lots/lot_absent"),
                            ("GET", "/api/comparaisons/cmp_absent"), ("GET", "/tout_en_un/absent")):
        with pytest.raises(Refus) as e:
            atelier.appel(methode, chemin)
        assert e.value.code in (404, 409), chemin
    with pytest.raises(Refus) as e:
        atelier.appel("POST", "/api/validation", {"cle": "image:x.png", "statut": "bof"})
    assert e.value.code == 400 and "statut inconnu" in e.value.detail


# ------------------------------------------------------------------ lots
def test_lot_tout_ou_rien(atelier):
    avant = {t["id"] for t in atelier.appel("GET", "/api/file")}
    e = refus(atelier, {"demandes": [{"type": "image", "categorie": "creature", "params": {"description": "un"}},
                                     {"type": "image", "categorie": "creature", "params": {"description": ""}}]}, "/api/lots")
    assert e.code == 400 and "demande n° 2" in e.detail
    assert {t["id"] for t in atelier.appel("GET", "/api/file")} == avant, "aucune demande du lot refusé ne reste"


def test_lot_suivi_jusqu_au_bilan(atelier):
    demandes = [{"type": "image", "categorie": "creature", "titre": f"bête {k}", "params": {"description": f"bête {k}"}}
                for k in range(4)] + [{"type": "bruitage", "params": {"description": "un souffle", "duree": 1}}]
    r = atelier.appel("POST", "/api/lots", {"demandes": demandes, "projet": "essais_libres"})
    assert r["nombre"] == 5 and r["lot"].startswith("lot_")
    for i in r["ids"]:
        atelier.attendre(i)
    b = atelier.appel("GET", f"/api/lots/{r['lot']}")
    assert b["termine"] and b["reussis"] == 5 and b["echecs"] == 0 and b["avec_alertes"] == 0
    assert all(d["cle_galerie"] for d in b["demandes"]), "le bilan donne la clé de Galerie de chaque résultat"
    assert all(t["origine"] == "lot" and t["projet"] == "essais_libres" for t in map(atelier.attendre, r["ids"]))


# ------------------------------------------------------------------ une seule génération à la fois, priorité à la page
def test_une_seule_generation_et_priorite_a_jonathan(atelier_neuf):
    a = atelier_neuf(delai=0.25).demarrer()
    lot = a.appel("POST", "/api/lots", {"demandes": [
        {"type": "modele3d", "categorie": "creature", "params": {"description": f"créature {k}", "squelette": "wolf"}}
        for k in range(6)]})
    time.sleep(0.4)  # le lot a commencé
    page = a.demander("image", attendre=False, origine="page", params={"description": "pour jonathan"})["id"]
    claude = a.demander("image", attendre=False, origine="Claude", categorie="creature", params={"description": "x"})["id"]
    vus = []
    while not a.appel("GET", f"/api/lots/{lot['lot']}")["termine"]:
        f = a.appel("GET", "/api/file")
        en_cours = [t for t in f if t["etat"] == "en cours"]
        vus.append((len(en_cours), sum(1 for t in en_cours if t.get("sur_la_carte"))))
        time.sleep(0.05)
    fin = {i: a.attendre(i)["fin"] for i in lot["ids"] + [page, claude]}
    assert a.appel("GET", "/api/sante")["simulation_carte"]["max"] == 1, \
        "jamais deux générations en même temps sur la carte (mesuré dans les faux moteurs, pas dans la file)"
    assert max(n for n, _ in vus) >= 2, "plusieurs travaux avancent en même temps (carte + étapes processeur)"
    assert max(c for _, c in vus) == 1
    apres_page = sum(1 for i in lot["ids"] if fin[i] > fin[page])
    assert apres_page >= 3, f"la demande de la page est passée devant le lot ({apres_page} créatures finies après elle)"
    assert fin[page] < fin[claude] or fin[claude] < max(fin[i] for i in lot["ids"]), \
        "la demande de Claude passe aussi avant la fin du lot"
    occ = a.appel("GET", "/api/materiel")["occupation"]
    assert occ["carte_s"] > 0 and 0 < occ["taux"] <= 1, "le taux d'occupation de la carte est mesuré"


# ------------------------------------------------------------------ annulation
def test_annuler_en_attente_et_en_cours(atelier_neuf):
    a = atelier_neuf(delai=3.0, travaux_simultanes=1).demarrer()
    premier = a.demander("image", attendre=False, **PAGE, params={"description": "longue"})["id"]
    second = a.demander("image", attendre=False, **PAGE, params={"description": "en attente"})["id"]
    troisieme = a.demander("bruitage", attendre=False, **PAGE, params={"description": "après", "duree": 1})["id"]
    a.attendre(premier, etats=("en cours",))
    assert a.appel("GET", f"/api/demandes/{second}")["etat"] == "en attente"
    assert a.appel("DELETE", f"/api/demandes/{second}")["ok"]
    assert a.appel("GET", f"/api/demandes/{second}")["etat"] == "annulé"
    t0 = time.time()
    a.appel("DELETE", f"/api/demandes/{premier}")
    t = a.attendre(premier, delai=5)
    assert t["etat"] == "annulé" and time.time() - t0 < 2.5, "le travail en cours s'arrête tout de suite"
    assert a.appel("GET", "/api/sante")["sur_la_carte"] in (None, troisieme), "la carte est rendue"
    with pytest.raises(Refus) as e:
        a.appel("DELETE", f"/api/demandes/{premier}")
    assert e.value.code == 409, "annuler deux fois est refusé proprement"
    a.env["ATELIER_SIMULATION_DELAI"] = "0.02"
    assert a.attendre(troisieme, delai=15)["etat"] == "fini", "la file continue après une annulation"


def test_annuler_un_lot(atelier_neuf):
    a = atelier_neuf(delai=1.0).demarrer()
    lot = a.appel("POST", "/api/lots", {"demandes": [{"type": "image", "categorie": "creature",
                                                      "params": {"description": f"n° {k}"}} for k in range(8)]})
    time.sleep(0.3)
    r = a.appel("DELETE", f"/api/lots/{lot['lot']}")
    assert len(r["annulees"]) == 8
    for i in lot["ids"]:
        assert a.attendre(i, delai=10)["etat"] == "annulé"
    assert a.appel("GET", f"/api/lots/{lot['lot']}")["annules"] == 8


# ------------------------------------------------------------------ échec : visible, expliqué, non bloquant
def test_echec_explique_par_le_journal(atelier):
    t = atelier.demander("image", **PAGE, params={"description": "panne simulée"})
    assert t["etat"] == "échec" and "le moteur d'images a planté" in t["message"]
    assert "Traceback" in t["fin_du_journal"] or "panne simulée" in t["fin_du_journal"]
    journal = atelier.appel("GET", f"/api/demandes/{t['id']}/journal")
    assert "Traceback" in journal["texte"] and journal["suite"] > 0
    assert atelier.appel("GET", f"/api/demandes/{t['id']}/journal?depuis={journal['suite']}")["texte"] == ""
    assert atelier.reussir("bruitage", **PAGE, params={"description": "ok", "duree": 1}), "la file n'est pas bloquée"


def test_fichier_qui_n_est_pas_ce_qu_il_dit_refuse_tout_de_suite(atelier, tmp_path):
    """Une fausse image ou un faux .glb est refusé à l'envoi, pas après une attente dans la file."""
    faux = str(tmp_path / "pas_une_image.png")
    with open(faux, "w") as f:
        f.write("ceci n'est pas une image")
    avant = len(atelier.appel("GET", "/api/file"))
    with pytest.raises(Refus) as e:
        atelier.demander("modele3d", **PAGE, params={"image": faux})
    assert e.value.code == 400 and "n'est pas une image lisible" in e.value.detail
    with pytest.raises(Refus) as e:
        atelier.demander("squelette", **PAGE, params={"glb": faux, "squelette": "fox"})
    assert e.value.code == 400 and "n'est pas un modèle .glb" in e.value.detail
    assert len(atelier.appel("GET", "/api/file")) == avant


# ------------------------------------------------------------------ suivi en direct
def version_au_repos(a):
    """Numéro de version de la file une fois que le travail du test précédent a fini de se ranger."""
    v = a.appel("GET", "/api/suivi")["version"]
    while True:
        time.sleep(0.3)
        n = a.appel("GET", "/api/suivi")["version"]
        if n == v:
            return v
        v = n


def test_suivi_en_direct(atelier):
    v = version_au_repos(atelier)
    t0 = time.time()
    assert atelier.appel("GET", f"/api/suivi?depuis={v}&attente=1")["version"] == v, "rien n'a changé"
    assert 0.8 < time.time() - t0 < 3, "sans changement, la réponse attend le délai demandé"
    t0 = time.time()
    ident = atelier.demander("image", attendre=False, **PAGE, params={"description": "vite"})["id"]
    r = atelier.appel("GET", f"/api/suivi?depuis={v}&attente=20")
    assert r["version"] > v and time.time() - t0 < 5, "au moindre changement, la réponse part tout de suite"
    assert any(t["id"] == ident for t in r["file"])
    atelier.attendre(ident)


def test_historique_et_mesures_hors_du_registre(atelier):
    t = atelier.reussir("image", **PAGE, projet="essais_libres", params={"description": "pour l'historique"})
    import json
    with open(os.path.join(atelier.projets, "essais_libres", "historique.json"), encoding="utf-8") as f:
        ligne = [x for x in json.load(f) if x["id"] == t["id"]][0]
    assert ligne["etat"] == "fini" and ligne["controle"]["ok"] and ligne["resultat"]["images"]
    with open(os.path.join(atelier.projets, "mesures.json"), encoding="utf-8") as f:
        assert json.load(f)["modeles"][t["modele"]]["mesures"] >= 1, "les temps mesurés vont dans mesures.json"
