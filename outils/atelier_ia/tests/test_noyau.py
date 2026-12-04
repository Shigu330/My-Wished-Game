"""Tests « en direct » du noyau : écritures sûres, contrôle automatique des résultats, faux moteurs."""
import json
import os
import re
import threading
import wave

from PIL import Image

from noyau import controle, simulation, stockage
from noyau.outils import dans, horodate


# ------------------------------------------------------------------ écritures sûres
def test_ecriture_puis_lecture(tmp_path):
    f = str(tmp_path / "a" / "donnees.json")
    stockage.ecrire_json(f, {"é": [1, 2, 3]})
    assert stockage.lire_json(f) == {"é": [1, 2, 3]}
    assert [n for n in os.listdir(tmp_path / "a") if n.endswith(".tmp")] == [], "aucun fichier temporaire ne reste"


def test_fichier_absent_rend_une_copie_du_defaut(tmp_path):
    defaut = {"liste": []}
    lu = stockage.lire_json(str(tmp_path / "absent.json"), defaut)
    lu["liste"].append(1)
    assert defaut == {"liste": []}, "la valeur par défaut n'est jamais modifiée par celui qui la reçoit"


def test_modifications_simultanees_sans_perte(tmp_path):
    """40 fils ajoutent chacun 25 fois 1 au même compteur : avec lire puis écrire sans verrou, il en manquerait."""
    f = str(tmp_path / "compteur.json")

    def ajouter():
        for _ in range(25):
            stockage.modifier_json(f, {"n": 0}, lambda d: d.update(n=d["n"] + 1))
    fils = [threading.Thread(target=ajouter) for _ in range(40)]
    for x in fils:
        x.start()
    for x in fils:
        x.join()
    assert stockage.lire_json(f)["n"] == 1000


def test_fichier_abime_mis_de_cote_et_sauvegarde_reprise(tmp_path):
    f = str(tmp_path / "validation.json")
    stockage.ecrire_json(f, {"a": 1})
    stockage.ecrire_json(f, {"a": 2}, sauvegarde=True)  # l'ancienne version part dans .bak
    with open(f, "w", encoding="utf-8") as fic:
        fic.write('{"a": 2, "coup')  # coupure en pleine écriture
    assert stockage.lire_json(f, {}) == {"a": 1}, "la sauvegarde est reprise"
    assert os.path.exists(f + ".abime"), "le fichier abîmé est gardé pour enquête, pas écrasé en silence"


def test_garde_des_chemins(tmp_path):
    racine = str(tmp_path / "servi")
    os.makedirs(racine)
    assert dans(os.path.join(racine, "x", "y.png"), racine)
    assert not dans(os.path.join(racine, "..", "secret.txt"), racine)
    assert not dans(racine + "_voisin" + os.sep + "y.png", racine), "un dossier au nom voisin n'est pas dedans"
    assert not dans("", racine)


def test_horodate_unique():
    assert len({horodate() for _ in range(50)}) == 50


# ------------------------------------------------------------------ contrôle automatique des résultats
def test_controle_image(tmp_path):
    bonne, unie = str(tmp_path / "bonne.png"), str(tmp_path / "unie.png")
    simulation.image("un renard", 512, 512, 7).save(bonne)
    Image.new("RGB", (512, 512), "black").save(unie)
    assert controle.image(bonne, 512, 512)["ok"]
    assert "unie" in controle.image(unie)["alertes"][0]
    assert "taille" in controle.image(bonne, 1024, 1024)["alertes"][0]
    with open(str(tmp_path / "faux.png"), "w") as f:
        f.write("pas une image")
    assert "illisible" in controle.image(str(tmp_path / "faux.png"))["alertes"][0]


def test_controle_modele(tmp_path):
    statique, anime, vide = (str(tmp_path / n) for n in ("statique.glb", "anime.glb", "vide.glb"))
    simulation.ecrire_glb(statique, parties=("yeux",))
    simulation.ecrire_glb(anime, os_=1)
    r = controle.modele(statique)
    assert r["ok"] and r["mesures"]["triangles"] == 24 and r["mesures"]["materiaux"] == 2
    assert controle.modele(anime, anime=True)["mesures"]["animations"] == 1
    assert "pas d'os" in controle.modele(statique, anime=True)["alertes"][0]
    # Un .glb valide mais sans aucun maillage : c'est exactement le « travail fini mais résultat vide » à signaler.
    texte = json.dumps({"asset": {"version": "2.0"}}).encode()
    texte += b" " * (-len(texte) % 4)
    with open(vide, "wb") as f:
        import struct
        f.write(struct.pack("<4sII", b"glTF", 2, 20 + len(texte)) + struct.pack("<II", len(texte), 0x4E4F534A) + texte)
    assert "vide" in controle.modele(vide)["alertes"][0]
    with open(vide, "wb") as f:
        f.write(b"n'importe quoi")
    assert "illisible" in controle.modele(vide)["alertes"][0]


def test_controle_son(tmp_path):
    bon, muet = str(tmp_path / "bon.wav"), str(tmp_path / "muet.wav")
    simulation.son(bon, 2.0, 3)
    with wave.open(muet, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(22050)
        w.writeframes(b"\x00\x00" * 22050)
    assert controle.son(bon, 2.0)["ok"]
    assert "silencieux" in controle.son(muet)["alertes"][0]
    assert "durée" in controle.son(bon, 30.0)["alertes"][0]


def test_controle_ne_plante_jamais():
    r = controle.resultat("image", {"images": ["/chemin/qui/n/existe/pas.png"], "glb": "/pas/la.glb"}, {})
    assert not r["ok"] and len(r["alertes"]) == 2
    assert controle.resultat("image", None, None)["ok"]


# ------------------------------------------------------------------ blocs de prompt du projet (P-136)
BLOCS_PACTE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "exemples", "prompts_pacte_de_cendre.json")


def _projet_pacte(tmp_path, retirer=()):
    """Un projet d'essai dont les prompts sont ceux livrés pour Pacte de Cendre (moins les clés de `retirer`)."""
    d = stockage.lire_json(BLOCS_PACTE)
    for cle in retirer:
        d.pop(cle)
    f = str(tmp_path / "prompts.json")
    stockage.ecrire_json(f, d)
    return {"id": "essai", "prompts": f, "prompts_origine": f}


def test_la_categorie_de_prompt_suit_le_mouvement():
    """Première passe du 01/12 : l'anguille (nageur) et la racine vive (plante rampante) prenaient la pose d'un
    quadrupède ou d'un décor, d'où des pattes et un cadre."""
    from travaux.tout_en_un import categorie_prompt
    cas = [({"nature": "animal", "mouvement": "nageur"}, "nageur"), ({"nature": "animal", "mouvement": "rampant"}, "rampant"),
           ({"nature": "plante", "mouvement": "rampant"}, "rampant"), ({"nature": "plante", "mouvement": "immobile"}, "decor"),
           ({"nature": "plante"}, "decor"), ({"nature": "plante", "mouvement": "quadrupede"}, "creature"),
           ({"nature": "animal", "mouvement": "volant"}, "volant"), ({"nature": "animal", "mouvement": "quadrupede"}, "creature"),
           ({"nature": "elementaire", "mouvement": "bipede"}, "creature"), ({"nature": "animal", "mouvement": "immobile"}, "decor"),
           ({"nature": "humain", "mouvement": "nageur"}, "humain"), ({"nature": "objet", "mouvement": "volant"}, "objet"), ({}, "creature")]
    for criteres, attendu in cas:
        assert categorie_prompt(criteres) == attendu, criteres


def test_les_blocs_du_projet_n_ajoutent_rien_au_sujet(tmp_path):
    """Les blocs livrés n'imposent ni pattes ni queue à un nageur ou un rampant, ne dessinent ni cadre ni sol, et
    gardent les effets d'élément sur le corps. Tout est dit en positif : le négatif n'arrive pas aux modèles rapides."""
    from noyau import projets
    from travaux.tout_en_un import assembler
    p = _projet_pacte(tmp_path)
    sujets = {"anguille": {"description": "une anguille", "nature": "animal", "mouvement": "nageur", "element": "foudre"},
              "racine": {"description": "une racine vive", "nature": "plante", "mouvement": "rampant", "element": "flore"},
              "milan": {"description": "un milan noir", "nature": "animal", "mouvement": "volant", "element": "feu"},
              "loutre": {"description": "une loutre", "nature": "animal", "mouvement": "quadrupede", "element": "eau"},
              "rocher": {"description": "un rocher moussu", "nature": "objet", "mouvement": "immobile", "element": "terre"}}
    prompts = {nom: assembler(p, c) for nom, c in sujets.items()}
    for nom, texte in prompts.items():
        assert "{" not in texte, f"{nom} : un bloc n'a pas été remplacé"
        assert "frame" not in texte, f"{nom} : « frame » fait dessiner un cadre"
        assert "wide empty white margin on every side" in texte and "beneath the subject" in texte, nom
        assert "on the body only" in texte, f"{nom} : l'effet d'élément reste sur le corps"
    for nom in ("anguille", "racine"):
        for mot in ("legs", "paws", "tail", "claws", "hooves", "muzzle", "stone", "prop"):
            assert not re.search(rf"\b{mot}\b", prompts[nom]), f"{nom} : « {mot} » serait ajouté au sujet"
    assert "floating in empty white space" in prompts["anguille"] and "resting low" in prompts["racine"]
    assert "both wing tips" in prompts["milan"] and "beak" in prompts["milan"] and "four legs" not in prompts["milan"]
    assert "standing on all four legs" in prompts["loutre"] and not re.search(r"\btail\b", prompts["loutre"]), \
        "un bloc ne nomme pas la queue : la rainette en recevait une"
    for cle, texte in projets.prompts(p).items():  # guides des modèles : moins de 200 mots, description comprise
        assert not isinstance(texte, str) or cle.startswith("_") or len(texte.split()) <= 140, f"{cle} : modèle trop long"
    # La même limite sur le prompt ASSEMBLÉ, description courte comprise (essai du PC du 04/12 : « eveil » ajoute
    # son début au modèle du mouvement et passait à 148 mots ; un être de matière qui nage à 142).
    for nature in ("animal", "humain", "elementaire", "plante", "objet"):
        for mouvement in ("quadrupede", "bipede", "volant", "nageur", "rampant", "immobile"):
            for categorie in (None, "eveil", "legendaire"):
                if nature == "humain" and categorie == "eveil":
                    continue  # l'éveil est une évolution de créature
                c = {"description": "une bête", "nature": nature, "mouvement": mouvement}
                mots = len(assembler(p, c, categorie).split())
                assert mots <= 140, f"{nature} {mouvement} {categorie or ''} : prompt de {mots} mots"
    # Les mots qui donnaient un sol ou un fond (flaques, braises, feuilles, poussière) ne sont plus dans les éléments.
    bruts = projets.prompts_bruts(p)
    for element, texte in bruts["elements"].items():
        assert "on the body only" in texte, element
        for mot in ("embers", "droplets", "dust", "shards", "trails", "pollen", "vines", "arcs", "claw marks"):
            assert mot not in texte, f"élément {element} : « {mot} » se dessine autour du sujet"
    # Aucune négation hors du bloc négatif (elle n'est pas comprise, ou fait apparaître ce qu'elle nomme).
    for cle, texte in list(bruts["blocs"].items()) + [(k, v) for k, v in bruts.items() if isinstance(v, str)]:
        if cle.startswith(("negatif", "_")):
            continue
        for mot in (" no ", "without", " not ", "never"):
            assert mot not in f" {texte} ", f"{cle} : négation « {mot.strip()} »"


def test_ce_qui_n_est_pas_un_animal_n_est_pas_decrit_comme_un_animal(tmp_path):
    """Série du PC du 02/12 (SUIVI P-142) : Le Mur, l'Éboulis vivant et le Cœur-d'Orage prenaient le modèle des
    animaux (quatre pattes, museau, fourrure, griffes) et sortaient en bêtes à poils ; la Racine vive en lézard ; la
    loutre « sans aucune tache bleue » avec des taches bleues. Descriptions du PC, telles quelles."""
    from noyau.config import C
    from travaux.tout_en_un import assembler, negatif_de, sans_negations
    p = _projet_pacte(tmp_path)
    mur = {"nature": "elementaire", "mouvement": "bipede", "taille": "gigantesque", "element": "terre",
           "description": "Le Mur : un colosse massif fait de blocs de maçonnerie taillés et jointoyés, corps de "
                          "muraille vivante, larges épaules, poings de pierre, tête de pierre, sans fourrure, sans "
                          "visage d'animal, sans queue"}
    eboulis = {"nature": "elementaire", "mouvement": "quadrupede", "element": "terre",
               "description": "un éboulis vivant : un tas de rochers animé aux yeux de cristal, qui avance sur quatre "
                              "pattes de pierre, sans fourrure, sans visage d'animal"}
    racine = {"nature": "plante", "mouvement": "rampant", "element": "flore",
              "description": "une racine vive : petite créature végétale faite uniquement de racines tordues, sans "
                             "écailles, sans peau de reptile, rampe sur quatre grosses radicelles"}
    orage = {"nature": "elementaire", "mouvement": "quadrupede", "element": "vent",
             "description": "grand corps de cuivre riveté, tête allongée de métal sans fourrure ni moustaches, aux "
                            "yeux de foudre"}
    loutre = {"nature": "animal", "mouvement": "quadrupede",
              "description": "une loutre d'Europe, pelage brun uni sans aucune tache bleue, gorge et ventre crème"}
    prompts = {nom: assembler(p, c) for nom, c in (("mur", mur), ("eboulis", eboulis), ("racine", racine),
                                                   ("orage", orage), ("loutre", loutre))}
    for nom, texte in prompts.items():
        assert "{" not in texte, f"{nom} : un bloc n'a pas été remplacé"
        for mot in ("sans", "without", " no ", " not ", "aucun", " ni "):
            assert mot not in f" {texte} ", f"{nom} : négation « {mot.strip()} » dans le prompt"
    for nom in ("mur", "eboulis", "racine", "orage"):  # rien de ce qui fait un animal
        for mot in ("fur", "fourrure", "feathers", "scales", "écailles", "muzzle", "nose", "claws", "hooves", "paws",
                    "moustaches", "queue", "reptile"):
            assert not re.search(rf"\b{mot}\b", prompts[nom]), f"{nom} : « {mot} » ferait un animal"
    for nom in ("mur", "eboulis", "orage"):
        assert "built only from the material named in the description" in prompts[nom], nom
    assert "made only of living plant matter" in prompts["racine"] and "resting low" in prompts["racine"]
    # La pose suit le mouvement : Le Mur est debout (son prompt disait « standing on all four legs »).
    assert "standing upright on two legs" in prompts["mur"] and "four legs" not in prompts["mur"]
    assert "standing on all four legs" in prompts["eboulis"] and "poings de pierre, tête de pierre, huge" in prompts["mur"]
    # L'effet d'élément d'un être de matière ne parle ni de fourrure ni de plumes (« vent » : touffes de poils).
    assert "spiral grooves" in prompts["orage"] and "on the body only" in prompts["orage"]
    # L'animal garde son modèle ; seule la négation part, et ce qu'elle nommait va au prompt négatif.
    assert "pelage brun uni, gorge et ventre crème" in prompts["loutre"] and "bleue" not in prompts["loutre"]
    assert "clean readable muzzle and nose" in prompts["loutre"] and "standing on all four legs" in prompts["loutre"]
    assert negatif_de(p, loutre).endswith(", tache bleue") and negatif_de(p, loutre).startswith("blurry")
    assert negatif_de(p, mur).endswith("fourrure, visage d'animal, queue")
    assert sans_negations("un loup, with no tail and without fur, un renard") == ("un loup, un renard", ["tail", "fur"])
    assert sans_negations("un renard roux") == ("un renard roux", [])
    # Un animal debout prend la pose debout dans le modèle des animaux.
    ours = assembler(p, {"description": "un ours dressé", "nature": "animal", "mouvement": "bipede"})
    assert "standing upright on two legs" in ours and "four legs" not in ours and "muzzle" in ours
    # Des prompts d'avant (sans « elementaire », « plante » ni pose debout) : comme avant, sans bloc resté ouvert.
    vieux = _projet_pacte(tmp_path, retirer=("elementaire", "plante", "elements_matiere"))
    assert "standing on all four legs" in assembler(vieux, eboulis) and "{" not in assembler(vieux, mur)
    # Le réglage qui laisse la description telle quelle.
    C["prompt_negations"] = "garder"
    try:
        assert "sans aucune tache bleue" in assembler(p, loutre) and "tache bleue" not in negatif_de(p, loutre)
    finally:
        C.pop("prompt_negations", None)


def test_l_eveil_garde_la_pose_du_mouvement(tmp_path):
    from travaux.tout_en_un import assembler
    p = _projet_pacte(tmp_path)
    aigle = assembler(p, {"description": "un aigle éveillé", "nature": "animal", "mouvement": "volant"}, "eveil")
    cerf = assembler(p, {"description": "un cerf éveillé", "nature": "animal", "mouvement": "quadrupede"}, "eveil")
    seul = assembler(p, {"description": "un cerf éveillé"}, "eveil")
    assert "{" not in aigle + cerf + seul
    assert "mythical awakened form" in aigle and "both wing tips" in aigle and "four legs" not in aigle
    assert "mythical awakened form" in cerf and "standing on all four legs" in cerf
    assert "standing on all four legs" in seul, "sans critères : la pose du quadrupède, comme avant"


def test_un_projet_sans_les_nouvelles_categories_garde_creature(tmp_path):
    """Des prompts d'avant (sans « nageur » ni « rampant ») continuent de marcher : le modèle « creature » sert."""
    from noyau import projets
    from travaux.tout_en_un import assembler
    p = _projet_pacte(tmp_path, retirer=("nageur", "rampant"))
    creature = projets.prompts(p)["creature"]
    assert assembler(p, {"description": "une anguille", "nature": "animal", "mouvement": "nageur"}) == "une anguille, " + creature
