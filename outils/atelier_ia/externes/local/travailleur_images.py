"""Processus de génération séparé, piloté par la page « Générer une image » (outil_images\\app.py).
Un modèle par processus : pour changer de modèle, la page arrête ce processus (toute sa mémoire est rendue
au système) et en lance un autre. Usage : travailleur_images.py <modele> <port> <cle_hex>"""
import os, sys
from multiprocessing.connection import Client

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))


def main():
    modele, port, cle = sys.argv[1], int(sys.argv[2]), bytes.fromhex(sys.argv[3])
    conn = Client(("127.0.0.1", port), authkey=cle)
    try:
        import modeles_images
        gen = modeles_images.charger(modele)
    except Exception as e:
        conn.send(("erreur", f"{type(e).__name__} : {e}"))
        return
    conn.send(("pret", None))
    while True:
        try:
            demande = conn.recv()
        except EOFError:
            return
        if demande is None:
            return
        try:
            conn.send(("image", gen(*demande)))
        except Exception as e:
            conn.send(("erreur", f"{type(e).__name__} : {e}"))


if __name__ == "__main__":
    main()
