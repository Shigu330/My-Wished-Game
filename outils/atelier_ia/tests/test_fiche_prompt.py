"""La fiche du sujet dans les prompts (jonathan, 03/12 : des prompts complets et précis, sur le modèle de celui de
Kael). Sections « face: », « hair: », « outfit: », humains adultes, un seul personnage, mains vides ; et l'avis
donné avant de lancer (fiche incomplète, arme ou cape, planche à plusieurs vues).

    python -m pytest outils/atelier_ia/tests/test_fiche_prompt.py -q"""
import os

from conftest import ATELIER
from test_noyau import _projet_pacte

KAEL = {"nature": "humain", "mouvement": "bipede", "taille": "moyen", "element": "feu", "age": "24",
        "description": "Kael, jeune femme, épéiste de feu et fille de chasseur",
        "carrure": "athletic and agile build",
        "visage": "expressive bright blue eyes, determined confident expression",
        "cheveux": "long dark chocolate-brown twin tails tied high with small red ribbons, crimson-red streaks",
        "tenue": "fitted black leather light armor, dark steel chest plate, short navy-blue tabard skirt, "
                 "knee-high armored black boots",
        "matieres": "black leather, dark steel, bronze buckle"}


def test_la_fiche_de_kael_donne_un_prompt_complet(tmp_path):
    from travaux.tout_en_un import assembler, avis_prompt, negatif_de
    p = _projet_pacte(tmp_path)
    pr = assembler(p, KAEL)
    assert "{" not in pr, "un bloc n'a pas été remplacé"
    # Le sujet d'abord, puis chaque section à sa place, puis le modèle de la catégorie.
    assert pr.startswith("Kael, jeune femme")
    ordre = [pr.index(x) for x in ("build: athletic", "face: expressive bright blue eyes", "hair: long dark",
                                   "outfit: fitted black leather", "materials: black leather", "A-pose")]
    assert ordre == sorted(ordre)
    # Adulte, avec son âge ; jamais le bloc général en double.
    assert "24-year-old adult" in pr and "mature adult face" in pr and "in their twenties" not in pr
    # Un seul personnage, mains vides à cinq doigts, style du jeu.
    for attendu in ("exactly one character alone", "five separated fingers on each hand", "both hands empty",
                    "modern anime JRPG", "female character"):
        assert attendu in pr, attendu
    # Tout est dit en positif dans le prompt ; les interdits sont dans le négatif (lu par Qwen normal seulement).
    for interdit in ("weapon", "cape", "pedestal", "chibi", "character sheet"):
        assert interdit not in pr and interdit in negatif_de(p, KAEL), interdit
    assert avis_prompt(KAEL, "", pr) == [], "une fiche complète ne reçoit aucun avis"
    assert len(pr.split()) <= 260
    # Un humain porte son élément sur sa tenue : ni fourrure, ni plumes, ni marques sur le corps.
    assert "fire element shown on the outfit only" in pr and "fur" not in pr and "feather" not in pr


def test_sans_age_un_humain_reste_adulte_et_un_enfant_n_a_pas_un_corps_d_adulte(tmp_path):
    from travaux.tout_en_un import assembler
    p = _projet_pacte(tmp_path)
    garde = assembler(p, {"nature": "humain", "description": "un garde du hameau"})
    assert "adult in their twenties" in garde and "mature adult face" in garde and len(garde.split()) < 190
    enfant = assembler(p, {"nature": "humain", "description": "un enfant du hameau", "age": "9 ans"})
    assert "9 years old" in enfant and "adult" not in enfant
    # Une bête n'a ni âge d'adulte ni mains : la fiche lui sert quand même (signes distinctifs).
    loup = assembler(p, {"nature": "animal", "mouvement": "quadrupede", "description": "un loup de cendre",
                         "signes": "une oreille déchirée", "age": "24"})
    assert "distinctive features: une oreille déchirée" in loup and "adult" not in loup and "fingers" not in loup
    assert "exactly one creature alone" in loup


def test_une_negation_de_la_fiche_ne_dessine_pas_ce_qu_elle_interdit(tmp_path):
    from travaux.tout_en_un import assembler
    p = _projet_pacte(tmp_path)
    pr = assembler(p, dict(KAEL, visage="clean face, sans barbe"))
    assert "face: clean face" in pr and "barbe" not in pr


def test_l_avis_dit_ce_qui_manque_ou_gene():
    from travaux.tout_en_un import avis_prompt

    def textes(c, prompt=""):
        return " | ".join(f"{a['niveau']}: {a['texte']}" for a in avis_prompt(c, "", prompt))
    nu = textes({"nature": "humain", "description": "un chasseur"})
    assert "conseil: fiche incomplète : visage, cheveux, tenue" in nu
    arme = textes(dict(KAEL, tenue="armure de cuir, une épée à la ceinture"))
    assert "grave: « épée »" in arme
    assert "épée" not in textes(dict(KAEL, tenue="armure de cuir, sans épée")), "dit en négatif : rien à signaler"
    assert "grave: planche à plusieurs vues" in textes(dict(KAEL, description="Kael, planche face, profil et dos"))
    assert "âge de 16 ans" in textes(dict(KAEL, age="16"))
    assert "prompt de 350 mots" in textes(KAEL, "mot " * 350)
    assert textes({"nature": "animal", "description": "un cerf aux grands bois"}) == "", "une bête n'a pas de fiche à remplir"


def test_la_fiche_passe_par_l_api_la_commande_et_le_tout_en_un(atelier):
    # Aperçu par l'API : le prompt et l'avis, rien n'est lancé.
    r = atelier.appel("POST", "/api/apercu", {"type": "image", "projet": "pacte_de_cendre", "categorie": "humain",
                                              "criteres": dict(KAEL, tenue="")})
    assert "hair: long dark" in r["prompt"] and any("tenue" in a["texte"] for a in r["avis"])
    # Par la ligne de commande : une option par section.
    code, r, err = atelier.cli("demande", "image", "--categorie", "humain", "--nature", "humain", "--description",
                               KAEL["description"], "--age", "24", "--visage", KAEL["visage"], "--cheveux",
                               KAEL["cheveux"], "--tenue", KAEL["tenue"], "--projet", "pacte_de_cendre", "--apercu")
    assert code == 0, err
    assert "24-year-old adult" in r["prompt"] and "outfit: fitted black leather" in r["prompt"] and r["avis"] == []
    # Le plan d'un Tout-en-un garde la fiche (elle était perdue : seuls six critères suivaient).
    plan = atelier.appel("POST", "/api/tout_en_un/plan", {"criteres": KAEL})
    assert plan["criteres"]["cheveux"] == KAEL["cheveux"] and plan["criteres"]["age"] == "24"


def test_un_amphibien_a_queue_prend_la_pose_etiree_pas_celle_de_la_grenouille():
    """Règle des poses (03/12) : salamandre, triton et axolotl ont le corps et la queue étirés ; seuls les amphibiens
    sans queue (grenouille, rainette, crapaud) gardent le modèle « amphibien »."""
    from travaux.tout_en_un import categorie_prompt
    for bete in ("une salamandre tachetée", "un triton crêté", "un axolotl rose", "deux salamandres"):
        assert categorie_prompt({"nature": "animal", "description": bete}) == "rampant", bete
    for bete in ("une rainette verte", "un crapaud brun", "une grenouille des marais"):
        assert categorie_prompt({"nature": "animal", "description": bete}) == "amphibien", bete
    assert categorie_prompt({"nature": "animal", "description": "un renard roux"}) == "creature"
    # Le mouvement choisi à la main l'emporte toujours.
    assert categorie_prompt({"nature": "animal", "mouvement": "nageur", "description": "un axolotl rose"}) == "nageur"


def test_une_image_seule_sans_categorie_suit_sa_description(atelier):
    """Essai du PC du 04/12 : en « Image seule », « une auberge de pierre » recevait la pose d'un quadrupède. Sans
    catégorie choisie, la description décide ; une catégorie choisie reste la plus forte."""
    from travaux.tout_en_un import deviner_categorie
    for texte, attendu in (("une auberge de pierre", "decor"), ("un village sous terre", "concept"),
                           ("un tonneau en bois", "objet"), ("un garde devant une auberge", "humain"),
                           ("une anguille électrique", "nageur"), ("un triton crêté", "rampant"),
                           ("une rainette verte", "amphibien"), ("un loup gris", "creature"), ("une chose", "")):
        assert deviner_categorie(texte) == attendu, texte

    def apercu(type_, description, **plus):
        return atelier.appel("POST", "/api/apercu", {"type": type_, "projet": "pacte_de_cendre", "categorie": "",
                                                    "criteres": {"description": description},
                                                    "params": {"description": description, "categorie": ""}, **plus})
    choisi = {c: apercu("image", "une auberge de pierre", categorie=c) for c in ("decor", "creature")}
    assert choisi["decor"]["prompt"] != choisi["creature"]["prompt"] and choisi["creature"]["categorie"] == "creature"
    r = apercu("image", "une auberge de pierre")
    assert r["categorie"] == "decor" and r["prompt"] == choisi["decor"]["prompt"], "le décor ne prend pas la pose d'un animal"
    r = apercu("image", "une chose étrange")
    assert r["categorie"] == "concept", "sans indice : aucune pose de corps"
    r = apercu("modele3d", "un tonneau en bois")
    assert r["categorie"] == "objet" and r["prompt"] == apercu("modele3d", "un tonneau en bois", categorie="objet")["prompt"]


def test_une_grenouille_en_image_seule_ou_en_3d_seule_prend_le_modele_amphibien(atelier):
    """Essai du PC du 04/12 : l'aperçu « Image seule » d'une rainette gardait le modèle « creature » (quadrupède
    debout), alors que le Tout-en-un appliquait le modèle amphibien. La catégorie « creature » (choisie, ou celle d'un
    modèle 3D par défaut) d'un amphibien devient celle de son espèce, comme dans le Tout-en-un."""
    def apercu(type_, description, **plus):
        return atelier.appel("POST", "/api/apercu", dict({"type": type_, "projet": "pacte_de_cendre",
                                                          "criteres": {"description": description},
                                                          "params": {"description": description}}, **plus))
    tout = atelier.appel("POST", "/api/apercu", {"type": "tout_en_un", "projet": "pacte_de_cendre",
                                                 "criteres": {"nature": "animal", "mouvement": "quadrupede",
                                                              "description": "une rainette verte"}})
    for type_ in ("image", "modele3d"):
        for plus in ({}, {"categorie": "creature"}):
            r = apercu(type_, "une rainette verte", **plus)
            assert r["categorie"] == "amphibien", (type_, plus)
            assert r["prompt"] == tout["prompt"], (type_, plus, "le même modèle que le Tout-en-un")
        assert apercu(type_, "un triton crêté", categorie="creature")["categorie"] == "rampant"
        assert apercu(type_, "un loup gris", categorie="creature")["categorie"] == "creature"
        assert apercu(type_, "une rainette verte", categorie="decor")["categorie"] == "decor", "un autre choix reste"


def test_un_objet_de_decor_n_est_jamais_traite_comme_un_corps(atelier_neuf):
    """jonathan, 04/12 : l'Atelier « ne fonctionne pas encore pour les objets ». Vu dans le cloud avec les vrais
    prompts du projet : en « Modèle 3D seul », une stèle ou un tonneau recevait la pose d'un quadrupède debout
    (« standing on all four legs ») ; en « Objet ou décor », une stèle devenait un « small game item » ; le négatif
    interdisait le socle d'une stèle (« pedestal, base, stand ») et les armes ; et un défaut qui parlait du « bois »
    d'un soufflet ajoutait « correct anatomy, the right number of limbs » au réessai. Un objet ou un décor garde ses
    propres blocs, sans rien du corps."""
    from travaux import boucle
    a = atelier_neuf()
    a.demarrer()
    code, _, err = a.cli("prompts", "--projet", "pacte_de_cendre", "--mettre",
                         os.path.join(ATELIER, "exemples", "prompts_pacte_de_cendre.json"))
    assert code == 0, err
    corps = ("four legs", "body stretched", "full body", "anatomy", "limbs")

    def apercu(type_, description, **crit):
        return a.appel("POST", "/api/apercu", {"type": type_, "projet": "pacte_de_cendre",
                                               "criteres": dict(crit, description=description),
                                               "params": {"description": description}})
    for desc, cat in (("une stèle de pierre gravée de runes", "decor"), ("un soufflet de forge en cuir et bois", "decor"),
                      ("un tonneau en bois", "objet")):
        tout = apercu("tout_en_un", desc, nature="objet", mouvement="immobile", taille="moyen")
        seuls = [apercu(t, desc) for t in ("image", "modele3d")]
        for r in [tout] + seuls:
            assert not any(m in r["prompt"] for m in corps), (desc, r["prompt"])
            for interdit in ("pedestal", "base", "stand", "sword", "crouching", "extra limbs"):
                assert interdit not in [x.strip() for x in r["negatif"].split(",")], (desc, interdit)
            assert "blurry" in r["negatif"] and "multiple views" in r["negatif"], "le reste du négatif est gardé"
        assert [s["categorie"] for s in seuls] == [cat, cat], desc
        assert ("game prop" in tout["prompt"]) == (cat == "decor"), desc
    # Un animal garde tout son négatif et sa pose.
    loup = apercu("modele3d", "un loup gris")
    assert loup["categorie"] == "creature" and "four legs" in loup["prompt"] and "pedestal" in loup["negatif"]
    # Les consignes des réessais : rien du corps pour un objet, la pose accroupie pour une grenouille.
    defauts = ["[BLOQUANT] bras du soufflet en bois fondu dans le corps", "[BLOQUANT] pose : corps replié"]
    assert boucle.CORPS[0] in boucle.consignes(defauts) and boucle.CORPS[1] in boucle.consignes(defauts)
    assert not set(boucle.CORPS) & set(boucle.consignes(defauts, "objet"))
    grenouille = boucle.consignes(defauts, "amphibien")
    assert boucle.POSE_ACCROUPIE in grenouille and boucle.CORPS[1] not in grenouille


def test_la_regle_de_pose_n_est_pas_dite_au_controle_d_un_objet(monkeypatch):
    """La règle de pose parle des créatures et des personnages : le contrôle de l'image d'un objet ne la reçoit pas,
    et un mot de pose dans son résumé (« stèle couchée ») ne refuse pas l'image. Les autres critères ne changent pas."""
    from travaux import boucle
    vus = {}

    def controler(p, cle, images, description, contexte, *x, **k):
        vus["contexte"] = contexte
        return {"fait": True, "ok": True, "note": 8, "defauts": [], "resume": "un quadrupède couché sur le flanc"}
    monkeypatch.setattr(boucle.vision, "controler", controler)
    monkeypatch.setattr(boucle.vision, "reglages", lambda: {"controle": "local"})
    monkeypatch.setattr(boucle.controle, "bords", lambda image: {"ok": True, "mesures": {}, "alertes": []})
    p = {"id": "pacte_de_cendre"}
    animal = boucle.juger_image(p, "c", "x.png", "un loup gris", 1)
    assert "Pose" in vus["contexte"] and not animal["ok"], "un animal couché est refusé, comme avant"
    objet = boucle.juger_image(p, "c", "x.png", "un loup gris", 1, genre="objet")
    assert "Pose" not in vus["contexte"] and objet["ok"]
    assert boucle.GRAVITE in vus["contexte"], "les autres critères du contrôle sont les mêmes"
