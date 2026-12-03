"""Copie dans l'arbre d'export les fichiers Meshy que cite son donnees/meshy.json (lots fusionnés seulement).

Usage : python copie_meshy.py <copie qui a les fichiers Meshy> <arbre d'export>

assets/meshy/ est ignoré par Git (licence privée) : les fichiers ne vivent que sur le PC. On copie chaque .glb
cité et, quand il a des réglages d'import propres (tables d'os des héros, compagnons et habitants), son .import :
sans lui, les héros Meshy étaient géants dans l'export du lot 3 (correction #186).
Sort avec le code 1 si un fichier cité manque.
"""
import os
import re
import shutil
import sys


def main() -> int:
    sys.stdout.reconfigure(encoding="utf-8")
    if len(sys.argv) != 3:
        print(__doc__)
        return 2
    src_racine, dst_racine = sys.argv[1], sys.argv[2]
    texte = open(os.path.join(dst_racine, "donnees", "meshy.json"), encoding="utf-8").read()
    chemins = sorted(set(re.findall(r'res://(assets/meshy/[^"]+\.glb)', texte)))
    copies, imports, absents = 0, 0, []
    for c in chemins:
        src = os.path.join(src_racine, c)
        dst = os.path.join(dst_racine, c)
        if not os.path.exists(src):
            absents.append(c)
            continue
        os.makedirs(os.path.dirname(dst), exist_ok=True)
        shutil.copy2(src, dst)
        copies += 1
        imp = src + ".import"
        if os.path.exists(imp) and "_subresources={}" not in open(imp, encoding="utf-8").read():
            shutil.copy2(imp, dst + ".import")
            imports += 1
    print("FICHIERS MESHY : %d cités, %d copiés, %d réglages d'import, %d absents %s"
          % (len(chemins), copies, imports, len(absents), absents[:5]))
    return 1 if absents else 0


if __name__ == "__main__":
    sys.exit(main())
