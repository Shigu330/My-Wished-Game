"""Contrôle par vision de chaque résultat et traduction des descriptions (P-108), en mode simulation.

Les trois réglages (« API », « local », « désactivé »), la bascule en local quand l'enveloppe des crédits est vide,
« non contrôlé » avec sa raison, le verdict visible partout (demande, Galerie, API, ligne de commande), et la règle
de fond : l'Atelier n'appelle jamais l'API lui-même, tout passe par `outils/credits_api` et ses plafonds.

Ici aucun appel réseau : `credits_api` est en simulation (journal à part, dans le dossier d'essai) et le modèle de
vision local est un faux moteur qui passe par la vraie file de la carte graphique."""
import json
import os
import re
import time

import pytest

from conftest import ATELIER, DEPOT, Refus

LOUP = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen", "description": "un loup gris"}


def attendre_vision(s, ident, pret=lambda v: True, delai=30):
    """La demande une fois son verdict de vision arrivé (il arrive APRÈS la fin de la demande, à part)."""
    limite = time.time() + delai
    while True:
        t = s.appel("GET", f"/api/demandes/{ident}")
        v = (t.get("controle") or {}).get("vision")
        if v and pret(v):
            return t
        if time.time() > limite:
            raise AssertionError("pas de verdict de vision : " + json.dumps(t.get("controle"), ensure_ascii=False)
                                 + "\n" + s.journal_serveur()[-1500:])
        time.sleep(0.05)


def regler(s, page=False, **valeurs):
    entetes = {"Origin": f"http://127.0.0.1:{s.port}"} if page else None
    return s.appel("PUT", "/api/reglages", valeurs, entetes=entetes)


def element(s, cle):
    return next(e for e in s.appel("GET", "/api/galerie") if e["cle"] == cle)


def bareme_vide(dossier, usage="controle_atelier"):
    """Un barème où l'enveloppe de cet usage est vide (et sans réserve) : comme en fin de mois."""
    with open(os.path.join(DEPOT, "outils", "credits_api", "bareme.json"), encoding="utf-8") as f:
        b = json.load(f)
    b["reserve"] = 0
    b["usages"][usage].update(plafond=0, prioritaire=False)
    chemin = os.path.join(dossier, "bareme_vide.json")
    with open(chemin, "w", encoding="utf-8") as f:
        json.dump(b, f)
    return chemin


# ------------------------------------------------------------------ réglage « API » (défaut)
def test_reglages_par_defaut(atelier):
    e = atelier.appel("GET", "/api/reglages")
    assert e["reglages"] == {"controle": "api", "prompts": "desactive"}
    assert e["choix_de"] == {"controle": ["api", "local", "desactive"], "prompts": ["api", "desactive"]}
    assert e["credits"]["module"] and e["credits"]["simulation"], "en test, les crédits sont simulés"
    u = e["credits"]["usages"]["controle"]
    assert u["usage"] == "controle_atelier" and u["plafond"] > 0 and u["disponible"] > 0
    assert not e["local"]["disponible"] and "non installé" in e["local"]["raison"]


def test_chaque_resultat_porte_son_verdict(atelier):
    """Image, sol, modèle 3D, Tout-en-un : le verdict arrive seul après le travail, par l'API (simulée)."""
    avant = atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"]
    cles = []
    for type_, corps in (("image", {"description": "un renard roux"}), ("sol", {"description": "mousse"}),
                         ("modele3d", {"description": "un blaireau"}), ("tout_en_un", {"criteres": LOUP})):
        t = attendre_vision(atelier, atelier.reussir(type_, **corps)["id"])
        v = t["controle"]["vision"]
        assert v["fait"] and v["ok"] and v["fournisseur"] == "api" and 0 <= v["note"] <= 10, v
        assert v["demande"] == t["id"] and v["reglage"] == "api" and v["cout"] > 0
        assert t["controle"]["ok"] and not t["controle"]["alertes"]
        e = element(atelier, v["cle"])
        assert e["vision"]["note"] == v["note"] and e["vision_resume"] == f"{v['note']}/10"
        cles.append(v["cle"])
    assert cles[0].startswith("image:") and cles[1].startswith("sol:") and cles[2].startswith("3d:")
    # Un modèle 3D est montré par son image de référence et ses quatre vues.
    assert atelier.appel("GET", "/api/controles")[cles[2]]["images"] == [
        "reference.png", "face.png", "dos.png", "profil.png", "dessus.png"]
    apres = atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]
    assert apres["appels"] == avant + 4 and apres["depense"] > 0, "chaque contrôle est compté dans l'enveloppe"
    # Le journal des crédits simulés reste dans le dossier d'essai, jamais dans le dépôt ni dans le vrai mois.
    assert os.path.isdir(os.path.join(atelier.projets, "credits_simulation"))


def test_un_son_n_a_pas_de_verdict(atelier):
    t = atelier.reussir("bruitage", description="une porte qui grince")
    time.sleep(0.5)
    assert "vision" not in atelier.appel("GET", f"/api/demandes/{t['id']}")["controle"]
    sons = [e for e in atelier.appel("GET", "/api/galerie") if e["type"] == "audio"]
    assert sons and all(e["vision"] is None and e["vision_resume"] == "" for e in sons)


def test_refaire_une_brique_ne_repaie_pas_le_controle_du_modele(atelier):
    """Refaire seulement les sons d'un sujet : son modèle n'a pas changé, son verdict reste, rien n'est dépensé."""
    t = attendre_vision(atelier, atelier.reussir("tout_en_un", criteres=LOUP)["id"])
    ident, date = t["resultat"]["cle"][3:], t["controle"]["vision"]
    avant = atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"]
    t2 = attendre_vision(atelier, atelier.reussir("tout_en_un", reprendre=ident, etapes=["sons"], suite=False)["id"])
    assert t2["controle"]["vision"]["demande"] == t["id"], "le verdict gardé est celui du premier contrôle"
    assert t2["controle"]["vision"]["empreinte"] == date["empreinte"]
    assert atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == avant
    # Refaire la FORME, c'est un autre modèle : il est regardé de nouveau.
    forme = attendre_vision(atelier, atelier.reussir("tout_en_un", reprendre=ident, etapes=["3d"], suite=False,
                                                     params={"graine": 5})["id"])
    assert forme["controle"]["vision"]["demande"] == forme["id"], "la forme refaite est regardée"
    avant = atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"]
    with open(forme["resultat"]["glb"], "ab") as f:  # le faux moteur rend toujours la même forme : on la marque
        f.write(b"    ")
    t3 = attendre_vision(atelier, atelier.reussir("tout_en_un", reprendre=ident, etapes=["sons"], suite=False)["id"])
    assert t3["controle"]["vision"]["demande"] == t3["id"] and t3["controle"]["vision"]["empreinte"] != date["empreinte"]
    assert atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == avant + 1


def test_empreinte_par_le_contenu_pas_par_la_date(tmp_path):
    """Sous Windows, le test ci-dessus échouait : les vues d'un sujet sont recalculées à chaque passage, leur date
    changeait, et le modèle était contrôlé (et payé) de nouveau alors que rien n'avait changé."""
    from noyau import vision
    a = tmp_path / "face.png"
    a.write_bytes(b"une vue")
    avant = vision._empreinte([str(a)])
    os.utime(a, (1, 1))
    assert vision._empreinte([str(a)]) == avant, "même contenu, autre date : même empreinte"
    a.write_bytes(b"une autre vue")
    assert vision._empreinte([str(a)]) != avant
    assert vision._empreinte([str(tmp_path / "absente.png")]) == "absente.png:absent"
    glb, ref = tmp_path / "m.glb", tmp_path / "reference.png"
    glb.write_bytes(b"glb"), ref.write_bytes(b"ref")
    r = {"cle": "3d:m", "glb": str(glb), "reference": str(ref)}
    assert vision.temoins(r, [str(a)]) == [str(ref), str(glb)], "un modèle 3D se reconnaît à son fichier, pas à ses vues"
    assert vision.temoins({"images": [str(a)]}, [str(a)]) == [str(a)]


def test_controler_maintenant_un_element(atelier):
    t = attendre_vision(atelier, atelier.reussir("image", description="une lanterne")["id"])
    cle = t["controle"]["vision"]["cle"]
    v = atelier.clic("/api/controles", {"cle": cle})
    assert v["fait"] and v["cle"] == cle and v["demande"] == ""
    code, sortie, _ = atelier.cli("controle", cle)
    assert code == 0 and sortie["fait"] and sortie["note"] == v["note"]
    code, sortie, _ = atelier.cli("controles")
    assert code == 0 and cle in sortie
    with pytest.raises(Refus) as r:
        atelier.clic("/api/controles", {"cle": "image:nexiste_pas.png"})
    assert r.value.code == 404
    atelier.reussir("bruitage", description="un pas dans la neige")
    son = next(e for e in atelier.appel("GET", "/api/galerie") if e["type"] == "audio")
    with pytest.raises(Refus) as r:
        atelier.clic("/api/controles", {"cle": son["cle"]})
    assert r.value.code == 400 and "son" in r.value.detail


def test_controle_vision_reserve_a_l_atelier(atelier):
    """Les contrôles naissent d'un résultat : ni la page ni Claude ne peuvent en glisser un dans la file."""
    with pytest.raises(Refus) as r:
        atelier.demander("controle_vision", params={"images": ["x.png"], "cle": "image:x.png"})
    assert r.value.code == 400 and "/api/controles" in r.value.detail
    t = atelier.reussir("image", description="une clé rouillée", origine="Atelier")
    assert t["origine"] == "Claude", "l'origine « Atelier » (servie en dernier) est réservée à l'Atelier lui-même"


def test_pages_reglages_et_galerie(atelier):
    page = atelier.page("/reglages")
    assert "/api/reglages" in page and "SIMULATION" in page.upper()
    assert "/reglages" in atelier.page("/")
    galerie = atelier.page("/galerie")
    assert "f-defauts" in galerie and "/api/controles" in galerie


# ------------------------------------------------------------------ changer les réglages
def test_changer_les_reglages(atelier_neuf):
    s = atelier_neuf().demarrer()
    assert regler(s, page=True, controle="local")["reglages"]["controle"] == "local"
    with open(os.path.join(s.projets, "reglages.json"), encoding="utf-8") as f:
        assert json.load(f)["modifie"].endswith("par jonathan"), "changé depuis la page : c'est jonathan"
    code, sortie, _ = s.cli("reglages", "--controle", "desactive", "--prompts", "api")
    assert code == 0 and sortie["reglages"] == {"controle": "desactive", "prompts": "api"}
    with open(os.path.join(s.projets, "reglages.json"), encoding="utf-8") as f:
        assert json.load(f)["modifie"].endswith("par Claude")
    code, sortie, _ = s.cli("reglages")
    assert code == 0 and sortie["reglages"]["controle"] == "desactive"
    for mauvais in ({"controle": "partout"}, {"prompts": "local"}):
        with pytest.raises(Refus) as r:
            regler(s, **mauvais)
        assert r.value.code == 400 and "choix" in r.value.detail
    code, _, erreur = s.cli("reglages", "--controle", "partout")
    assert code == 1 and "choix" in erreur
    assert s.appel("GET", "/api/reglages")["reglages"] == {"controle": "desactive", "prompts": "api"}

    # Désactivé : rien n'est regardé, rien n'est dépensé, et la Galerie dit pourquoi.
    t = attendre_vision(s, s.reussir("image", description="un hibou")["id"])
    v = t["controle"]["vision"]
    assert not v["fait"] and v["cause"] == "desactive" and t["controle"]["ok"]
    assert element(s, v["cle"])["vision_resume"] == "non contrôlé : contrôle désactivé dans les réglages"
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0


# ------------------------------------------------------------------ réglage « local »
def test_modele_local_par_la_file_apres_les_travaux(atelier_neuf):
    """Le modèle local tient la carte graphique : son contrôle est une demande de la file, servie après tout le
    reste, et jamais en même temps qu'une génération."""
    s = atelier_neuf(delai=0.4, simulation_vision_locale=True).demarrer()
    assert s.appel("GET", "/api/reglages")["local"]["disponible"]
    regler(s, controle="local")
    ids = [s.demander("image", attendre=False, description=f"un oiseau n° {i}")["id"] for i in range(3)]
    finis = [attendre_vision(s, i, lambda v: v.get("fait")) for i in ids]
    for t in finis:
        v = t["controle"]["vision"]
        assert v["ok"] and v["fournisseur"] == "local" and v["cout"] == 0 and v["modele"] == "vision simulée"
        assert element(s, v["cle"])["vision_resume"] == "8/10"
    file = {t["id"]: t for t in s.appel("GET", "/api/file")}
    controles = [t for t in file.values() if t["type"] == "controle_vision"]
    assert len(controles) == 3 and all(t["origine"] == "Atelier" and t["etat"] == "fini" for t in controles)
    assert {t["params"]["pour"] for t in controles} == set(ids)
    # Après les travaux : le premier contrôle n'a eu la carte qu'une fois la dernière image demandée passée (les
    # trois images attendaient déjà la carte ; avec une priorité égale, il se serait glissé entre deux images).
    assert min(t["fin"] for t in controles) >= max(file[i]["fin"] for i in ids)
    # Une seule utilisation de la carte à la fois, contrôles compris (mesuré dans les faux moteurs).
    carte = s.appel("GET", "/api/sante")["simulation_carte"]
    assert carte["max"] == 1, "le modèle de vision et une génération ne tiennent jamais la carte ensemble"
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0, "aucun crédit dépensé"


def test_defaut_vu_signale_partout(atelier_neuf):
    s = atelier_neuf(simulation_vision_locale=True).demarrer()
    regler(s, controle="local")
    bon = attendre_vision(s, s.reussir("image", description="un cerf")["id"], lambda v: v.get("fait"))
    t = s.demander("image", description="un cerf, défaut simulé")
    assert t["etat"] == "fini"
    t = attendre_vision(s, t["id"], lambda v: v.get("fait"))
    v = t["controle"]["vision"]
    assert not v["ok"] and v["note"] == 4 and "défaut simulé" in v["defauts"][0]
    assert not t["controle"]["ok"] and t["controle"]["alertes"][0].startswith("vision : 4/10 · 1 défaut")
    assert t["etat"] == "fini", "un défaut vu n'est pas un échec : le résultat reste, à juger par jonathan"
    e = element(s, v["cle"])
    assert e["vision"]["ok"] is False and e["vision_resume"] == "4/10 · 1 défaut" and e["statut"] != "validé"
    assert list(s.appel("GET", "/api/controles?defauts=true")) == [v["cle"]]
    code, sortie, _ = s.cli("controles", "--defauts")
    assert code == 0 and list(sortie) == [v["cle"]] and bon["controle"]["vision"]["cle"] not in sortie
    # Le verdict survit à un redémarrage : il est rangé avec le projet, et recopié dans la demande.
    s.tuer()
    s.demarrer()
    assert s.appel("GET", f"/api/demandes/{t['id']}")["controle"]["vision"]["note"] == 4
    assert element(s, v["cle"])["vision_resume"] == "4/10 · 1 défaut"


def test_sans_modele_local_non_controle_avec_la_raison(atelier_neuf):
    s = atelier_neuf().demarrer()
    regler(s, controle="local")
    t = attendre_vision(s, s.reussir("image", description="un lièvre")["id"])
    v = t["controle"]["vision"]
    assert not v["fait"] and v["cause"] == "local_absent" and "non installé" in v["raison"]
    assert t["controle"]["ok"], "ne pas avoir pu contrôler n'est pas un défaut"
    assert element(s, v["cle"])["vision_resume"].startswith("non contrôlé : ") and "non installé" in element(
        s, v["cle"])["vision_resume"]
    assert not [x for x in s.appel("GET", "/api/file") if x["type"] == "controle_vision"]


# ------------------------------------------------------------------ enveloppe vide
def test_enveloppe_vide_bascule_sur_le_modele_local(atelier_neuf, tmp_path):
    """Réglage « API », enveloppe du mois vide : le module des crédits refuse l'appel, le modèle local prend le relais."""
    s = atelier_neuf(simulation_vision_locale=True)
    s.env["CREDITS_API_BAREME"] = bareme_vide(str(tmp_path))
    s.demarrer()
    e = s.appel("GET", "/api/reglages")
    assert e["reglages"]["controle"] == "api" and e["credits"]["usages"]["controle"]["disponible"] == 0
    t = attendre_vision(s, s.reussir("image", description="un sanglier")["id"], lambda v: v.get("fait"))
    v = t["controle"]["vision"]
    assert v["fournisseur"] == "local" and v["ok"] and v["cout"] == 0 and v["reglage"] == "api"
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0


def test_enveloppe_vide_sans_modele_local(atelier_neuf, tmp_path):
    s = atelier_neuf()
    s.env["CREDITS_API_BAREME"] = bareme_vide(str(tmp_path))
    s.demarrer()
    t = attendre_vision(s, s.reussir("image", description="une belette")["id"])
    v = t["controle"]["vision"]
    assert not v["fait"] and v["cause"] == "plafond", v
    assert t["controle"]["ok"] and element(s, v["cle"])["vision_resume"].startswith("non contrôlé : ")
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0


# ------------------------------------------------------------------ descriptions traduites
def test_traduction_des_descriptions(atelier_neuf):
    s = atelier_neuf().demarrer()
    corps = {"type": "image", "description": "un grand cerf aux bois de braise", "categorie": "creature"}
    assert s.appel("POST", "/api/apercu", corps)["prompt"].startswith("un grand cerf aux bois de braise")
    t = s.reussir("image", **{k: v for k, v in corps.items() if k != "type"})
    assert t["resultat"]["prompt"].startswith("un grand cerf aux bois de braise"), "éteint au départ : rien ne change"

    regler(s, prompts="api")
    # Un aperçu ne dépense rien : tant que la traduction n'a pas été faite, il montre la description.
    assert s.appel("POST", "/api/apercu", corps)["prompt"].startswith("un grand cerf aux bois de braise")
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["prompts"]["appels"] == 0
    t = s.reussir("image", **{k: v for k, v in corps.items() if k != "type"})
    assert t["resultat"]["prompt"].startswith("simulated subject, "), t["resultat"]["prompt"]
    assert t["params"]["description"] == corps["description"], "la description de jonathan reste telle quelle"
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["prompts"]["appels"] == 1
    # La même description ne coûte qu'une fois, et l'aperçu montre désormais ce qui partira.
    s.reussir("image", **{k: v for k, v in corps.items() if k != "type"})
    assert s.appel("POST", "/api/apercu", corps)["prompt"].startswith("simulated subject, ")
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["prompts"]["appels"] == 1
    with open(os.path.join(s.projets, "traductions_prompts.json"), encoding="utf-8") as f:
        assert list(json.load(f)) == ["creature|un grand cerf aux bois de braise"]
    # Un Tout-en-un traduit à l'étape « prompt » ; un prompt brut voulu n'est jamais retouché.
    t = s.reussir("tout_en_un", criteres=LOUP)
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        assert json.load(f)["etapes"]["prompt"]["prompt"].startswith("simulated subject, ")
    t = s.reussir("image", brut=True, params={"prompt_brut": "a red fox, studio light", "description": "renard"})
    assert t["resultat"]["prompt"] == "a red fox, studio light"


def test_traduction_sans_credit_la_description_part_telle_quelle(atelier_neuf, tmp_path):
    s = atelier_neuf()
    s.env["CREDITS_API_BAREME"] = bareme_vide(str(tmp_path), "prompts_atelier")
    s.demarrer()
    regler(s, prompts="api")
    t = s.reussir("image", description="une chouette effraie", categorie="volant")
    assert t["resultat"]["prompt"].startswith("une chouette effraie"), "sans crédit, la génération se fait quand même"


# ------------------------------------------------------------------ en direct (sans serveur)
def test_verdict_en_file_ne_remplace_pas_le_verdict_rendu(tmp_path):
    """Le contrôle local peut finir avant que son annonce « en file » soit rangée : le verdict rendu reste."""
    from noyau import vision
    p = {"id": "essai", "validation": str(tmp_path / "validation.json")}
    rendu = vision.noter(p, "image:a.png", {"fait": True, "ok": True, "note": 7, "defauts": [], "demande_controle": "c1"})
    garde = vision.noter(p, "image:a.png", {"fait": False, "raison": "en file", "cause": "en_file", "en_file": "c1"})
    assert garde["fait"] and garde["note"] == 7 and vision.controles(p)["image:a.png"]["note"] == rendu["note"]
    # L'annonce d'un NOUVEAU contrôle, elle, remplace l'ancien verdict.
    garde = vision.noter(p, "image:a.png", {"fait": False, "raison": "en file", "cause": "en_file", "en_file": "c2"})
    assert not garde["fait"] and vision.resume(garde) == "non contrôlé : en file"
    assert vision.resume(None) == "non contrôlé"
    assert vision.resume({"fait": True, "note": 3, "defauts": ["a", "b"]}) == "3/10 · 2 défauts"


def test_quoi_regarder_selon_le_resultat(tmp_path):
    from noyau import vision
    def fichier(*nom):
        chemin = tmp_path.joinpath(*nom)
        chemin.parent.mkdir(parents=True, exist_ok=True)
        chemin.write_bytes(b"x")
        return str(chemin)
    assert vision.cibles("bruitage", {"son": fichier("a.wav")}) == []
    assert vision.cibles("image", {"images": [fichier("i1.png"), str(tmp_path / "absente.png")]}) == [
        ("image:i1.png", [str(tmp_path / "i1.png")])]
    assert vision.cibles("image", {"images": [fichier("i1.png")], "partiel": True}) == [], "résultat partiel : rien"
    ref = fichier("m", "reference.png")
    vues = [fichier("m", "vues", v + ".png") for v in ("face", "dos", "profil", "dessus")]
    r = {"cle": "3d:m", "reference": ref, "miniature": fichier("m", "vues", "miniature.png")}
    assert vision.cibles("modele3d", r) == [("3d:m", [ref] + vues)]
    assert vision.cibles("modele3d", {"cle": "3d:sans_vue", "reference": ref}) == [], "aucune vue : rien à montrer"
    planche = fichier("p", "planche.png")
    assert vision.cibles("parties", {"cle": "3d:p", "vues": planche}) == [("3d:p", [planche])]


# ------------------------------------------------------------------ la règle de fond
def test_aucun_appel_a_l_api_hors_du_module_des_credits():
    """L'Atelier ne parle jamais à l'API lui-même : ni adresse, ni clé, ni bibliothèque du fournisseur dans son code.
    Seul `outils/credits_api` le fait, derrière ses plafonds (les mots cherchés sont écrits en morceaux pour que ce
    test ne se trouve pas lui-même)."""
    interdits = [re.compile(m, re.I) for m in (
        "api\\." + "anthropic" + "\\.com", "x-api" + "-key", "ANTHROPIC" + "_API_KEY", "sk-" + "ant-",
        r"^\s*(import|from)\s+" + "anthropic" + r"\b", "anthropic" + r"-version", r"/v1/" + "messages")]
    trouves, lus = [], 0
    for racine, dossiers, fichiers in os.walk(ATELIER):
        dossiers[:] = [d for d in dossiers if d not in ("__pycache__", ".pytest_cache")]
        for nom in fichiers:
            if not nom.endswith((".py", ".html", ".js", ".json", ".ps1", ".vbs", ".bat", ".md", ".txt")):
                continue
            chemin = os.path.join(racine, nom)
            with open(chemin, encoding="utf-8", errors="replace") as f:
                lignes = f.read().splitlines()
            lus += 1
            for n, ligne in enumerate(lignes, 1):
                if any(m.search(ligne) for m in interdits):
                    trouves.append(f"{os.path.relpath(chemin, ATELIER)}:{n}: {ligne.strip()[:120]}")
    assert lus > 40, "le parcours a bien lu le code de l'Atelier"
    assert not trouves, "appel direct à l'API hors de outils/credits_api :\n" + "\n".join(trouves)
    # Et l'Atelier passe bien par les deux fonctions du module commun, avec les usages du barème.
    with open(os.path.join(ATELIER, "noyau", "vision.py"), encoding="utf-8") as f:
        source = f.read()
    assert "c.controle_visuel(" in source and "c.traduire_prompt(" in source
    with open(os.path.join(DEPOT, "outils", "credits_api", "bareme.json"), encoding="utf-8") as f:
        usages = json.load(f)["usages"]
    from noyau import vision
    assert set(vision.USAGES.values()) <= set(usages), "les usages de l'Atelier existent dans le barème validé"
