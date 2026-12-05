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
    # Le négatif assemblé avec le prompt (celui d'un objet n'interdit ni socle ni arme), sinon celui du projet.
    neg = q.get("eviter") or q.get("negatif_assemble") or projets.prompts(p).get("negatif_image", "")
    dossier = os.path.join(p["resultats"], "images")
    nombre = max(1, int(q.get("nombre", 1) or 1))
    sorties = []
    for i in range(nombre):
        g = int(q.get("graine", 7)) + i
        if nombre > 1:
            file.progresser(t, f"image {i + 1}/{nombre}", i / nombre)

        def une(g=g):
            if q.get("source") and registre.entree(t["modele"])["moteur"].startswith("qwen") and not simulation.active():
                # Image-à-image (02/12) : une image existante (un rendu du dos d'un modèle 3D, par exemple) redessinée
                # avec le prompt, sa composition gardée ; `force` de 0 (rien ne change) à 1 (tout est redessiné).
                m = registre.entree(t["modele"])
                with file.carte("image:" + m["moteur"]), Image.open(q["source"]) as src:
                    img = IMAGES.generer(m["moteur"], prompt, neg, w, h, g,
                                         m.get("venv") or "venv_flux",
                                         retouche={"image": src.convert("RGB"), "force": float(q.get("force", 0.4))})
            else:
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


def _finir_texture(img, dst):
    """Enregistre la texture, sa normale dérivée et son aperçu 3 × 3."""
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


def rendre_repetable(src, dst):
    """Texture répétable par fondu (demi-décalage et fondu des bords, un axe puis l'autre), normale, aperçu 3×3.
    Méthode de secours (moteurs sans retouche) : là où les deux copies se croisent, elles se superposent (la
    « croix floue » vue au milieu des textures du 02/12)."""
    a = np.asarray(Image.open(src).convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32)
    a = _sans_couture(_sans_couture(a, 1), 0)
    _finir_texture(Image.fromarray(np.clip(a, 0, 255).astype(np.uint8)), dst)


# Raccord par retouche (02/12) : l'image est décalée d'une demi-largeur dans les deux sens ; ses bords deviennent son
# ancien milieu (continu, donc la texture se répète sans couture) et les anciens bords forment une croix au milieu.
# Le modèle REDESSINE cette croix (retouche d'une zone, Qwen), au lieu de superposer deux images : plus de croix floue.
RACCORD_BANDE = 0.07   # demi-largeur de la croix refaite, en part du côté (14 % du côté en tout)
RACCORD_FONDU = 0.03   # fondu entre le dessin refait et l'image, de chaque côté de la croix
RACCORD_FORCE = 0.95   # force de la retouche dans la croix (1 = tout redessiner)


def masque_croix(n, bande=RACCORD_BANDE, fondu=RACCORD_FONDU):
    """(masque doux 0-1 pour le collage, masque net pour le modèle) d'une croix centrée sur une image n × n."""
    x = np.abs(np.arange(n) + 0.5 - n / 2) / n
    ligne = np.clip((bande + fondu - x) / fondu, 0, 1)
    doux = np.maximum(ligne[None, :], ligne[:, None])
    return doux, Image.fromarray(((doux > 0) * 255).astype(np.uint8))


def raccorder(src, dst, refaire):
    """Texture répétable par retouche : `refaire(image décalée, masque)` rend l'image avec la croix redessinée. Hors
    de la croix, les pixels d'origine sont recollés : les bords restent exactement continus d'un côté à l'autre."""
    a = np.asarray(Image.open(src).convert("RGB").resize((1024, 1024), Image.LANCZOS), np.float32)
    n = a.shape[0]
    decale = np.roll(np.roll(a, n // 2, 0), n // 2, 1)
    doux, net = masque_croix(n)
    refait = np.asarray(refaire(Image.fromarray(decale.astype(np.uint8)), net).convert("RGB").resize((n, n)),
                        np.float32)
    m = doux[:, :, None]
    _finir_texture(Image.fromarray(np.clip(decale * (1 - m) + refait * m, 0, 255).astype(np.uint8)), dst)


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
    """Texture de sol : image brute, raccords (redessinés par Qwen ; fondu pour les autres moteurs), normale, aperçu
    3 × 3 ; puis contrôle (mesures et vision) et nouvel essai si elle est refusée (travaux/boucle.texture_de_sol).
    `source` (facultatif) : une texture CC0 repeinte par image-à-image (`force` : 0,6 par défaut) au lieu d'une image
    tirée du seul prompt."""
    from travaux import boucle
    q = t["params"]
    prompt = q.get("prompt_brut") or prompt_sol(p, q["description"], q.get("palette", ""), q.get("froid", False))
    base = file.etape(t, "nom", lambda: os.path.join(p["resultats"], "sols", f"{horodate()}_{q.get('graine', 7)}"))
    os.makedirs(os.path.dirname(base), exist_ok=True)
    m = registre.entree(t["modele"])
    # Raccord des bords : « rouleau » (Qwen : la texture est répétable dès la génération, voir modeles_images.rouleau),
    # « retouche » (la croix du milieu redessinée ; essai du 02/12 : une bande lisse et fade, refusée par le contrôle)
    # ou « fondu » (les autres moteurs, et la simulation).
    raccord = C.get("sol_raccord", "rouleau") if m["moteur"].startswith("qwen") and not simulation.active() else "fondu"

    def fabriquer(n, consignes, b):
        graine = int(q.get("graine", 7)) + (n - 1) * 7919
        pr = ", ".join([prompt] + consignes)

        def brut():
            if q.get("source") and m["moteur"].startswith("qwen") and not simulation.active():
                # Image-à-image depuis une texture CC0 déjà vue du dessus et sans couture : le modèle la repeint
                # dans le style du jeu, la forme d'ensemble (vue, motif) reste celle de la source.
                with file.carte("image:" + m["moteur"]), Image.open(q["source"]) as src:
                    IMAGES.generer(m["moteur"], pr, NEGATIF_SOL, 1024, 1024, graine, m.get("venv") or "venv_flux",
                                   retouche={"image": src.convert("RGB"), "force": float(q.get("force", 0.6)), "repetable": True}
                                   ).save(b + "_brut.png")
            elif raccord == "rouleau":
                with file.carte("image:" + m["moteur"]):
                    IMAGES.generer(m["moteur"], pr, NEGATIF_SOL, 1024, 1024, graine, m.get("venv") or "venv_flux",
                                   retouche={"repetable": True}).save(b + "_brut.png")
            elif simulation.active():
                with file.carte("image:" + m["moteur"]):
                    simulation.texture(pr, 1024, 1024, graine).save(b + "_brut.png")
            else:
                generer(t["modele"], pr, NEGATIF_SOL, 1024, 1024, graine).save(b + "_brut.png")
            return b + "_brut.png"
        src = file.etape(t, f"image_{n}", brut)
        if raccord == "rouleau":
            with Image.open(src) as im:
                _finir_texture(im.convert("RGB").resize((1024, 1024), Image.LANCZOS), b + ".png")
        elif raccord == "retouche":
            def refaire(img, masque):
                with file.carte("image:" + m["moteur"]):
                    return IMAGES.generer(m["moteur"], pr, NEGATIF_SOL, 1024, 1024, graine,
                                          m.get("venv") or "venv_flux",
                                          retouche={"image": img, "masque": masque, "force": RACCORD_FORCE})
            raccorder(src, b + ".png", refaire)
        else:
            rendre_repetable(src, b + ".png")
        return graine

    cle = "sol:atelier_" + os.path.basename(base + "_3x3.png")
    fiche = boucle.texture_de_sol(fabriquer, base, p, cle, q["description"], t.get("id", ""),
                                  essais_max=1 if q.get("boucle") is False else q.get("essais"),
                                  annoncer=lambda x: file.progresser(t, "texture : " + x, 0))
    ecrire_infos(base, {"Description": q["description"], "Prompt": prompt, "Version_de": q.get("version_de", ""),
                        "Palette": q.get("palette", ""), "Froid": q.get("froid", False), "Graine": fiche["graine"],
                        "Modele": m["nom"], "Modele_id": t["modele"], "Projet": p["id"],
                        "Raccord": raccord, "Essais": len(fiche["essais"]),
                        "Refusee": fiche.get("refusee", "")})
    r = {"texture": base + ".png", "normale": base + "_normale.png", "apercu_3x3": base + "_3x3.png", "prompt": prompt,
         "essais": fiche["essais"], "garde": fiche["garde"]}
    if fiche.get("refusee"):
        r["alertes"] = [fiche["refusee"]]
    return r, f"texture répétable + normale ({len(fiche['essais'])} essai{'s' if len(fiche['essais']) > 1 else ''}"         + (", refusée" if fiche.get("refusee") else "") + ")"
