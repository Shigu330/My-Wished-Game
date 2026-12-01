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
    rapport = modele3d.riguer(glb, "wolf", sortie, lacet=0)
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
    rapport = modele3d.riguer(glb, "wolf", sortie, lacet=0)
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
