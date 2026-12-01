"""Contrôle automatique des résultats : un travail « fini sans erreur » n'est pas forcément un bon résultat.
Après chaque travail, l'Atelier ouvre ce qu'il a produit et vérifie le minimum mesurable :

- image : elle s'ouvre, elle a la bonne taille, elle n'est pas unie (toute noire, toute blanche) ;
- modèle 3D (.glb) : fichier glTF valide, des triangles, pas vide ; nombre de matériaux, de textures, d'os,
  d'animations (un modèle « animé » sans animation est signalé) ;
- son (.wav) : durée proche de la demande, pas de silence, pas de saturation.

Le résultat du contrôle ({ok, alertes, mesures}) est rangé avec la demande et montré dans la Galerie : une alerte
ne rejette rien, elle dit seulement à jonathan et à Claude où regarder d'abord. Bibliothèque standard seulement
(plus Pillow pour les images, déjà utilisé partout)."""
import json
import os
import struct
import wave


def _rapport(mesures, alertes):
    return {"ok": not alertes, "alertes": alertes, "mesures": mesures}


def image(fichier, largeur=None, hauteur=None):
    alertes, m = [], {}
    try:
        from PIL import Image, ImageStat
        with Image.open(fichier) as im:
            im.load()
            m["largeur"], m["hauteur"] = im.size
            stat = ImageStat.Stat(im.convert("L"))
            m["ecart_type"] = round(stat.stddev[0], 2)
            m["moyenne"] = round(stat.mean[0], 1)
    except Exception as e:
        return _rapport(m, [f"image illisible : {type(e).__name__}"])
    if largeur and hauteur and (m["largeur"], m["hauteur"]) != (int(largeur), int(hauteur)):
        alertes.append(f"taille {m['largeur']}×{m['hauteur']} au lieu de {largeur}×{hauteur}")
    if m["ecart_type"] < 3:
        alertes.append("image presque unie (toute noire, blanche ou grise)")
    return _rapport(m, alertes)


def lire_glb(fichier):
    """Lit l'en-tête JSON d'un .glb (glTF binaire) ; rend le dictionnaire glTF. Lève ValueError si le fichier n'en
    est pas un."""
    with open(fichier, "rb") as f:
        entete = f.read(12)
        if len(entete) < 12 or entete[:4] != b"glTF":
            raise ValueError("ce n'est pas un fichier .glb")
        _, version, total = struct.unpack("<4sII", entete)
        longueur, genre = struct.unpack("<II", f.read(8))
        if genre != 0x4E4F534A:  # « JSON »
            raise ValueError("bloc JSON absent du .glb")
        return json.loads(f.read(longueur).decode("utf-8"))


def modele(fichier, anime=None):
    alertes, m = [], {}
    try:
        g = lire_glb(fichier)
    except Exception as e:
        return _rapport(m, [f"modèle illisible : {e}"])
    acc = g.get("accessors", [])
    triangles = sommets = 0
    for maillage in g.get("meshes", []):
        for prim in maillage.get("primitives", []):
            if prim.get("mode", 4) != 4:
                continue
            pos = prim.get("attributes", {}).get("POSITION")
            n_pos = acc[pos]["count"] if pos is not None and pos < len(acc) else 0
            sommets += n_pos
            ind = prim.get("indices")
            triangles += (acc[ind]["count"] if ind is not None and ind < len(acc) else n_pos) // 3
    m.update(triangles=triangles, sommets=sommets, materiaux=len(g.get("materials", [])),
             textures=len(g.get("images", [])), os=sum(len(s.get("joints", [])) for s in g.get("skins", [])),
             animations=len(g.get("animations", [])), octets=os.path.getsize(fichier))
    if triangles == 0:
        alertes.append("modèle vide (aucun triangle)")
    elif triangles < 12:
        alertes.append(f"modèle presque vide ({triangles} triangles)")
    if anime and not m["os"]:
        alertes.append("squelette demandé mais le modèle n'a pas d'os")
    if anime and m["os"] and not m["animations"]:
        alertes.append("squelette sans aucune animation")
    return _rapport(m, alertes)


def son(fichier, duree=None):
    alertes, m = [], {}
    try:
        with wave.open(fichier, "rb") as w:
            n, sr, canaux, largeur = w.getnframes(), w.getframerate(), w.getnchannels(), w.getsampwidth()
            brut = w.readframes(min(n, sr * 600))
    except Exception as e:
        return _rapport(m, [f"son illisible : {type(e).__name__}"])
    m.update(duree_s=round(n / sr, 2) if sr else 0, frequence=sr, canaux=canaux)
    if largeur == 2 and brut:
        valeurs = struct.unpack(f"<{len(brut) // 2}h", brut[: len(brut) // 2 * 2])
        pas = max(1, len(valeurs) // 200_000)  # échantillonnage : assez pour une crête et une moyenne fiables
        ech = valeurs[::pas]
        crete = max(abs(v) for v in ech) / 32768.0
        rms = (sum(v * v for v in ech) / len(ech)) ** 0.5 / 32768.0
        m.update(crete=round(crete, 3), rms=round(rms, 4))
        if crete < 0.02:
            alertes.append("son presque silencieux")
        elif rms < 0.003:
            alertes.append("son très faible")
    if not n:
        alertes.append("son vide")
    if duree and sr and n and abs(n / sr - float(duree)) > max(1.0, 0.35 * float(duree)):
        alertes.append(f"durée {n / sr:.1f} s au lieu de {float(duree):.1f} s")
    return _rapport(m, alertes)


def resultat(type_, r, params=None):
    """Contrôle du résultat d'une demande terminée (dictionnaire de chemins rendu par le travail).
    Rend {ok, alertes, details} ; ne lève jamais d'exception."""
    params = params or {}
    details, alertes = {}, []
    try:
        if not isinstance(r, dict):
            return {"ok": True, "alertes": [], "details": {}}
        for k, f in enumerate(r.get("images") or []):
            details[f"image_{k + 1}"] = image(f)
        if r.get("texture"):
            details["texture"] = image(r["texture"], 1024, 1024)
        if r.get("reference") and os.path.exists(str(r["reference"])):
            details["reference"] = image(r["reference"])
        if r.get("glb"):
            details["modele"] = modele(r["glb"], anime=bool(params.get("squelette")) or None)
        if r.get("son"):
            details["son"] = son(r["son"], params.get("duree"))
        for nom, d in details.items():
            alertes += [f"{nom} : {a}" for a in d["alertes"]]
    except Exception as e:  # le contrôle ne doit jamais faire échouer un travail réussi
        alertes.append(f"contrôle impossible : {type(e).__name__} {e}")
    return {"ok": not alertes, "alertes": alertes, "details": details}
