"""Archives de la Galerie (SUIVI P-143) : « atelier.py archiver-galerie --avant DATE » range tout ce qui a été fait
avant cette date, quel que soit son type et son avis (validés compris), sans déplacer ni supprimer aucun fichier. La
Galerie ne le montre plus, sauf avec le filtre « archives » ; l'avis part avec l'élément ; un élément refait revient
tout seul, « à juger » ; les plus récents passent d'abord. Lancement :
python -m pytest outils/atelier_ia/tests/test_galerie_archives.py -q"""
import json
import os
import time

PAGE = {"origine": "page"}
BELIER = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen", "description": "un bélier des cendres"}


def faire_image(s, description):
    t = s.reussir("image", **PAGE, params={"description": description, "nombre": 1})
    return t, "image:" + os.path.basename(t["resultat"]["images"][0])


def cles(s, archives=""):
    return [e["cle"] for e in s.appel("GET", "/api/galerie" + ("?archives=" + archives if archives else ""))]


def test_archiver_toute_la_galerie_validés_compris(atelier_neuf):
    s = atelier_neuf().demarrer()
    image, cle_image = faire_image(s, "une vieille image d'essai")
    sujet = s.reussir("tout_en_un", **PAGE, criteres=BELIER, plan={"etapes": ["prompt", "image", "3d", "carte"]})
    cle_sujet = sujet["resultat"]["cle"]
    s.clic("/api/validation", {"cle": cle_sujet, "statut": "valide", "note": "beau bélier"})
    assert s.appel("GET", "/api/validation")[cle_sujet]["statut"] == "validé"
    avant = cles(s)
    assert cle_image in avant and cle_sujet in avant
    time.sleep(1.1)
    date = time.strftime("%Y-%m-%d %H:%M:%S")
    time.sleep(1.1)

    # --essai : rien n'est écrit.
    code, bilan, err = s.cli("archiver-galerie", "--avant", date, "--essai")
    assert code == 0 and bilan["essai"] and bilan["elements"] >= 2 and bilan["valides"] == 1, (bilan, err)
    assert cles(s) == avant and s.appel("GET", "/api/validation")[cle_sujet]["statut"] == "validé"

    # Pour de bon : tout sort de la Galerie, les fichiers restent, l'avis part dans l'archive.
    fichiers = [image["resultat"]["images"][0], sujet["resultat"]["glb"], sujet["resultat"]["resultat"]]
    code, bilan, err = s.cli("archiver-galerie", "--avant", date, "--lisible")
    assert code == 0 and bilan["elements"] >= 2 and cle_sujet in bilan["cles"] and cle_image in bilan["cles"], err
    assert bilan["valides"] == 1 and bilan["restent_dans_la_galerie"] == 0
    assert cles(s) == [], "la Galerie ne montre plus que les générations neuves"
    assert all(os.path.exists(f) for f in fichiers if f), "aucun fichier déplacé ni supprimé"
    ranges = {e["cle"]: e for e in s.appel("GET", "/api/galerie?archives=seules")}
    assert cle_sujet in ranges and ranges[cle_sujet]["statut"] == "validé" and ranges[cle_sujet]["note"] == "beau bélier"
    assert cle_sujet not in s.appel("GET", "/api/validation"), "l'avis est parti avec l'élément"
    with open(os.path.join(os.path.dirname(sujet["resultat"]["glb"]), "..", "..", "galerie_archives.json"),
              encoding="utf-8") as f:
        assert json.load(f)[cle_sujet]["avis"]["note"] == "beau bélier", "l'avis est gardé dans l'archive, pour la trace"
    # Relancer ne range rien de plus.
    code, bilan, _ = s.cli("archiver-galerie", "--avant", date)
    assert code == 0 and bilan["elements"] == 0

    # Une génération neuve est visible, les plus récentes d'abord.
    _, neuve = faire_image(s, "une image neuve")
    time.sleep(1.1)
    _, plus_neuve = faire_image(s, "une image encore plus neuve")
    assert cles(s)[:2] == [plus_neuve, neuve]

    # Le sujet validé est refait (un de ses fichiers est plus récent) : il revient tout seul, « à juger ».
    ref = os.path.join(os.path.dirname(sujet["resultat"]["resultat"]), "reference.png")
    futur = time.time() + 5
    os.utime(ref, (futur, futur))
    # La liste de la Galerie est gardée 4 s tant que la file ne bouge pas (galerie.DUREE_CACHE) : on la relit.
    limite = time.time() + 15
    while True:
        vus = {e["cle"]: e for e in s.appel("GET", "/api/galerie")}
        if cle_sujet in vus or time.time() > limite:
            break
        time.sleep(0.5)
    assert cle_sujet in vus and vus[cle_sujet]["statut"] == "à juger" and not vus[cle_sujet]["rangee"]
    assert cle_image not in vus

    # --remettre : tout ressort, l'avis revient.
    os.utime(ref, (futur - 3600, futur - 3600))
    code, bilan, err = s.cli("archiver-galerie", "--remettre")
    assert code == 0 and bilan["remettre"] and bilan["elements"] >= 2, err
    assert cle_image in cles(s) and cle_sujet in cles(s)
    assert s.appel("GET", "/api/validation")[cle_sujet]["statut"] == "validé"


def test_date_obligatoire_et_lisible(atelier_neuf):
    s = atelier_neuf().demarrer()
    code, _, err = s.cli("archiver-galerie")
    assert code == 1 and "--avant" in err
    code, _, err = s.cli("archiver-galerie", "--avant", "hier soir")
    assert code == 1 and "n'est pas une date" in err


def test_tout_en_un_depuis_un_element_sans_modele_3d(atelier_neuf):
    """Bug vu par jonathan (02/12) : « je ne peux pas générer un Tout-en-un s'il n'y a pas de modèle 3D ». Depuis une
    image de la Galerie (aucun modèle), le Tout-en-un part de cette image et fait la 3D ; la page le propose."""
    s = atelier_neuf().demarrer()
    image, cle = faire_image(s, "un hérisson des cendres")
    prop = s.appel("GET", "/api/tout_en_un/depuis?cle=" + cle)
    assert "3d" not in prop["faites"] and "image" in prop["faites"] and "3d" in prop["a_lancer"], prop
    # Même si on ne coche que la fiche, la 3D se fait : il n'y a rien à garder pour elle.
    r = s.appel("POST", "/api/tout_en_un/depuis", {"cle": cle, "etapes": ["carte"], "origine": "page"})
    t = s.attendre(r["id"])
    assert t["etat"] == "fini", t.get("message")
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        et = json.load(f)["etapes"]
    assert et["image"]["garde"] and os.path.isfile(et["3d"]["glb"]) and et["carte"]
    assert os.path.isfile(t["resultat"]["glb"])
    # La page ne cache plus le bloc « Compléter avec le Tout-en-un » aux éléments sans modèle.
    assert "x.type !== 'audio' ? 'block'" in s.page("/galerie")


def test_nouveaux_dans_un_autre_projet_et_tous_les_projets(atelier_neuf):
    """Vu le 02/12 : un modèle fini dans un autre projet restait invisible pour qui regardait Pacte de Cendre. La
    Galerie et le tableau de bord signalent ce qui est neuf ailleurs, et « Tous les projets » montre tout.
    (04/12 : l'essai se fait dans un projet ordinaire, plus dans Essais libres : ce projet est privé et ne doit
    justement plus être cité ailleurs, voir test_interface.)"""
    s = atelier_neuf().demarrer()
    assert s.appel("GET", "/galerie/ailleurs") == []
    autre = s.appel("POST", "/api/projets", {"nom": "Autre projet"})["id"]
    t = s.reussir("image", **PAGE, projet=autre, params={"description": "une image d'essai", "nombre": 1})
    cle = "image:" + os.path.basename(t["resultat"]["images"][0])
    limite = time.time() + 15
    while True:  # liste gardée 4 s (galerie.DUREE_CACHE)
        ail = s.appel("GET", "/galerie/ailleurs")
        if ail or time.time() > limite:
            break
        time.sleep(0.5)
    assert ail == [{"projet": autre, "nom": ail[0]["nom"], "nouveaux": 1}], ail
    assert s.appel("GET", "/galerie/ailleurs?projet=" + autre) == [], "pas de bandeau pour son propre projet"
    tous = {e["cle"]: e for e in s.appel("GET", "/galerie/donnees?projet=*")}
    assert cle in tous and tous[cle]["projet"] == autre and tous[cle]["projet_nom"]
    assert cle not in [e["cle"] for e in s.appel("GET", "/galerie/donnees")], "le projet par défaut reste à part"