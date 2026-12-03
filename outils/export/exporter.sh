#!/bin/bash
# Export de la démo, sans étape manuelle (voir README.md de ce dossier).
#
#   bash outils/export/exporter.sh --arbre <copie Git dédiée à l'export> --meshy <copie qui a les fichiers Meshy>
#        --godot <godot.exe> --sortie <chemin de l'exe exporté> [--revision origin/main] [--porte <script>]
#        [--preset "Windows Desktop"]
#
# Chaque option peut aussi venir de l'environnement : EXPORT_ARBRE, EXPORT_MESHY, EXPORT_GODOT, EXPORT_SORTIE,
# EXPORT_REVISION, EXPORT_PORTE, EXPORT_PRESET. Aucun chemin du PC n'est écrit ici : le dépôt est public.
#
# S'arrête (code 1) sans exporter à la première étape ratée, en particulier :
#   - une image Meshy importée sans compression « VRAM » ou de plus de 1024 (textures_meshy.gd -- --verifier) ;
#   - test_meshy_anime en échec (tables d'os des héros, textures).
# Ne lance pas le jeu, ne touche ni à la sauvegarde ni aux options du joueur.

ARBRE=${EXPORT_ARBRE:-}
MESHY=${EXPORT_MESHY:-}
GODOT=${EXPORT_GODOT:-}
SORTIE=${EXPORT_SORTIE:-}
REVISION=${EXPORT_REVISION:-origin/main}
PORTE=${EXPORT_PORTE:-}
PRESET=${EXPORT_PRESET:-Windows Desktop}
while [ $# -gt 0 ]; do
	case "$1" in
		--arbre) ARBRE=$2; shift 2 ;;
		--meshy) MESHY=$2; shift 2 ;;
		--godot) GODOT=$2; shift 2 ;;
		--sortie) SORTIE=$2; shift 2 ;;
		--revision) REVISION=$2; shift 2 ;;
		--porte) PORTE=$2; shift 2 ;;
		--preset) PRESET=$2; shift 2 ;;
		*) echo "Option inconnue : $1"; exit 2 ;;
	esac
done

ICI=$(cd "$(dirname "$0")" && pwd)
JOURNAL=${TMPDIR:-/tmp}/export_pacte_$(date +%Y%m%d_%H%M%S).log
etape() { echo "== $1"; }
stop() { echo "EXPORT REFUSÉ : $1 (journal : $JOURNAL)"; exit 1; }

[ -n "$ARBRE" ] && [ -d "$ARBRE/.git" -o -f "$ARBRE/.git" ] || stop "--arbre : copie Git introuvable"
[ -n "$MESHY" ] && [ -d "$MESHY/assets/meshy" ] || stop "--meshy : dossier assets/meshy introuvable"
[ -n "$GODOT" ] && [ -x "$GODOT" ] || stop "--godot : exécutable introuvable"
[ -n "$SORTIE" ] || stop "--sortie manquant"

# Porte : rien ne se lance si le jeu tourne, ni si le script de porte (carte graphique occupée…) refuse.
porte() {
	if command -v tasklist >/dev/null && tasklist 2>/dev/null | grep -qi PacteDeCendre; then stop "le jeu tourne"; fi
	if [ -n "$PORTE" ]; then bash "$PORTE" || stop "porte fermée ($PORTE)"; fi
}

porte
# Dossier utilisateur à part pour l'import et les tests : ils écrivent leurs journaux dans user://, qui serait sinon
# %APPDATA%\Pacte de Cendre, le dossier du joueur (sauvegardes, options). On n'y touche pas. L'export lui-même garde
# le vrai APPDATA : Godot y cherche ses modèles d'export (%APPDATA%\Godot\export_templates).
BAC=$(mktemp -d) || stop "dossier temporaire"
BAC_W=$(cygpath -w "$BAC" 2>/dev/null || echo "$BAC")
godot_bac() { APPDATA="$BAC_W" "$GODOT" "$@"; }
echo "   dossier utilisateur de l'import et des tests : $BAC_W"
cd "$ARBRE" || stop "cd $ARBRE"
etape "révision $REVISION"
git fetch -q origin || stop "git fetch"
# Les fichiers que Godot a créés dans cette copie (.import, .uid) bloquent le checkout quand la révision se met
# à les suivre (textures du sol, puis les .uid, 03/12). Ils sont régénérés : on retire ceux que la révision suit.
comm -12 <(git ls-files --others | grep -E '\.(import|uid)$' | sort) <(git ls-tree -r --name-only "$REVISION" | grep -E '\.(import|uid)$' | sort) | while IFS= read -r f; do rm -f -- "$f"; echo "   fichier généré remplacé par celui du dépôt : $f"; done
git checkout -q --detach "$REVISION" || stop "checkout $REVISION"
git lfs pull >>"$JOURNAL" 2>&1 || stop "git lfs pull"
echo "   $(git log --oneline -1)"
[ -f tests/outils/textures_meshy.gd ] || stop "tests/outils/textures_meshy.gd absent de cette révision (avant le lot 5b)"

etape "fichiers Meshy"
python "$ICI/copie_meshy.py" "$MESHY" "$ARBRE" || stop "copie des fichiers Meshy"

etape "import"
godot_bac --headless --path . --import >>"$JOURNAL" 2>&1
etape "textures Meshy"
godot_bac --headless --path . -s res://tests/outils/textures_meshy.gd 2>&1 | tee -a "$JOURNAL" | grep -a "TEXTURES MESHY"
etape "import des textures réglées"
godot_bac --headless --path . --import >>"$JOURNAL" 2>&1

etape "contrôle bloquant des textures"
VERIF=$(godot_bac --headless --path . -s res://tests/outils/textures_meshy.gd -- --verifier 2>&1)
CODE=$?
echo "$VERIF" >>"$JOURNAL"
echo "$VERIF" | grep -a "TEXTURES MESHY VÉRIFIÉES\|FAUTE" | head -5
[ $CODE -eq 0 ] && echo "$VERIF" | grep -aq "VÉRIFIÉES : [0-9]* bonnes, 0 fautives" || stop "images Meshy non compressées ou trop grandes"

etape "test_meshy_anime"
TEST=$(godot_bac --headless --path . -s tests/test_meshy_anime.gd 2>&1)
echo "$TEST" >>"$JOURNAL"
echo "$TEST" | grep -a "table d'os\|compressée\|tests OK"
echo "$TEST" | grep -aq "tests OK, 0 échec" || stop "test_meshy_anime en échec"

etape "export"
porte
timeout 1200 "$GODOT" --headless --path . --export-release "$PRESET" "$SORTIE" >>"$JOURNAL" 2>&1 || stop "export-release"
ls -la "$SORTIE"
sha256sum "$SORTIE"
echo "EXPORT OK : $(git log --oneline -1)"
