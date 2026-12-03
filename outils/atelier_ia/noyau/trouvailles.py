"""Les « trouvailles » : des solutions utiles à la génération, chacune avec son interrupteur et ses paramètres
(jonathan, 03/12 : ce qui améliore clairement le résultat est allumé d'office, ce qui n'est pas vérifié reste éteint,
et tout se règle).

  GET /api/trouvailles                      la liste, l'état et les paramètres de chacune
  PUT /api/trouvailles {cle: {actif, …}}    allumer, éteindre, régler (atelier.py trouvailles --regler cle.actif=non)

Les réglages de ce PC sont dans <projets>\\trouvailles.json ; ce fichier ne garde que ce qui diffère du départ.
`verifiee` : la trouvaille a été essayée sur de vrais résultats (sinon elle part éteinte)."""
import os

from .config import C
from .stockage import lire_json, modifier_json

FICHIER = os.path.join(C["projets"], "trouvailles.json")

DEFINITIONS = {
    "refuser_planche": {
        "nom": "Refuser une planche à plusieurs vues",
        "effet": "Une demande d'image ou de 3D dont la description demande une planche (face, profil et dos, "
                 "« turnaround ») est refusée avant d'occuper la carte : une image = un seul personnage.",
        "actif": True, "verifiee": True, "parametres": {}},
    "refuser_arme_cape": {
        "nom": "Refuser un humain décrit avec une arme, une cape ou un bouclier",
        "effet": "Les humains se génèrent mains vides : l'arme, la cape et le bouclier sont faits à part et accrochés "
                 "en jeu. La demande est refusée avec le mot en cause (« forcer_prompt » passe outre).",
        "actif": True, "verifiee": True, "parametres": {}},
    "maillage_seul": {
        "nom": "Maillage seul avant un squelette refait ailleurs",
        "effet": "« atelier.py glb fichier.glb --maillage-seul » retire le squelette, les animations et les poids d'un "
                 "modèle : il s'importe alors à sa vraie taille dans un outil de squelette.",
        "actif": True, "verifiee": True, "parametres": {"hauteur_m": 0.0}},
    "retirer_socle": {
        "nom": "Retirer le socle plat sous les pieds",
        "effet": "Un morceau plat et isolé, tout en bas du modèle, est retiré avant le squelette (il suivait les "
                 "jambes). Éteint : le réglage des seuils reste à vérifier sur de vrais modèles ; « --sans-socle » "
                 "le fait à la demande.",
        "actif": False, "verifiee": False,
        "parametres": {"hauteur_max": 0.06, "largeur_min": 0.25, "part_max": 0.2}},
}


def _types(defaut):
    return bool if isinstance(defaut, bool) else float if isinstance(defaut, (int, float)) else str


def lire():
    """{cle: {nom, effet, actif, verifiee, parametres, modifiee}} : les définitions, recouvertes par les réglages du PC."""
    regles = lire_json(FICHIER, {})
    regles = regles if isinstance(regles, dict) else {}
    out = {}
    for cle, d in DEFINITIONS.items():
        r = regles.get(cle) if isinstance(regles.get(cle), dict) else {}
        params = dict(d["parametres"])
        params.update({k: v for k, v in (r.get("parametres") or {}).items() if k in params})
        out[cle] = {"nom": d["nom"], "effet": d["effet"], "verifiee": d["verifiee"], "actif_au_depart": d["actif"],
                    "actif": bool(r["actif"]) if "actif" in r else d["actif"], "parametres": params,
                    "modifiee": bool(r)}
    return out


def active(cle):
    return lire()[cle]["actif"]


def parametres(cle):
    return lire()[cle]["parametres"]


def _booleen(v):
    if isinstance(v, bool):
        return v
    if str(v).strip().lower() in ("1", "true", "oui", "vrai", "on"):
        return True
    if str(v).strip().lower() in ("0", "false", "non", "faux", "off"):
        return False
    raise ValueError(f"oui ou non attendu (reçu : {v!r})")


def regler(valeurs):
    """{cle: {"actif": bool, "parametres": {…}}} ou {cle: bool}. Une clé ou un paramètre inconnu est refusé, rien
    n'est écrit. `{cle: None}` remet la trouvaille comme au départ. Rend lire()."""
    if not isinstance(valeurs, dict):
        raise ValueError("trouvailles : il faut un objet {clé: {actif, parametres}}")
    propre = {}
    for cle, v in valeurs.items():
        if cle not in DEFINITIONS:
            raise ValueError(f"trouvaille inconnue : {cle} (trouvailles : {', '.join(DEFINITIONS)})")
        if v is None:
            propre[cle] = None
            continue
        v = {"actif": v} if not isinstance(v, dict) else v
        r = {}
        if "actif" in v:
            r["actif"] = _booleen(v["actif"])
        connus = DEFINITIONS[cle]["parametres"]
        for k, x in (v.get("parametres") or {}).items():
            if k not in connus:
                raise ValueError(f"{cle} : paramètre inconnu « {k} » (paramètres : {', '.join(connus) or 'aucun'})")
            try:
                r.setdefault("parametres", {})[k] = _booleen(x) if _types(connus[k]) is bool else _types(connus[k])(x)
            except (TypeError, ValueError):
                raise ValueError(f"{cle}.{k} : valeur refusée ({x!r})")
        propre[cle] = r

    def poser(d):
        d = d if isinstance(d, dict) else {}
        for cle, r in propre.items():
            if r is None:
                d.pop(cle, None)
                continue
            ancien = d.get(cle) if isinstance(d.get(cle), dict) else {}
            if "actif" in r:
                ancien["actif"] = r["actif"]
            if r.get("parametres"):
                ancien["parametres"] = dict(ancien.get("parametres") or {}, **r["parametres"])
            d[cle] = ancien
        return d
    modifier_json(FICHIER, {}, poser)
    return lire()
