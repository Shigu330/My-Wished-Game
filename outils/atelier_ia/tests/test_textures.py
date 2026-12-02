"""Textures de sol (02/12) : mesures sans IA (netteté, contraste), raccord par retouche (la croix du milieu est
redessinée au lieu d'être fondue) et boucle « contrôler, refaire » des textures.

Vu sur le PC le 02/12 : les textures Z-Image étaient floues et ternes, celles de Qwen en vue isométrique avec des objets
posés, et le fondu des raccords laissait une croix floue au milieu de chaque texture."""
import os

import numpy as np
from PIL import Image, ImageFilter

from noyau import controle, simulation
from travaux import boucle, image


def bruit(chemin, flou=0.0, contraste=1.0, graine=1):
    """Une texture de test : des taches de couleur nettes (ou floutées, ou ternes)."""
    r = np.random.default_rng(graine)
    a = r.integers(0, 256, (64, 64, 3)).astype(np.uint8)
    im = Image.fromarray(a).resize((1024, 1024), Image.NEAREST)
    if flou:
        im = im.filter(ImageFilter.GaussianBlur(flou))
    if contraste != 1.0:
        x = np.asarray(im, np.float32)
        im = Image.fromarray(np.clip(128 + (x - 128) * contraste, 0, 255).astype(np.uint8))
    im.save(chemin)
    return str(chemin)


def test_mesures_d_une_texture(tmp_path):
    nette = controle.texture(bruit(tmp_path / "nette.png"))
    assert nette["ok"] and nette["mesures"]["nettete"] >= controle.TEXTURE_NETTETE_MIN, nette
    floue = controle.texture(bruit(tmp_path / "floue.png", flou=12))
    assert not floue["ok"] and "floue" in floue["alertes"][0], floue
    terne = controle.texture(bruit(tmp_path / "terne.png", contraste=0.15))
    assert not terne["ok"] and any("terne" in a for a in terne["alertes"]), terne
    assert not controle.texture(str(tmp_path / "absente.png"))["ok"]


def test_le_controle_d_un_sol_dit_si_la_texture_est_floue(tmp_path):
    f = bruit(tmp_path / "floue.png", flou=12)
    r = controle.resultat("sol", {"texture": f})
    assert not r["ok"] and any("floue" in a for a in r["alertes"]), r
    assert "nettete" in r["details"]["texture"]["mesures"]


def test_masque_en_croix():
    doux, net = image.masque_croix(1024)
    assert doux[512, 0] == 1 and doux[0, 512] == 1 and doux[512, 512] == 1, "la croix passe par le milieu"
    assert doux[0, 0] == 0 and doux[200, 200] == 0, "les coins et le reste ne sont pas refaits"
    n = np.asarray(net)
    assert set(np.unique(n)) == {0, 255} and (n > 0).sum() >= (doux > 0).sum()


def test_raccord_par_retouche(tmp_path):
    """Les bords de la texture continuent le bord opposé (ancien milieu de l'image), la croix vient du modèle."""
    src = bruit(tmp_path / "brut.png")
    vus = []

    def refaire(img, masque):
        vus.append((img.size, masque.size))
        return Image.new("RGB", img.size, (255, 0, 0))  # le « modèle » peint la croix en rouge
    image.raccorder(src, str(tmp_path / "t.png"), refaire)
    assert vus == [((1024, 1024), (1024, 1024))]
    with Image.open(tmp_path / "t.png") as im:
        a = np.asarray(im.convert("RGB"), np.int32)
    assert tuple(a[512, 512]) == (255, 0, 0) and tuple(a[5, 512]) == (255, 0, 0), "la croix est celle du modèle"
    b = np.asarray(Image.open(src).convert("RGB"), np.int32)
    assert (a[0, 0] == b[512, 512]).all(), "hors de la croix, l'image d'origine décalée d'une demi-largeur"
    assert np.abs(a[:300, 0] - a[:300, -1]).mean() < np.abs(a[:300, 0] - a[:300, 300]).mean(), \
        "le bord droit continue le bord gauche"
    for suffixe in ("_normale.png", "_3x3.png"):
        assert os.path.isfile(str(tmp_path / ("t" + suffixe)))


def test_boucle_des_textures(tmp_path, monkeypatch):
    """Une texture floue est refaite avec une autre graine et une consigne de netteté ; la meilleure est gardée et
    tous les essais restent dans le sous-dossier « essais » (pas dans la liste des textures de la Galerie)."""
    monkeypatch.setattr(boucle.vision, "reglages", lambda: {"controle": "desactive"})
    monkeypatch.setattr(simulation, "active", lambda: False)
    base = str(tmp_path / "sols" / "2026-12-02_tex")
    os.makedirs(os.path.dirname(base))
    vus = []

    def fabriquer(n, consignes, b):
        vus.append((n, list(consignes)))
        img = Image.open(bruit(b + "_brut.png", flou=12 if n == 1 else 0, graine=n))
        image._finir_texture(img, b + ".png")
        return 100 + n
    fiche = boucle.texture_de_sol(fabriquer, base, {"id": "pacte_de_cendre"}, "sol:x", "mousse")
    assert [n for n, _ in vus] == [1, 2] and vus[0][1] == []
    assert any("sharp" in c for c in vus[1][1]), "le flou donne une consigne de netteté"
    assert fiche["garde"] == 2 and fiche["graine"] == 102 and "refusee" not in fiche
    assert not fiche["essais"][0]["ok"] and fiche["essais"][1]["ok"]
    for suffixe in (".png", "_normale.png", "_3x3.png", "_brut.png"):
        assert os.path.isfile(base + suffixe)
    assert sorted(os.listdir(tmp_path / "sols" / "essais"))[0].startswith("2026-12-02_tex_essai1")

    vus.clear()
    toujours_flou = lambda n, c, b: (image._finir_texture(Image.open(bruit(b + "_brut.png", flou=12, graine=n)),
                                                          b + ".png"), n)[1]
    fiche = boucle.texture_de_sol(toujours_flou, base + "b", {"id": "pacte_de_cendre"}, "sol:y", "mousse", essais_max=3)
    assert len(fiche["essais"]) == 3 and fiche["refusee"].startswith("texture refusée après 3 essais")
