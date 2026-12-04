"""Mode simulation : l'Atelier tourne en entier SANS carte graphique, sans Blender et sans aucun modèle d'IA.
Chaque moteur est remplacé par un faux qui produit en une fraction de seconde un VRAI fichier du bon format (une
image PNG, un modèle .glb valide, un son .wav), marqué « SIMULATION ». Tout le reste est le vrai code : file,
projets, prompts assemblés, catalogue, Galerie, validation, API, CLI.

À quoi ça sert :
- les tests automatiques (tests/, lancés par GitHub sur chaque PR) jouent chaque onglet de bout en bout ;
- on peut essayer une modification de l'Atelier sur n'importe quelle machine, sans occuper la carte de jonathan.

On l'active par la variable d'environnement ATELIER_SIMULATION=1 ou par "simulation": true dans config.json. La
réponse de /api/sante le dit ("simulation": true) et les pages affichent un bandeau : impossible de confondre.
ATELIER_SIMULATION_DELAI (secondes, 0.02 par défaut) règle la durée de chaque faux travail."""
import array
import colorsys
import contextlib
import hashlib
import json
import math
import os
import re
import shutil
import struct
import sys
import threading
import time
import wave

from .config import C
from .outils import point_de_controle


def active():
    return os.environ.get("ATELIER_SIMULATION", "") in ("1", "true", "oui") or bool(C.get("simulation"))


_sonde = {"en_cours": 0, "max": 0, "passages": 0}
_verrou_sonde = threading.Lock()


@contextlib.contextmanager
def _sur_la_carte():
    """Autour de chaque faux calcul « sur la carte » : compte combien tournent EN MÊME TEMPS. Les tests vérifient
    que le maximum reste 1 : c'est la preuve, indépendante de la file, qu'aucun travail n'oublie de prendre la
    carte avant de générer."""
    with _verrou_sonde:
        _sonde["en_cours"] += 1
        _sonde["passages"] += 1
        _sonde["max"] = max(_sonde["max"], _sonde["en_cours"])
    try:
        yield
    finally:
        with _verrou_sonde:
            _sonde["en_cours"] -= 1


def sonde():
    with _verrou_sonde:
        return dict(_sonde)


CADRE = "cadre simulé"  # ces mots dans un prompt : la fausse image a un cadre sombre (voir image())
SANS_CADRE = "isolated on a plain pure white background"  # ces mots de la consigne de reprise retirent le cadre simulé
PANNE = "panne simulée"  # ces mots dans une description font échouer le faux moteur d'images
PANNE_PASSAGERE = "panne passagère"  # ceux-ci : seulement la première fois (pour essayer « relancer »)
_deja_tombe = set()


def _attendre(facteur=1.0):
    """Faux temps de calcul, découpé pour rester annulable."""
    reste = float(os.environ.get("ATELIER_SIMULATION_DELAI", "0.02")) * facteur
    while reste > 0:
        point_de_controle()
        time.sleep(min(0.05, reste))
        reste -= 0.05
    point_de_controle()


def _couleur(texte):
    """Couleur stable tirée du texte (le même prompt donne la même couleur)."""
    h = hashlib.sha256(str(texte).encode("utf-8")).digest()
    return colorsys.hsv_to_rgb(h[0] / 255.0, 0.45 + h[1] / 600.0, 0.55 + h[2] / 700.0)


def image(prompt, w, h, graine):
    """Fausse image : fond dégradé de la couleur du prompt, un disque (le « sujet ») et le texte du prompt."""
    from PIL import Image, ImageDraw
    with _sur_la_carte():
        _attendre()
        if PANNE in str(prompt):  # pour les tests : un moteur qui plante en plein travail
            raise RuntimeError("panne simulée : le moteur d'images a planté (demandé par la description)")
        passagere = (re.search(PANNE_PASSAGERE + r"( n° \d+)?", str(prompt)) or [""])[0]
        if passagere and passagere not in _deja_tombe:
            _deja_tombe.add(passagere)  # « panne passagère n° 1 » : une seule panne, quel que soit le reste du prompt
            raise RuntimeError("panne passagère simulée : le moteur d'images a planté une fois")
    r, v, b = (int(255 * x) for x in _couleur(f"{prompt}|{graine}"))
    img = Image.new("RGB", (int(w), int(h)), "white")
    d = ImageDraw.Draw(img)
    for y in range(0, int(h), 8):
        k = y / max(int(h), 1)
        d.rectangle([0, y, w, y + 8], fill=(int(235 - 40 * k), int(238 - 30 * k), int(240 - 20 * k)))
    cx, cy, ray = w // 2, h // 2, min(w, h) // 4
    d.ellipse([cx - ray, cy - ray, cx + ray, cy + ray], fill=(r, v, b), outline=(30, 30, 30), width=4)
    d.text((16, 12), "SIMULATION", fill=(160, 30, 30))
    for k, ligne in enumerate(str(prompt)[i:i + 60] for i in range(0, min(len(str(prompt)), 240), 60)):
        d.text((16, 30 + 14 * k), ligne, fill=(40, 40, 40))
    d.text((16, h - 20), f"graine {graine}", fill=(40, 40, 40))
    # « cadre simulé » dans le prompt : un cadre sombre autour du sujet, comme l'image du nain de jonathan. Il part
    # quand le prompt reçoit la consigne du fond blanc, SANS_CADRE (la boucle de reprise l'ajoute) ; « cadre simulé tenace »
    # reste.
    if CADRE in str(prompt) and (CADRE + " tenace" in str(prompt) or SANS_CADRE not in str(prompt)):
        d.rectangle([0, 0, int(w) - 1, int(h) - 1], outline=(55, 50, 45), width=max(8, int(min(w, h) * 0.07)))
    return img


def texture(prompt, w, h, graine):
    """Fausse texture de sol : des dalles nettes et contrastées de la couleur du prompt, pour que le contrôle des
    textures (netteté, contraste : noyau/controle.texture) juge le reste de la chaîne et pas le dessin de l'image
    simulée, un dégradé lisse qu'il refuserait toujours comme flou."""
    import random
    from PIL import ImageDraw
    img = image(prompt, w, h, graine)
    r, v, b = (int(255 * x) for x in _couleur(f"{prompt}|{graine}"))
    d = ImageDraw.Draw(img)
    hasard = random.Random(f"{prompt}|{graine}")
    pas = max(8, int(min(w, h)) // 32)
    # Dalles décalées d'une demi-dalle : aucune limite au milieu de l'image, que le raccord par demi-décalage
    # (travaux/image.rendre_repetable) amène sur les bords.
    for y in range(-pas // 2, int(h), pas):
        for x in range(-pas // 2, int(w), pas):
            # Trois tons bien séparés (sombre, la couleur, clair) : contraste net quelle que soit la couleur du prompt.
            ton = hasard.choice(((r // 5, v // 5, b // 5), (r, v, b), (235, 235, 230)))
            d.rectangle([x, y, x + pas - 1, y + pas - 1], fill=ton)
    d.text((16, 12), "SIMULATION", fill=(250, 250, 250))
    return img


def ecrire_glb(sortie, couleur=(0.7, 0.5, 0.3), taille=(0.6, 0.5, 1.0), nom="simulation", os_=0, parties=()):
    """Écrit un .glb valide : une boîte par « partie » (au moins le corps), chacune avec son matériau. `os_` > 0
    ajoute un squelette simple et une animation « Idle » (pour que la Galerie ait de quoi jouer)."""
    positions, indices_tous = [], []
    noeuds, maillages, materiaux, accesseurs, vues = [], [], [], [], []
    blob = bytearray()

    def ajouter_vue(donnees, cible=None):
        while len(blob) % 4:
            blob.append(0)
        v = {"buffer": 0, "byteOffset": len(blob), "byteLength": len(donnees)}
        if cible:
            v["target"] = cible
        blob.extend(donnees)
        vues.append(v)
        return len(vues) - 1

    def boite(centre, dims, coul, nom_partie):
        cx, cy, cz = centre
        dx, dy, dz = (x / 2 for x in dims)
        pts = [(cx + sx * dx, cy + sy * dy, cz + sz * dz) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        tri = [0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3]
        vp = ajouter_vue(b"".join(struct.pack("<3f", *p) for p in pts), 34962)
        vi = ajouter_vue(struct.pack(f"<{len(tri)}H", *tri), 34963)
        accesseurs.append({"bufferView": vp, "componentType": 5126, "count": 8, "type": "VEC3",
                           "min": [min(p[k] for p in pts) for k in range(3)],
                           "max": [max(p[k] for p in pts) for k in range(3)]})
        accesseurs.append({"bufferView": vi, "componentType": 5123, "count": len(tri), "type": "SCALAR"})
        materiaux.append({"name": nom_partie, "pbrMetallicRoughness": {
            "baseColorFactor": [round(coul[0], 3), round(coul[1], 3), round(coul[2], 3), 1.0],
            "metallicFactor": 0.0, "roughnessFactor": 0.9}})
        maillages.append({"name": nom_partie, "primitives": [{"attributes": {"POSITION": len(accesseurs) - 2},
                                                              "indices": len(accesseurs) - 1,
                                                              "material": len(materiaux) - 1}]})
        noeuds.append({"name": nom_partie, "mesh": len(maillages) - 1})

    lx, ly, lz = taille
    boite((0.0, ly / 2, 0.0), (lx, ly, lz), couleur, "corps")
    for k, p in enumerate(parties):
        boite((lx * 0.2 * (1 if k % 2 else -1), ly * 0.8, lz * 0.5), (lx * 0.12, ly * 0.12, lz * 0.06),
              (0.05, 0.05, 0.05) if p == "yeux" else (0.4, 0.3, 0.2), p)
    g = {"asset": {"version": "2.0", "generator": "Atelier IA (simulation)"}, "scene": 0,
         "scenes": [{"nodes": list(range(len(noeuds)))}], "nodes": noeuds, "meshes": maillages,
         "materials": materiaux, "accessors": accesseurs, "bufferViews": vues, "extras": {"simulation": nom}}
    if os_:
        # Squelette d'un os (nœud à part) et animation « Idle » qui le fait monter et descendre d'un rien.
        os_noeud = len(noeuds)
        noeuds.append({"name": "Body", "translation": [0.0, 0.0, 0.0]})
        g["scenes"][0]["nodes"].append(os_noeud)
        g["skins"] = [{"joints": [os_noeud], "name": "squelette"}]
        vt = ajouter_vue(struct.pack("<3f", 0.0, 0.5, 1.0))
        vv = ajouter_vue(struct.pack("<9f", 0, 0, 0, 0, 0.02, 0, 0, 0, 0))
        accesseurs.append({"bufferView": vt, "componentType": 5126, "count": 3, "type": "SCALAR", "min": [0.0], "max": [1.0]})
        accesseurs.append({"bufferView": vv, "componentType": 5126, "count": 3, "type": "VEC3"})
        g["animations"] = [{"name": "Idle", "samplers": [{"input": len(accesseurs) - 2, "output": len(accesseurs) - 1,
                                                          "interpolation": "LINEAR"}],
                            "channels": [{"sampler": 0, "target": {"node": os_noeud, "path": "translation"}}]}]
    while len(blob) % 4:
        blob.append(0)
    g["buffers"] = [{"byteLength": len(blob)}]
    texte = json.dumps(g, separators=(",", ":")).encode("utf-8")
    texte += b" " * (-len(texte) % 4)
    os.makedirs(os.path.dirname(os.path.abspath(sortie)), exist_ok=True)
    with open(sortie, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(texte) + 8 + len(blob)))
        f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte)
        f.write(struct.pack("<II", len(blob), 0x004E4942) + bytes(blob))
    return sortie


def forme(moteur, reference, dossier):
    """Fausse chaîne 3D : une boîte de la couleur dominante de l'image de référence."""
    with _sur_la_carte():
        _attendre(2)
    couleur = _couleur(reference)
    try:
        from PIL import Image
        with Image.open(reference) as im:
            couleur = tuple(x / 255.0 for x in im.convert("RGB").resize((1, 1)).getpixel((0, 0)))
    except Exception:
        pass
    final = os.path.join(dossier, "modele.glb")
    for suffixe in ("_avant_dos.glb", "_dos.glb", "_dos.json"):  # comme la vraie chaîne : les restes de l'ancien dos
        if os.path.isfile(final[:-4] + suffixe):
            os.remove(final[:-4] + suffixe)
    ecrire_glb(final, couleur, nom=moteur)
    return final, f"simulation ({moteur})"


def lacet(glb, image=""):
    """Faux « sens du modèle » : connu (lacet 0, source « image ») dès qu'une image de référence existe, donnée ou
    posée à côté du modèle ; inconnu sinon, comme pour un .glb venu d'ailleurs."""
    connue = (image and os.path.exists(image)) or os.path.exists(os.path.join(os.path.dirname(glb), "reference.png"))
    return (0.0, "image") if connue else (None, "")


def parties_de(glb):
    """Noms des parties d'un faux modèle (ses matériaux, sauf le corps) : le faux squelette les garde."""
    from .controle import lire_glb
    try:
        return tuple(m.get("name") for m in lire_glb(glb).get("materials", []) if m.get("name") not in (None, "corps"))
    except (OSError, ValueError):
        return ()


def riguer(glb, squelette, sortie, rapport=None, lacet=None, retourner=False):
    """Faux squelette : le modèle garde ses parties (une boîte et un matériau par partie) et reçoit un os et une
    animation. Le rapport a le format de rigger.py : le sens n'est « vérifié » que si un lacet est donné."""
    _attendre()
    parties = parties_de(glb)
    ecrire_glb(sortie, _couleur(glb), nom=f"rig {squelette}", os_=1, parties=parties)
    if rapport:
        from .stockage import ecrire_json
        sens = {"source": "lacet", "lacet": lacet, "verifie": True} if lacet is not None else \
            {"source": "supposition", "verifie": False}
        ecrire_json(rapport, {"squelette": squelette, "modele": glb, "mode": "auto", "maillages_reunis": 1 + len(parties),
                              "materiaux": ["corps"] + list(parties), "sens": dict(sens, retourne=bool(retourner)),
                              "etirement": 1.0, "poids": {"sommets": 8 * (1 + len(parties)), "sans_poids_avant": 0,
                                                          "methode": "automatique", "sans_poids": 0, "groupes": 1},
                              "os": 1, "animations": 1, "simulation": True})


DOS = "dos simulé"  # ces mots dans une description : le faux dos n'est pas cohérent (voir dos())


def dos(glb, image, sortie, rapport, mode="auto", sujet="", vues_dos=()):
    """Fausse mesure du dos : le rapport de peindre_dos.py. Par défaut le dos est cohérent : rien n'est repeint, sauf
    en mode « toujours ». Dans la description du sujet : « dos simulé délavé » (le dos jure avec l'avant, il est
    repeint et cohérent après), « dos simulé tenace » (repeint, il jure encore), « dos simulé illisible » (la mesure
    ne se fait pas). `vues_dos` : les vraies vues de dos ; elles sont toutes « calées » plein dos, sauf celles dont
    le nom de fichier contient « ratee », écartées."""
    import shutil

    from .stockage import ecrire_json
    _attendre(0.5)
    sujet = (sujet or "").lower()
    r = {"fait": False, "repeint": False, "modele": glb, "image": image, "mode": mode, "simulation": True}
    if DOS + " illisible" in sujet:
        ecrire_json(rapport, dict(r, non_fait="la silhouette du modèle ne ressemble pas à l'image de référence (0.31)"))
        return
    juste = {"part_cachee": 0.5, "hors_teinte": 0.0, "clarte": 0.0, "saturation": 1.0, "incoherent": False,
             "raisons": []}
    jure = dict(juste, clarte=0.31, saturation=0.5, incoherent=True, raisons=["dos délavé"])
    avant = jure if DOS + " délavé" in sujet or DOS + " tenace" in sujet else juste
    r.update(fait=True, camera={"lacet": 0.0, "tangage": 0.0, "silhouette": 1.0}, dos_avant=avant, dos_apres=avant)
    vues = [{"image": v, "cherchee": "derrière", "silhouette": 0.4,
             "ecartee": "sa silhouette ne ressemble pas à celle du modèle (0.40)"}
            if "ratee" in os.path.basename(v).lower() else
            {"image": v, "cherchee": "derrière", "silhouette": 0.9, "lacet": 180.0, "tangage": 0.0, "ecart_au_dos": 0.0}
            for v in vues_dos or ()]
    if vues:
        r["vues"] = vues
    if mode == "toujours" or (mode == "auto" and avant["incoherent"]):
        shutil.copyfile(glb, sortie)
        with open(sortie, "ab") as f:
            f.write(b"\ndos repeint (simulation)")
        r.update(repeint=True, dos_apres=jure if DOS + " tenace" in sujet else juste,
                 parts={"vue": 0.4, "vues": 0.0, "miroir": 0.0, "moteur": 0.2, "recolore": 0.4})
        if any("ecartee" not in v for v in vues):  # une vraie vue de dos : le côté caché vient d'elle
            r["parts"] = {"vue": 0.4, "vues": 0.5, "miroir": 0.0, "moteur": 0.1, "recolore": 0.0}
    ecrire_json(rapport, r)


def miniature(glb, dossier, lacet=None):
    """Quatre fausses vues (face, dos, profil, dessus) : même format que le rendu Blender. Le sens reçu est écrit
    sur chaque vue."""
    from PIL import Image, ImageDraw
    _attendre(0.5)
    os.makedirs(dossier, exist_ok=True)
    r, v, b = (int(255 * x) for x in _couleur(glb))
    for k, vue in enumerate(("face", "dos", "profil", "dessus")):
        img = Image.new("RGB", (320, 320), "white")
        d = ImageDraw.Draw(img)
        d.rectangle([80 + 10 * k, 90, 240 - 10 * k, 250], fill=(r, v, b), outline=(30, 30, 30), width=3)
        d.text((8, 8), f"SIMULATION · {vue}" + ("" if lacet is None else f" · lacet {lacet:g}"), fill=(160, 30, 30))
        img.save(os.path.join(dossier, f"{vue}.png"))


def finir(glb, sortie, rapport, categorie, triangles=None, texture=None):
    """Fausse finition jeu : copie le modèle et écrit un rapport au format de finition_jeu.py."""
    from . import controle
    _attendre()
    shutil.copy(glb, sortie)
    m = controle.modele(sortie)["mesures"]
    budgets = {"creature": (8000, 12000), "boss": (25000, 40000), "legendaire": (25000, 40000),
               "decor": (2000, 6000), "objet": (1000, 3000)}
    perf = {"triangles": m.get("triangles", 0), "sommets": m.get("sommets", 0), "materiaux": m.get("materiaux", 1),
            "textures": [], "os": m.get("os", 0), "memoire_mo": 0.1,
            "budget_triangles": [int(triangles), int(int(triangles) * 1.25)] if triangles
            else list(budgets.get(categorie, budgets["creature"])), "categorie": categorie,
            **({"texture_px": int(texture)} if texture else {}),
            "badge": "vert"}
    from .stockage import ecrire_json
    ecrire_json(rapport, {"avant": perf, "apres": perf, "etapes": ["simulation"], "secondes": 0.0})


def decouper(glb, sortie, rapport, categorie):
    _attendre()
    parties = ("yeux", "sabots") if categorie in ("quadrupede", "cerf") else ("yeux",)
    ecrire_glb(sortie, _couleur(glb), nom="parties", parties=parties)
    from .stockage import ecrire_json
    ecrire_json(rapport, {"entree": glb, "categorie": categorie, "lacet": 0.0,
                          "parties": dict({p: 12 for p in parties}, corps=12)})


def parties_ia(moteur, sortie, rapport, noms):
    """Faux PartCrafter / HoloPart : un modèle en parties (une boîte et un matériau par partie) et son rapport."""
    with _sur_la_carte():
        _attendre(2)
    ecrire_glb(sortie, _couleur(moteur), nom=moteur, parties=tuple(noms))
    from .stockage import ecrire_json
    ecrire_json(rapport, {"parties": ["corps"] + list(noms), "generation_s": 0.1, "simulation": True})
    return sortie


def remplacer_partie(ancien, partie, couleur, sortie):
    """Faux remplacement d'une partie : le modèle par parties, récrit avec les mêmes parties."""
    _attendre()
    from .controle import lire_glb
    noms = [m.get("name") for m in lire_glb(ancien).get("materials", []) if m.get("name") not in (None, "corps")]
    ecrire_glb(sortie, _couleur(f"{partie}|{couleur}"), nom=f"partie {partie}", parties=tuple(noms))
    return sortie


def planche(png):
    """Fausse planche de contrôle (4 angles) : une image grise au bon format."""
    from PIL import Image
    os.makedirs(os.path.dirname(os.path.abspath(png)), exist_ok=True)
    Image.new("RGB", (1280, 320), (210, 210, 215)).save(png)
    return png


DEFAUT_VISION = "défaut simulé"  # ces mots dans une description : le faux modèle de vision local trouve un défaut


DEFAUT_MINEUR = "petit défaut simulé"  # … un défaut mineur seulement : l'image part quand même en 3D
MAUVAISE_ESPECE = "espèce simulée fausse"  # … un défaut bloquant, avec une bonne note : l'image est refaite
FORME_RATEE = "forme simulée ratée"  # … un défaut bloquant sur la forme 3D seulement (pas sur l'image) : autre moteur
PEINTURE_RATEE = "peinture simulée ratée"  # … la forme est bonne, pas ses couleurs : à revoir, sans rien retenir
PANNE_VISION = "vision en panne"  # ces mots dans une description : le faux modèle de vision local plante


def attendre_controle():
    """Faux temps de réponse du contrôle par l'API (ATELIER_SIMULATION_DELAI_CONTROLE, en secondes ; 0 par défaut) :
    pour essayer ce qui se passe quand l'Atelier s'arrête pendant un contrôle."""
    try:
        delai = float(os.environ.get("ATELIER_SIMULATION_DELAI_CONTROLE", "0") or 0)
    except ValueError:
        delai = 0.0
    if delai > 0:
        time.sleep(delai)


def verdict_vision(images, description="", contexte=""):
    """Faux modèle de vision local : même forme de verdict que l'API. « défaut simulé jusqu'à l'essai N » dans la
    description : le défaut n'est vu que pendant les N premiers essais de la boucle de reprise (le contexte dit
    « essai n sur m »), pour essayer une reprise qui finit par réussir."""
    with _sur_la_carte():
        _attendre()
    if PANNE_VISION in str(description):
        raise RuntimeError("panne simulée du modèle de vision local")
    essai = re.search(r"essai (\d+) sur \d+", str(contexte))
    if "forme 3D d'un sujet" in str(contexte):
        # La forme 3D a ses propres mots : « défaut simulé » ne vaut que pour l'image et le contrôle du résultat.
        if PEINTURE_RATEE in str(description):
            # Comme l'API aux essais du PC : elle marque la peinture « bloquant » ; la boucle la range à part.
            return {"ok": False, "note": 3, "defauts": ["[BLOQUANT] Vue dos : texture baveuse et étirée, dos incohérent "
                                                        "avec l'avant (peinture simulée ratée)",
                                                        "[BLOQUANT] Vue de dessus : le corps est écrasé et illisible",
                                                        "[BLOQUANT] Référence : une ombre portée est visible au sol"],
                    "resume": "Contrôle local simulé : peinture ratée."}
        jusque = re.search(FORME_RATEE + r" jusqu'à l'essai (\d+)", str(description))
        if FORME_RATEE not in str(description) or (jusque and essai and int(essai.group(1)) > int(jusque.group(1))):
            return {"ok": True, "note": 8, "defauts": [], "resume": "Contrôle local simulé : forme correcte."}
        return {"ok": False, "note": 3, "defauts": ["[BLOQUANT] pattes arrière fondues en un seul bloc (forme simulée "
                                                    "ratée)", "[MINEUR] texture un peu floue sur le flanc"],
                "resume": "Contrôle local simulé : forme ratée."}
    jusque = re.search(DEFAUT_VISION + r" jusqu'à l'essai (\d+)", str(description))
    if jusque and essai and int(essai.group(1)) > int(jusque.group(1)):
        return {"ok": True, "note": 8, "defauts": [], "resume": "Contrôle local simulé : défaut corrigé."}
    if MAUVAISE_ESPECE in str(description):
        return {"ok": True, "note": 7, "defauts": ["[BLOQUANT] mauvaise espèce : ce n'est pas l'animal demandé "
                                                   "(espèce simulée fausse)", "[MINEUR] ombre légère sous le sujet"],
                "resume": "Contrôle local simulé : mauvaise espèce."}
    if DEFAUT_MINEUR in str(description):
        return {"ok": False, "note": 5, "defauts": ["[MINEUR] ailes ouvertes au lieu de repliées (petit défaut simulé)",
                                                    "[mineur] ombre légère sous le sujet"],
                "resume": "Contrôle local simulé : deux défauts mineurs."}
    if DEFAUT_VISION in str(description):
        return {"ok": False, "note": 4, "defauts": ["vue face : défaut simulé (demandé par la description)"],
                "resume": "Contrôle local simulé : un défaut."}
    return {"ok": True, "note": 8, "defauts": [], "resume": f"Contrôle local simulé de {len(images)} image(s)."}


def son(sortie, duree, graine=0):
    """Faux son : une note (dont la hauteur dépend de la graine) avec un fondu, en WAV 16 bits mono."""
    with _sur_la_carte():
        _attendre()
    sr = 22050
    n = max(1, int(float(duree) * sr))
    freq = 220.0 * (1 + (int(graine) % 12) / 12.0)
    os.makedirs(os.path.dirname(os.path.abspath(sortie)), exist_ok=True)
    fondu = max(1, min(n // 4, sr // 50))
    pas = 2 * math.pi * freq / sr
    trames = array.array("h", (int(19660 * min(1.0, i / fondu, (n - 1 - i) / fondu) * math.sin(pas * i))
                               for i in range(n)))
    if sys.byteorder == "big":
        trames.byteswap()
    with wave.open(sortie, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(trames.tobytes())
    return f"{n / sr:.2f} s, simulation"
