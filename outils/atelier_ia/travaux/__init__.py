"""Travaux de l'Atelier : une fonction par type de demande, appelée par la file avec (travail, projet) et qui rend
(résultat, message). Le résultat est un dictionnaire de chemins (lu par l'API, la CLI et les onglets).

Tous ces travaux sont « découpés » : ils ne tiennent la carte graphique (file.carte) que pendant leurs générations
et font leurs étapes Blender sous file.processeur. Un nouveau type qui ne le fait pas doit être laissé hors de
`DECOUPES` : la file lui donne alors la carte du début à la fin (plus lent, mais toujours juste)."""
from noyau import file

from . import audio, controle_vision, image, modele3d, parties_ia, tout_en_un, vues

EXECUTEURS = {"image": image.faire_image, "sol": image.faire_sol, "modele3d": modele3d.faire_modele3d,
              "squelette": modele3d.faire_squelette, "musique": audio.faire_musique, "bruitage": audio.faire_bruitage,
              "tout_en_un": tout_en_un.faire, "parties": parties_ia.faire,
              "controle_vision": controle_vision.faire, "vues": vues.faire_vues}
DECOUPES = tuple(EXECUTEURS)
file.enregistrer_executeurs(EXECUTEURS, decoupes=DECOUPES, sans_carte={"squelette": modele3d.squelette_sans_carte})
