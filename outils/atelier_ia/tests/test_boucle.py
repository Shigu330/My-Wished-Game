"""Boucle « contrôler, corriger, recontrôler » sur l'image de référence (SUIVI P-129) et contrôle de ses bords
(P-128), en simulation.

Demande de jonathan (01/12) : se servir des contrôles automatiques pour revoir l'image et la 3D avant de dire que
c'est fini. Vu sur son nain : l'image de référence avait un cadre de pierre sombre au lieu du fond blanc. Ici :
l'image est regardée avant la 3D (bords sans IA, puis contrôle par vision), refaite avec une autre graine et des
consignes tirées des défauts, trois essais au plus ; le meilleur essai est gardé, tous restent visibles ; une image
encore refusée ne part pas en 3D toute seule."""
import json
import os

import pytest
from PIL import Image, ImageDraw

from noyau import controle
from travaux import boucle

PAGE = {"origine": "page"}
NAIN = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen"}
FOND = "isolated on a plain pure white background, no frame, no border, no scenery, no ground, no cast shadow"


def octets(chemin):
    with open(chemin, "rb") as f:
        return f.read()


def sujet_de(t):
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        return json.load(f)


def element(s, cle):
    return next((e for e in s.appel("GET", "/api/galerie?type=tout-en-un") if e["cle"] == cle), None)


# ------------------------------------------------------------------ bords d'une image de référence (sans IA)
def fabriquer(dossier, nom, dessin, fond="white", mode="RGB"):
    im = Image.new(mode, (1024, 1024), fond)
    d = ImageDraw.Draw(im)
    dessin(d)
    d.ellipse([320, 260, 704, 880], fill=(120, 80, 50) if mode == "RGB" else (120, 80, 50, 255))  # le sujet
    f = os.path.join(str(dossier), nom + ".png")
    im.save(f)
    return f


def test_les_bords_d_une_image_de_reference(tmp_path):
    """Fond blanc ou gris très clair : accepté. Cadre, décor, sol, ombre portée, sujet coupé : signalé, avec le mot
    qui dit quoi."""
    rien = lambda d: None
    degrade = lambda d: [d.rectangle([0, y, 1024, y + 8], fill=(int(240 - 45 * y / 1024),) * 3) for y in range(0, 1024, 8)]
    bons = {"blanc": rien, "gris_clair_degrade": degrade,
            "pieds_au_bord": lambda d: d.rectangle([460, 600, 490, 1023], fill=(90, 60, 40))}
    for nom, dessin in bons.items():
        b = controle.bords(fabriquer(tmp_path, nom, dessin))
        assert b["ok"] and b["alertes"] == [] and b["mesures"]["hors_fond"] < 0.05, (nom, b)
    b = controle.bords(fabriquer(tmp_path, "transparent", rien, fond=(0, 0, 0, 0), mode="RGBA"))
    assert b["ok"], "un fond transparent compte comme un fond blanc"
    mauvais = {
        "cadre_de_pierre": (lambda d: d.rectangle([0, 0, 1023, 1023], outline=(60, 55, 50), width=70), "cadre ou décor"),
        "cadre_fin": (lambda d: d.rectangle([0, 0, 1023, 1023], outline=(60, 55, 50), width=12), "cadre ou décor"),
        "decor_bleu": (lambda d: d.rectangle([0, 0, 1023, 1023], fill=(120, 170, 220)), "cadre ou décor"),
        "sol": (lambda d: d.rectangle([0, 930, 1023, 1023], fill=(110, 100, 80)), "sol, ombre ou décor en bas"),
        "ombre": (lambda d: d.ellipse([250, 960, 774, 1060], fill=(150, 150, 150)), "sol, ombre ou décor en bas"),
        "coupe": (lambda d: d.ellipse([500, 250, 1200, 900], fill=(120, 80, 50)), "touche le bord de droite"),
    }
    for nom, (dessin, mot) in mauvais.items():
        b = controle.bords(fabriquer(tmp_path, nom, dessin))
        assert not b["ok"] and len(b["alertes"]) == 1 and b["alertes"][0].startswith("bords : ") and mot in b["alertes"][0], (nom, b)
    assert controle.bords(fabriquer(tmp_path, "cadre_de_pierre2", mauvais["cadre_de_pierre"][0]))["mesures"]["cotes"] == {
        "haut": 1.0, "bas": 1.0, "gauche": 1.0, "droite": 1.0}
    illisible = controle.bords(str(tmp_path / "absente.png"))
    assert not illisible["ok"] and "image illisible" in illisible["alertes"][0]


def test_les_consignes_tirees_des_defauts():
    """Les défauts trouvés deviennent des consignes du prochain essai : des blocs fixes, jamais le texte libre du
    contrôleur."""
    assert boucle.consignes([]) == [] and boucle.consignes(["rien de connu"]) == []
    assert boucle.consignes(["bords : cadre ou décor autour du sujet (40 % du tour…)"]) == [FOND]
    c = boucle.consignes(["la patte avant gauche est en double", "un sol de pierre sous le sujet"])
    assert c[0] == FOND and "correct anatomy" in c[1] and "one single subject alone" in c[2] and len(c) == 3
    assert "no text" in boucle.consignes(["un filigrane en bas à droite"])[0]
    assert all(isinstance(bloc, str) and "défaut" not in bloc for _, bloc in boucle.CORRECTIONS)
    # Le résumé de la Galerie.
    essais = [{"essai": 1, "bords_ok": False, "note": 8}, {"essai": 2, "bords_ok": True, "note": 4},
              {"essai": 3, "bords_ok": True, "note": None}]
    assert boucle.resume({"essais": essais, "garde": 2, "refusee": "x"}) == \
        "Image : 3 essais (bords, 4/10, non noté), essai 2 gardé · refusée"
    assert boucle.resume({"essais": essais[1:2], "garde": 1}) == "Image : 1 essai (4/10)" and boucle.resume({}) == ""


# ------------------------------------------------------------------ la boucle dans le Tout-en-un
def test_une_image_au_cadre_sombre_est_refaite_avant_la_3d(atelier):
    """Le cas du nain de jonathan : l'image sort avec un cadre. Elle est refaite avec une autre graine et la consigne
    « fond blanc, pas de cadre » ; le deuxième essai est bon, c'est lui qui part en 3D."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain des forges, cadre simulé"))
    s = sujet_de(t)
    img = s["etapes"]["image"]
    e1, e2 = img["essais"]
    assert not e1["ok"] and not e1["bords_ok"] and "cadre ou décor" in e1["defauts"][0] and e1["consignes"] == []
    assert e2["ok"] and e2["bords_ok"] and e2["note"] == 8 and e2["consignes"] == [FOND] and e2["defauts"] == []
    assert e1["graine"] != e2["graine"] and img["garde"] == 2 and img["graine"] == e2["graine"] and "refusee" not in img
    assert octets(img["reference"]) == octets(e2["fichier"]) != octets(e1["fichier"]), "le bon essai est la référence"
    assert controle.bords(img["reference"])["ok"] and not controle.bords(e1["fichier"])["ok"]
    assert "3d" in s["etapes"] and "attente" not in s and os.path.isfile(t["resultat"]["glb"])
    assert t["resultat"]["alertes"] == [], "rien à signaler : l'image gardée est bonne"
    # L'historique se voit dans la Galerie et sur la page du sujet.
    assert element(atelier, t["resultat"]["cle"])["essais"] == "Image : 2 essais (bords, 8/10), essai 2 gardé"
    page = atelier.page(f"/tout_en_un/{s['ident']}?projet=pacte_de_cendre")
    assert "essais_image/essai_1.png" in page and "Contrôle automatique" in page
    # Un sujet sans défaut : un seul essai, comme avant.
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain des collines"))
    img = sujet_de(t)["etapes"]["image"]
    assert len(img["essais"]) == 1 and img["essais"][0]["ok"] and img["garde"] == 1
    assert element(atelier, t["resultat"]["cle"])["essais"] == "Image : 1 essai (8/10)"
    # La boucle se coupe pour une demande : un seul essai, quel que soit le résultat.
    t = atelier.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain pressé, cadre simulé"),
                         plan={"boucle": False, "etapes": ["prompt", "image"]})
    img = sujet_de(t)["etapes"]["image"]
    assert t["etat"] == "fini" and len(img["essais"]) == 1 and img["refusee"].startswith("image de référence refusée après 1 essai (")
    assert t["resultat"]["alertes"] == [img["refusee"]], "l'image seule était demandée : l'alerte ne parle pas de 3D"


def test_une_image_refusee_ne_part_pas_en_3d_toute_seule(atelier):
    """Le cadre revient à chaque essai : trois essais, le sujet garde le meilleur, dit pourquoi il s'arrête, et la 3D
    attend. Elle part quand on la demande en toutes lettres."""
    t = atelier.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain têtu, cadre simulé tenace"))
    assert t["etat"] == "fini", t.get("message")
    s = sujet_de(t)
    img = s["etapes"]["image"]
    assert [e["ok"] for e in img["essais"]] == [False] * 3 and len({e["graine"] for e in img["essais"]}) == 3
    assert img["refusee"].startswith("image de référence refusée après 3 essais (bords : cadre ou décor")
    assert img["essais"][2]["consignes"] == [FOND], "la consigne n'est pas répétée d'un essai à l'autre"
    assert not {"3d", "squelette", "finition"} & set(s["etapes"]), "pas de 3D sur une image refusée"
    assert {"sons", "icone", "carte"} <= set(s["etapes"]), "le reste du sujet est fait"
    assert s["attente"]["briques"] == ["3d", "squelette", "finition"] and s["attente"]["demande"] == t["id"]
    assert not t["resultat"]["glb"] and not t["controle"]["ok"]
    alerte, = t["resultat"]["alertes"]
    assert alerte.startswith("image de référence refusée après 3 essais") and "la 3D n'a pas été lancée" in alerte
    # Il est quand même dans la Galerie, avec son image et la raison.
    e = element(atelier, t["resultat"]["cle"])
    assert e["glb"] == "" and e["sans_modele"].startswith("image de référence refusée") and e["extra"].endswith("reference.png")
    assert e["essais"] == "Image : 3 essais (bords, bords, bords), essai 1 gardé · refusée"
    assert "reference.png" in e["vignette"], "pas de miniature de modèle : la vignette est l'image de référence"
    atelier.appel("GET", e["vignette"], brut=True)
    page = atelier.page(f"/tout_en_un/{s['ident']}?projet=pacte_de_cendre")
    assert "Lancer la 3D quand même" in page and "image de référence refusée" in page
    # Une brique bâtie sur le modèle (reprise d'une série en deux passes) dit clairement qu'il n'y en a pas.
    t1 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["squelette", "finition"])
    assert t1["etat"] == "échec" and "pas encore de modèle 3D (image de référence refusée" in t1["message"]
    # « Refaire l'image et la suite » : toujours refusée, toujours pas de 3D, et rien n'est archivé à la place.
    t2 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["image"])
    s2 = sujet_de(t2)
    assert t2["etat"] == "fini" and "3d" not in s2["etapes"] and "3d" not in s2.get("versions", {})
    assert len(s2["versions"]["image"]) == 1 and s2["attente"]["demande"] == t2["id"]
    # « Lancer la 3D quand même » : jonathan le demande, elle part, avec la suite.
    # L'alerte reste sur la demande : le modèle vient d'une image que le contrôle a refusée.
    t3 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["3d"])
    assert t3["etat"] == "fini", t3.get("message")
    s3 = sujet_de(t3)
    assert {"3d", "squelette", "finition"} <= set(s3["etapes"]) and "attente" not in s3
    assert {"image", "sons", "icone", "carte", "prompt"} <= set(s3["etapes"]), "le reste du sujet est toujours là"
    assert os.path.isfile(t3["resultat"]["glb"])
    alerte, = t3["resultat"]["alertes"]
    assert alerte.startswith("image de référence refusée après 3 essais") and "faite quand même, à ta demande" in alerte
    e = element(atelier, t3["resultat"]["cle"])
    assert e["glb"] and not e["sans_modele"] and e["anime"]


def test_la_3d_demandee_expres_et_le_modele_simple(atelier):
    """`forcer_3d` (API) et `--forcer-3d` (ligne de commande) : la 3D part même sur une image refusée, et l'alerte le
    dit. Le modèle 3D simple n'a pas la boucle : il porte l'alerte des bords de son image de référence."""
    plan = {"etapes": ["prompt", "image", "3d", "carte"]}
    t = atelier.demander("tout_en_un", **PAGE, plan=plan, forcer_3d=True,
                         criteres=dict(NAIN, description="un nain buté, cadre simulé tenace"))
    s = sujet_de(t)
    assert t["etat"] == "fini" and "3d" in s["etapes"] and "attente" not in s and os.path.isfile(t["resultat"]["glb"])
    alerte, = t["resultat"]["alertes"]
    assert "refusée après 3 essais" in alerte and "faite quand même, à ta demande" in alerte
    assert element(atelier, t["resultat"]["cle"])["sans_modele"] == ""
    code, sortie, err = atelier.cli("demande", "tout-en-un", "--nature", "animal", "--mouvement", "quadrupede",
                                    "--description", "un nain obstiné, cadre simulé tenace", "--forcer-3d", "--attendre")
    t = sortie["resultats"][0]
    assert code == 0 and t["etat"] == "fini", err
    assert "3d" in sujet_de(t)["etapes"] and any("faite quand même" in a for a in t["resultat"]["alertes"])
    # Sans le drapeau, la même demande laisse la 3D de côté.
    code, sortie, err = atelier.cli("demande", "tout-en-un", "--nature", "animal", "--mouvement", "quadrupede",
                                    "--description", "un nain prudent, cadre simulé tenace", "--attendre")
    t = sortie["resultats"][0]
    assert t["etat"] == "fini" and "3d" not in sujet_de(t)["etapes"], err
    # Modèle 3D simple : pas de boucle, une alerte.
    t = atelier.demander("modele3d", **PAGE, params={"description": "un coffre, cadre simulé", "finition": False})
    assert t["etat"] == "fini", t.get("message")
    assert any(a.startswith("bords de l'image de référence : cadre ou décor") for a in t["resultat"]["alertes"])
    assert not t["controle"]["ok"] and os.path.isfile(t["resultat"]["glb"])
    t = atelier.reussir("modele3d", **PAGE, params={"description": "un coffre de bois", "finition": False})
    assert t["resultat"]["alertes"] == []


def test_la_boucle_suit_le_controle_par_vision_sans_credit(atelier_neuf):
    """Réglage « modèle local » (aucun crédit API) : le modèle local regarde l'image tout de suite, dans la demande,
    et un défaut vu relance l'image. Le défaut disparaît au troisième essai : c'est lui qui est gardé."""
    s = atelier_neuf(simulation_vision_locale=True).demarrer()
    s.appel("PUT", "/api/reglages", {"controle": "local", "auteur": "jonathan"})
    t = s.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "carte"]},
                  criteres=dict(NAIN, description="un cerf, défaut simulé jusqu'à l'essai 2"))
    img = sujet_de(t)["etapes"]["image"]
    assert [(e["ok"], e["note"]) for e in img["essais"]] == [(False, 4), (False, 4), (True, 8)] and img["garde"] == 3
    assert all(e["controle"] == "vision (local)" and e["bords_ok"] for e in img["essais"])
    assert "défaut simulé" in img["essais"][0]["defauts"][0] and "refusee" not in img
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0, "aucun appel payé"
    assert "3d" in sujet_de(t)["etapes"]
    # Le défaut reste : le meilleur essai est gardé, la 3D attend.
    t = s.demander("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "carte"]},
                   criteres=dict(NAIN, description="une biche, défaut simulé"))
    sj = sujet_de(t)
    assert t["etat"] == "fini" and len(sj["etapes"]["image"]["essais"]) == 3 and "3d" not in sj["etapes"]
    assert "défaut simulé" in sj["etapes"]["image"]["refusee"]
    # Contrôle désactivé : les bords seuls décident (ils ne coûtent rien), une image propre passe du premier coup.
    s.appel("PUT", "/api/reglages", {"controle": "desactive", "auteur": "jonathan"})
    t = s.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image"]},
                  criteres=dict(NAIN, description="un lynx, défaut simulé"))
    essai, = sujet_de(t)["etapes"]["image"]["essais"]
    assert essai["ok"] and essai["note"] is None and essai["controle"].startswith("bords seulement : contrôle par vision désactivé")


# ------------------------------------------------------------------ P-129 étape 2 : ce que le PC a vu le 01/12
def test_les_bords_fond_gris_sol_clair_et_aile_coupee(tmp_path):
    """Trois cas vus sur le PC à V39 : un fond gris en dégradé était dit « sujet qui touche le haut » ; un sable clair
    sous un renard des sables passait pour du fond ; une aile coupée sur 23,9 % d'un bord passait aussi."""
    gris = lambda d: [d.rectangle([0, y, 1024, y + 8], fill=(int(140 + 70 * y / 1024),) * 3) for y in range(0, 1024, 8)]
    b = controle.bords(fabriquer(tmp_path, "fond_gris", gris))
    assert not b["ok"] and len(b["alertes"]) == 1 and "le fond n'est pas blanc" in b["alertes"][0], b
    assert "touche le bord" not in b["alertes"][0]
    b = controle.bords(fabriquer(tmp_path, "gris_en_haut", lambda d: [
        d.rectangle([0, y, 1024, y + 8], fill=(int(min(250, 150 + 300 * y / 1024)),) * 3) for y in range(0, 1024, 8)]))
    assert not b["ok"] and "le fond n'est pas blanc" in b["alertes"][0], b
    # Un sable très clair : assez clair et assez peu teinté pour passer pour du fond, mais pas comme le reste du fond.
    b = controle.bords(fabriquer(tmp_path, "sable", lambda d: d.rectangle([0, 940, 1023, 1023], fill=(238, 226, 204))))
    assert not b["ok"] and "sol clair en bas" in b["alertes"][0] and b["mesures"]["sol_clair"] > 0.9, b
    assert controle.bords(fabriquer(tmp_path, "blanc_casse", lambda d: d.rectangle([0, 0, 1023, 1023], fill=(250, 246, 238))
                                    ))["ok"], "un fond blanc cassé partout n'est pas un sol"
    # Un fond en dégradé qui se teinte peu à peu vers le bas (bleuté) n'est pas un sol.
    bleute = lambda d: [d.rectangle([0, y, 1024, y + 8], fill=(int(235 - 40 * y / 1024), int(238 - 30 * y / 1024),
                                                               int(240 - 20 * y / 1024))) for y in range(0, 1024, 8)]
    assert controle.bords(fabriquer(tmp_path, "degrade_bleute", bleute))["ok"]
    # Une aile coupée par le bord de droite sur un cinquième de sa hauteur.
    b = controle.bords(fabriquer(tmp_path, "aile", lambda d: d.rectangle([700, 400, 1023, 605], fill=(120, 80, 50))))
    assert not b["ok"] and "touche le bord de droite" in b["alertes"][0] and 0.15 < b["mesures"]["cotes"]["droite"] < 0.25, b
    # Des pieds posés au bord du bas, étroits : toujours acceptés.
    assert controle.bords(fabriquer(tmp_path, "pieds", lambda d: d.rectangle([440, 600, 560, 1023], fill=(90, 60, 40))))["ok"]


def test_un_defaut_est_bloquant_ou_mineur():
    """Le contrôleur marque chaque défaut ; sans marque, ses mots le classent ; sinon c'est la note qui tranche."""
    assert boucle.gravite("[BLOQUANT] mauvaise espèce : hirondelle au lieu d'un martinet") == (
        "bloquant", "mauvaise espèce : hirondelle au lieu d'un martinet")
    assert boucle.gravite(" [mineur] : ombre légère sous le sujet") == ("mineur", "ombre légère sous le sujet")
    assert boucle.gravite("le sujet est coupé par le bord droit")[0] == "bloquant"
    assert boucle.gravite("une patte en trop à l'arrière")[0] == "bloquant"
    assert boucle.gravite("texture un peu floue sur le flanc")[0] == "inconnu"
    assert "[BLOQUANT]" in boucle.GRAVITE and "[MINEUR]" in boucle.GRAVITE and "espèce" in boucle.GRAVITE


def test_un_defaut_mineur_n_empeche_pas_la_3d_un_defaut_bloquant_si(atelier_neuf):
    """Vu sur le PC à V54 : la boucle refusait 10 images sur 10 pour des défauts mineurs (ailes ouvertes, ombre
    légère), alors que 8 étaient bonnes pour la 3D. Et la référence d'un martinet était une hirondelle : une
    mauvaise espèce doit arrêter la 3D, même avec une bonne note."""
    s = atelier_neuf(simulation_vision_locale=True).demarrer()
    s.appel("PUT", "/api/reglages", {"controle": "local", "auteur": "jonathan"})
    t = s.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "carte"]},
                  criteres=dict(NAIN, description="un héron, petit défaut simulé"))
    sj = sujet_de(t)
    essai, = sj["etapes"]["image"]["essais"]
    assert essai["ok"] and essai["note"] == 5 and len(essai["mineurs"]) == 2 and essai["consignes"] == [], essai
    assert essai["defauts"] == essai["mineurs"] and not essai["defauts"][0].startswith("["), "les marques sont retirées"
    assert "refusee" not in sj["etapes"]["image"] and "3d" in sj["etapes"], "l'image part en 3D du premier coup"
    t = s.demander("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "carte"]},
                   criteres=dict(NAIN, description="un martinet noir, espèce simulée fausse"))
    sj = sujet_de(t)
    essais = sj["etapes"]["image"]["essais"]
    assert t["etat"] == "fini" and len(essais) == 3 and "3d" not in sj["etapes"]
    assert all(not e["ok"] and e["note"] == 7 and e["bords_ok"] for e in essais), essais
    assert essais[0]["defauts"][0].startswith("mauvaise espèce") and essais[0]["mineurs"] == ["ombre légère sous le sujet"]
    refus = sj["etapes"]["image"]["refusee"]
    assert "mauvaise espèce" in refus and "ombre légère" not in refus, refus


def test_un_modele_perime_n_est_pas_recontrole(tmp_path):
    """Vu sur le PC à V54 : en refaisant seulement l'image de 10 sujets, 10 contrôles de modèle sont repartis, l'ancien
    modèle jugé face à la nouvelle image. Un modèle marqué périmé n'est plus une cible du contrôle."""
    from noyau import vision
    d = tmp_path / "sujet"
    (d / "vues").mkdir(parents=True)
    for v in ("face", "dos", "profil", "dessus"):
        Image.new("RGB", (32, 32), "white").save(str(d / "vues" / f"{v}.png"))
    Image.new("RGB", (32, 32), "white").save(str(d / "reference.png"))
    fiche = d / "tout_en_un.json"
    r = {"cle": "3d:essai", "dossier": str(d), "resultat": str(fiche), "reference": str(d / "reference.png")}
    fiche.write_text(json.dumps({"etapes": {"image": {}, "3d": {"glb": "modele.glb"}}}), encoding="utf-8")
    assert not vision.modele_perime(r) and [c for c, _ in vision.cibles("tout_en_un", r)] == ["3d:essai"]
    fiche.write_text(json.dumps({"etapes": {"image": {}, "3d": {"glb": "modele.glb", "perime": "bâtie sur l'ancienne "
                                                               "version de « image » : à refaire"}}}), encoding="utf-8")
    assert vision.modele_perime(r) and vision.cibles("tout_en_un", r) == []
    assert not vision.modele_perime({"cle": "3d:autre", "resultat": str(d / "absent.json")})
