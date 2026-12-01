"""Registre des modèles d'IA (modeles.json) : quels modèles existent pour chaque type de travail, lequel est
recommandé, et leur temps moyen mesuré (mis à jour après chaque travail réussi)."""
import json
import os
import threading

from . import materiel
from .config import C

FICHIER = os.path.join(C["atelier"], "modeles.json")
_verrou = threading.Lock()


def _lire():
    return json.load(open(FICHIER, encoding="utf-8"))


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


def verifier(type_, ident):
    """Modèle à utiliser pour un travail : celui demandé (s'il existe, est du bon type et disponible) ou le recommandé."""
    if not ident:
        return recommande(type_)
    m = entree(ident)
    if m["type"] != type_:
        raise ValueError(f"le modèle {ident} sert aux travaux « {m['type']} », pas « {type_} »")
    if not m.get("disponible"):
        raise ValueError(f"le modèle {ident} n'est pas disponible : {m.get('forces', '')}")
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
    """Moyenne glissante du temps (et pic de VRAM s'il est connu) après un travail réussi."""
    with _verrou:
        d = _lire()
        m = d["modeles"].get(ident)
        if m is None:
            return
        n = int(m.get("mesures", 0))
        ancien = m.get("temps_moyen_s") or secondes
        m["temps_moyen_s"] = round((ancien * n + secondes) / (n + 1), 1) if n else round(secondes, 1)
        m["mesures"] = n + 1
        if vram_go is not None:
            m["vram_go"] = round(max(vram_go, m.get("vram_go") or 0), 1)
        tmp = FICHIER + ".tmp"
        json.dump(d, open(tmp, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
        os.replace(tmp, FICHIER)
