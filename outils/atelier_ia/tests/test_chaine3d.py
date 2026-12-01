"""La chaîne 3D d'un sujet (SUIVI P-121), en simulation : ce que chaque brique lit et écrit.

Les parties (yeux, sabots) ne se perdent plus au squelette ni à la finition ; le sens tête / queue du squelette vient
de l'image de référence, sinon la demande le signale ; un demi-tour se demande ; un squelette ne s'écrit jamais sur
le modèle qu'il lit (cas du blaireau de jonathan, 01/12 : 32 animations de deux squelettes dans le même fichier).
Les scripts Blender eux-mêmes sont essayés dans test_blender.py, avec le vrai Blender."""
import json
import os

import pytest

from conftest import ATELIER
from noyau import controle, simulation

PAGE = {"origine": "page"}
BELIER = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen", "description": "un bélier des cendres"}
ETAPES = ["prompt", "image", "3d", "parties", "squelette", "finition", "carte"]


def sujet_de(t):
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        return json.load(f)


def octets(chemin):
    with open(chemin, "rb") as f:
        return f.read()


def materiaux(glb):
    return [m.get("name") for m in controle.lire_glb(glb).get("materials", [])]


def element(atelier, ident):
    return next(e for e in atelier.appel("GET", "/api/galerie?type=tout-en-un") if e["cle"] == "3d:" + ident)


# ------------------------------------------------------------------ les parties vont jusqu'au bout
def test_les_parties_sont_gardees_par_le_squelette_et_la_finition(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, criteres=BELIER, plan={"etapes": ETAPES})
    et = sujet_de(t)["etapes"]
    assert materiaux(et["parties"]["glb"]) == ["corps", "yeux", "sabots"]
    assert et["squelette"]["source"] == "parties", "le squelette est posé sur le modèle découpé, pas sur la forme brute"
    assert et["squelette"]["materiaux"] == ["corps", "yeux", "sabots"]
    assert materiaux(et["squelette"]["glb"]) == ["corps", "yeux", "sabots"], "chaque partie garde son matériau"
    assert et["finition"]["source"] == "squelette" and et["finition"]["hd"] == et["squelette"]["glb"]
    assert materiaux(et["finition"]["glb"]) == ["corps", "yeux", "sabots"]
    m = controle.modele(t["resultat"]["glb"], anime=True)
    assert t["resultat"]["glb"] == et["finition"]["glb"] and m["ok"] and m["mesures"]["materiaux"] == 3
    # Le sens tête / queue vient de l'image de référence du sujet : rien à signaler.
    assert et["squelette"]["sens"]["verifie"] and et["squelette"]["sens"]["origine"] == "image"
    assert et["squelette"]["alertes"] == [] and t["resultat"]["alertes"] == []


def test_sans_squelette_la_finition_part_du_modele_decoupe(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "parties", "finition", "carte"]},
                        criteres={"nature": "objet", "mouvement": "immobile", "description": "une statue de hibou"})
    et = sujet_de(t)["etapes"]
    assert "squelette" not in et and et["finition"]["source"] == "parties"
    assert materiaux(et["finition"]["glb"]) == materiaux(et["parties"]["glb"]) and len(materiaux(et["finition"]["glb"])) > 1


def test_redecouper_perime_le_squelette_et_la_finition(atelier):
    """Les parties refaites seules : le squelette et la finition étaient bâtis sur l'ancienne découpe. La Galerie
    montre le modèle découpé (à jour) plutôt que l'ancien modèle animé ; « avec la suite » refait tout."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un mouflon"), plan={"etapes": ETAPES})
    ident = sujet_de(t)["ident"]
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["parties"], suite=False)
    et = sujet_de(t2)["etapes"]
    assert "« Parties (" in et["squelette"]["perime"] and "à refaire" in et["finition"]["perime"]
    assert t2["resultat"]["glb"] == et["parties"]["glb"] and not element(atelier, ident)["anime"]
    t3 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["parties"])
    et = sujet_de(t3)["etapes"]
    assert not et["squelette"].get("perime") and not et["finition"].get("perime")
    assert et["squelette"]["source"] == "parties" and t3["resultat"]["glb"] == et["finition"]["glb"]
    assert element(atelier, ident)["anime"] and len(sujet_de(t3)["versions"]["squelette"]) == 1
    # Sans découpe (jamais demandée), le squelette part de la forme, comme avant.
    t4 = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un chamois"))
    assert sujet_de(t4)["etapes"]["squelette"]["source"] == "3d"


# ------------------------------------------------------------------ sens du squelette
def test_demi_tour_du_squelette(atelier):
    """« Il marche à reculons : retourner » : le squelette est reposé avec un demi-tour, la finition suit, et le
    demi-tour est oublié quand la forme 3D est refaite (il valait pour l'ancienne)."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un bouquetin"))
    ident = sujet_de(t)["ident"]
    assert sujet_de(t)["etapes"]["squelette"]["sens"]["retourne"] is False
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["squelette"], plan_modifie={"retourner": True})
    s = sujet_de(t2)
    assert s["plan"]["retourner"] is True and s["etapes"]["squelette"]["sens"]["retourne"] is True
    assert not s["etapes"]["finition"].get("perime"), "la finition est refaite avec le squelette retourné"
    assert len(s["versions"]["squelette"]) == 1, "l'ancien squelette est gardé dans les versions"
    t3 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"])
    s = sujet_de(t3)
    assert "retourner" not in s["plan"] and s["etapes"]["squelette"]["sens"]["retourne"] is False
    page = atelier.page(f"/tout_en_un/{ident}?projet=pacte_de_cendre")
    assert "Il marche à reculons : retourner" in page and "retourner: ${!D.plan.retourner}" in page


def test_squelette_seul_sens_non_verifie_signale(atelier, tmp_path):
    """Un .glb venu d'ailleurs, sans image de référence : le sens tête / queue n'est que supposé, la demande le dit
    (elle reste « fini » : c'est à regarder, pas un échec). Avec le sens donné, plus d'alerte."""
    glb = simulation.ecrire_glb(str(tmp_path / "ailleurs.glb"))
    t = atelier.demander("squelette", **PAGE, params={"glb": glb, "squelette": "wolf"})
    assert t["etat"] == "fini" and not t["controle"]["ok"]
    assert any("sens tête / queue non vérifié" in a for a in t["controle"]["alertes"]), t["controle"]["alertes"]
    assert t["resultat"]["rig"]["sens"] == {"source": "supposition", "verifie": False, "retourne": False}
    t = atelier.reussir("squelette", **PAGE, params={"glb": glb, "squelette": "wolf", "lacet": 90, "retourner": True})
    assert t["resultat"]["rig"]["sens"] == {"source": "lacet", "lacet": 90.0, "verifie": True, "retourne": True}
    assert t["resultat"]["alertes"] == []
    # Un modèle fait par l'Atelier a son image de référence à côté de lui : son sens est connu.
    statique = atelier.reussir("modele3d", **PAGE, params={"description": "un lynx", "finition": False})
    t = atelier.reussir("squelette", **PAGE, params={"glb": statique["resultat"]["glb"], "squelette": "fox"})
    assert t["resultat"]["rig"]["sens"]["verifie"]


# ------------------------------------------------------------------ sujet bâti sur un modèle déjà animé
def test_nouveau_squelette_sur_un_modele_deja_anime(atelier):
    """Le cas du blaireau : « Tout-en-un depuis » un modèle animé, puis un autre squelette. Le modèle d'origine
    (copié sous le nom modele_anime.glb) n'est plus écrasé par le squelette qui le lit."""
    anime = atelier.reussir("modele3d", **PAGE, params={"description": "un blaireau", "squelette": "wolf",
                                                        "categorie": "creature"})
    r = atelier.appel("POST", "/api/tout_en_un/depuis", {
        "cle": anime["resultat"]["cle"], "etapes": ["squelette", "finition"],
        "criteres": {"nature": "animal", "mouvement": "quadrupede", "taille": "petit", "description": "blaireau"}})
    t = atelier.attendre(r["id"])
    assert t["etat"] == "fini", t.get("message")
    s = sujet_de(t)
    origine, rig = s["etapes"]["3d"]["glb"], s["etapes"]["squelette"]["glb"]
    assert os.path.basename(origine) == "modele_anime.glb" and s["plan"]["squelette"] == "fox"
    assert os.path.basename(rig) == "modele_squelette.glb" and rig != origine
    assert octets(origine) == octets(s["versions"]["squelette"][0]["glb"]), "le modèle d'origine est resté tel quel"
    assert "rig fox" in json.dumps(controle.lire_glb(rig).get("extras")), "le nouveau squelette est dans SON fichier"
    assert s["etapes"]["finition"]["hd"] == rig and controle.modele(t["resultat"]["glb"], anime=True)["ok"]


def test_decouper_un_modele_deja_anime_garde_le_modele_d_origine(atelier):
    """Relecture croisée du lot 3 : sur un sujet bâti sur un modèle déjà animé, « Découper en parties et refaire la
    suite » pose le squelette depuis le modèle découpé. Il ne s'écrit pas pour autant sur le modèle d'origine du
    sujet (modele_anime.glb, le fichier de la brique « 3D ») : avant, il le remplaçait, et le sujet n'avait plus
    de modèle du tout si le squelette échouait."""
    anime = atelier.reussir("modele3d", **PAGE, params={"description": "un raton", "squelette": "wolf",
                                                        "categorie": "creature"})
    r = atelier.appel("POST", "/api/tout_en_un/depuis", {
        "cle": anime["resultat"]["cle"], "etapes": ["squelette", "finition"],
        "criteres": {"nature": "animal", "mouvement": "quadrupede", "taille": "petit", "description": "raton"}})
    t = atelier.attendre(r["id"])
    assert t["etat"] == "fini", t.get("message")
    s = sujet_de(t)
    origine, avant = s["etapes"]["3d"]["glb"], octets(s["etapes"]["3d"]["glb"])
    assert os.path.basename(origine) == "modele_anime.glb"
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["parties"])
    et = sujet_de(t2)["etapes"]
    assert et["squelette"]["source"] == "parties" and et["3d"]["glb"] == origine
    assert os.path.basename(et["squelette"]["glb"]) == "modele_squelette.glb"
    assert octets(origine) == avant, "le modèle d'origine du sujet n'est pas remplacé par le nouveau squelette"
    assert et["finition"]["hd"] == et["squelette"]["glb"] and t2["resultat"]["glb"] == et["finition"]["glb"]


def test_le_tout_en_un_remonte_ses_alertes_et_donne_le_sens_a_la_finition(atelier):
    """Les alertes des briques arrivent jusqu'à la demande (c'est elle que la Galerie et Claude lisent), et la
    finition d'un sujet SANS squelette reçoit le sens du modèle (pour garder les détails de la tête)."""
    t = atelier.reussir("tout_en_un", **PAGE, criteres=dict(BELIER, description="un isard"), plan={"etapes": ETAPES})
    s = sujet_de(t)
    assert s["etapes"]["finition"]["lacet"] is None, "modèle animé : ses os de tête suffisent, pas de lacet"
    # L'image de référence disparaît : le sens tête / queue n'est plus que supposé, et la demande le dit.
    os.remove(s["etapes"]["image"]["reference"])
    t2 = atelier.demander("tout_en_un", **PAGE, reprendre=s["ident"], etapes=["squelette"])
    assert t2["etat"] == "fini", t2.get("message")
    assert any("sens tête / queue non vérifié" in a for a in t2["resultat"]["alertes"]), t2["resultat"]["alertes"]
    assert any("sens tête / queue non vérifié" in a for a in t2["controle"]["alertes"]) and not t2["controle"]["ok"]
    statue = atelier.reussir("tout_en_un", **PAGE, plan={"etapes": ["prompt", "image", "3d", "finition", "carte"]},
                             criteres={"nature": "objet", "mouvement": "immobile", "description": "une statue d'ours"})
    assert sujet_de(statue)["etapes"]["finition"]["lacet"] == 0.0, "le sens lu sur l'image part à la finition"


# ------------------------------------------------------------------ en direct (sans serveur) : ce qui part à Blender
@pytest.fixture
def blender_note(monkeypatch, tmp_path):
    """modele3d hors simulation, avec un faux `lancer` qui note la commande et répond comme les scripts."""
    from noyau.config import C
    from travaux import modele3d
    os.makedirs(C["rig"], exist_ok=True)
    simulation.ecrire_glb(os.path.join(C["rig"], "fox_copie.glb"), os_=1)
    etat = {"commandes": [], "sortie": "RIG OK {}", "ecrire": True}

    def lancer(cmd, delai=3600, **_):
        etat["commandes"].append([str(c) for c in cmd])
        args = [str(c) for c in cmd[cmd.index("--") + 1:]]
        if etat["ecrire"]:
            if "rigger.py" in " ".join(map(str, cmd)):
                simulation.ecrire_glb(args[2], os_=1)
                with open(args[args.index("--rapport") + 1], "w", encoding="utf-8") as f:
                    json.dump({"sens": {"source": "lacet" if "--lacet" in args else "supposition",
                                        "verifie": "--lacet" in args, "retourne": "--retourner" in args},
                               "etirement": 1.9}, f)
            elif "finition_jeu.py" in " ".join(map(str, cmd)):
                simulation.ecrire_glb(args[1])
                with open(args[2], "w", encoding="utf-8") as f:
                    json.dump({"avant": {"triangles": 24}, "apres": {"triangles": 12}}, f)
        return etat["sortie"]
    monkeypatch.setattr(simulation, "active", lambda: False)
    monkeypatch.setattr(modele3d, "lancer", lancer)
    return modele3d, etat, tmp_path


def test_la_commande_du_squelette(blender_note):
    modele3d, etat, d = blender_note
    from noyau.config import C
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    rapport = modele3d.riguer(glb, "fox", sortie, lacet=-37.5, retourner=True)
    cmd, = etat["commandes"]
    assert cmd[:6] == [C["blender"], "-b", "--factory-startup", "--python-exit-code", "1", "-P"]
    assert cmd[6] == os.path.join(ATELIER, "externes", "rig", "rigger.py"), "le script de l'Atelier, mis à jour avec lui"
    assert os.path.isfile(cmd[6]) and cmd[7] == "--"
    assert cmd[8:15] == [os.path.join(C["rig"], "fox_copie.glb"), glb, sortie, "0", "auto", "1", "longue"]
    assert cmd[15:] == ["--rapport", str(d / "modele_anime_rig.json"), "--lacet", "-37.5", "--retourner"]
    assert rapport["sens"] == {"source": "lacet", "verifie": True, "retourne": True}
    assert modele3d.alertes_rig(rapport) == [
        "squelette : modèle étiré en longueur (× 1.90) pour tenir sur ce squelette : essaie un squelette d'une autre taille"]
    # Sans lacet : ni --lacet ni --retourner, et le rapport fait naître l'alerte « sens non vérifié ».
    rapport = modele3d.riguer(glb, "fox", sortie)
    assert "--lacet" not in etat["commandes"][-1] and "--retourner" not in etat["commandes"][-1]
    assert "sens tête / queue non vérifié" in modele3d.alertes_rig(rapport)[0]


def test_un_squelette_rate_ne_laisse_pas_de_faux_resultat(blender_note):
    modele3d, etat, d = blender_note
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    # Le script s'arrête en erreur APRÈS avoir écrit un fichier (ou un vieux fichier traîne) : pas de « RIG OK ».
    etat["sortie"] = "Blender 5.3\nERREUR RIG : 12 sommets sans poids sur 300\nBlender quit"
    with pytest.raises(RuntimeError) as e:
        modele3d.riguer(glb, "fox", sortie)
    assert str(e.value) == "squelette : 12 sommets sans poids sur 300" and not os.path.exists(sortie)
    etat.update(sortie="RIG OK {}", ecrire=False)
    simulation.ecrire_glb(sortie)  # résultat d'un essai précédent
    with pytest.raises(RuntimeError):
        modele3d.riguer(glb, "fox", sortie)
    assert not os.path.exists(sortie), "le fichier d'un essai précédent ne passe pas pour le nouveau squelette"
    with pytest.raises(RuntimeError) as e:
        modele3d.riguer(glb, "licorne", sortie)
    assert "squelette « licorne » introuvable sur ce PC" in str(e.value) and "licorne_copie.glb" in str(e.value)
    with pytest.raises(ValueError) as e:
        modele3d.riguer(glb, "fox", glb)
    assert "écrasé par son propre rig" in str(e.value) and os.path.exists(glb)


def test_un_squelette_introuvable_garde_l_ancien_resultat(blender_note):
    """Le squelette demandé n'est pas sur ce PC : l'erreur arrive AVANT d'effacer quoi que ce soit, le squelette
    posé à l'essai précédent reste là."""
    modele3d, etat, d = blender_note
    glb, sortie = simulation.ecrire_glb(str(d / "modele.glb")), str(d / "modele_anime.glb")
    modele3d.riguer(glb, "fox", sortie)
    avant, rapport = octets(sortie), octets(str(d / "modele_anime_rig.json"))
    with pytest.raises(RuntimeError) as e:
        modele3d.riguer(glb, "licorne", sortie)
    assert "introuvable sur ce PC" in str(e.value) and len(etat["commandes"]) == 1, "Blender n'est même pas lancé"
    assert octets(sortie) == avant and octets(str(d / "modele_anime_rig.json")) == rapport


def test_le_sens_deja_connu_n_est_pas_recalcule_sans_image(blender_note, monkeypatch):
    """Une demande de squelette sur un modèle de la Galerie, sans image : le sens lu autrefois sur l'image de
    référence est gardé. Avant, il était recalculé à l'aveugle : orientations.py effaçait l'entrée et la remplaçait
    par le lacet 0 « par défaut », le squelette était posé au jugé et la Galerie perdait le bon sens du modèle."""
    modele3d, _, d = blender_note
    from noyau.config import C
    from noyau.stockage import ecrire_json
    glb, image = simulation.ecrire_glb(str(d / "galerie.glb")), str(d / "reference.png")
    fichier, appels = os.path.join(C["nuit"], "orientations.json"), []
    ancien = octets(fichier) if os.path.exists(fichier) else None
    monkeypatch.setattr(modele3d, "orienter", lambda f, i="": appels.append((f, i)))
    try:
        os.makedirs(C["nuit"], exist_ok=True)
        ecrire_json(fichier, {glb: {"lacet": 90.0, "source": "image"}})
        assert modele3d.lacet_connu(glb, "") == (90.0, "image") and appels == []
        assert modele3d.lacet_connu(glb, str(d / "absente.png")) == (90.0, "image") and appels == []
        # Avec une image qui existe, il est recalculé (elle a pu changer) ; sans rien de connu, il est calculé.
        with open(image, "wb") as f:
            f.write(b"png")
        modele3d.lacet_connu(glb, image)
        assert appels == [(glb, image)]
        ecrire_json(fichier, {})
        assert modele3d.lacet_connu(glb, "") == (None, "") and appels[-1] == (glb, "")
        # Un lacet 0 « par défaut » ou déduit d'un ancien squelette ne compte pas comme un sens connu.
        ecrire_json(fichier, {glb: {"lacet": 0.0, "source": "défaut"}})
        assert modele3d.lacet_connu(glb, "") == (None, "")
        # Le modèle a été remplacé après le calcul : le sens connu était celui de l'ancien, il est recalculé.
        ecrire_json(fichier, {glb: {"lacet": 90.0, "source": "image"}})
        plus_tard = os.path.getmtime(fichier) + 5
        os.utime(glb, (plus_tard, plus_tard))
        del appels[:]
        modele3d.lacet_connu(glb, "")
        assert appels == [(glb, "")]
    finally:
        if ancien is None:
            os.remove(fichier)
        else:
            with open(fichier, "wb") as f:
                f.write(ancien)


def test_la_commande_de_la_finition_et_des_alertes(blender_note):
    modele3d, etat, d = blender_note
    glb = simulation.ecrire_glb(str(d / "modele.glb"))
    etat["sortie"] = "FINITION OK {}"
    sortie, rapport = modele3d.finir(glb, "creature", "3", lacet=90.0)
    cmd = etat["commandes"][-1]
    assert cmd[6] == os.path.join(ATELIER, "finition", "finition_jeu.py")
    assert cmd[8:] == [glb, sortie, str(d / "modele_jeu_rapport.json"), "creature", "--etage", "3", "--lacet", "90.0"]
    assert rapport["apres"]["triangles"] == 12
    sortie, _ = modele3d.finir(glb, "decor")
    assert "--lacet" not in etat["commandes"][-1] and "--etage" not in etat["commandes"][-1]
    etat["sortie"] = "Traceback (most recent call last):\nValueError: texture absente"
    with pytest.raises(RuntimeError) as e:
        modele3d.finir(glb, "creature")
    assert "texture absente" in str(e.value) and not os.path.exists(sortie)
    # Les alertes du rapport du squelette.
    assert modele3d.alertes_rig({}) == [] and modele3d.alertes_rig({"sens": {"verifie": True}, "etirement": 1.2}) == []
    assert "tassé en longueur (× 0.50)" in modele3d.alertes_rig({"etirement": 0.5})[0]
    assert "poids automatiques en échec" in modele3d.alertes_rig({"poids": {"methode": "automatique + transfert (repli)"}})[0]
    assert modele3d.alertes_rig({"poids": {"methode": "automatique + voisins"}}) == [], "quelques sommets complétés : normal"


# ---------------------------------------------------------------- contrôle des trous (sans Blender)
def _glb(fichier, points, triangles):
    """Un .glb minimal : une liste de points et de triangles, rien d'autre."""
    import struct
    pos = b"".join(struct.pack("<3f", *p) for p in points)
    ind = struct.pack(f"<{len(triangles) * 3}H", *[i for t in triangles for i in t])
    ind += b"\0" * (-len(ind) % 4)
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
         "nodes": [{"mesh": 0, "scale": [2, 2, 2]}],
         "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]}],
         "buffers": [{"byteLength": len(pos) + len(ind)}],
         "bufferViews": [{"buffer": 0, "byteOffset": 0, "byteLength": len(pos)},
                         {"buffer": 0, "byteOffset": len(pos), "byteLength": len(triangles) * 6}],
         "accessors": [{"bufferView": 0, "componentType": 5126, "count": len(points), "type": "VEC3"},
                       {"bufferView": 1, "componentType": 5123, "count": len(triangles) * 3, "type": "SCALAR"}]}
    texte = json.dumps(g).encode()
    texte += b" " * (-len(texte) % 4)
    with open(fichier, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(pos) + len(ind)))
        f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte)
        f.write(struct.pack("<II", len(pos) + len(ind), 0x004E4942) + pos + ind)
    return str(fichier)


def _cube_coupe(sans=()):
    """Un cube dont chaque face a ses propres sommets (comme un .glb coupé aux coutures de texture)."""
    points, triangles = [], []
    for axe in range(3):
        for cote in (0.0, 1.0):
            if (axe, cote) in sans:
                continue
            u, v = [k for k in range(3) if k != axe]
            coins = []
            for a, b in ((0, 0), (1, 0), (1, 1), (0, 1)):
                p = [0.0, 0.0, 0.0]
                p[axe], p[u], p[v] = cote, a, b
                coins.append(p)
            n = len(points)
            points += coins
            triangles += [(n, n + 1, n + 2), (n, n + 2, n + 3)]
    return points, triangles


def test_le_controle_compte_les_trous_pas_les_coutures(tmp_path):
    """Chaque résultat 3D est contrôlé : un modèle déchiré est signalé, des sommets doublés aux coutures non."""
    ferme = _glb(tmp_path / "ferme.glb", *_cube_coupe())
    assert controle.trous(ferme) == {"bords_ouverts": 0, "bords_longueur": 0.0}
    r = controle.resultat("modele3d", {"glb": ferme})
    assert r["ok"] and r["details"]["modele"]["mesures"]["bords_ouverts"] == 0
    # Une face en moins : un trou carré, 4 arêtes de la taille du modèle.
    ouvert = _glb(tmp_path / "ouvert.glb", *_cube_coupe(sans={(2, 1.0)}))
    assert controle.trous(ouvert) == {"bords_ouverts": 4, "bords_longueur": 4.0}
    r = controle.resultat("modele3d", {"glb": ouvert})
    troue = [a for a in r["alertes"] if "troué" in a]  # (ce cube de 10 triangles est aussi dit « presque vide »)
    assert not r["ok"] and len(troue) == 1 and troue[0].startswith("modele : modèle troué : 4 bords ouverts")
    # Un petit trou (un triangle retiré sur une face finement découpée) ne déclenche pas l'alerte.
    points, triangles = _cube_coupe()
    points += [[0.5, 0.5, 1.0], [0.52, 0.5, 1.0], [0.5, 0.52, 1.0]]
    petit = _glb(tmp_path / "petit.glb", points, triangles + [(24, 25, 26)])
    t = controle.trous(petit)
    assert t["bords_ouverts"] == 3 and t["bords_longueur"] < 0.1
    assert controle.resultat("modele3d", {"glb": petit})["ok"]
    # Un fichier illisible ou sans géométrie lisible : pas de mesure, pas de plantage.
    (tmp_path / "faux.glb").write_bytes(b"glTF" + b"\0" * 40)
    assert "bords_ouverts" not in controle.resultat("modele3d", {"glb": str(tmp_path / "faux.glb")})["details"]["modele"]["mesures"]
    assert controle.resultat("modele3d", {"glb": simulation.ecrire_glb(str(tmp_path / "simu.glb"), parties=("yeux",))})["ok"]
