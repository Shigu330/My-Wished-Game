"""Tests « en direct » du noyau : écritures sûres, contrôle automatique des résultats, faux moteurs."""
import json
import os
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
