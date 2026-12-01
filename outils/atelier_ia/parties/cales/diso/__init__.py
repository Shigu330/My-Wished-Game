"""Remplaçant de diso (extraction « flash », compilation CUDA absente ici).

L'Atelier utilise toujours l'extraction hiérarchique (scikit-image) :
si ce module sert quand même, on le dit clairement.
"""


class DiffDMC:
    def __init__(self, *args, **kwargs):
        raise RuntimeError("diso n'est pas installé : utiliser l'extraction hiérarchique (use_flash_decoder=False).")
