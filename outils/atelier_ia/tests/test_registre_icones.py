"""Z-Image Turbo est réservé aux icônes (jonathan, 02/12) : le registre le refuse pour tout autre travail.
Lancement : python -m pytest outils/atelier_ia/tests/test_registre_icones.py -q"""
import pytest

from noyau import registre


def test_zimage_reserve_aux_icones(monkeypatch):
    monkeypatch.setattr(registre, "entree", lambda ident: {"type": "image", "disponible": True, "vram_go": None})
    with pytest.raises(ValueError, match="réservé aux icônes"):
        registre.verifier("image", "zimage")
    assert registre.verifier("image", "zimage", pour_icone=True) == "zimage"
    assert registre.verifier("image", "qwen_precis") == "qwen_precis"
