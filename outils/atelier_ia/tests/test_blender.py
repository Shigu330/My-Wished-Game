"""Les scripts Blender de la chaîne 3D (SUIVI P-121), essayés avec le VRAI Blender : squelette, parties, finition.

Les autres tests remplacent Blender par une simulation : ils disent ce que l'Atelier demande, pas ce que Blender en
fait. Ici, les fonctions de travaux/modele3d.py lancent les vrais scripts sur de petits modèles fabriqués par
tests/blender_essais.py (aucun fichier binaire dans le dépôt), et on mesure le fichier sorti.

Il faut Blender : soit le programme (variable ATELIER_BLENDER = chemin de blender), soit le module Python « bpy »
(pip install bpy==5.3.0, Python 3.13). Sans l'un ni l'autre, ces tests sont sautés ; la vérification GitHub
« Tests Atelier (Blender) » les rend obligatoires (ATELIER_BLENDER_OBLIGATOIRE=1).

    python -m pytest outils/atelier_ia/tests/test_blender.py -q"""
import importlib.util
import json
import math
import os
import shutil
import subprocess
import sys

import pytest

from conftest import ATELIER
from noyau import controle, simulation

ESSAIS = os.path.join(ATELIER, "tests", "blender_essais.py")
OBLIGATOIRE = os.environ.get("ATELIER_BLENDER_OBLIGATOIRE") == "1"


def _moteur():
    exe = os.environ.get("ATELIER_BLENDER", "")
    if exe:
        return [exe, "-b", "--factory-startup", "--python-exit-code", "1", "-P"]
    if importlib.util.find_spec("bpy"):
        return [sys.executable]
    return None


MOTEUR = _moteur()
if MOTEUR is None and not OBLIGATOIRE:
    pytestmark = pytest.mark.skip(reason="ni Blender (ATELIER_BLENDER) ni le module bpy sur cette machine")


def executer(script, *args, env=None):
    """Lance un script Blender et rend (code de sortie, sortie)."""
    r = subprocess.run(MOTEUR + [script, "--"] + [str(a) for a in args], capture_output=True, text=True,
                       encoding="utf-8", errors="replace", timeout=900,
                       env=dict(os.environ, PYTHONIOENCODING="utf-8", **(env or {})))
    return r.returncode, r.stdout + r.stderr


@pytest.fixture(scope="session")
def essais(tmp_path_factory):
    """Les modèles d'essai, fabriqués une seule fois par jeu d'options : essais(« animal », « --lacet », 65)."""
    if MOTEUR is None:
        pytest.fail("ATELIER_BLENDER_OBLIGATOIRE=1, mais ni Blender (ATELIER_BLENDER) ni le module bpy ne sont là")
    dossier = tmp_path_factory.mktemp("essais_blender")
    faits = {}

    def fabriquer(commande, *options):
        cle = (commande,) + tuple(str(o) for o in options)
        if cle not in faits:
            sortie = str(dossier / f"{commande}_{len(faits)}.glb")
            code, out = executer(ESSAIS, commande, sortie, *options)
            assert code == 0 and os.path.isfile(sortie), out[-1500:]
            faits[cle] = sortie
        return faits[cle]
    return fabriquer


def mesurer(glb):
    rapport = glb[:-4] + "_mesures.json"
    code, out = executer(ESSAIS, "mesurer", glb, rapport)
    assert code == 0, out[-1500:]
    with open(rapport, encoding="utf-8") as f:
        return json.load(f)


@pytest.fixture
def chaine(essais, monkeypatch, tmp_path):
    """travaux/modele3d.py hors simulation : ses commandes Blender sont lancées pour de bon (par le programme
    Blender ou par le module bpy), avec le squelette d'essai sous le nom « fox »."""
    from noyau.config import C
    from travaux import modele3d
    rig = tmp_path / "rig"
    rig.mkdir()
    shutil.copy(essais("squelette", "--doubles"), rig / "fox_copie.glb")
    etat = {"env": {}, "sorties": [], "lacet": (None, "")}

    def lancer(cmd, delai=3600, **_):
        cmd = [str(c) for c in cmd]
        assert cmd[:6] == [str(C["blender"]), "-b", "--factory-startup", "--python-exit-code", "1", "-P"], cmd[:7]
        r = subprocess.run(MOTEUR + cmd[6:], capture_output=True, text=True, encoding="utf-8", errors="replace",
                           timeout=delai, env=dict(os.environ, PYTHONIOENCODING="utf-8", **etat["env"]))
        etat["sorties"].append(r.stdout + r.stderr)
        return r.stdout + r.stderr
    monkeypatch.setattr(simulation, "active", lambda: False)
    monkeypatch.setattr(modele3d, "lancer", lancer)
    monkeypatch.setattr(modele3d, "lacet_connu", lambda *a, **k: etat["lacet"])
    monkeypatch.setitem(C, "rig", str(rig))
    etat.update(modele3d=modele3d, dossier=tmp_path, essais=essais)
    return etat


def copie(chaine, glb, nom="modele.glb"):
    """Le modèle d'essai, copié dans le dossier du test (les scripts écrivent leurs fichiers à côté)."""
    return shutil.copy(glb, str(chaine["dossier"] / nom))


def tete_du_cote_des_oreilles(m):
    """Vrai si les oreilles (point le plus haut du modèle) sont du côté de l'os de la tête, le long du corps."""
    milieu = (m["boite"][0][1] + m["boite"][1][1]) / 2
    return (m["haut"][1] - milieu) * (m["os"]["Head"][1] - m["os"]["Body"][1]) > 0


def triangles_par_materiau(m):
    return {nom: v["triangles"] for nom, v in m["materiaux"].items()}


# ---------------------------------------------------------------- squelette
@pytest.mark.parametrize("lacet", [0, 65, 140, 180])
def test_le_squelette_met_la_tete_du_bon_cote(chaine, lacet):
    """Quel que soit le sens du modèle sorti par l'IA, le lacet d'orientations.py met sa tête sur l'os de la tête."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", lacet))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    rapport = chaine["modele3d"].riguer(glb, "fox", sortie, lacet=lacet)
    assert rapport["sens"]["verifie"] is True and rapport["sens"]["retourne"] is False
    assert rapport["sens"]["source"] == "lacet" and rapport["sens"]["lacet"] == lacet
    assert rapport["poids"]["sans_poids"] == 0
    m = mesurer(sortie)
    assert tete_du_cote_des_oreilles(m), "la tête du modèle est sur les os de la queue"
    assert m["decroches"] == 0 and [o["sans_poids"] for o in m["objets"]] == [0]
    assert max(o["influences_max"] for o in m["objets"]) <= 4, "le jeu accepte 4 os par sommet au plus"
    # Le squelette d'essai porte chaque animation en double (comme fox.glb du jeu) : il n'en sort qu'un jeu, aux
    # noms nus, sinon le jeu prend la première du bon nom, pas forcément la bonne.
    assert m["animations"] == ["Idle", "Walk"] and rapport["animations_en_double"] == 2
    assert chaine["modele3d"].alertes_rig(rapport) == []


def test_sans_lacet_le_sens_est_dit_non_verifie(chaine):
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    rapport = chaine["modele3d"].riguer(glb, "fox", str(chaine["dossier"] / "modele_anime.glb"))
    assert rapport["sens"]["verifie"] is False and rapport["sens"]["source"] != "lacet"
    alertes = chaine["modele3d"].alertes_rig(rapport)
    assert len(alertes) == 1 and "sens tête / queue non vérifié" in alertes[0]


def test_le_demi_tour_retourne_le_modele(chaine):
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 65))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    rapport = chaine["modele3d"].riguer(glb, "fox", sortie, lacet=65, retourner=True)
    assert rapport["sens"]["retourne"] is True
    m = mesurer(sortie)
    assert not tete_du_cote_des_oreilles(m), "« retourner » doit mettre la tête du modèle de l'autre côté"
    assert m["decroches"] == 0 and [o["sans_poids"] for o in m["objets"]] == [0]


def test_modele_en_plusieurs_maillages(chaine):
    """Sortie hybride ou modèle par parties : plusieurs objets, plusieurs matériaux. Tout est réuni et pesé."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 140, "--maillages", 3, "--parties"))
    avant = mesurer(glb)
    assert len(avant["objets"]) == 3
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    rapport = chaine["modele3d"].riguer(glb, "fox", sortie, lacet=140)
    assert rapport["maillages_reunis"] == 3 and rapport["poids"]["sans_poids"] == 0
    m = mesurer(sortie)
    assert len(m["objets"]) == 1 and m["objets"][0]["armature"] is True
    assert triangles_par_materiau(m) == triangles_par_materiau(avant), "chaque partie garde son matériau"
    assert tete_du_cote_des_oreilles(m) and m["decroches"] == 0


def test_modele_deja_anime_ses_vieilles_animations_partent(chaine):
    """Le cas du blaireau de jonathan (01/12) : refaire le squelette d'un modèle déjà animé gardait les animations
    de l'ancien squelette à côté des nouvelles, et le jeu jouait les anciennes."""
    modele3d = chaine["modele3d"]
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    premier = str(chaine["dossier"] / "modele_anime.glb")
    modele3d.riguer(glb, "fox", premier, lacet=0)
    second = str(chaine["dossier"] / "modele_squelette.glb")
    rapport = modele3d.riguer(premier, "fox", second, lacet=0)
    # (Blender les nomme « Idle.001 » à l'import, le squelette ayant déjà pris ces noms.)
    assert [n.split(".")[0] for n in rapport["animations_retirees"]] == ["Idle", "Walk"]
    assert rapport["noms_animations"] == ["Idle", "Walk"] and rapport["animations"] == 2
    m = mesurer(second)
    assert m["animations"] == ["Idle", "Walk"] and len(m["objets"]) == 1
    assert tete_du_cote_des_oreilles(m) and m["decroches"] == 0 and m["objets"][0]["sans_poids"] == 0
    with pytest.raises(ValueError):  # jamais sur le fichier qu'il lit
        modele3d.riguer(premier, "fox", premier, lacet=0)
    assert mesurer(premier)["animations"] == ["Idle", "Walk"], "le modèle d'origine n'a pas bougé"


def test_aucun_sommet_ne_sort_sans_poids(chaine):
    """Des sommets que les poids automatiques ont laissés de côté (un sur sept ici) : ils suivent quand même."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    chaine["env"]["ATELIER_ESSAI_POIDS"] = "trous"
    rapport = chaine["modele3d"].riguer(glb, "fox", sortie, lacet=0)
    assert rapport["poids"]["sans_poids_avant"] >= rapport["poids"]["sommets"] // 7 > 100
    assert rapport["poids"]["methode"] == "automatique + voisins" and rapport["poids"]["sans_poids"] == 0
    m = mesurer(sortie)
    assert m["decroches"] == 0 and m["objets"][0]["sans_poids"] == 0
    assert chaine["modele3d"].alertes_rig(rapport) == [], "des sommets complétés par leurs voisins ne sont pas une alerte"


@pytest.mark.parametrize("essai, methode", [("vides", "transfert (repli)"),
                                            ("vides,sans_transfert", "os le plus proche")])
def test_poids_automatiques_en_echec(chaine, essai, methode):
    """Quand Blender ne trouve aucun poids, les replis prennent le relais et la demande le signale."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    chaine["env"]["ATELIER_ESSAI_POIDS"] = essai
    rapport = chaine["modele3d"].riguer(glb, "fox", sortie, lacet=0)
    assert methode in rapport["poids"]["methode"] and rapport["poids"]["sans_poids"] == 0
    assert rapport["poids"]["sans_poids_avant"] == rapport["poids"]["sommets"]
    m = mesurer(sortie)
    assert m["decroches"] == 0 and m["objets"][0]["sans_poids"] == 0
    alertes = chaine["modele3d"].alertes_rig(rapport)
    assert len(alertes) == 1 and "poids automatiques en échec" in alertes[0] and methode in alertes[0]


def test_un_squelette_impossible_ne_laisse_rien(chaine):
    """Le « squelette » n'en est pas un (un modèle sans os) : erreur dite, aucun fichier de résultat."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    from noyau.config import C
    shutil.copy(glb, os.path.join(C["rig"], "fox_copie.glb"))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    with pytest.raises(RuntimeError) as e:
        chaine["modele3d"].riguer(glb, "fox", sortie, lacet=0)
    assert str(e.value).startswith("squelette : ") and not os.path.exists(sortie)
    assert "RIG OK" not in chaine["sorties"][-1]


# ---------------------------------------------------------------- parties
PLAN = {"criteres": {"nature": "animal", "mouvement": "quadrupede", "description": "un bélier des cendres"}}


def test_les_yeux_et_les_sabots_sont_decoupes(chaine):
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 30))
    chaine["lacet"] = (30.0, "image")
    r = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), PLAN)
    assert set(r["parties"]) == {"corps", "yeux", "sabots"} and r["notes"] == [] and r["sens"] == "image"
    m, avant = mesurer(r["glb"]), mesurer(glb)
    parts = triangles_par_materiau(m)
    assert len(parts) == 3 and sum(parts.values()) == avant["triangles"], "la découpe ne retire aucun triangle"
    assert sorted(parts.values())[:2] == sorted([r["parties"]["yeux"], r["parties"]["sabots"]])


@pytest.mark.parametrize("lacet_annonce", [55, 78])
def test_les_yeux_sont_trouves_meme_si_le_lacet_est_un_peu_faux(chaine, lacet_annonce):
    """Le lacet vient d'une comparaison de silhouettes, il peut être faux de quelques degrés (ici 10 et 13 sur un
    modèle tourné de 65) : la découpe s'aligne sur l'axe long du corps avant de chercher les yeux en miroir."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 65))
    chaine["lacet"] = (float(lacet_annonce), "image")
    r = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), PLAN)
    assert set(r["parties"]) == {"corps", "yeux", "sabots"} and r["notes"] == []
    juste = chaine["essais"]("animal", "--lacet", 65)
    chaine["lacet"] = (65.0, "image")
    assert r["parties"] == chaine["modele3d"].decouper(copie(chaine, juste, "juste.glb"), str(chaine["dossier"]), PLAN)["parties"]


def test_les_bois_ne_prennent_pas_les_yeux(chaine):
    """Catégorie « cerf » (bois, cornes) : ce qui dépasse du haut de la tête part dans les bois, pas les yeux."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 30))
    chaine["lacet"] = (30.0, "image")
    quadrupede = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), PLAN)
    cerf = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), {"criteres": dict(PLAN["criteres"], description="un cerf")})
    assert cerf["categorie"] == "cerf" and "bois" in cerf["parties"]
    assert cerf["parties"]["yeux"] == quadrupede["parties"]["yeux"] > 0


@pytest.mark.parametrize("yeux, raison", [("masque", "trop grande"), ("clairs", "pas de petites taches sombres")])
def test_pas_de_faux_yeux(chaine, yeux, raison):
    """Bandeau sombre du blaireau, yeux clairs et bouche sombre : pas d'yeux inventés, et la demande dit pourquoi."""
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 30, "--yeux", yeux))
    chaine["lacet"] = (30.0, "image")
    r = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), PLAN)
    assert "yeux" not in r["parties"] and "sabots" in r["parties"]
    assert len(r["notes"]) == 1 and r["notes"][0].startswith("yeux non trouvés") and raison in r["notes"][0]


def test_sens_inconnu_la_decoupe_le_dit(chaine):
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    r = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), PLAN)
    assert r["sens"] == "inconnu" and any("sens du modèle inconnu" in n for n in r["notes"])


# ---------------------------------------------------------------- finition
def test_la_finition_garde_les_yeux_meme_avec_une_tete_dense(chaine):
    """35 000 triangles dont les deux tiers dans la tête : la réduction à 8 000 faisait disparaître les yeux (les
    plus petits triangles partent les premiers). Les petites parties gardent tous leurs triangles."""
    source = chaine["essais"]("animal", "--lacet", 30, "--finesse", 4, "--parties", "--normales", "--eclairage", "cote")
    avant = triangles_par_materiau(mesurer(source))
    assert sum(avant.values()) > 30000 and avant["yeux"] > 0 and avant["sabots"] > 0
    glb = copie(chaine, source)
    sortie, rapport = chaine["modele3d"].finir(glb, "creature", lacet=30)
    m = mesurer(sortie)
    apres = triangles_par_materiau(m)
    assert apres["yeux"] == avant["yeux"] and apres["sabots"] == avant["sabots"]
    assert 4000 < m["triangles"] <= rapport["avant"]["budget_triangles"][1] and rapport["apres"]["badge"] == "vert"
    reduction = rapport["etapes"]["reduction"]
    assert reduction["protection"] is True and reduction["taux_parties"] == 1.0
    assert reduction["taux_tete"] >= reduction["taux_reste"], "la tête n'est jamais moins bien servie que le corps"
    assert m["objets"][0]["groupes"] == 0, "les groupes de travail ne partent pas dans le fichier du jeu"
    assert controle.trous(source)["bords_ouverts"] == 0 and controle.trous(sortie)["bords_ouverts"] == 0
    assert rapport["apres"]["bords_ouverts"] == 0 and reduction["sommets_reunis"] > 0
    for palier in ("lod1", "lod2"):
        assert os.path.isfile(rapport["etapes"]["lod"][palier]["fichier"])
        assert controle.trous(rapport["etapes"]["lod"][palier]["fichier"])["bords_longueur"] < 0.5
    assert os.path.isfile(glb), "le modèle détaillé reste à côté du modèle léger"
    # La preuve que le test voit le défaut : sans la protection, les yeux perdent leurs triangles.
    glb2 = copie(chaine, source, "sans.glb")
    sortie2, _ = chaine["modele3d"].finir(glb2, "creature", options=("--sans-protection", "--sans-cuisson", "--sans-lod"))
    assert triangles_par_materiau(mesurer(sortie2)).get("yeux", 0) < avant["yeux"]


def test_la_finition_n_ouvre_pas_de_trous(chaine):
    """Le « modèle final » plein de trous vu par jonathan (01/12) : un GLB coupe le maillage à chaque couture de
    texture, et la réduction ouvrait le modèle le long de toutes les coutures. Les sommets sont d'abord réunis ;
    et si des trous s'ouvrent quand même, la finition échoue au lieu de rendre un modèle déchiré."""
    modele3d = chaine["modele3d"]
    source = chaine["essais"]("animal", "--lacet", 30, "--finesse", 3)
    brut = controle.modele_avec_trous(source)
    assert brut["mesures"]["bords_ouverts"] == 0 and brut["alertes"] == []
    assert brut["mesures"]["sommets"] > 2 * 9000, "le modèle d'essai doit être coupé le long de ses coutures"
    sortie, rapport = modele3d.finir(copie(chaine, source), "creature", lacet=30, options=("--sans-cuisson",))
    fini = controle.modele_avec_trous(sortie)
    assert fini["mesures"]["bords_ouverts"] == 0 and fini["alertes"] == [], fini
    assert rapport["avant"]["bords_ouverts"] == 0 and rapport["apres"]["bords_ouverts"] == 0
    assert rapport["apres"]["triangles"] < rapport["avant"]["triangles"]
    # Sans réunir les sommets (l'ancien comportement) : le contrôle des trous refuse, aucun fichier ne reste.
    dossier2 = chaine["dossier"] / "refus"
    dossier2.mkdir()
    glb2 = shutil.copy(source, str(dossier2 / "sans.glb"))
    (dossier2 / "sans_jeu_lod2.glb").write_bytes(b"vieux")  # reste d'une finition précédente
    with pytest.raises(RuntimeError) as e:
        modele3d.finir(glb2, "creature", lacet=30, options=("--sans-soudure",))
    assert "le modèle allégé a des trous" in str(e.value)
    assert sorted(os.listdir(dossier2)) == ["sans.glb"], "ni modèle, ni LOD, ni carte de normales, ni rapport"


@pytest.mark.parametrize("lacet", [0, 30, 90])
def test_la_finition_retire_l_eclairage_sans_toucher_aux_normales(chaine, lacet):
    """Le flanc de l'animal dépend du sens du modèle : l'éclairage de côté est retiré quel que soit le lacet."""
    source = chaine["essais"]("animal", "--lacet", lacet, "--normales", "--eclairage", "cote")
    glb = copie(chaine, source)

    def images(m):
        return {u: i for i in m["images"] for u in i["usages"]}
    avant = images(mesurer(glb))
    sortie, rapport = chaine["modele3d"].finir(glb, "creature", lacet=lacet)
    assert "reduction" not in rapport["etapes"], "ce modèle est déjà dans le budget : rien à réduire ni à cuire"
    apres = images(mesurer(sortie))
    for canal in range(3):
        assert abs(apres["normales"]["moyenne_canaux"][canal] - avant["normales"]["moyenne_canaux"][canal]) < 0.004
        assert abs(apres["normales"]["ecart_canaux"][canal] - avant["normales"]["ecart_canaux"][canal]) < 0.004
    contraste = lambda i: i["lum_p90"] - i["lum_p10"]
    assert contraste(avant["couleur"]) > 0.05, "le modèle d'essai n'a plus son flanc sombre"
    assert contraste(apres["couleur"]) < 0.4 * contraste(avant["couleur"]), "l'éclairage de côté est resté"
    assert avant["normales"]["nom"] in rapport["etapes"]["textures"]["laissees"]


def test_un_decor_n_a_pas_de_tete_a_proteger(chaine):
    """Le « quart avant haut » n'est une tête que pour une créature : un décor ou un objet est allégé partout
    pareil (sinon un coin du rocher prenait la moitié des triangles)."""
    source = chaine["essais"]("animal", "--lacet", 30, "--finesse", 3)
    _, creature = chaine["modele3d"].finir(copie(chaine, source, "c.glb"), "creature", lacet=30,
                                          options=("--sans-cuisson", "--sans-lod"))
    _, decor = chaine["modele3d"].finir(copie(chaine, source, "d.glb"), "decor", lacet=30,
                                       options=("--sans-cuisson", "--sans-lod"))
    assert creature["etapes"]["reduction"]["sommets_proteges"] > 0, "une créature a une tête du côté de l'avant"
    assert decor["etapes"]["reduction"]["protection"] is False and decor["etapes"]["reduction"]["sommets_proteges"] == 0
    assert decor["apres"]["triangles"] <= decor["avant"]["budget_triangles"][1] and decor["apres"]["bords_ouverts"] == 0


# ---------------------------------------------------------------- la chaîne entière
def test_parties_puis_squelette_puis_finition(chaine):
    """Le chemin du « Tout-en-un » : les yeux découpés sont encore là, pesés et entiers, sur le modèle du jeu."""
    modele3d = chaine["modele3d"]
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 65, "--finesse", 3))
    chaine["lacet"] = (65.0, "image")
    parties = modele3d.decouper(glb, str(chaine["dossier"]), PLAN)
    assert {"yeux", "sabots"} <= set(parties["parties"])
    decoupe = triangles_par_materiau(mesurer(parties["glb"]))
    anime = str(chaine["dossier"] / "modele_anime.glb")
    rapport_rig = modele3d.riguer(parties["glb"], "fox", anime, lacet=65)
    assert len(rapport_rig["materiaux"]) == 3 and modele3d.alertes_rig(rapport_rig) == []
    sortie, rapport = modele3d.finir(anime, "creature")
    m = mesurer(sortie)
    final = triangles_par_materiau(m)
    petites = sorted(decoupe.values())[:2]
    assert sorted(final.values())[:2] == petites, f"yeux ou sabots abîmés : {decoupe} -> {final}"
    assert m["triangles"] <= rapport["avant"]["budget_triangles"][1] < sum(decoupe.values())
    assert m["animations"] == ["Idle", "Walk"] and m["decroches"] == 0 and m["objets"][0]["sans_poids"] == 0
    assert tete_du_cote_des_oreilles(m) and rapport["apres"]["os"] == rapport_rig["os"]
    assert controle.trous(sortie)["bords_longueur"] <= controle.trous(parties["glb"])["bords_longueur"] + 0.2


# ---------------------------------------------------------------- animations fidèles (SUIVI P-124)
def squelette_a_pieds(chaine):
    """Le squelette d'essai bâti comme le renard de Quaternius (pieds à part, animés par des déplacements), sous le
    nom « wolf »."""
    source = chaine["essais"]("squelette", "--doubles", "--pieds")
    shutil.copy(source, str(chaine["dossier"] / "rig" / "wolf_copie.glb"))
    return source


def ecart_des_poses(a, b):
    """Plus grand écart entre deux relevés « poses » (animation, os, distance), sur les animations au nom court."""
    pire = (0.0, "", "")
    for nom, os_ in a.items():
        if "|" in nom:
            continue
        for o, p in os_.items():
            d = sum((x - y) ** 2 for x, y in zip(p, b[nom][o])) ** 0.5
            if d > pire[0]:
                pire = (d, nom, o)
    return pire


def test_les_pieds_suivent_les_pattes(chaine):
    """Le défaut vu par jonathan sur le blaireau (01/12, « squelette bizarre pour certaines animations ») : les pieds
    de ces squelettes sont des os à part, animés par des déplacements. Passés à l'échelle 1 au lieu de celle de
    l'armature (100), ils restaient presque immobiles pendant que les pattes tournaient."""
    modele3d = chaine["modele3d"]
    source = squelette_a_pieds(chaine)
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    # Sans le recalage au sol (lot 7), qui remonte exprès le corps de « Couche » : ici on vérifie que le fichier
    # écrit rejoue les animations de l'animal d'origine telles quelles.
    rapport = modele3d.riguer(glb, "wolf", sortie, lacet=0, recaler=False)
    assert rapport["ajustement"]["methode"] == "boite" and "sol" not in rapport
    assert rapport["fidelite"]["echelle_armature"] == rapport["fidelite"]["echelle_translations"] == 100.0
    assert rapport["fidelite"]["ecart"] < 0.001 and rapport["fidelite"]["ecart_fichier"] < 0.001
    assert rapport["noms_animations"] == ["Attack", "Couche", "Idle", "Walk"]
    # L'étendue de queue est choisie par le script : celle qui déforme le moins le modèle, parmi les trois.
    assert sorted(rapport["queues"]) == ["courte", "longue", "moyenne"]
    assert rapport["etirement"] == rapport["queues"][rapport["queue"]]
    assert all(abs(math.log(e)) >= abs(math.log(rapport["etirement"])) - 1e-6 for e in rapport["queues"].values())
    origine, m = mesurer(source), mesurer(sortie)
    # Mesure à part de celle du script : dans le fichier écrit, le pied se lève de 0,30 au milieu de « Walk »…
    leve = m["poses"]["Walk"]["FrontFoot.L"][2] - m["os"]["FrontFoot.L"][2]
    assert abs(leve - 0.30) < 0.003, leve
    # … et chaque os est, dans chaque animation, là où l'animal d'origine le met.
    assert ecart_des_poses(origine["poses"], m["poses"])[0] < 0.003, ecart_des_poses(origine["poses"], m["poses"])
    # Un os sans clé vaut sa pose de repos : « Attack » ne garde ni le corps ni le pied déplacés par « Couche ».
    for os_nom in ("Body", "FrontFoot.R", "FrontFoot.L"):
        assert max(abs(x - y) for x, y in zip(m["poses"]["Attack"][os_nom], m["os"][os_nom])) < 0.003, os_nom
    assert abs(m["poses"]["Couche"]["Body"][2] - m["os"]["Body"][2] + 0.40) < 0.004


def test_des_animations_infideles_sont_refusees(chaine):
    """L'ancienne échelle (1) : le script s'en aperçoit lui-même, s'arrête et ne laisse aucun fichier."""
    modele3d = chaine["modele3d"]
    source = squelette_a_pieds(chaine)
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    sortie, rapport = str(chaine["dossier"] / "essai.glb"), str(chaine["dossier"] / "essai.json")
    out = modele3d.blender(modele3d.RIGGER, source, glb, sortie, "0", "auto", "1", "courte", "--lacet", 0,
                           "--rapport", rapport)
    assert "ERREUR RIG : animations infidèles" in out and "RIG OK" not in out and not os.path.exists(sortie)
    with open(rapport, encoding="utf-8") as f:
        r = json.load(f)
    # Le pire os est nommé avec son animation (ici un os que le corps emmène dans « Couche », ou un pied).
    assert r["fidelite"]["ecart"] > 0.05 and " / " in r["fidelite"]["pire"] and "infidèles" in r["erreur"]
    assert r["fidelite"]["echelle_armature"] == 100.0 and r["fidelite"]["echelle_translations"] == 1.0


def test_les_animations_sont_mesurees(chaine):
    """Après le squelette, chaque animation est mesurée (sol traversé, modèle qui flotte, arêtes étirées), avec
    l'animal d'origine du squelette pour référence ; ce qui dépasse devient une alerte de la demande."""
    modele3d = chaine["modele3d"]
    squelette_a_pieds(chaine)
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    # Sans le recalage au sol (lot 7) : c'est la mesure elle-même qu'on vérifie, sur une animation qui passe sous le
    # sol. Avec le recalage, la même mesure tombe à la tolérance (vérifié à la fin).
    rapport = modele3d.riguer(glb, "wolf", sortie, lacet=0, recaler=False)
    mes = rapport["mesures_animations"]
    assert sorted(mes["animations"]) == ["Attack", "Couche", "Idle", "Walk"] == sorted(mes["reference"]["animations"])
    assert os.path.isfile(sortie[:-4] + "_animations.json")
    idle, couche = mes["animations"]["Idle"], mes["animations"]["Couche"]
    assert idle["sol"] < 0.02 and idle["flotte"] < 0.02 and idle["etire"] == 0
    # « Couche » descend le corps de 0,40 : le modèle (haut de 1,40) passe sous le sol de 0,40 / 1,40. L'animal
    # d'origine du squelette fait pareil dans la même animation : ce n'est pas un défaut du modèle, pas d'alerte.
    assert abs(couche["sol"] - 0.40 / 1.40) < 0.02 and couche["flotte"] == 0, couche
    assert abs(mes["reference"]["animations"]["Couche"]["sol"] - couche["sol"]) < 0.02
    assert [a for a in modele3d.alertes_rig(rapport) if a.startswith("animations")] == []
    # Sans l'animal d'origine pour comparer, le même relevé devient une alerte.
    seul = modele3d.mesurer_animations(sortie)
    assert "reference" not in seul and seul["animations"]["Couche"]["sol"] == couche["sol"]
    alertes = modele3d.alertes_animations(seul)
    assert len(alertes) == 1 and alertes[0].startswith("animations : le corps passe sous le sol (Couche 29 %"), alertes
    # Un fichier illisible ne fait pas échouer le squelette : la mesure dit seulement pourquoi elle manque.
    faux = str(chaine["dossier"] / "pas_un_modele.glb")
    with open(faux, "wb") as f:
        f.write(b"rien")
    assert modele3d.alertes_animations(modele3d.mesurer_animations(faux))[0].startswith("animations : non mesurées (")
    # Avec le recalage au sol, « Couche » ne passe plus sous le sol que de la tolérance (1,5 % de la hauteur aux clés, 2,5 % au plus entre elles).
    recale = modele3d.riguer(glb, "wolf", sortie, lacet=0)
    assert recale["mesures_animations"]["animations"]["Couche"]["sol"] <= 0.025 and recale["sol"]["Couche"]["Body"] > 0.2


# ---------------------------------------------------------------- squelette ajusté aux pattes, recalage au sol (P-124)
def squelette_haut_sur_pattes(chaine):
    """Le squelette d'essai avec un maillage d'origine à quatre pattes hautes (ventre à 56 % de la hauteur), sous le
    nom « wolf »."""
    source = chaine["essais"]("squelette", "--doubles", "--pieds", "--pattes")
    shutil.copy(source, str(chaine["dossier"] / "rig" / "wolf_copie.glb"))
    return source


def test_le_squelette_s_ajuste_aux_pattes_courtes(chaine):
    """Le cas du blaireau de jonathan (01/12) : un animal bas sur pattes posé sur le squelette d'un animal haut sur
    pattes. Avant, le modèle était mis dans la boîte du squelette : les os des pattes arrivaient dans son corps et
    les déplacements des animations, taillés pour de longues pattes, l'enfonçaient dans le sol. Maintenant le
    squelette est ajusté aux pattes du modèle et les animations sont recalées au sol."""
    modele3d = chaine["modele3d"]
    squelette_haut_sur_pattes(chaine)
    origine = chaine["essais"]("animal", "--lacet", 0, "--pattes", 0.28)
    glb = copie(chaine, origine)
    # L'ancienne façon reproduit le défaut : le corps passe sous le sol quand l'animal s'accroupit, et l'animal
    # reste en l'air dans « Plane ».
    ancien = str(chaine["dossier"] / "ancien.glb")
    avant = modele3d.riguer(glb, "wolf", ancien, lacet=0, ajuster=False, recaler=False)
    assert avant["ajustement"] == {"methode": "boite", "raison": "squelette : ajustement non demandé"}
    assert "sol" not in avant
    mes = avant["mesures_animations"]["animations"]
    assert mes["Accroupi"]["sol"] > 0.20 and mes["Plane"]["flotte"] > 0.15, mes
    assert any(a.startswith("animations : le modèle ne touche pas le sol (Plane ") for a in modele3d.alertes_rig(avant))
    # La nouvelle façon.
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    r = modele3d.riguer(glb, "wolf", sortie, lacet=0)
    aj = r["ajustement"]
    assert aj["methode"] == "pattes" and r["etirement"] == 1.0 and "queues" not in r and "essais_queue" not in r
    assert aj["animal"]["ventre"] > 0.5 and aj["modele"]["ventre"] < 0.2, aj
    assert all(0.2 < k < 0.4 for k in aj["pattes"]), aj  # pattes du modèle : un tiers de celles de l'animal d'origine
    assert aj["os_tournes"] < 0.01, "les os ne tournent pas : les rotations des animations gardent leur sens"
    assert aj["pieds_a_part"] == {"FrontFoot.L": "FrontLowerLeg.L", "FrontFoot.R": "FrontLowerLeg.R"}
    assert r["fidelite"]["ecart"] < 0.001 and r["fidelite"]["ecart_fichier"] < 0.001
    assert r["poids"]["sans_poids"] == 0 and r["noms_animations"] == ["Accroupi", "Attack", "Couche", "Idle", "Jump",
                                                                    "Plane", "Queue", "Walk"]
    # Le modèle garde ses proportions (l'ancienne façon l'étirait en longueur pour tenir dans la boîte du squelette).
    def allongement(m):
        return (m["boite"][1][1] - m["boite"][0][1]) / (m["boite"][1][2] - m["boite"][0][2])
    m0, m, m_ancien = mesurer(origine), mesurer(sortie), mesurer(ancien)
    assert abs(allongement(m) / allongement(m0) - 1) < 0.02
    assert abs(allongement(m_ancien) / allongement(m0) - 1) > 0.10 and avant["etirement"] != 1.0
    # Les os sont dans le modèle : genou sous le ventre, pied au sol sous la patte du modèle, colonne dans le corps.
    haut = m["boite"][1][2] - m["boite"][0][2]
    ventre = aj["modele"]["ventre"] * haut
    assert 0.0 < m["os"]["FrontLowerLeg.L"][2] < ventre < m["os"]["Back"][2] < aj["modele"]["dos"] * haut
    assert m_ancien["os"]["FrontLowerLeg.L"][2] > ventre, "avant, le genou du squelette était dans le corps du modèle"
    largeur = m["boite"][1][0] - m["boite"][0][0]
    assert abs(abs(m["os"]["FrontFoot.L"][0]) - 0.14 / 0.48 * largeur) < 0.12 * largeur, "pied sous la patte du modèle"
    assert m["os"]["FrontFoot.L"][2] < 0.1 * haut
    # Les déplacements sont à l'échelle des pattes : le pied se lève de 0,30 dans l'animal d'origine, d'un tiers ici.
    leve = m["poses"]["Walk"]["FrontFoot.L"][2] - m["os"]["FrontFoot.L"][2]
    assert 0.2 * 0.30 < leve < 0.4 * 0.30, leve
    # Les animations : plus rien ne passe sous le sol de plus de 2,5 %, plus rien ne flotte, rien n'est étiré.
    mes = dict(r["mesures_animations"]["animations"])
    saut, queue = mes.pop("Jump"), mes.pop("Queue")
    assert max(v["sol"] for v in mes.values()) <= 0.025 and max(v["flotte"] for v in mes.values()) <= 0.01, mes
    assert max(v["etire"] for v in mes.values()) == 0 and saut["etire"] == 0, mes
    # Un saut garde sa hauteur (à l'échelle des pattes : 0,30 dans l'animal d'origine) : il n'est pas redescendu, et
    # ce n'est pas une alerte.
    assert 0.2 * 0.30 < saut["flotte"] * haut < 0.4 * 0.30 and "Jump" not in r["sol"], saut
    # Une queue qui plonge toute seule ne soulève pas l'animal (vu sur l'hermine : la queue soulevait le corps, les
    # pattes ne touchaient plus le sol). Le corps reste posé ; la queue est relevée (P-125, lever_queue : le premier os
    # de queue tourne), donc plus rien n'est noté sous le sol.
    assert "Queue" not in r["sol"] and "Queue" not in r["queue_sous_le_sol"], r
    assert queue["sol"] <= 0.025 and queue["flotte"] <= 0.01 and queue["queue"] <= 0.03, queue
    assert modele3d.alertes_rig(r) == [], "le rapport entier : ni le saut, ni la queue (celle du squelette fait pire)"
    # Le recalage dit ce qu'il a fait : « Couche » et « Accroupi » remontés, « Plane » redescendu, pieds avec le corps.
    assert r["sol"]["Couche"]["Body"] > 0.03 and r["sol"]["Couche"]["FrontFoot.R"] >= r["sol"]["Couche"]["Body"]
    assert r["sol"]["Plane"]["Body"] < -0.03 and r["sol"]["Plane"]["FrontFoot.L"] == r["sol"]["Plane"]["Body"]
    assert "Walk" not in r["sol"] and "Idle" not in r["sol"]


def test_un_modele_au_ras_du_sol_garde_l_ancienne_facon(chaine):
    """Pattes introuvables sur le modèle (ventre au ras du sol) : le squelette est posé à l'ancienne, la demande le
    dit, et le recalage au sol s'applique quand même."""
    modele3d = chaine["modele3d"]
    squelette_haut_sur_pattes(chaine)
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0, "--pattes", 0.17))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    r = modele3d.riguer(glb, "wolf", sortie, lacet=0)
    assert r["ajustement"] == {"methode": "boite", "raison": "modèle : corps au ras du sol"}
    assert r["queue"] in r["queues"] and r["poids"]["sans_poids"] == 0
    alertes = modele3d.alertes_rig(r)
    assert ("squelette : pattes non lues sur le modèle (corps au ras du sol) : squelette posé sans être ajusté à ses "
            "pattes, regarde les animations de près") in alertes
    mes = r["mesures_animations"]["animations"]
    assert max(v["sol"] for v in mes.values()) <= 0.025 and mes["Plane"]["flotte"] <= 0.01, mes
    assert r["sol"]["Accroupi"]["Body"] > 0.1 and r["sol"]["Plane"]["Body"] < -0.1 and "Jump" not in r["sol"]
    assert mes["Jump"]["flotte"] > 0.15, "un saut garde sa hauteur"
    assert not any("ne touche pas le sol" in a for a in alertes), "et ce n'est pas une alerte"
    assert "Queue" not in r["sol"], "la queue qui plonge ne soulève pas l'animal, à l'ancienne façon non plus"


def test_le_recalage_au_sol_garde_les_pieds_avec_le_corps(chaine):
    """Le corps remonté par le recalage emmène les pieds à part attachés à ses pattes (sinon les pattes s'étirent :
    vu sur le blaireau couché, pieds restés au sol sous un corps remonté de 39 % de la hauteur)."""
    modele3d = chaine["modele3d"]
    squelette_haut_sur_pattes(chaine)
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0, "--pattes", 0.28))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    r = modele3d.riguer(glb, "wolf", sortie, lacet=0)
    m = mesurer(sortie)
    # « Accroupi » : seules les pattes arrière (du corps) passaient sous le sol ; les pieds avant, restés posés comme
    # dans l'animal d'origine, montent pourtant d'autant que le corps.
    haut = m["boite"][1][2] - m["boite"][0][2]
    monte = r["sol"]["Accroupi"]["Body"]
    assert r["sol"]["Accroupi"]["FrontFoot.L"] == r["sol"]["Accroupi"]["FrontFoot.R"] == monte > 0.03
    for pied in ("FrontFoot.L", "FrontFoot.R"):
        assert abs(m["poses"]["Accroupi"][pied][2] - m["os"][pied][2] - monte * haut) < 0.01 * haut, pied
    # Le corps, lui, descend quand même (à l'échelle des pattes), moins ce dont il est remonté.
    descente = m["os"]["Body"][2] - m["poses"]["Accroupi"]["Body"][2]
    assert 0.0 < descente < 0.4 * 0.40 - monte * haut + 0.01 * haut, descente



def test_le_sol_est_le_bas_du_modele_au_repos(chaine):
    """Le jeu pose un modèle par le bas de ses maillages au repos, pas par le zéro du fichier. Le raton de Quaternius a
    sa pose de repos au-dessus de ce zéro : recalées sur lui, toutes les animations auraient été enterrées en jeu."""
    modele3d = chaine["modele3d"]
    source = chaine["essais"]("squelette", "--doubles", "--pieds", "--pattes", "--repos", 0.30)
    shutil.copy(source, str(chaine["dossier"] / "rig" / "wolf_copie.glb"))
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0, "--pattes", 0.28))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    r = modele3d.riguer(glb, "wolf", sortie, lacet=0)
    m = mesurer(sortie)
    haut = m["boite"][1][2] - m["boite"][0][2]
    assert abs(m["boite"][0][2] - 0.30) < 0.01, "le modèle au repos est posé comme l'animal d'origine, au-dessus du zéro"
    assert r["mesures_animations"]["repos_sol"] > 0.1
    # « Idle » et « Walk » restent au niveau du repos (le sol du jeu) : rien n'est redescendu vers le zéro du fichier.
    assert r["ajustement"]["methode"] == "pattes" and "Idle" not in r["sol"] and "Walk" not in r["sol"], r["sol"]
    assert abs(m["poses"]["Idle"]["Body"][2] - m["os"]["Body"][2]) < 0.003
    # « Couche » passait sous ce sol : remonté. « Plane » était au-dessus : redescendu. Le saut garde sa hauteur.
    assert r["sol"]["Couche"]["Body"] > 0.03 and r["sol"]["Plane"]["Body"] < -0.03 and "Jump" not in r["sol"]
    mes = dict(r["mesures_animations"]["animations"])
    saut = mes.pop("Jump")
    assert max(v["sol"] for v in mes.values()) <= 0.025 and max(v["flotte"] for v in mes.values()) <= 0.01, mes
    assert 0.2 * 0.30 < saut["flotte"] * haut < 0.4 * 0.30, saut
    assert modele3d.alertes_rig(r) == []


def test_un_os_de_patte_reste_avec_son_pied(chaine):
    """Le jarret du cerf est derrière ses sabots arrière. Placé comme un os du corps, il partait dans la croupe du
    modèle (vu sur le bouc : jarret à 65 % de la hauteur, pied arrière levé jusqu'au-dessus du ventre). Un os de patte
    se place par rapport à son pied, à l'échelle de sa patte."""
    modele3d = chaine["modele3d"]
    source = chaine["essais"]("squelette", "--doubles", "--pieds", "--pattes", "--jarret")
    shutil.copy(source, str(chaine["dossier"] / "rig" / "wolf_copie.glb"))
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0, "--pattes", 0.28))
    sortie = str(chaine["dossier"] / "modele_anime.glb")
    r = modele3d.riguer(glb, "wolf", sortie, lacet=0)
    aj, m = r["ajustement"], mesurer(sortie)
    assert aj["methode"] == "pattes"
    haut, longueur = m["boite"][1][2] - m["boite"][0][2], m["boite"][1][1] - m["boite"][0][1]
    jarret, genou = m["os"]["BackLowerLeg.L"], m["os"]["FrontLowerLeg.L"]
    # Sous le ventre, à la hauteur du genou avant (0,48 dans l'animal d'origine pour les deux).
    assert jarret[2] < aj["modele"]["ventre"] * haut and abs(jarret[2] - genou[2]) < 0.03 * haut, (jarret, genou)
    # Derrière le pied arrière de 0,30 à l'échelle de la patte (un tiers), pas à celle de l'arrière du corps.
    entre_pieds = (aj["modele"]["pieds"][1] - aj["modele"]["pieds"][0]) * longueur
    recul = abs(jarret[1] - genou[1]) - entre_pieds
    assert abs(recul - 0.30 * aj["pattes"][1]) < 0.06, (recul, aj)


def test_une_queue_au_sol_n_est_pas_prise_pour_des_pieds(chaine):
    """Une queue qui traîne au sol, dans l'axe du corps : les pieds restent ceux des pattes (lus de part et d'autre
    de l'axe), sinon les pattes arrière du squelette partaient dans la queue."""
    modele3d = chaine["modele3d"]
    squelette_haut_sur_pattes(chaine)
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0, "--pattes", 0.28, "--queue-au-sol"))
    r = modele3d.riguer(glb, "wolf", str(chaine["dossier"] / "modele_anime.glb"), lacet=0)
    aj = r["ajustement"]
    assert aj["methode"] == "pattes", aj
    # Du museau (−0,81) au bout de la queue (0,98) : pattes avant à 0,28 de la longueur, pattes arrière à 0,62.
    assert abs(aj["modele"]["pieds"][0] - 0.28) < 0.05 and abs(aj["modele"]["pieds"][1] - 0.62) < 0.05, aj


# ---------------------------------------------------------------- dos (SUIVI P-125)
def photo(chaine, glb, nom, lacet=35, *options):
    """Une image du modèle d'essai, comme une image de référence : vue de trois quarts, fond blanc."""
    sortie = str(chaine["dossier"] / nom)
    code, out = executer(ESSAIS, "photo", glb, sortie, "--lacet", lacet, "--tangage", 12, *options)
    assert code == 0 and os.path.isfile(sortie), out[-1500:]
    return sortie


def ecarts(chaine, vrai, glb):
    """Écart de couleur moyen (0 à 1) avec le vrai pelage : côté vu par l'image, côté caché, tache de la croupe."""
    rapport = str(chaine["dossier"] / "ecarts.json")
    code, out = executer(ESSAIS, "comparer", vrai, glb, rapport)
    assert code == 0, out[-1500:]
    with open(rapport, encoding="utf-8") as f:
        r = json.load(f)
    assert r["memes_triangles"], "la peinture du dos ne change ni la forme ni le dépliage"
    return {cle: r[cle]["ecart"] for cle in ("avant", "dos", "croupe")}


def octets(chemin):
    with open(chemin, "rb") as f:
        return f.read()


DOS = os.path.join(ATELIER, "externes", "dos", "peindre_dos.py")
MINIATURE = os.path.join(ATELIER, "externes", "nuit_3d", "miniature.py")


def script_du_dos(chaine, modele, image, *options, sortie=None):
    """Le script du dos lancé tel quel (sans modele3d) : (code de sortie, sortie, rapport, chemin du modèle écrit)."""
    sortie = sortie or str(chaine["dossier"] / "sortie_dos.glb")
    rapport = str(chaine["dossier"] / "rapport_dos.json")
    if os.path.exists(rapport):
        os.remove(rapport)
    code, out = executer(DOS, modele, image, sortie, rapport, *options)
    r = {}
    if os.path.isfile(rapport):
        with open(rapport, encoding="utf-8") as f:
            r = json.load(f)
    return code, out, r, sortie


def png_16_bits(source, sortie, taille):
    """La même image en PNG à 16 bits par couche (RVB), réduite à `taille` : PIL ne sait pas l'écrire."""
    import struct
    import zlib

    from PIL import Image
    with Image.open(source) as im:
        px = im.convert("RGB").resize((taille, taille))
    lignes = b"".join(b"\x00" + b"".join(bytes((v, v)) for v in px.crop((0, y, taille, y + 1)).tobytes())
                      for y in range(taille))

    def bloc(nom, donnees):
        return struct.pack(">I", len(donnees)) + nom + donnees + struct.pack(">I", zlib.crc32(nom + donnees))
    with open(sortie, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + bloc(b"IHDR", struct.pack(">IIBBBBB", taille, taille, 16, 2, 0, 0, 0))
                + bloc(b"IDAT", zlib.compress(lignes)) + bloc(b"IEND", b""))
    return sortie


@pytest.fixture
def delave(chaine):
    """Un animal rayé dont le moteur 3D a raté le côté caché (délavé, comme les 9 modèles de la passe du 01/12), le
    même animal avec son vrai pelage, et son image de référence (fond blanc, sans transparence)."""
    vrai = chaine["essais"]("animal", "--motif")
    modele = copie(chaine, chaine["essais"]("animal", "--motif", "--dos-delave", "35,12"))
    return vrai, modele, photo(chaine, vrai, "reference.png")


def test_un_dos_delave_est_mesure_puis_repeint(chaine, delave):
    """Le « Fait quand » de P-125, étape 2a : la mesure signale le dos, le script le repeint, l'écart du côté caché
    avec le vrai pelage tombe sous le tiers, l'avant ne change pas, la mesure ne signale plus rien."""
    vrai, modele, image = delave
    m3 = chaine["modele3d"]
    du_moteur, avant = octets(modele), ecarts(chaine, vrai, modele)
    assert avant["dos"] > 0.25 and avant["avant"] < 0.02, avant
    r = m3.peindre_dos(modele, image)
    assert r["fait"] and r["repeint"], chaine["sorties"][-1][-1500:]
    assert r["camera"]["silhouette"] > 0.9 and abs(r["camera"]["lacet"] - 35) < 8, r["camera"]
    assert r["dos_avant"]["incoherent"] and "dos plus clair que l'avant" in r["dos_avant"]["raisons"]
    assert not r["dos_apres"]["incoherent"] and r["dos_apres"]["raisons"] == []
    apres = ecarts(chaine, vrai, modele)
    assert apres["dos"] < avant["dos"] / 3, (avant, apres)
    assert apres["avant"] < 0.02, "ce que l'image montre reste celui du moteur"
    # Ce que l'image ne montre ni en face ni en miroir (le dessus du dos, la croupe) est la texture du moteur
    # recolorée : son détail est gardé, la tache claire de la croupe aussi (elle était dans la texture délavée ;
    # une peinture qui la recouvrirait de pelage s'en écarterait de 0,33).
    assert r["parts"]["recolore"] > 0.2 and r["parts"]["miroir"] > 0.1, r["parts"]
    assert avant["croupe"] < 0.10 and apres["croupe"] < 0.10, (avant, apres)
    assert m3.resume_dos(r)["alertes"] == [], "repeint et cohérent : rien à signaler, jonathan juge dans la Galerie"
    assert octets(r["avant"]) == du_moteur, "le modèle du moteur est gardé à côté"
    m = mesurer(modele)
    assert m["triangles"] == mesurer(vrai)["triangles"] and [i["taille"] for i in m["images"]] == [
        i["taille"] for i in mesurer(vrai)["images"]], "même maillage, textures de la même taille"
    # « jamais » : le modèle du moteur reprend sa place.
    m3.peindre_dos(modele, image, "jamais")
    assert octets(modele) == du_moteur and not os.path.exists(r["avant"])


def test_une_vraie_vue_de_dos_rend_les_details(chaine, delave):
    """Avec une vraie vue de dos (étape 2b : elle viendra d'un modèle d'images), le dos retrouve ce que l'image de
    face ne montre pas : la tache de la croupe."""
    vrai, modele, image = delave
    vue_dos = photo(chaine, vrai, "vue_dos.png", 215)
    r = chaine["modele3d"].peindre_dos(modele, image, vues=[vue_dos + ":180:12"])
    assert r["repeint"] and r["vues"][0]["silhouette"] > 0.9 and abs(r["vues"][0]["lacet"] - 180) < 8, r.get("vues")
    assert r["parts"]["vues"] > 0.2, r["parts"]
    apres = ecarts(chaine, vrai, modele)
    assert apres["croupe"] < 0.10 and apres["dos"] < 0.06 and apres["avant"] < 0.02, apres


@pytest.mark.parametrize("lacet_vue, attendu", [(215, 180), (170, 135)])
def test_une_vue_de_dos_sans_angle_est_calee_derriere_le_modele(chaine, delave, lacet_vue, attendu):
    """Le « Fait quand » de P-125, étape 2b : une vue de dos fabriquée arrive sans son angle (le modèle d'images ne
    suit sa consigne qu'à 45 degrés près). Posée dans `vues_dos` à côté du modèle, elle est calée du côté de
    l'arrière (plein dos, ou trois quarts arrière : sa jumelle de trois quarts avant a la même silhouette) et le dos
    retrouve la tache de la croupe, que l'image de face ne montre pas."""
    vrai, modele, image = delave
    dossier = os.path.join(os.path.dirname(modele), "vues_dos")
    os.makedirs(dossier, exist_ok=True)
    for vieux in os.listdir(dossier):
        os.remove(os.path.join(dossier, vieux))
    shutil.copyfile(photo(chaine, vrai, "une_vue.png", lacet_vue), os.path.join(dossier, "dos.png"))
    m3 = chaine["modele3d"]
    assert [os.path.basename(v) for v in m3.vues_de_dos(modele)[0]] == ["dos.png"]
    r = m3.peindre_dos(modele, image)
    vue = (r.get("vues") or [{}])[0]
    assert r["repeint"] and "ecartee" not in vue and vue["cherchee"] == "derrière", (vue, chaine["sorties"][-1][-1500:])
    assert vue["silhouette"] > 0.85 and abs(vue["lacet"] - attendu) < 12, vue
    assert abs(vue["ecart_au_dos"] - abs(180 - attendu)) < 12, vue
    # De trois quarts arrière, la vue montre moins du côté caché (et ne peint que ce qui regarde vers l'arrière).
    # Depuis le 02/12, le flanc vu en miroir peint AVANT les autres vues (une vue redessinée recouvrait l'œil peint
    # en miroir) : la part de la vue de dos baisse (0,16 au lieu de 0,2), la croupe se juge plus bas, par les écarts.
    assert r["parts"]["vues"] > (0.14 if attendu == 180 else 0.12), r["parts"]
    apres = ecarts(chaine, vrai, modele)
    assert apres["croupe"] < 0.10 and apres["dos"] < 0.08 and apres["avant"] < 0.02, apres
    resume = m3.resume_dos(r)
    assert resume["vues"][0]["nom"] == "dos.png" and resume["alertes"] == [], resume
    shutil.rmtree(dossier)


def test_une_vue_de_dos_qui_ne_se_cale_pas_est_ecartee(chaine, delave):
    """Une image sans sujet, ou d'un autre sujet, ne peint rien : le rapport dit pourquoi, et le dos est repeint
    comme sans elle. Avec une bonne vue en plus, c'est elle qui sert."""
    from PIL import Image, ImageDraw
    vrai, modele, image = delave
    vide = str(chaine["dossier"] / "vide.png")
    Image.new("RGB", (256, 256), "white").save(vide)
    autre = str(chaine["dossier"] / "autre.png")
    barre = Image.new("RGB", (256, 256), "white")
    ImageDraw.Draw(barre).rectangle([118, 10, 138, 246], fill=(120, 80, 40))
    barre.save(autre)
    # Une vraie vue de dos, mais avec un ciel derrière le sujet (vu sur la chouette du PC) : pas de détourage sûr.
    ciel = str(chaine["dossier"] / "ciel.png")
    with Image.open(photo(chaine, vrai, "dos_pour_ciel.png", 215)) as im:
        im = im.convert("RGB")
        fond = Image.new("RGB", im.size, (150, 215, 245))
        fond.paste(im, mask=im.convert("L").point(lambda v: 255 if v < 250 else 0))
        fond.save(ciel)
    m3 = chaine["modele3d"]
    r = m3.peindre_dos(modele, image, vues_dos=[vide, autre, ciel])
    assert r["fait"] and r["repeint"], chaine["sorties"][-1][-1500:]
    assert "image illisible" in r["vues"][0]["ecartee"] and "silhouette" in r["vues"][1]["ecartee"], r["vues"]
    assert "fond n'est pas blanc" in r["vues"][2]["ecartee"] and r["vues"][2]["fond_blanc"] < 0.3, r["vues"]
    assert r["parts"]["vues"] == 0 and not r["dos_apres"]["incoherent"], r["parts"]
    sans_vue = ecarts(chaine, vrai, modele)
    assert sans_vue["dos"] < 0.12 and sans_vue["avant"] < 0.02, sans_vue
    assert "ecartee" in m3.resume_dos(r)["vues"][1]
    # Deux bonnes vues et une mauvaise : la plus proche du plein dos passe devant, la mauvaise ne gêne pas.
    plein_dos, trois_quarts = photo(chaine, vrai, "plein_dos.png", 215), photo(chaine, vrai, "trois_quarts.png", 170)
    r = m3.peindre_dos(modele, image, vues_dos=[trois_quarts, autre, plein_dos])
    assert [("ecartee" in v) for v in r["vues"]] == [False, True, False], r["vues"]
    assert r["vues"][2]["ecart_au_dos"] < r["vues"][0]["ecart_au_dos"], r["vues"]
    apres = ecarts(chaine, vrai, modele)
    assert apres["croupe"] < 0.10 and apres["dos"] < 0.08 and apres["avant"] < 0.02, apres


def test_une_vue_de_l_avant_donnee_pour_une_vue_de_dos_est_ecartee(chaine):
    """Vu sur la chouette du PC : le modèle d'images a rendu une vue de trois quarts avant pour la consigne « vue de
    dos », et le script peignait un deuxième visage derrière la tête. Un vrai modèle n'est pas symétrique (ici : une
    grosse queue levée de côté) : une vue de l'avant se cale mieux devant le modèle que derrière, elle est écartée.
    La vraie vue de dos du même modèle, elle, se cale nettement mieux derrière, et sert."""
    vrai = chaine["essais"]("animal", "--motif", "--tordu")
    modele = copie(chaine, chaine["essais"]("animal", "--motif", "--tordu", "--dos-delave", "35,12"))
    image = photo(chaine, vrai, "reference.png")
    m3 = chaine["modele3d"]
    r = m3.peindre_dos(modele, image, vues_dos=[photo(chaine, vrai, "de_face.png", -25)])
    vue = r["vues"][0]
    # Le miroir peut servir (dès 0,75 depuis le 02/12), mais le modèle reste loin d'avoir la même silhouette de face
    # et de dos (moins de 0,90) : la vue est comparée devant et derrière.
    assert r["fait"] and r["symetrie"]["part"] < 0.90, r.get("symetrie")
    assert m3.avant_du_dos(modele) is not None, "le sens du modèle est sûr : la vue est cherchée derrière"
    assert "devant le modèle" in vue["ecartee"] and vue["silhouette_devant"] > vue["silhouette"], vue
    assert r["parts"]["vues"] == 0, "la vue de l'avant n'a rien peint"
    r = m3.peindre_dos(modele, image, vues_dos=[photo(chaine, vrai, "de_dos.png", 215)])
    vue = r["vues"][0]
    assert "ecartee" not in vue and vue["silhouette"] - vue["silhouette_devant"] > 0.15, vue
    assert abs(vue["lacet"] - 180) < 12 and r["parts"]["vues"] > 0.12, (vue, r["parts"])  # 0,20 mesuré
    apres = ecarts(chaine, vrai, modele)
    # La grosse queue cache à la vue de dos un coin de la croupe : sa tache est un peu moins bien rendue (0,10 mesuré)
    # que sur l'animal à queue fine (sous 0,10).
    assert apres["dos"] < 0.08 and apres["croupe"] < 0.15 and apres["avant"] < 0.02, apres


def test_un_dos_coherent_n_est_pas_touche(chaine):
    """Un modèle dont le dos est juste : mesuré, pas repeint (le fichier ne change pas). Forcé, il ne s'abîme pas.
    L'image est ici détourée (transparence), comme celle que le moteur 3D garde."""
    vrai = chaine["essais"]("animal", "--motif")
    modele = copie(chaine, vrai)
    image = photo(chaine, vrai, "detouree.png", 35, "--transparent")
    m3 = chaine["modele3d"]
    du_moteur = octets(modele)
    r = m3.peindre_dos(modele, image)
    assert r["fait"] and not r["repeint"] and not r["dos_avant"]["incoherent"], r.get("dos_avant")
    assert octets(modele) == du_moteur and not os.path.exists(str(chaine["dossier"] / "modele_avant_dos.glb"))
    assert m3.resume_dos(r)["alertes"] == []
    r = m3.peindre_dos(modele, image, "toujours")
    assert r["repeint"] and not r["dos_apres"]["incoherent"]
    apres = ecarts(chaine, vrai, modele)
    # Forcée, la peinture ramène le côté caché vers les couleurs du côté vu : un dos juste bouge un peu (de 0,03
    # en moyenne, sur une échelle de 0 à 1), il n'est pas refait.
    assert apres["dos"] < 0.04 and apres["croupe"] < 0.06 and apres["avant"] < 0.005, apres


def test_une_texture_pale_partout_est_ramenee_aux_couleurs_de_l_image(chaine, monkeypatch):
    """Série du PC du 02/12 : les textures SPAR3D sont pâles partout, côté vu compris, et le dos, pâle comme le
    reste, est mesuré cohérent. Toute la texture est ramenée aux couleurs de l'image de référence, sans repeindre le
    dos ; `dos_couleurs: "moteur"` garde les couleurs du moteur."""
    from noyau.config import C
    vrai = chaine["essais"]("animal", "--motif")
    modele = copie(chaine, chaine["essais"]("animal", "--motif", "--pale"))
    image = photo(chaine, vrai, "reference.png")
    m3 = chaine["modele3d"]
    du_moteur, avant = octets(modele), ecarts(chaine, vrai, modele)
    assert avant["avant"] > 0.08 and avant["dos"] > 0.08, avant
    monkeypatch.setitem(C, "dos_couleurs", "moteur")
    r = m3.peindre_dos(modele, image)
    assert r["fait"] and not r["repeint"] and not r["ecrit"] and not r["dos_avant"]["incoherent"], r
    assert r["couleurs"]["ecart"] > 0.08 and not r["couleurs"]["ramenees"], r["couleurs"]
    assert octets(modele) == du_moteur and not os.path.exists(str(chaine["dossier"] / "modele_avant_dos.glb"))
    monkeypatch.delitem(C, "dos_couleurs")
    r = m3.peindre_dos(modele, image)
    assert r["fait"] and not r["repeint"] and r["ecrit"] and r["couleurs"]["ramenees"], r
    assert not r["dos_avant"]["incoherent"] and m3.resume_dos(r)["couleurs"]["ramenees"]
    apres = ecarts(chaine, vrai, modele)
    assert apres["avant"] < avant["avant"] / 3 and apres["dos"] < avant["dos"] / 3, (avant, apres)
    # Le modèle du moteur reste à côté, et une deuxième passe repart de lui : le résultat ne s'empile pas.
    assert octets(str(chaine["dossier"] / "modele_avant_dos.glb")) == du_moteur
    r = m3.peindre_dos(modele, image)
    assert r["couleurs"]["ramenees"] and ecarts(chaine, vrai, modele) == apres
    # Sans le réglage du dos : le modèle du moteur reprend sa place.
    r = m3.peindre_dos(modele, image, "jamais")
    assert octets(modele) == du_moteur and not os.path.exists(str(chaine["dossier"] / "modele_avant_dos.glb"))


def test_un_dos_impossible_a_mesurer_ne_casse_rien(chaine, delave):
    """Image sans sujet, image d'une autre forme, modèle sans texture : pas de peinture, le modèle reste tel quel,
    et la demande dit que le dos n'a pas été mesuré."""
    from PIL import Image, ImageDraw
    vrai, modele, _ = delave
    m3 = chaine["modele3d"]
    du_moteur = octets(modele)
    vide = str(chaine["dossier"] / "vide.png")
    Image.new("RGB", (256, 256), "white").save(vide)
    r = m3.peindre_dos(modele, vide)
    assert r["fait"] is False and "aucun sujet" in r["non_fait"] and octets(modele) == du_moteur
    assert m3.resume_dos(r)["alertes"] == ["dos : non mesuré (aucun sujet trouvé dans l'image de référence) : "
                                           "regarde le dos du modèle"]
    # Une image qui n'est pas celle du modèle : une autre forme (une croix).
    croix = Image.new("RGB", (256, 256), "white")
    ImageDraw.Draw(croix).rectangle([118, 30, 138, 226], fill=(120, 80, 40))
    ImageDraw.Draw(croix).rectangle([30, 118, 226, 138], fill=(120, 80, 40))
    croix.save(str(chaine["dossier"] / "croix.png"))
    r = m3.peindre_dos(modele, str(chaine["dossier"] / "croix.png"))
    assert r["fait"] is False and "silhouette" in r["non_fait"] and octets(modele) == du_moteur, r
    assert not os.path.exists(str(chaine["dossier"] / "modele_dos.glb"))
    boite = simulation.ecrire_glb(str(chaine["dossier"] / "boite.glb"))
    r = m3.peindre_dos(boite, photo(chaine, vrai, "ref2.png"))
    assert r["fait"] is False and "texture" in r["non_fait"]


def test_la_mesure_dit_ce_qui_jure(chaine):
    """Chaque critère de la mesure, sur un animal dont le dos a été tiré vers une couleur : bleu (une teinte que
    l'avant n'a pas), gris (délavé), presque noir (plus sombre). Le dos bleu est repeint : la teinte disparaît.
    L'animal au dos sombre est vu de profil et d'un peu au-dessus : la caméra n'est pas prise pour sa jumelle, qui
    a la même silhouette de l'autre côté et par en dessous."""
    vrai = chaine["essais"]("animal", "--motif")
    bleu = chaine["essais"]("animal", "--motif", "--dos-delave", "35,12", "--dos-couleur", "0.25,0.45,0.95")
    code, out, r, sortie = script_du_dos(chaine, bleu, photo(chaine, vrai, "reference.png"))
    assert code == 0 and r["repeint"] and os.path.isfile(sortie), out[-1500:]
    assert "teintes absentes de l'avant" in r["dos_avant"]["raisons"] and r["dos_avant"]["hors_teinte"] > 0.5, r
    assert r["dos_apres"]["hors_teinte"] < 0.05 and not r["dos_apres"]["incoherent"], r["dos_apres"]
    gris = chaine["essais"]("animal", "--motif", "--dos-delave", "35,12", "--dos-couleur", "0.45,0.45,0.45")
    code, out, r, sortie = script_du_dos(chaine, gris, photo(chaine, vrai, "reference.png"), "--mode", "mesure")
    assert code == 0 and "dos délavé" in r["dos_avant"]["raisons"] and r["dos_avant"]["saturation"] < 0.55, out[-1500:]
    assert not r["repeint"] and not os.path.exists(sortie), "« mesure » n'écrit pas de modèle"
    sombre = chaine["essais"]("animal", "--motif", "--dos-delave", "105,25", "--dos-couleur", "0.02,0.02,0.02")
    code, out = executer(ESSAIS, "photo", vrai, str(chaine["dossier"] / "profil.png"), "--lacet", 105, "--tangage", 25)
    assert code == 0, out[-1500:]
    code, out, r, _ = script_du_dos(chaine, sombre, str(chaine["dossier"] / "profil.png"), "--mode", "mesure")
    assert code == 0 and "dos plus sombre que l'avant" in r["dos_avant"]["raisons"], out[-1500:]
    assert abs(r["camera"]["lacet"] - 105) < 8 and r["camera"]["tangage"] > 15, r["camera"]


def test_une_image_de_reference_difficile(chaine, delave, monkeypatch):
    """L'image de référence n'est pas la texture du modèle : plus sombre qu'elle (ses couleurs sont accordées à
    celles du moteur avant de servir), avec une tache dans un coin (elle ne déplace pas le sujet). Puis toute
    petite et en 16 bits par couche : ce que l'image montre n'est pas pris pour du côté caché.
    Le test garde les couleurs du moteur (`dos_couleurs: "moteur"`) : c'est l'accord de l'image à la texture qu'il
    vérifie, et son « vrai pelage » est celui du moteur. Par défaut, depuis le lot 16, la texture suit l'image
    (test_une_texture_pale_partout_est_ramenee_aux_couleurs_de_l_image)."""
    from PIL import Image, ImageDraw
    from noyau.config import C
    monkeypatch.setitem(C, "dos_couleurs", "moteur")
    vrai, modele, image = delave
    avant = ecarts(chaine, vrai, modele)
    with Image.open(image) as im:
        sombre = im.convert("RGB").point(lambda v: int(v * 0.8))
    ImageDraw.Draw(sombre).rectangle([4, 4, 11, 11], fill=(60, 40, 30))
    sombre.save(str(chaine["dossier"] / "sombre.png"))
    r = chaine["modele3d"].peindre_dos(modele, str(chaine["dossier"] / "sombre.png"))
    assert r["repeint"] and r["camera"]["silhouette"] > 0.85 and abs(r["camera"]["lacet"] - 35) < 8, r.get("camera")
    assert min(r["accord"]["gain"]) > 1.1, r["accord"]
    apres = ecarts(chaine, vrai, modele)
    assert apres["dos"] < avant["dos"] / 3 and apres["avant"] < 0.02, (avant, apres)
    chaine["modele3d"].peindre_dos(modele, image, "jamais")
    petite = png_16_bits(image, str(chaine["dossier"] / "petite_16_bits.png"), 64)
    code, out, r, _ = script_du_dos(chaine, modele, petite, "--mode", "mesure")
    assert code == 0 and abs(r["camera"]["lacet"] - 35) < 8, out[-1500:]
    assert r["camera"]["ecart_couleur"] < 0.05, "lue en sRGB, comme la texture du modèle"
    assert 0.60 < r["dos_avant"]["part_cachee"] < 0.80, r["dos_avant"]


def test_le_script_du_dos_ne_laisse_rien_de_faux(chaine, delave):
    """Un réglage mal écrit est refusé. Un échec ne laisse ni le modèle d'un passage d'avant, ni un rapport qui dit
    « repeint ». Un maillage aux faces retournées (rien n'est « vu ») n'est pas mesuré."""
    vrai, modele, image = delave
    du_moteur = octets(modele)
    code, out, r, sortie = script_du_dos(chaine, modele, image, "--mode", "jamais")
    assert code != 0 and "--mode" in r["non_fait"] and not r["fait"] and not os.path.exists(sortie), out[-800:]
    # Le modèle repeint d'un passage d'avant ne reste pas après un passage qui n'a rien peint.
    with open(sortie, "wb") as f:
        f.write(b"un ancien modele repeint")
    vide = str(chaine["dossier"] / "vide.png")
    from PIL import Image
    Image.new("RGB", (256, 256), "white").save(vide)
    code, out, r, _ = script_du_dos(chaine, modele, vide)
    assert code != 0 and "aucun sujet" in r["non_fait"] and not os.path.exists(sortie), out[-800:]
    # Le modèle ne peut pas être écrit (son dossier est un fichier) : le rapport ne dit pas « repeint ».
    code, out, r, _ = script_du_dos(chaine, modele, image, "--mode", "toujours", sortie=os.path.join(vide, "x.glb"))
    assert code != 0 and r["repeint"] is False and r["non_fait"], out[-800:]
    assert octets(modele) == du_moteur
    retourne = chaine["essais"]("animal", "--motif", "--dos-delave", "35,12", "--faces-retournees")
    code, out, r, sortie = script_du_dos(chaine, retourne, image)
    assert code != 0 and "ne montre presque rien" in r["non_fait"] and not os.path.exists(sortie), out[-800:]


# ---------------------------------------------------------------- sens du modèle lu par le script du dos (P-125)

@pytest.mark.parametrize("lacet", [0, 65, 180, 250])
def test_le_sens_du_modele_est_lu_sur_son_plan_de_symetrie(chaine, lacet):
    """Quel que soit le sens dans lequel le moteur 3D a sorti le modèle (un SPAR3D tourne le dos à +Z), le script du
    dos dit où est son avant : la direction de son plan de symétrie, du côté de la caméra de l'image. Les vues de
    contrôle suivent ce sens : « face » montre la face."""
    m3 = chaine["modele3d"]
    vrai = chaine["essais"]("animal", "--motif", "--lacet", lacet)
    modele = copie(chaine, vrai)
    assert m3.avant_du_dos(modele) is None, "pas de mesure du dos : pas de sens"
    # L'image de référence : l'animal vu de trois quarts avant, à 35 degrés de son avant.
    r = m3.peindre_dos(modele, photo(chaine, vrai, "reference.png", 35 - lacet))
    assert r["fait"] and r["avant"]["sur"] and r["avant"]["symetrie"] > 0.9, r.get("avant")
    assert abs(r["avant"]["angle_camera"] - 35) < 10, r["avant"]
    # La caméra est trouvée au-dessus de l'horizon, là où l'image a été prise (vu sur le PC le 02/12 : un pangolin et
    # une tortue calés par en dessous, à 60 et 90 degrés de la vraie caméra, et leur sens en sortait faux).
    assert 2 < r["camera"]["tangage"] < 22, r["camera"]
    avant = m3.avant_du_dos(modele)
    assert avant is not None and abs((avant - lacet + 180) % 360 - 180) < 8, (avant, lacet)
    # Les vues de contrôle (les machines des tests n'ont pas de carte graphique : on lit d'où chaque vue regarde).
    m = mesurer(modele)
    centre = [(m["boite"][0][k] + m["boite"][1][k]) / 2 for k in (0, 1)]
    tete = [m["haut"][k] - centre[k] for k in (0, 1)]  # les oreilles, point le plus haut, sont du côté de la tête
    tete = [x / math.hypot(*tete) for x in tete]

    def vers_la_tete(sens):
        dossier = str(chaine["dossier"] / f"vues_{sens}")
        code, out = executer(MINIATURE, modele, dossier, *(["--lacet", sens] if sens is not None else []), "--sans-rendu")
        assert code == 0 and "MINIATURE OK" in out, out[-1500:]
        with open(os.path.join(dossier, "vues.json"), encoding="utf-8") as f:
            vues = json.load(f)["vues"]
        return {v: d[0] * tete[0] + d[1] * tete[1] for v, d in vues.items()}
    suivi = vers_la_tete(avant)
    assert suivi["face"] > 0.9 and suivi["dos"] < -0.9 and abs(suivi["profil"]) < 0.3, suivi
    if lacet == 180:  # sans le sens, la vue « face » d'un modèle sorti à l'envers montre son dos (vu sur le PC)
        assert vers_la_tete(None)["face"] < -0.9


def test_une_image_de_profil_ne_dit_pas_le_sens(chaine):
    """Sur une image de plein profil, la tête peut être d'un côté comme de l'autre du plan de symétrie : le sens
    n'est pas donné pour sûr, et la chaîne garde l'ancienne façon (silhouette calée sur l'image)."""
    m3 = chaine["modele3d"]
    vrai = chaine["essais"]("animal", "--motif", "--lacet", 0)
    modele = copie(chaine, vrai)
    r = m3.peindre_dos(modele, photo(chaine, vrai, "profil.png", 88))
    assert r["fait"] and r["avant"]["angle_camera"] > 75 and r["avant"]["sur"] is False, r.get("avant")
    assert m3.avant_du_dos(modele) is None
