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

from conftest import Refus

from noyau import controle
from travaux import boucle

PAGE = {"origine": "page"}
NAIN = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen"}
FOND = "isolated on a plain pure white background, pure white all around and beneath the subject, soft even light"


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
    assert "clean blank picture" in boucle.consignes(["un filigrane en bas à droite"])[0]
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
    # Le message de fin ne compte pas ce qui n'a pas été lancé (vu sur le PC : « 5 étape(s) » avec la 3D dedans).
    fait, pas = t["message"].split(" · pas lancée(s) : ")
    assert "Modèle 3D" not in fait and "Squelette" not in fait and fait.startswith(f"{len(fait.split(', '))} étape(s) : ")
    assert pas.startswith("Modèle 3D texturé, Squelette et animations, Finition jeu")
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
    # Une reprise qui nomme l'image et la 3D ensemble (série du PC du 02/12) refait l'image : la 3D suit la nouvelle
    # image, encore refusée, et ne part pas. Seuls « 3d » nommé seul ou `forcer_3d` la lancent quand même.
    t2b = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["image", "3d", "squelette", "finition"])
    s2b = sujet_de(t2b)
    assert t2b["etat"] == "fini" and "3d" not in s2b["etapes"] and "3d" not in s2b.get("versions", {})
    assert len(s2b["versions"]["image"]) == 2 and s2b["attente"]["briques"] == ["3d", "squelette", "finition"]
    assert any("la 3D n'a pas été lancée" in a for a in t2b["resultat"]["alertes"])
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


def test_des_cailloux_ou_du_sable_autour_du_sujet_sont_vus(tmp_path):
    """Vu sur le PC le 02/12 (V63) : un renard sur du sable clair et une tortue entre des cailloux passaient le
    contrôle des bords, parce que rien ne touchait le bord de l'image. Ce qui est posé autour du sujet, en bas de
    l'image et séparé de lui, est un sol. L'ombre du sujet, qui le touche, n'en est pas un ; trois brins de fleurs
    non plus ; ni les parties sombres d'un sujet clair, éparpillées à toutes les hauteurs."""
    def sol(d):
        d.polygon([(110, 880), (150, 810), (230, 830), (250, 880)], fill=(95, 92, 90))   # un caillou
        d.ellipse([760, 850, 960, 900], fill=(226, 200, 160))                            # un tas de sable
        d.ellipse([860, 700, 890, 720], fill=(110, 105, 100))                            # un gravier
    b = controle.bords(fabriquer(tmp_path, "cailloux", sol))
    assert not b["ok"] and len(b["alertes"]) == 1 and "sol ou décor autour du sujet (3 morceaux séparés" in b["alertes"][0], b
    assert b["mesures"]["morceaux"] == 3 and 0.01 < b["mesures"]["morceaux_au_sol"] < 0.03, b["mesures"]
    assert b["mesures"]["cotes"]["bas"] == 0, "rien ne touche le bord : l'ancien contrôle ne voyait rien"
    # L'ombre du sujet à ses pieds : elle le touche, ce n'est pas un morceau à part (une ombre est un défaut mineur).
    b = controle.bords(fabriquer(tmp_path, "ombre", lambda d: d.ellipse([250, 830, 800, 930], fill=(205, 205, 210))))
    assert b["ok"] and b["mesures"]["morceaux"] == 0, b
    # L'ombre douce d'un sujet qui vole ou qui nage, séparée de lui (vu sur le PC le 02/12 : un héron et une anguille,
    # bonnes images, refusés à tort par la première version de ce contrôle) : sans bord net et grise, pas un sol.
    def ombre_a_part(d):
        for k in range(16):
            d.ellipse([60 + 7 * k, 905 + 2 * k, 300 - 7 * k, 985 - 2 * k], fill=(250 - 4 * k, 250 - 4 * k, 254 - 4 * k))
    b = controle.bords(fabriquer(tmp_path, "ombre_a_part", ombre_a_part))
    assert b["ok"] and b["mesures"]["morceaux"] == 0, b
    # Le même dessin en teinte de sable : un tas de sable est doux lui aussi, mais il reste un sol.
    def sable_doux(d):
        for k in range(16):
            d.ellipse([60 + 7 * k, 905 + 2 * k, 300 - 7 * k, 985 - 2 * k], fill=(252 - 2 * k, 248 - 4 * k, 240 - 7 * k))
    b = controle.bords(fabriquer(tmp_path, "sable_doux", sable_doux))
    assert not b["ok"] and b["mesures"]["morceaux"] == 1 and "sol ou décor autour du sujet (1 morceau séparé du" in b["alertes"][0], b
    # Trois brins qui flottent près du sujet (la guirlande de l'écureuil du PC) : trop peu pour un sol.
    b = controle.bords(fabriquer(tmp_path, "brins", lambda d: [d.ellipse([x, 700, x + 16, 716], fill=(90, 140, 60))
                                                              for x in (230, 260, 290)]))
    assert b["ok"] and 0 < b["mesures"]["morceaux_au_sol"] < 0.004, b
    # Des morceaux à toutes les hauteurs (les yeux et les pattes d'un sujet blanc que rien ne sépare du fond) :
    # ce n'est pas un sol, le contrôle sans IA ne dit rien.
    b = controle.bords(fabriquer(tmp_path, "eparpille", lambda d: [d.ellipse(c, fill=(40, 40, 40)) for c in (
        [150, 300, 210, 360], [800, 300, 860, 360], [150, 860, 210, 920], [800, 860, 860, 920])]))
    assert b["ok"] and b["mesures"]["morceaux"] == 0, b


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


# ------------------------------------------------------------------ P-129 étape 2b : la forme 3D
def glb_troue(fichier, n=16):
    """Un .glb de `n` triangles qui ne se touchent pas : tous leurs bords sont ouverts."""
    import struct
    pts = [p for k in range(n) for p in ((0.0, 0.1 * k, 0.0), (1.0, 0.1 * k, 0.0), (0.5, 0.1 * k, 1.0))]
    blob = b"".join(struct.pack("<3f", *p) for p in pts)
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0}],
         "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "mode": 4}]}],
         "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(pts), "type": "VEC3",
                        "min": [0, 0, 0], "max": [1, 1, 1]}],
         "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": len(blob)}], "buffers": [{"byteLength": len(blob)}]}
    j = json.dumps(g).encode()
    j += b" " * (-len(j) % 4)
    with open(fichier, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(j) + len(blob)) + struct.pack("<II", len(j), 0x4E4F534A) + j
                + struct.pack("<II", len(blob), 0x004E4942) + blob)
    return str(fichier)


def test_une_forme_est_jugee_sans_ia_et_le_meilleur_essai_reprend_sa_place(tmp_path, monkeypatch):
    """Sans contrôle par vision : un modèle troué est refusé, un dos qui jure fait essayer un autre moteur sans rien
    bloquer. Le meilleur essai reprend sa place avec ses fichiers, même quand l'essai suivant est tombé en panne."""
    from noyau import simulation, vision
    monkeypatch.setattr(vision, "reglages", lambda: {"controle": "desactive", "prompts": "desactive"})
    assert boucle.gravite("trou visible sous le ventre")[0] == "inconnu", "pour une image, ce mot ne dit rien"
    assert boucle.gravite("trou visible sous le ventre", boucle.MOTS_BLOQUANTS_3D)[0] == "bloquant"
    assert boucle.gravite("[MINEUR] dos incohérent avec l'avant", boucle.MOTS_BLOQUANTS_3D)[0] == "mineur"
    assert boucle.moteurs_3d("spar3d") == ["spar3d", "triposg"] and boucle.moteurs_3d("spar3d", False) == ["spar3d"]
    assert boucle.moteurs_3d("triposg") == ["triposg", "spar3d"], "le modèle recommandé est le premier secours"
    plein = str(tmp_path / "plein.glb")
    simulation.ecrire_glb(plein)
    troue = glb_troue(tmp_path / "troue.glb")
    jure = {"alertes": ["dos : repeint, mais il jure encore avec l'avant (dos délavé)"]}
    f = boucle.juger_forme(None, "3d:x#forme", troue, [], {}, "un cerf", 1, 2)
    assert f["refuse"] and not f["ok"] and f["defauts"][0].startswith("modèle troué") and f["note"] is None
    assert f["controle"].startswith("mesures seulement : contrôle par vision désactivé")
    f = boucle.juger_forme(None, "3d:x#forme", plein, [], jure, "un cerf", 1, 2)
    assert not f["refuse"] and not f["ok"] and f["defauts"] == jure["alertes"], "à revoir, pas refusé"
    f = boucle.juger_forme(None, "3d:x#forme", plein, [], {"alertes": []}, "un cerf", 1, 2)
    assert f["ok"] and not f["refuse"] and f["defauts"] == [] and f["mesures"]["bords_ouverts"] == 0

    def essayer(nom, plan):
        """`plan` : par moteur, « plein », « troue », « jure » ou « panne ». Rend (fiche, dossier du sujet)."""
        d = tmp_path / nom
        d.mkdir()
        glb = str(d / "modele.glb")
        fichiers = lambda g: [g, g[:-4] + "_dos.json", str(d / "spar3d" / "0" / "input.png")]

        def fabriquer(modele):
            for x in fichiers(glb):  # comme le vrai moteur : l'ancien modèle part d'abord
                if os.path.isfile(x):
                    os.remove(x)
            if plan[modele] == "panne":
                raise RuntimeError("moteur en panne")
            (glb_troue if plan[modele] == "troue" else simulation.ecrire_glb)(glb)
            with open(glb, "ab") as fl:
                fl.write(modele.encode())
            with open(glb[:-4] + "_dos.json", "w", encoding="utf-8") as fl:
                fl.write(json.dumps({"moteur": modele}))
            if modele == "spar3d":
                os.makedirs(d / "spar3d" / "0", exist_ok=True)
                (d / "spar3d" / "0" / "input.png").write_bytes(b"image lue par spar3d")
            return glb, "chaîne " + modele, (jure if plan[modele] == "jure" else {"alertes": []})
        fiche = boucle.forme_3d(list(plan), fabriquer, lambda g, dv: [], fichiers, str(d), None, "3d:x#forme", "un cerf")
        return fiche, d
    # Le premier est troué, le deuxième est bon : le deuxième reste en place, le premier est gardé à côté.
    fiche, d = essayer("a", {"spar3d": "troue", "hybride": "plein"})
    assert fiche["essai_garde"] == 2 and fiche["modele"] == "hybride" and "refusee" not in fiche
    assert [(e["ok"], e["refuse"]) for e in fiche["essais"]] == [(False, True), (True, False)]
    assert octets(fiche["glb"]).endswith(b"hybride") and octets(d / "essais_3d" / "essai_1" / "modele.glb").endswith(b"spar3d")
    assert not (d / "spar3d" / "0" / "input.png").exists(), "l'image lue par l'autre moteur n'est pas celle de ce modèle"
    # Le premier a un dos qui jure, le deuxième est troué : le premier reprend sa place, avec tous ses fichiers.
    fiche, d = essayer("b", {"spar3d": "jure", "hybride": "troue"})
    assert fiche["essai_garde"] == 1 and fiche["modele"] == "spar3d" and "refusee" not in fiche and fiche["alertes"] == jure["alertes"]
    assert octets(fiche["glb"]).endswith(b"spar3d") and json.loads(octets(d / "modele_dos.json"))["moteur"] == "spar3d"
    assert octets(d / "spar3d" / "0" / "input.png") == b"image lue par spar3d"
    assert octets(d / "essais_3d" / "essai_2" / "modele.glb").endswith(b"hybride"), "l'essai écarté reste visible"
    # Le deuxième moteur tombe en panne : l'essai est noté, le premier reprend sa place.
    fiche, d = essayer("c", {"spar3d": "jure", "hybride": "panne"})
    assert fiche["essai_garde"] == 1 and fiche["essais"][1]["erreur"] == "RuntimeError : moteur en panne"
    assert octets(fiche["glb"]).endswith(b"spar3d") and (d / "modele_dos.json").exists()
    # Les deux sont troués : le premier est gardé, et la forme est refusée.
    fiche, d = essayer("d", {"spar3d": "troue", "hybride": "troue"})
    assert fiche["essai_garde"] == 1 and fiche["refusee"].startswith("forme 3D refusée après 2 essais (modèle troué")
    assert octets(fiche["glb"]).endswith(b"spar3d")
    assert boucle.resume_forme(fiche) == "3D : 2 essais (SPAR3D refusé, Hybride refusé), essai 1 gardé · refusée"
    # Le premier moteur en panne : la brique échoue, comme avant.
    with pytest.raises(RuntimeError, match="moteur en panne"):
        essayer("e", {"spar3d": "panne", "hybride": "plein"})
    # Un seul essai accepté : rien à dire dans la Galerie.
    fiche, d = essayer("f", {"spar3d": "plein"})
    assert fiche["essai_garde"] == 1 and len(fiche["essais"]) == 1 and boucle.resume_forme(fiche) == ""
    assert not (d / "essais_3d" / "essai_1" / "modele.glb").exists(), "un essai seul n'est pas copié pour rien"


def test_une_forme_ratee_est_refaite_avec_un_autre_moteur(atelier_neuf):
    """Le « fait quand » de P-129 : l'image puis la forme ont un défaut, chacune est reprise toute seule, le meilleur
    essai est gardé et l'historique se voit sur la page du sujet et dans la Galerie."""
    s = atelier_neuf(simulation_vision_locale=True).demarrer()
    s.appel("PUT", "/api/reglages", {"controle": "local", "auteur": "jonathan"})
    t = s.reussir("tout_en_un", **PAGE,
                  criteres=dict(NAIN, description="un cerf, cadre simulé, forme simulée ratée jusqu'à l'essai 1"))
    sj = sujet_de(t)
    img, forme = sj["etapes"]["image"], sj["etapes"]["3d"]
    assert len(img["essais"]) == 2 and img["garde"] == 2, "l'image a été reprise"
    e1, e2 = forme["essais"]
    assert (e1["ok"], e1["refuse"], e1["mauvaise"], e1["note"], e1["modele"]) == (False, False, True, 3, "spar3d")
    assert (e2["ok"], e2["refuse"], e2["mauvaise"], e2["note"], e2["modele"]) == (True, False, False, 8, "triposg")
    assert e1["defauts"][0].startswith("pattes arrière fondues") and e1["mineurs"] == ["texture un peu floue sur le flanc"]
    assert all(e["controle"] == "vision (local)" and os.path.isfile(e["vues"]) for e in forme["essais"])
    assert forme["essai_garde"] == 2 and forme["modele"] == "triposg" and forme["chaine"] == "simulation (triposg)"
    assert "refusee" not in forme and "a_revoir" not in forme and "attente" not in sj
    d = os.path.dirname(forme["glb"])
    assert octets(forme["glb"]) != octets(os.path.join(d, "essais_3d", "essai_1", "modele.glb"))
    assert {"squelette", "finition"} <= set(sj["etapes"]) and t["resultat"]["alertes"] == []
    e = element(s, t["resultat"]["cle"])
    assert e["essais"] == ("Image : 2 essais (bords, 8/10), essai 2 gardé · "
                           "3D : 2 essais (SPAR3D 3/10, TripoSG + texture projetée 8/10), essai 2 gardé")
    assert e["chaine"] == "triposg", "la Galerie dit le moteur de l'essai gardé"
    page = s.page(f"/tout_en_un/{sj['ident']}?projet=pacte_de_cendre")
    assert "Contrôle automatique de la forme" in page and "essais_3d/essai_1/vues/miniature.png" in page
    assert s.appel("GET", "/api/reglages")["credits"]["usages"]["controle"]["appels"] == 0, "aucun appel payé"


def test_une_forme_refusee_n_a_pas_de_squelette_toute_seule(atelier_neuf):
    """Avec le réglage `boucle_forme_bloque` à « vision » (celui du lot 12, qui n'est plus le réglage par défaut). La
    forme reste ratée avec les deux moteurs : la boucle s'arrête, garde le premier essai (celui du moteur du
    sujet), et le squelette et la finition attendent. Ils partent quand on les demande en toutes lettres."""
    s = atelier_neuf(simulation_vision_locale=True, boucle_forme_bloque="vision").demarrer()
    s.appel("PUT", "/api/reglages", {"controle": "local", "auteur": "jonathan"})
    t = s.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un sanglier, forme simulée ratée"))
    assert t["etat"] == "fini", t.get("message")
    sj = sujet_de(t)
    forme = sj["etapes"]["3d"]
    assert [(e["ok"], e["refuse"], e["note"]) for e in forme["essais"]] == [(False, True, 3)] * 2 and forme["essai_garde"] == 1
    assert forme["refusee"].startswith("forme 3D refusée après 2 essais (pattes arrière fondues")
    assert "texture un peu floue" not in forme["refusee"], "un défaut mineur n'est pas la raison du refus"
    d = os.path.dirname(forme["glb"])
    assert forme["chaine"] == "simulation (spar3d)" and forme["modele"] == "spar3d"
    assert octets(forme["glb"]) == octets(os.path.join(d, "essais_3d", "essai_1", "modele.glb")), "le premier essai a repris sa place"
    assert octets(forme["glb"]) != octets(os.path.join(d, "essais_3d", "essai_2", "modele.glb"))
    assert not {"squelette", "finition"} & set(sj["etapes"]) and {"sons", "icone", "carte"} <= set(sj["etapes"])
    assert sj["attente"] == {"demande": t["id"], "raison": forme["refusee"], "briques": ["squelette", "finition"]}
    alerte, = t["resultat"]["alertes"]
    assert alerte.startswith("forme 3D refusée après 2 essais") and "n'a pas été lancée" in alerte and not t["controle"]["ok"]
    e = element(s, t["resultat"]["cle"])
    assert e["glb"] and e["essais"] == \
        "Image : 1 essai (8/10) · 3D : 2 essais (SPAR3D 3/10, TripoSG + texture projetée 3/10), essai 1 gardé · refusée"
    page = s.page(f"/tout_en_un/{sj['ident']}?projet=pacte_de_cendre")
    assert "Lancer la suite quand même" in page and "forme 3D refusée" in page
    # « Lancer la suite quand même » : le squelette et la finition partent, l'alerte reste sur la demande.
    t2 = s.demander("tout_en_un", **PAGE, reprendre=sj["ident"], etapes=["squelette"])
    assert t2["etat"] == "fini", t2.get("message")
    s2 = sujet_de(t2)
    assert {"squelette", "finition"} <= set(s2["etapes"]) and "attente" not in s2 and s2["etapes"]["3d"]["refusee"]
    alerte = next(a for a in t2["resultat"]["alertes"] if a.startswith("forme 3D refusée"))
    assert "faite quand même, à ta demande" in alerte
    # « Refaire la 3D avec la suite » : la forme est rejugée ; toujours refusée, la suite attend de nouveau et les
    # briques déjà faites ne sont pas refaites sur elle.
    t3 = s.demander("tout_en_un", **PAGE, reprendre=sj["ident"], etapes=["3d"])
    s3 = sujet_de(t3)
    assert t3["etat"] == "fini" and s3["attente"]["briques"] == ["squelette", "finition"] and s3["attente"]["demande"] == t3["id"]
    assert len(s3["versions"]["3d"]) == 1 and "squelette" not in s3.get("versions", {})
    # « Repeindre le dos » garde la forme et son jugement ; la suite suit, c'est jonathan qui l'a demandée.
    t5 = s.demander("tout_en_un", **PAGE, reprendre=sj["ident"], etapes=["3d"], dos_seul=True, dos="toujours")
    assert t5["etat"] == "fini", t5.get("message")
    s5 = sujet_de(t5)
    assert t5["etat"] == "fini" and "attente" not in s5 and s5["etapes"]["3d"]["dos"]["repeint"], t5.get("message")
    assert s5["etapes"]["3d"]["refusee"] == s3["etapes"]["3d"]["refusee"] and len(s5["etapes"]["3d"]["essais"]) == 2
    assert not s5["etapes"]["squelette"].get("perime") and not s5["etapes"]["finition"].get("perime")
    # La boucle coupée pour une demande : un seul essai, quel que soit le résultat.
    t4 = s.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un marcassin, forme simulée ratée"),
                    plan={"boucle": False, "etapes": ["prompt", "image", "3d"]})
    f4 = sujet_de(t4)["etapes"]["3d"]
    assert t4["etat"] == "fini" and len(f4["essais"]) == 1 and f4["refusee"].startswith("forme 3D refusée après 1 essai (")
    assert t4["resultat"]["alertes"] == [f4["refusee"]], "la 3D seule était demandée : l'alerte ne parle pas de la suite"


def test_un_dos_qui_jure_fait_essayer_un_autre_moteur_sans_bloquer(atelier):
    """Réglage par défaut (API simulée, note 8). Un sujet sans histoire : un essai. Un dos qui jure encore après la
    peinture : l'autre moteur est essayé ; il ne fait pas mieux, le premier reprend sa place et la suite est faite."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain des plaines"))
    forme = sujet_de(t)["etapes"]["3d"]
    essai, = forme["essais"]
    assert essai["ok"] and essai["note"] == 8 and essai["controle"].startswith("vision (") and forme["essai_garde"] == 1
    assert not os.path.exists(os.path.join(os.path.dirname(forme["glb"]), "essais_3d", "essai_1", "modele.glb"))
    t = atelier.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain des marais, dos simulé tenace"))
    assert t["etat"] == "fini" and t["resultat"]["alertes"] == ["dos : repeint, mais il jure encore avec l'avant (dos délavé)"]
    sj = sujet_de(t)
    forme = sj["etapes"]["3d"]
    assert [(e["ok"], e["refuse"], e["note"]) for e in forme["essais"]] == [(False, False, 8)] * 2
    assert forme["essai_garde"] == 1 and forme["modele"] == "spar3d" and "refusee" not in forme and "attente" not in sj
    assert forme["dos"]["repeint"] and os.path.isfile(forme["dos"]["avant"]), "le modèle du moteur est revenu avec lui"
    assert {"squelette", "finition"} <= set(sj["etapes"])
    assert element(atelier, t["resultat"]["cle"])["essais"] == \
        "Image : 1 essai (8/10) · 3D : 2 essais (SPAR3D 8/10, TripoSG + texture projetée 8/10), essai 1 gardé"


# Défauts écrits par l'API aux essais du PC du 02/12 (V59 et V68), copiés tels quels avec la marque qu'elle leur
# avait donnée : de bonnes images et de bonnes formes étaient refusées.
RENARD_ESSAI_2 = [
    "[BLOQUANT] Ombre portée bien visible au sol à gauche et sous le renard, alors que le fond doit être blanc uni "
    "sans ombre ni sol.",
    "[MINEUR] Sur le flanc et l'épaule, le pelage forme un motif d'écailles ou de plumes qui jure avec le poil "
    "duveteux du reste du corps.",
    "[MINEUR] Le fond n'est pas tout à fait uni : un léger dégradé gris et bleuté apparaît vers le bas."]
FORME_V68 = {
    "peinture": [
        "[BLOQUANT] Vue dos : texture baveuse et étirée en stries rouges, roses et vertes, sans rapport avec le pelage "
        "net de l'avant ; dos incohérent avec l'avant.",
        "[BLOQUANT] Dos incohérent avec l'avant : la vue dos est bleutée et floue, avec un dos en pointillés, alors "
        "que la référence montre un dos doré moucheté de gris.",
        "[BLOQUANT] Couleurs incohérentes avec la référence : le modèle est rosé et beige pâle partout, alors que la "
        "référence est brun foncé avec des écailles bien marquées."],
    "mineur": [
        "[BLOQUANT] Vue dessus : le corps est une forme ovale écrasée, avec la queue réduite à un moignon relevé et la "
        "tête réduite à un museau étiré ; les proportions sont fausses.",
        "[BLOQUANT] La vue de dessus est illisible : un volume écrasé et fragmenté, qui ne ressemble plus à une "
        "chouette.",
        "[BLOQUANT] Référence : une ombre portée et un sol sont visibles sous l'écureuil, alors que le sujet doit être "
        "seul, sans sol ni ombre.",
        "[BLOQUANT] La référence contient un sol, des cailloux, du sable et une ombre portée au lieu du sujet seul sur "
        "fond uni."],
    "bloquant": [
        "[BLOQUANT] Forme déformée et creuse : le profil montre une tête et un corps déchiquetés, avec des trous et "
        "des morceaux fondus, la queue et l'aile étant mal définies.",
        "[BLOQUANT] Vue profil : la queue se dédouble, avec un filament vert et blanc flou qui part vers l'arrière, et "
        "la texture est étirée sur tout le corps."]}


def test_une_ombre_ne_refuse_plus_une_image_et_la_peinture_ne_refuse_plus_une_forme(atelier_neuf):
    """Essais du PC du 02/12. V59 : un renard bon à l'œil était refusé trois fois pour son ombre portée. V68 : trois
    formes bonnes à l'œil étaient refusées pour leur peinture, pour la vue de dessus ou pour l'image de référence.
    Les mêmes défauts, avec la marque que l'API leur avait donnée, ne refusent plus rien ; un vrai défaut de forme
    reste bloquant. Puis, en simulation : une forme jugée mauvaise par le contrôle fait essayer l'autre moteur et
    porte une alerte, mais la suite est faite (réglage par défaut)."""
    v = {"fait": True, "ok": False, "note": 5, "defauts": RENARD_ESSAI_2}
    bon, _, bloquants, inconnus, mineurs, _ = boucle._verdict(v)
    assert bon and not bloquants and not inconnus and len(mineurs) == 3, "le renard passe à son deuxième essai"
    assert boucle.gravite("[BLOQUANT] ombre portée et décor de forêt derrière le sujet")[0] == "bloquant"
    for attendu, defauts in FORME_V68.items():
        for d in defauts:
            assert boucle.gravite(d, boucle.MOTS_BLOQUANTS_3D, True)[0] == attendu, d
    assert boucle.gravite("[PEINTURE] dos délavé", boucle.MOTS_BLOQUANTS_3D, True)[0] == "peinture"
    assert boucle.gravite("[PEINTURE] dos délavé")[0] == "mineur", "pour une image, cette marque n'existe pas"
    assert boucle.gravite("[MINEUR] texture baveuse", boucle.MOTS_BLOQUANTS_3D, True)[0] == "mineur"
    assert "ombre portée sous le sujet" in boucle.GRAVITE and "[PEINTURE]" in boucle.GRAVITE_3D
    assert "vue de dessus" in boucle.GRAVITE_3D.lower() and "Ne juge pas l'image de référence" in boucle.GRAVITE_3D

    s = atelier_neuf(simulation_vision_locale=True).demarrer()
    s.appel("PUT", "/api/reglages", {"controle": "local", "auteur": "jonathan"})
    # La forme reste jugée mauvaise avec les deux moteurs : rien n'est retenu, tout est dit.
    t = s.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un sanglier, forme simulée ratée"))
    assert t["etat"] == "fini", t.get("message")
    sj = sujet_de(t)
    forme = sj["etapes"]["3d"]
    assert [(e["ok"], e["refuse"], e["mauvaise"], e["note"]) for e in forme["essais"]] == [(False, False, True, 3)] * 2
    assert forme["essai_garde"] == 1 and "refusee" not in forme and "attente" not in sj
    assert forme["a_revoir"].startswith("forme à revoir d'après le contrôle par vision (3/10, 2 essais : pattes arrière")
    assert {"squelette", "finition"} <= set(sj["etapes"]), "la suite est faite"
    assert forme["a_revoir"] in t["resultat"]["alertes"] and not t["controle"]["ok"]
    assert element(s, t["resultat"]["cle"])["essais"].endswith("essai 1 gardé · à revoir")
    # La peinture seule (l'API la marquait bloquante, avec la vue de dessus et la référence) : pas un défaut de forme.
    t = s.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un blaireau, peinture simulée ratée"))
    forme = sujet_de(t)["etapes"]["3d"]
    essai = forme["essais"][0]
    assert t["etat"] == "fini" and not essai["refuse"] and not essai["mauvaise"] and not essai["ok"], essai
    assert len(essai["peinture"]) == 1 and len(essai["mineurs"]) == 2 and len(forme["essais"]) == 2
    assert forme["a_revoir"].startswith("peinture du modèle à revoir") and "refusee" not in forme
    # « Repeindre le dos » : la peinture vient de changer, son ancien jugement ne reste pas sur la brique.
    t2 = s.demander("tout_en_un", **PAGE, reprendre=sujet_de(t)["ident"], etapes=["3d"], dos_seul=True,
                    dos="toujours", suite=False)
    assert t2["etat"] == "fini" and "a_revoir" not in sujet_de(t2)["etapes"]["3d"]



def test_premier_jet_des_series(atelier_neuf):
    """jonathan, 02/12 : « il faut rapidement un premier jet de modèles ». Une demande d'un lot (série) fait par défaut
    un premier jet : image puis UNE 3D (un seul moteur), et rien d'autre (squelette, finition, sons… se font plus tard
    sur le sujet). L'image garde ses 3 essais et une image refusée ne part pas en 3D (jonathan, 02/12 : une image
    refusée est refaite avec une image neuve, jamais passée à la 3D). « premier_jet »: false rend la chaîne complète."""
    s = atelier_neuf(simulation_vision_locale=True).demarrer()
    s.appel("PUT", "/api/reglages", {"controle": "local", "auteur": "jonathan"})
    t = s.demander("tout_en_un", origine="lot",
                   criteres=dict(NAIN, description="un martinet noir, espèce simulée fausse, forme simulée ratée"))
    assert t["etat"] == "fini", t.get("message")
    sj = sujet_de(t)
    assert set(sj["etapes"]) == {"prompt", "image"}, list(sj["etapes"])
    assert len(sj["etapes"]["image"]["essais"]) == 3 and sj["etapes"]["image"].get("refusee"), "3 images, refusée"
    assert sj["attente"]["briques"] == ["3d"], "la 3D attend une image acceptée"
    # Une image acceptée : une seule 3D, faite, sans rien d'autre.
    t = s.demander("tout_en_un", origine="lot", criteres=dict(NAIN, description="un martinet noir, forme simulée ratée"))
    assert t["etat"] == "fini", t.get("message")
    sj = sujet_de(t)
    assert set(sj["etapes"]) == {"prompt", "image", "3d"}, list(sj["etapes"])
    assert len(sj["etapes"]["image"]["essais"]) == 1 and not sj["etapes"]["image"].get("refusee")
    assert os.path.isfile(sj["etapes"]["3d"]["glb"]) and len(sj["etapes"]["3d"]["essais"]) == 1, "une seule 3D, faite"
    # La même demande avec premier_jet: false : la chaîne complète, la boucle refait l'image et retient la 3D.
    t = s.demander("tout_en_un", origine="lot", premier_jet=False, plan={"etapes": ["prompt", "image", "3d", "carte"]},
                   criteres=dict(NAIN, description="un martinet noir, espèce simulée fausse"))
    sj = sujet_de(t)
    assert len(sj["etapes"]["image"]["essais"]) == 3 and "3d" not in sj["etapes"]


def test_jonathan_reprend_une_image_refusee_par_le_controle(atelier_neuf):
    """jonathan, 04/12 : « il faudrait que je puisse voir les images échouées au contrôle : si elle était bonne, je
    reprends celle-là ». Chaque essai reste visible avec la raison de son refus ; celui qu'on choisit devient l'image
    du sujet, et la 3D part de lui sans « quand même »."""
    a = atelier_neuf()
    a.demarrer()
    t = a.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain têtu, cadre simulé tenace"))
    s = sujet_de(t)
    ident = s["ident"]
    etat = a.appel("GET", f"/api/tout_en_un/etapes?projet=pacte_de_cendre&sujet={ident}")
    essais = etat["essais_image"]
    assert [e["essai"] for e in essais] == [1, 2, 3] and not any(e["ok"] for e in essais)
    assert all("cadre ou décor" in e["raison"] for e in essais), "la raison du refus est donnée pour chaque essai"
    assert [e["gardee"] for e in essais] == [True, False, False]
    for e in essais:
        assert a.appel("GET", e["image"], brut=True)[:4] == b"\x89PNG", "chaque essai refusé se regarde"
    # Seul jonathan choisit (la page, ou un script qui transmet son oui) ; un essai inconnu est refusé.
    with pytest.raises(Refus) as x:
        a.appel("POST", "/api/tout_en_un/image", {"projet": "pacte_de_cendre", "sujet": ident, "essai": 3})
    assert "seul jonathan" in x.value.detail
    with pytest.raises(Refus) as x:
        a.clic("/api/tout_en_un/image", {"projet": "pacte_de_cendre", "sujet": ident, "essai": 7})
    assert "n'existe pas" in x.value.detail
    apres = a.clic("/api/tout_en_un/image", {"projet": "pacte_de_cendre", "sujet": ident, "essai": 3})
    assert [e["gardee"] for e in apres["essais_image"]] == [False, False, True] and apres["suivante"] == "3d"
    assert next(e for e in apres["etapes"] if e["etape"] == "image")["raison"] == "", "l'image n'est plus dite refusée"
    img = sujet_de(t)["etapes"]["image"]
    assert img["garde"] == 3 and "refusee" not in img and img["refus_du_controle"].startswith("image de référence refusée")
    assert img["choisie"]["par"] == "jonathan" and img["choisie"]["acceptee_par_le_controle"] is False
    assert octets(img["reference"]) == octets(img["essais"][2]["fichier"]) != octets(img["essais"][0]["fichier"])
    assert "attente" not in sujet_de(t)
    # La suite part de cette image, comme d'une image acceptée.
    t2 = a.demander("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"], suite=False)
    assert t2["etat"] == "fini" and os.path.isfile(sujet_de(t2)["etapes"]["3d"]["glb"]), t2.get("message")
    code, cli, err = a.cli("etapes", ident, "--image", "1", "--projet", "pacte_de_cendre")
    assert code != 0 and "seul jonathan" in (err + str(cli)), "la commande ne choisit pas à la place de jonathan"


def test_les_reessais_restent_rapides_et_l_affinage_en_qualite_max_est_au_choix(atelier_neuf):
    """Décision du 04/12 (11 h 40), qui remplace la règle du 02/12 « réessai en moteur lent » : les réessais après un
    refus gardent le moteur de l'étape (Lightning, environ 3 minutes), avec l'angle changé et le prompt reformulé ;
    le moteur lent reste au choix, par « Affiner en qualité max » sur un essai : même prompt, même graine, un essai
    de plus jugé par le contrôle (critères inchangés), que jonathan garde ou non."""
    a = atelier_neuf()
    a.demarrer()
    t = a.demander("tout_en_un", **PAGE, criteres=dict(NAIN, description="un nain têtu, cadre simulé tenace"))
    s = sujet_de(t)
    ident, img = s["ident"], s["etapes"]["image"]
    assert [e["modele"] for e in img["essais"]] == ["qwen_precis"] * 3, "les réessais ne passent plus au moteur lent"
    assert img["essais"][1]["prompt"].startswith(FOND) and not img["essais"][0]["prompt"].startswith(FOND), \
        "le réessai reformule : la consigne tirée du défaut vient en tête"
    assert len({e["graine"] for e in img["essais"]}) == 3, "chaque essai change de graine"
    assert "extra limbs" in img["essais"][1]["negatif"] and "extra limbs" not in img["essais"][0]["negatif"]
    # Affiner l'essai 2 : une demande dans la file, avec le moteur lent, sans toucher à l'image du sujet.
    with pytest.raises(Refus) as x:
        a.clic("/api/tout_en_un/affiner", {"projet": "pacte_de_cendre", "sujet": ident, "essai": 9})
    assert "n'existe pas" in x.value.detail
    r = a.clic("/api/tout_en_un/affiner", {"projet": "pacte_de_cendre", "sujet": ident, "essai": 2})
    assert r["modele"] == "qwen_normal" and r["essai"] == 2 and r["estimation_s"] > 0
    t2 = a.attendre(r["id"])
    assert t2["etat"] == "fini", t2.get("message")
    assert "qualité max" in t2["titre"] and "Utiliser cette image" in t2["message"]
    img2 = sujet_de(t)["etapes"]["image"]
    assert len(img2["essais"]) == 4 and img2["garde"] == img["garde"], "un essai de plus ; l'image du sujet ne change pas"
    nouveau = img2["essais"][3]
    assert nouveau["essai"] == 4 and nouveau["modele"] == "qwen_normal" and nouveau["affine_depuis"] == 2
    assert nouveau["graine"] == img["essais"][1]["graine"] and nouveau["prompt"] == img["essais"][1]["prompt"]
    assert nouveau["negatif"] == img["essais"][1]["negatif"] and "ok" in nouveau and "note" in nouveau, "jugé"
    etat = a.appel("GET", f"/api/tout_en_un/etapes?projet=pacte_de_cendre&sujet={ident}")
    vu = etat["essais_image"][3]
    assert vu["essai"] == 4 and vu["affine"] and vu["affine_depuis"] == 2 and not vu["gardee"]
    assert a.appel("GET", vu["image"], brut=True)[:4] == b"\x89PNG"
    # Un essai déjà affiné ne se réaffine pas ; jonathan peut le garder comme n'importe quel essai.
    with pytest.raises(Refus) as x:
        a.clic("/api/tout_en_un/affiner", {"projet": "pacte_de_cendre", "sujet": ident, "essai": 4})
    assert "déjà fait avec le moteur le plus fin" in x.value.detail
    apres = a.clic("/api/tout_en_un/image", {"projet": "pacte_de_cendre", "sujet": ident, "essai": 4})
    assert [e["gardee"] for e in apres["essais_image"]] == [False, False, False, True]
    # La commande fait la même chose que le bouton (Claude peut l'utiliser, la demande part dans la file).
    code, cli, err = a.cli("etapes", ident, "--affiner", "1", "--projet", "pacte_de_cendre")
    assert code == 0 and cli["modele"] == "qwen_normal", err
    assert a.attendre(cli["id"])["etat"] == "fini"
    assert len(sujet_de(t)["etapes"]["image"]["essais"]) == 5


def test_le_temps_restant_compte_les_essais_refuses_et_dit_quand_il_est_depasse(monkeypatch):
    """jonathan, 04/12 : la file disait « encore 81 s » depuis plus de dix minutes pendant le troisième essai d'une
    image. Chaque essai refait allonge la durée prévue du temps de l'essai refusé ; au-delà, le travail est dit
    « dépassé » (les pages n'affichent alors plus de chiffre) et le temps écoulé est toujours donné."""
    from noyau import file
    monkeypatch.setattr(file, "_signaler", lambda: None)
    monkeypatch.setattr(file, "sauver", lambda: None)
    monkeypatch.setattr(file.journal, "ecrire", lambda *a, **k: None)
    monkeypatch.setattr(file.outils, "point_de_controle", lambda: None)
    monkeypatch.setattr(file, "durees", lambda: {})
    horloge = [1000.0]
    monkeypatch.setattr(file.time, "time", lambda: horloge[0])
    t = {"id": "essai001", "type": "tout_en_un", "modele": None, "params": {"estimation_s": 540}, "debut": 1000.0}
    reste, ecoule, depasse = file.avancement(t)
    assert (round(reste), round(ecoule), depasse) == (540, 0, False)
    file.progresser(t, "2/8 · Image de référence : essai 1 sur 3", 0.125)
    horloge[0] += 200
    file.progresser(t, "2/8 · Image de référence : essai 2 sur 3 (essai 1 refusé : pose repliée)", 0.125)
    assert t["rallonge_s"] == 200 and t["essais_refuses"] == 1
    file.progresser(t, "2/8 · Image de référence : essai 2 sur 3 (essai 1 refusé : pose repliée)", 0.125)
    assert t["rallonge_s"] == 200, "la même annonce ne compte pas deux fois"
    horloge[0] += 250
    file.progresser(t, "2/8 · Image de référence : essai 3 sur 3 (essai 2 refusé : deux sujets)", 0.125)
    assert t["rallonge_s"] == 450 and t["essais_refuses"] == 2
    reste, ecoule, depasse = file.avancement(t)
    assert (round(reste), round(ecoule), depasse) == (540, 450, False), "les deux essais refaits ne mangent pas la suite"
    file.progresser(t, "3/8 · Modèle 3D texturé : essai 1 sur 2 (SPAR3D)", 0.25)
    assert t["rallonge_s"] == 450, "le premier essai d'une autre étape n'allonge rien"
    horloge[0] += 2000
    reste, ecoule, depasse = file.avancement(t)
    assert depasse and round(ecoule) == 2450 and reste > 0


def test_la_taille_d_un_sujet_commence_se_change_et_le_squelette_suit(atelier_neuf):
    """04/12 : la rainette de jonathan, restée en « moyen », allait recevoir le squelette du loup et une hauteur
    de 1 m. La taille se change sur un sujet commencé : la hauteur et le squelette suivent, et le squelette reste
    un quadrupède (choix ferme de jonathan pour la rainette)."""
    a = atelier_neuf()
    a.demarrer()
    t = a.demander("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "squelette"]},
                   criteres=dict(NAIN, description="une rainette verte en plein saut"))
    assert t["etat"] == "fini", t.get("message")
    ident = sujet_de(t)["ident"]
    avant = a.appel("GET", f"/api/tout_en_un/etapes?projet=pacte_de_cendre&sujet={ident}")
    assert (avant["taille"], avant["squelette"], avant["hauteur"]) == ("moyen", "wolf", 1.0)
    with pytest.raises(Refus) as x:
        a.appel("POST", "/api/tout_en_un/taille", {"projet": "pacte_de_cendre", "sujet": ident, "taille": "minuscule"})
    assert "taille inconnue" in x.value.detail
    apres = a.appel("POST", "/api/tout_en_un/taille", {"projet": "pacte_de_cendre", "sujet": ident, "taille": "petit"})
    assert (apres["taille"], apres["squelette"], apres["hauteur"]) == ("petit", "fox", 0.4)
    plan = sujet_de(t)["plan"]
    assert plan["criteres"]["taille"] == "petit" and plan["hauteur"] == 0.4 and plan["squelette"] == "fox"
    assert plan["criteres"]["mouvement"] == "quadrupede", "la famille du squelette ne change pas"
    sq = next(e for e in apres["etapes"] if e["etape"] == "squelette")
    assert sq["etat"] == "à refaire" and "changement de taille" in sq["raison"], "le squelette du loup est à refaire"
    # La même taille une seconde fois ne marque rien de plus ; la commande fait la même chose que le bouton.
    encore = a.appel("POST", "/api/tout_en_un/taille", {"projet": "pacte_de_cendre", "sujet": ident, "taille": "petit"})
    assert encore["squelette"] == "fox"
    t2 = a.demander("tout_en_un", **PAGE, reprendre=ident, etapes=["squelette"], suite=False)
    assert t2["etat"] == "fini", t2.get("message")
    fait = next(e for e in a.appel("GET", f"/api/tout_en_un/etapes?projet=pacte_de_cendre&sujet={ident}")["etapes"]
                if e["etape"] == "squelette")
    assert fait["etat"] == "faite"


def test_le_moteur_se_choisit_a_chaque_etape_et_z_image_fait_aussi_les_sujets(atelier_neuf):
    """jonathan, 04/12 : « on doit pouvoir changer de modèle à toutes les étapes et il faut qu'on puisse générer même
    sur Z-Image ». Chaque étape dit son moteur ; une reprise le change ; un moteur inconnu ou d'un autre genre est
    refusé avant la file."""
    a = atelier_neuf()
    a.demarrer()
    t = a.demander("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image"]}, plan_modifie={"modele_image": "zimage"},
                   criteres=dict(NAIN, description="un loup gris des cendres"))
    assert t["etat"] == "fini", t.get("message")
    ident = sujet_de(t)["ident"]
    assert sujet_de(t)["plan"]["modele_image"] == "zimage", "Z-Image n'est plus réservé aux icônes"
    etapes = {e["etape"]: e for e in a.appel("GET", f"/api/tout_en_un/etapes?projet=pacte_de_cendre&sujet={ident}")["etapes"]}
    assert etapes["image"]["moteur"] == "zimage" and etapes["image"]["genre"] == "image"
    assert etapes["3d"]["genre"] == "modele3d" and etapes["3d"]["moteur"], "l'étape 3D dit son moteur"
    assert {e for e, x in etapes.items() if x.get("genre")} == {"image", "3d", "squelette", "sons", "icone"}
    assert "genre" not in etapes["finition"] and "genre" not in etapes["carte"]
    for mauvais, mot in (("inconnu_xyz", ""), ("zimage", "sert aux travaux")):
        with pytest.raises(Refus) as x:
            a.demander("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"], suite=False,
                       plan_modifie={"modele_3d": mauvais})
        assert mot in x.value.detail
    autre = next(k for k, m in a.appel("GET", "/api/modeles?type=modele3d").items()
                 if m["etat"] == "utilisable" and k != etapes["3d"]["moteur"])
    t2 = a.demander("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"], suite=False, plan_modifie={"modele_3d": autre})
    assert t2["etat"] == "fini", t2.get("message")
    apres = {e["etape"]: e for e in a.appel("GET", f"/api/tout_en_un/etapes?projet=pacte_de_cendre&sujet={ident}")["etapes"]}
    assert apres["3d"]["moteur"] == autre and apres["3d"]["etat"] == "faite"
