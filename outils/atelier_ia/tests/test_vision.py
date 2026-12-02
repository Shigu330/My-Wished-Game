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


def attendre_vision(s, ident, pret=lambda v: not v.get("en_attente"), delai=30):
    """La demande une fois son verdict de vision arrivé (il arrive APRÈS la fin de la demande, à part ; d'ici là
    la demande porte la marque « contrôle en cours »)."""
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


def controles_rendus(s, delai=60):
    """Attend que plus aucun contrôle ne soit en route. L'Atelier d'essai est partagé entre les fichiers de tests :
    le contrôle d'un résultat fait par un test précédent peut encore être en cours (vu sous Windows, plus lent),
    et il serait compté avec ceux du test qui commence."""
    limite = time.time() + delai
    while [t for t in s.appel("GET", "/api/file?limite=500")
           if t.get("etat") == "fini" and ((t.get("controle") or {}).get("vision") or {}).get("en_attente")]:
        assert time.time() < limite, "des contrôles par vision sont restés en attente"
        time.sleep(0.05)


def regler(s, page=False, **valeurs):
    entetes = {"Origin": f"http://127.0.0.1:{s.port}"} if page else None
    return s.appel("PUT", "/api/reglages", valeurs, entetes=entetes)


def element(s, cle):
    return next(e for e in s.appel("GET", "/api/galerie") if e["cle"] == cle)


def bareme_vide(dossier, usage="controle_atelier", **change):
    """Un barème où l'enveloppe de cet usage est vide (et sans réserve) : comme en fin de mois. Avec `change`,
    l'enveloppe reste pleine et seul ce champ de l'usage change (mode="manuel"…)."""
    with open(os.path.join(DEPOT, "outils", "credits_api", "bareme.json"), encoding="utf-8") as f:
        b = json.load(f)
    b["reserve"] = 0
    b["usages"][usage].update(change or dict(plafond=0, prioritaire=False))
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
    controles_rendus(atelier)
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
    # Six contrôles pour quatre résultats : le Tout-en-un fait aussi regarder son image de référence AVANT la 3D,
    # puis sa forme 3D AVANT le squelette (boucle « contrôler, corriger, recontrôler », P-129), en plus du contrôle
    # de son modèle fini.
    assert apres["appels"] == avant + 6 and apres["depense"] > 0, "chaque contrôle est compté dans l'enveloppe"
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
    controles_rendus(atelier)
    avant = atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"]
    t2 = attendre_vision(atelier, atelier.reussir("tout_en_un", reprendre=ident, etapes=["sons"], suite=False)["id"])
    assert t2["controle"]["vision"]["demande"] == t["id"], "le verdict gardé est celui du premier contrôle"
    assert t2["controle"]["vision"]["empreinte"] == date["empreinte"]
    assert atelier.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == avant
    # Refaire la FORME, c'est un autre modèle : il est regardé de nouveau.
    forme = attendre_vision(atelier, atelier.reussir("tout_en_un", reprendre=ident, etapes=["3d"], suite=False,
                                                     params={"graine": 5})["id"])
    assert forme["controle"]["vision"]["demande"] == forme["id"], "la forme refaite est regardée"
    controles_rendus(atelier)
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
    assert vision._empreinte([str(tmp_path / "absente.png")]) == "absent"
    copie = tmp_path / "copie_sous_un_autre_nom.png"
    copie.write_bytes(a.read_bytes())
    assert vision._empreinte([str(copie)]) == vision._empreinte([str(a)]), "la Galerie montre une copie du modèle"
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
    assert "/api/reglages" in page and "MODE SIMULATION : aucun modèle" in page, "le bandeau rouge est sur la page"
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
    """Le modèle local tient la carte graphique : son contrôle est une demande de la file, servie après tout ce qui
    attend, et jamais en même temps qu'une génération."""
    s = atelier_neuf(delai=1.2, simulation_vision_locale=True).demarrer()
    assert s.appel("GET", "/api/reglages")["local"]["disponible"]
    regler(s, controle="local")
    a = s.demander("image", attendre=False, description="un oiseau n° 1")["id"]
    b = s.demander("image", attendre=False, description="un oiseau n° 2")["id"]
    s.attendre(a)  # l'image 2 tient maintenant la carte, et le contrôle de l'image 1 se met à l'attendre
    limite = time.time() + 20
    while not [t for t in s.appel("GET", "/api/file") if t["type"] == "controle_vision"]:
        assert time.time() < limite, "le contrôle de la première image n'a pas été mis dans la file"
        time.sleep(0.02)
    # Un son demandé par un lot, APRÈS le contrôle, et qui n'a pas le modèle chargé pour lui : seule la priorité
    # (« Atelier » après tout le reste) le fait passer devant le contrôle.
    son = s.demander("bruitage", attendre=False, description="une cloche", origine="lot")["id"]
    finis = [attendre_vision(s, i, lambda v: v.get("fait")) for i in (a, b)]
    for t in finis:
        v = t["controle"]["vision"]
        assert v["ok"] and v["fournisseur"] == "local" and v["cout"] == 0 and v["modele"] == "vision simulée"
        assert element(s, v["cle"])["vision_resume"] == "8/10"
    # Le verdict est recopié dans la demande un instant AVANT que la demande de contrôle passe « fini » : on attend
    # leur état final avant de les lire (sous Windows, la lecture tombait entre les deux).
    controles = [s.attendre(t["id"]) for t in s.appel("GET", "/api/file") if t["type"] == "controle_vision"]
    assert len(controles) == 2 and all(t["origine"] == "Atelier" and t["etat"] == "fini" for t in controles)
    assert {t["params"]["pour"] for t in controles} == {a, b}
    assert min(t["fin"] for t in controles) >= s.attendre(son)["fin"], "le son du lot est passé avant les contrôles"
    # Une seule utilisation de la carte à la fois, contrôles compris (mesuré dans les faux moteurs).
    carte = s.appel("GET", "/api/sante")["simulation_carte"]
    assert carte["max"] == 1, "le modèle de vision et une génération ne tiennent jamais la carte ensemble"
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0, "aucun crédit dépensé"


def test_controle_local_rate_dit_pourquoi(atelier_neuf):
    """Un contrôle local en panne ou annulé ne laisse pas l'élément « en file » pour toujours."""
    s = atelier_neuf(delai=1.0, simulation_vision_locale=True).demarrer()
    regler(s, controle="local")
    # En panne : le faux modèle de vision plante.
    t = attendre_vision(s, s.reussir("image", description="un geai, vision en panne")["id"],
                        lambda v: v.get("cause") == "local_erreur")
    v = t["controle"]["vision"]
    assert not v["fait"] and "contrôle local en échec" in v["raison"] and "panne simulée" in v["raison"]
    assert t["controle"]["ok"] and element(s, v["cle"])["vision_resume"].startswith("non contrôlé : contrôle local en échec")
    # Annulé pendant qu'il attendait la carte (une autre image la tient).
    a = s.demander("image", attendre=False, description="une pie")["id"]
    s.demander("image", attendre=False, description="un merle")
    s.attendre(a)
    limite = time.time() + 20
    while True:
        attente = [x for x in s.appel("GET", "/api/file") if x["type"] == "controle_vision" and x["params"]["pour"] == a]
        if attente:
            break
        assert time.time() < limite
        time.sleep(0.02)
    s.appel("DELETE", f"/api/demandes/{attente[0]['id']}")
    t = attendre_vision(s, a, lambda v: v.get("cause") == "local_erreur")
    assert "contrôle local annulé" in t["controle"]["vision"]["raison"] and attente[0]["id"] in t["controle"]["vision"]["raison"]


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


# ------------------------------------------------------------------ le vrai lanceur du modèle local (llama.cpp)
def atelier_llama(atelier_neuf, tmp_path, **config):
    """Un Atelier dont le modèle local passe par le VRAI lanceur (vision/vision_locale.py + travaux/controle_vision.py),
    avec un faux « llama-mtmd-cli » (tests/faux_llama.py) à la place du programme : tout sauf le modèle est réel."""
    fichiers = {}
    for cle in ("poids", "projecteur"):
        fichiers[cle] = str(tmp_path / (cle + ".gguf"))
        with open(fichiers[cle], "wb") as fic:
            fic.write(b"GGUF")
    reglages_ = dict(simulation_vision_locale="reel", vision_programme=os.path.join(ATELIER, "tests", "faux_llama.py"),
                     vision_poids=fichiers["poids"], vision_projecteur=fichiers["projecteur"])
    reglages_.update(config)
    s = atelier_neuf(**reglages_)
    s.env["FAUX_LLAMA_TRACE"] = str(tmp_path / "trace_llama.jsonl")
    return s


def trace_llama(s):
    try:
        with open(s.env["FAUX_LLAMA_TRACE"], encoding="utf-8") as fic:
            return [json.loads(ligne) for ligne in fic if ligne.strip()]
    except OSError:
        return []


def test_controle_local_par_le_vrai_lanceur(atelier_neuf, tmp_path):
    """Réglage « local » : le programme du modèle est lancé une fois par contrôle, avec les images du résultat, la
    grille du contrôle et les réglages mesurés sur le PC ; sa réponse (un objet JSON au milieu de ses messages)
    devient le verdict, sans aucun crédit."""
    s = atelier_llama(atelier_neuf, tmp_path).demarrer()
    local = s.appel("GET", "/api/reglages")["local"]
    assert local["disponible"] and "Qwen3-VL" in local["nom"], local
    regler(s, controle="local")
    t = attendre_vision(s, s.reussir("image", description="un héron cendré")["id"], lambda v: v.get("fait"))
    v = t["controle"]["vision"]
    assert v["ok"] and v["note"] == 8 and v["fournisseur"] == "local" and v["cout"] == 0 and "Qwen3-VL" in v["modele"]
    assert v["resume"] == "Rien à signaler sur 1 image(s)."
    assert element(s, v["cle"])["vision_resume"] == "8/10"
    appel, = trace_llama(s)
    assert len(appel["images"]) == 1 and os.path.isabs(appel["images"][0])
    o = appel["options"]
    assert o[o.index("-ngl") + 1] == "99" and o[o.index("-c") + 1] == "8192" and "--no-warmup" in o
    assert o[o.index("-m") + 1].endswith("poids.gguf") and o[o.index("--mmproj") + 1].endswith("projecteur.gguf")
    texte = appel["texte"]
    assert "un héron cendré" in texte, "la description demandée est donnée au modèle, accents compris"
    assert "Le fond blanc uni est voulu" in texte, "sinon le modèle local signale le fond blanc comme un défaut"
    assert '"note"' in texte and texte.rstrip().endswith("}."), "le format de réponse demandé clôt la consigne"
    # Un défaut vu par le modèle local : signalé comme par l'API, le résultat reste (à juger par jonathan).
    t = attendre_vision(s, s.demander("image", description="un héron, défaut simulé")["id"], lambda v: v.get("fait"))
    v = t["controle"]["vision"]
    assert not v["ok"] and v["note"] == 4 and v["defauts"] == ["patte avant gauche en double (vue de face)"]
    assert t["etat"] == "fini" and t["controle"]["alertes"][0].startswith("vision : 4/10 · 1 défaut")
    carte = s.appel("GET", "/api/sante")["simulation_carte"]
    assert carte["max"] == 1, "le modèle de vision et une génération ne tiennent jamais la carte ensemble"
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0, "aucun crédit dépensé"


def test_controle_local_reponse_illisible_ou_programme_plante(atelier_neuf, tmp_path):
    """Le modèle répond sans note, ou le programme s'arrête sur une erreur : « non contrôlé » avec la fin de ce
    qu'il a écrit, jamais un verdict inventé."""
    s = atelier_llama(atelier_neuf, tmp_path).demarrer()
    regler(s, controle="local")
    for description, indice in (("un pic vert, vision en panne", "Je ne peux pas répondre"),
                                ("un pic noir, vision plantée", "CUDA error: out of memory")):
        t = attendre_vision(s, s.reussir("image", description=description)["id"],
                            lambda v: v.get("cause") == "local_erreur")
        v = t["controle"]["vision"]
        assert not v["fait"] and "pas de verdict lisible" in v["raison"] and indice in v["raison"], v
        assert t["controle"]["ok"], "ne pas avoir pu contrôler n'est pas un défaut"
        assert element(s, v["cle"])["vision_resume"].startswith("non contrôlé : contrôle local en échec")


def test_modele_local_incomplet_dit_quel_fichier_manque(atelier_neuf, tmp_path):
    """Un fichier du modèle manque sur le PC (poids pas encore téléchargés, moteur déplacé) : la page des réglages
    et la Galerie disent lequel et où il est attendu, et rien n'est mis dans la file."""
    s = atelier_llama(atelier_neuf, tmp_path, vision_poids=str(tmp_path / "pas_la.gguf")).demarrer()
    local = s.appel("GET", "/api/reglages")["local"]
    assert not local["disponible"] and "poids introuvable" in local["raison"] and "pas_la.gguf" in local["raison"]
    assert "programme" not in local["raison"] and "projecteur" not in local["raison"]
    regler(s, controle="local")
    t = attendre_vision(s, s.reussir("image", description="un grèbe")["id"])
    v = t["controle"]["vision"]
    assert not v["fait"] and v["cause"] == "local_absent" and "pas_la.gguf" in v["raison"]
    assert not [x for x in s.appel("GET", "/api/file") if x["type"] == "controle_vision"] and not trace_llama(s)


def test_fiche_du_modele_local_dans_le_registre():
    """La fiche de modeles.json décrit ce qui est installé sur le PC : chemins relatifs au dossier « local »
    (config.json peut les remplacer), licences écrites, modèle recommandé pour le contrôle."""
    from noyau import registre, vision
    from noyau.config import C
    assert registre.recommande("vision") == "qwen3_vl_8b"
    fiche = registre.entree("qwen3_vl_8b")
    assert fiche["moteur"] == "llama_cpp" and "Apache" in fiche["licence"] and "MIT" in fiche["licence"]
    chemins, manquants = vision.fichiers_locaux(fiche)
    assert set(chemins) == {"programme", "poids", "projecteur"} == set(manquants), "rien n'est installé ici"
    for cle, attendu in (("programme", "llama-mtmd-cli.exe"), ("poids", "Q4_K_M.gguf"), ("projecteur", "F16.gguf")):
        assert chemins[cle].startswith(C["local"] + os.sep) and chemins[cle].endswith(attendu), chemins[cle]
        assert "\\" not in chemins[cle].replace(C["local"], "") or os.sep == "\\"


def test_lanceur_local_lit_la_reponse_du_modele():
    """vision_locale.py seul (sans serveur) : la commande de llama.cpp et la lecture de sa sortie."""
    import importlib.util
    spec = importlib.util.spec_from_file_location("vl", os.path.join(ATELIER, "vision", "vision_locale.py"))
    vl = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(vl)
    cmd = vl.commande("llama-mtmd-cli.exe", "m.gguf", "p.gguf", ["a.png", "b.png"], "regarde")
    assert cmd[:5] == ["llama-mtmd-cli.exe", "-m", "m.gguf", "--mmproj", "p.gguf"]
    assert cmd[5:11] == ["--image", "a.png", "--image", "b.png", "-p", "regarde"] and cmd[11:] == vl.OPTIONS
    assert vl.commande("x.exe", "m", "p", [], "t", ["-c", 4096])[-2:] == ["-c", "4096"], "options de la fiche"
    consigne = vl.consigne("  Grille.  ", "un renard", "Le fond blanc uni est voulu.")
    assert consigne.startswith("Grille.\n") and "Description demandée : un renard" in consigne
    assert consigne.index("Contexte : Le fond blanc") < consigne.index("Méthode") < consigne.index('{"vu"')
    # La réponse arrive après les messages du programme, parfois dans ```json, parfois suivie d'autres accolades.
    sortie = ('llama_model_loader: kv {general.name = x}\nmain: {"note": "ceci est un message"\n'
              'Voici :\n```json\n{"ok": false, "note": 3, "defauts": ["œil manquant", 7], "resume": "Un œil."}\n```\n'
              'llama_perf: {total} = 8 s\n')
    assert vl.verdict_de(sortie) == {"ok": False, "note": 3, "defauts": ["œil manquant", "7"], "resume": "Un œil."}
    # Deux objets : c'est le DERNIER qui porte une note (le modèle se reprend parfois).
    assert vl.verdict_de('{"note": 2, "ok": false}\npuis\n{"note": 7, "ok": true}')["note"] == 7
    # Note écrite en texte, hors bornes, ou sans « ok » : ramenée à un verdict propre (et bornée, P-127).
    assert vl.verdict_de('{"note": "7", "defauts": []}') == {"ok": True, "note": 7, "defauts": [], "resume": ""}
    assert vl.verdict_de('{"note": -3}')["note"] == 0 and vl.verdict_de('{"note": 6.6}')["note"] == 7
    assert vl.verdict_de('{"note": 14}')["note"] == vl.PLAFOND_SANS_DEFAUT, "hors bornes puis plafonné"
    assert vl.verdict_de('{"note": 6, "defauts": ["une couture"]}')["ok"] is False, "un défaut sans « ok » : pas ok"
    # Pas de JSON mais une note écrite : on la prend ; rien du tout : erreur, jamais un verdict inventé.
    assert vl.verdict_de("Je dirais 6/10 pour ce modèle.") == {"ok": False, "note": 6, "defauts": [], "resume": ""}
    for illisible in ("", "Je ne peux pas répondre.", '{"ok": true}', '{"note": true}', '{"note": null}'):
        with pytest.raises(ValueError):
            vl.verdict_de(illisible)


def charger_lanceur():
    import importlib.util
    spec = importlib.util.spec_from_file_location("vl", os.path.join(ATELIER, "vision", "vision_locale.py"))
    vl = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(vl)
    return vl


def test_consigne_locale_voir_avant_de_comparer():
    """P-127 : la consigne demande d'abord ce qui est vu (espèce exacte, parties comptées), SANS la demande, puis la
    comparaison, et le format met « vu » avant la note : le modèle écrit ce qu'il voit avant de se juger."""
    vl = charger_lanceur()
    c = vl.consigne("Grille.", "une chouette effraie")
    assert c.index("1. Décris ce que tu vois AVANT de lire la demande") < c.index("2. Compare") < c.index("4. Note")
    assert "espèce exacte" in c and "une espèce voisine est une mauvaise espèce" in c and "comptées" in c
    j = c[c.index("Réponds"):]
    assert j.index('"vu"') < j.index('"parties"') < j.index('"espece_conforme"') < j.index('"defauts"') \
        < j.index('"defauts_graves"') < j.index('"note"') < j.index('"ok"')
    assert f"sans aucun défaut listé, {vl.PLAFOND_SANS_DEFAUT} au plus" in c and f"{vl.PLAFOND_GRAVE} au plus" in c \
        and f"mauvaise espèce, {vl.PLAFOND_ESPECE} au" in c, "les bornes dites au modèle sont celles du code"


def test_note_locale_bornee_par_ce_que_le_modele_a_ecrit():
    """P-127 : les quatre cas du PC (local trop indulgent) rejoués avec les réponses du modèle sous la nouvelle
    consigne : la note est bornée dans le code selon ce qu'il a lui-même vu, à 2 points près de l'API."""
    vl = charger_lanceur()

    def v(**x):
        return vl.verdict_de(json.dumps(x, ensure_ascii=False))
    # Grand-duc demandé comme chouette effraie : API 5. Le modèle dit 10 mais voit un grand-duc.
    g = v(vu="un grand-duc d'Europe", espece_conforme=False, defauts=[], note=10, ok=True, resume="Superbe.")
    assert g["note"] == vl.PLAFOND_ESPECE and not g["ok"] and abs(g["note"] - 5) <= 2
    assert g["defauts"][0].startswith("mauvaise espèce") and "grand-duc" in g["defauts"][0]
    assert g["note_modele"] == 10 and g["plafond"] == "mauvaise espèce : 10 ramené à 3"
    assert g["resume"] == "Vu : un grand-duc d'Europe. Superbe." and g["vu"] == "un grand-duc d'Europe"
    # Fouine presque sans queue : API 4. Le modèle dit 9 et range la queue en défaut grave.
    f = v(vu="une fouine", parties=["4 pattes", "queue très courte"], espece_conforme=True, defauts=["pelage lisse"],
          defauts_graves=["queue presque absente"], note=9, ok=True)
    assert f["note"] == vl.PLAFOND_GRAVE and not f["ok"] and abs(f["note"] - 4) <= 2
    assert f["defauts"] == ["queue presque absente", "pelage lisse"] and f["parties"][1] == "queue très courte"
    # Hérisson (API 6) et loutre (API 6) : 10 et 9 sans un mot de critique, ou avec un défaut mineur.
    h = v(vu="un hérisson", espece_conforme=True, defauts=[], defauts_graves=[], note=10, ok=True)
    assert h["note"] == vl.PLAFOND_SANS_DEFAUT and h["ok"] and abs(h["note"] - 6) <= 2
    assert h["plafond"] == "aucun défaut listé : 10 ramené à 8"
    lo = v(vu="une loutre", espece_conforme=True, defauts=["texture floue sur le dos"], note=9, ok=True)
    assert lo["note"] == vl.PLAFOND_DEFAUT and abs(lo["note"] - 6) <= 2
    # Une mauvaise espèce déjà écrite dans les défauts n'est pas répétée ; une note sous la borne n'est pas touchée.
    d = v(vu="un loup", espece_conforme=False, defauts_graves=["espèce : un loup, pas un renard"], note=2)
    assert d["defauts"] == ["espèce : un loup, pas un renard"] and d["note"] == 2 and "plafond" not in d
    # Un défaut grave n'est jamais « ok », même si le modèle le dit.
    assert not v(defauts_graves=["une patte en trop"], note=5, ok=True)["ok"]
    # Ancien format (sans « vu ») : la borne « aucun défaut » joue aussi.
    assert v(note=10, ok=True) == {"ok": True, "note": 8, "defauts": [], "resume": "", "note_modele": 10,
                                    "plafond": "aucun défaut listé : 10 ramené à 8"}


def test_rejouer_les_cas_du_pc(tmp_path):
    """P-127 : la commande que le PC lance sur `local\\installateurs\\vision\\cas_controle\\` (un dossier par cas :
    images, description.txt, note_api.txt) dit la note locale, celle de l'API, l'écart, si l'espèce est signalée, et
    finit en erreur si un cas ne passe pas. Le faux llama.cpp rend la réponse posée dans chaque dossier."""
    import subprocess
    import sys
    cas = tmp_path / "cas_controle"
    reponses = {
        "grand_duc": ("une chouette effraie", "5 espece", dict(vu="un grand-duc", espece_conforme=False, note=10)),
        "fouine": ("une fouine", "4", dict(vu="une fouine", defauts_graves=["queue absente"], note=9)),
        "herisson": ("un hérisson", "6", dict(vu="un hérisson", espece_conforme=True, defauts=[], note=10)),
        "loutre": ("une loutre", "6", dict(vu="une loutre", defauts=["dos flou"], note=9)),
    }
    for nom, (desc, api, rep) in reponses.items():
        (cas / nom).mkdir(parents=True)
        for k in range(2):
            (cas / nom / f"vue_{k}.png").write_bytes(b"png")
        (cas / nom / "description.txt").write_text(desc, encoding="utf-8")
        (cas / nom / "note_api.txt").write_text(api, encoding="utf-8")
        (cas / nom / "reponse.json").write_text(json.dumps(rep, ensure_ascii=False), encoding="utf-8")
    (cas / "sans_images").mkdir()
    for f in ("poids", "projecteur"):
        (tmp_path / (f + ".gguf")).write_bytes(b"GGUF")
    trace = tmp_path / "trace.jsonl"
    cmd = [sys.executable, os.path.join(ATELIER, "vision", "vision_locale.py"),
           "--programme", os.path.join(ATELIER, "tests", "faux_llama.py"), "--poids", str(tmp_path / "poids.gguf"),
           "--projecteur", str(tmp_path / "projecteur.gguf"), "--cas", str(cas)]
    env = dict(os.environ, PYTHONIOENCODING="utf-8")  # sous Windows, la sortie serait en cp1252
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", env=dict(env, FAUX_LLAMA_TRACE=str(trace)))
    assert r.returncode == 0, r.stdout + r.stderr
    assert "grand_duc : local 3/10 (le modèle disait 10) · API 5 · écart 2 · PASSE" in r.stdout
    assert "fouine : local 5/10 (le modèle disait 9) · API 4 · écart 1 · PASSE" in r.stdout
    assert "4 cas sur 4 passent" in r.stdout and "sans_images" not in r.stdout
    appels = [json.loads(x) for x in trace.read_text(encoding="utf-8").splitlines()]
    assert len(appels) == 4 and all(len(a["images"]) == 2 for a in appels)
    assert any("Description demandée : une chouette effraie" in a["texte"] for a in appels)
    # Un modèle qui voit la mauvaise espèce sans le dire (« espece_conforme » vrai) ne passe pas le cas.
    (cas / "grand_duc" / "reponse.json").write_text(json.dumps(dict(vu="une chouette", espece_conforme=True,
                                                                    defauts=["plumage terne"], note=6)), encoding="utf-8")
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", env=env)
    assert r.returncode == 1 and "grand_duc : local 6/10" in r.stdout and "NE PASSE PAS" in r.stdout
    assert "3 cas sur 4 passent" in r.stdout


def test_mauvaise_espece_vue_par_le_modele_local_dans_l_atelier(atelier_neuf, tmp_path):
    """P-127 de bout en bout : le modèle local voit une autre espèce que la demande et note 10 ; la Galerie montre
    3/10, la mauvaise espèce en premier défaut et ce qu'il a vu dans le résumé. Un 10 sans critique devient 8."""
    s = atelier_llama(atelier_neuf, tmp_path).demarrer()
    regler(s, controle="local")
    t = attendre_vision(s, s.reussir("image", description="une chouette effraie, mauvaise espèce simulée")["id"],
                        lambda v: v.get("fait"))
    v = t["controle"]["vision"]
    assert v["note"] == 3 and not v["ok"] and v["note_modele"] == 10 and "grand-duc" in v["defauts"][0]
    assert v["resume"].startswith("Vu : un grand-duc d'Europe") and element(s, v["cle"])["vision_resume"] == "3/10 · 1 défaut"
    t = attendre_vision(s, s.reussir("image", description="un hérisson, trop indulgent simulé")["id"],
                        lambda v: v.get("fait"))
    assert t["controle"]["vision"]["note"] == 8 and t["controle"]["vision"]["ok"]
    t = attendre_vision(s, s.reussir("image", description="une fouine, défaut grave simulé")["id"],
                        lambda v: v.get("fait"))
    v = t["controle"]["vision"]
    assert v["note"] == 5 and not v["ok"] and v["defauts"][0] == "queue presque absente"


def test_le_controle_juge_selon_le_projet(atelier_neuf, tmp_path):
    """La grille du contrôle est écrite pour le jeu. Pour un autre projet (« Essais libres »), le contrôleur reçoit
    le style de CE projet et l'ordre de ne pas juger celui du jeu ; il sait aussi que le fond blanc est voulu et
    qu'une image de référence ne doit montrer ni sol ni décor (défauts vus sur le PC le 01/12)."""
    s = atelier_llama(atelier_neuf, tmp_path).demarrer()
    regler(s, controle="local")
    fait = lambda v: v.get("fait")

    def texte_du_controle(type_, attendus=1, **corps):
        avant = len(trace_llama(s))
        t = attendre_vision(s, s.reussir(type_, **corps)["id"], fait)
        appels = trace_llama(s)[avant:]
        assert len(appels) == attendus, appels
        return t, appels[-1]["texte"]
    autre, jeu = "n'est PAS le jeu Pacte de Cendre", "Le fond blanc uni est voulu"
    _, texte = texte_du_controle("image", description="un renard roux")
    assert autre not in texte and jeu in texte, "dans le projet du jeu, la grille du jeu vaut telle quelle"
    _, texte = texte_du_controle("image", projet="essais_libres", description="un renard des sables")
    assert "« Essais libres », qui " + autre in texte and "Aucun style n'est imposé" in texte and jeu in texte
    s.appel("PUT", "/api/prompts?projet=essais_libres", {"bloc:style": "aquarelle douce"})
    t, texte = texte_du_controle("image", projet="essais_libres", description="un fennec")
    assert "Style demandé pour ce projet : aquarelle douce." in texte and "Aucun style" not in texte
    # Le bouton « Contrôler » de la Galerie donne les mêmes règles.
    avant = len(trace_llama(s))
    s.clic("/api/controles", {"cle": t["controle"]["vision"]["cle"], "projet": "essais_libres"})
    limite = time.time() + 30
    while len(trace_llama(s)) == avant:
        assert time.time() < limite, "le contrôle demandé depuis la Galerie n'est pas parti"
        time.sleep(0.05)
    texte = trace_llama(s)[-1]["texte"]
    assert "Élément de la Galerie" in texte and autre in texte and "aquarelle douce" in texte and jeu in texte
    # Un sol n'a pas de fond blanc ; un modèle 3D est montré avec sa référence, qui doit être sans sol ni décor.
    _, texte = texte_du_controle("sol", description="mousse")
    assert jeu not in texte and "coutures" in texte
    # Trois regards pour un Tout-en-un : son image de référence avant la 3D, sa forme 3D avant le squelette (P-129),
    # puis son modèle fini (le dernier).
    _, texte = texte_du_controle("tout_en_un", 3, projet="essais_libres", criteres=LOUP)
    assert "image de référence d'un sujet" in trace_llama(s)[-3]["texte"] and autre in trace_llama(s)[-3]["texte"]
    forme = trace_llama(s)[-2]
    assert "forme 3D d'un sujet" in forme["texte"] and autre in forme["texte"] and "[BLOQUANT]" in forme["texte"]
    assert [os.path.basename(f) for f in forme["images"]] == ["reference.png", "face.png", "dos.png", "profil.png", "dessus.png"]
    assert "un sol ou un décor dans la référence est un défaut à signaler" in texte and autre in texte
    assert "sujet du jeu" not in texte.split("Contexte : ")[1], "hors du jeu, le sujet n'est pas « un sujet du jeu »"
    _, texte = texte_du_controle("tout_en_un", 3, criteres=LOUP)
    assert "modèle 3D d'un sujet du jeu" in texte and autre not in texte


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


def test_le_bareme_de_jonathan_l_emporte_sur_le_reglage(atelier_neuf, tmp_path):
    """Usage mis en « manuel » dans le barème (passage au forfait) : le réglage « API » de l'Atelier ne le remplace
    pas, rien ne part à l'API."""
    s = atelier_neuf()
    s.env["CREDITS_API_BAREME"] = bareme_vide(str(tmp_path), mode="manuel")
    s.demarrer()
    e = s.appel("GET", "/api/reglages")
    assert e["reglages"]["controle"] == "api" and e["credits"]["usages"]["controle"]["mode_bareme"] == "manuel"
    t = attendre_vision(s, s.reussir("image", description="un putois")["id"])
    v = t["controle"]["vision"]
    assert not v["fait"] and v["cause"] == "manuel", v
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0


def test_simulation_des_credits_imposee(atelier_neuf):
    """Une variable déjà posée sur la machine ne rend pas l'appel réel pendant un essai en simulation."""
    s = atelier_neuf()
    s.env["CREDITS_API_SIMULATION"] = "0"
    s.env["CREDITS_API_DOSSIER"] = os.path.join(s.dossier, "ailleurs")
    s.demarrer()
    t = attendre_vision(s, s.reussir("image", description="une fouine")["id"])
    assert t["controle"]["vision"]["fait"] and t["controle"]["vision"]["fournisseur"] == "api"
    assert s.appel("GET", "/api/reglages")["credits"]["simulation"]
    assert os.path.isdir(os.path.join(s.projets, "credits_simulation")) and not os.path.exists(
        os.path.join(s.dossier, "ailleurs"))


# ------------------------------------------------------------------ arrêts, verdicts gardés
def test_controle_coupe_par_un_arret_brutal_repris_au_demarrage(atelier_neuf):
    s = atelier_neuf()
    s.env["ATELIER_SIMULATION_DELAI_CONTROLE"] = "30"  # le contrôle n'aura pas le temps de finir
    s.demarrer()
    t = s.reussir("image", description="une hermine")
    assert t["controle"]["vision"] == {"fait": False, "en_attente": True, "raison": "contrôle par vision en cours"}
    s.tuer()
    del s.env["ATELIER_SIMULATION_DELAI_CONTROLE"]
    s.demarrer()
    v = attendre_vision(s, t["id"])["controle"]["vision"]
    assert v["fait"] and v["demande"] == t["id"], "le contrôle coupé est reparti tout seul au démarrage"
    assert element(s, v["cle"])["vision_resume"] == "8/10"


def test_arret_propre_attend_le_controle_parti(atelier_neuf):
    s = atelier_neuf()
    s.env["ATELIER_SIMULATION_DELAI_CONTROLE"] = "1.5"
    s.demarrer()
    t = s.reussir("image", description="un loir")
    s.appel("POST", "/api/arret", {"mode": "apres"})
    assert s.attendre_arret(40) == 0
    with open(os.path.join(s.nuit, "controles.json"), encoding="utf-8") as f:  # à côté des avis du projet
        assert [v["fait"] for v in json.load(f).values()] == [True], "le verdict est rangé avant la sortie"
    s.demarrer()
    assert attendre_vision(s, t["id"])["controle"]["vision"]["fait"]
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 1, "contrôlé une seule fois"


def test_ligne_de_commande_attend_le_verdict(atelier_neuf):
    """« --attendre » rend la demande avec sa note, pas seulement « contrôle en cours »."""
    s = atelier_neuf()
    s.env["ATELIER_SIMULATION_DELAI_CONTROLE"] = "1.0"
    s.demarrer()
    code, sortie, erreur = s.cli("demande", "image", "--description", "une martre", "--attendre")
    vision = sortie["resultats"][0]["controle"]["vision"]
    assert code == 0 and vision["fait"] and vision["note"] == 8, sortie
    assert "contrôle par vision en cours" in erreur


def test_un_verdict_paye_n_est_pas_ecrase(atelier_neuf):
    s = atelier_neuf().demarrer()
    t = attendre_vision(s, s.reussir("tout_en_un", criteres=LOUP)["id"])
    cle, ident = t["controle"]["vision"]["cle"], t["resultat"]["cle"][3:]
    appels = lambda: s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"]
    # Trois contrôles payés pour un sujet neuf : son image de référence avant la 3D, sa forme 3D avant le squelette
    # (boucle « contrôler, corriger, recontrôler », P-129), puis son modèle fini. Avant P-129 il n'y en avait qu'un.
    assert appels() == 3
    # Nouveau regard demandé : payé une fois, et la demande d'origine porte le nouveau verdict.
    v = s.clic("/api/controles", {"cle": cle})
    assert v["fait"] and v["demande"] == "" and appels() == 4
    assert s.appel("GET", f"/api/demandes/{t['id']}")["controle"]["vision"]["demande"] == ""
    # Ce nouveau regard range la même empreinte que le contrôle automatique : refaire les sons ne repaie pas.
    attendre_vision(s, s.reussir("tout_en_un", reprendre=ident, etapes=["sons"], suite=False)["id"])
    assert appels() == 4
    # Réglage désactivé : ni un passage suivant ni le bouton n'effacent la note déjà payée.
    regler(s, controle="desactive")
    t2 = s.reussir("tout_en_un", reprendre=ident, etapes=["sons"], suite=False)
    time.sleep(0.5)
    assert "en_attente" not in (s.appel("GET", f"/api/demandes/{t2['id']}")["controle"].get("vision") or {})
    assert element(s, cle)["vision"]["fait"] and element(s, cle)["vision_resume"] == "8/10"
    v = s.clic("/api/controles", {"cle": cle})
    assert v["fait"] and v["note"] == 8 and v["dernier_essai"]["cause"] == "desactive"
    assert element(s, cle)["vision_resume"] == "8/10" and appels() == 4
    # L'origine « Atelier » reste réservée, aussi par la route « Tout-en-un depuis un élément ».
    r = s.appel("POST", "/api/tout_en_un/depuis", {"cle": cle, "etapes": ["sons"], "origine": "Atelier"})
    assert s.attendre(r["id"])["origine"] == "Claude"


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
    # La traduction se fait dans le travail, pas dans la requête : une demande refusée ne coûte rien, et un
    # modèle 3D traduit lui aussi son sujet.
    avant = s.appel("GET", "/api/reglages")["credits"]["usages"]["prompts"]["appels"]
    with pytest.raises(Refus):
        s.demander("image", description="une salamandre jamais vue", categorie="creature", nombre=99)
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["prompts"]["appels"] == avant
    attendu = s.demander("modele3d", attendre=False, description="un triton crêté")
    assert s.appel("GET", f"/api/demandes/{attendu['id']}")["params"]["prompt_brut"].startswith("un triton crêté")
    assert s.attendre(attendu["id"])["resultat"]["prompt"].startswith("simulated subject, ")
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["prompts"]["appels"] == avant + 1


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
    # L'annonce d'un NOUVEAU contrôle remplace l'ancien verdict si les fichiers ont changé…
    garde = vision.noter(p, "image:a.png", {"fait": False, "raison": "en file", "cause": "en_file", "en_file": "c2",
                                            "empreinte": "autre"})
    assert not garde["fait"] and vision.resume(garde) == "non contrôlé : en file"
    # … mais sur des fichiers inchangés, un « non contrôlé » n'efface jamais une note rendue.
    vision.noter(p, "image:b.png", {"fait": True, "ok": False, "note": 3, "defauts": ["x"], "empreinte": "e1"})
    garde = vision.noter(p, "image:b.png", {"fait": False, "raison": "enveloppe vide", "cause": "plafond", "empreinte": "e1"})
    assert garde["fait"] and garde["note"] == 3 and garde["dernier_essai"]["cause"] == "plafond"
    assert vision.resume(None) == "non contrôlé"
    assert vision.resume({"fait": True, "note": 3, "defauts": ["a", "b"]}) == "3/10 · 2 défauts"


def test_un_appel_payant_a_la_fois(tmp_path, monkeypatch):
    """Le module des crédits vérifie le plafond avant l'appel et note la dépense après : des contrôles lancés en même
    temps passeraient tous la vérification. L'Atelier n'en laisse partir qu'un à la fois."""
    import threading

    from noyau import vision
    vus = {"ensemble": 0, "max": 0}
    verrou = threading.Lock()

    class FauxCredits:
        class modes:
            mode_de = staticmethod(lambda usage, mode=None: "auto")

        @staticmethod
        def controle_visuel(images, description="", **k):
            with verrou:
                vus["ensemble"] += 1
                vus["max"] = max(vus["max"], vus["ensemble"])
            time.sleep(0.05)
            with verrou:
                vus["ensemble"] -= 1
            return {"fait": True, "ok": True, "note": 9, "defauts": [], "resume": "", "cout": 0.01, "fournisseur": "api"}

    monkeypatch.setattr(vision, "credits", lambda: FauxCredits)
    image = tmp_path / "a.png"
    image.write_bytes(b"x")
    p = {"id": "essai", "validation": str(tmp_path / "validation.json")}
    fils = [threading.Thread(target=vision.controler, args=(p, f"image:{i}.png", [str(image)]), kwargs={"reglage": "api"})
            for i in range(6)]
    for fil in fils:
        fil.start()
    for fil in fils:
        fil.join(20)
    assert vus["max"] == 1 and len(vision.controles(p)) == 6


def test_le_sujet_montre_au_controle(tmp_path):
    """Le contrôle compare le résultat à ce qui était demandé, pas à un nom de fichier."""
    from noyau import vision
    assert vision._sujet({"params": {"description": "un renard roux"}}) == "un renard roux"
    assert vision._sujet({"params": {"description": "2026-12-01_10-00_7.png", "prompt_brut": "un renard roux, assis",
                                     "version_de": "image:2026-12-01_10-00_7.png"}}) == "un renard roux, assis"
    fiche = tmp_path / "resultat.json"
    fiche.write_text(json.dumps({"plan": {"criteres": {"description": "un loup gris"}}}), encoding="utf-8")
    reprise = {"titre": "tout_x (refaire sons)", "params": {"reprendre": "tout_x", "etapes": ["sons"]},
               "resultat": {"resultat": str(fiche), "cle": "3d:tout_x"}}
    assert vision._sujet(reprise) == "un loup gris"
    assert vision._sujet({"titre": "sans rien", "params": {}}) == "sans rien"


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
        r"^\s*(import|from)\b.*\b" + "anthropic" + r"\b", "anthropic" + r"-version", r"/v1/" + "messages",
        r"import_module\(\s*['\"]" + "anthropic", r"\blire" + "_cle\\(", r"\bappel\." + "_requete",
        r"\bc\." + r"appel(er)?\b", r"credits_api\." + "(appel|noyau)")]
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


def test_le_controle_regarde_le_dos():
    """Un modèle fait depuis une seule image de face a un dos inventé (retour de jonathan du 01/12 : « le dos est
    pas cohérent avec l'avant ») : dès qu'une vue de dos est montrée, le contrôleur doit la comparer à l'avant."""
    from noyau import vision
    vues = ["/x/reference.png", "/x/face.png", "/x/dos.png", "/x/profil.png", "/x/dessus.png"]
    texte = vision._contexte({"type": "tout_en_un"}, vues)
    assert "Regarde aussi la vue « dos »" in texte and "dos incohérent avec l'avant" in texte
    assert "vue « dos »" not in vision._contexte({"type": "tout_en_un"}, ["/x/reference.png", "/x/face.png"])
    assert "vue « dos »" not in vision._contexte({"type": "image"}, ["/x/dossier.png"])
