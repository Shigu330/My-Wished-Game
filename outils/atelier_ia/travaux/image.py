"""Travaux « image » et « sol » (texture de sol répétable)."""
import os

import numpy as np
from PIL import Image, ImageFilter
from PIL.PngImagePlugin import PngInfo

from noyau import file, projets, registre, simulation, vision
from noyau.config import C
from noyau.outils import IMAGES, ecrire_infos, horodate

FORMATS = {"carre": (1024, 1024, ""), "paysage": (1344, 768, ""), "portrait": (768, 1344, ""),
           "icone": (1024, 1024, ", seul au centre de l'image, entièrement visible, posé sur un fond entièrement "
                                 "blanc et uni.")}
NOMS_FORMATS = {"Carré (1024 × 1024)": "carre", "Paysage (1344 × 768)": "paysage", "Portrait (768 × 1344)": "portrait",
                "Icône (fond uni, facile à détourer)": "icone"}
PALETTES = {"Étage 1 · Les Racines (verts chauds, ocre)": "warm greens and ochre-brown earth",
            "Étage 2 · Les Bassins (bleu-vert, sable)": "blue-green and pale sand",
            "Étage 3 · La Fracture (roche sombre, cyan)": "dark rock with cyan crystal accents",
            "Étage 4 · Les Fournaises (cendre, rouge)": "ash grey, black and ember red",
            "Étage 5 · Les Hauts-Vents (pâle, vert sauge)": "pale stone and sage green",
            "Étage 6 · Le Ciel captif (cuivre, gris)": "copper and storm grey",
            "Étage 7 · Le Faîte (or, vert profond)": "golden and deep green",
            "Libre (pas de palette imposée)": ""}


def generer(modele, prompt, negatif, w, h, graine):
    """Une image avec un modèle du registre (le moteur reste chargé pour l'image suivante)."""
    m = registre.entree(modele)
    # Prompt négatif : seulement Qwen normal (30 étapes). Avec Lightning, il double le temps (guidage) pour un gain
    # faible ; Z-Image et FLUX schnell tournent sans guidage et l'ignorent. Les « no … » du prompt positif restent.
    neg = negatif if m["moteur"] == "qwen" else ""
    with file.carte("image:" + m["moteur"]):  # la carte n'est tenue que le temps de la génération
        if simulation.active():
            return simulation.image(prompt, w, h, graine)
        return IMAGES.generer(m["moteur"], prompt, neg, w, h, int(graine), m.get("venv") or "venv_flux")


def dossiers_images(p):
    """Où vont les images d'un projet : son dossier de résultats, et pour le projet par défaut aussi « Mes images
    IA » (le dossier de jonathan). Les autres projets restent entièrement chez eux."""
    d = [os.path.join(p["resultats"], "images")]
    if p["id"] == C.get("projet_defaut", "pacte_de_cendre") and C.get("mes_images"):
        d.insert(0, C["mes_images"])
    return d


def format_de(nom):
    return FORMATS.get(NOMS_FORMATS.get(nom, nom), FORMATS["carre"])


def prompt_image(p, desc, fmt, traduire=False):
    return vision.sujet_anglais((desc or "").strip(), "", appeler=traduire) + format_de(fmt)[2]


def faire_image(t, p):
    q = t["params"]
    w, h, _ = format_de(q.get("format", "carre"))
    desc = q.get("description", "")
    prompt = vision.prompt_traduit(q, q.get("prompt_brut") or prompt_image(p, desc, q.get("format", "carre"),
                                                                           traduire=True))
    neg = q.get("eviter") or projets.prompts(p).get("negatif_image", "")
    dossier = os.path.join(p["resultats"], "images")
    nombre = max(1, int(q.get("nombre", 1) or 1))
    sorties = []
    for i in range(nombre):
        g = int(q.get("graine", 7)) + i
        if nombre > 1:
            file.progresser(t, f"image {i + 1}/{nombre}", i / nombre)

        def une(g=g):
            img = generer(t["modele"], prompt, neg, w, h, g)
            nom = f"{horodate()}_{g}"
            infos = {"Description": desc, "Prompt": prompt, "Version_de": q.get("version_de", ""), "A eviter": neg,
                     "Format": q.get("format", "carre"), "Graine": str(g), "Modele": registre.entree(t["modele"])["nom"],
                     "Modele_id": t["modele"], "Projet": p["id"], "Comparaison": t.get("comparaison") or ""}
            meta = PngInfo()
            for k, v in infos.items():
                meta.add_itxt(k, str(v))
            for d in dossiers_images(p):
                os.makedirs(d, exist_ok=True)
                img.save(os.path.join(d, nom + ".png"), pnginfo=meta)
                ecrire_infos(os.path.join(d, nom), infos)
            return os.path.join(dossier, nom + ".png")
        sorties.append(file.etape(t, f"image_{i + 1}", une))
    return {"images": sorties, "prompt": prompt}, f"{len(sorties)} image(s)"


def _sans_couture(a, axe):
    """Fond l'image avec elle-même décalée d'une moitié le long d'un axe : au bord, il ne reste que la copie décalée
    (son milieu, continu) ; au milieu, que l'original. Un axe après l'autre : en un seul passage sur les deux axes à
    la fois, les milieux des quatre bords gardaient une couture visible."""
    n = a.shape[axe]
    # 02/12 (jonathan : « pour beaucoup le flou ») : l'ancien fondu (sin × 1,6) superposait deux images sur près de la
    # moitié de la texture. Maintenant la copie décalée (nette, continue au raccord des bords) fait presque toute la
    # texture ; l'original ne la remplace que sur une bande étroite autour de la couture du milieu (8 % de la largeur),
    # avec un fondu de 4 % de chaque côté.
    x = np.abs(np.arange(n) + 0.5 - n / 2) / n
    poids = np.clip((0.08 - x) / 0.04, 0, 1)  # 1 = original (bande du milieu), 0 = copie décalée
    poids = poids[None, :, None] if axe == 1 else poids[:, None, None]
    return a * poids + np.roll(a, n // 2, axe) * (1 - poids)


def rendre_repetable(src, dst):
    """Texture répétable (demi-décalage et fondu des bords, un axe puis l'autre), normale dérivée, aperçu 3×3."""
    a = np.asarray(Image.open(src).convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32)
    a = _sans_couture(_sans_couture(a, 1), 0)
    img = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    img.save(dst)
    lum = np.asarray(img.convert("L").filter(ImageFilter.GaussianBlur(1.5)), np.float32) / 255.0
    dx = (np.roll(lum, -1, 1) - np.roll(lum, 1, 1)) * 2.0
    dy = (np.roll(lum, -1, 0) - np.roll(lum, 1, 0)) * 2.0
    n = np.dstack([-dx, -dy, np.ones_like(lum)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    Image.fromarray(((n * 0.5 + 0.5) * 255).astype(np.uint8)).save(dst.replace(".png", "_normale.png"))
    petite = img.resize((341, 341), Image.LANCZOS)
    planche = Image.new("RGB", (1023, 1023))
    for i in range(3):
        for j in range(3):
            planche.paste(petite, (i * 341, j * 341))
    planche.save(dst.replace(".png", "_3x3.png"))


def prompt_sol(p, desc, palette, froid):
    # 02/12 (jonathan : « la majeure partie n'est pas bonne ») : plus de « muted » (textures beiges et ternes) ; vue du
    # dessus stricte, grandes formes lisibles, sans ombre ni objet (bloc « sol » du projet).
    ton = ", slightly cooler colors" if froid else ""
    pal = PALETTES.get(palette, palette or "")
    pal = f", palette of {pal}" if pal else ""
    return f"seamless tileable texture of {desc.strip()}{pal}{ton}, {projets.prompts(p).get('sol', '')}".rstrip(", ")


# Négatif des textures (le modèle lent l'utilise) : Qwen dessinait des scènes de jeu en vue isométrique, avec des
# arbres, des rochers posés et même un personnage (essai du 02/12).
NEGATIF_SOL = ("isometric view, perspective, horizon, scene, landscape, objects, characters, people, trees, bushes, "
               "buildings, cast shadows, pixel art, border, frame")


def faire_sol(t, p):
    q = t["params"]
    prompt = q.get("prompt_brut") or prompt_sol(p, q["description"], q.get("palette", ""), q.get("froid", False))
    base = file.etape(t, "nom", lambda: os.path.join(p["resultats"], "sols", f"{horodate()}_{q.get('graine', 7)}"))
    os.makedirs(os.path.dirname(base), exist_ok=True)

    def brut():
        generer(t["modele"], prompt, NEGATIF_SOL, 1024, 1024, int(q.get("graine", 7))).save(base + "_brut.png")
        return base + "_brut.png"
    rendre_repetable(file.etape(t, "image", brut), base + ".png")
    ecrire_infos(base, {"Description": q["description"], "Prompt": prompt, "Version_de": q.get("version_de", ""),
                        "Palette": q.get("palette", ""), "Froid": q.get("froid", False), "Graine": q.get("graine", 7),
                        "Modele": registre.entree(t["modele"])["nom"], "Modele_id": t["modele"], "Projet": p["id"]})
    return {"texture": base + ".png", "normale": base + "_normale.png", "apercu_3x3": base + "_3x3.png", "prompt": prompt}, \
        "texture répétable + normale"
