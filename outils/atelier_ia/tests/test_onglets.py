"""Chaque onglet de l'Atelier joué de bout en bout (critère du cahier des charges) : la demande part par l'API comme
depuis la page, passe par la file, et le test ouvre LE RÉSULTAT LUI-MÊME (l'image, le .glb, le .wav, la page) au
lieu de se contenter d'un « fini »."""
import json
import os
import wave
from urllib.parse import quote

from PIL import Image

from noyau import controle, simulation

PAGE = {"origine": "page"}


def galerie(atelier, projet="pacte_de_cendre", **filtres):
    q = "&".join(f"{k}={quote(str(v))}" for k, v in dict(filtres, projet=projet).items())
    return atelier.appel("GET", "/api/galerie?" + q)


# ------------------------------------------------------------------ onglet Image
def test_onglet_image(atelier):
    t = atelier.reussir("image", **PAGE, params={"description": "un renard roux assis", "format": "paysage", "nombre": 2,
                                                 "graine": 100})
    images = t["resultat"]["images"]
    assert len(images) == 2 and len(set(images)) == 2
    for k, f in enumerate(images):
        with Image.open(f) as im:
            assert im.size == (1344, 768), "le format « paysage » donne bien 1344 × 768"
            assert "un renard roux assis" in im.text["Prompt"], "le prompt est écrit dans le fichier PNG"
            assert im.text["Graine"] == str(100 + k), "les images d'une même demande ont des graines qui se suivent"
        with open(f[:-4] + ".json", encoding="utf-8") as fic:
            assert json.load(fic)["Projet"] == "pacte_de_cendre"
        assert os.path.exists(os.path.join(atelier.dossier, "Mes images IA", os.path.basename(f))), \
            "les images du jeu vont aussi dans « Mes images IA »"
    cles = {e["cle"] for e in galerie(atelier, type="image")}
    assert {"image:" + os.path.basename(f) for f in images} <= cles, "les images sont dans la Galerie du projet"
    assert t["cle_galerie"] == "image:" + os.path.basename(images[0])


# ------------------------------------------------------------------ onglet Texture de sol
def test_onglet_texture_de_sol(atelier):
    t = atelier.reussir("sol", **PAGE, params={"description": "mousse et racines", "palette": "", "froid": True})
    r = t["resultat"]
    for cle, taille in (("texture", (1024, 1024)), ("normale", (1024, 1024)), ("apercu_3x3", (1023, 1023))):
        with Image.open(r[cle]) as im:
            assert im.size == taille, cle
    with Image.open(r["texture"]) as im:
        px = im.convert("RGB").load()
        # Répétable : le bord droit continue le bord gauche (même test en haut et en bas).
        ecart = max(abs(px[0, y][c] - px[1023, y][c]) for y in range(0, 1024, 16) for c in range(3))
        assert ecart < 40, f"la texture se répète sans couture visible (écart de bord : {ecart})"
    assert "cooler" in r["prompt"] and "mousse et racines" in r["prompt"], "le prompt reprend la description et le ton froid"
    assert any(e["cle"] == t["cle_galerie"] for e in galerie(atelier, type="sol"))


# ------------------------------------------------------------------ onglet Modèle 3D
def test_onglet_modele_3d_avec_squelette(atelier):
    t = atelier.reussir("modele3d", **PAGE, params={"description": "un loup gris", "squelette": "wolf", "hauteur": 1.1,
                                                    "categorie": "creature"})
    r = t["resultat"]
    m = controle.modele(r["glb"], anime=True)
    assert m["ok"] and m["mesures"]["triangles"] >= 12 and m["mesures"]["os"] >= 1 and m["mesures"]["animations"] >= 1
    assert r["glb"].endswith("_jeu.glb"), "la finition jeu est faite par défaut"
    with Image.open(r["reference"]) as im:
        assert im.size == (1024, 1024)
    with Image.open(r["miniature"]) as im:
        assert im.size == (640, 640), "planche de 4 vues"
    assert os.path.exists(r["galerie"]), "le modèle final est copié dans la galerie du projet"
    e = next(e for e in galerie(atelier, type="atelier") if e["cle"] == r["cle"])
    assert e["anime"] and e["glb"].startswith("/nuit/") and e["reference"]
    assert atelier.appel("GET", e["glb"], brut=True)[:4] == b"glTF", "la Galerie sert le vrai fichier"
    etapes = atelier.appel("GET", f"/api/demandes/{t['id']}/journal")["texte"]
    for nom in ("image de référence", "forme 3D et texture", "squelette", "finition jeu", "miniatures et Galerie"):
        assert f"étape : {nom}" in etapes, f"le journal de la demande note l'étape « {nom} »"


def test_onglet_modele_3d_depuis_une_image(atelier, tmp_path):
    ref = str(tmp_path / "depot.png")
    simulation.image("dessin fait à la main", 640, 480, 1).save(ref)
    t = atelier.reussir("modele3d", **PAGE, params={"image": ref, "squelette": "", "finition": False})
    assert controle.modele(t["resultat"]["glb"])["mesures"]["os"] == 0, "sans squelette demandé : modèle statique"
    with Image.open(t["resultat"]["reference"]) as im:
        assert im.size == (640, 480), "l'image déposée sert de référence telle quelle"


# ------------------------------------------------------------------ onglet Squelette
def test_onglet_squelette(atelier):
    statique = atelier.reussir("modele3d", **PAGE, params={"description": "un renard", "finition": False})
    t = atelier.reussir("squelette", **PAGE, params={"glb": statique["resultat"]["glb"], "squelette": "fox"})
    m = controle.modele(t["resultat"]["glb"], anime=True)
    assert m["ok"] and m["mesures"]["os"] >= 1 and m["mesures"]["animations"] >= 1
    assert os.path.exists(t["resultat"]["miniature"])


# ------------------------------------------------------------------ onglets Musique et Bruitage
def test_onglet_musique(atelier):
    t = atelier.reussir("musique", **PAGE, params={"description": "exploration calme", "ambiance": "mystérieux",
                                                   "duree": 12, "bouclable": True})
    r = t["resultat"]
    with wave.open(r["son"], "rb") as w:
        assert abs(w.getnframes() / w.getframerate() - 12) < 0.1
    assert "mystérieux" in r["prompt"] and "instrumental" in r["prompt"]
    assert os.path.exists(r["galerie"]) and t["cle_galerie"] == "audio:" + os.path.basename(r["galerie"])
    assert any(e["cle"] == t["cle_galerie"] for e in galerie(atelier, type="audio"))
    with open(os.path.join(atelier.nuit, "audio", "ecoute.html"), encoding="utf-8") as f:
        assert os.path.basename(r["galerie"]) in f.read(), "le son est dans la page d'écoute du projet"


def test_onglet_bruitage(atelier):
    t = atelier.reussir("bruitage", **PAGE, params={"description": "un cri de renard", "duree": 1.5})
    with wave.open(t["resultat"]["son"], "rb") as w:
        assert abs(w.getnframes() / w.getframerate() - 1.5) < 0.05 and w.getsampwidth() == 2
    assert controle.son(t["resultat"]["son"], 1.5)["mesures"]["crete"] > 0.3, "le son n'est pas un silence"


# ------------------------------------------------------------------ onglet Tout-en-un
def test_onglet_tout_en_un(atelier):
    criteres = {"nature": "animal", "mouvement": "quadrupede", "taille": "grand", "element": "feu", "etage": "4",
                "description": "un cerf aux bois de braise"}
    plan = atelier.appel("POST", "/api/tout_en_un/plan", {"criteres": criteres})
    assert plan["squelette"] == "stag" and "squelette" in plan["etapes"] and len(plan["sons"]) == 2
    t = atelier.reussir("tout_en_un", **PAGE, criteres=criteres)
    r = t["resultat"]
    with open(r["resultat"], encoding="utf-8") as f:
        sujet = json.load(f)
    assert sujet["fini"] and list(sujet["etapes"]) == plan["etapes"], "toutes les étapes du plan, dans l'ordre"
    et = sujet["etapes"]
    assert "un cerf aux bois de braise" in et["prompt"]["prompt"] and "fire" in et["prompt"]["prompt"]
    with Image.open(et["image"]["reference"]) as im:
        assert im.size == (1024, 1024)
    assert controle.modele(et["squelette"]["glb"], anime=True)["ok"]
    assert et["finition"]["glb"] == r["glb"] and et["finition"]["rapport"]["badge"] == "vert"
    assert [s["nom"] for s in et["sons"]["sons"]] == ["cri", "cri_attaque"]
    for s in et["sons"]["sons"]:
        assert controle.son(s["fichier"])["ok"]
    with Image.open(et["icone"]["icone"]) as im:
        assert im.size == (256, 256)
    assert et["carte"]["nom"] == "Cerf" and "étage 4" in et["carte"]["texte"]
    # Le sujet est UN élément de la Galerie, avec sa page de résultat réuni.
    e = next(e for e in galerie(atelier, type="tout-en-un") if e["cle"] == r["cle"])
    assert e["titre"] == "Cerf" and e["anime"] and e["audio"] and e["icone"] and str(e["etage"]) == "4"
    page = atelier.page(r["page"])
    assert "un cerf aux bois de braise" in page and "/*DONNEES*/null" not in page
    assert "MODE SIMULATION" in page, "le bandeau empêche de confondre un faux résultat avec un vrai"

    # « Refaire seulement cette étape » : les sons sont refaits, l'ancienne version est gardée, le reste ne bouge pas.
    ident = sujet["ident"]
    image_avant = os.path.getmtime(et["image"]["reference"])
    t2 = atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["sons"], suite=False)
    with open(t2["resultat"]["resultat"], encoding="utf-8") as f:
        apres = json.load(f)
    assert len(apres["versions"]["sons"]) == 1, "la version précédente des sons est archivée"
    assert all(os.path.exists(s["fichier"]) for s in apres["versions"]["sons"][0]["sons"])
    assert os.path.getmtime(apres["etapes"]["image"]["reference"]) == image_avant, "l'image n'a pas été refaite"
    assert "1 étape(s) : Sons" in t2["message"]

    # Un sujet validé dont on refait une brique n'est plus celui que jonathan a validé : il repasse « à juger ».
    atelier.clic("/galerie/valider", {"projet": "pacte_de_cendre", "cle": r["cle"], "statut": "validé"})
    atelier.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["icone"], suite=False, params={"graine": 31})
    avis = atelier.appel("GET", "/api/validation")[r["cle"]]
    assert avis["statut"] == "à juger" and avis["auteur"] == "Atelier" and "Icône" in avis["note"], avis
    assert [h["statut"] for h in avis["historique"]] == ["validé", "à juger"], "l'ancien avis reste dans l'historique"
    with open(t2["resultat"]["resultat"], encoding="utf-8") as f:
        graines = json.load(f)
    assert graines["etapes"]["icone"]["graine"] == 31, "la graine demandée sert à l'icône et elle est notée"
    g = [s["graine"] for s in graines["etapes"]["sons"]["sons"]]
    assert g == [t2["params"]["graine"], t2["params"]["graine"] + 1], "chaque son a sa graine (celle de la demande), notée"

    # La fiche se corrige depuis la page ; la Galerie suit.
    atelier.appel("POST", f"/tout_en_un/{ident}/carte", {"projet": "pacte_de_cendre", "nom": "Cerf de braise", "texte": "…"})
    assert next(e for e in galerie(atelier, texte="braise") if e["cle"] == r["cle"])["titre"] == "Cerf de braise"


def test_tout_en_un_objet_sans_squelette(atelier):
    t = atelier.reussir("tout_en_un", **PAGE, criteres={"nature": "objet", "mouvement": "immobile", "taille": "petit",
                                                        "description": "un coffre en bois cerclé de fer"})
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        et = json.load(f)["etapes"]
    assert "squelette" not in et and [s["nom"] for s in et["sons"]["sons"]] == ["bruitage"]
    assert controle.modele(t["resultat"]["glb"])["mesures"]["os"] == 0


# ------------------------------------------------------------------ Comparer plusieurs modèles
def test_comparaison_de_modeles(atelier):
    r = atelier.demander("image", attendre=False, **PAGE, comparer=["qwen_precis", "zimage"],
                         params={"description": "une lanterne", "graine": 5})
    ts = [atelier.attendre(i) for i in r["ids"]]
    assert [t["modele"] for t in ts] == ["qwen_precis", "zimage"] and all(t["etat"] == "fini" for t in ts)
    cote = atelier.appel("GET", f"/api/comparaisons/{r['comparaison']}")
    assert [t["nom_modele"] for t in cote] == ["Qwen-Image Lightning (précis)", "Z-Image-Turbo (rapide)"]
    page = atelier.page(r["page"])
    assert page.count("Garder celui-ci") == 2 and "une lanterne" in page
    atelier.clic(f"/api/comparaisons/{r['comparaison']}/garder", {"id": ts[1]["id"]})
    v = atelier.appel("GET", "/api/validation?projet=pacte_de_cendre")
    assert v[ts[1]["cle_galerie"]]["statut"] == "validé" and v[ts[0]["cle_galerie"]]["statut"] == "rejeté"


# ------------------------------------------------------------------ Galerie : valider, rejeter, à refaire, relancer
def test_galerie_validation_et_historique(atelier):
    t = atelier.reussir("image", **PAGE, params={"description": "un bouclier rond"})
    cle = t["cle_galerie"]
    assert next(e for e in galerie(atelier) if e["cle"] == cle)["statut"] == "à juger"
    atelier.clic("/galerie/valider", {"projet": "pacte_de_cendre", "cle": cle, "statut": "à refaire",
                                               "note": "trop sombre"})
    assert [e["cle"] for e in galerie(atelier, statut="a_refaire") if e["cle"] == cle] == [cle]
    atelier.clic("/api/validation", {"cle": cle, "statut": "valide", "note": "bien"})
    avis = atelier.appel("GET", "/api/validation?statut=valide")[cle]
    assert avis["note"] == "bien" and [h["statut"] for h in avis["historique"]] == ["à refaire", "validé"], \
        "chaque avis s'ajoute à l'historique de l'élément"
    assert {h["auteur"] for h in avis["historique"]} == {"jonathan"}, "un avis donné dans une page est celui de jonathan"
    assert atelier.page("/galerie").startswith("<!doctype html>") or "<html" in atelier.page("/galerie")
    vignette = next(e for e in galerie(atelier) if e["cle"] == cle)["vignette"]
    assert atelier.appel("GET", vignette, brut=True)[:2] == b"\xff\xd8", "la vignette est un vrai JPEG"
    # « Nouvelle version avec un prompt modifié » : une demande de plus, rattachée à l'élément d'origine.
    r = atelier.appel("POST", "/galerie/relancer", {"projet": "pacte_de_cendre", "cle": cle, "prompt": "un bouclier clair"})
    t2 = atelier.attendre(r["id"])
    assert t2["etat"] == "fini" and t2["params"]["version_de"] == cle
    versions = next(e for e in galerie(atelier) if e["cle"] == cle)["versions"]
    assert [v["cle"] for v in versions] == [t2["cle_galerie"]]


# ------------------------------------------------------------------ onglet Prompts
def test_onglet_prompts(atelier):
    avant = atelier.appel("GET", "/api/prompts?projet=essais_libres")
    atelier.appel("PUT", "/api/prompts?projet=essais_libres", {"creature": "{style}, vue de face", "bloc:style": "aquarelle douce"})
    apercu = atelier.appel("POST", "/api/apercu", {"type": "image", "projet": "essais_libres", "categorie": "creature",
                                                   "description": "un hibou"})
    assert apercu["prompt"] == "un hibou, aquarelle douce, vue de face", "les blocs du projet sont assemblés"
    t = atelier.reussir("image", projet="essais_libres", origine="Claude", categorie="creature",
                        params={"description": "un hibou"})
    assert t["resultat"]["prompt"] == apercu["prompt"], "la demande utilise exactement le prompt annoncé par l'aperçu"
    assert atelier.appel("GET", "/api/prompts?projet=pacte_de_cendre").get("creature") != "{style}, vue de face", \
        "les prompts d'un projet ne changent pas ceux d'un autre"
    atelier.appel("PUT", "/api/prompts?projet=essais_libres", {"creature": avant["creature"]})


# ------------------------------------------------------------------ Projets : Essais libres reste à part
def test_projets_isoles(atelier):
    p = atelier.appel("POST", "/api/projets", {"nom": "Démo d'un ami", "description": "essai"})
    assert p["id"] == "demo_d_un_ami"
    t = atelier.reussir("image", **PAGE, projet=p["id"], params={"description": "un phare"})
    f = t["resultat"]["images"][0]
    assert os.path.join("projets", p["id"]) in f, "le résultat est rangé dans le dossier du projet"
    assert not os.path.exists(os.path.join(atelier.dossier, "Mes images IA", os.path.basename(f))), \
        "rien d'un autre projet ne va dans les dossiers du jeu"
    assert t["cle_galerie"] in {e["cle"] for e in galerie(atelier, projet=p["id"])}
    assert t["cle_galerie"] not in {e["cle"] for e in galerie(atelier, projet="pacte_de_cendre")}
    assert t["cle_galerie"] not in {e["cle"] for e in galerie(atelier, projet="essais_libres")}
    atelier.appel("POST", "/api/validation", {"projet": p["id"], "cle": t["cle_galerie"], "statut": "rejete"})
    assert t["cle_galerie"] not in atelier.appel("GET", "/api/validation?projet=pacte_de_cendre")


# ------------------------------------------------------------------ onglet Tableau de bord
def test_tableau_de_bord(atelier):
    atelier.reussir("bruitage", **PAGE, params={"description": "une porte", "duree": 1})
    d = atelier.appel("GET", "/tableau/donnees?projet=pacte_de_cendre")
    types = [s["type"] for s in d["sections"]]
    assert types[:3] == ["file", "validation", "galerie"] and not [s for s in d["sections"] if s.get("erreur")]
    assert d["simulation"] is True and d["recommandes"]["modele3d"] == "spar3d"
    assert any(x["titre"] == "une porte" and x["etat"] == "fini" for x in d["sections"][0]["travaux"])
    documents = next(s for s in d["sections"] if s["type"] == "documents")["documents"]
    assert any(x["titre"] == "CLAUDE.md" for x in documents), "les documents du dépôt du jeu sont listés (lecture seule)"
    assert "Pacte de Cendre" in atelier.page("/document?f=CLAUDE.md")
    assert "MODE SIMULATION" in atelier.page("/tableau")
    assert atelier.appel("GET", "/tableau/donnees?projet=essais_libres")["projet"]["nom"] == "Essais libres"
