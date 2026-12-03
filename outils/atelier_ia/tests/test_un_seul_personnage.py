"""Un seul personnage par modèle (règle de jonathan, 03/12/2026).

Le 03/12, 13 habitants Meshy avaient été générés depuis une planche face / profil / dos : chaque modèle contenait
trois corps côte à côte. Le contrôle compte les corps séparés d'un .glb (les morceaux qui se touchent, comme tête,
cheveux et vêtements, forment un seul corps ; un débris de moins de 2 % des faces ne compte pas) et, pour un humain,
refuse une largeur de plus de 1,2 fois la hauteur. Plus d'un personnage : le modèle est REFUSÉ, pas seulement signalé.

Les modèles d'essai sont fabriqués ici avec des boîtes (pas de fichier Meshy dans le dépôt : licence privée)."""
import json
import struct

from noyau import controle


def ecrire_boites(sortie, boites):
    """.glb d'essai : un nœud par boîte (centre, dimensions), comme les morceaux d'un modèle généré."""
    blob, vues, accs, maillages, noeuds = bytearray(), [], [], [], []
    tri = [0, 1, 3, 0, 3, 2, 4, 6, 7, 4, 7, 5, 0, 4, 5, 0, 5, 1, 2, 3, 7, 2, 7, 6, 0, 2, 6, 0, 6, 4, 1, 5, 7, 1, 7, 3]
    for (cx, cy, cz), (lx, ly, lz) in boites:
        pts = [(cx + sx * lx / 2, cy + sy * ly / 2, cz + sz * lz / 2) for sx in (-1, 1) for sy in (-1, 1) for sz in (-1, 1)]
        for donnees, cible in ((b"".join(struct.pack("<3f", *p) for p in pts), 34962),
                               (struct.pack(f"<{len(tri)}H", *tri), 34963)):
            while len(blob) % 4:
                blob.append(0)
            vues.append({"buffer": 0, "byteOffset": len(blob), "byteLength": len(donnees), "target": cible})
            blob.extend(donnees)
        accs.append({"bufferView": len(vues) - 2, "componentType": 5126, "count": 8, "type": "VEC3",
                     "min": [min(p[k] for p in pts) for k in range(3)], "max": [max(p[k] for p in pts) for k in range(3)]})
        accs.append({"bufferView": len(vues) - 1, "componentType": 5123, "count": len(tri), "type": "SCALAR"})
        maillages.append({"primitives": [{"attributes": {"POSITION": len(accs) - 2}, "indices": len(accs) - 1}]})
        noeuds.append({"mesh": len(maillages) - 1})
    while len(blob) % 4:
        blob.append(0)
    g = {"asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": list(range(len(noeuds)))}], "nodes": noeuds,
         "meshes": maillages, "accessors": accs, "bufferViews": vues, "buffers": [{"byteLength": len(blob)}]}
    texte = json.dumps(g).encode("utf-8")
    texte += b" " * (-len(texte) % 4)
    with open(sortie, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, 28 + len(texte) + len(blob)))
        f.write(struct.pack("<II", len(texte), 0x4E4F534A) + texte + struct.pack("<II", len(blob), 0x004E4942) + blob)
    return str(sortie)


def humain(x=0.0):
    """Un humain en pose A, haut de 1,8 m, fait de morceaux qui se touchent (comme un modèle Meshy) : buste en
    tranches, tête, cheveux, bras écartés, jambes, bottes. Large d'environ 0,9 m (bras compris)."""
    b = [((x, 0.9 + k * 0.011, 0.0), (0.42, 0.02, 0.24)) for k in range(60)]   # buste : 60 tranches empilées
    b += [((x, 1.65, 0.0), (0.22, 0.26, 0.24)), ((x, 1.76, -0.02), (0.24, 0.08, 0.26))]  # tête, cheveux
    b += [((x + s * 0.30, 1.25, 0.0), (0.22, 0.45, 0.12)) for s in (-1, 1)]    # bras (touchent le buste)
    b += [((x + s * 0.11, 0.47, 0.0), (0.16, 0.86, 0.18)) for s in (-1, 1)]    # jambes (touchent le buste)
    b += [((x + s * 0.11, 0.03, 0.03), (0.17, 0.06, 0.26)) for s in (-1, 1)]   # bottes
    return b


def test_un_humain_seul_passe(tmp_path):
    glb = ecrire_boites(tmp_path / "seul.glb", humain())
    c = controle.corps(glb, humain=True)
    assert c["corps"] == 1 and c["refus"] == [], c
    r = controle.resultat("modele3d", {"glb": glb}, {"categorie_sujet": "humain"})
    assert r["refus"] == [] and r["ok"], r


def test_une_planche_triple_est_refusee(tmp_path):
    """Trois corps côte à côte (face, profil, dos) : refusé, avec ou sans la catégorie humain."""
    glb = ecrire_boites(tmp_path / "triple.glb", humain(-1.1) + humain(0.0) + humain(1.1))
    c = controle.corps(glb)
    assert c["corps"] == 3, c
    r = controle.resultat("modele3d", {"glb": glb}, {"categorie_sujet": "creature"})
    assert r["refus"] and not r["ok"], r
    assert any("REFUS" in a and "3 personnages" in a for a in r["alertes"]), r["alertes"]
    r = controle.resultat("modele3d", {"glb": glb}, {"categorie_sujet": "humain"})
    assert len(r["refus"]) == 2, r  # trois corps, et trop large pour un humain


def test_trois_humains_soudes_refuses_par_la_largeur(tmp_path):
    """Corps qui se touchent (un seul « corps » au compte) : la largeur d'un humain en pose A les trahit."""
    glb = ecrire_boites(tmp_path / "soudes.glb", humain(-0.8) + humain(0.0) + humain(0.8))
    c = controle.corps(glb, humain=True)
    assert c["corps"] == 1 and len(c["refus"]) == 1 and "1,2 fois" in c["refus"][0], c
    # Une créature peut être plus large que haute : pas de refus de largeur sans la catégorie humain.
    assert controle.corps(glb)["refus"] == []


def test_un_debris_ne_compte_pas(tmp_path):
    """Un petit morceau détaché (moins de 2 % des faces) n'est pas un second personnage."""
    glb = ecrire_boites(tmp_path / "debris.glb", humain() + [((0.9, 0.05, 0.0), (0.03, 0.03, 0.03))])
    c = controle.corps(glb, humain=True)
    assert c["corps"] == 1 and c["refus"] == [], c


def test_un_decor_en_morceaux_n_est_pas_refuse(tmp_path):
    """Une pile de sacs ou une écurie et son abreuvoir : plusieurs morceaux sont permis pour un décor ou un objet."""
    glb = ecrire_boites(tmp_path / "sacs.glb", humain(-1.1) + humain(1.1))
    r = controle.resultat("modele3d", {"glb": glb}, {"categorie_sujet": "decor"})
    assert r["refus"] == [] and r["details"]["modele"]["mesures"]["corps"] == 2, r
