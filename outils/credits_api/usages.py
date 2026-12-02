"""Fonctions prêtes à l'emploi pour les usages du barème. Elles ne lèvent jamais d'exception :
si l'API est absente, coupée ou plafonnée, elles rendent {"fait": False, "raison": "..."} et
l'outil qui les appelle continue son travail normalement.
"""
from __future__ import annotations

import json
from pathlib import Path

from . import appel, modes, noyau

# ---------------------------------------------------------------- contrôle visuel

SCHEMA_CONTROLE = {
    "type": "object",
    "properties": {
        "ok": {"type": "boolean"},
        "note": {"type": "integer"},
        "defauts": {"type": "array", "items": {"type": "string"}},
        "resume": {"type": "string"},
    },
    "required": ["ok", "note", "defauts", "resume"],
    "additionalProperties": False,
}

SYSTEME_CONTROLE = (
    "Tu es le contrôleur qualité visuel d'un RPG 3D au tour par tour (style anime, proportions "
    "normales), « Pacte de Cendre ». On te montre une ou plusieurs images : des vues d'un modèle "
    "3D ou d'une image générée par IA, ou des captures du jeu. Cherche les vrais défauts visibles :\n"
    "- anatomie : membres, doigts, pattes, oreilles, yeux ou queues en trop ou manquants ; yeux "
    "absents, fondus ou de travers ; visage déformé ;\n"
    "- matière : pelage ou texture qui déborde, taches, couleurs incohérentes entre les vues ;\n"
    "- géométrie : morceaux qui flottent, trous, objet qui traverse un corps, pieds enfoncés ou "
    "au-dessus du sol ;\n"
    "- texture perdue : aplat rose, gris ou blanc à la place de la texture ;\n"
    "- pose et animation : pose cassée, membres tordus, arme mal tenue ou absente, modèle qui "
    "disparaît ou s'aplatit (animation de mort comprise) ;\n"
    "- cohérence : modèle qui ne correspond pas à son nom ou à sa description (ex. un perroquet "
    "pour un aigle), icône ou portrait différent du modèle, styles qui jurent entre eux ;\n"
    "- monde : les tours sont enterrées, donc un ciel ouvert là où l'on attend une voûte de "
    "pierre est un défaut (sauf au Dehors) ;\n"
    "- interface (captures) : texte coupé ou qui déborde, éléments qui se chevauchent, valeurs "
    "illisibles ;\n"
    "- écart avec la description demandée.\n"
    "AVANT de noter, compte les membres visibles (têtes, ailes, pattes, queues) et compare-les à "
    "l'espèce décrite : un oiseau a 1 tête, 2 ailes, 2 pattes ; un quadrupède 4 pattes. Une aile, une "
    "patte, une tête ou une queue en trop ou en moins (même floue ou en transparence) est un défaut "
    "grave : note 3 ou 4 au plus, ok = false. Une créature ailée doit montrer UNE paire d'ailes déployées à "
    "l'horizontale et séparées du corps (pour pouvoir l'animer) : ailes collées au corps ou repliées, ou "
    "deux paires d'ailes, c'est un défaut grave. De même pour toute créature : la pose doit être "
    "animable, pattes dépliées et séparées du corps et entre elles, queue dégagée du sol ; un membre "
    "collé au corps, replié dessous ou caché (grenouille ramassée, tortue rentrée) est un défaut grave. La tête doit être droite, dans l'axe "
    "du corps, et la pose symétrique : une tête tournée ou un corps tordu est un défaut grave. Attention à la vue : "
    "sur une vue de trois quarts, une tête dans l'axe du corps paraît tournée par rapport à la caméra, et c'est "
    "voulu ; juge la tête par rapport au CORPS (cou tordu, museau qui part vers le côté du corps, regard par-dessus "
    "l'épaule), jamais par rapport à la caméra.\n"
    "Ne signale que ce que tu vois vraiment. Chaque défaut : une phrase courte en français, avec "
    "l'endroit (quelle vue, quelle partie). note : de 0 à 10, selon ce barème (un modèle de jeu vu "
    "petit à l'écran, pas une illustration ; la note suit le défaut le PLUS GRAVE, pas le nombre de "
    "défauts) :\n"
    "- 9-10 : prêt pour le jeu, rien à reprendre ;\n"
    "- 7-8 : utilisable en jeu ; seulement des défauts mineurs (texture un peu floue, dos plus "
    "simple que l'avant mais aux mêmes couleurs, petite ombre dans la référence) ;\n"
    "- 5-6 : bonne espèce, forme entière et lisible, mais un défaut visible à reprendre (dos délavé "
    "ou gris, couleurs pâles, une partie floue) ;\n"
    "- 3-4 : un défaut grave sur une partie (membre fondu ou en trop, visage déformé, couleur "
    "dominante fausse, sol ou décor dans la référence) OU une pose qui contredit la description "
    "(ex. « ailes repliées » demandé et ailes déployées, « à quatre pattes » et debout) ;\n"
    "- 1-2 : mauvaise espèce ou mauvais sujet, forme cassée ;\n"
    "- 0 : inutilisable (vide, illisible).\n"
    "ok = true si rien n'empêche de l'utiliser dans le jeu (note 7 ou plus et aucun défaut grave). "
    "resume : une phrase en français."
)


def _echec(raison: str, cause: str = "autre", **extra) -> dict:
    return {"fait": False, "raison": raison, "cause": cause, **extra}


def _cause(e: Exception) -> str:
    if isinstance(e, noyau.PlafondAtteint):
        return "plafond"
    if isinstance(e, noyau.ApiAbsente):
        return "api_absente"
    return "autre"


def _controle_api(images: list[Path], description: str, usage: str, contexte: str,
                  simulation: bool | None) -> dict:
    consigne = "Contrôle ces images."
    if description:
        consigne += f"\nDescription demandée : {description}"
    if contexte:
        consigne += f"\nContexte : {contexte}"
    consigne += "\nImages, dans l'ordre : " + ", ".join(i.name for i in images)
    faux = json.dumps({"ok": True, "note": 8, "defauts": [], "resume": "Contrôle simulé."})
    try:
        r = appel.appeler(usage, consigne, system=SYSTEME_CONTROLE, images=images,
                          schema=SCHEMA_CONTROLE, simulation=simulation, simulation_texte=faux,
                          note=f"{len(images)} image(s)")
    except (noyau.ErreurCredits, ValueError, OSError) as e:
        return _echec(str(e), _cause(e))
    if r.arret == "refusal":
        return _echec("Contrôle refusé par le filtre de sécurité de l'API.", cout=r.cout)
    try:
        verdict = json.loads(r.texte)
    except json.JSONDecodeError:
        return _echec("Réponse illisible de l'API.", cout=r.cout)
    verdict["note"] = max(0, min(10, int(verdict.get("note", 0))))
    return {"fait": True, **verdict, "cout": r.cout, "modele": r.modele, "simulation": r.simulation}


# ---------------------------------------------------------------- prompts de l'Atelier

SYSTEME_PROMPT = (
    "You turn a French description of a game asset into a short English subject for an image or "
    "3D generation model. Output only the English subject: concrete visual nouns and adjectives, "
    "comma-separated, at most 60 words, no style words (the caller adds the style), no names of "
    "other games, studios or artists, no quotes. For an animal or plant, give its exact English species "
    "name first, then its 2 or 3 most distinctive visual traits so it cannot be taken for a look-alike "
    "(for example: black kite, dark brown plumage, forked tail, small yellow bill)."
)


def _traduire_api(texte_fr: str, categorie: str, usage: str, simulation: bool | None) -> dict:
    consigne = (f"Category: {categorie}\n" if categorie else "") + f"French description:\n{texte_fr}"
    try:
        r = appel.appeler(usage, consigne, system=SYSTEME_PROMPT, simulation=simulation,
                          simulation_texte="simulated subject", note=categorie)
    except noyau.ErreurCredits as e:
        return _echec(str(e), _cause(e))
    texte = r.texte.strip().strip('"').strip()
    if r.arret == "refusal" or not texte:
        return _echec("Pas de traduction rendue par l'API.", cout=r.cout)
    return {"fait": True, "texte_en": texte, "cout": r.cout, "modele": r.modele,
            "simulation": r.simulation}


# ---------------------------------------------------------------- modes (P-109)

def controle_visuel(images: list[str | Path], description: str = "", *,
                    usage: str = "controle_atelier", contexte: str = "",
                    simulation: bool | None = None, mode: str | None = None) -> dict:
    """Juge des images (vues d'un modèle, image générée, captures du jeu).

    Rend {"fait": True, "ok": bool, "note": 0-10, "defauts": [...], "resume": str,
    "cout": float, "modele": str, "fournisseur": "api"|"local"} ou
    {"fait": False, "raison": str, "cause": str}. mode : api, local, auto, manuel ou desactive
    (par défaut celui de l'usage dans bareme.json). Ne lève jamais.
    """
    images = [Path(i) for i in images or []]
    if not images:
        return _echec("Aucune image à contrôler.")
    manquantes = [i.name for i in images if not i.is_file()]
    if manquantes:
        return _echec("Images introuvables : " + ", ".join(manquantes))
    arguments = {"images": images, "description": description, "usage": usage,
                 "contexte": contexte}
    return modes.executer(
        "controle_visuel", usage, mode, arguments,
        lambda: _controle_api(images, description, usage, contexte, simulation))


def traduire_prompt(texte_fr: str, categorie: str = "", *, usage: str = "prompts_atelier",
                    simulation: bool | None = None, mode: str | None = None) -> dict:
    """Description française → sujet anglais court. Rend {"fait": True, "texte_en": str,
    "fournisseur": ...} ou {"fait": False, "raison": str, "cause": str} (l'appelant garde alors
    sa propre traduction). Ne lève jamais."""
    texte_fr = (texte_fr or "").strip()
    if not texte_fr:
        return _echec("Description vide.")
    arguments = {"texte_fr": texte_fr, "categorie": categorie, "usage": usage}
    return modes.executer("traduire_prompt", usage, mode, arguments,
                          lambda: _traduire_api(texte_fr, categorie, usage, simulation))


# ---------------------------------------------------------------- repérage des yeux (02/12)

SCHEMA_YEUX = {
    "type": "object",
    "properties": {
        "yeux": {"type": "array", "items": {"type": "object", "properties": {
            "x": {"type": "integer"}, "y": {"type": "integer"}, "rayon": {"type": "integer"},
            "cote": {"type": "string", "enum": ["proche", "eloigne"]}},
            "required": ["x", "y", "rayon", "cote"], "additionalProperties": False}},
    },
    "required": ["yeux"],
    "additionalProperties": False,
}

SYSTEME_YEUX = (
    "On te montre l'image de référence d'une créature (ou d'un personnage) d'un jeu, souvent vue de trois quarts. "
    "Repère chaque œil visible. Pour chacun : son centre (x, y) en millièmes de la largeur et de la hauteur de "
    "l'image (0 à 1000, origine en haut à gauche), son rayon en millièmes de la largeur (iris et contour compris, "
    "un peu large plutôt que trop juste), et son côté : « proche » pour l'œil du côté tourné vers nous, « eloigne » "
    "pour celui de l'autre côté de la tête (souvent plus petit, à moitié caché derrière le museau ou le nez). "
    "Vue de face stricte : les deux yeux sont « proche ». Aucun œil visible : liste vide."
)


def reperer_yeux(image: str | Path, *, usage: str = "controle_atelier",
                 simulation: bool | None = None) -> dict:
    """Les yeux visibles d'une image de référence : {fait, yeux: [{x, y, rayon, cote}], cout} (millièmes), ou
    {fait: False, raison}. Sert à ne pas projeter l'œil éloigné d'une vue de trois quarts sur le modèle 3D (le
    « troisième œil » du loup du 02/12). Ne lève jamais d'exception."""
    faux = json.dumps({"yeux": [{"x": 400, "y": 300, "rayon": 30, "cote": "proche"}]})
    try:
        r = appel.appeler(usage, "Repère les yeux de cette image.", system=SYSTEME_YEUX, images=[Path(image)],
                          schema=SCHEMA_YEUX, simulation=simulation, simulation_texte=faux, note="yeux")
    except (noyau.ErreurCredits, ValueError, OSError) as e:
        return _echec(str(e), _cause(e))
    try:
        yeux = json.loads(r.texte)["yeux"]
    except (json.JSONDecodeError, KeyError, TypeError):
        return _echec("Réponse illisible de l'API.", cout=r.cout)
    return {"fait": True, "yeux": yeux, "cout": r.cout, "modele": r.modele, "simulation": r.simulation}
