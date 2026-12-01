"""La ligne de commande, telle que les sessions Claude l'utilisent : envoyer un lot, le suivre, lire les validations
sans la page (critère du cahier des charges), avec des codes de retour fiables."""
import json
import os


def test_demande_attendue_et_code_de_retour(atelier):
    code, r, err = atelier.cli("demande", "image", "--description", "un renard roux", "--categorie", "creature",
                               "--projet", "essais_libres", "--attendre")
    assert code == 0, err
    t = r["resultats"][0]
    assert t["etat"] == "fini" and t["origine"] == "Claude" and os.path.exists(t["resultat"]["images"][0])
    assert "fini" in err, "l'avancement est écrit sur la sortie d'erreur, le JSON seul sur la sortie standard"


def test_apercu_ne_lance_rien(atelier):
    avant = len(atelier.appel("GET", "/api/file"))
    code, r, _ = atelier.cli("demande", "image", "--description", "une chouette", "--categorie", "creature", "--apercu")
    assert code == 0 and r["prompt"].startswith("une chouette, ") and r["mots"] > 3
    assert len(atelier.appel("GET", "/api/file")) == avant


def test_refus_et_commandes_mal_ecrites(atelier):
    code, _, err = atelier.cli("demande", "image", "--prompt-brut", "a fox")
    assert code == 1 and "prompt brut refusé" in err
    code, _, err = atelier.cli("danser")
    assert code == 2 and "commande inconnue" in err
    code, _, err = atelier.cli("etat")
    assert code == 2 and "il manque" in err
    code, _, err = atelier.cli("lot", "fichier_absent.json")
    assert code == 2 and "illisible" in err
    code, _, err = atelier.cli("etat", "00000000")
    assert code == 1 and "404" in err


def test_travail_en_echec_code_1(atelier):
    code, r, err = atelier.cli("demande", "image", "--description", "panne simulée", "--origine", "page", "--attendre")
    assert code == 1 and r["resultats"][0]["etat"] == "échec"
    assert "ÉCHEC" in err and "le moteur d'images a planté" in err, "la raison de l'échec est donnée tout de suite"
    code, texte, _ = atelier.cli("journal", r["id"])
    assert code == 0 and "Traceback" in texte


def test_lot_par_fichier_suivi_et_validations(atelier, tmp_path):
    lot = str(tmp_path / "lot.json")
    with open(lot, "w", encoding="utf-8") as f:
        json.dump([{"type": "image", "categorie": "creature", "params": {"description": f"créature n° {k}"}}
                   for k in range(3)] + [{"type": "tout_en_un", "criteres": {"nature": "animal", "mouvement": "quadrupede",
                                                                             "description": "un loup"}}], f)
    code, r, err = atelier.cli("lot", lot, "--projet", "essais_libres", "--attendre")
    assert code == 0, err
    assert r["termine"] and r["reussis"] == 4 and r["nombre"] == 4
    code, bilan, _ = atelier.cli("lot-etat", r["lot"])
    assert code == 0 and bilan["etats"] == {"fini": 4}
    # jonathan juge dans la Galerie ; Claude lit ses choix sans ouvrir la page.
    cles = [d["cle_galerie"] for d in bilan["demandes"]]
    atelier.clic("/galerie/valider", {"projet": "essais_libres", "cle": cles[0], "statut": "validé", "note": ""})
    atelier.clic("/galerie/valider", {"projet": "essais_libres", "cle": cles[1], "statut": "à refaire",
                                               "note": "pattes trop courtes"})
    code, v, _ = atelier.cli("validation", "--projet", "essais_libres", "--statut", "a_refaire")
    assert code == 0 and list(v) == [cles[1]] and v[cles[1]]["note"] == "pattes trop courtes"
    code, g, _ = atelier.cli("galerie", "--projet", "essais_libres", "--statut", "valide")
    assert code == 0 and [e["cle"] for e in g] == [cles[0]]


def test_lot_refuse_en_entier(atelier, tmp_path):
    lot = str(tmp_path / "lot.json")
    with open(lot, "w", encoding="utf-8") as f:
        json.dump([{"type": "image", "categorie": "creature", "params": {"description": "bonne"}},
                   {"type": "image", "modele": "modele_fantome", "categorie": "creature", "params": {"description": "x"}}], f)
    avant = len(atelier.appel("GET", "/api/file"))
    code, _, err = atelier.cli("lot", lot)
    assert code == 1 and "demande n° 2" in err and "modele_fantome" in err
    assert len(atelier.appel("GET", "/api/file")) == avant


def test_commandes_de_lecture(atelier):
    for commande, cle in ((["sante"], "ok"), (["materiel"], "occupation"), (["modeles", "--type", "modele3d"], "spar3d"),
                          (["prompts", "--projet", "essais_libres"], "creature"), (["plan", "--nature", "animal",
                                                                                    "--description", "un lynx"], "etapes")):
        code, r, err = atelier.cli(*commande)
        assert code == 0 and cle in r, (commande, err)
    code, r, _ = atelier.cli("projets")
    assert code == 0 and [p["id"] for p in r][:2] == ["pacte_de_cendre", "essais_libres"]


def test_serveur_absent_code_3(tmp_path):
    """Sans serveur et sans moyen de le démarrer (python_serveur introuvable n'empêche rien : on teste l'adresse)."""
    import subprocess
    import sys
    from conftest import ATELIER, ecrire_config, port_libre
    env = dict(os.environ, ATELIER_CONFIG=ecrire_config(str(tmp_path), port_libre()))
    sys.path.insert(0, ATELIER)
    code = subprocess.run([sys.executable, "-c",
                           "import atelier, sys\n"
                           "try:\n    atelier.appel('GET', '/api/sante', delai=2)\n"
                           "except atelier.Erreur as e:\n    sys.exit(e.code)"],
                          cwd=ATELIER, env=env).returncode
    assert code == 3


def test_avis_de_claude(atelier):
    """Claude note un résultat « à refaire » sous son nom ; valider reste à jonathan."""
    t = atelier.reussir("image", origine="Claude", projet="essais_libres", params={"description": "une enclume"})
    code, r, err = atelier.cli("avis", t["cle_galerie"], "--projet", "essais_libres", "--statut", "a_refaire",
                               "--note", "anse coupée par le bord")
    assert code == 0 and r["statut"] == "à refaire" and r["auteur"] == "Claude", err
    code, _, err = atelier.cli("avis", t["cle_galerie"], "--projet", "essais_libres", "--statut", "valide")
    assert code == 1 and "seul jonathan valide" in err
    code, _, err = atelier.cli("avis", t["cle_galerie"], "--projet", "essais_libres")
    assert code == 2 and "--statut" in err


def test_squelette_avec_lacet_et_retourner(atelier, tmp_path):
    """P-131 : la ligne de commande passe `--lacet` et `--retourner` à une demande de squelette (avant, ils étaient
    perdus : le sens restait « supposé » et le demi-tour n'était pas fait)."""
    from noyau import simulation
    glb = simulation.ecrire_glb(str(tmp_path / "venu_d_ailleurs.glb"))
    code, r, err = atelier.cli("demande", "squelette", "--glb", glb, "--squelette", "wolf", "--lacet", "90",
                               "--retourner", "--origine", "page", "--attendre")
    assert code == 0, err
    t = r["resultats"][0]
    assert t["params"]["lacet"] == "90" and t["params"]["retourner"] is True
    assert t["resultat"]["rig"]["sens"] == {"source": "lacet", "lacet": 90.0, "verifie": True, "retourne": True}
