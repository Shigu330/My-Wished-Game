"""Travaux de l'Atelier : une fonction par type de demande, appelée par la file avec (travail, projet) et qui rend
(résultat, message). Le résultat est un dictionnaire de chemins (lu par l'API, la CLI et les onglets)."""
from noyau import file

from . import audio, image, modele3d, parties_ia, tout_en_un

EXECUTEURS = {"image": image.faire_image, "sol": image.faire_sol, "modele3d": modele3d.faire_modele3d,
              "squelette": modele3d.faire_squelette, "musique": audio.faire_musique, "bruitage": audio.faire_bruitage,
              "tout_en_un": tout_en_un.faire, "parties": parties_ia.faire}
file.enregistrer_executeurs(EXECUTEURS)
