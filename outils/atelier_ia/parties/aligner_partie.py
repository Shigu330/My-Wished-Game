"""Choisit, dans un nouveau modèle par parties (PartCrafter), la pièce qui remplace une partie de l'ancien modèle.

1. Les deux modèles sont ramenés à la même boîte, puis le nouveau est recalé sur l'ancien (4 lacets essayés, puis
   ICP avec échelle) : on garde le meilleur recalage.
2. Chaque face du nouveau modèle reçoit l'étiquette de la partie ancienne la plus proche.
3. Les pièces nouvelles dont la majorité tombe dans la partie visée sont gardées entières ; s'il n'y en a pas, on
   garde seulement les faces nouvelles étiquetées comme la partie visée.

Usage : python aligner_partie.py ancien.glb nouveau.glb nom_partie sortie.glb rapport.json
La pièce sortie est dans le repère glTF de l'ancien modèle : Blender peut la poser telle quelle."""
import json
import sys

import numpy as np
import trimesh
from scipy.spatial import cKDTree


def parties_de(chemin):
    sc = trimesh.load(chemin, force="scene")
    out = {}
    for noeud in sc.graph.nodes_geometry:
        transfo, geo = sc.graph[noeud]
        g = sc.geometry[geo]
        if not isinstance(g, trimesh.Trimesh) or len(g.faces) == 0:
            continue
        g = g.copy()
        g.apply_transform(transfo)
        nom = getattr(getattr(g.visual, "material", None), "name", None) or geo
        out.setdefault(nom, []).append(g)
    return {n: trimesh.util.concatenate(l) for n, l in out.items()}


def normaliser(points):
    lo, hi = points.min(0), points.max(0)
    c, e = (lo + hi) / 2, (hi - lo).max()
    return c, e


def rot_y(deg):
    return trimesh.transformations.rotation_matrix(np.radians(deg), [0, 1, 0])


def main():
    ancien, nouveau, cible, sortie, rapport = sys.argv[1:6]
    A, N = parties_de(ancien), parties_de(nouveau)
    if cible not in A:
        cible_ok = [n for n in A if n.startswith(cible)]
        if not cible_ok:
            raise SystemExit(f"partie introuvable : {cible} (parties : {list(A)})")
        cible = cible_ok[0]
    noms_a = list(A)
    pa, lab = [], []
    for i, n in enumerate(noms_a):
        p = A[n].sample(max(2000, min(20000, len(A[n].faces) * 2)))
        pa.append(p)
        lab.append(np.full(len(p), i))
    pa, lab = np.concatenate(pa), np.concatenate(lab)
    tout_n = trimesh.util.concatenate(list(N.values()))
    pn = tout_n.sample(20000)

    ca, ea = normaliser(pa)
    cn, en = normaliser(tout_n.vertices)
    base = trimesh.transformations.scale_matrix(ea / en) @ trimesh.transformations.translation_matrix(-cn)
    arbre = cKDTree(pa)
    meilleur = None
    for lacet in (0, 90, 180, 270):
        M0 = trimesh.transformations.translation_matrix(ca) @ rot_y(lacet) @ base
        M, _, cout = trimesh.registration.icp(pn, pa, initial=M0, threshold=1e-6, max_iterations=60, scale=True)
        # coût symétrique (le nouveau sur l'ancien et l'inverse)
        q = trimesh.transform_points(pn, M)
        d1 = arbre.query(q)[0].mean()
        d2 = cKDTree(q).query(pa)[0].mean()
        c = (d1 + d2) / ea
        if meilleur is None or c < meilleur[0]:
            meilleur = (c, lacet, M)
    cout, lacet, M = meilleur

    pieces, infos = [], []
    i_cible = noms_a.index(cible)
    for n, g in N.items():
        g = g.copy()
        g.apply_transform(M)
        et = lab[arbre.query(g.triangles_center)[1]]
        frac = float((et == i_cible).mean())
        infos.append({"piece": n, "part_dans_cible": round(frac, 3), "faces": int(len(g.faces))})
        if frac >= 0.5:
            pieces.append(g)
    mode = "pieces entieres"
    # Des miettes ne remplacent pas une partie : il faut au moins un quart de la surface de l'ancienne.
    if pieces and sum(g.area for g in pieces) < 0.25 * A[cible].area:
        pieces = []
    if not pieces:
        g = tout_n.copy()
        g.apply_transform(M)
        et = lab[arbre.query(g.triangles_center)[1]]
        garde = np.nonzero(et == i_cible)[0]
        if len(garde) == 0:
            raise SystemExit("aucune face nouvelle dans la partie visée")
        pieces = [g.submesh([garde], append=True)]
        mode = "faces decoupees"
    piece = trimesh.util.concatenate(pieces)
    piece.export(sortie)
    r = {"cible": cible, "lacet_essaye": lacet, "ecart_recalage": round(float(cout), 4), "mode": mode,
         "pieces": infos, "faces": int(len(piece.faces))}
    json.dump(r, open(rapport, "w", encoding="utf-8"), ensure_ascii=False, indent=1)
    print("ALIGNE OK", json.dumps(r, ensure_ascii=False))


if __name__ == "__main__":
    main()
