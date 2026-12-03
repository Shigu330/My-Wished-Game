"""L'Atelier n'écoute que sur le PC, mais un site ouvert dans le navigateur peut essayer de lui parler : ces tests
vérifient qu'il refuse ce qui ne vient pas de ses propres pages, et qu'aucune adresse ne sort des dossiers servis."""
import os

import pytest

from conftest import Refus


def test_hote_etranger_refuse(atelier):
    with pytest.raises(Refus) as e:
        atelier.appel("GET", "/api/file", entetes={"Host": "site-malveillant.example"})
    assert e.value.code == 403 and "adresse refusée" in e.value.detail
    assert atelier.appel("GET", "/api/file", entetes={"Host": f"localhost:{atelier.port}"}) is not None


def test_origine_etrangere_ne_peut_rien_modifier(atelier):
    demande = {"type": "image", "origine": "page", "params": {"description": "lancée par un autre site"}}
    avant = len(atelier.appel("GET", "/api/file"))
    for chemin, corps in (("/api/demandes", demande), ("/api/arret", {"mode": "maintenant"}),
                          ("/galerie/valider", {"cle": "image:x.png", "statut": "validé"})):
        with pytest.raises(Refus) as e:
            atelier.appel("POST", chemin, corps, entetes={"Origin": "https://site-malveillant.example"})
        assert e.value.code == 403 and "origine refusée" in e.value.detail, chemin
    assert len(atelier.appel("GET", "/api/file")) == avant and atelier.appel("GET", "/api/sante")["arret"] is None
    meme = {"Origin": f"http://127.0.0.1:{atelier.port}"}
    ident = atelier.appel("POST", "/api/demandes", demande, entetes=meme)["id"]
    assert atelier.attendre(ident)["etat"] == "fini", "les pages de l'Atelier, elles, peuvent tout faire"


def test_seul_jonathan_valide(atelier):
    """Rien n'entre dans le jeu sans le oui de jonathan : un script (donc Claude) peut noter « à refaire » ou
    « rejeté » sous son nom, mais pas « validé » ; s'il transmet un oui de jonathan, l'historique le dit."""
    t = atelier.reussir("image", origine="Claude", projet="essais_libres", params={"description": "une lanterne"})
    cle, base = t["cle_galerie"], {"projet": "essais_libres", "cle": t["cle_galerie"]}
    for chemin in ("/api/validation", "/galerie/valider"):
        with pytest.raises(Refus) as e:
            atelier.appel("POST", chemin, dict(base, statut="valide"))
        assert e.value.code == 400 and "seul jonathan valide" in e.value.detail, chemin
        with pytest.raises(Refus):
            atelier.appel("POST", chemin, dict(base, statut="valide", auteur="Claude"))
    assert cle not in atelier.appel("GET", "/api/validation?projet=essais_libres")
    assert atelier.appel("POST", "/api/validation", dict(base, statut="a_refaire", note="trop sombre"))["auteur"] == "Claude"
    relais = atelier.appel("POST", "/api/validation", dict(base, statut="valide", auteur="jonathan", note="« ok la lanterne »"))
    assert relais["auteur"] == "jonathan (transmis par un script)"
    assert atelier.clic("/api/validation", dict(base, statut="valide", auteur="Claude"))["auteur"] == "jonathan", \
        "dans une page, c'est toujours jonathan, quoi que dise la demande"
    # « Garder celui-ci » d'une comparaison valide aussi : même règle.
    r = atelier.demander("image", attendre=False, origine="Claude", projet="essais_libres",
                         params={"description": "un seau"}, comparer=["qwen_precis", "qwen_normal"])
    for i in r["ids"]:
        atelier.attendre(i)
    with pytest.raises(Refus) as e:
        atelier.appel("POST", f"/api/comparaisons/{r['comparaison']}/garder", {"id": r["ids"][0]})
    assert e.value.code == 400 and "seul jonathan valide" in e.value.detail


@pytest.mark.parametrize("chemin", [
    "/galerie/vignette?f=/etc/passwd",
    "/galerie/vignette?f=..%2F..%2F..%2Fetc%2Fpasswd",
    "/tableau/fichier?f=/etc/passwd",
    "/tableau/vignette?f=/etc/passwd",
    "/document?f=..%2F..%2F..%2F..%2Fetc%2Fpasswd",
    "/tout_en_un/..%2F..%2Fprojets?projet=pacte_de_cendre",
    "/voir?glb=https://site-malveillant.example/x.glb",
    "/nuit/..%2F..%2Fconfig.json",
])
def test_aucun_chemin_ne_sort_des_dossiers_servis(atelier, chemin):
    with pytest.raises(Refus) as e:
        atelier.appel("GET", chemin, brut=True)
    assert e.value.code in (400, 404), chemin


def test_orienter_un_fichier_hors_des_dossiers(atelier):
    r = atelier.appel("POST", "/galerie/orienter", {"glb": "/nuit/../../../etc/passwd", "lacet": 90})
    assert r == {"ok": False}
    assert not os.path.exists(os.path.join(atelier.nuit, "orientations_manuelles.json"))


def test_texte_dangereux_dans_une_page(atelier):
    """Une description contenant du HTML ne s'exécute pas dans la page de résultat (elle reste du texte)."""
    mechant = "un coffre </script><script>alert(1)</script><img src=x onerror=alert(2)>"
    t = atelier.reussir("tout_en_un", origine="page", criteres={"nature": "objet", "mouvement": "immobile",
                                                                 "description": mechant})
    page = atelier.page(t["resultat"]["page"])
    assert "</script><script>alert(1)" not in page, "le texte ne peut pas fermer la balise <script> de la page"
    r = atelier.demander("image", attendre=False, origine="page", comparer=["qwen_precis", "qwen_normal"],
                         titre="<img src=x onerror=alert(3)>", params={"description": "x"})
    for i in r["ids"]:
        atelier.attendre(i)
    assert "<img src=x onerror=alert(3)>" not in atelier.page(r["page"])


def test_la_sante_ne_compte_pas_comme_activite():
    """Un script qui surveille l'Atelier (GET /api/sante) ne doit pas l'empêcher de se mettre en veille."""
    import asyncio

    import web
    activite = {"t": 0.0}

    async def application(scope, receive, send):
        pass
    garde = web.Garde(application, activite)
    base = {"type": "http", "method": "GET", "headers": [(b"host", b"127.0.0.1:7860")]}
    asyncio.run(garde(dict(base, path="/api/sante"), None, None))
    assert activite["t"] == 0.0
    asyncio.run(garde(dict(base, path="/api/file"), None, None))
    assert activite["t"] > 0


def test_depot_du_jeu_modeles_et_documents_seulement(atelier):
    """Le tableau de bord montre les modèles et les documents du jeu, mais le dépôt n'est pas servi en entier :
    ni .git, ni un script, ni un réglage."""
    from conftest import DEPOT
    for chemin in ("/depot/.git/HEAD", "/depot/.git/config", "/depot/.gitattributes", "/depot/project.godot",
                   "/depot/outils/atelier_ia/atelier.py", "/depot/outils/atelier_ia/config.json",
                   "/document?f=.git/config", "/document?f=outils/atelier_ia/config.json",
                   "/document?f=project.godot"):
        with pytest.raises(Refus) as e:
            atelier.appel("GET", chemin, brut=True)
        assert e.value.code == 404, chemin
    assert "Pacte de Cendre" in atelier.page("/document?f=CLAUDE.md"), "un document du dépôt se lit toujours"
    modele = next((os.path.relpath(os.path.join(d, n), DEPOT).replace(os.sep, "/")
                   for d, _, noms in os.walk(os.path.join(DEPOT, "assets")) for n in noms if n.endswith(".glb")), None)
    if modele:  # (dans le cloud, c'est un pointeur LFS : seul compte le fait qu'il soit servi)
        assert atelier.appel("GET", "/depot/" + modele, brut=True)
