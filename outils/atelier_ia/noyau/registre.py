"""Registre des modèles d'IA (modeles.json) : quels modèles existent pour chaque type de travail, lequel est
recommandé, et leur temps moyen mesuré.

modeles.json décrit les modèles (nom, licence, venv, forces…) et n'est JAMAIS réécrit par le serveur : c'est un
fichier du dépôt. Ce qui est mesuré sur ce PC (temps moyen, nombre de mesures, pic de VRAM) va dans
<projets>\\mesures.json et recouvre les valeurs de départ de modeles.json à la lecture."""
import os
import threading

from . import materiel
from .config import C
from .stockage import lire_json, modifier_json

FICHIER = os.path.join(C["atelier"], "modeles.json")
MESURES = os.path.join(C["projets"], "mesures.json")
_verrou = threading.Lock()
_cache = {"date": None, "modeles": None}


def _lire():
    """modeles.json (relu seulement s'il a changé) + les mesures de ce PC."""
    with _verrou:
        try:
            date = os.path.getmtime(FICHIER)
        except OSError:
            date = None
        if _cache["modeles"] is None or _cache["date"] != date:
            _cache["modeles"] = (lire_json(FICHIER, {}) or {}).get("modeles", {})
            _cache["date"] = date
        modeles = {k: dict(v) for k, v in _cache["modeles"].items()}
        # Les mesures aussi ne sont relues que si leur fichier a changé : la file et la Galerie appellent tous()
        # pour chaque demande et chaque élément (des centaines de fois par page).
        try:
            date_mesures = os.path.getmtime(MESURES)
        except OSError:
            date_mesures = None
        if _cache.get("date_mesures", 0) != date_mesures or _cache.get("mesures") is None:
            _cache["mesures"] = (lire_json(MESURES, {}) or {}).get("modeles", {}) if date_mesures else {}
            _cache["date_mesures"] = date_mesures
        mesures = _cache["mesures"]
    for k, m in mesures.items():
        if k in modeles and isinstance(m, dict):
            modeles[k].update({c: m[c] for c in ("temps_moyen_s", "mesures", "vram_go") if m.get(c) is not None})
    return {"modeles": modeles}


def tous():
    return _lire()["modeles"]


def du_type(type_, seulement_disponibles=False):
    """{id: entrée} des modèles d'un type, le recommandé en premier."""
    m = {k: v for k, v in tous().items() if v["type"] == type_ and (v.get("disponible") or not seulement_disponibles)}
    return dict(sorted(m.items(), key=lambda kv: (not kv[1].get("recommande"), not kv[1].get("disponible"), kv[0])))


def recommande(type_):
    for k, v in du_type(type_).items():
        if v.get("recommande") and v.get("disponible"):
            return k
    d = du_type(type_, True)
    return next(iter(d), None)


def entree(ident):
    m = tous().get(ident)
    if m is None:
        raise ValueError(f"modèle inconnu : {ident} (voir modeles.json)")
    return m


ICONES_SEULEMENT = ("zimage",)  # modèles permis seulement pour les icônes (plan « modele_icone »)


def verifier(type_, ident, pour_icone=False):
    """Modèle à utiliser pour un travail : celui demandé (s'il existe, est du bon type et disponible) ou le recommandé."""
    if not ident:
        return recommande(type_)
    m = entree(ident)
    if m["type"] != type_:
        raise ValueError(f"le modèle {ident} sert aux travaux « {m['type']} », pas « {type_} »")
    if not m.get("disponible"):
        raise ValueError(f"le modèle {ident} n'est pas disponible : {m.get('forces', '')}")
    if ident in ICONES_SEULEMENT and not pour_icone:
        # jonathan, 02/12 : « Z-Image Turbo, il faut le limiter aux icônes » (ses textures de sol étaient ternes et floues).
        raise ValueError(f"le modèle {ident} est réservé aux icônes (choix de jonathan, 02/12)")
    if not materiel.tient(m.get("vram_go")):
        raise ValueError(f"le modèle {ident} demande {m['vram_go']} Go de VRAM, la carte en a {materiel.vram_go()}")
    return ident


def etiquette(ident):
    """Texte affiché dans les onglets : nom, « recommandé », forces, temps et VRAM."""
    m = entree(ident)
    t = f"~{m['temps_moyen_s']:.0f} s" if m.get("temps_moyen_s") else "temps inconnu"
    v = f"{m['vram_go']} Go de VRAM" if m.get("vram_go") is not None else "VRAM non mesurée"
    if m.get("vram_go") == 0:
        v = "processeur seulement"
    rec = " — recommandé" if m.get("recommande") else ""
    dispo = "" if m.get("disponible") else " (indisponible)"
    if m.get("disponible") and not materiel.tient(m.get("vram_go")):
        dispo = " (trop gros pour cette carte)"
    return f"{m['nom']}{rec}{dispo} · {t} · {v} · {m.get('forces', '')}"


def mesurer(ident, secondes, vram_go=None):
    """Moyenne du temps (et pic de VRAM s'il est connu) après un travail réussi, rangée dans mesures.json.
    La moyenne suit les 20 derniers travaux : elle s'adapte si le PC ou le modèle change."""
    depart = tous().get(ident)
    if depart is None:
        return

    def maj(d):
        m = d.setdefault("modeles", {}).setdefault(ident, {})
        n = int(m.get("mesures", depart.get("mesures") or 0) or 0)
        ancien = m.get("temps_moyen_s") or depart.get("temps_moyen_s") or secondes
        poids = min(n, 19)
        m["temps_moyen_s"] = round((ancien * poids + secondes) / (poids + 1), 1) if n else round(secondes, 1)
        m["mesures"] = n + 1
        if vram_go is not None:
            m["vram_go"] = round(max(vram_go, m.get("vram_go") or depart.get("vram_go") or 0), 1)
    modifier_json(MESURES, {}, maj)
    with _verrou:
        _cache["mesures"] = None  # relues au prochain appel
