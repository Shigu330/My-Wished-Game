"""Arrêt et reprise (critère du cahier des charges : « la file reprend après un redémarrage du PC »).
Trois cas : coupure brutale (comme une panne de courant), arrêt propre demandé, fichier STOP posé à la main."""
import json
import os
import time

PAGE = {"origine": "page"}
CERF = {"nature": "animal", "mouvement": "quadrupede", "taille": "grand", "description": "un cerf"}


def etape_atteinte(a, ident, numero, delai=30):
    """Attend que le Tout-en-un soit au moins à sa étape n° `numero` (son avancement « k/n · … »)."""
    limite = time.time() + delai
    while time.time() < limite:
        t = a.appel("GET", f"/api/demandes/{ident}")
        if t["etat"] == "en cours" and t.get("etape", "")[:1].isdigit() and int(t["etape"].split("/")[0]) >= numero:
            return t
        assert t["etat"] in ("en attente", "en cours"), t
        time.sleep(0.05)
    raise AssertionError("étape jamais atteinte")


def test_coupure_brutale_puis_reprise(atelier_neuf):
    a = atelier_neuf(delai=0.4).demarrer()
    sujet = a.demander("tout_en_un", attendre=False, **PAGE, criteres=CERF)["id"]
    suivants = [a.demander("image", attendre=False, **PAGE, params={"description": f"image {k}"})["id"] for k in range(3)]
    etape_atteinte(a, sujet, 4)  # prompt, image et 3D faits ; le squelette est en cours
    a.tuer()  # rien n'est enregistré à la sortie : seul ce qui était déjà écrit sur le disque survit

    with open(os.path.join(a.projets, "file.json"), encoding="utf-8") as f:
        sur_disque = {t["id"]: t for t in json.load(f)}
    assert sur_disque[sujet]["etat"] == "en cours", "la file écrite sur le disque est lisible et à jour"
    assert set(suivants) <= set(sur_disque)

    a.env["ATELIER_SIMULATION_DELAI"] = "0.02"
    a.demarrer()
    t = a.attendre(sujet, delai=60)
    assert t["etat"] == "fini" and t["reprises"] == 1, t.get("message")
    assert t["controle"]["ok"], t["controle"]["alertes"]
    journal = a.appel("GET", f"/api/demandes/{sujet}/journal")["texte"]
    assert "reprise n° 1" in journal
    for brique in ("prompt", "image", "3d"):
        assert f"étape « brique:{brique} » déjà faite avant l'arrêt : gardée" in journal, \
            f"la brique {brique}, finie avant la coupure, n'est pas refaite"
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        sujet_fini = json.load(f)
    assert sujet_fini["fini"] and len(sujet_fini["etapes"]) == 8
    for i in suivants:
        assert a.attendre(i)["etat"] == "fini", "ce qui attendait à la coupure est fait aussi"
    ordre = [x["id"] for x in sorted((a.attendre(i) for i in [sujet] + suivants), key=lambda x: x["ordre"])]
    assert ordre == [sujet] + suivants, "l'ordre des demandes est gardé"


def test_arret_propre_maintenant_puis_reprise(atelier_neuf):
    a = atelier_neuf(delai=1.5, travaux_simultanes=1).demarrer()
    en_cours = a.demander("image", attendre=False, **PAGE, params={"description": "interrompue"})["id"]
    en_attente = a.demander("bruitage", attendre=False, **PAGE, params={"description": "plus tard", "duree": 1})["id"]
    a.attendre(en_cours, etats=("en cours",))
    code, r, _ = a.cli("arreter", "--maintenant", "--attendre")
    assert code == 0 and r["arret"] == "maintenant" and r["en_cours"] == [en_cours]
    assert a.attendre_arret() == 0, "le serveur s'est arrêté de lui-même"
    with open(os.path.join(a.projets, "file.json"), encoding="utf-8") as f:
        etats = {t["id"]: t["etat"] for t in json.load(f)}
    assert etats == {en_cours: "en attente", en_attente: "en attente"}, "le travail interrompu est rendu à la file"
    a.env["ATELIER_SIMULATION_DELAI"] = "0.02"
    a.demarrer()
    assert a.attendre(en_cours)["etat"] == "fini" and a.attendre(en_attente)["etat"] == "fini"


def test_arret_apres_les_travaux_commences(atelier_neuf):
    a = atelier_neuf(delai=0.8, travaux_simultanes=1).demarrer()
    commence = a.demander("image", attendre=False, **PAGE, params={"description": "commencée"})["id"]
    pas_commence = a.demander("image", attendre=False, **PAGE, params={"description": "pas commencée"})["id"]
    a.attendre(commence, etats=("en cours",))
    assert a.appel("POST", "/api/arret", {"mode": "apres"})["arret"] == "apres"
    assert a.attendre_arret() == 0
    with open(os.path.join(a.projets, "file.json"), encoding="utf-8") as f:
        etats = {t["id"]: t["etat"] for t in json.load(f)}
    assert etats == {commence: "fini", pas_commence: "en attente"}, \
        "le travail commencé a fini, le suivant n'a pas démarré et attend le prochain démarrage"


def test_fichier_stop(atelier_neuf):
    """Poser un fichier STOP dans le dossier des projets arrête l'Atelier proprement (même sans page ni API)."""
    a = atelier_neuf(delai=0.5, travaux_simultanes=1).demarrer()
    ident = a.demander("image", attendre=False, **PAGE, params={"description": "en cours au STOP"})["id"]
    a.attendre(ident, etats=("en cours",))
    with open(os.path.join(a.projets, "STOP"), "w", encoding="utf-8") as f:
        f.write("maintenant")
    assert a.attendre_arret() == 0
    assert not os.path.exists(os.path.join(a.projets, "STOP")), "le fichier STOP est retiré une fois l'arrêt fait"
    a.env["ATELIER_SIMULATION_DELAI"] = "0.02"
    a.demarrer()
    assert a.attendre(ident)["etat"] == "fini"


def test_abandon_apres_trop_de_coupures(atelier_neuf):
    """Un travail qui fait tomber l'Atelier à chaque fois ne bloque pas la file : après trois coupures, il est mis en
    échec et le suivant passe."""
    a = atelier_neuf(delai=5.0, travaux_simultanes=1).demarrer()
    maudit = a.demander("image", attendre=False, **PAGE, params={"description": "fait tout tomber"})["id"]
    suivant = a.demander("bruitage", attendre=False, **PAGE, params={"description": "après", "duree": 1})["id"]
    for _ in range(3):
        a.attendre(maudit, etats=("en cours",))
        a.tuer()
        a.demarrer()
    t = a.attendre(maudit, delai=5)
    assert t["etat"] == "échec" and "abandonné" in t["message"]
    a.tuer()
    a.env["ATELIER_SIMULATION_DELAI"] = "0.02"
    a.demarrer()
    assert a.attendre(suivant)["etat"] == "fini"


def test_file_abimee_ne_bloque_pas_le_demarrage(atelier_neuf):
    a = atelier_neuf()
    os.makedirs(a.projets, exist_ok=True)
    with open(os.path.join(a.projets, "file.json"), "w", encoding="utf-8") as f:
        f.write('[{"id": "abc", "etat": "en att')
    a.demarrer()
    assert a.appel("GET", "/api/file") == []
    assert os.path.exists(os.path.join(a.projets, "file.json.abime")), "le fichier abîmé est gardé pour enquête"
    assert a.reussir("image", **PAGE, params={"description": "ça repart"})


def test_un_seul_atelier_a_la_fois(atelier_neuf):
    """Un deuxième Atelier lancé par erreur (double-clic, tâche de démarrage + lancement à la main) s'arrête tout de
    suite, sans toucher à la file du premier : le travail en cours y reste « en cours »."""
    import subprocess
    import sys

    from conftest import ATELIER
    a = atelier_neuf(delai=1.5).demarrer()
    ident = a.demander("image", attendre=False, **PAGE, params={"description": "pendant le doublon"})["id"]
    a.attendre(ident, etats=("en cours",))
    doublon = subprocess.run([sys.executable, os.path.join(ATELIER, "atelier.py"), "serveur", "--sans-interface"],
                             cwd=ATELIER, env=a.env, capture_output=True, text=True, encoding="utf-8", timeout=60)
    assert doublon.returncode != 0 and "Un Atelier tourne déjà" in doublon.stderr + doublon.stdout
    with open(os.path.join(a.projets, "file.json"), encoding="utf-8") as f:
        assert {t["id"]: t["etat"] for t in json.load(f)}[ident] == "en cours", "le doublon n'a rien remis en attente"
    t = a.attendre(ident)
    assert t["etat"] == "fini" and not t.get("reprises"), "le premier Atelier a fini son travail sans être dérangé"


def test_config_enregistree_par_powershell(atelier_neuf):
    """PowerShell 5 écrit ses fichiers avec une marque d'ordre des octets (BOM) : l'Atelier et sa ligne de commande
    lisent quand même config.json."""
    a = atelier_neuf()
    with open(a.config, encoding="utf-8") as f:
        texte = f.read()
    with open(a.config, "w", encoding="utf-8-sig") as f:
        f.write(texte)
    a.demarrer()
    code, r, err = a.cli("sante")
    assert code == 0 and r["ok"], err


def test_file_de_la_premiere_version_reprise(atelier_neuf):
    """Mise à jour du PC : la file enregistrée par la première version de l'Atelier (sans priorité, sans étapes,
    sans contrôle) est relue telle quelle. Ce qui attendait est fait, ce qui tournait reprend, l'historique reste,
    et un type de travail que cette version ne connaît pas échoue proprement sans bloquer les autres."""
    a = atelier_neuf()
    os.makedirs(a.projets, exist_ok=True)
    def v1(ident, type_, etat, **plus):
        return dict({"id": ident, "type": type_, "titre": f"ancien {ident}", "projet": "pacte_de_cendre",
                     "origine": "page", "modele": None, "params": {"description": "un tonneau", "duree": 1},
                     "etat": etat, "cree": time.time() - 3600, "debut": None, "fin": None, "resultat": None,
                     "message": "", "comparaison": None, "etape": "", "progression": 0.0}, **plus)
    anciens = [v1("aaaa0001", "bruitage", "fini", debut=time.time() - 3000, fin=time.time() - 2990,
                  resultat={"son": "C:\\ancien\\son.wav"}, message="2.00 s"),
               v1("aaaa0002", "bruitage", "en cours", debut=time.time() - 60),
               v1("aaaa0003", "bruitage", "en attente"),
               v1("aaaa0004", "type_d_une_autre_version", "en attente")]
    with open(os.path.join(a.projets, "file.json"), "w", encoding="utf-8") as f:
        json.dump(anciens, f)
    a.demarrer()
    assert a.attendre("aaaa0002")["etat"] == "fini" and a.attendre("aaaa0003")["etat"] == "fini"
    assert a.appel("GET", "/api/demandes/aaaa0002")["reprises"] == 1
    inconnu = a.attendre("aaaa0004")
    assert inconnu["etat"] == "échec" and "type_d_une_autre_version" in inconnu["message"]
    ancien = a.appel("GET", "/api/demandes/aaaa0001")
    assert ancien["etat"] == "fini" and ancien["message"] == "2.00 s", "ce qui était fini reste tel quel"
    assert {t["id"] for t in a.appel("GET", "/api/file")} >= {"aaaa0001", "aaaa0002", "aaaa0003", "aaaa0004"}
    assert "Tableau de bord" in a.page("/tableau") and a.appel("GET", "/tableau/donnees?projet=pacte_de_cendre")
