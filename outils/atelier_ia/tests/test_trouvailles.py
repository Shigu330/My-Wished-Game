"""Les « trouvailles » : solutions utiles à la génération, chacune avec son interrupteur et ses paramètres
(jonathan, 03/12 : ce qui améliore clairement est allumé d'office, le reste est éteint, et tout se règle).

    python -m pytest outils/atelier_ia/tests/test_trouvailles.py -q"""
import os
import struct

import numpy as np
import pytest

from conftest import Refus

HUMAIN = {"type": "image", "projet": "essais_libres", "categorie": "humain"}


def _boite(x0, x1, y0, y1, z0, z1):
    p = np.array([[x, y, z] for x in (x0, x1) for y in (y0, y1) for z in (z0, z1)], dtype="<f4")
    t = np.array([0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7,
                  3], dtype="<u4")
    return p, t


def _modele(fichier, socle=True, squelette=True):
    """Un petit personnage en 5 boîtes empilées (1,70 m), avec ou sans socle plat sous les pieds, et, comme les
    modèles qui sortent déjà rigués, un squelette, des poids et une animation."""
    boites = [_boite(-0.2, 0.2, 0.03 + i * 0.34, 0.03 + (i + 1) * 0.34, -0.15, 0.15) for i in range(5)]
    if socle:
        boites.append(_boite(-0.4, 0.4, 0.0, 0.03, -0.4, 0.4))
    pos = np.vstack([p for p, _ in boites])
    ind = np.concatenate([t + 8 * i for i, (_, t) in enumerate(boites)]).astype("<u4")
    os_ = np.zeros((len(pos), 4), dtype="<u1")
    poids = np.tile(np.array([1, 0, 0, 0], dtype="<f4"), (len(pos), 1))
    liaison = np.eye(4, dtype="<f4")
    temps = np.array([0.0, 1.0], dtype="<f4")
    pas = np.array([[0, 0, 0], [0, 0.1, 0]], dtype="<f4")
    blocs, vues, acc = bytearray(), [], []

    def ajouter(tab, type_, comp, cible=None):
        blocs.extend(b"\0" * (-len(blocs) % 4))
        v = {"buffer": 0, "byteOffset": len(blocs), "byteLength": tab.nbytes}
        if cible:
            v["target"] = cible
        vues.append(v)
        blocs.extend(tab.tobytes())
        a = {"bufferView": len(vues) - 1, "componentType": comp, "count": len(tab), "type": type_}
        if type_ == "VEC3" and cible:
            a["min"], a["max"] = tab.min(0).tolist(), tab.max(0).tolist()
        acc.append(a)
        return len(acc) - 1
    attributs = {"POSITION": ajouter(pos, "VEC3", 5126, 34962)}
    prim = {"attributes": attributs, "indices": ajouter(ind.reshape(-1, 1), "SCALAR", 5125, 34963)}
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}],
         "nodes": [{"name": "corps", "mesh": 0}], "meshes": [{"primitives": [prim]}]}
    if squelette:
        attributs["JOINTS_0"] = ajouter(os_, "VEC4", 5121, 34962)
        attributs["WEIGHTS_0"] = ajouter(poids, "VEC4", 5126, 34962)
        g["nodes"][0]["skin"] = 0
        g["nodes"].append({"name": "Hips"})
        g["scenes"][0]["nodes"].append(1)
        g["skins"] = [{"joints": [1], "inverseBindMatrices": ajouter(liaison.reshape(1, 16), "MAT4", 5126)}]
        g["animations"] = [{"samplers": [{"input": ajouter(temps.reshape(-1, 1), "SCALAR", 5126),
                                          "output": ajouter(pas, "VEC3", 5126), "interpolation": "LINEAR"}],
                            "channels": [{"sampler": 0, "target": {"node": 1, "path": "translation"}}]}]
    g["bufferViews"], g["accessors"], g["buffers"] = vues, acc, [{"byteLength": len(blocs)}]
    from noyau import glb_outils
    glb_outils.ecrire(fichier, g, blocs)
    return fichier


# ------------------------------------------------------------------ réglages
def test_chaque_trouvaille_a_son_interrupteur_et_ses_parametres(atelier_neuf):
    a = atelier_neuf()
    a.demarrer()
    t = a.appel("GET", "/api/trouvailles")
    assert set(t) == {"refuser_planche", "refuser_arme_cape", "maillage_seul", "retirer_socle"}
    for cle, x in t.items():
        assert x["nom"] and x["effet"] and x["actif"] == x["actif_au_depart"] and not x["modifiee"]
        # Ce qui n'a pas été vérifié sur de vrais résultats part éteint.
        assert x["actif"] == x["verifiee"], cle
    assert t["retirer_socle"]["parametres"] == {"hauteur_max": 0.06, "largeur_min": 0.25, "part_max": 0.2}

    t = a.appel("PUT", "/api/trouvailles", {"retirer_socle": {"actif": True, "parametres": {"hauteur_max": "0.1"}}})
    assert t["retirer_socle"]["actif"] and t["retirer_socle"]["parametres"]["hauteur_max"] == 0.1
    assert t["retirer_socle"]["parametres"]["part_max"] == 0.2 and t["retirer_socle"]["modifiee"]
    # Le réglage tient après un redémarrage (il est écrit dans le dossier des projets, pas dans le dépôt).
    a.tuer()
    a.demarrer()
    assert a.appel("GET", "/api/trouvailles")["retirer_socle"]["parametres"]["hauteur_max"] == 0.1

    # La ligne de commande fait la même chose, et remet comme au départ.
    code, r, err = a.cli("trouvailles", "--regler", "refuser_planche.actif=non,retirer_socle.part_max=0.3")
    assert code == 0 and not r["refuser_planche"]["actif"] and r["retirer_socle"]["parametres"]["part_max"] == 0.3, err
    code, r, err = a.cli("trouvailles", "--remettre", "retirer_socle")
    assert code == 0 and not r["retirer_socle"]["actif"] and not r["retirer_socle"]["modifiee"], err
    assert r["retirer_socle"]["parametres"]["hauteur_max"] == 0.06


@pytest.mark.parametrize("corps, mot", [
    ({"inconnue": {"actif": True}}, "trouvaille inconnue"),
    ({"retirer_socle": {"parametres": {"epaisseur": 1}}}, "paramètre inconnu"),
    ({"retirer_socle": {"parametres": {"hauteur_max": "beaucoup"}}}, "valeur refusée"),
    ({"retirer_socle": {"actif": "peut-être"}}, "oui ou non"),
])
def test_un_reglage_faux_est_refuse_et_rien_n_est_ecrit(atelier, corps, mot):
    avant = atelier.appel("GET", "/api/trouvailles")
    with pytest.raises(Refus) as e:
        atelier.appel("PUT", "/api/trouvailles", corps)
    assert e.value.code == 400 and mot in e.value.detail
    assert atelier.appel("GET", "/api/trouvailles") == avant


# ------------------------------------------------------------------ refus avant d'occuper la carte
def test_une_planche_ou_un_humain_arme_est_refuse_sauf_si_on_force(atelier_neuf):
    a = atelier_neuf()
    a.demarrer()
    planche = dict(HUMAIN, criteres={"description": "une guerrière, planche face, profil et dos"})
    armee = dict(HUMAIN, criteres={"description": "une guerrière avec une épée et une cape rouge"})
    for corps, mot in ((planche, "planche à plusieurs vues"), (armee, "sans arme")):
        with pytest.raises(Refus) as e:
            a.appel("POST", "/api/demandes", corps)
        assert e.value.code == 400 and mot in e.value.detail and "forcer_prompt" in e.value.detail

    # Une créature peut porter ce qu'elle veut ; une épée seule aussi (ce n'est pas un humain).
    r = a.appel("POST", "/api/demandes", {"type": "image", "projet": "essais_libres", "categorie": "creature",
                                          "criteres": {"description": "un gobelin avec une lance"}})
    assert a.attendre(r["id"])["etat"] == "fini"

    # Passer outre, demande par demande : c'est noté dans la demande.
    r = a.appel("POST", "/api/demandes", dict(armee, forcer_prompt=True))
    fini = a.attendre(r["id"])
    assert fini["etat"] == "fini" and fini["params"].get("prompt_force") is True
    code, r, err = a.cli("demande", "image", "--projet", "essais_libres", "--categorie", "humain",
                         "--description", "une guerrière avec une épée")
    assert code != 0 and "sans arme" in (err or str(r))
    code, r, err = a.cli("demande", "image", "--projet", "essais_libres", "--categorie", "humain",
                         "--description", "une guerrière avec une épée", "--forcer-prompt")
    assert code == 0, err

    # Ou éteindre la trouvaille : la demande passe alors sans rien forcer.
    a.appel("PUT", "/api/trouvailles", {"refuser_arme_cape": False})
    r = a.appel("POST", "/api/demandes", armee)
    assert "prompt_force" not in a.attendre(r["id"])["params"]
    with pytest.raises(Refus):  # l'autre trouvaille reste allumée
        a.appel("POST", "/api/demandes", planche)


# ------------------------------------------------------------------ outils sur un .glb
def test_maillage_seul_retire_squelette_animations_et_poids_sans_toucher_l_original(atelier, tmp_path):
    from noyau import glb_outils
    source = _modele(str(tmp_path / "heros.glb"), socle=False)
    octets = open(source, "rb").read()
    m = atelier.appel("POST", "/api/outils/glb", {"glb": source})["mesures"]
    assert m["os"] == 1 and m["animations"] == 1 and m["triangles"] == 60 and abs(m["hauteur_m"] - 1.7) < 1e-3

    r = atelier.appel("POST", "/api/outils/glb", {"glb": source, "maillage_seul": True, "hauteur_m": 0.85})
    assert r["sortie"].endswith("heros_maillage.glb") and r["retires"] == {"os": 1, "animations": 1, "poids": 2}
    assert r["apres"]["os"] == 0 and r["apres"]["animations"] == 0 and r["apres"]["triangles"] == 60
    assert abs(r["apres"]["hauteur_m"] - 0.85) < 1e-3 and abs(r["echelle"] - 0.5) < 1e-3
    g, _ = glb_outils.lire(r["sortie"])
    assert "skins" not in g and "animations" not in g and all("skin" not in n for n in g["nodes"])
    assert set(g["meshes"][0]["primitives"][0]["attributes"]) == {"POSITION"}
    assert open(source, "rb").read() == octets, "le modèle d'origine a été modifié"

    # Changer la taille d'un modèle animé sans retirer son squelette est refusé (ses animations seraient fausses).
    with pytest.raises(Refus) as e:
        atelier.appel("POST", "/api/outils/glb", {"glb": source, "hauteur_m": 1.0})
    assert "seulement avec maillage_seul" in e.value.detail
    with pytest.raises(Refus) as e:
        atelier.appel("POST", "/api/outils/glb", {"glb": source, "maillage_seul": True, "sortie": source})
    assert "autre fichier" in e.value.detail


def test_le_socle_plat_est_retire_et_le_corps_reste(atelier_neuf, tmp_path):
    a = atelier_neuf()
    a.demarrer()
    source = _modele(str(tmp_path / "hulotte.glb"), socle=True, squelette=False)
    sans = _modele(str(tmp_path / "sans.glb"), socle=False, squelette=False)
    assert a.appel("POST", "/api/outils/glb", {"glb": source})["mesures"]["triangles"] == 72

    code, r, err = a.cli("glb", source, "--sans-socle")
    assert code == 0 and r["socle_triangles_retires"] == 12 and r["apres"]["triangles"] == 60, err
    assert abs(r["apres"]["hauteur_m"] - 1.7) < 1e-3 and abs(r["apres"]["boite"]["min"][1] - 0.03) < 1e-3
    # Un modèle sans socle n'y perd rien.
    r = a.appel("POST", "/api/outils/glb", {"glb": sans, "sans_socle": True})
    assert r["socle_triangles_retires"] == 0 and r["apres"]["triangles"] == 60

    # Trouvaille éteinte au départ : « maillage seul » garde le socle ; allumée, il part avec.
    r = a.appel("POST", "/api/outils/glb", {"glb": source, "maillage_seul": True, "sortie": str(tmp_path / "a.glb")})
    assert r["apres"]["triangles"] == 72 and "socle_triangles_retires" not in r
    a.appel("PUT", "/api/trouvailles", {"retirer_socle": True})
    r = a.appel("POST", "/api/outils/glb", {"glb": source, "maillage_seul": True, "sortie": str(tmp_path / "b.glb")})
    assert r["apres"]["triangles"] == 60 and r["socle_triangles_retires"] == 12
    # Les seuils se règlent : un socle jugé trop gros en triangles n'est plus pris.
    a.appel("PUT", "/api/trouvailles", {"retirer_socle": {"parametres": {"part_max": 0.1}}})
    r = a.appel("POST", "/api/outils/glb", {"glb": source, "sans_socle": True, "sortie": str(tmp_path / "c.glb")})
    assert r["socle_triangles_retires"] == 0


def test_un_fichier_qui_n_est_pas_un_glb_est_refuse(atelier, tmp_path):
    faux = tmp_path / "faux.glb"
    faux.write_bytes(b"pas un modele" + struct.pack("<I", 0))
    with pytest.raises(Refus) as e:
        atelier.appel("POST", "/api/outils/glb", {"glb": str(faux), "maillage_seul": True})
    assert e.value.code == 400
