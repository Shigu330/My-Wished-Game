"""Travaux « image » et « sol » (texture de sol répétable)."""
import os

import numpy as np
from PIL import Image, ImageFilter
from PIL.PngImagePlugin import PngInfo

from noyau import projets, registre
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
    return IMAGES.generer(m["moteur"], prompt, neg, w, h, int(graine), m.get("venv") or "venv_flux")


def format_de(nom):
    return FORMATS.get(NOMS_FORMATS.get(nom, nom), FORMATS["carre"])


def prompt_image(p, desc, fmt):
    return (desc or "").strip() + format_de(fmt)[2]


def faire_image(t, p):
    q = t["params"]
    w, h, _ = format_de(q.get("format", "carre"))
    desc = q.get("description", "")
    prompt = q.get("prompt_brut") or prompt_image(p, desc, q.get("format", "carre"))
    neg = q.get("eviter") or projets.prompts(p).get("negatif_image", "")
    dossier = os.path.join(p["resultats"], "images")
    sorties = []
    for i in range(int(q.get("nombre", 1))):
        g = int(q.get("graine", 7)) + i
        img = generer(t["modele"], prompt, neg, w, h, g)
        nom = f"{horodate()}_{g}"
        infos = {"Description": desc, "Prompt": prompt, "Version_de": q.get("version_de", ""), "A eviter": neg,
                 "Format": q.get("format", "carre"), "Graine": str(g), "Modele": registre.entree(t["modele"])["nom"],
                 "Modele_id": t["modele"], "Projet": p["id"], "Comparaison": t.get("comparaison") or ""}
        meta = PngInfo()
        for k, v in infos.items():
            meta.add_itxt(k, str(v))
        for d in (C["mes_images"], dossier):
            os.makedirs(d, exist_ok=True)
            img.save(os.path.join(d, nom + ".png"), pnginfo=meta)
            ecrire_infos(os.path.join(d, nom), infos)
        sorties.append(os.path.join(dossier, nom + ".png"))
    return {"images": sorties, "prompt": prompt}, f"{len(sorties)} image(s)"


def rendre_repetable(src, dst):
    """Texture répétable (demi-décalage et fondu des bords), normale dérivée, aperçu 3×3."""
    a = np.asarray(Image.open(src).convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32)
    decale = np.roll(np.roll(a, 512, 0), 512, 1)
    wx = np.sin(np.pi * (np.arange(1024) + 0.5) / 1024)
    poids = np.clip(np.outer(wx, wx) * 1.6, 0, 1)[..., None]
    img = Image.fromarray(np.clip(a * poids + decale * (1 - poids), 0, 255).astype(np.uint8))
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
    ton = ", slightly cooler and more muted colors" if froid else ", warm muted colors"
    pal = PALETTES.get(palette, palette or "")
    pal = f", palette of {pal}" if pal else ""
    return f"a flat patch of {desc.strip()}{pal}{ton}, {projets.prompts(p).get('sol', '')}".rstrip(", ")


def faire_sol(t, p):
    q = t["params"]
    prompt = q.get("prompt_brut") or prompt_sol(p, q["description"], q.get("palette", ""), q.get("froid", False))
    img = generer(t["modele"], prompt, "", 1024, 1024, int(q.get("graine", 7)))
    base = os.path.join(p["resultats"], "sols", f"{horodate()}_{q.get('graine', 7)}")
    img.save(base + "_brut.png")
    rendre_repetable(base + "_brut.png", base + ".png")
    ecrire_infos(base, {"Description": q["description"], "Prompt": prompt, "Version_de": q.get("version_de", ""),
                        "Palette": q.get("palette", ""), "Froid": q.get("froid", False), "Graine": q.get("graine", 7),
                        "Modele": registre.entree(t["modele"])["nom"], "Modele_id": t["modele"], "Projet": p["id"]})
    return {"texture": base + ".png", "normale": base + "_normale.png", "apercu_3x3": base + "_3x3.png", "prompt": prompt}, \
        "texture répétable + normale"
