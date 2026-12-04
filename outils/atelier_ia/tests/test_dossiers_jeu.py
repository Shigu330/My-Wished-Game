"""Les modèles 3D du jeu dans la Galerie (jonathan, 04/12 : « tout au même endroit ») : montrés là où ils sont, en
lecture seule, sans copie ; les dossiers regardés se règlent.

    python -m pytest outils/atelier_ia/tests/test_dossiers_jeu.py -q"""
import hashlib
import os
import urllib.error
import urllib.request

import pytest

from conftest import Refus
from test_trouvailles import _modele

PROJET = "pacte_de_cendre"


def _empreintes(dossier):
    out = {}
    for d, _, fichiers in os.walk(dossier):
        for f in fichiers:
            c = os.path.join(d, f)
            with open(c, "rb") as fic:
                out[os.path.relpath(c, dossier)] = (hashlib.sha256(fic.read()).hexdigest(), os.path.getmtime(c))
    return out


def _jeu(tmp_path):
    jeu = tmp_path / "jeu" / "assets"
    (jeu / "monstres").mkdir(parents=True)
    (jeu / "decors" / "nature").mkdir(parents=True)
    (jeu / ".git").mkdir()
    _modele(str(jeu / "monstres" / "loup.glb"), socle=False, squelette=True)
    _modele(str(jeu / "decors" / "nature" / "souche.glb"), socle=False, squelette=False)
    _modele(str(jeu / ".git" / "cache.glb"), socle=False, squelette=False)
    (jeu / "monstres" / "pas_telecharge.glb").write_bytes(b"version https://git-lfs.github.com/spec/v1\noid sha256:0\n")
    (jeu / "monstres" / "notes.txt").write_text("secret du jeu", encoding="utf-8")
    return str(jeu)


def test_la_galerie_montre_les_modeles_du_jeu_sans_rien_copier_ni_modifier(atelier_neuf, tmp_path):
    jeu = _jeu(tmp_path)
    avant = _empreintes(jeu)
    a = atelier_neuf()
    a.demarrer()
    # Au départ : le dossier « assets » du dépôt du jeu (config.json). Une liste vide ne montre plus rien.
    depart = a.appel("GET", "/api/galerie/dossiers")
    assert not depart["regle_ici"] and [d["chemin"] for d in depart["dossiers"]] == depart["defaut"]
    assert a.appel("PUT", "/api/galerie/dossiers", {"dossiers": []})["modeles"] == 0
    assert [e for e in a.appel("GET", f"/api/galerie?projet={PROJET}") if e["type"] == "jeu"] == []

    e = a.appel("PUT", "/api/galerie/dossiers", {"dossiers": [jeu]})
    assert e["modeles"] == 2 and e["lecture_seule"] and e["dossiers"] == [{"chemin": jeu, "existe": True, "modeles": 2}]
    vus = {x["cle"]: x for x in a.appel("GET", f"/api/galerie?projet={PROJET}&type=jeu")}
    assert set(vus) == {"jeu:0/monstres/loup.glb", "jeu:0/decors/nature/souche.glb"}, "ni fichier caché, ni pointeur LFS"
    loup = vus["jeu:0/monstres/loup.glb"]
    assert loup["titre"] == "loup" and loup["outil"] == "jeu : monstres" and loup["lecture_seule"]
    assert loup["chemin"] == os.path.join(jeu, "monstres", "loup.glb"), "la Galerie pointe vers l'emplacement d'origine"
    assert loup["glb"] == "/externe/0/monstres/loup.glb"
    # Le modèle est servi depuis son dossier, octet pour octet.
    with open(loup["chemin"], "rb") as f:
        assert a.appel("GET", loup["glb"], brut=True) == f.read()
    # Rien d'autre ne sort : pas un autre type de fichier, pas un dossier caché, pas un chemin qui remonte.
    for adresse in ("/externe/0/monstres/notes.txt", "/externe/0/.git/cache.glb", "/externe/0/../../config.json",
                    "/externe/0/%2e%2e/%2e%2e/config.json", "/externe/7/monstres/loup.glb"):
        with pytest.raises(Refus) as x:
            a.appel("GET", adresse, brut=True)
        assert x.value.code == 404, adresse
    # Les autres projets ne les montrent pas ; un avis se note sans toucher au fichier ; rien ne se refait d'ici.
    assert [e for e in a.appel("GET", "/api/galerie?projet=essais_libres") if e["type"] == "jeu"] == []
    a.appel("POST", "/api/validation", {"projet": PROJET, "cle": loup["cle"], "statut": "à refaire", "note": "trop léger"})
    assert a.appel("GET", f"/api/galerie?projet={PROJET}&texte=loup&type=jeu")[0]["statut"] == "à refaire"
    r = a.appel("POST", "/api/archives/galerie", {"projet": PROJET, "avant": "2100-01-01 00:00", "essai": True})
    assert not [c for c in r.get("cles", []) if c.startswith("jeu:")], "les modèles du jeu ne se rangent pas"

    # Aucun fichier du jeu n'a été créé, modifié ni supprimé, et rien n'a été copié chez l'Atelier.
    assert _empreintes(jeu) == avant
    hors_du_jeu = lambda d: not os.path.abspath(d).startswith(os.path.dirname(jeu))  # noqa: E731
    copies = [f for d, _, fs in os.walk(a.dossier) if hors_du_jeu(d) for f in fs if f in ("loup.glb", "souche.glb")]
    assert copies == [], f"copié dans l'Atelier : {copies}"


def test_les_dossiers_se_reglent_par_l_api_et_par_la_commande(atelier_neuf, tmp_path):
    jeu = _jeu(tmp_path)
    autre = tmp_path / "packs"
    autre.mkdir()
    _modele(str(autre / "coffre.glb"), socle=False, squelette=False)
    a = atelier_neuf()
    a.demarrer()
    a.appel("PUT", "/api/galerie/dossiers", {"dossiers": []})
    code, r, err = a.cli("dossiers-jeu", "--ajouter", jeu)
    assert code == 0 and r["modeles"] == 2 and r["regle_ici"], err
    code, r, err = a.cli("dossiers-jeu", "--ajouter", str(autre))
    assert code == 0 and [d["modeles"] for d in r["dossiers"]] == [2, 1], err
    code, vus, err = a.cli("galerie", "--projet", PROJET, "--type", "jeu")
    assert code == 0 and {e["cle"] for e in vus} >= {"jeu:1/coffre.glb"}, err
    code, r, err = a.cli("dossiers-jeu", "--retirer", jeu)
    assert code == 0 and [d["chemin"] for d in r["dossiers"]] == [str(autre)], err
    for faux, mot in (([str(tmp_path / "absent")], "introuvable"), ("C:\\x", "une liste"), ([os.path.abspath(os.sep)], "disque entier")):
        with pytest.raises(Refus) as x:
            a.appel("PUT", "/api/galerie/dossiers", {"dossiers": faux})
        assert x.value.code == 400 and mot in x.value.detail
    assert [d["chemin"] for d in a.appel("GET", "/api/galerie/dossiers")["dossiers"]] == [str(autre)], "rien n'est écrit sur un refus"
    code, r, err = a.cli("dossiers-jeu", "--remettre")
    assert code == 0 and not r["regle_ici"], err


def test_les_gltf_et_leurs_fichiers_lies_se_montrent_et_les_vignettes_se_retrouvent(atelier_neuf, tmp_path):
    """Retour du PC (04/12) : une bonne part des modèles du jeu sont des .gltf avec leur .bin, et sans vignette une
    Galerie de mille modèles ne sert à rien. Les vignettes déjà faites ailleurs sont retrouvées par le nom."""
    import json
    from PIL import Image
    jeu = _jeu(tmp_path)
    decor = os.path.join(jeu, "decors", "kit")
    os.makedirs(decor)
    with open(os.path.join(decor, "mur.bin"), "wb") as f:
        f.write(b"\0" * 36)
    with open(os.path.join(decor, "mur.gltf"), "w", encoding="utf-8") as f:
        json.dump({"asset": {"version": "2.0"}, "buffers": [{"uri": "mur.bin", "byteLength": 36}],
                   "images": [{"uri": "mur.png"}], "padding": "x" * 1200}, f)
    Image.new("RGB", (8, 8), (120, 90, 60)).save(os.path.join(decor, "mur.png"))
    minis = tmp_path / "miniatures"
    (minis / "monstres").mkdir(parents=True)
    Image.new("RGB", (256, 256), (200, 40, 40)).save(minis / "monstres" / "loup.png")   # rangée comme le modèle
    Image.new("RGB", (256, 256), (40, 200, 40)).save(minis / "decors_kit_mur.png")       # chemin écrit avec des « _ »
    Image.new("RGB", (256, 256), (40, 40, 200)).save(minis / "souche.png")               # nom seul
    avant = _empreintes(jeu)
    a = atelier_neuf()
    a.demarrer()
    e = a.appel("PUT", "/api/galerie/dossiers", {"dossiers": [jeu]})
    assert e["modeles"] == 3 and e["avec_vignette"] == 0 and e["miniatures"] == []
    vus = {x["cle"]: x for x in a.appel("GET", f"/api/galerie?projet={PROJET}&type=jeu")}
    mur = vus["jeu:0/decors/kit/mur.gltf"]
    assert mur["glb"] == "/externe/0/decors/kit/mur.gltf" and mur["vignette"] == "" and mur["lecture_seule"]
    # Le .gltf et ce qu'il va chercher à côté de lui sont servis ; rien d'autre ne sort pour autant.
    assert json.loads(a.appel("GET", mur["glb"], brut=True))["buffers"][0]["uri"] == "mur.bin"
    assert len(a.appel("GET", "/externe/0/decors/kit/mur.bin", brut=True)) == 36
    assert a.appel("GET", "/externe/0/decors/kit/mur.png", brut=True)[:4] == b"\x89PNG"
    for adresse in ("/externe/0/monstres/notes.txt", "/externe/0/.git/cache.glb", "/externe/0/../../config.json"):
        with pytest.raises(Refus) as x:
            a.appel("GET", adresse, brut=True)
        assert x.value.code == 404, adresse

    # Les vignettes : un dossier réglé à part, sans toucher aux dossiers du jeu déjà en place.
    e = a.appel("PUT", "/api/galerie/dossiers", {"miniatures": [str(minis)]})
    assert [d["chemin"] for d in e["dossiers"]] == [jeu] and e["avec_vignette"] == 3
    vus = {x["cle"]: x for x in a.appel("GET", f"/api/galerie?projet={PROJET}&type=jeu")}
    for cle in ("jeu:0/monstres/loup.glb", "jeu:0/decors/kit/mur.gltf", "jeu:0/decors/nature/souche.glb"):
        assert vus[cle]["vignette"].startswith("/galerie/vignette?f="), cle
        assert a.appel("GET", vus[cle]["vignette"], brut=True)[:3] == b"\xff\xd8\xff", f"{cle} : la vignette est servie"
    # La vignette ne sert que des images de ces dossiers.
    from urllib.parse import quote
    with pytest.raises(Refus):
        a.appel("GET", "/galerie/vignette?f=" + quote(os.path.join(jeu, "monstres", "notes.txt")), brut=True)
    code, r, err = a.cli("dossiers-jeu", "--miniatures", str(minis))
    assert code == 0 and r["avec_vignette"] == 3, err
    with pytest.raises(Refus) as x:
        a.appel("PUT", "/api/galerie/dossiers", {"miniatures": [str(tmp_path / "absent")]})
    assert x.value.code == 400 and "introuvable" in x.value.detail
    assert _empreintes(jeu) == avant and _empreintes(str(minis)), "rien n'est écrit dans les dossiers du jeu"


def test_la_fiche_d_un_modele_du_jeu_dit_ses_triangles_ses_textures_et_son_origine(atelier_neuf, tmp_path):
    """Essai du PC (04/12) : la fiche d'un modèle du jeu ne disait ni son origine, ni ses triangles, ni ses textures.
    Elle est lue dans le fichier lui-même et dans le SOURCES.txt de son dossier, sans rien écrire."""
    import json
    from PIL import Image
    from noyau import glb_outils
    jeu = _jeu(tmp_path)
    with open(os.path.join(jeu, "monstres", "SOURCES.txt"), "w", encoding="utf-8") as f:
        f.write("ours.glb : autre modèle\nloup.glb : Atelier IA, 02/12, CC0\n")
    decor = os.path.join(jeu, "decors", "kit")
    os.makedirs(decor)
    with open(os.path.join(decor, "mur.gltf"), "w", encoding="utf-8") as f:
        json.dump({"asset": {"version": "2.0"}, "images": [{"uri": "mur.png"}], "materials": [{}],
                   "accessors": [{"count": 12}, {"count": 30}],
                   "meshes": [{"primitives": [{"attributes": {"POSITION": 0}, "indices": 1}]}], "padding": "x" * 1200}, f)
    Image.new("RGB", (16, 8), (120, 90, 60)).save(os.path.join(decor, "mur.png"))
    os.makedirs(os.path.join(jeu, "meshy", "loutre"))
    _modele(os.path.join(jeu, "meshy", "loutre", "loutre.glb"), socle=False, squelette=False)
    avant = _empreintes(jeu)
    a = atelier_neuf()
    a.demarrer()
    a.appel("PUT", "/api/galerie/dossiers", {"dossiers": [jeu]})
    g, _ = glb_outils.lire(os.path.join(jeu, "monstres", "loup.glb"))
    attendu = sum(g["accessors"][p.get("indices", p["attributes"]["POSITION"])]["count"] // 3
                  for m in g["meshes"] for p in m["primitives"])
    r = a.appel("GET", "/api/galerie/modele_jeu?cle=jeu:0/monstres/loup.glb")
    assert r["triangles"] == attendu > 0 and r["os"] > 0 and r["lecture_seule"]
    assert r["origine"]["ligne"] == "loup.glb : Atelier IA, 02/12, CC0"
    mur = a.appel("GET", "/api/galerie/modele_jeu?cle=jeu:0/decors/kit/mur.gltf")
    assert mur["triangles"] == 10 and mur["materiaux"] == 1 and mur["origine"] is None
    assert mur["textures"] == [{"nom": "mur.png", "largeur": 16, "hauteur": 8}]
    code, cli, err = a.cli("modele-jeu", "jeu:0/monstres/loup.glb")
    assert code == 0 and cli["triangles"] == attendu, err
    # Sans SOURCES.txt, le dossier « meshy » dit l'origine (le dossier du jeu n'est jamais modifié pour cela).
    meshy = a.appel("GET", "/api/galerie/modele_jeu?cle=jeu:0/meshy/loutre/loutre.glb")["origine"]
    assert meshy["deduite"] and meshy["ligne"].startswith("Meshy") and "licence privée" in meshy["ligne"]
    for cle in ("jeu:0/monstres/notes.txt", "jeu:0/../../config.json", "3d:loup", "jeu:9/x.glb"):
        with pytest.raises(Refus) as x:
            a.appel("GET", "/api/galerie/modele_jeu?cle=" + cle)
        assert x.value.code == 400, cle
    assert _empreintes(jeu) == avant, "rien n'est écrit dans les dossiers du jeu"
