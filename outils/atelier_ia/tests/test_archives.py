"""Rangement des modèles 3D déjà faits (SUIVI P-130), en simulation.

Demande de jonathan (01/12) : ranger les modèles 3D déjà faits pour les refaire avec la nouvelle chaîne. La commande
`atelier.py archiver-3d <inventaire.csv>` ne retire un modèle que si sa copie est là et a la bonne empreinte ; le
sujet garde tout le reste (image, prompts, sons, avis), la Galerie le montre « 3D archivée, à refaire », et il se
refait depuis son image de référence. Tout se remet en place avec --remettre."""
import csv
import glob
import hashlib
import json
import os
import shutil

import pytest

from conftest import Refus

PAGE = {"origine": "page"}
BELIER = {"nature": "animal", "mouvement": "quadrupede", "taille": "moyen", "description": "un bélier des cendres"}
BRIQUES_3D = ("3d", "parties", "squelette", "finition")


def octets(chemin):
    with open(chemin, "rb") as f:
        return f.read()


def sha(chemin):
    return hashlib.sha256(octets(chemin)).hexdigest()


def modeles(s):
    """Tous les .glb des dossiers de l'Atelier d'essai (projets et nuit), comme l'inventaire du PC les recense."""
    return sorted(f for racine in ("projets", "nuit_3d")
                  for f in glob.glob(os.path.join(s.dossier, racine, "**", "*.glb"), recursive=True))


def inventorier(s, fichiers=None, **changer):
    """Étape A, comme la session du PC l'a faite : copie de chaque .glb dans archives\\modeles_3d_<date>\\ et
    inventaire.csv (UTF-8 avec BOM, « ; », fins de ligne CRLF, chemin de la copie relatif au dossier de l'Atelier).
    `changer` : {nom de fichier: {colonne: valeur}} pour fabriquer les cas de refus. Rend (inventaire, lignes)."""
    archive = os.path.join(s.dossier, "archives", "modeles_3d_essai")
    lignes = []
    for f in fichiers if fichiers is not None else modeles(s):
        rel = os.path.relpath(f, s.dossier)
        copie = os.path.join(archive, rel)
        os.makedirs(os.path.dirname(copie), exist_ok=True)
        shutil.copy(f, copie)
        ligne = {"chemin_origine": f, "chemin_archive": os.path.join("archives", "modeles_3d_essai", rel),
                 "taille_octets": os.path.getsize(f), "sha256": sha(f), "copie_verifiee": "oui",
                 "a_garder_en_place": "non", "cle_galerie": "", "sujet": "", "projet": "pacte_de_cendre"}
        ligne.update(changer.get(os.path.basename(f), {}))
        lignes.append(ligne)
    inventaire = os.path.join(archive, "inventaire.csv")
    with open(inventaire, "w", encoding="utf-8-sig", newline="") as f:
        e = csv.DictWriter(f, list(lignes[0]), delimiter=";", lineterminator="\r\n")
        e.writeheader()
        e.writerows(lignes)
    return inventaire, lignes


def sujet_de(t):
    with open(t["resultat"]["resultat"], encoding="utf-8") as f:
        return json.load(f)


def element(s, cle):
    # « archives=tout » : depuis P-143, un modèle rangé sort de la Galerie par défaut (il n'est plus que dans le
    # filtre « archives ») ; ce test regarde l'élément où qu'il soit.
    return next((e for e in s.appel("GET", "/api/galerie?archives=tout") if e["cle"] == cle), None)


def dans_la_galerie(s, cle):
    """Visible dans la Galerie par défaut (hors archives)."""
    return any(e["cle"] == cle for e in s.appel("GET", "/api/galerie"))


@pytest.fixture
def range_(atelier_neuf):
    """Un Atelier à lui (ranger retire des fichiers : pas dans l'Atelier partagé), avec un sujet complet jugé « à
    refaire » et un modèle simple."""
    s = atelier_neuf().demarrer()
    t = s.reussir("tout_en_un", **PAGE, criteres=BELIER, plan={"etapes": [
        "prompt", "image", "3d", "parties", "squelette", "finition", "sons", "icone", "carte"]})
    simple = s.reussir("modele3d", **PAGE, params={"description": "un rocher", "finition": False})
    s.appel("POST", "/api/validation", {"cle": t["resultat"]["cle"], "statut": "a_refaire", "note": "dos à revoir",
                                        "auteur": "Claude"})
    return s, t, simple


def test_ranger_garde_tout_sauf_le_modele_et_le_sujet_se_refait(range_):
    s, t, simple = range_
    cle, avant = t["resultat"]["cle"], sujet_de(t)
    ident, dossier = avant["ident"], t["resultat"]["dossier"]
    inventaire, lignes = inventorier(s)
    assert len(lignes) >= 5 and all(os.path.exists(x["chemin_origine"]) for x in lignes)
    # --essai : le bilan dit ce qui serait fait, rien n'est touché.
    code, bilan, err = s.cli("archiver-3d", inventaire, "--essai")
    assert code == 0 and bilan["essai"] and bilan["retires"] == len(lignes) and bilan["refus"] == [], err
    assert all(os.path.exists(x["chemin_origine"]) for x in lignes) and not element(s, cle)["archive"]
    # Pour de bon.
    code, bilan, err = s.cli("archiver-3d", inventaire)
    assert code == 0 and bilan["retires"] == len(lignes) and bilan["refus"] == [] and bilan["octets"] > 0, err
    assert bilan["sujets"] == 1 and bilan["galerie"] == 2
    assert modeles(s) == [], "plus aucun .glb dans les dossiers de l'Atelier"
    # Le sujet garde tout le reste : image, prompt, graine, sons, icône, fiche, avis.
    apres = sujet_de(t)
    for brique in ("prompt", "image", "sons", "icone", "carte"):
        assert apres["etapes"][brique] == avant["etapes"][brique], brique
    assert apres["plan"] == avant["plan"] and os.path.exists(apres["etapes"]["image"]["reference"])
    assert all(os.path.exists(x["fichier"]) for x in apres["etapes"]["sons"]["sons"])
    for brique in BRIQUES_3D:
        b = apres["etapes"][brique]
        assert b["perime"].startswith("3D archivée") and os.path.isfile(b["archivee"]["copie"]), brique
        assert sha(b["archivee"]["copie"]) == next(x["sha256"] for x in lignes if x["chemin_origine"] == b["glb"])
    # La Galerie le montre toujours, avec son image et son avis, sans modèle : « 3D archivée, à refaire ».
    e = element(s, cle)
    assert e["glb"] == "" and e["archive"]["date"] and e["extra"].endswith("reference.png") and not e["anime"]
    assert e["statut"] == "à refaire" and e["note"] == "dos à revoir" and e["audio"] and e["prompt"]
    assert element(s, simple["resultat"]["cle"])["archive"], "le modèle simple aussi est gardé"
    # P-143 : un modèle rangé sort de la Galerie par défaut ; il reste dans le filtre « archives ».
    assert e["rangee"] and not dans_la_galerie(s, cle) and not dans_la_galerie(s, simple["resultat"]["cle"])
    assert "3D archivée" in s.page("/galerie?projet=pacte_de_cendre")
    page = s.page(f"/tout_en_un/{ident}?projet=pacte_de_cendre")
    assert '"archive": {"date"' in page.replace('"archive":{', '"archive": {') and "3D archivée, à refaire" in page
    # Le dos d'un modèle rangé ne se repeint pas : il n'y a plus de modèle.
    refus = s.demander("tout_en_un", **PAGE, reprendre=ident, etapes=["3d"], dos_seul=True, dos="toujours")
    assert refus["etat"] == "échec" and "pas de modèle 3D dont repeindre le dos" in refus["message"], refus
    # Relancer la commande ne change rien (tout est déjà retiré).
    code, bilan, _ = s.cli("archiver-3d", inventaire)
    assert code == 0 and bilan["retires"] == 0 and bilan["compte"] == {"déjà retiré": len(lignes)}
    # Rien ne se bâtit sur un modèle rangé : demander le squelette refait d'abord la 3D, qui repart de l'image de
    # référence (jonathan, 02/12 : les briques d'avant qui manquent sont ajoutées, voir etapes_de_reprise). Le sujet
    # retrouve un modèle, la marque disparaît.
    t2 = s.reussir("tout_en_un", **PAGE, reprendre=ident, etapes=["squelette"])
    assert t2["message"].startswith("4 étape(s) : Modèle 3D texturé, Parties"), t2["message"]
    refait = sujet_de(t2)
    assert all("archivee" not in refait["etapes"][b] and not refait["etapes"][b].get("perime") for b in BRIQUES_3D)
    assert os.path.isfile(t2["resultat"]["glb"]) and os.path.dirname(t2["resultat"]["glb"]) == dossier
    e = element(s, cle)
    assert e["glb"] and not e["archive"] and e["anime"] and e["statut"] == "à refaire"
    assert not e["rangee"] and dans_la_galerie(s, cle), "refait : il revient tout seul dans la Galerie"
    # L'ancienne version rangée ne se remet pas à la place de la nouvelle (son modèle n'est plus là).
    assert refait["versions"]["3d"][0]["archivee"]
    with pytest.raises(Refus) as r:
        s.appel("POST", f"/tout_en_un/{ident}/version", {"projet": "pacte_de_cendre", "etape": "3d", "n": 1})
    assert "rangée aux archives" in str(r.value.detail)


def test_un_modele_sans_copie_sure_n_est_jamais_retire(range_, tmp_path):
    s, t, simple = range_
    et = sujet_de(t)["etapes"]
    ailleurs = str(tmp_path / "ailleurs.glb")
    shutil.copy(et["3d"]["glb"], ailleurs)
    squelette = os.path.join(s.dossier, "rig", "fox_copie.glb")
    os.makedirs(os.path.dirname(squelette), exist_ok=True)
    shutil.copy(et["3d"]["glb"], squelette)
    noms = {b: os.path.basename(et[b]["glb"]) for b in BRIQUES_3D}
    assert len(set(noms.values())) == 4
    inventaire, lignes = inventorier(s, modeles(s) + [ailleurs, squelette], **{
        noms["parties"]: {"a_garder_en_place": "oui"}, noms["finition"]: {"copie_verifiee": "non"}})
    copie = {os.path.basename(x["chemin_origine"]): os.path.join(s.dossier, x["chemin_archive"]) for x in lignes
             if os.path.dirname(x["chemin_origine"]) == os.path.dirname(et["3d"]["glb"])}
    os.remove(copie[noms["3d"]])                                  # copie absente
    with open(et["squelette"]["glb"], "ab") as f:                  # modèle changé depuis la copie
        f.write(b" ")
    # Le modèle simple, tel que la Galerie le montre (la copie rangée dans les modèles de la Galerie).
    galerie = next(x for x in lignes if os.path.basename(x["chemin_origine"]) == simple["resultat"]["cle"][3:] + ".glb")
    with open(os.path.join(s.dossier, galerie["chemin_archive"]), "ab") as f:  # copie abîmée
        f.write(b" ")
    code, bilan, _ = s.cli("archiver-3d", inventaire)
    assert code == 1, "des refus : la commande le dit par son code de retour"
    raisons = {r["fichier"]: r["raison"] for r in bilan["refus"]}
    assert raisons == {et["3d"]["glb"]: "copie absente", et["squelette"]["glb"]: "modifié depuis la copie",
                       et["finition"]["glb"]: "copie non vérifiée", galerie["chemin_origine"]: "copie différente",
                       ailleurs: "hors de l'Atelier", squelette: "hors de l'Atelier"}
    assert bilan["compte"]["gardé en place"] == 1 and et["parties"]["glb"] not in raisons
    for f in list(raisons) + [et["parties"]["glb"]]:
        assert os.path.exists(f), f"refusé ou gardé, donc toujours là : {f}"
    assert bilan["retires"] == len(lignes) - 7 and bilan["retires"] > 0
    apres = sujet_de(t)["etapes"]
    assert not any("archivee" in apres[b] for b in BRIQUES_3D), "les briques dont le modèle est resté ne sont pas marquées"
    e = element(s, simple["resultat"]["cle"])
    assert e["glb"] and not e["archive"], "son modèle de Galerie est resté : rien à signaler"
    # Un tableau qui n'est pas un inventaire : rien n'est lu de travers, rien n'est retiré.
    faux = str(tmp_path / "faux.csv")
    with open(faux, "w", encoding="utf-8") as f:
        f.write("chemin_origine,chemin_archive\n" + et["3d"]["glb"] + ",x\n")
    code, sortie, err = s.cli("archiver-3d", faux)
    assert code == 1 and "colonne(s) absente(s)" in err + str(sortie) and os.path.exists(et["3d"]["glb"])
    code, sortie, err = s.cli("archiver-3d", str(tmp_path / "absent.csv"))
    assert code == 1 and "inventaire introuvable" in err + str(sortie)


def test_remettre_les_modeles_en_place(range_):
    s, t, simple = range_
    cle = t["resultat"]["cle"]
    avant = {f: sha(f) for f in modeles(s)}
    sujet_avant = sujet_de(t)
    inventaire, lignes = inventorier(s)
    assert s.cli("archiver-3d", inventaire)[0] == 0 and modeles(s) == []
    code, bilan, err = s.cli("archiver-3d", inventaire, "--remettre")
    assert code == 0 and bilan["remis"] == len(lignes) and bilan["refus"] == [], err
    assert {f: sha(f) for f in modeles(s)} == avant, "chaque modèle est revenu à sa place, à l'identique"
    assert sujet_de(t)["etapes"] == sujet_avant["etapes"], "plus de marque « archivée » ni « périmée »"
    e = element(s, cle)
    assert e["glb"] and not e["archive"] and e["anime"]
    assert not element(s, simple["resultat"]["cle"])["archive"]


def test_ce_que_la_file_lit_n_est_pas_retire(monkeypatch, tmp_path):
    """Une demande en cours ou en attente lit un modèle (ou travaille un sujet) : il reste en place."""
    from noyau import archives
    from noyau.config import C
    racine = os.path.join(C["projets"], "essai_archives")
    monkeypatch.setattr(archives.projets, "lister", lambda: [])
    monkeypatch.setattr(archives.projets, "charger", lambda ident=None: {"resultats": os.path.join(racine, "resultats")})
    fichiers = {n: os.path.join(racine, "resultats", *n.split("/")) for n in
                ("modeles/attendu.glb", "tout_en_un/tout_1/modele.glb", "modeles/fini.glb", "modeles/libre.glb")}
    lignes = []
    try:
        for n, f in fichiers.items():
            os.makedirs(os.path.dirname(f), exist_ok=True)
            with open(f, "wb") as fic:
                fic.write(n.encode())
            copie = str(tmp_path / n.replace("/", "_"))
            shutil.copy(f, copie)
            lignes.append({"chemin_origine": f, "chemin_archive": copie, "sha256": sha(f), "copie_verifiee": "oui",
                           "a_garder_en_place": "non"})
        inventaire = str(tmp_path / "inventaire.csv")
        with open(inventaire, "w", encoding="utf-8-sig", newline="") as f:
            e = csv.DictWriter(f, list(lignes[0]), delimiter=";")
            e.writeheader()
            e.writerows(lignes)
        monkeypatch.setattr(archives.file, "etat_file", lambda *a, **k: [
            {"etat": "en attente", "projet": "x", "params": {"glb": fichiers["modeles/attendu.glb"]}},
            {"etat": "en cours", "projet": "x", "params": {"reprendre": "tout_1", "etapes": ["finition"]}},
            {"etat": "fini", "projet": "x", "params": {"glb": fichiers["modeles/fini.glb"]}}])
        bilan = archives.archiver_3d(inventaire)
        assert {r["fichier"]: r["raison"] for r in bilan["refus"]} == {
            fichiers["modeles/attendu.glb"]: "dans la file", fichiers["tout_en_un/tout_1/modele.glb"]: "dans la file"}
        assert bilan["retires"] == 2 and not os.path.exists(fichiers["modeles/fini.glb"])
        assert os.path.exists(fichiers["modeles/attendu.glb"]) and os.path.exists(fichiers["tout_en_un/tout_1/modele.glb"])
    finally:
        shutil.rmtree(racine, ignore_errors=True)


def test_lisible_liste_les_chemins(range_):
    """P-131 (vu sur le PC en V34) : le bilan d'`archiver-3d` donnait le nombre de fichiers retirés, pas lesquels.
    Avec --lisible, il liste leurs chemins (avec --essai aussi, pour savoir avant) ; sans, la sortie reste courte ;
    la trace écrite à côté des archives a toujours la liste."""
    s, t, simple = range_
    inventaire, lignes = inventorier(s)
    attendus = sorted(x["chemin_origine"] for x in lignes)
    code, bilan, err = s.cli("archiver-3d", inventaire, "--essai", "--lisible")
    assert code == 0 and bilan["essai"] and bilan["fichiers"] == attendus, err
    code, bilan, err = s.cli("archiver-3d", inventaire)
    assert code == 0 and bilan["retires"] == len(lignes) and "fichiers" not in bilan, err
    with open(bilan["trace"], encoding="utf-8") as f:
        assert json.load(f)["fichiers"] == attendus
    code, bilan, err = s.cli("archiver-3d", inventaire, "--remettre", "--lisible")
    assert code == 0 and bilan["remis"] == len(lignes) and bilan["fichiers"] == attendus, err
