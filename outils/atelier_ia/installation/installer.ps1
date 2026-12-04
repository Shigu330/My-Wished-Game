<#
Installation de l'Atelier IA sur un PC Windows (nouveau PC, ou réparation).

Ce que fait ce script, dans l'ordre (chaque étape peut être sautée, voir les paramètres) :
  1. VÉRIFIE les prérequis et donne le lien OFFICIEL de ce qui manque (il n'installe rien de système lui-même) :
     Python 3.12, pilote NVIDIA, CUDA Toolkit 12.8, Visual Studio Build Tools 2022 (MSVC 14.44), Blender 5.x, Git.
  2. RECRÉE les environnements Python (venv) avec les versions figées de requirements_<venv>.txt ;
  3. RÉCUPÈRE le code des outils (dépôts officiels, commit figé) et applique nos correctifs ;
  4. RECOMPILE les extensions (texture_baker et uv_unwrapper de SPAR3D) ;
  5. RETÉLÉCHARGE les poids depuis poids.json (Hugging Face, révision figée ; le jeton est lu dans le fichier
     indiqué par config.json, jamais affiché) ;
  6. RECRÉE les raccourcis du Bureau (Atelier IA, Écoute audio IA).

Aucun chemin n'est écrit en dur : tout vient de ..\config.json. Rien n'est téléchargé hors des sources officielles.
Usage :  powershell -ExecutionPolicy Bypass -File installer.ps1 [-Verifier] [-SansVenv] [-SansCode] [-SansPoids] [-SansRaccourcis]
         -Verifier : seulement l'étape 1 (rien n'est modifié).
         -Reparer  : refait aussi ce qui est déjà là. Sans cette option, un environnement Python déjà installé est
                     gardé tel quel, et un modèle d'IA déjà téléchargé n'est JAMAIS retéléchargé ni copié une 2e fois.
         -Archive atelier_ia_<date>.zip            : reprend les réglages d'un autre PC (fait par exporter.ps1) :
                                                     projets, prompts, validation, catalogues, orientations, squelettes
         -ArchiveResultats atelier_ia_resultats_<date>.zip : reprend aussi les résultats (images, modèles, sons)
#>
param([switch]$Verifier, [switch]$SansVenv, [switch]$SansCode, [switch]$SansPoids, [switch]$SansRaccourcis, [switch]$Reparer,
      [string]$Archive = "", [string]$ArchiveResultats = "")
$ErrorActionPreference = 'Stop'
$ICI = $PSScriptRoot
$ATELIER = Split-Path $ICI -Parent

# ---------------------------------------------------------------- configuration (mêmes règles que noyau/config.py)
$brut = Get-Content (Join-Path $ATELIER 'config.json') -Raw -Encoding utf8 | ConvertFrom-Json
$C = @{}
$brut.PSObject.Properties | Where-Object { $_.Name -notlike '_*' } | ForEach-Object { $C[$_.Name] = $_.Value }
for ($i = 0; $i -lt 10; $i++) {
    foreach ($k in @($C.Keys)) {
        if ($C[$k] -is [string]) { $C[$k] = [regex]::Replace($C[$k], '\$\{(\w+)\}', { param($m) if ($C.ContainsKey($m.Groups[1].Value)) { $C[$m.Groups[1].Value] } else { $m.Value } }) }
    }
}
function Resoudre($s) { [regex]::Replace($s, '\$\{(\w+)\}', { param($m) $C[$m.Groups[1].Value] }) }

# ---------------------------------------------------------------- 1. prérequis
$manque = @()
function Verif($nom, $ok, $lien) {
    if ($ok) { Write-Host "  [ok]      $nom" -ForegroundColor Green }
    else { Write-Host "  [MANQUE]  $nom  ->  $lien" -ForegroundColor Yellow; $script:manque += $nom }
}
Write-Host "1. Prérequis"
$py = (Get-Command python -ErrorAction SilentlyContinue)
$pyver = if ($py) { (& python --version 2>&1) -replace 'Python ', '' } else { '' }
Verif "Python 3.12 (trouvé : $pyver)" ($pyver -like '3.12*') 'https://www.python.org/downloads/windows/'
$smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
$pilote = if ($smi) { (& nvidia-smi --query-gpu=name,memory.total,driver_version --format=csv,noheader) } else { '' }
Verif "Pilote NVIDIA ($pilote)" ([bool]$smi) 'https://www.nvidia.com/fr-fr/drivers/'
$nvcc = Get-ChildItem 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.8\bin\nvcc.exe' -ErrorAction SilentlyContinue
Verif 'CUDA Toolkit 12.8 (pour recompiler les extensions)' ([bool]$nvcc) 'https://developer.nvidia.com/cuda-12-8-1-download-archive'
$vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
$vs = if (Test-Path $vswhere) { & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath } else { '' }
Verif 'Visual Studio Build Tools 2022 (C++)' ([bool]$vs) 'https://visualstudio.microsoft.com/fr/visual-cpp-build-tools/'
Verif "Blender ($($C.blender))" (Test-Path $C.blender) 'https://www.blender.org/download/'
Verif 'Git' ([bool](Get-Command git -ErrorAction SilentlyContinue)) 'https://git-scm.com/download/win'
Verif "Dépôt du jeu ($($C.depot_jeu)) — pour les squelettes Quaternius et le tableau de bord" (Test-Path $C.depot_jeu) 'https://github.com/Shigu330/My-Wished-Game'
Verif "Jeton Hugging Face (fichier $($C.jeton_hf_fichier), contenu non affiché)" (Test-Path $C.jeton_hf_fichier) 'https://huggingface.co/settings/tokens (accepter aussi les licences des modèles marqués « jeton » dans poids.json)'
if ($Verifier) { if ($manque.Count) { Write-Host "`n$($manque.Count) prérequis manquant(s)." } else { Write-Host "`nTout est prêt." }; return }
if ($manque -contains 'Git' -or -not $pyver) { throw "Installe d'abord Python 3.12 et Git (liens ci-dessus), puis relance." }

# ---------------------------------------------------------------- reprise d'un autre PC (archives d'exporter.ps1)
if ($Archive) {
    Write-Host "Reprise des réglages : $Archive"
    $tmp = Join-Path $env:TEMP 'atelier_reprise'
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Expand-Archive $Archive $tmp
    New-Item -ItemType Directory -Force $C.projets, $C.nuit, $C.rig | Out-Null
    if (Test-Path "$tmp\projets") { Copy-Item "$tmp\projets\*" $C.projets -Recurse -Force }
    if (Test-Path "$tmp\donnees_jeu") { Copy-Item "$tmp\donnees_jeu\*" $C.nuit -Recurse -Force }
    if (Test-Path "$tmp\rig") { Copy-Item "$tmp\rig\*" $C.rig -Force }
    Write-Host "  [ok] projets, prompts, validation, catalogues, squelettes"
    # Chemins de l'ancien PC -> chemins de ce PC, dans tous les fichiers JSON repris (catalogues, file, orientations…).
    $m = Get-Content "$tmp\manifeste.json" -Raw -Encoding utf8 -ErrorAction SilentlyContinue | ConvertFrom-Json
    if ($m -and $m.base -ne $C.base) {
        $ancien = $m.base.Replace('\', '\\'); $nouveau = $C.base.Replace('\', '\\')
        Get-ChildItem $C.projets, $C.nuit -Recurse -Filter *.json -ErrorAction SilentlyContinue | ForEach-Object {
            $t = Get-Content $_.FullName -Raw -Encoding utf8
            if ($t.Contains($ancien)) { Set-Content $_.FullName $t.Replace($ancien, $nouveau) -NoNewline -Encoding utf8 }
        }
        Write-Host "  [ok] chemins réécrits : $($m.base) -> $($C.base)"
    }
    Remove-Item $tmp -Recurse -Force
}
if ($ArchiveResultats) {
    Write-Host "Reprise des résultats : $ArchiveResultats"
    $tmp = Join-Path $env:TEMP 'atelier_reprise_res'
    if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
    Expand-Archive $ArchiveResultats $tmp
    foreach ($d in Get-ChildItem $tmp -Directory) {
        # « resultats » vient d'un projet, le reste (atelier, modeles, audio, images, miniatures) de nuit_3d.
        if ($d.Name -eq 'resultats') { continue }
        Copy-Item $d.FullName (Join-Path $C.nuit $d.Name) -Recurse -Force
    }
    Write-Host "  [ok] résultats copiés"
    Remove-Item $tmp -Recurse -Force
}

# ---------------------------------------------------------------- 2. environnements Python
$venvs = Get-ChildItem $ICI -Filter 'requirements_*.txt' | ForEach-Object { $_.BaseName -replace '^requirements_', '' }
if (-not $SansVenv) {
    Write-Host "2. Environnements Python"
    foreach ($v in $venvs) {
        $dossier = if ($v -eq 'venv_outils') { Join-Path $C.base 'venv' } else { Join-Path $C.local $v }
        # Déjà installé = gardé tel quel (le témoin « en cours » reste si une installation a été coupée en route).
        $temoin = Join-Path $dossier 'atelier_installation_en_cours.txt'
        if ((Test-Path "$dossier\Scripts\python.exe") -and -not (Test-Path $temoin) -and -not $Reparer) {
            Write-Host "  [ok] $v : déjà installé, gardé tel quel (-Reparer pour le refaire)"
            continue
        }
        if (-not (Test-Path "$dossier\Scripts\python.exe")) { & python -m venv $dossier }
        Set-Content $temoin "Installation commencée le $(Get-Date -Format 'yyyy-MM-dd HH:mm')." -Encoding utf8
        $req = Join-Path $env:TEMP "req_$v.txt"
        # Les paquets compilés sur place (file:///…) sont refaits à l'étape 4 ; torch vient de l'index officiel PyTorch.
        Get-Content (Join-Path $ICI "requirements_$v.txt") | Where-Object { $_ -notmatch '@ file:' } | Set-Content $req
        & "$dossier\Scripts\python.exe" -m pip install --upgrade pip
        & "$dossier\Scripts\python.exe" -m pip install -r $req --extra-index-url https://download.pytorch.org/whl/cu128
        if ($LASTEXITCODE -eq 0) { Remove-Item $temoin -Force -ErrorAction SilentlyContinue }
        Write-Host "  [ok] $v"
    }
}

# ---------------------------------------------------------------- 3-4. code des outils, correctifs, extensions
$poids = Get-Content (Join-Path $ICI 'poids.json') -Raw -Encoding utf8 | ConvertFrom-Json
if (-not $SansCode) {
    Write-Host "3. Code des outils"
    foreach ($d in $poids.depots_code) {
        $cible = Join-Path $C.local $d.nom
        if (-not (Test-Path "$cible\.git")) { git clone $d.url $cible }
        git -C $cible fetch origin; git -C $cible checkout $d.commit
        if ($d.correctif) { git -C $cible apply --whitespace=nowarn (Join-Path $ICI $d.correctif) 2>$null }
        Write-Host "  [ok] $($d.nom) @ $($d.commit.Substring(0,8))"
    }
    Write-Host "4. Extensions SPAR3D (MSVC 14.44 + CUDA 12.8)"
    if ($vs) {
        $vcvars = Join-Path $vs 'VC\Auxiliary\Build\vcvars64.bat'
        foreach ($ext in 'texture_baker', 'uv_unwrapper') {
            $src = Join-Path $C.local "spar3d\$ext"
            cmd /c "`"$vcvars`" -vcvars_ver=14.44 && `"$($C.local)\venv_spar3d\Scripts\python.exe`" -m pip install --no-build-isolation `"$src`""
        }
    } else { Write-Host "  sauté : Build Tools absents" -ForegroundColor Yellow }
    # Scripts d'appui rangés hors de l'Atelier (dossier externes\ de la copie du dépôt) : remis à leur place.
    $ext = Join-Path $ATELIER 'externes'
    if (Test-Path $ext) {
        foreach ($p in @(@('local', $C.local), @('nuit_3d', $C.nuit), @('rig', $C.rig))) {
            $s = Join-Path $ext $p[0]
            if (Test-Path $s) { New-Item -ItemType Directory -Force $p[1] | Out-Null; Copy-Item "$s\*" $p[1] -Force }
        }
    }
    # Squelettes Quaternius (CC0) : copiés depuis les créatures du jeu (lecture seule du dépôt).
    New-Item -ItemType Directory -Force $C.rig | Out-Null
    foreach ($a in 'fox', 'wolf', 'stag', 'deer', 'bull', 'cow') {
        $s = Join-Path $C.depot_jeu "assets\creatures\$a.glb"
        if (Test-Path $s) { Copy-Item $s (Join-Path $C.rig "$($a)_copie.glb") -Force }
    }
}

# ---------------------------------------------------------------- 5. poids
if (-not $SansPoids) {
    Write-Host "5. Poids des modèles (Hugging Face, révisions figées)"
    $script = @'
import json, os, sys
from huggingface_hub import snapshot_download
p = json.load(open(sys.argv[1], encoding="utf-8"))
local, cache, jeton_f = sys.argv[2], os.path.join(sys.argv[2], "modeles_hf"), sys.argv[3]
jeton = open(jeton_f, encoding="utf-8-sig").read().strip() if os.path.exists(jeton_f) else None
reparer = len(sys.argv) > 4 and sys.argv[4] == "reparer"


def present(w):
    # Meme regle que Poids-Present d'installer_complet.ps1 : un modele deja la n'est jamais retelecharge.
    if w["dossier"] == "local":
        d = w["vers"].replace("${local}", local)
        return any(os.path.getsize(os.path.join(r, f)) > 1 << 20 for r, _, fs in os.walk(d) for f in fs)
    hub = cache if w["dossier"] == "cache" else os.environ.get("HF_HUB_CACHE") or os.path.join(
        os.environ.get("HF_HOME") or os.path.join(os.path.expanduser("~"), ".cache", "huggingface"), "hub")
    fichiers = [f for r, _, fs in os.walk(os.path.join(hub, "models--" + w["depot"].replace("/", "--"), "snapshots"))
                for f in fs]
    return all(m in fichiers for m in w["motifs"]) if w.get("motifs") else bool(fichiers)


for w in p["poids"]:
    if present(w) and not reparer:
        print("  [ok]", w["depot"], ": deja la, reutilise (aucun telechargement)", flush=True)
        continue
    kw = dict(repo_id=w["depot"], revision=w["revision"], token=jeton if w.get("jeton") else None,
              allow_patterns=w.get("motifs"), ignore_patterns=w.get("motifs_exclus"))
    if w["dossier"] == "local":
        kw["local_dir"] = w["vers"].replace("${local}", local)
    elif w["dossier"] == "cache":
        kw["cache_dir"] = cache
    snapshot_download(**kw)
    print("  [ok]", w["depot"], w["revision"][:8], flush=True)
'@
    $f = Join-Path $env:TEMP 'atelier_poids.py'
    Set-Content $f $script -Encoding utf8
    & "$($C.local)\venv_flux\Scripts\python.exe" $f (Join-Path $ICI 'poids.json') $C.local $C.jeton_hf_fichier $(if ($Reparer) { 'reparer' } else { 'garder' })
}

# ---------------------------------------------------------------- 6. raccourcis
if (-not $SansRaccourcis) {
    Write-Host "6. Raccourcis du Bureau"
    $sh = New-Object -ComObject WScript.Shell
    $bureau = [Environment]::GetFolderPath('Desktop')
    $l = $sh.CreateShortcut((Join-Path $bureau 'Atelier IA.lnk'))
    $l.TargetPath = 'powershell.exe'
    $l.Arguments = "-NoProfile -WindowStyle Hidden -ExecutionPolicy Bypass -File `"$ATELIER\ouvrir_atelier.ps1`""
    $l.IconLocation = (Join-Path $ATELIER 'statique\favicon.ico')
    $l.WorkingDirectory = $ATELIER
    $l.Save()
    $e = $sh.CreateShortcut((Join-Path $bureau 'Écoute audio IA.lnk'))
    $e.TargetPath = Join-Path $C.nuit 'audio\ecoute.html'
    $e.Save()
    Write-Host "  [ok] Atelier IA, Écoute audio IA"
}
Write-Host "`nInstallation terminée. Vérification : powershell -File installer.ps1 -Verifier"
