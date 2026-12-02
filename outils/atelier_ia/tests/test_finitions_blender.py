"""Petites remarques sur les scripts Blender de la chaîne 3D (SUIVI P-131, lot 2), avec le VRAI Blender (comme
test_blender.py, dont ce fichier reprend les modèles d'essai) ; sautés sans Blender ni bpy.
Lancement : python -m pytest outils/atelier_ia/tests/test_finitions_blender.py -q"""
import shutil

import pytest

from test_blender import MOTEUR, OBLIGATOIRE, chaine, copie, essais, mesurer  # noqa: F401  (fixtures du vrai Blender)

if MOTEUR is None and not OBLIGATOIRE:
    pytestmark = pytest.mark.skip(reason="ni Blender (ATELIER_BLENDER) ni le module bpy sur cette machine")


@pytest.mark.parametrize("dz, notee", [(0.0185, False), (0.0196, False), (0.05, True)])
def test_queue_sous_le_sol_relevee_pas_signalee(chaine, dz, notee):
    """Vu dans le cloud (lot 7) : `queue_sous_le_sol` listait aussi des queues au ras de la tolérance du recalage
    (1,5 %). Depuis P-125 (pangolin, 02/12), une queue qui plonge est relevée en tournant le premier os de queue :
    au ras de la tolérance, plus rien n'est noté. Une queue d'essai abaissée de 5 % que la rotation ne suffit pas à
    remonter reste notée (lever_queue rend ce qui reste sous le sol) : le défaut est signalé, pas caché."""
    source = chaine["essais"]("squelette", "--doubles", "--pieds", "--pattes", "--queue-dz", dz)
    shutil.copy(source, str(chaine["dossier"] / "rig" / "wolf_copie.glb"))
    glb = copie(chaine, chaine["essais"]("animal", "--lacet", 0, "--pattes", 0.28))
    r = chaine["modele3d"].riguer(glb, "wolf", str(chaine["dossier"] / "modele_anime.glb"), lacet=0)
    assert ("Queue" in r["queue_sous_le_sol"]) is notee, r["queue_sous_le_sol"]


def test_la_tete_garde_ce_qui_etait_prevu(chaine):
    """Relecture du lot 3 : la tête pouvait recevoir environ 10 % de triangles de plus que prévu à la finition
    (triangles à cheval entre la tête et le corps). Le rapport dit maintenant ce que la tête devait garder et ce
    qu'elle a gardé, mesuré après la réduction, et le taux de la tête se calcule sur ce qui reste vraiment. Sur le
    modèle d'essai à tête dense, l'écart mesuré est de 0,3 % (l'écart de 10 % n'a pas été reproduit ici) : ce test
    garde l'écart sous 3 %."""
    source = chaine["essais"]("animal", "--lacet", 30, "--finesse", 4, "--parties", "--normales", "--eclairage", "cote")
    glb = copie(chaine, source)
    _, rapport = chaine["modele3d"].finir(glb, "creature", lacet=30)
    r = rapport["etapes"]["reduction"]
    assert r["protection"] and r["triangles_tete_prevus"] > 1000, r
    assert abs(r["triangles_tete_apres"] - r["triangles_tete_prevus"]) <= 0.03 * r["triangles_tete_prevus"], r


PLAN = {"criteres": {"nature": "animal", "mouvement": "quadrupede", "description": "un bélier des cendres"}}


def test_yeux_trouves_sur_une_tete_tournee(chaine):
    """Vu sur le PC (V26) : les yeux du renard d'essai n'étaient pas trouvés, avec la note « une seule petite tache
    sombre ». Reproduit ici avec une tête tournée de 20 degrés sur le cou : les deux taches existent, mais pas en
    miroir par rapport au plan du corps, et la note disait à tort qu'il n'y en avait qu'une. Le second essai (même
    hauteur, même taille, plan qui les sépare passant par le milieu de la tête) les trouve."""
    glb = copie(chaine, chaine["essais"]("animal", "--tete-tournee", 20, "--lacet", 0))
    chaine["lacet"] = (0.0, "image")
    r = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), PLAN)
    assert set(r["parties"]) == {"corps", "yeux", "sabots"} and r["notes"] == [], r
    # La tête droite donne les mêmes yeux (rien n'est pris en plus ni en moins par le second essai).
    droit = copie(chaine, chaine["essais"]("animal", "--lacet", 0), "droit.glb")
    assert chaine["modele3d"].decouper(droit, str(chaine["dossier"]), PLAN)["parties"]["yeux"] == r["parties"]["yeux"]


def test_modele_trapu_avec_un_sens_faux(chaine):
    """Relecture du lot 3 : l'alignement sur l'axe long du corps ne rattrape pas un sens faux sur un modèle trapu
    (pas d'axe long). Corps presque aussi large que long, sens annoncé faux de 25 degrés : les yeux sont trouvés."""
    glb = copie(chaine, chaine["essais"]("animal", "--trapu", "--lacet", 65))
    chaine["lacet"] = (40.0, "image")
    r = chaine["modele3d"].decouper(glb, str(chaine["dossier"]), PLAN)
    assert set(r["parties"]) == {"corps", "yeux", "sabots"} and r["notes"] == [], r
