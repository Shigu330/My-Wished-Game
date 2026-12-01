"""Remplaçant minimal de torch_cluster (fps, nearest) en PyTorch pur.

PartCrafter et HoloPart importent torch_cluster, qui n'a pas de roue Windows
pour notre version de torch. Seules deux fonctions servent à l'inférence :
on les réécrit ici, sur la carte, sans compilation.
"""
import torch


def fps(src, batch=None, ratio=0.5, random_start=True, batch_size=None):
    """Échantillonnage du point le plus éloigné, lot par lot.

    Rend les indices (dans `src`) des points gardés, lots concaténés,
    comme torch_cluster.fps.
    """
    if batch is None:
        batch = torch.zeros(src.shape[0], dtype=torch.long, device=src.device)
    sorties = []
    for b in torch.unique(batch, sorted=True):
        idx = torch.nonzero(batch == b, as_tuple=False).view(-1)
        pts = src[idx].float()
        n = pts.shape[0]
        k = max(1, int(round(n * float(ratio))))
        choisis = torch.empty(k, dtype=torch.long, device=src.device)
        dist = torch.full((n,), float("inf"), device=src.device)
        dernier = int(torch.randint(n, (1,)).item()) if random_start else 0
        for i in range(k):
            choisis[i] = dernier
            d = ((pts - pts[dernier]) ** 2).sum(-1)
            dist = torch.minimum(dist, d)
            dernier = int(torch.argmax(dist).item())
        sorties.append(idx[choisis])
    return torch.cat(sorties)


def nearest(x, y, batch_x=None, batch_y=None):
    """Pour chaque point de x, indice du point le plus proche dans y (par paquets)."""
    sortie = torch.empty(x.shape[0], dtype=torch.long, device=x.device)
    y = y.float()
    for debut in range(0, x.shape[0], 4096):
        bloc = x[debut:debut + 4096].float()
        sortie[debut:debut + 4096] = torch.cdist(bloc, y).argmin(dim=1)
    return sortie
