"""Travaux « modele3d » (image de référence -> forme 3D texturée, squelette en option) et « squelette »."""
import math
import os
import re
import shutil

from PIL import Image

from noyau import controle, file, projets, registre, simulation, vision
from noyau.config import C, python_venv
from noyau.outils import Annule, Interrompu, ecrire_infos, horodate, lancer, lire_json
from noyau.stockage import ecrire_json, modifier_json
from . import image as travail_image

ICI = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
# Scripts Blender du squelette et des miniatures : ceux de l'Atelier (dossier externes), mis à jour avec lui. Les
# squelettes eux-mêmes (<id>_copie.glb, copies des animaux du jeu) restent dans le dossier « rig » du PC.
RIGGER = os.path.join(ICI, "externes", "rig", "rigger.py")
ANIMATIONS = os.path.join(ICI, "externes", "rig", "animations.py")  # mesures des animations d'un modèle animé
MINIATURE = os.path.join(ICI, "externes", "nuit_3d", "miniature.py")
DOS = os.path.join(ICI, "externes", "dos", "peindre_dos.py")  # mesure puis peinture du dos (SUIVI P-125)
ETIREMENT_MAX = 1.6  # au-delà (ou en dessous de 1 / 1,6), le squelette choisi déforme nettement le modèle
# Animations (SUIVI P-124), en part de la hauteur du modèle. Mesuré le 01/12 : les animaux d'origine passent de 0 à
# 4 % sous le sol (jusqu'à 21 % couchés dans « Death ») ; un blaireau sur le squelette du renard, 14 % en marchant.
QUEUE_ETIREMENT_MAX = 1.25  # un autre réglage de queue n'est essayé que s'il déforme le modèle de moins de 25 %
QUEUE_GAIN_MIN = 0.02  # … et n'est gardé que s'il fait vraiment mieux (2 % de la hauteur, toutes animations)
SOL_MAX = 0.05     # enfoncement sous le sol en plus de celui de l'animal d'origine dans la même animation
FLOTTE_MAX = 0.05  # écart au sol qui ne se referme jamais pendant l'animation
ETIRE_MAX = 0.01   # part d'arêtes étirées de plus de 3 fois, en plus de celle de l'animal d'origine
QUEUE_SOL_MAX = 0.10  # queue sous le sol, en plus du corps et de la queue de l'animal d'origine (le corps, lui, est juste)
# Squelettes Quaternius (fichiers <rig>\<id>_copie.glb) : libellé -> identifiant.
SQUELETTES = {"Aucun (statique)": "", "Renard (petit quadrupède, longue queue)": "fox", "Loup": "wolf",
              "Cerf (bois)": "stag", "Biche / chèvre": "deer", "Raton / blaireau (petit, trapu)": "raccoon",
              "Taureau / ours (lourd)": "bull"}


def reference(t, p, d):
    """Image de référence : déposée, ou dessinée avec le modèle d'image choisi (le recommandé par défaut)."""
    q = t["params"]
    ref = os.path.join(d, "reference.png")
    if q.get("image"):
        with Image.open(q["image"]) as im:
            im.convert("RGB").save(ref)
        return ref, ""
    pr = projets.prompts(p)
    cat = q.get("categorie", "creature")
    prompt = vision.prompt_traduit(q, q.get("prompt_brut") or (q["description"] + ", " + pr.get(cat, pr.get(
        "creature", ""))).strip(", "))
    m_img = registre.verifier("image", q.get("modele_image"))
    img = travail_image.generer(m_img, prompt, q.get("negatif_assemble") or pr.get("negatif_3d", ""), 1024, 1024,
                                int(q.get("graine", 7)))
    img.save(ref)
    return ref, prompt


def forme(moteur, ref, d):
    """Lance la chaîne 3D ; rend (chemin du .glb texturé, nom lisible). La carte graphique est tenue pendant toute
    la chaîne (forme et texture), puis rendue : la suite (squelette, finition, miniatures) est du processeur."""
    with file.carte("3d:" + moteur):
        if simulation.active():
            return simulation.forme(moteur, ref, d)
        return _forme(moteur, ref, d)


def restes_du_dos(glb):
    """Les fichiers que la peinture du dos pose à côté d'un modèle : celui du moteur, la sortie, le rapport."""
    return [glb[:-4] + suffixe for suffixe in ("_avant_dos.glb", "_dos.glb", "_dos.json")]


def vues_de_dos(glb):
    """Les vraies vues de dos d'un sujet (SUIVI P-125, étape 2b) : les images posées dans `vues_dos\\`, à côté du
    modèle. Elles viennent d'un modèle d'images qui retourne l'image de référence ; le script du dos retrouve seul
    leur angle. Rend (vues à donner au script, vues laissées de côté avec la raison). Une vue plus vieille que
    l'image de référence montre l'ancienne image : elle ne sert pas."""
    dossier = os.path.join(os.path.dirname(glb), "vues_dos")
    ref = os.path.join(os.path.dirname(glb), "reference.png")
    date = os.path.getmtime(ref) if os.path.isfile(ref) else 0.0
    gardees, laissees = [], []
    for nom in sorted(os.listdir(dossier)) if os.path.isdir(dossier) else []:
        f = os.path.join(dossier, nom)
        if not (os.path.isfile(f) and nom.lower().endswith((".png", ".jpg", ".jpeg", ".webp"))):
            continue
        if os.path.getmtime(f) < date:
            laissees.append({"image": f, "ecartee": "faite avant l'image de référence : elle montre l'ancienne image"})
        else:
            gardees.append(f)
    return gardees, laissees


def avant_du_dos(glb):
    """Sens du modèle mesuré par le script du dos (plan de symétrie du modèle, du côté de la caméra de l'image) :
    lacet à la façon d'orientations.py, ou None (dos pas mesuré, ou image de profil : sens pas sûr)."""
    r = lire_json(restes_du_dos(glb)[2], {}) if glb and glb.lower().endswith(".glb") else {}
    avant = r.get("avant") if isinstance(r, dict) and r.get("fait") else None
    if isinstance(avant, dict) and avant.get("sur") and isinstance(avant.get("lacet"), (int, float)):
        return float(avant["lacet"])
    return None


def _effacer(*fichiers, sauf=""):
    """Retire les sorties d'un essai précédent AVANT de lancer un programme : si le programme échoue sans rien écrire,
    un vieux fichier ne passe pas pour le nouveau résultat."""
    for f in fichiers:
        if f and os.path.abspath(f) != os.path.abspath(sauf or os.devnull) and os.path.isfile(f):
            os.remove(f)


OEIL_MARGE = 1.8  # l'œil éloigné est effacé jusqu'à tant de fois le rayon donné (paupière et sourcil compris)


DETOURAGE_PERTE = 0.85   # le détourage du moteur est remplacé s'il garde moins que cette part du sujet
DETOURAGE_BORD = 0.02    # le fond de chaque ligne est lu sur cette part de la largeur, à gauche et à droite


def detourage_sur_fond(reference, taille):
    """Transparence d'après le fond de l'image de référence : le fond d'une ligne (souvent un dégradé gris clair vers
    le sol) est lu sur ses deux bords ; un pixel est du sujet selon son écart à ce fond (fondu entre 0,04 et 0,16 :
    une ombre douce reste à demi transparente, et l'étape de l'ombre l'enlève ensuite)."""
    import numpy as np
    with Image.open(reference) as im:
        ref = np.asarray(im.convert("RGB").resize(taille, Image.LANCZOS), np.float32) / 255
    b = max(2, int(ref.shape[1] * DETOURAGE_BORD))
    fond = np.median(np.concatenate([ref[:, :b], ref[:, -b:]], 1), axis=1)  # une couleur par ligne
    from PIL import ImageFilter
    fond = np.asarray(Image.fromarray((fond[:, None, :] * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(9)),
                      np.float32)[:, 0, :] / 255
    ecart = np.abs(ref - fond[:, None, :]).max(-1)
    alpha = np.clip((ecart - 0.04) / 0.12, 0.0, 1.0)
    # Un trou au milieu du sujet (plastron blanc du héron, aussi clair que le fond) n'est pas du fond : seul compte
    # le fond relié aux bords de l'image.
    libre = alpha <= 0.5
    fond_relie = np.zeros_like(libre)
    fond_relie[0], fond_relie[-1], fond_relie[:, 0], fond_relie[:, -1] = libre[0], libre[-1], libre[:, 0], libre[:, -1]
    for _ in range(4000):  # le fond gagne de proche en proche depuis les bords
        g = fond_relie.copy()
        g[1:] |= fond_relie[:-1]; g[:-1] |= fond_relie[1:]; g[:, 1:] |= fond_relie[:, :-1]; g[:, :-1] |= fond_relie[:, 1:]
        g &= libre
        if (g == fond_relie).all():
            break
        fond_relie = g
    trou = libre & ~fond_relie
    alpha = np.where(trou, 1.0, alpha)
    return ref, alpha


def corriger_detourage(image, reference):
    """Le détourage de TripoSG (rembg) rend parfois transparentes de grandes parties claires du sujet (02/12, héron :
    ses ailes grises presque effacées ; la texture n'avait plus que le corps, silhouette calée à 0,18). Quand il garde
    nettement moins du sujet que le détourage d'après le fond (detourage_sur_fond), l'image lue par la texture est
    refaite avec ce dernier. Rend la part gardée par le moteur, ou None si rien n'est comparé."""
    if not (os.path.isfile(image) and reference and os.path.isfile(reference)):
        return None
    import numpy as np
    with Image.open(image) as im:
        a = np.asarray(im.convert("RGBA"), np.float32) / 255
    ref, alpha = detourage_sur_fond(reference, (a.shape[1], a.shape[0]))
    sujet = alpha > 0.5
    if sujet.sum() < 100:
        return None
    garde = float(((a[..., 3] > 0.5) & sujet).sum() / sujet.sum())
    if garde >= DETOURAGE_PERTE:
        return garde
    shutil.copy(image, image[:-4] + ".avant_detourage.png")
    a = np.dstack([ref, np.maximum(alpha, a[..., 3])])  # ce que le moteur gardait reste gardé (corps clair, plastron)
    Image.fromarray((a * 255).astype(np.uint8), "RGBA").save(image)
    return garde


OMBRE_BAS = 0.15        # l'ombre au sol n'est cherchée que dans le bas du sujet (cette part de sa hauteur)
OMBRE_ALPHA = 0.65      # … parmi les pixels à demi transparents (le détourage garde souvent l'ombre ainsi)
OMBRE_SATURATION = 0.12  # … et sans couleur (gris)


def enlever_ombre(image):
    """L'ombre portée au sol que le détourage a gardée sous les pieds (02/12) est rendue transparente avant la
    projection : sinon elle se peint sur le dessous des pattes. Seulement des pixels gris, à demi transparents, dans
    le bas du sujet : une patte grise opaque n'est pas touchée. Rend le nombre de pixels effacés."""
    if not os.path.isfile(image):
        return 0
    import numpy as np
    with Image.open(image) as im:
        a = np.asarray(im.convert("RGBA"), np.float32) / 255
    al = a[..., 3]
    ys = np.nonzero(al > 0.5)[0]
    if not len(ys):
        return 0
    bas = ys.max() - (ys.max() - ys.min()) * OMBRE_BAS
    rgb = a[..., :3]
    sat = (rgb.max(-1) - rgb.min(-1)) / np.maximum(rgb.max(-1), 1e-6)
    Y = np.arange(a.shape[0])[:, None]
    ombre = (al > 0.01) & (al < OMBRE_ALPHA) & (sat < OMBRE_SATURATION) & (Y > bas)
    n = int(ombre.sum())
    if n:
        a[..., 3] = np.where(ombre, 0.0, al)
        Image.fromarray((a * 255).astype(np.uint8), "RGBA").save(image)
    return n


def effacer_oeil_eloigne(image):
    """L'œil du côté éloigné d'une image de trois quarts est effacé de l'image que la texture va lire (02/12, loup :
    un « troisième œil » sur le chanfrein). Le modèle 3D n'a pas tout à fait la forme de l'image : cet œil, dessiné
    au bord du museau, tombait sur le haut du museau. L'œil éloigné du modèle est ensuite peint en miroir de l'œil
    proche (peinture du dos). Les yeux sont repérés par le contrôle par vision (API) ; sans lui, rien ne change.
    L'image d'origine reste à côté (<nom>.avant_yeux.png) ; le repérage est écrit dans <nom>.yeux.json."""
    if simulation.active() or not os.path.isfile(image) or vision.reglages()["controle"] == "desactive":
        return None
    c = vision.credits()
    if c is None or not hasattr(c, "reperer_yeux"):
        return None
    r = c.reperer_yeux(image)
    ecrire_json(image[:-4] + ".yeux.json", r)
    loin = [e for e in (r.get("yeux") or []) if r.get("fait") and e.get("cote") == "eloigne"]
    if not loin:
        return r
    import numpy as np
    with Image.open(image) as im:
        a = np.asarray(im.convert("RGBA"), np.float32)
    shutil.copy(image, image[:-4] + ".avant_yeux.png")
    h, w = a.shape[:2]
    Y, X = np.mgrid[:h, :w]
    for e in loin:
        x, y, rayon = e["x"] * w / 1000, e["y"] * h / 1000, max(2.0, e["rayon"] * w / 1000 * OEIL_MARGE)
        dist = np.hypot(X - x, Y - y)
        anneau = (dist > rayon) & (dist < rayon * 1.5) & (a[..., 3] > 127)
        if not anneau.any():
            continue
        couleur = np.median(a[anneau][:, :3], 0)
        poids = np.clip((rayon * 1.15 - dist) / (rayon * 0.3), 0, 1)[..., None]
        a[..., :3] = a[..., :3] * (1 - poids) + couleur * poids
    Image.fromarray(a.astype(np.uint8), "RGBA").save(image)
    return r


def _forme(moteur, ref, d):
    final = os.path.join(d, "modele.glb")
    brut = os.path.join(d, "forme.glb")
    # Avec l'ancien modèle part ce que la peinture du dos en avait gardé (il ne doit pas reprendre sa place). C'est
    # fait ici, une fois la carte obtenue : une demande annulée dans la file d'attente ne touche à rien.
    _effacer(final, brut, brut + ".rgba.png", os.path.join(d, "spar3d", "0", "mesh.glb"),
             os.path.join(d, "spar3d", "0", "input.png"), *restes_du_dos(final))
    if moteur in ("triposg", "hybride"):
        lot = os.path.join(d, "lot.json")
        ecrire_json(lot, [{"id": os.path.basename(d), "image": ref, "sortie": brut}])
        out = lancer([python_venv("venv_triposg"), os.path.join(C["local"], "lancer_triposg_lot.py"), lot], 1800)
        if not os.path.exists(brut):
            raise RuntimeError("TripoSG : " + out[-300:])
        corriger_detourage(brut + ".rgba.png", ref)
        enlever_ombre(brut + ".rgba.png")
        effacer_oeil_eloigne(brut + ".rgba.png")
    if moteur == "triposg":
        out = lancer([C["python_outils"], "-I", os.path.join(C["nuit"], "projeter_texture.py"), brut,
                      brut + ".rgba.png", final, "20000", "2048"], 1800)
        nom = "TripoSG + texture projetée"
    elif moteur in ("spar3d", "hybride"):
        out = lancer([python_venv("venv_spar3d"), os.path.join(C["local"], "lancer_spar3d.py"), ref, "--output-dir",
                      os.path.join(d, "spar3d"), "--texture-resolution", "1024"], 1800)
        src = os.path.join(d, "spar3d", "0", "mesh.glb")
        if not os.path.exists(src):
            raise RuntimeError("SPAR3D : " + out[-300:])
        if moteur == "spar3d":
            shutil.copy(src, final)
            nom = "SPAR3D"
        else:
            out = lancer([C["python_outils"], "-I", os.path.join(C["nuit"], "texturer_triposg.py"), src, brut, final],
                         1800)
            nom = "hybride (forme TripoSG + texture SPAR3D)"
    elif moteur == "trellis2":
        script = os.path.join(C["local"], "lancer_trellis2.py")
        if not os.path.exists(script):
            raise RuntimeError("TRELLIS.2 n'est pas encore installé.")
        # Accord de jonathan (03/12) : TRELLIS.2 seulement avec un détourage libre. L'image est donc détourée ICI,
        # d'après son fond uni, et le script du moteur reçoit une image déjà transparente : il ne doit jamais
        # charger RMBG-2.0 (licence non commerciale).
        import numpy as np
        with Image.open(ref) as im:
            taille = im.size
        rgb, alpha = detourage_sur_fond(ref, taille)
        detouree = os.path.join(d, "reference_detouree.png")
        Image.fromarray((np.dstack([rgb, alpha]) * 255).astype(np.uint8), "RGBA").save(detouree)
        out = lancer([python_venv("venv_trellis2"), script, detouree, final, "--deja-detouree"], 3600)
        nom = "TRELLIS.2"
    else:
        raise ValueError(f"moteur 3D inconnu : {moteur}")
    if not os.path.exists(final):
        raise RuntimeError(f"{nom} : " + out[-300:])
    return final, nom


def blender(script, *args, delai=1800):
    """Lance un script Blender sans fenêtre et rend sa sortie. Blender finit avec le code 0 même quand le script
    plante : chaque script écrit « … OK » à la fin, et c'est ce mot que l'appelant vérifie."""
    return lancer([C["blender"], "-b", "--factory-startup", "--python-exit-code", "1", "-P", script, "--"]
                  + [str(a) for a in args], delai)


def image_lue(d, ref):
    """L'image que le moteur 3D a vraiment lue : celle qu'il a détourée lui-même quand il la garde (TripoSG, SPAR3D),
    car sa transparence dit où est le sujet sans rien deviner ; sinon l'image de référence."""
    for x in (os.path.join(d, "forme.glb.rgba.png"), os.path.join(d, "spar3d", "0", "input.png"), ref):
        if x and os.path.isfile(x):
            return x
    return ""


def fichiers_de_la_forme(glb):
    """Ce qu'un essai de forme pose dans le dossier du sujet et que la suite relit : le modèle, les restes de la
    peinture du dos, et l'image que le moteur 3D a lue (voir image_lue). La boucle de la forme (travaux/boucle.py)
    les met de côté avant d'essayer un autre moteur, et remet ceux du meilleur essai."""
    d = os.path.dirname(glb)
    return [glb, *restes_du_dos(glb), os.path.join(d, "forme.glb.rgba.png"), os.path.join(d, "spar3d", "0", "input.png")]


def mode_dos(valeur):
    """Réglage « dos » d'une demande ou d'un plan : « auto » (repeint si la mesure le dit ; par défaut), « toujours »
    ou « jamais ». « non », « faux », 0, false = jamais."""
    if valeur is None or valeur == "" or valeur is True:
        return "auto"
    v = str(valeur).strip().lower()
    if v in ("jamais", "0", "false", "faux", "non", "no"):
        return "jamais"
    if v in ("toujours", "forcer", "force"):
        return "toujours"
    if v in ("auto", "1", "true", "vrai", "oui"):
        return "auto"
    raise ValueError(f"dos : auto, toujours ou jamais (reçu : {valeur!r})")


def peindre_dos(glb, image, mode="auto", vues=(), sujet="", vues_dos=None):
    """Dos cohérent (SUIVI P-125 ; externes/dos/peindre_dos.py, Blender, processeur seulement). Le côté que l'image
    ne montre pas est mesuré, puis repeint s'il jure avec l'avant (`mode` « auto »), dans tous les cas (« toujours »)
    ou pas du tout (« jamais »). `vues` : d'autres vues du sujet, « image:lacet:tangage ». `vues_dos` : de vraies
    vues de dos dont l'angle n'est pas connu (le script le retrouve) ; sans rien dire, celles du dossier `vues_dos\\`
    posé à côté du modèle (voir vues_de_dos). `sujet` : la description, lue par la simulation seulement.
    Dans les deux premiers cas, toute la texture est aussi ramenée aux couleurs de l'image de référence quand le
    moteur l'a rendue plus pâle (rapport « couleurs » ; réglage `dos_couleurs: "moteur"` pour garder celles du moteur).
    Le modèle repeint ou recoloré prend la place de `glb` ; celui du moteur reste à côté (<nom>_avant_dos.glb).
    Appelé une deuxième fois, il repart du modèle du moteur. Tant que le travail n'est pas fini, rien ne bouge :
    annulé en cours, le modèle en place reste celui d'avant. Ne fait jamais échouer la chaîne 3D : sans mesure, rend
    {fait: False, non_fait: raison}. Rend le rapport du script, plus `avant` et `rapport` (chemins)."""
    avant, sortie, fichier = restes_du_dos(glb)
    source = avant if os.path.isfile(avant) else glb  # toujours le modèle du moteur
    try:
        mode = mode_dos(mode)
    except ValueError:  # réglage illisible (l'API le refuse avant) : la forme est faite, on ne la perd pas pour ça
        mode = "auto"

    def non_fait(raison, r=None):
        """Pas de dos repeint : le modèle du moteur reprend sa place."""
        _effacer(sortie)
        if source == avant:
            os.replace(avant, glb)
        return dict(r or {}, fait=False, repeint=False, mode=mode, non_fait=str(raison)[:300])

    if mode == "jamais":
        _effacer(fichier)
        return non_fait("non demandé")
    if not (image and os.path.isfile(image)):
        _effacer(fichier)
        return non_fait("pas d'image de référence")
    _effacer(sortie, fichier)
    laissees = []
    if vues_dos is None:
        vues_dos, laissees = vues_de_dos(glb)

    try:
        with file.processeur():
            if simulation.active():
                simulation.dos(source, image, sortie, fichier, mode, sujet, vues_dos)
                out = "DOS OK"
            else:
                out = blender(DOS, source, image, sortie, fichier, "--mode", mode,
                              *(("--couleurs", "moteur") if C.get("dos_couleurs") == "moteur" else ()),
                              *(x for v in vues for x in ("--vue", v)),
                              *(x for v in vues_dos for x in ("--vue-dos", v)))
    except (Annule, Interrompu):
        raise
    except Exception as e:
        return non_fait(f"{type(e).__name__} : {e}")
    r = lire_json(fichier, {})
    if laissees:
        r["vues"] = list(r.get("vues") or []) + laissees
    if "DOS OK" not in out or not r.get("fait"):
        erreur = re.findall(r"ERREUR DOS : (.+)", out)
        return non_fait(r.get("non_fait") or (erreur[-1].strip() if erreur else out[-200:]), r)
    r["mode"] = mode
    if r.get("repeint") or r.get("ecrit"):  # écrit sans être repeint : seules ses couleurs sont ramenées à l'image
        if not os.path.isfile(sortie):
            return non_fait("le modèle repeint n'a pas été écrit", r)
        if source == glb:
            os.replace(glb, avant)
        os.replace(sortie, glb)
        r["avant"] = avant
    elif source == avant:
        os.replace(avant, glb)  # mesuré, pas repeint cette fois : le modèle du moteur reprend sa place
    r["rapport"] = fichier
    return r


def resume_dos(r):
    """Ce que la page du sujet et la demande gardent du rapport du dos."""
    r = r or {}
    avant, apres = r.get("dos_avant") or {}, r.get("dos_apres") or {}
    resume = {"fait": bool(r.get("fait")), "repeint": bool(r.get("repeint")), "mode": r.get("mode", "auto")}
    if r.get("non_fait"):
        resume["non_fait"] = r["non_fait"]
    if r.get("fait"):
        resume.update(incoherent=bool(avant.get("incoherent")), raisons=list(avant.get("raisons") or []),
                      reste=list(apres.get("raisons") or []) if r.get("repeint") else [],
                      part_cachee=avant.get("part_cachee"), parts=r.get("parts") or {},
                      camera=r.get("camera") or {}, couleurs=r.get("couleurs") or {})
    if r.get("vues"):
        # Les vraies vues de dos (étape 2b) : l'angle retrouvé par le script, ou la raison de leur mise à l'écart.
        resume["vues"] = [{"nom": os.path.basename(str(v.get("image", ""))), **{c: v[c] for c in (
            "lacet", "silhouette", "ecart_au_dos", "ecartee") if c in v}} for v in r["vues"]]
    for cle in ("avant", "rapport", "simulation"):
        if r.get(cle):
            resume[cle] = r[cle]
    resume["alertes"] = alertes_dos(r)
    return resume


def alertes_dos(r):
    """Ce que le rapport du dos donne à vérifier à l'œil. Un dos mesuré cohérent, ou repeint et cohérent après, ne
    dit rien : c'est jonathan qui juge, dans la Galerie."""
    r = r or {}
    if r.get("mode") == "jamais" or not r:
        return []
    if not r.get("fait"):
        return ["dos : non mesuré (" + str(r.get("non_fait") or "raison inconnue") + ") : regarde le dos du modèle"]
    apres = r.get("dos_apres") or {}
    alertes = []
    if apres.get("incoherent"):
        alertes.append("dos : " + ("repeint, mais il jure encore avec l'avant" if r.get("repeint") else
                                   "il jure avec l'avant et n'a pas été repeint")
                       + " (" + ", ".join(apres.get("raisons") or ["mesure"]) + ")")
    return alertes


def lacet_connu(glb, image="", origine=""):
    """Sens du modèle : (lacet en degrés, d'où il vient), ou (None, "") si rien ne le dit. Convention
    d'orientations.py : la rotation autour de la verticale qui amène l'avant du modèle vers +Z.
    Dans l'ordre : correction faite à la main dans la Galerie sur le modèle d'origine, modèle du jeu, avant mesuré
    par le script du dos (avant_du_dos), puis silhouette du modèle calée sur son image de référence. Un sens déduit
    d'un ancien squelette ne compte pas (il a pu être posé à l'envers), le lacet 0 « par défaut » non plus."""
    if simulation.active():
        return simulation.lacet(origine or glb, image)
    for fichier in dict.fromkeys(f for f in (origine, glb) if f):
        manuel = lire_json(os.path.join(C["nuit"], "orientations_manuelles.json"), {}).get(fichier)
        if isinstance(manuel, dict) and "lacet" in manuel:
            return float(manuel["lacet"]), "manuel"
        cache = os.path.join(C["nuit"], "orientations.json")
        connu = lire_json(cache, {}).get(fichier) or {}
        perime = bool(connu) and os.path.exists(fichier) and os.path.getmtime(fichier) > os.path.getmtime(cache)
        avant = avant_du_dos(fichier)
        if avant is not None:
            if perime or connu.get("par") != "symétrie" or connu.get("lacet") != round(avant, 1):
                orienter(fichier, avant=avant)
        elif (image and os.path.exists(image)) or not connu or perime or connu.get("par") == "symétrie":
            # recalculé avec l'image : elle a pu changer depuis le dernier calcul. Sans image, on garde ce qui est
            # déjà connu (un recalcul à l'aveugle remplacerait un sens lu sur l'image par le lacet 0 par défaut),
            # sauf si le modèle a été remplacé depuis : le sens connu était celui de l'ancien.
            orienter(fichier, image)
        o = lire_json(os.path.join(C["nuit"], "orientations.json"), {}).get(fichier) or {}
        if o.get("source") in ("jeu", "image") and "lacet" in o:
            return float(o["lacet"]), o["source"]
    return None, ""


def voulu(valeur, defaut=True):
    """Un réglage oui / non venu d'une demande : absent = le défaut ; « faux », « non », 0, false = non."""
    if valeur is None or valeur == "":
        return defaut
    if isinstance(valeur, str):
        return valeur.strip().lower() not in ("0", "false", "faux", "non", "no")
    return bool(valeur)


def riguer(glb, squelette, sortie, moteur="quaternius", lacet=None, retourner=False, ajuster=True, recaler=True):
    """Pose un squelette. Quaternius = Blender (processeur) ; UniRig = modèle d'IA (carte graphique).
    `lacet` : sens du modèle (voir lacet_connu) ; sans lui, le sens tête / queue n'est que supposé et le rapport le
    dit. `retourner` : demi-tour demandé (l'animal marchait à reculons). `ajuster` : le squelette est ajusté aux
    pattes du modèle (sinon le modèle est déformé pour tenir dans la boîte du squelette, l'ancienne façon) ;
    `recaler` : les animations sont recalées au sol. Rend le rapport du rig : {sens, ajustement, etirement, poids,
    sol, fidelite, mesures_animations, materiaux, os, animations} ({} pour UniRig)."""
    if os.path.abspath(glb) == os.path.abspath(sortie):
        raise ValueError("squelette : le fichier de sortie est le modèle lu (il serait écrasé par son propre rig)")
    rapport = sortie[:-4] + "_rig.json"
    source = os.path.join(C["rig"], f"{squelette}_copie.glb")
    if moteur != "unirig" and not simulation.active() and not os.path.isfile(source):
        # vérifié avant d'effacer quoi que ce soit : un squelette absent ne coûte pas l'ancien résultat
        raise RuntimeError(f"squelette « {squelette} » introuvable sur ce PC (attendu : {source})")
    _effacer(sortie, rapport)
    if simulation.active():
        with file.processeur():
            simulation.riguer(glb, squelette, sortie, rapport, lacet, retourner)
        return lire_json(rapport, {})
    if moteur == "unirig":
        script = os.path.join(C["local"], "lancer_unirig.py")
        if not os.path.exists(script):
            raise RuntimeError("UniRig n'est pas encore installé : choisis un squelette Quaternius.")
        with file.carte("3d:unirig"):
            out = lancer([python_venv("venv_unirig"), script, glb, sortie], 3600)
        if not os.path.exists(sortie):
            raise RuntimeError("squelette : " + out[-300:])
        return {}
    options = ([] if ajuster else ["--sans-ajustement"]) + ([] if recaler else ["--sans-recalage"])
    r = _riguer_blender(source, glb, sortie, rapport, "auto", lacet, retourner, options)
    # Contrôler, corriger, recontrôler (P-124, P-129) : si les animations font moins bien que l'animal d'origine du
    # squelette, les autres étendues de queue qui déforment peu le modèle sont essayées, et celle dont les animations
    # sont les plus justes est gardée. Un défaut que l'animal d'origine a aussi (raton qui flotte au repos) ne se
    # corrige pas ainsi : pas d'essai pour lui.
    essais = [{"queue": r.get("queue"), "etirement": r.get("etirement"), "defaut": defaut_animations(r)}]
    if essais[0]["defaut"] is not None and essais[0]["defaut"] > SOL_MAX:
        autres = sorted(((q, e) for q, e in (r.get("queues") or {}).items()
                         if q != r.get("queue") and 1 / QUEUE_ETIREMENT_MAX <= e <= QUEUE_ETIREMENT_MAX),
                        key=lambda qe: abs(math.log(qe[1])))
        for q, e in autres:
            essai = sortie[:-4] + f"_essai_{q}.glb"
            fichiers = [essai, essai[:-4] + "_rig.json", essai[:-4] + "_animations.json"]
            try:
                r2 = _riguer_blender(source, glb, essai, fichiers[1], q, lacet, retourner, options)
            except RuntimeError as err:
                essais.append({"queue": q, "etirement": e, "erreur": str(err)[:200]})
                _effacer(*fichiers)
                continue
            essais.append({"queue": q, "etirement": r2.get("etirement"), "defaut": defaut_animations(r2)})
            if essais[-1]["defaut"] is not None and essais[-1]["defaut"] < defaut_animations(r) - QUEUE_GAIN_MIN:
                os.replace(essai, sortie)
                os.replace(fichiers[2], sortie[:-4] + "_animations.json")
                r = r2
            _effacer(*fichiers)
    if len(essais) > 1:
        r["essais_queue"] = essais
    ecrire_json(rapport, r)
    return r


def _riguer_blender(source, glb, sortie, rapport, queue, lacet, retourner, options=()):
    """Un passage du script du squelette puis la mesure de ses animations. Rend le rapport ; lève si le rig échoue."""
    _effacer(sortie, rapport)
    with file.processeur():
        # « auto » : les translations des animations prennent l'échelle de l'armature lue dans le fichier (P-124).
        out = blender(RIGGER, source, glb, sortie, "0", "auto", "auto", queue,
                      "--rapport", rapport, *(["--lacet", lacet] if lacet is not None else []),
                      *(["--retourner"] if retourner else []), *options)
    if "RIG OK" not in out or not os.path.exists(sortie):
        erreur = re.findall(r"ERREUR RIG : (.+)", out)
        _effacer(sortie, sauf=glb)  # un fichier écrit avant une erreur ne passe pas pour un squelette réussi
        raise RuntimeError("squelette : " + (erreur[-1].strip() if erreur else out[-300:]))
    r = lire_json(rapport, {})
    r["mesures_animations"] = mesurer_animations(sortie, source)
    ecrire_json(rapport, r)
    return r


def defaut_animations(rapport):
    """Un seul nombre pour comparer deux essais de squelette : la somme, sur les animations, de ce qui dépasse
    l'animal d'origine (sol traversé, arêtes étirées) et de ce qui flotte. None si rien n'a été mesuré."""
    mesures = rapport.get("mesures_animations") or {}
    if mesures.get("non_mesure") or not mesures.get("animations"):
        return None
    ref = (mesures.get("reference") or {}).get("animations") or {}
    total = 0.0
    for nom, m in mesures["animations"].items():
        r = ref.get(nom) or {}
        total += max(0.0, m.get("sol", 0) - r.get("sol", 0)) + max(0.0, (m.get("flotte") or 0) - (r.get("flotte") or 0))
        total += max(0.0, m.get("etire", 0) - r.get("etire", 0))
    return round(total, 4)


def mesurer_animations(glb, reference=""):
    """Mesures des animations d'un modèle animé (externes/rig/animations.py) : pour chaque animation, le corps
    passe-t-il sous le sol, flotte-t-il, s'étire-t-il ? `reference` : l'animal d'origine du squelette, mesuré de la
    même façon. Ne fait jamais échouer le squelette : sans mesure, rend {non_mesure: raison}."""
    fichier = glb[:-4] + "_animations.json"
    _effacer(fichier)
    try:
        with file.processeur():
            out = blender(ANIMATIONS, glb, fichier, *(["--reference", reference] if reference else []), delai=600)
    except Exception as e:
        return {"non_mesure": f"{type(e).__name__} : {e}"[:200]}
    if "ANIMATIONS OK" not in out or not os.path.exists(fichier):
        erreur = re.findall(r"ERREUR ANIMATIONS : (.+)", out)
        return {"non_mesure": (erreur[-1].strip() if erreur else out[-200:])}
    return lire_json(fichier, {})


def alertes_rig(rapport):
    """Ce que le rapport du squelette donne à vérifier à l'œil : des phrases pour la demande et la page du sujet."""
    alertes = []
    sens = rapport.get("sens") or {}
    if sens and not sens.get("verifie"):
        alertes.append("squelette : sens tête / queue non vérifié (aucune image de référence ne le dit) : regarde "
                       "l'animation de marche, et retourne le squelette s'il marche à reculons")
    e = rapport.get("etirement")
    if isinstance(e, (int, float)) and e > 0 and not 1 / ETIREMENT_MAX <= e <= ETIREMENT_MAX:
        alertes.append(f"squelette : modèle {'étiré' if e > 1 else 'tassé'} en longueur (× {e:.2f}) pour tenir sur ce "
                       "squelette : essaie un squelette d'une autre taille")
    ajustement = rapport.get("ajustement") or {}
    if ajustement.get("methode") == "boite" and str(ajustement.get("raison", "")).startswith("modèle"):
        alertes.append("squelette : pattes non lues sur le modèle (" + ajustement["raison"].split(" : ", 1)[-1]
                       + ") : squelette posé sans être ajusté à ses pattes, regarde les animations de près")
    methode = str((rapport.get("poids") or {}).get("methode") or "")
    if "repli" in methode or "os le plus proche" in methode:
        alertes.append(f"squelette : poids automatiques en échec, remplacés ({methode}) : les déformations sont à "
                       "regarder de près")
    return alertes + alertes_animations(rapport.get("mesures_animations"))


def alertes_animations(mesures):
    """Phrases tirées des mesures des animations : ce qui dépasse l'animal d'origine du squelette, au plus fort
    d'abord. Un défaut que l'animal d'origine a déjà dans la même animation n'est pas compté."""
    if not isinstance(mesures, dict) or not mesures:
        return []
    if mesures.get("non_mesure"):
        return ["animations : non mesurées (" + str(mesures["non_mesure"]) + ")"]
    ref = (mesures.get("reference") or {}).get("animations") or {}
    sol, queue, flotte, etire = [], [], [], []
    for nom, m in (mesures.get("animations") or {}).items():
        r = ref.get(nom) or {}
        if m.get("sol", 0) - r.get("sol", 0) > SOL_MAX:
            sol.append((m["sol"], nom))
        if m.get("queue", 0) - max(m.get("sol", 0), r.get("queue", 0)) > QUEUE_SOL_MAX:
            queue.append((m["queue"], nom))
        if (m.get("flotte") or 0) > FLOTTE_MAX and "jump" not in nom.lower():  # un saut ne touche pas le sol, exprès
            flotte.append((m["flotte"], nom))
        if m.get("etire", 0) - r.get("etire", 0) > ETIRE_MAX:
            etire.append((m["etire"], nom))

    def liste(cas, decimales=0):
        return ", ".join(f"{nom} {v * 100:.{decimales}f} %".replace(".", ",") for v, nom in sorted(cas, reverse=True)[:4]) + (
            f" et {len(cas) - 4} autre(s)" if len(cas) > 4 else "")
    alertes = []
    if sol:
        alertes.append(f"animations : le corps passe sous le sol ({liste(sol)}, en part de la hauteur) : le squelette "
                       "n'a pas les proportions du modèle, essaie-en un autre")
    if queue:
        alertes.append(f"animations : la queue passe sous le sol ({liste(queue)}, en part de la hauteur) : le corps et "
                       "les pattes sont justes, c'est la queue du modèle qui est plus basse que celle du squelette")
    if flotte:
        alertes.append(f"animations : le modèle ne touche pas le sol ({liste(flotte)}, en part de la hauteur)")
    if etire:
        alertes.append(f"animations : maillage étiré ({liste(etire, 1)} des arêtes) : regarde les pattes et les "
                       "articulations")
    return alertes


def miniature(glb, dossier, lacet=None):
    """Les quatre vues de contrôle (face, dos, profil, dessus) et leur planche. `lacet` (voir lacet_connu) : le sens
    d'un modèle SANS squelette ; sans lui, l'avant est supposé en +Z, ce qui n'est vrai que d'un modèle animé par
    l'Atelier (un SPAR3D brut regarde ailleurs : ses vues « face » et « dos » étaient échangées)."""
    _effacer(*(os.path.join(dossier, f"{v}.png") for v in ("face", "dos", "profil", "dessus", "miniature", "tete",
                                                             "tete_face", "tete_3q_gauche", "tete_3q_droit")))
    with file.processeur():
        if simulation.active():
            simulation.miniature(glb, dossier, lacet)
        else:
            blender(MINIATURE, glb, dossier, *(["--lacet", lacet] if lacet is not None else []), delai=900)
    vues = [os.path.join(dossier, f"{v}.png") for v in ("face", "dos", "profil", "dessus")]
    if not all(os.path.exists(v) for v in vues):
        return None
    planche = Image.new("RGB", (640, 640), "white")
    for k, v in enumerate(vues):
        with Image.open(v) as im:
            planche.paste(im.convert("RGB"), ((k % 2) * 320, (k // 2) * 320))
    sortie = os.path.join(dossier, "miniature.png")
    planche.save(sortie)
    tetes = [os.path.join(dossier, f"tete_{v}.png") for v in ("3q_gauche", "face", "3q_droit")]
    if all(os.path.exists(v) for v in tetes):  # les trois gros plans de la tête, côte à côte (contrôle des yeux)
        bande = Image.new("RGB", (960, 320), "white")
        for k, v in enumerate(tetes):
            with Image.open(v) as im:
                bande.paste(im.convert("RGB").resize((320, 320)), (k * 320, 0))
        bande.save(os.path.join(dossier, "tete.png"))
    return sortie


TEXTURES_PX = (512, 1024, 2048, 4096)
TRIANGLES = (500, 200000)  # bornes du réglage « polygones visés »


def reglages_finition(d):
    """Réglages de finition d'une demande ou d'un plan, vérifiés : {"triangles": N, "texture": N} (clés absentes =
    le budget et la taille de la catégorie, comme avant). Un réglage hors bornes est refusé avec la raison."""
    out = {}
    if d.get("triangles") not in (None, "", 0, "0", "auto"):
        try:
            n = int(float(d["triangles"]))
        except (TypeError, ValueError):
            raise ValueError(f"triangles doit être un nombre (reçu : {d['triangles']!r})")
        if not TRIANGLES[0] <= n <= TRIANGLES[1]:
            raise ValueError(f"triangles doit être entre {TRIANGLES[0]} et {TRIANGLES[1]} (reçu : {n})")
        out["triangles"] = n
    if d.get("texture") not in (None, "", 0, "0", "auto"):
        try:
            n = int(float(d["texture"]))
        except (TypeError, ValueError):
            raise ValueError(f"texture doit être un nombre de pixels (reçu : {d['texture']!r})")
        if n not in TEXTURES_PX:
            raise ValueError(f"texture : {', '.join(map(str, TEXTURES_PX))} pixels (reçu : {n})")
        out["texture"] = n
    return out


def finir(glb, categorie="creature", etage="", options=(), lacet=None, triangles=None, texture=None):
    """« Finition jeu » (Blender, processeur) : réduction au budget, normales cuites, délighting, harmonisation,
    texture à la bonne taille, LOD à côté. Rend (glb_jeu, rapport) ; le modèle d'origine reste à côté.
    `lacet` (voir lacet_connu) : pour un modèle SANS squelette, il dit où est la tête, dont les détails sont gardés
    (un modèle animé a ses os de tête, le lacet ne lui sert pas)."""
    sortie = glb[:-4] + "_jeu.glb"
    rapport = glb[:-4] + "_jeu_rapport.json"
    # Tout ce que la finition écrit à côté : une finition ratée ne laisse ni vieille carte de normales ni vieux LOD.
    voisins = [glb[:-4] + suffixe for suffixe in ("_jeu_normales.png", "_jeu_lod1.glb", "_jeu_lod2.glb")]
    _effacer(sortie, rapport, *voisins)
    with file.processeur():
        if simulation.active():
            simulation.finir(glb, sortie, rapport, categorie, triangles, texture)
        else:
            out = blender(os.path.join(ICI, "finition", "finition_jeu.py"), glb, sortie, rapport, categorie,
                          *(["--etage", etage] if str(etage).isdigit() else []),
                          *(["--lacet", lacet] if lacet is not None else []),
                          *(["--triangles", int(triangles)] if triangles else []),
                          *(["--texture", int(texture)] if texture else []), *options)
            if "FINITION OK" not in out or not os.path.exists(sortie):
                _effacer(sortie, rapport, *voisins)
                erreurs = [l.split("ERREUR FINITION :", 1)[1].strip() for l in out.splitlines() if "ERREUR FINITION :" in l]
                raise RuntimeError("finition jeu : " + (erreurs[-1] if erreurs else out[-300:]))
    return sortie, lire_json(rapport, {})


def decouper(glb, d, plan, reference=""):
    """Découpe en parties (voie Blender, sans IA ; les parties par IA sont dans travaux/parties_ia.py) : yeux, sabots,
    bois ou cornes séparés, chacun avec son matériau. Rend {glb, parties, lacet, outil}."""
    c = plan.get("criteres", {})
    desc = (c.get("description") or "").lower()
    if c.get("mouvement") == "volant":
        cat = "oiseau"
    elif any(m in desc for m in ("cerf", "bois", "corne", "bouc", "taureau", "antler", "horn")):
        cat = "cerf"
    elif c.get("mouvement") == "quadrupede":
        cat = "quadrupede"
    else:
        cat = "autre"
    connu, source = lacet_connu(glb, reference)
    lacet = connu if connu is not None else 0.0
    sortie, rapport = os.path.join(d, "modele_parties.glb"), os.path.join(d, "parties.json")
    _effacer(sortie, rapport, sauf=glb)
    with file.processeur():
        if simulation.active():
            simulation.decouper(glb, sortie, rapport, cat)
        else:
            out = blender(os.path.join(ICI, "parties", "parties_blender.py"), glb, sortie, rapport, lacet, cat,
                          delai=900)
            if "PARTIES OK" not in out or not os.path.exists(sortie):
                _effacer(sortie, rapport, sauf=glb)
                raise RuntimeError("découpe en parties : " + out[-300:])
    r = lire_json(rapport, {})
    notes = [str(n) for n in r.get("notes") or []]
    if connu is None:
        notes.append("sens du modèle inconnu (pas d'image de référence lisible) : la tête a été cherchée du côté "
                     "supposé, les yeux peuvent manquer")
    return {"glb": sortie, "parties": r.get("parties", {}), "lacet": lacet, "sens": source or "inconnu",
            "categorie": cat, "outil": "Blender (découpe par couleur)", "notes": notes}


def orienter(glb, image="", avant=None):
    """Axe avant du nouveau modèle (orientations.py), tout de suite, pour que la Galerie le montre de face.
    `avant` : le sens déjà mesuré par le script du dos (avant_du_dos), qui passe avant la silhouette."""
    if simulation.active():
        return
    with file.processeur():
        lancer([C["python_outils"], os.path.join(ICI, "orientations.py"), "--fichier", glb]
               + (["--image", image] if image and os.path.exists(image) else [])
               + (["--avant", str(avant)] if avant is not None else []), 600)


def au_catalogue(p, ident, glb, q, nom_chaine, moteur, anime, image="", avant=None, **plus):
    """Copie le modèle final dans la galerie du projet et écrit (ou remplace) sa fiche du catalogue 3D."""
    os.makedirs(p["galerie_modeles"], exist_ok=True)
    dst = os.path.join(p["galerie_modeles"], ident + ".glb")
    shutil.copy(glb, dst)
    fiche = {"fichier": dst, "categorie": q.get("categorie") or ("creature" if q.get("squelette") else "decor"),
             "outil": "Atelier : " + nom_chaine, "actuel": "", "hauteur": float(q.get("hauteur", 1.0)),
             "anime": anime, "comparer": q.get("comparer", ""), "version_de": q.get("version_de", ""),
             "prompt": q.get("prompt_brut") or q.get("description", ""), "graine": q.get("graine"), "chaine": moteur,
             "projet": p["id"]}
    fiche.update(plus)

    def poser(c):
        c[ident] = fiche
    modifier_json(p["catalogue_3d"], {}, poser)
    orienter(dst, image, None if anime else avant)  # un modèle animé a le sens de son squelette, plus celui du brut
    return dst


def au_catalogue_sans_modele(p, ident, tout_en_un, raison, prompt="", plan=None):
    """Sujet Tout-en-un qui n'a pas (encore) de modèle 3D, par exemple parce que son image de référence est refusée :
    il a quand même sa fiche au catalogue, pour que la Galerie le montre avec son image et la raison. Un sujet qui a
    déjà un modèle garde sa fiche."""
    plan = plan or {}

    def poser(c):
        ancien = c.get(ident)
        if isinstance(ancien, dict) and not ancien.get("sans_modele"):
            return
        c[ident] = {"fichier": "", "sans_modele": str(raison), "categorie": plan.get("categorie") or "creature",
                    "outil": "Atelier : Tout-en-un", "actuel": "", "hauteur": float(plan.get("hauteur", 1.0)),
                    "anime": False, "comparer": plan.get("comparer", ""), "version_de": "", "prompt": prompt,
                    "graine": plan.get("graine"), "chaine": plan.get("modele_3d") or "", "projet": p["id"],
                    "tout_en_un": tout_en_un}
    modifier_json(p["catalogue_3d"], {}, poser)


def categorie_finition(q):
    return {"decor": "decor", "objet": "objet", "boss": "boss", "legendaire": "legendaire"}.get(q.get("categorie"), "creature")


def faire_modele3d(t, p, progression=None):
    q = t["params"]
    ident = file.etape(t, "ident", lambda: q.get("ident") or f"atelier_{horodate()}")
    d = os.path.join(p["resultats"], "modeles", ident)
    os.makedirs(d, exist_ok=True)
    avec_rig, avec_finition = bool(q.get("squelette")), bool(q.get("finition", True))
    total = 3 + avec_rig + avec_finition
    pas = iter(range(total))

    def annoncer(nom):
        file.progresser(t, nom, next(pas) / total)

    annoncer("image de référence")
    ref, prompt = file.etape(t, "reference", lambda: reference(t, p, d))
    moteur = registre.entree(t["modele"])["moteur"]
    annoncer("forme 3D et texture")
    final, nom = file.etape(t, "forme", lambda: forme(moteur, ref, d))
    # Dos cohérent (P-125) : mesuré, repeint s'il jure avec l'avant. Processeur seulement, la carte est déjà rendue.
    dos = file.etape(t, "dos", lambda: resume_dos(peindre_dos(final, image_lue(d, ref), q.get("dos"),
                                                              sujet=q.get("description", ""))))
    brut = final  # le modèle sans squelette : c'est son sens que le script du dos a mesuré
    # Le sens du modèle (où est la tête) se lit sur l'image qui a servi à le faire, détourée si elle existe.
    image_sens = next((x for x in (os.path.join(d, "forme.glb.rgba.png"), ref) if os.path.exists(x)), "")
    # Bords de l'image de référence (P-128) : un cadre, un décor ou un sol finissent dans le modèle. Ici, seulement
    # une alerte ; la reprise automatique de l'image est dans le Tout-en-un (travaux/boucle.py).
    alertes = [a.replace("bords : ", "bords de l'image de référence : ", 1) for a in controle.bords(ref)["alertes"]]
    alertes += dos.get("alertes") or []
    if dos.get("repeint"):
        nom += " + dos repeint"
    if avec_rig:
        annoncer("squelette")

        def poser_squelette():
            rig = os.path.join(d, "modele_anime.glb")
            m_rig = registre.verifier("squelette", q.get("modele_squelette"))
            lacet, _ = lacet_connu(final, image_sens)
            rapport = riguer(final, q["squelette"], rig, registre.entree(m_rig)["moteur"], lacet, bool(q.get("retourner")),
                             ajuster=voulu(q.get("ajuster")))
            return rig, " + UniRig" if m_rig == "unirig" else " + rig Quaternius", alertes_rig(rapport)
        pose = list(file.etape(t, "squelette", poser_squelette))
        final, suffixe = pose[0], pose[1]
        alertes += pose[2] if len(pose) > 2 else []
        nom += suffixe
    if avec_finition:  # étapes « finition jeu », activées par défaut
        annoncer("finition jeu")

        def finition():
            lacet = None if avec_rig else lacet_connu(final, image_sens)[0]
            return finir(final, categorie_finition(q), q.get("etage", ""), lacet=lacet, **reglages_finition(q))[0]
        final = file.etape(t, "finition", finition)
        nom += " + finition jeu"
    annoncer("miniatures et Galerie")
    mini = miniature(final, os.path.join(d, "vues"), None if avec_rig else avant_du_dos(brut))
    ecrire_infos(os.path.join(d, "description"), {"Description": q.get("description", ""), "Chaine": nom,
                                                  "Modele_id": t["modele"], "Squelette": q.get("squelette", ""),
                                                  "Graine": q.get("graine"), "Prompt": prompt or q.get("description", ""),
                                                  "Version_de": q.get("version_de", ""), "Projet": p["id"],
                                                  "Comparaison": t.get("comparaison") or ""})
    galerie = au_catalogue(p, ident, final, dict(q, prompt_brut=prompt or q.get("prompt_brut", "")), nom, t["modele"],
                           avec_rig, image_sens, avant=avant_du_dos(brut))
    return {"glb": final, "reference": ref, "miniature": mini, "galerie": galerie, "cle": "3d:" + ident,
            "prompt": prompt or q.get("prompt_brut", ""), "alertes": alertes, "dos": dos}, nom


def faire_squelette(t, p):
    q = t["params"]
    ident = file.etape(t, "ident", lambda: f"rig_{horodate()}")
    d = os.path.join(p["resultats"], "squelettes", ident)
    os.makedirs(d, exist_ok=True)
    src = os.path.join(d, "entree.glb")
    shutil.copy(q["glb"], src)
    sortie = os.path.join(d, "anime.glb")

    def poser():
        # Le sens : donné avec la demande (params.lacet), sinon celui que la Galerie connaît pour ce modèle.
        if q.get("lacet") not in (None, ""):
            lacet = float(q["lacet"])
        else:
            lacet, _ = lacet_connu(src, "", origine=q["glb"])
        return riguer(src, q["squelette"], sortie, registre.entree(t["modele"])["moteur"], lacet, bool(q.get("retourner")),
                      ajuster=voulu(q.get("ajuster")))
    rapport = file.etape(t, "squelette", poser)
    mini = miniature(sortie, os.path.join(d, "vues"))
    return {"glb": sortie, "miniature": mini, "rig": rapport, "alertes": alertes_rig(rapport)}, "squelette " + q["squelette"]


def squelette_sans_carte(t):
    """Vrai si ce travail « squelette » n'utilise pas la carte (Quaternius = Blender) : il peut démarrer même quand
    elle est prise."""
    return registre.entree(t.get("modele") or "quaternius")["moteur"] != "unirig"
