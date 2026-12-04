"""L'interface complète de l'Atelier (jonathan, 04/12 : « une interface complète », pas une page posée à côté de
l'ancien site) : le même menu et le même habillage sur chaque page, un accueil, la file, les réglages, l'aide ; et
les modèles du jeu protégés dans la Galerie.

    python -m pytest outils/atelier_ia/tests/test_interface.py -q"""
import os
import re

import pytest

from conftest import ATELIER, Refus
from test_trouvailles import _modele

PROJET = "pacte_de_cendre"
PAGES = ("/accueil", "/studio", "/galerie", "/file", "/reglages", "/aide", "/sujets", "/tableau", "/journal")
MENU = ("/accueil", "/studio", "/galerie", "/file", "/reglages", "/aide", "/sujets", "/tableau", "/journal", "/ancien")


def test_chaque_page_porte_le_meme_menu_et_le_meme_habillage(atelier):
    for adresse in PAGES:
        page = atelier.page(adresse)
        assert '<aside id="am"' in page, f"{adresse} : le menu commun manque"
        assert "/statique/commun.css" in page and "/statique/commun.js" in page, f"{adresse} : habillage commun"
        menu = page[page.index('<aside id="am"'):page.index("</aside>")]
        for lien in MENU:
            assert f'href="{lien}"' in menu, f"{adresse} : le menu ne mène pas à {lien}"
        assert page.index('<aside id="am"') < page.index("commun.js"), f"{adresse} : le script commun suit le menu"
        if "<script>\n" in page:
            assert page.index("commun.js") < page.rindex("<script>\n"), f"{adresse} : icônes prêtes avant le script de la page"
        assert "MODE SIMULATION : aucun modèle" in page, f"{adresse} : le bandeau de simulation reste"
    # Les fichiers communs sont servis, et le menu n'apparaît pas en double dans une page montrée dans un cadre.
    assert "#am" in atelier.page("/statique/commun.css") and "html.cadre #am{display:none}" in atelier.page("/statique/commun.css")
    assert "ICONES" in atelier.page("/statique/commun.js") and "classList.add('cadre')" in atelier.page("/accueil")


def test_l_accueil_est_la_premiere_page_et_propose_tout_ce_que_le_studio_sait_creer(atelier):
    accueil = atelier.page("/")
    assert "Que veux-tu créer ?" in accueil and "Reprendre" in accueil and "Dernières créations" in accueil
    assert 'type="checkbox"' not in accueil
    with open(os.path.join(ATELIER, "statique", "studio.html"), encoding="utf-8") as f:
        studio = f.read()
    types_studio = re.findall(r"\[\['(\w+)'|^\s+\['(\w+)', '", studio[studio.index("const TYPES = "):studio.index("const AIDE_QUOI")], re.M)
    types_studio = [a or b for a, b in types_studio]
    choix = re.findall(r"\[\['(\w+)'|^\s+\['(\w+)', '", accueil[accueil.index("const CHOIX = "):accueil.index("let projet")], re.M)
    assert len(types_studio) == 9 and [a or b for a, b in choix] == types_studio, "une case de l'accueil par type du Studio"
    commun = atelier.page("/statique/commun.js")
    for t in types_studio:
        assert re.search(rf"\b{t}: s\(", commun), f"icône manquante : {t}"
    # Le Studio sait arriver de l'accueil (type choisi d'avance) et montrer une création faite.
    assert "q.get('quoi')" in studio and "q.get('voir')" in studio
    # Sans l'ancienne interface (essais, --sans-interface), /ancien l'explique dans l'aide au lieu d'une erreur.
    assert 'id="ancienne"' in atelier.page("/ancien")


def test_les_pages_ne_parlent_qu_a_des_routes_du_catalogue(atelier):
    """Chaque bouton a sa commande (jonathan, 03/12) : une page neuve n'appelle que des routes inscrites au catalogue."""
    connues = {re.sub(r"\{[^}]+\}", "{}", a["chemin"]) for a in atelier.appel("GET", "/api/actions")}
    for nom in ("accueil.html", "file.html", "reglages.html", "aide.html"):
        with open(os.path.join(ATELIER, "statique", nom), encoding="utf-8") as f:
            page = f.read()
        for route in set(re.findall(r"['\"`](/api/[a-z_/]+)", page)):
            route = route.rstrip("/")
            assert route in connues or any(c.startswith(route + "/{}") for c in connues), f"{nom} : {route} n'est pas au catalogue"


def test_la_sante_dit_la_pause_et_la_file_se_met_en_pause(atelier_neuf):
    a = atelier_neuf()
    a.demarrer()
    assert a.appel("GET", "/api/sante")["pause"] is False
    a.appel("POST", "/api/pause", {"pause": True})
    assert a.appel("GET", "/api/sante")["pause"] is True
    a.appel("POST", "/api/pause", {"pause": False})
    assert a.appel("GET", "/api/sante")["pause"] is False


def test_un_modele_du_jeu_ne_se_controle_pas_et_ne_se_complete_pas(atelier_neuf, tmp_path):
    jeu = tmp_path / "jeu" / "assets"
    (jeu / "monstres").mkdir(parents=True)
    _modele(str(jeu / "monstres" / "loup.glb"), socle=False, squelette=True)
    a = atelier_neuf()
    a.demarrer()
    a.appel("PUT", "/api/galerie/dossiers", {"dossiers": [str(jeu)]})
    cle = "jeu:0/monstres/loup.glb"
    assert a.appel("GET", f"/api/galerie?projet={PROJET}&type=jeu")[0]["cle"] == cle
    for methode, chemin, corps in (("POST", "/api/controles", {"projet": PROJET, "cle": cle}),
                                   ("POST", "/api/tout_en_un/depuis", {"projet": PROJET, "cle": cle, "etapes": ["finition"]}),
                                   ("GET", f"/api/tout_en_un/depuis?projet={PROJET}&cle={cle}", None)):
        with pytest.raises(Refus) as x:
            a.appel(methode, chemin, corps)
        assert x.value.code == 400 and "lecture seule" in x.value.detail, chemin
    assert [t for t in a.appel("GET", "/api/file") if t["etat"] in ("en attente", "en cours")] == [], "rien n'est parti dans la file"
    galerie = a.page("/galerie")
    assert "x.lecture_seule" in galerie and "'bloc-teu', 'boutons-orient', 'bloc-prompt'" in galerie


def test_une_demande_finie_donne_ses_fichiers_a_montrer(atelier):
    """jonathan, 04/12 : cliquer une demande finie dans la file montre l'image, le modèle 3D ou le son."""
    image = atelier.reussir("image", description="une clé rouillée", projet="essais_libres")
    d = atelier.appel("GET", f"/api/demandes/{image['id']}")
    assert d["cle_galerie"].startswith("image:") and len(d["fichiers"]["images"]) == 1
    assert atelier.appel("GET", d["fichiers"]["images"][0], brut=True)[:4] == b"\x89PNG", "l'image est servie telle quelle"
    son = atelier.reussir("bruitage", description="un pas sur du gravier", projet="essais_libres")
    assert atelier.appel("GET", f"/api/demandes/{son['id']}")["fichiers"]["sons"], "le son a son lecteur"
    modele = atelier.reussir("modele3d", description="un tonneau en bois", projet="essais_libres")
    assert atelier.appel("GET", f"/api/demandes/{modele['id']}")["fichiers"]["modeles"], "le modèle 3D se montre"
    # Le Studio s'en sert : fiche de Galerie cherchée dans le projet de la demande, sinon les fichiers eux-mêmes.
    with open(os.path.join(ATELIER, "statique", "studio.html"), encoding="utf-8") as f:
        studio = f.read()
    assert "d.projet !== E.projet" in studio and "d?.fichiers" in studio and "resultat-brut" in studio


def test_un_projet_s_archive_sans_rien_supprimer_et_se_remet(atelier_neuf):
    """Essai du PC du 04/12 : un projet créé pour rien restait dans toutes les listes. Archiver le retire des listes,
    garde ses fichiers, et se défait ; le projet du jeu et les essais libres ne s'archivent pas."""
    a = atelier_neuf()
    a.demarrer()
    p = a.appel("POST", "/api/projets", {"nom": "Modèles du jeu"})
    fichier = os.path.join(p["resultats"], "images", "garde.txt")
    with open(fichier, "w", encoding="utf-8") as f:
        f.write("à garder")
    code, r, err = a.cli("projet-archiver", p["id"])
    assert code == 0 and r["archive"], err
    assert p["id"] not in [x["id"] for x in a.appel("GET", "/api/projets")]
    tous = {x["id"]: x for x in a.appel("GET", "/api/projets?archives=1")}
    assert tous[p["id"]]["archive"] == r["archive"] and os.path.exists(fichier), "rien n'est supprimé"
    assert a.appel("GET", f"/api/galerie?projet={p['id']}") == [], "il se rouvre encore par son identifiant"
    code, liste, _ = a.cli("projets", "--archives")
    assert code == 0 and p["id"] in [x["id"] for x in liste]
    r = a.appel("POST", f"/api/projets/{p['id']}/archiver", {"remettre": True})
    assert r["archive"] == "" and p["id"] in [x["id"] for x in a.appel("GET", "/api/projets")]
    for protege in ("pacte_de_cendre", "essais_libres"):
        with pytest.raises(Refus) as x:
            a.appel("POST", f"/api/projets/{protege}/archiver", {})
        assert x.value.code == 400 and "ne s'archive pas" in x.value.detail
    with pytest.raises(Refus):
        a.appel("POST", "/api/projets/inconnu/archiver", {})


def test_un_projet_prive_n_est_jamais_nomme_hors_de_sa_propre_vue(atelier_neuf):
    """Essai du PC du 04/12 : le bandeau « N nouveaux dans <projet> » de la Galerie nommait le projet des essais
    personnels de jonathan. Un projet privé (« Essais libres » d'office) ne paraît que dans sa propre vue : ni
    bandeau, ni « Tous les projets », ni titre de ses demandes dans la file, la santé ou le journal."""
    import json
    a = atelier_neuf()
    a.demarrer()
    prives = {p["id"]: p["prive"] for p in a.appel("GET", "/api/projets")}
    assert prives == {"pacte_de_cendre": False, "essais_libres": True}
    secret = "un sujet très personnel"
    ident = a.appel("POST", "/api/demandes", {"type": "image", "projet": "essais_libres", "categorie": "concept",
                                              "params": {"description": secret}})["id"]
    rate = a.appel("POST", "/api/demandes", {"type": "image", "projet": "essais_libres", "categorie": "concept",
                                             "params": {"description": secret + ", panne simulée"}})["id"]
    assert a.attendre(ident)["etat"] == "fini" and a.attendre(rate)["etat"] == "échec"

    def nulle_part(reponse, quoi):
        texte = json.dumps(reponse, ensure_ascii=False)
        assert secret not in texte and "essais_libres" not in texte and "Essais libres" not in texte, quoi
    # Vu d'ailleurs : la demande garde sa place dans la file, sans titre, sans projet, sans paramètres.
    for adresse in ("/api/file", "/api/file?vue=pacte_de_cendre", "/api/suivi?depuis=-1&vue=pacte_de_cendre"):
        r = a.appel("GET", adresse)
        lignes = r["file"] if isinstance(r, dict) else r
        voilee = next(t for t in lignes if t["id"] == ident)
        assert voilee["prive"] and voilee["titre"] == "Demande d'un projet privé" and "params" not in voilee, adresse
        nulle_part(lignes, adresse)
    nulle_part(a.appel("GET", "/galerie/ailleurs?projet=pacte_de_cendre"), "bandeau des nouveautés")
    nulle_part(a.appel("GET", "/galerie/donnees?projet=*"), "« Tous les projets »")
    nulle_part(a.appel("GET", "/api/journal")["echecs"], "journal")
    nulle_part(a.appel("GET", "/api/sante"), "santé (dernier échec et liste des projets)")
    journal = a.appel("GET", "/api/journal?lignes=2000")["texte"]
    assert f"demande {rate} · " in journal and secret not in journal, "le journal du serveur ne recopie pas le sujet"
    # Dans sa propre vue, tout est là.
    for adresse in ("/api/file?projet=essais_libres", "/api/file?vue=essais_libres"):
        chez_lui = next(t for t in a.appel("GET", adresse) if t["id"] == ident)
        assert secret in chez_lui["titre"] + json.dumps(chez_lui["params"], ensure_ascii=False) and not chez_lui.get("prive")
    assert len(a.appel("GET", "/galerie/donnees?projet=essais_libres")) >= 1
    # Le réglage : un autre projet devient privé, et le redevient public, par l'API et par la commande.
    p = a.appel("POST", "/api/projets", {"nom": "Brouillons"})
    a.attendre(a.appel("POST", "/api/demandes", {"type": "image", "projet": p["id"], "categorie": "concept",
                                                 "params": {"description": "un phare"}})["id"])
    assert [x["projet"] for x in a.appel("GET", "/galerie/ailleurs?projet=pacte_de_cendre")] == [p["id"]]
    code, r, err = a.cli("projet-prive", p["id"])
    assert code == 0 and r["prive"], err
    assert a.appel("GET", "/galerie/ailleurs?projet=pacte_de_cendre") == []
    assert a.appel("POST", f"/api/projets/{p['id']}/prive", {"prive": False})["prive"] is False
    assert [x["projet"] for x in a.appel("GET", "/galerie/ailleurs?projet=pacte_de_cendre")] == [p["id"]]


def test_les_anciennes_lignes_du_journal_d_une_demande_privee_sont_voilees(tmp_path, monkeypatch):
    """Essai du PC du 04/12 : quatre lignes « CONTRÔLE · demande … » déjà écrites recopiaient la description d'une
    image d'un projet privé. Elles sont voilées à la lecture ; celles des autres projets restent entières."""
    from noyau import journal
    monkeypatch.setattr(journal, "DOSSIER", str(tmp_path))
    monkeypatch.setattr(journal, "SERVEUR", str(tmp_path / "serveur.log"))
    journal.ecrire("1ad5dc2b", "demande 1ad5dc2b · image · projet essais_libres · origine page · sujet secret")
    journal.ecrire("0b0b0b0b", "demande 0b0b0b0b · image · projet pacte_de_cendre · origine page · une loutre")
    with open(journal.SERVEUR, "w", encoding="utf-8") as f:
        f.write("=== Atelier démarré ===\n"
                "CONTRÔLE · demande 1ad5dc2b · sujet secret : 2 défauts · détail secret du contrôle\n"
                "ÉCHEC · demande 1ad5dc2b · image · sujet secret : panne\n"
                "CONTRÔLE · demande 0b0b0b0b · une loutre : 1 défaut · deux queues\n"
                "CONTRÔLE · demande ffffffff · demande sans journal : gardée telle quelle\n")
    texte = journal.lire_serveur(100, {"essais_libres"})
    assert "secret" not in texte and texte.count("demande 1ad5dc2b · projet privé") == 2
    assert "une loutre : 1 défaut · deux queues" in texte and "demande sans journal" in texte
    assert "secret" in journal.lire_serveur(100), "sans projet privé, rien n'est retiré"
