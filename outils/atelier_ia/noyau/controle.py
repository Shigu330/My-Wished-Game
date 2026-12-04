"""Contrôle automatique des résultats : un travail « fini sans erreur » n'est pas forcément un bon résultat.
Après chaque travail, l'Atelier ouvre ce qu'il a produit et vérifie le minimum mesurable :

- image : elle s'ouvre, elle a la bonne taille, elle n'est pas unie (toute noire, toute blanche) ;
- modèle 3D (.glb) : fichier glTF valide, des triangles, pas vide ; nombre de matériaux, de textures, d'os,
  d'animations (un modèle « animé » sans animation est signalé) ; trous et déchirures (bords ouverts) ;
- son (.wav) : durée proche de la demande, pas de silence, pas de saturation.

Le résultat du contrôle ({ok, alertes, mesures}) est rangé avec la demande et montré dans la Galerie : une alerte
ne rejette rien, elle dit seulement à jonathan et à Claude où regarder d'abord. Seule exception, le REFUS : un modèle
qui contient plus d'un personnage (règle de jonathan du 03/12/2026) met la demande en échec, avant toute note. Bibliothèque standard seulement
(plus Pillow pour les images et numpy pour les trous, déjà utilisés partout)."""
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


# Textures de sol (02/12). Mesures sur 47 textures du PC, image réduite à 512 px : les Z-Image jugées floues et ternes
# par jonathan ont un détail fin (écart moyen à l'image floutée, × 100) de 0,1 à 0,5 et un contraste (écart type de la
# luminosité) de 0,01 à 0,08 ; les Qwen nettes, de 1,1 à 2,3 et de 0,11 à 0,19. Avec ces deux seuils, 25 Z-Image sur
# 25 sont signalées et 12 Qwen sur 12 passent.
TEXTURE_NETTETE_MIN = 0.6
TEXTURE_CONTRASTE_MIN = 0.09


def texture(fichier):
    """Netteté et contraste d'une texture de sol (sans IA). La perspective, les objets posés et les coutures sont
    laissés au contrôle par vision : aucune mesure simple ne les séparait sur les essais du 02/12."""
    try:
        from PIL import Image, ImageFilter
        import numpy as np
        with Image.open(fichier) as im:
            g = im.convert("L").resize((512, 512), Image.LANCZOS)
        a = np.asarray(g, np.float32) / 255
        flou = np.asarray(g.filter(ImageFilter.GaussianBlur(1.0)), np.float32) / 255
        m = {"nettete": round(float(np.abs(a - flou).mean() * 100), 2), "contraste": round(float(a.std()), 3)}
    except Exception as e:
        return _rapport({}, [f"texture illisible : {type(e).__name__}"])
    alertes = []
    if m["nettete"] < TEXTURE_NETTETE_MIN:
        alertes.append(f"texture floue (netteté {m['nettete']} ; il faut au moins {TEXTURE_NETTETE_MIN})")
    if m["contraste"] < TEXTURE_CONTRASTE_MIN:
        alertes.append(f"texture terne ou presque unie (contraste {m['contraste']} ; il faut au moins "
                       f"{TEXTURE_CONTRASTE_MIN})")
    return _rapport(m, alertes)


# Bords d'une image de référence (SUIVI P-128). La 3D se fait depuis UNE image : un cadre, un décor ou un sol autour
# du sujet finissent dans le modèle (cas du nain de jonathan, 01/12 : cadre de pierre sombre au lieu du fond blanc).
BORD_LARGEUR = 0.03      # bande regardée sur chaque côté : 3 % du petit côté de l'image
BORD_COTE_REFUS = 0.15   # un côté est fautif si plus de 15 % de sa bande n'est pas du fond clair (0,25 jusqu'au
                         # 01/12 : une aile coupée sur 23,9 % d'un bord passait, vu sur le PC)
BORD_TEINTE = 0.06       # un sol clair (sable) est plus teinté que le fond des côtés, au-dessus de lui, d'au moins cela
BORD_TOTAL_REFUS = 0.15  # l'image est refusée si plus de 15 % de tout le tour n'est pas du fond clair
MORCEAUX_GRILLE = 192    # l'image est réduite à ce côté pour chercher ce qui est posé autour du sujet
MORCEAUX_BAS = 0.55      # … dans le bas de l'image seulement (plus bas que cette part de la hauteur) : c'est le sol
MORCEAUX_REFUS = 0.004   # part de l'image, en morceaux séparés du sujet, au-delà de laquelle c'est un sol ou un décor
                         # (images du PC du 02/12 : écureuil et aigle sans sol 0 et 0,001 ; pangolin aux cailloux
                         # 0,009, renard sur du sable 0,014, tortue au sable et aux cailloux 0,047)
MORCEAU_NET = 0.20       # un caillou a un bord net : une marche de couleur d'au moins cela entre deux points voisins
MORCEAU_CHAUD = 0.03     # un tas de sable, même doux, est plus rouge que bleu d'au moins cela ; une ombre non
NOMS_COTES = {"haut": "du haut", "bas": "du bas", "gauche": "de gauche", "droite": "de droite"}


def morceaux_au_sol(rgb):
    """Ce qui est posé autour du sujet, en bas de l'image : cailloux, tas de sable, feuilles (vu sur le PC le 02/12 :
    un renard sur du sable clair et une tortue entre des cailloux passaient le contrôle des bords, parce que rien
    ne touchait le bord). Le fond est ce qu'on atteint depuis les bords de l'image en restant sur du clair sans
    teinte et sans marche de couleur ; le plus gros morceau du reste est le sujet (avec son ombre, qui le touche) ;
    les autres morceaux, s'ils commencent dans le bas de l'image, sont le sol. Un sujet blanc sans contour se
    confond avec le fond, et ses parties sombres (yeux, truffe, pattes) font alors des morceaux à toutes les
    hauteurs : quand le haut de l'image en porte la moitié de ce que porte le bas, on ne dit rien.
    Une ombre séparée du sujet (un héron dont l'ombre s'étire à côté des pattes, un sujet qui nage ou qui vole :
    vu sur le PC le 02/12, deux bonnes images refusées) n'est pas un sol : c'est un morceau doux, sans bord net, et
    gris ou bleuté. Un tas de sable est doux lui aussi, mais d'une teinte chaude : il reste compté.
    Rend (part de l'image, nombre de morceaux)."""
    import numpy as np
    from PIL import Image
    G = MORCEAUX_GRILLE
    petit = np.asarray(Image.fromarray((np.clip(rgb, 0, 1) * 255).astype(np.uint8)).resize((G, G), Image.BOX),
                       dtype=np.float32) / 255.0
    clarte = petit @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    clair = ((clarte > 0.80) & (petit.max(axis=2) - petit.min(axis=2) < 0.10)).tolist()
    # Deux voisins se suivent sans marche : le fond passe de l'un à l'autre (un dégradé, pas le bord d'un objet).
    vers_bas = (np.abs(petit[1:] - petit[:-1]).max(axis=2) < 0.04).tolist()
    vers_droite = (np.abs(petit[:, 1:] - petit[:, :-1]).max(axis=2) < 0.04).tolist()
    fond = [[False] * G for _ in range(G)]
    pile = [(i, j) for i in range(G) for j in range(G) if (i in (0, G - 1) or j in (0, G - 1)) and clair[i][j]]
    for i, j in pile:
        fond[i][j] = True
    while pile:
        i, j = pile.pop()
        for u, v, passe in ((i - 1, j, i > 0 and vers_bas[i - 1][j]), (i + 1, j, i < G - 1 and vers_bas[i][j]),
                            (i, j - 1, j > 0 and vers_droite[i][j - 1]), (i, j + 1, j < G - 1 and vers_droite[i][j])):
            if passe and clair[u][v] and not fond[u][v]:
                fond[u][v] = True
                pile.append((u, v))
    # La plus forte marche de couleur autour de chaque point, et sa teinte chaude (rouge moins bleu).
    marche = np.zeros((G, G), dtype=np.float32)
    d_bas, d_droite = np.abs(petit[1:] - petit[:-1]).max(axis=2), np.abs(petit[:, 1:] - petit[:, :-1]).max(axis=2)
    marche[1:], marche[:-1] = np.maximum(marche[1:], d_bas), np.maximum(marche[:-1], d_bas)
    marche[:, 1:], marche[:, :-1] = np.maximum(marche[:, 1:], d_droite), np.maximum(marche[:, :-1], d_droite)
    chaud = petit[..., 0] - petit[..., 2]
    vu = [ligne[:] for ligne in fond]
    morceaux = []  # (taille, ligne la plus haute, ombre ?)
    for y in range(G):
        for x in range(G):
            if vu[y][x]:
                continue
            vu[y][x] = True
            pile, points = [(y, x)], []
            while pile:
                i, j = pile.pop()
                points.append((i, j))
                for u in (i - 1, i, i + 1):
                    for v in (j - 1, j, j + 1):
                        if 0 <= u < G and 0 <= v < G and not vu[u][v]:
                            vu[u][v] = True
                            pile.append((u, v))
            morceaux.append((len(points), y, points))
    if len(morceaux) < 2:
        return 0.0, 0
    morceaux.remove(max(morceaux, key=lambda m: m[0]))

    def ombre(points):
        ys, xs = [q[0] for q in points], [q[1] for q in points]
        return float(marche[ys, xs].max()) < MORCEAU_NET and float(chaud[ys, xs].mean()) < MORCEAU_CHAUD
    morceaux = [(t, haut) for t, haut, points in morceaux if t >= 4 and not ombre(points)]
    au_sol = [t for t, haut in morceaux if haut >= MORCEAUX_BAS * G]
    plus_haut = sum(t for t, haut in morceaux if haut < MORCEAUX_BAS * G)
    if plus_haut > 0.5 * sum(au_sol):
        return 0.0, 0
    return round(sum(au_sol) / (G * G), 4), len(au_sol)


def bords(fichier):
    """Contrôle sans IA : les bords de l'image sont-ils un fond clair et neutre (blanc, gris très clair) ?
    Rend {ok, alertes, mesures: {hors_fond, cotes: {haut, bas, gauche, droite}, sol_clair, morceaux_au_sol,
    morceaux}} ; les parts sont entre 0 et 1.
    Vu : un cadre, un décor sombre ou coloré, un sol (même clair, s'il est teinté : sable), une ombre portée, un
    sujet coupé par le bord, un fond gris, des cailloux ou du sable posés autour du sujet (`morceaux_au_sol`). Pas
    vu : un décor très clair et sans teinte, un sol uni qui ne touche pas le bord (c'est le contrôle par vision qui
    les signale)."""
    try:
        import numpy as np
        from PIL import Image
        with Image.open(fichier) as im:
            a = np.asarray(im.convert("RGBA"), dtype=np.float32) / 255.0
    except Exception as e:
        return _rapport({}, [f"image illisible : {type(e).__name__}"])
    h, w = a.shape[:2]
    n = max(2, int(round(min(h, w) * BORD_LARGEUR)))
    rgb = a[..., :3] * a[..., 3:] + (1.0 - a[..., 3:])  # un fond transparent compte comme blanc
    clarte = rgb @ np.array([0.299, 0.587, 0.114], dtype=np.float32)
    teinte = rgb.max(axis=2) - rgb.min(axis=2)
    clair, neutre = clarte > 0.70, teinte < 0.16
    fond = clair & neutre
    bandes = {"haut": np.s_[:n], "bas": np.s_[-n:], "gauche": np.s_[:, :n], "droite": np.s_[:, -n:]}
    cotes = {k: fond[b] for k, b in bandes.items()}
    hors = {k: round(float(1.0 - v.mean()), 3) for k, v in cotes.items()}
    # Fond gris (studio, dégradé) : tout un bord est d'un gris moyen sans teinte. Ce n'est pas un sujet qui touche le
    # bord (faux message vu sur le PC le 01/12), c'est un fond qui n'est pas blanc.
    gris = neutre & ~clair & (clarte > 0.45)
    cotes_gris = [k for k, b in bandes.items() if hors[k] > BORD_COTE_REFUS and float(gris[b].mean()) > 0.8 * hors[k]]
    fond_gris = [k for k in cotes_gris if hors[k] > 0.9]  # un bord entier : c'est le fond, pas une ombre
    tour = np.ones((h, w), dtype=bool)
    tour[n:-n, n:-n] = False
    total = round(float(1.0 - fond[tour].mean()), 3)
    fautifs = [k for k, v in hors.items() if v > BORD_COTE_REFUS]
    alertes = []
    # Sol clair et teinté (sable sous un renard des sables, vu sur le PC le 01/12) : il passe pour du fond clair, mais
    # le bord du bas est plus teinté que le fond juste au-dessus, sur les côtés (entre 40 et 70 % de la hauteur : un
    # fond en dégradé, qui se teinte peu à peu vers le bas, n'est pas un sol).
    milieu = np.s_[int(h * 0.40):int(h * 0.70)]
    ailleurs = np.concatenate([teinte[milieu, :n][fond[milieu, :n]].ravel(), teinte[milieu, -n:][fond[milieu, -n:]].ravel()])
    if not ailleurs.size:
        ailleurs = teinte[bandes["haut"]][fond[bandes["haut"]]].ravel()
    sol_clair = 0.0
    if ailleurs.size:
        sol_clair = round(float((fond[bandes["bas"]] & (teinte[bandes["bas"]] > float(np.median(ailleurs)) + BORD_TEINTE))
                                .mean()), 3)
    if fond_gris and set(fautifs) <= set(cotes_gris) and ("haut" in fond_gris or len(fautifs) >= 2):
        alertes.append(f"bords : le fond n'est pas blanc (fond gris ou en dégradé, {round(total * 100)} % du tour de "
                       "l'image)")
    elif len(fautifs) >= 2 or (not fautifs and total > BORD_TOTAL_REFUS):
        alertes.append(f"bords : cadre ou décor autour du sujet ({round(total * 100)} % du tour de l'image n'est pas "
                       "un fond clair uni)")
    elif fautifs == ["bas"]:
        alertes.append(f"bords : sol, ombre ou décor en bas de l'image ({round(hors['bas'] * 100)} % du bord du bas)")
    elif fautifs:
        alertes.append(f"bords : le sujet ou un décor touche le bord {NOMS_COTES[fautifs[0]]} "
                       f"({round(hors[fautifs[0]] * 100)} % de ce bord)")
    if not alertes and sol_clair > BORD_COTE_REFUS:
        alertes.append(f"bords : sol clair en bas de l'image ({round(sol_clair * 100)} % du bord du bas est teinté, "
                       "pas le reste du fond)")
    part_sol, n_sol = morceaux_au_sol(rgb)
    if not alertes and part_sol > MORCEAUX_REFUS:
        alertes.append(f"bords : sol ou décor autour du sujet ({n_sol} morceau{'x' if n_sol > 1 else ''} séparé"
                       f"{'s' if n_sol > 1 else ''} du sujet en bas de l'image : sable, cailloux, feuilles… ; "
                       f"{part_sol * 100:.1f} % de l'image)".replace(".", ",", 1))
    return _rapport({"hors_fond": total, "cotes": hors, "sol_clair": sol_clair, "morceaux_au_sol": part_sol,
                     "morceaux": n_sol}, alertes)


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


# Longueur des bords ouverts, en tailles du modèle, au-delà de laquelle on signale des trous. Mesuré le 01/12 : un
# modèle d'IA brut donne 0 à 0,1 ; un modèle déchiré par l'ancienne finition 23 à 99 ; les modèles faits à la main
# du jeu (surfaces ouvertes voulues : feuillages, vêtements) 1 à 7 pour les créatures.
TROUS_ALERTE = 3.0
_COMPOSANTS = {5120: "i1", 5121: "u1", 5122: "<i2", 5123: "<u2", 5125: "<u4", 5126: "<f4"}


def trous(fichier):
    """Les trous d'un .glb : {bords_ouverts, bords_longueur} ou {} si la mesure est impossible (géométrie
    compressée, numpy absent). Un bord ouvert est une arête qui ne touche qu'un triangle, une fois réunis les sommets
    posés au même endroit (un .glb coupe le maillage à chaque couture de texture : ce ne sont pas des trous).
    La longueur est rapportée à la plus grande dimension du modèle : une finition qui a déchiré le modèle le long
    de ses coutures en donne des dizaines, un modèle fermé zéro."""
    geo = _geometrie(fichier)
    if geo is None:
        return {}
    np, points, triangles, taille, soude = geo
    t = soude.ravel()[triangles]
    t = t[(t[:, 0] != t[:, 1]) & (t[:, 1] != t[:, 2]) & (t[:, 0] != t[:, 2])]
    aretes = np.sort(np.concatenate([t[:, [0, 1]], t[:, [1, 2]], t[:, [2, 0]]]), axis=1)
    uniques, premier, compte = np.unique(aretes, axis=0, return_index=True, return_counts=True)
    bords = uniques[compte == 1]
    if not len(bords):
        return {"bords_ouverts": 0, "bords_longueur": 0.0}
    # Positions d'un sommet de chaque groupe soudé, pour mesurer la longueur des bords.
    position = np.zeros((int(soude.max()) + 1, 3))
    position[soude.ravel()] = points
    longueur = float(np.linalg.norm(position[bords[:, 0]] - position[bords[:, 1]], axis=1).sum())
    return {"bords_ouverts": int(len(bords)), "bords_longueur": round(longueur / taille, 2)}


# Un seul personnage par modèle (règle de jonathan, 03/12/2026) : une planche face / profil / dos donnée en image
# d'entrée rend un modèle à trois corps côte à côte (13 habitants Meshy à recouper ce jour-là). Plus d'un corps :
# le modèle est REFUSÉ avant toute note, ce n'est pas une simple alerte.
CORPS_PART_MIN = 0.02     # un corps compte s'il porte au moins 2 % des faces (en dessous : un débris)
CORPS_MARGE = 0.01        # deux morceaux dont les boîtes se touchent à 1 % de la taille près sont un même corps
HUMAIN_LARGEUR_MAX = 1.2  # humain ou bipède en pose A : largeur au plus 1,2 fois la hauteur


def corps(fichier, humain=False):
    """Les corps séparés d'un .glb : {corps, faces_corps, largeur, hauteur, refus: [raisons]} ou {} si la mesure est
    impossible. Un modèle 3D généré est fait de plusieurs morceaux (tête, cheveux, vêtements) qui se touchent ou
    s'emboîtent : on réunit les îlots du maillage (sommets d'une même position soudés) dont les boîtes se touchent,
    et ce qui reste séparé est un corps à part. Compter les îlots seuls ne suffit pas : un humain seul en a 4 à 16."""
    geo = _geometrie(fichier)
    if geo is None:
        return {}
    np, points, triangles, taille, soude = geo
    s = soude.ravel()
    t = s[triangles]
    n = int(s.max()) + 1
    # Îlots : chaque sommet prend la plus petite étiquette de ses triangles, jusqu'à ce que plus rien ne bouge.
    etiquette = np.arange(n)
    while True:
        avant = etiquette.copy()
        m = etiquette[t].min(axis=1)
        for k in range(3):
            np.minimum.at(etiquette, t[:, k], m)
        etiquette = etiquette[etiquette]
        if np.array_equal(avant, etiquette):
            break
    ilot = etiquette[t[:, 0]]
    ids, faces_ilot = np.unique(ilot, return_counts=True)
    position = np.zeros((n, 3))
    position[s] = points
    bas = np.full((n, 3), np.inf)
    haut = np.full((n, 3), -np.inf)
    sommets_ilot = etiquette[np.arange(n)]
    np.minimum.at(bas, sommets_ilot, position)
    np.maximum.at(haut, sommets_ilot, position)
    bas, haut = bas[ids], haut[ids]
    # Corps : îlots réunis quand leurs boîtes se touchent (à la marge près), de proche en proche.
    marge = CORPS_MARGE * taille
    touche = np.all(bas[:, None, :] - marge <= haut[None, :, :], axis=2) & \
        np.all(bas[None, :, :] - marge <= haut[:, None, :], axis=2)
    groupe = np.arange(len(ids))
    while True:
        neuf = np.where(touche, groupe[None, :], len(ids)).min(axis=1)
        neuf = np.minimum(groupe, neuf)
        neuf = neuf[neuf]
        if np.array_equal(neuf, groupe):
            break
        groupe = neuf
    total = int(faces_ilot.sum())
    par_corps = np.bincount(groupe, weights=faces_ilot).astype(int)
    gros = sorted((int(f) for f in par_corps if f >= CORPS_PART_MIN * total), reverse=True)
    # glTF : Y en haut, le sujet regarde vers +Z ; une planche aligne ses vues de gauche à droite, le long de X.
    etendue = points.max(0) - points.min(0)
    largeur, hauteur = float(etendue[0]), float(etendue[1])
    refus = []
    if len(gros) > 1:
        refus.append(f"{len(gros)} personnages ou corps séparés dans le modèle ({', '.join(map(str, gros[:6]))} faces)")
    if humain and hauteur > 0 and largeur > HUMAIN_LARGEUR_MAX * hauteur:
        refus.append(f"humain plus large ({largeur:.2f}) que 1,2 fois sa hauteur ({hauteur:.2f}) : plusieurs corps "
                     "côte à côte")
    return {"corps": len(gros), "faces_corps": gros[:6], "largeur": round(largeur, 4), "hauteur": round(hauteur, 4),
            "refus": refus}


def _geometrie(fichier):
    """(numpy, points, triangles, taille, sommets soudés) de tout le .glb, en place dans la scène ; ou None si la
    géométrie ne se lit pas (compressée, numpy absent, tampon externe). Les sommets posés au même endroit (à un
    cent-millième de la taille près) sont réunis : un .glb coupe le maillage à chaque couture de texture."""
    try:
        import numpy as np
    except ImportError:
        return None
    with open(fichier, "rb") as f:
        donnees = f.read()
    longueur_json = struct.unpack_from("<I", donnees, 12)[0]
    g = json.loads(donnees[20:20 + longueur_json].decode("utf-8"))
    debut = 20 + longueur_json
    if len(donnees) < debut + 8 or struct.unpack_from("<I", donnees, debut + 4)[0] != 0x004E4942:  # « BIN »
        return {}
    binaire = memoryview(donnees)[debut + 8:debut + 8 + struct.unpack_from("<I", donnees, debut)[0]]
    acc, vues = g.get("accessors", []), g.get("bufferViews", [])

    def lire(i, largeur):
        a = acc[i]
        if "sparse" in a or "bufferView" not in a or a["componentType"] not in _COMPOSANTS:
            raise ValueError("accesseur non lu")
        v = vues[a["bufferView"]]
        if v.get("buffer", 0) != 0:
            raise ValueError("tampon externe")
        genre = np.dtype(_COMPOSANTS[a["componentType"]])
        depart = v.get("byteOffset", 0) + a.get("byteOffset", 0)
        pas = v.get("byteStride") or genre.itemsize * largeur
        if pas == genre.itemsize * largeur:
            return np.frombuffer(binaire, genre, a["count"] * largeur, depart).reshape(-1, largeur)
        brut = np.frombuffer(binaire, np.uint8, (a["count"] - 1) * pas + genre.itemsize * largeur, depart)
        lignes = np.lib.stride_tricks.as_strided(brut, (a["count"], genre.itemsize * largeur), (pas, 1))
        return np.ascontiguousarray(lignes).view(genre).reshape(-1, largeur)

    def matrice(n):
        if "matrix" in n:
            return np.array(n["matrix"], np.float64).reshape(4, 4).T
        m = np.eye(4)
        x, y, z, w = n.get("rotation", (0, 0, 0, 1))
        m[:3, :3] = [[1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)],
                     [2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)],
                     [2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)]]
        m[:3, :3] *= np.array(n.get("scale", (1, 1, 1)), np.float64)
        m[:3, 3] = n.get("translation", (0, 0, 0))
        return m
    noeuds = g.get("nodes", [])
    parent = {e: k for k, n in enumerate(noeuds) for e in n.get("children", [])}

    def monde(k):
        m, vus = matrice(noeuds[k]), {k}
        while k in parent and parent[k] not in vus:
            k = parent[k]
            vus.add(k)
            m = matrice(noeuds[k]) @ m
        return m
    points, triangles, decalage = [], [], 0
    try:
        for k, n in enumerate(noeuds):
            if "mesh" not in n:
                continue
            # Un maillage animé est placé par ses os : la norme dit d'ignorer la transformation de son nœud.
            m = np.eye(4) if "skin" in n else monde(k)
            for prim in g["meshes"][n["mesh"]].get("primitives", []):
                if prim.get("mode", 4) != 4 or "POSITION" not in prim.get("attributes", {}) or prim.get("extensions"):
                    continue
                pos = lire(prim["attributes"]["POSITION"], 3).astype(np.float64)
                ind = lire(prim["indices"], 1).astype(np.int64).ravel() if "indices" in prim else np.arange(len(pos))
                points.append(pos @ m[:3, :3].T + m[:3, 3])
                triangles.append(ind[:len(ind) // 3 * 3].reshape(-1, 3) + decalage)
                decalage += len(pos)
    except (ValueError, IndexError, KeyError, TypeError):
        return None
    if not points:
        return None
    points, triangles = np.concatenate(points), np.concatenate(triangles)
    taille = float((points.max(0) - points.min(0)).max())
    if taille <= 0 or not len(triangles):
        return None
    _, soude = np.unique(np.round((points - points.min(0)) / (taille * 1e-5)).astype(np.int64), axis=0,
                         return_inverse=True)
    return np, points, triangles, taille, soude


def modele_avec_trous(fichier, anime=None, humain=False, objet=False):
    """modele() + la mesure des trous et des corps (plus longue : elle lit toute la géométrie). Un modèle déchiré est
    signalé ; un modèle à plusieurs personnages est refusé (« refus » : liste des raisons, vide si rien à redire).
    Un objet ou un décor (`objet`) peut avoir plusieurs morceaux (une pile de sacs) : ses corps sont seulement mesurés."""
    r = modele(fichier, anime)
    r["refus"] = []
    try:
        t = trous(fichier) if r["mesures"].get("triangles") else {}
    except Exception:  # fichier abîmé, format inattendu : la mesure manque, le reste du contrôle tient
        t = {}
    r["mesures"].update(t)
    if t.get("bords_longueur", 0) > TROUS_ALERTE:
        r["alertes"].append(f"modèle troué : {t['bords_ouverts']} bords ouverts, {t['bords_longueur']:.0f} fois la "
                            "taille du modèle (déchirures ou trous : regarde-le de près avant de t'en servir)")
        r["ok"] = False
    try:
        c = corps(fichier, humain) if r["mesures"].get("triangles") else {}
    except Exception:
        c = {}
    if c:
        r["mesures"].update({k: c[k] for k in ("corps", "faces_corps", "largeur", "hauteur")})
        if not objet:
            for raison in c["refus"]:
                r["refus"].append(raison)
                r["alertes"].append("REFUS (un seul personnage par modèle) : " + raison)
        if r["refus"]:
            r["ok"] = False
    return r


# Catégories sans personnage : plusieurs morceaux y sont permis (le contrôle des corps n'y refuse rien).
SANS_PERSONNAGE = ("decor", "objet", "concept", "icone", "portrait", "sol")


def est_objet(params):
    """Vrai si la demande est un objet ou un décor (pas un personnage ni une créature)."""
    params = params or {}
    crit = params.get("criteres") if isinstance(params.get("criteres"), dict) else {}
    return any(c in SANS_PERSONNAGE for c in (params.get("categorie"), params.get("categorie_sujet"))) or \
        crit.get("nature") == "objet"


def est_humain(params):
    """Vrai si la demande est un humain ou un bipède (contrôle de largeur en pose A)."""
    params = params or {}
    crit = params.get("criteres") if isinstance(params.get("criteres"), dict) else {}
    return "humain" in (params.get("categorie"), params.get("categorie_sujet"), crit.get("nature")) or \
        crit.get("mouvement") == "bipede"


def resultat(type_, r, params=None):
    """Contrôle du résultat d'une demande terminée (dictionnaire de chemins rendu par le travail).
    Rend {ok, alertes, details, refus} ; ne lève jamais d'exception. « refus » non vide : le résultat est rejeté
    (plusieurs personnages dans un modèle), la file met la demande en échec."""
    params = params or {}
    details, alertes, refus = {}, [], []
    try:
        if not isinstance(r, dict):
            return {"ok": True, "alertes": [], "details": {}}
        for k, f in enumerate(r.get("images") or []):
            details[f"image_{k + 1}"] = image(f)
        if r.get("texture"):
            details["texture"] = image(r["texture"], 1024, 1024)
            t = texture(r["texture"])
            details["texture"]["alertes"] += t["alertes"]
            details["texture"]["mesures"].update(t["mesures"])
        if r.get("reference") and os.path.exists(str(r["reference"])):
            details["reference"] = image(r["reference"])
        if r.get("glb"):
            details["modele"] = modele_avec_trous(r["glb"], anime=bool(params.get("squelette")) or None,
                                                  humain=est_humain(params), objet=est_objet(params))
            refus += details["modele"].get("refus", [])
        if r.get("son"):
            details["son"] = son(r["son"], params.get("duree"))
        for nom, d in details.items():
            alertes += [f"{nom} : {a}" for a in d["alertes"]]
        # Ce que le travail lui-même demande de regarder (squelette au sens non vérifié, modèle étiré…).
        alertes += [str(a) for a in r.get("alertes") or [] if a]
    except Exception as e:  # le contrôle ne doit jamais faire échouer un travail réussi
        alertes.append(f"contrôle impossible : {type(e).__name__} {e}")
    return {"ok": not alertes, "alertes": alertes, "details": details, "refus": refus}



# ------------------------------------------------------------------ la pose la plus allongée
# Règle de jonathan (03/12/2026) : « Serpent doit être en position allongée… la grenouille doit sauter… fais-en une
# règle pour la génération », « il faut aussi pour l'Atelier ». Un corps enroulé ou replié donne un modèle 3D où les
# parties se touchent et se fondent, que le squelette ne peut plus déplier. Aucune mesure ici (une silhouette ne dit
# pas si une anguille est enroulée ou juste courbée) : c'est le contrôle par VISION qui regarde la pose, avec cette
# règle dans sa consigne (noyau/vision.regle_pose), et un défaut « pose : … » refuse l'image (travaux/boucle.gravite).
POSE_COMMUNE = ("chaque créature est dessinée dans la pose où son corps est le plus allongé et ses membres le plus "
                "écartés ; aucune partie du corps ne touche ni ne croise une autre ; un seul personnage ; aucun "
                "socle ni support")
# (type de corps, mots de la description (français ou anglais, sans accent ni majuscule), règle de pose)
TYPES_DE_CORPS = (
    ("serpent, anguille ou poisson",
     r"serpents?|snakes?|vipere|couleuvre|cobra|python|boa|anguilles?|eels?|murene|lamproie|poissons?|fish|requin|"
     r"shark|carpe|truite|saumon|brochet|silure|perche|sardine|thon|raie|hippocampe|worm",
     "corps long, presque droit, vu de profil, jamais enroulé, lové ni en spirale"),
    ("grenouille ou crapaud",
     r"grenouilles?|rainettes?|crapauds?|frogs?|toads?",
     # jonathan, 04/12 (« oui change ») : plus de saut. Pour poser le squelette, il faut voir les articulations.
     "exception à la pose allongée : pose neutre, légèrement accroupie, ventre décollé du sol, les quatre pattes "
     "bien distinctes et écartées du corps, coudes, genoux et chevilles visibles, doigts visibles, vue de trois "
     "quarts ou de profil ; jamais en plein saut, jamais une patte cachée sous le ventre ni collée au corps"),
    ("oiseau ou créature ailée",
     r"oiseaux?|birds?|aigles?|eagle|faucon|falcon|hiboux?|owl|chouette|hulotte|corbeau|crow|raven|milan|buse|"
     r"moineau|pie|heron|cygne|swan|canard|duck|oie|goose|chauve-souris|bat|ailes?|aile|winged|wings?|volant",
     "ailes grandes ouvertes et à l'horizontale, une seule paire, pattes écartées ; jamais ailes repliées"),
    ("quadrupède",
     r"quadrupedes?|loups?|wolf|wolves|renards?|fox|chats?|cat|chiens?|dog|cerfs?|deer|biche|chevreuil|ours|bear|"
     r"chevaux|cheval|horse|sangliers?|boar|lapins?|rabbit|lievres?|hare|loutres?|otter|blaireau|badger|lynx|"
     r"tigres?|tiger|lions?|bouquetin|chevre|goat|mouton|sheep|vache|cow|taureau|bull|ecureuils?|squirrel|souris|"
     r"mouse|rats?|fouine|belette|weasel|herisson|hedgehog|felin|canide",
     "debout, les quatre pattes écartées et toutes visibles, tête droite, une longue queue étirée ; jamais couché, "
     "assis ni pattes repliées"),
    ("créature à longue queue",
     r"queue|tail|lezards?|lizard|salamandres?|salamander|tritons?|newt|axolotls?|geckos?|iguanes?|crocodiles?|"
     r"caimans?|dragons?|ecureuils?|squirrel|renards?|fox|singes?|monkey",
     "corps et queue étirés de tout leur long ; jamais queue enroulée autour du corps ou d'une patte"),
    ("humain",
     r"humains?|human|hommes?|man|femmes?|woman|garcon|boy|fille|girl|chevaliers?|knight|guerriers?|warrior|mages?|"
     r"villageois|villageoise|personnage|character|soldats?|soldier|pretre|pretresse|marchand|marchande|forgeron|"
     r"heros|heroine|enfant|vieillard",
     "pose A, bras écartés du corps, jambes un peu écartées, doigts séparés"),
)
# Ce qu'un défaut de pose dit, pour le reconnaître même quand le contrôleur l'a mal marqué.
DEFAUT_POSE = "pose :"


def _sans_accent(texte):
    import unicodedata
    return "".join(c for c in unicodedata.normalize("NFD", str(texte or "").lower())
                   if unicodedata.category(c) != "Mn")


def types_de_corps(description, criteres=None):
    """Les types de corps (nom, règle) reconnus dans la description d'un sujet, dans l'ordre de TYPES_DE_CORPS.
    `criteres` (nature, mouvement du Tout-en-un) complète la description : un « nageur » est un poisson, etc."""
    import re
    bas = _sans_accent(description)
    crit = criteres if isinstance(criteres, dict) else {}
    par_mouvement = {"nageur": "serpent, anguille ou poisson", "rampant": "créature à longue queue",
                     "volant": "oiseau ou créature ailée", "quadrupede": "quadrupède"}
    vus = {par_mouvement.get(crit.get("mouvement"))} | ({"humain"} if crit.get("nature") == "humain" else set())
    return [(nom, regle) for nom, mots, regle in TYPES_DE_CORPS
            if nom in vus or re.search(r"\b(?:" + mots + r")\b", bas)]


# Essai du PC du 04/12 (modèle local Qwen3-VL 8B) : le contrôleur VOIT la pose repliée et l'écrit dans son résumé
# (« corps allongé et enroulé en forme de C », « assise sur un fond blanc ») puis la dit « acceptable ». Ce qu'il a
# écrit lui-même tranche donc aussi : un mot de pose repliée dans son résumé est un refus. Ce n'est pas une mesure :
# c'est la lecture de la vision, avec les mots de chaque type de corps.
POSE_REPLIEE_COMMUNE = (r"en boule|recroquevill\w*|(?:pattes?|ailes?|jambes?|bras|membres?|corps|queue) "
                        r"(?:repli\w*|crois\w*)|repli\w* sous")  # pas « les replis du manteau »
# Grenouille, rainette, crapaud (jonathan, 04/12) : légèrement accroupie est la bonne pose, donc des pattes arrière
# pliées à côté du corps ne sont pas un défaut ; ce qui est replié SOUS le corps ou croisé le reste.
POSE_REPLIEE_ACCROUPIE = (r"en boule|recroquevill\w*|(?:pattes?|jambes?|bras|membres?) crois\w*|repli\w* sous")
ACCROUPIS = ("grenouille ou crapaud",)
POSE_REPLIEE = {
    "serpent, anguille ou poisson": r"enroul\w*|lov[ée]\w*|spirale|en forme de [cus]|en [us]\b|courb\w* en [cus]\b|"
                                    r"revient sur lui",
    "grenouille ou crapaud": r"en plein saut|saut\w*|bondi\w*|tapi\w*|aplati\w*|"
                             r"(?:pattes?|membres?|doigts?) (?:cach\w*|invisibles?|coll\w*)|cach\w* sous",
    "oiseau ou créature ailée": r"ailes? ferm\w*|ailes? pli\w*|ailes? le long|ailes? contre",
    "quadrupède": r"couch\w*|assis\w*|accroupi\w*|tapi\w*",
    "créature à longue queue": r"queue enroul\w*|queue autour",
    "humain": r"assis\w*|accroupi\w*|agenouill\w*|bras crois\w*|mains jointes",
}
NEGATIONS = ("pas ", "non ", "sans ", "ni ", "aucun", "jamais ")


def pose_repliee_dans(resume, description, criteres=None):
    """Le défaut « pose : … » que le résumé du contrôle par vision décrit lui-même (« assise », « enroulé en forme
    de C »), pour le type de corps du sujet ; "" s'il n'en décrit pas. Une négation juste avant (« pas enroulé »,
    « sans membre croisé ») n'en est pas une. Rien pour un sujet sans type de corps reconnu (objet, décor)."""
    import re
    types = [nom for nom, _ in types_de_corps(description, criteres)]
    if not types or not resume:
        return ""
    commune = POSE_REPLIEE_ACCROUPIE if all(t in ACCROUPIS for t in types) else POSE_REPLIEE_COMMUNE
    motif = re.compile(r"\b(?:" + "|".join([commune] + [POSE_REPLIEE[t] for t in types]) + r")",
                       re.I)
    for morceau in re.split(r"[,.;:()\n]", str(resume)):
        for m in motif.finditer(morceau):
            avant = _sans_accent(morceau[max(0, m.start() - 14):m.start()])
            if any(n in avant for n in NEGATIONS):
                continue
            return f"{DEFAUT_POSE} {m.group(0).lower()} (le contrôle a vu « {morceau.strip()[:120]} »)"
    return ""


def est_defaut_de_pose(defaut):
    """Vrai si ce défaut du contrôle par vision est un refus de pose (« [BLOQUANT] pose : corps enroulé »)."""
    texte = str(defaut or "").strip()
    if texte.startswith("["):
        texte = texte.split("]", 1)[-1]
    return texte.strip(" :-·").lower().startswith(DEFAUT_POSE)
