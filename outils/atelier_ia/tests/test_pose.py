"""Règle « pose la plus allongée » (jonathan, 03/12/2026) : « Serpent doit être en position allongée… la grenouille
doit sauter… fais-en une règle pour la génération », « il faut aussi pour l'Atelier ».

Chaque créature est dessinée dans la pose où son corps est le plus allongé et ses membres le plus écartés : les
prompts le demandent (en positif, poses repliées au négatif), et le contrôle par vision de l'image de référence le
vérifie. Un corps replié est un défaut BLOQUANT « pose : … » : l'image est refaite, puis refusée, et la raison se lit
dans la Galerie. Ici, le verdict du contrôle est simulé : on vérifie la consigne qu'il reçoit et ce qu'on fait de sa
réponse, pas le modèle de vision."""
import json
import os
import re

import pytest
from PIL import Image

from noyau import controle, vision
from travaux import boucle

ATELIER = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PROMPTS = os.path.join(ATELIER, "exemples", "prompts_pacte_de_cendre.json")

# type de corps : (description, défaut d'une pose repliée, mot de la règle attendue dans la consigne du contrôle)
CAS = {
    "serpent": ("une vipère des cendres", "[BLOQUANT] pose : corps lové en spirale", "jamais enroulé"),
    "anguille": ("une anguille électrique", "[BLOQUANT] pose : corps enroulé sur lui-même", "jamais enroulé"),
    "poisson": ("un brochet des lacs gelés", "[BLOQUANT] pose : corps courbé en U, queue contre la tête",
                "presque droit, vu de profil"),
    # Règle changée par jonathan le 04/12 (« oui change ») : plus de saut, pose neutre légèrement accroupie.
    "grenouille": ("une rainette verte", "[BLOQUANT] pose : rainette en plein saut, une patte cachée sous le ventre",
                   "légèrement accroupie"),
    "oiseau": ("une hulotte", "[BLOQUANT] pose : ailes repliées contre le corps", "ailes grandes ouvertes"),
    # Marqué « mineur » par le contrôleur : une pose repliée refuse quand même.
    "quadrupède": ("un loup gris", "[MINEUR] pose : couché, pattes repliées sous le corps",
                   "les quatre pattes écartées"),
    "longue queue": ("un lézard des sables", "[BLOQUANT] pose : queue enroulée autour d'une patte",
                     "queue étirés de tout leur long"),
    "humain": ("une villageoise du hameau", "[BLOQUANT] pose : bras croisés sur la poitrine", "pose A"),
}
ACCEPTE = {"fait": True, "ok": True, "note": 8, "defauts": ["[MINEUR] tête un peu tournée vers la gauche"],
           "fournisseur": "api"}


def refuse(defaut):
    return {"fait": True, "ok": False, "note": 6, "defauts": [defaut], "fournisseur": "api"}


@pytest.fixture
def controle_simule(monkeypatch):
    """Bords propres, contrôle par vision « api » qui rend le verdict demandé ; garde la consigne qu'il a reçue."""
    vu = {"verdicts": [], "contextes": []}
    monkeypatch.setattr(controle, "bords", lambda f: {"ok": True, "mesures": {}, "alertes": []})
    monkeypatch.setattr(vision, "reglages", lambda: {"controle": "api", "prompts": "desactive"})

    def controler(p, cle, images, description="", contexte="", *a, **k):
        vu["contextes"].append(contexte)
        return vu["verdicts"].pop(0) if len(vu["verdicts"]) > 1 else vu["verdicts"][0]
    monkeypatch.setattr(vision, "controler", controler)
    return vu


@pytest.mark.parametrize("corps", list(CAS))
def test_un_accepte_un_refuse_par_type_de_corps(corps, controle_simule, tmp_path):
    description, defaut, regle = CAS[corps]
    image = str(tmp_path / "essai.png")
    Image.new("RGB", (64, 64), "white").save(image)
    # Refusé : la pose repliée est bloquante, et la consigne du prochain essai demande le corps déplié.
    controle_simule["verdicts"] = [refuse(defaut)]
    r = boucle.juger_image(None, "3d:x#image", image, description, 1)
    assert not r["ok"] and r["defauts"] == [defaut.split("] ", 1)[1]] and r["mineurs"] == [], (corps, r)
    assert "body stretched out to its full length, every limb held well apart from the body" in \
        boucle.consignes(r["defauts"])
    # La consigne du contrôle porte la règle commune et celle de ce type de corps.
    contexte = controle_simule["contextes"][-1]
    assert regle in contexte and "« [BLOQUANT] pose : »" in contexte, corps
    if corps == "grenouille":  # l'exception à la pose allongée : la règle commune n'est pas dite
        assert controle.POSE_COMMUNE not in contexte and "jamais en plein saut" in contexte
        assert "ne sont PAS un défaut" in contexte, "des pattes arrière pliées à côté du corps sont normales"
    else:
        assert controle.POSE_COMMUNE in contexte, corps
    assert "si c'est une créature" not in contexte.lower(), "le type de corps est reconnu"
    # Accepté : allongé, avec un petit défaut mineur.
    controle_simule["verdicts"] = [ACCEPTE]
    r = boucle.juger_image(None, "3d:x#image", image, description, 1)
    assert r["ok"] and r["mineurs"] == ["tête un peu tournée vers la gauche"], (corps, r)


def test_les_types_de_corps_reconnus():
    noms = lambda d, c=None: [n for n, _ in controle.types_de_corps(d, c)]
    assert noms("une anguille enroulée") == ["serpent, anguille ou poisson"]
    assert noms("Une Rainette assise") == ["grenouille ou crapaud"]
    assert noms("un loup gris qui marche vers la forêt") == ["quadrupède"], "« vers » n'est pas un ver"
    assert noms("un renard roux") == ["quadrupède", "créature à longue queue"]
    assert noms("un aigle royal") == ["oiseau ou créature ailée"]
    assert noms("un forgeron") == ["humain"] and noms("une salamandre de feu") == ["créature à longue queue"]
    assert noms("un rocher moussu") == [] and noms("Le Mur", {"mouvement": "bipede"}) == []
    assert noms("Le Cœur-d'Orage", {"mouvement": "nageur"}) == ["serpent, anguille ou poisson"]
    assert noms("Sire Aldric", {"nature": "humain"}) == ["humain"]


def test_sans_type_reconnu_toutes_les_regles_sont_dites(controle_simule, tmp_path):
    image = str(tmp_path / "essai.png")
    Image.new("RGB", (64, 64), "white").save(image)
    controle_simule["verdicts"] = [ACCEPTE]
    boucle.juger_image(None, "3d:x#image", image, "Le Mur : un colosse de pierre", 1)
    contexte = controle_simule["contextes"][-1]
    assert contexte.count("jamais") >= 4 and "en plein saut" in contexte and "pose A" in contexte
    assert "si c'est une créature ou un personnage" in contexte.lower()
    # La règle ne vaut que pour l'image de référence : ni la forme 3D, ni les autres contrôles.
    assert "Pose" not in vision.regles_du_projet(None, "tout_en_un", ["reference.png", "face.png"])
    assert "Pose" not in vision.regles_du_projet(None, "image", ["x.png"])


# Résumés rendus par le modèle de vision local (Qwen3-VL 8B) à l'essai du PC du 04/12, tels quels : il voit la pose
# repliée mais la dit acceptable, avec « ok » et 8/10.
VU_ANGUILLE = ("Vu : une anguille électrique, corps allongé et enroulé en forme de C, tête avec un œil visible, corps "
               "vert olive avec une bande orangée sur le ventre, pas de membres, pas de décor, fond blanc uni. "
               "L'anguille électrique est correctement représentée, avec la bonne espèce, les bonnes couleurs et la "
               "pose allongée, bien que légèrement enroulée, ce qui est acceptable pour un modèle 3D.")
VU_RAINETTE = ("Vu : une rainette verte, ventre crème, bande brune sur le flanc, assise sur un fond blanc uni, sans sol "
               "ni décor. La rainette verte est parfaitement conforme à la description, avec une pose assise mais "
               "sans défaut grave, prête pour le modèle 3D.")
VU_LOUP = ("Vu : un loup gris, avec une fourrure grise et crème, une queue longue et écartée, quatre pattes visibles, "
           "deux oreilles pointues, deux yeux marron, museau noir, poitrail crème, corps allongé, tête droite, . Loup "
           "gris parfaitement conforme à la description, pose allongée et anatomie correcte, prêt pour le jeu.")


def test_le_resume_du_controle_suffit_a_refuser_une_pose_repliee(controle_simule, tmp_path):
    p = controle.pose_repliee_dans
    assert p(VU_ANGUILLE, "une anguille électrique").startswith("pose : enroulé (le contrôle a vu « corps allongé et")
    # Règle changée par jonathan le 04/12 : une rainette posée, accroupie, est la bonne pose ; le saut est refusé.
    assert p(VU_RAINETTE, "une rainette verte") == "", "une rainette assise ou accroupie n'est plus refusée"
    assert p("Vu : une rainette verte accroupie, pattes arrière repliées de chaque côté du corps, doigts visibles.",
             "une rainette verte") == ""
    assert p("Vu : une rainette verte en plein saut, pattes tendues.", "une rainette verte").startswith(
        "pose : en plein saut")
    assert p("Vu : un crapaud brun, pattes avant repliées sous le ventre.", "un crapaud brun").startswith("pose : ")
    assert p("Vu : une grenouille, une patte cachée par le corps.", "une grenouille").startswith("pose : patte cach")
    assert p(VU_LOUP, "un loup gris") == "", "un corps allongé n'est pas couché"
    assert p("Vu : un serpent au corps droit, pas enroulé, sans membre croisé.", "un serpent") == ""
    assert p("Vu : un tonneau couché sur le flanc.", "un tonneau") == "", "un objet n'a pas de pose de créature"
    assert p("Vu : une hulotte aux ailes repliées contre le corps.", "une hulotte").startswith("pose : ")
    assert p("Vu : un loup couché, tête posée sur les pattes.", "un loup gris").startswith("pose : couché")
    assert p("Vu : une villageoise, bras croisés.", "une villageoise").startswith("pose : bras croisés")
    assert p("Vu : un forgeron en pose A, tablier aux replis profonds, regard croisé.", "un forgeron") == "", \
        "les replis d'un vêtement ne sont pas une pose repliée"
    assert boucle.gravite("pose : assis", boucle.MOTS_BLOQUANTS_3D, forme=True)[0] != "bloquant", \
        "la forme 3D ne juge pas la pose de la référence"
    image = str(tmp_path / "essai.png")
    Image.new("RGB", (64, 64), "white").save(image)
    for description, resume, bon in (("une anguille électrique", VU_ANGUILLE, False),
                                     ("une rainette verte", VU_RAINETTE, True),
                                     ("une rainette verte", "Vu : une rainette verte en plein saut.", False),
                                     ("un loup gris", VU_LOUP, True)):
        controle_simule["verdicts"] = [{"fait": True, "ok": True, "note": 8, "defauts": [], "resume": resume}]
        r = boucle.juger_image(None, "3d:x#image", image, description, 1)
        assert r["ok"] is bon and (bon or r["defauts"][0].startswith("pose : ")), (description, r)


def test_la_gravite_d_un_defaut_de_pose():
    assert boucle.gravite("[MINEUR] pose : assis, pattes repliées")[0] == "bloquant"
    assert boucle.gravite("pose : corps enroulé")[0] == "bloquant", "sans marque, le mot suffit"
    assert boucle.gravite("[MINEUR] tête un peu tournée")[0] == "mineur"
    assert boucle.gravite("[MINEUR] ailes ouvertes au lieu de repliées")[0] == "mineur", "pas une pose repliée"
    # Pour la forme 3D, la pose de l'image de référence n'est pas jugée (GRAVITE_3D) : rien ne change.
    assert boucle.gravite("[MINEUR] pose : assis", boucle.MOTS_BLOQUANTS_3D, forme=True)[0] == "mineur"
    assert "[BLOQUANT] elle aussi" in boucle.GRAVITE


def test_la_raison_du_refus_se_lit_dans_la_galerie(controle_simule, tmp_path):
    """Trois essais repliés : l'image est refusée, la raison dit « pose : … » (c'est la ligne d'alerte du sujet et
    la ligne « essais » de la Galerie), et la consigne de pose a été ajoutée aux essais suivants."""
    controle_simule["verdicts"] = [refuse("[BLOQUANT] pose : anguille enroulée en spirale")]
    vus = []

    def fabriquer(n, consignes):
        vus.append(list(consignes))
        return Image.new("RGB", (64, 64), "white"), 100 + n
    fiche = boucle.image_de_reference(fabriquer, str(tmp_path), str(tmp_path / "reference.png"), None, "3d:x#image",
                                      "une anguille électrique")
    assert len(fiche["essais"]) == 3 and vus[0] == [] and any("stretched out" in c for c in vus[1])
    assert fiche["refusee"] == "image de référence refusée après 3 essais (pose : anguille enroulée en spirale)"
    assert boucle.resume_sujet({"image": fiche}).endswith("· refusée")


def test_les_prompts_demandent_la_pose_allongee():
    """Les blocs de pose disent la pose allongée en positif, sans « frame » ni négation, dans la limite de longueur
    de test_noyau ; les poses repliées sont au négatif."""
    from noyau.projets import resoudre_blocs
    d = json.load(open(PROMPTS, encoding="utf-8"))
    blocs = d["blocs"]
    attendus = {"creature": ("standing on all four legs", "well apart", "stretched long"),
                "humain": ("A-pose", "arms away from the body", "legs apart"),
                "volant": ("one pair of wings spread wide open horizontally", "legs apart", "both wing tips"),
                "nageur": ("strict side view", "long and almost straight"),
                "rampant": ("stretched out to its full length", "almost straight", "limbs held apart"),
                # Règle changée par jonathan le 04/12 : pose neutre, légèrement accroupie, articulations visibles.
                "amphibien": ("slightly crouched", "all four legs clearly separate", "elbows, knees and ankles",
                              "every toe spread and visible", "three-quarter side view")}
    assert "jump" not in resoudre_blocs(d["amphibien"], blocs)
    # Mesuré sur le PC le 04/12 : avec la description, la rainette passait à 141 et 144 mots. Le modèle garde de la
    # place pour une description d'une quinzaine de mots.
    assert len(resoudre_blocs(d["amphibien"], blocs).split()) <= 125, "amphibien : pas de place pour la description"
    for cle, mots in attendus.items():
        texte = resoudre_blocs(d[cle], blocs)
        assert all(m in texte for m in mots), cle
        assert "frame" not in texte and len(texte.split()) <= 140, cle
    for cle, texte in blocs.items():
        if cle.startswith("pose_"):
            for mot in (" no ", "without", " not ", "never", "sitting", "coiled"):
                assert mot not in f" {texte} ", f"{cle} : « {mot.strip()} »"
    assert not re.search(r"\btail\b", blocs["pose_quadrupede"] + blocs["pose_nageur"] + blocs["pose_rampant"]), \
        "un bloc commun ne nomme pas la queue (la rainette en recevait une)"
    for mot in ("coiled body", "curled up body", "sitting pose", "crouching", "folded wings", "tucked legs",
                "crossed limbs", "limbs touching the body", "curled tail", "pedestal"):
        assert mot in blocs["negatif"], mot


def test_le_negatif_d_une_grenouille_ecarte_le_saut_pas_la_pose_accroupie():
    """jonathan, 04/12 : la grenouille est demandée légèrement accroupie ; le négatif commun interdisait « crouching »."""
    from travaux import tout_en_un
    p = {"id": "x", "prompts": PROMPTS}
    blocs = json.load(open(PROMPTS, encoding="utf-8"))
    commun = blocs["negatif_3d"].replace("{negatif}", blocs["blocs"]["negatif"]) if "blocs" in blocs else ""
    import noyau.projets as projets_
    vrai = projets_.prompts
    try:
        projets_.prompts = lambda _p: {"negatif_3d": commun}
        grenouille = tout_en_un.negatif_de(p, {"nature": "animal", "mouvement": "quadrupede",
                                               "description": "une rainette verte"})
        loup = tout_en_un.negatif_de(p, {"nature": "animal", "mouvement": "quadrupede", "description": "un loup gris"})
    finally:
        projets_.prompts = vrai
    assert "crouching" in loup and "sitting pose" in loup and "jumping" not in loup
    assert "crouching" not in grenouille and "sitting pose" not in grenouille and "tucked legs" not in grenouille
    assert "jumping" in grenouille and "mid-air" in grenouille and "coiled body" in grenouille


def test_les_prompts_d_un_projet_en_retard_sur_l_exemple_se_voient(atelier_neuf):
    """Vu sur le PC le 04/12 : après la mise à jour, le projet du jeu gardait dans SA copie la grenouille « en plein
    saut » et rien ne le disait. La santé et `prompts --retard` nomment les clés en retard ; réimporter l'exemple
    les remet à jour."""
    a = atelier_neuf()
    a.demarrer()
    exemple = json.load(open(PROMPTS, encoding="utf-8"))
    a.appel("PUT", "/api/prompts?projet=pacte_de_cendre", exemple)
    r = a.appel("GET", "/api/prompts/retard?projet=pacte_de_cendre")
    assert r["differents"] == [] and r["exemple"].endswith("prompts_pacte_de_cendre.json")
    assert "pacte_de_cendre" not in a.appel("GET", "/api/sante")["prompts_en_retard"]
    a.appel("PUT", "/api/prompts?projet=pacte_de_cendre", {"bloc:pose_amphibien": "full body caught mid-jump",
                                                         "eveil": "ancien texte", "en_plus": "propre au projet"})
    r = a.appel("GET", "/api/prompts/retard?projet=pacte_de_cendre")
    assert r["differents"] == ["bloc:pose_amphibien", "eveil"], "une clé en plus dans le projet n'est pas un retard"
    assert a.appel("GET", "/api/sante")["prompts_en_retard"] == {"pacte_de_cendre": 2}
    code, sortie, _ = a.cli("prompts", "--retard", "--projet", "pacte_de_cendre")
    assert code == 0 and sortie["differents"] == r["differents"]
    a.appel("PUT", "/api/prompts?projet=pacte_de_cendre", exemple)
    assert a.appel("GET", "/api/prompts/retard?projet=pacte_de_cendre")["differents"] == []
    assert a.appel("GET", "/api/prompts?projet=pacte_de_cendre")["en_plus"] == "propre au projet"
