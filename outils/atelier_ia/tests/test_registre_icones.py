"""Z-Image Turbo : réservé aux icônes le 02/12 (jonathan : « il faut le limiter aux icônes »), puis rouvert le 04/12
(jonathan : « il faut qu'on puisse générer même sur Z-Image, même si nous on l'utilise que pour les icônes pour le
moment »). Le registre l'accepte pour toute image ; il n'est pas le moteur recommandé.
Lancement : python -m pytest outils/atelier_ia/tests/test_registre_icones.py -q"""
import pytest

from noyau import registre


def test_zimage_sert_a_toutes_les_images_depuis_le_04_12(monkeypatch):
    monkeypatch.setattr(registre, "entree", lambda ident: {"type": "image", "disponible": True, "vram_go": None})
    assert registre.verifier("image", "zimage") == "zimage"
    assert registre.verifier("image", "zimage", pour_icone=True) == "zimage"
    assert registre.verifier("image", "qwen_precis") == "qwen_precis"
    with pytest.raises(ValueError, match="sert aux travaux"):
        registre.verifier("modele3d", "zimage")


def test_la_reserve_aux_icones_reste_possible(monkeypatch):
    """Le mécanisme reste : un moteur inscrit dans ICONES_SEULEMENT est refusé hors des icônes."""
    monkeypatch.setattr(registre, "entree", lambda ident: {"type": "image", "disponible": True, "vram_go": None})
    monkeypatch.setattr(registre, "ICONES_SEULEMENT", ("zimage",))
    with pytest.raises(ValueError, match="réservé aux icônes"):
        registre.verifier("image", "zimage")
    assert registre.verifier("image", "zimage", pour_icone=True) == "zimage"
