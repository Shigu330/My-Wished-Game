"""Le Studio (page /studio) et la règle « tout ce qu'un bouton fait, une commande et une route d'API le font aussi »
(jonathan, 03/12 : interface refaite, et Claude doit toujours pouvoir tout utiliser).

    python -m pytest outils/atelier_ia/tests/test_studio.py -q"""
import json
import os
import re
import urllib.request

import pytest

from conftest import ATELIER


def _page(atelier, chemin):
    with urllib.request.urlopen(f"http://127.0.0.1:{atelier.port}{chemin}", timeout=10) as r:
        return r.status, r.read().decode("utf-8")


def _source():
    with open(os.path.join(ATELIER, "statique", "studio.html"), encoding="utf-8") as f:
        return f.read()


def _motif(chemin):
    """« /api/demandes/{ident}/journal » -> expression qui reconnaît ses adresses réelles."""
    return re.compile("^" + re.sub(r"\\\{\w+\\\}", r"[^/]+", re.escape(chemin)) + "$")


def test_la_page_du_studio_est_servie_avec_ses_trois_panneaux(atelier):
    code, page = _page(atelier, "/studio")
    assert code == 200
    for repere in ('id="gauche"', 'id="centre"', 'id="droite"', 'id="generer"', 'id="voir-commande"', 'id="etapes"',
                   "model-viewer.min.js", "MODE SIMULATION"):
        assert repere in page, repere


def test_chaque_route_de_l_api_est_au_catalogue_avec_une_commande_qui_existe(atelier):
    import atelier as cli
    from web import actions, api
    catalogue = {(a["methode"], a["chemin"]) for a in actions.ACTIONS}
    routes = {(m, r.path) for r in api.routeur.routes for m in r.methods if m not in ("HEAD", "OPTIONS")}
    assert routes - catalogue == set(), "route d'API sans ligne dans web/actions.py (donc sans commande connue)"
    assert catalogue - routes == set(), "ligne de web/actions.py sans route"
    for a in actions.ACTIONS:
        mot = a["commande"].split()[1]
        assert mot in cli.COMMANDES, f"{a['nom']} : la commande « {mot} » n'existe pas dans atelier.py"
    # Le catalogue servi est le même, et la ligne de commande le rend.
    assert atelier.appel("GET", "/api/actions") == json.loads(json.dumps(actions.ACTIONS))
    code, r, err = atelier.cli("actions")
    assert code == 0 and len(r) == len(actions.ACTIONS), err


def test_le_studio_n_appelle_que_des_routes_du_catalogue():
    from web import actions
    appels = re.findall(r"api\('(GET|POST|PUT|DELETE)',\s*[`']([^`'?]+)", _source())
    assert len(appels) >= 12, "les appels du Studio n'ont pas été trouvés (la façon de les écrire a changé ?)"
    for methode, chemin in appels:
        chemin = re.sub(r"\$\{[^}]+\}", "x", chemin)
        if chemin.endswith("/"):  # « '/api/demandes/' + id »
            chemin += "x"
        assert chemin.startswith("/api/"), f"le Studio appelle {chemin} : hors de l'API"
        assert any(a["methode"] == methode and _motif(a["chemin"]).match(chemin) for a in actions.ACTIONS), \
            f"{methode} {chemin} : appelé par le Studio mais absent du catalogue des actions"
    # Aucun autre moyen de parler au serveur : un seul fetch, celui de la fonction api().
    assert _source().count("fetch(") == 1


def test_les_listes_de_choix_viennent_du_code_qui_les_applique(atelier):
    from travaux import modele3d, tout_en_un
    o = atelier.appel("GET", "/api/options")
    assert set(o["natures"]) == set(tout_en_un.NATURES) and "humain" in o["categories"]
    assert [f["cle"] for f in o["fiche"]] == list(tout_en_un.FICHE_CLES)
    assert o["etapes"]["3d"] and o["triangles"]["bornes"] == list(modele3d.TRIANGLES)
    assert o["textures_px"] == [0] + list(modele3d.TEXTURES_PX)
    code, r, _ = atelier.cli("options")
    assert code == 0 and r["formats"]["carre"]


def test_polygones_et_texture_vont_jusqu_a_la_finition(atelier):
    d = {"type": "tout_en_un", "projet": "essais_libres", "origine": "page", "triangles": 40000, "texture": 2048,
         "criteres": {"nature": "animal", "mouvement": "quadrupede", "description": "un renard roux"},
         "plan_modifie": {"etapes": ["prompt", "image", "3d", "finition"]}, "premier_jet": False}
    t = atelier.attendre(atelier.appel("POST", "/api/demandes", d)["id"])
    assert t["etat"] == "fini", t.get("message")
    assert t["params"]["plan"]["triangles"] == 40000 and t["params"]["plan"]["texture"] == 2048
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        rapport = json.load(f)["etapes"]["finition"]["rapport"]
    assert rapport["budget_triangles"] == [40000, 50000] and rapport["texture_px"] == 2048
    # Le sujet dit ses étapes faites à la Galerie (le Studio les montre en haut de l'aperçu).
    cle = atelier.appel("GET", "/api/demandes/" + t["id"])["cle_galerie"]
    el = next(e for e in atelier.appel("GET", "/api/galerie?projet=essais_libres") if e["cle"] == cle)
    assert {"prompt", "image", "3d", "finition"} <= set(el["faites"]) and "squelette" not in el["faites"]
    # Hors bornes : refusé tout de suite, avec la raison.
    for mauvais, mot in (({"triangles": 5}, "entre 500"), ({"texture": 1000}, "512, 1024")):
        try:
            atelier.appel("POST", "/api/demandes", dict(d, **mauvais))
            raise AssertionError("un réglage hors bornes a été accepté")
        except Exception as e:
            assert getattr(e, "code", 0) == 400 and mot in e.detail, e
    # Un modèle 3D seul les accepte en paramètres.
    r = atelier.appel("POST", "/api/apercu", {"type": "modele3d", "categorie": "creature",
                                              "params": {"description": "un renard", "triangles": 20000}})
    assert r["prompt"].startswith("un renard")


def test_une_page_qui_envoie_des_criteres_recoit_le_prompt_assemble(atelier):
    """Le Studio envoie la catégorie et la fiche, pas un prompt : l'Atelier assemble, comme pour Claude."""
    d = {"type": "image", "projet": "essais_libres", "origine": "page", "categorie": "humain",
         "criteres": {"nature": "humain", "description": "une chasseuse", "cheveux": "short red hair"},
         "params": {"description": "une chasseuse", "format": "carre", "nombre": 1}}
    t = atelier.attendre(atelier.appel("POST", "/api/demandes", d)["id"])
    assert t["etat"] == "fini" and t["origine"] == "page"
    assert "hair: short red hair" in t["params"]["prompt_brut"] and t["params"].get("prompt_assemble")
    assert not t["params"].get("brut"), "ce n'est pas un prompt brut : rien à signaler dans l'historique"


def test_les_commandes_qui_manquaient(atelier):
    code, r, err = atelier.cli("appel", "GET", "/api/sante")
    assert code == 0 and r["ok"], err
    code, r, err = atelier.cli("appel", "POST", "/api/pause", "--json", '{"pause": false}')
    assert code == 0 and r["pause"] is False, err
    code, _, err = atelier.cli("appel", "/api/sante")
    assert code == 2 and "il manque la méthode" in err
    code, _, err = atelier.cli("garder", "abc")
    assert code == 2 and "il manque" in err
    # Moteurs, étapes, polygones et texture d'un sujet neuf, par la ligne de commande (ce que le Studio règle).
    code, r, err = atelier.cli("demande", "tout-en-un", "--nature", "animal", "--description", "un blaireau",
                               "--projet", "essais_libres", "--modele-3d", "triposg", "--etapes", "prompt,image,3d",
                               "--triangles", "20000", "--attendre")
    assert code == 0, err
    plan = r["resultats"][0]["params"]["plan"]
    assert plan["modele_3d"] == "triposg" and plan["etapes"] == ["prompt", "image", "3d"] and plan["triangles"] == 20000


# ------------------------------------------------------------------ mode « étape par étape » (jonathan, 04/12)
def test_etape_par_etape_l_atelier_choisit_les_etapes_et_on_les_fait_une_a_une(atelier):
    """Le sujet dit ses étapes d'après ce qu'on veut faire ; la première demande ne fait que l'image, puis chaque
    étape se lance seule, dans l'ordre, jusqu'à la dernière. La ligne de commande fait le même parcours."""
    crit = {"nature": "animal", "mouvement": "quadrupede", "description": "un renard des cendres, étape par étape"}
    plan = atelier.appel("POST", "/api/tout_en_un/plan", {"criteres": crit})
    r = atelier.appel("POST", "/api/demandes", {"type": "tout_en_un", "projet": "essais_libres", "criteres": crit,
                                                "premier_jet": False, "plan_modifie": {"etapes": ["prompt", "image"]}})
    fini = atelier.attendre(r["id"])
    assert fini["etat"] == "fini", fini.get("message")
    sujet = os.path.basename(fini["resultat"]["dossier"])
    e = atelier.appel("GET", f"/api/tout_en_un/etapes?projet=essais_libres&sujet={sujet}")
    etats = {x["etape"]: x["etat"] for x in e["etapes"]}
    assert etats["prompt"] == etats["image"] == "faite" and etats["3d"] == "à faire" and etats["parties"] == "facultative"
    assert e["suivante"] == "3d" and e["image"] and not e["glb"] and e["cle"] == "3d:" + sujet
    assert e["demande"] == {"type": "tout_en_un", "projet": "essais_libres", "reprendre": sujet, "etapes": ["3d"],
                            "suite": False}
    assert f"--reprendre {sujet} --etapes 3d" in e["commande"]

    faites = []
    for _ in range(10):  # une étape à la fois : la suivante n'est proposée qu'une fois la précédente finie
        e = atelier.appel("GET", f"/api/tout_en_un/etapes?projet=essais_libres&sujet={sujet}")
        if not e["suivante"]:
            break
        avant = {x["etape"] for x in e["etapes"] if x["etat"] == "faite"}
        if len(faites) % 2:  # une fois sur deux par la ligne de commande : même effet que le bouton
            code, r, err = atelier.cli("etapes", sujet, "--projet", "essais_libres", "--suivante")
            assert code == 0 and r["etape"] == e["suivante"], err
        else:
            r = atelier.appel("POST", "/api/demandes", e["demande"])
        assert atelier.attendre(r["id"])["etat"] == "fini"
        apres = atelier.appel("GET", f"/api/tout_en_un/etapes?projet=essais_libres&sujet={sujet}")
        nouvelles = {x["etape"] for x in apres["etapes"] if x["etat"] == "faite"} - avant
        assert nouvelles == {e["suivante"]}, f"une seule étape devait se faire : {nouvelles}"
        faites.append(e["suivante"])
    attendues = [x for x in plan["etapes"] if x not in ("prompt", "image")]
    assert faites == attendues, "les étapes choisies par l'Atelier, dans l'ordre, et aucune autre"
    assert e["suivante"] is None and e["glb"] and "demande" not in e
    code, r, err = atelier.cli("etapes", sujet, "--projet", "essais_libres", "--suivante")
    assert code != 0 and "toutes les étapes sont faites" in (err or str(r))
    with pytest.raises(Exception) as x:
        atelier.appel("GET", "/api/tout_en_un/etapes?projet=essais_libres&sujet=sujet_absent")
    assert x.value.code == 400 and "introuvable" in x.value.detail


def test_le_studio_propose_le_mode_etape_par_etape_sans_case_a_cocher():
    page = _source()
    for repere in ("Étape par étape", "Tout d'un coup", 'id="parcours"', 'id="suite"', "/api/tout_en_un/etapes",
                   "Étape 1 : faire l", "Continuer", "reprendre: sujet",
                   # le sélecteur dit ce qu'on veut créer ; les étapes en découlent
                   "'Personnage'", "'Créature'", "'Icône'", "'Texture'", "'Musique'", "'Bruitage'"):
        assert repere in page, repere
    assert 'type="checkbox"' not in page, "les étapes ne se choisissent plus par des cases à cocher"
    assert "mode: 'pas'" in page, "le mode étape par étape est celui de départ"
    # L'interface tient la main : une phrase « À faire maintenant », des numéros, un exemple, et le reste replié.
    for repere in ('id="guide"', "À faire maintenant", "Rien à faire, patiente", 'id="mettre-exemple"',
                   'id="avances"', "Nouvelle création", '<i class="num">3</i>'):
        assert repere in page, repere
    assert page.index('id="bloc-etapes"') < page.index('id="avances"'), "les étapes passent avant les réglages avancés"


def test_la_vue_3d_garde_une_vraie_hauteur():
    """jonathan, 04/12 : « le modèle 3D est minuscule » : le panneau des essais d'image écrasait la vue 3D en un
    bandeau. La vue garde une hauteur plancher et c'est la colonne qui défile."""
    import os
    import re
    ici = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with open(os.path.join(ici, "statique", "studio.html"), encoding="utf-8") as f:
        page = f.read()
    m = re.search(r"#scene\{flex:1 0 clamp\((\d+)px,(\d+)vh,", page)
    assert m and int(m.group(1)) >= 320 and int(m.group(2)) >= 50, "la vue 3D doit garder une grande hauteur plancher"
    assert re.search(r"#centre\{[^}]*overflow-y:auto", page), "la colonne du milieu défile au lieu d'écraser la vue"
    assert "mv.cameraTarget = 'auto auto auto'" in page, "« Recentrer » recadre aussi la cible"


def test_le_champ_cache_d_un_moteur_reste_dans_son_cadre():
    """jonathan, 04/12 : en choisissant le moteur « hybride », toute la page remontait hors de l'écran. Le bouton
    radio caché était placé hors de son cadre : le navigateur faisait défiler la fenêtre pour le montrer."""
    import os
    import re
    ici = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    with open(os.path.join(ici, "statique", "studio.html"), encoding="utf-8") as f:
        page = f.read()
    assert re.search(r"\.moteur\{[^}]*position:relative", page), "le cadre du moteur ancre son champ caché"
    assert re.search(r"\.moteur input\{[^}]*top:0;left:0", page), "le champ caché reste dans le cadre"
    assert "html{overflow:hidden}" in page, "la fenêtre elle-même ne défile jamais"
    assert "Moteur de l'étape" in page and "plan_modifie: planModifie" in page


def test_le_nom_du_moteur_de_l_etape_n_est_plus_coupe_et_l_affinage_est_propose():
    """Vu sur le PC le 04/12 : dans « Moteur de l'étape », le nom du moteur était coupé (« (recom… ») par une largeur
    maximale de 250 px. La liste prend sa propre ligne et toute la largeur. Chaque essai d'image propose aussi
    « Affiner en qualité max » (décision du 04/12), par sa route du catalogue."""
    with open(os.path.join(ATELIER, "statique", "studio.html"), encoding="utf-8") as f:
        page = f.read()
    assert "max-width:250px" not in page
    assert re.search(r"#suite \.moteur-etape\{[^}]*flex-basis:100%", page), "la liste du moteur a sa propre ligne"
    assert "Affiner en qualité max" in page and "'/api/tout_en_un/affiner'" in page
