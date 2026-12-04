<#
Installeur complet de l'Atelier IA : un seul lancement, il fait tout et dit en mots simples où il en est.
(Double-clic sur INSTALLER.cmd, ou sur AtelierIA_Installeur.exe fabriqué par fabriquer_installeur.ps1.)

Ce qu'il fait, dans l'ordre :
  1. choisit le dossier d'installation (-Base, sinon celui de config.json) et l'écrit dans config.json ;
  2. regarde la carte graphique et la place libre sur le disque ;
  3. cherche ce qui manque sur le PC (Python 3.12, Git, Blender, outils de compilation, CUDA) et propose de
     l'installer par winget, le programme d'installation de Windows (sources officielles) ;
  4. demande UNE fois l'accord, avec la liste de ce qui est déjà là (réutilisé) et de ce qui va être installé et
     téléchargé (environ 60 Go de modèles sur un PC neuf, rien pour ceux qui sont déjà là) ;
  5. demande le jeton Hugging Face s'il manque (il n'est jamais affiché, ni écrit ailleurs que dans son fichier) ;
  6. lance installer.ps1 étape par étape (environnements Python, code des outils, modèles, raccourcis) ; une étape
     qui rate n'arrête pas les autres, et relancer l'installeur reprend ce qui manque ;
  7. démarre l'Atelier, vérifie qu'il répond et ouvre le Studio.

Les moteurs « préparés » pour une carte plus grande (voir modeles.json) ne sont JAMAIS installés ici : ils
attendent l'accord de jonathan. Le journal complet est écrit dans installation\journal_installation.txt.

Usage : powershell -ExecutionPolicy Bypass -File installer_complet.ps1 [-Base C:\AtelierIA] [-Oui] [-Essai]
        -Oui   : ne pose aucune question (accord donné d'avance)
        -Essai : dit tout ce qu'il ferait, sans rien installer ni modifier
        -SansPoids : saute le téléchargement des modèles ; -SansOuvrir : n'ouvre pas le navigateur à la fin
        -Reparer : refait aussi ce qui est déjà installé (sans cette option, ce qui est là est gardé tel quel)

Ce qui est déjà sur le PC est RÉUTILISÉ : un environnement Python déjà installé n'est pas refait, et un modèle d'IA
déjà téléchargé n'est jamais retéléchargé ni copié une deuxième fois (l'étape 4 dit ce qui est là et ce qui manque).
#>
param([string]$Base = "", [switch]$Oui, [switch]$Essai, [switch]$SansPoids, [switch]$SansOuvrir, [switch]$Reparer)
$ErrorActionPreference = 'Stop'
$ICI = $PSScriptRoot
$ATELIER = Split-Path $ICI -Parent
$CONFIG = Join-Path $ATELIER 'config.json'
$bilan = New-Object System.Collections.ArrayList

function Titre($t) { Write-Host ""; Write-Host "=== $t" -ForegroundColor Cyan }
function Dire($t) { Write-Host "  $t" }
function Bien($t) { Write-Host "  [ok] $t" -ForegroundColor Green }
function Attention($t) { Write-Host "  [!]  $t" -ForegroundColor Yellow }
function Noter($etape, $etat, $detail) { [void]$bilan.Add([pscustomobject]@{ Etape = $etape; Etat = $etat; Detail = $detail }) }

if (-not $Essai) { try { Start-Transcript -Path (Join-Path $ICI 'journal_installation.txt') -Append | Out-Null } catch { } }
Write-Host "Installation de l'Atelier IA" -ForegroundColor Cyan
if ($Essai) { Attention "MODE ESSAI : rien ne sera installé ni modifié." }

# ---------------------------------------------------------------- 1. dossier d'installation
Titre "1. Dossier d'installation"
$texte = Get-Content $CONFIG -Raw -Encoding utf8
if ($Base) {
    $Base = $Base.TrimEnd('\')
    $ecrit = $Base.Replace('\', '\\')
    $nouveau = [regex]::Replace($texte, '("base"\s*:\s*")[^"]*(")', { param($m) $m.Groups[1].Value + $ecrit + $m.Groups[2].Value })
    $nouveau = [regex]::Replace($nouveau, '("mes_images"\s*:\s*")[^"]*(")', { param($m) $m.Groups[1].Value + '${base}\\Mes images IA' + $m.Groups[2].Value })
    if ($nouveau -ne $texte -and -not $Essai) { [IO.File]::WriteAllText($CONFIG, $nouveau, (New-Object Text.UTF8Encoding $false)); $texte = $nouveau }
}
$cfg = $texte | ConvertFrom-Json
$C = @{}
$cfg.PSObject.Properties | Where-Object { $_.Name -notlike '_*' } | ForEach-Object { $C[$_.Name] = $_.Value }
if ($Base -and $Essai) { $C['base'] = $Base }
for ($i = 0; $i -lt 10; $i++) {
    foreach ($k in @($C.Keys)) {
        if ($C[$k] -is [string]) { $C[$k] = [regex]::Replace($C[$k], '\$\{(\w+)\}', { param($m) if ($C.ContainsKey($m.Groups[1].Value)) { $C[$m.Groups[1].Value] } else { $m.Value } }) }
    }
}
Dire "Tout sera rangé dans : $($C.base)"
if (-not $Essai) { New-Item -ItemType Directory -Force $C.base, $C.local, $C.projets | Out-Null }

# ---------------------------------------------------------------- 2. carte graphique et disque
Titre "2. Carte graphique et place sur le disque"
$smi = Get-Command nvidia-smi -ErrorAction SilentlyContinue
$vram = 0
if ($smi) {
    $ligne = (& nvidia-smi --query-gpu=name,memory.total --format=csv,noheader,nounits | Select-Object -First 1)
    $nomCarte = ($ligne -split ',')[0].Trim()
    $vram = [math]::Round([double](($ligne -split ',')[1]) / 1024)
    Bien "$nomCarte, $vram Go"
    if ($vram -lt 11) { Attention "Moins de 11 Go : l'Atelier marchera, mais lentement, et certains moteurs seront grisés." }
    else { Dire "L'Atelier se règle tout seul sur cette carte. Les moteurs trop gros pour elle restent grisés." }
} else {
    Attention "Aucune carte NVIDIA trouvée (ou pilote absent). Pilote officiel : https://www.nvidia.com/fr-fr/drivers/"
    Noter 'Carte graphique' 'manque' 'pilote NVIDIA à installer'
}
# Ce qui est déjà installé (essai du PC du 04/12 : l'installeur annonçait 60 Go de modèles et 40 Go d'environnements
# sur un PC où tout était là). Même règle que dans installer.ps1 : ce qui est là est gardé, jamais copié en double.
$venvs = @(Get-ChildItem $ICI -Filter 'requirements_*.txt' | ForEach-Object { $_.BaseName -replace '^requirements_', '' })
function Venv-Present($v) {
    $d = if ($v -eq 'venv_outils') { Join-Path $C.base 'venv' } else { Join-Path $C.local $v }
    return ((Test-Path (Join-Path $d 'Scripts\python.exe')) -and -not (Test-Path (Join-Path $d 'atelier_installation_en_cours.txt')))
}
function Poids-Present($w) {
    if ($w.dossier -eq 'local') {
        $d = $w.vers.Replace('${local}', $C.local)
        if (-not (Test-Path $d)) { return $false }
        return [bool](Get-ChildItem $d -Recurse -File -ErrorAction SilentlyContinue | Where-Object { $_.Length -gt 1MB } | Select-Object -First 1)
    }
    $hub = if ($w.dossier -eq 'cache') { Join-Path $C.local 'modeles_hf' } elseif ($env:HF_HUB_CACHE) { $env:HF_HUB_CACHE } elseif ($env:HF_HOME) { Join-Path $env:HF_HOME 'hub' } else { Join-Path $env:USERPROFILE '.cache\huggingface\hub' }
    $instantanes = Join-Path $hub ('models--' + ($w.depot -replace '/', '--') + '\snapshots')
    if (-not (Test-Path $instantanes)) { return $false }
    $fichiers = @(Get-ChildItem $instantanes -Recurse -File -ErrorAction SilentlyContinue | ForEach-Object { $_.Name })
    if ($w.motifs) { foreach ($m in $w.motifs) { if ($fichiers -notcontains $m) { return $false } }; return $true }
    return ($fichiers.Count -gt 0)
}
$venvsLa = @($venvs | Where-Object { Venv-Present $_ })
$venvsManquants = @($venvs | Where-Object { -not (Venv-Present $_) })
$poidsTous = @((Get-Content (Join-Path $ICI 'poids.json') -Raw -Encoding utf8 | ConvertFrom-Json).poids)
$poidsLa = @($poidsTous | Where-Object { Poids-Present $_ })
$poidsManquants = @($poidsTous | Where-Object { -not (Poids-Present $_) })
if ($Reparer) { $venvsManquants = $venvs; $venvsLa = @() }
# Place qu'il faut encore : environ 60 Go pour tous les modèles et 50 Go pour tous les outils, au prorata de ce qui manque.
$besoin = [math]::Ceiling(50 * $venvsManquants.Count / [math]::Max(1, $venvs.Count))
if (-not $SansPoids) { $besoin += [math]::Ceiling(60 * $poidsManquants.Count / [math]::Max(1, $poidsTous.Count)) }
$lecteur = (Split-Path $C.base -Qualifier)
$libre = 0
try { $libre = [math]::Round((Get-PSDrive ($lecteur.TrimEnd(':'))).Free / 1GB) } catch { }
if ($libre -and $besoin -and $libre -lt $besoin) { Attention "Il reste $libre Go sur $lecteur. Il en faut environ $besoin pour ce qui manque." ; Noter 'Disque' 'attention' "$libre Go libres sur $lecteur" }
elseif ($libre) { Bien "$libre Go libres sur $lecteur" }

# ---------------------------------------------------------------- 3. ce qui manque sur le PC
Titre "3. Programmes nécessaires"
function Blender-Trouve {
    if ($C.blender -and (Test-Path $C.blender)) { return $C.blender }
    $b = Get-ChildItem "$env:ProgramFiles\Blender Foundation" -Filter blender.exe -Recurse -ErrorAction SilentlyContinue | Sort-Object FullName -Descending | Select-Object -First 1
    if ($b) { return $b.FullName }
    return ''
}
function Etat-Prerequis {
    $py = Get-Command python -ErrorAction SilentlyContinue
    $pyver = if ($py) { (& python --version 2>&1) -replace 'Python ', '' } else { '' }
    $vswhere = "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer\vswhere.exe"
    $vs = if (Test-Path $vswhere) { & $vswhere -latest -products * -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath } else { '' }
    return @(
        @{ Nom = 'Python 3.12'; Ok = ($pyver -like '3.12*'); Winget = 'Python.Python.3.12'; Plus = @(); Lien = 'https://www.python.org/downloads/windows/'; Taille = '30 Mo' },
        @{ Nom = 'Git'; Ok = [bool](Get-Command git -ErrorAction SilentlyContinue); Winget = 'Git.Git'; Plus = @(); Lien = 'https://git-scm.com/download/win'; Taille = '60 Mo' },
        @{ Nom = 'Blender'; Ok = [bool](Blender-Trouve); Winget = 'BlenderFoundation.Blender'; Plus = @(); Lien = 'https://www.blender.org/download/'; Taille = '400 Mo' },
        @{ Nom = 'Outils de compilation Visual Studio 2022 (C++)'; Ok = [bool]$vs; Winget = 'Microsoft.VisualStudio.2022.BuildTools'
           Plus = @('--override', '--add Microsoft.VisualStudio.Workload.VCTools --includeRecommended --passive --wait --norestart'); Lien = 'https://visualstudio.microsoft.com/fr/visual-cpp-build-tools/'; Taille = '7 Go' },
        @{ Nom = 'CUDA Toolkit 12.8'; Ok = (Test-Path 'C:\Program Files\NVIDIA GPU Computing Toolkit\CUDA\v12.8\bin\nvcc.exe'); Winget = 'Nvidia.CUDA'
           Plus = @('--version', '12.8'); Lien = 'https://developer.nvidia.com/cuda-12-8-1-download-archive'; Taille = '3 Go' }
    )
}
$prerequis = Etat-Prerequis
$manquants = @($prerequis | Where-Object { -not $_.Ok })
foreach ($p in $prerequis) { if ($p.Ok) { Bien $p.Nom } else { Attention "$($p.Nom) : absent" } }
$winget = Get-Command winget -ErrorAction SilentlyContinue
if ($manquants.Count -and -not $winget) { Attention "winget (l'installeur de Windows) est absent : installe « App Installer » depuis le Microsoft Store, puis relance." }

# ---------------------------------------------------------------- 4. accord, une seule fois
Titre "4. Ce qui va se passer"
foreach ($p in $manquants) { Dire "- installer $($p.Nom) (environ $($p.Taille))" }
if ($venvsLa.Count) { Dire "- garder tels quels les $($venvsLa.Count) environnements Python déjà installés (rien n'est refait)" }
if ($venvsManquants.Count -eq $venvs.Count) { Dire "- créer les environnements Python de l'Atelier (environ 40 Go)" }
elseif ($venvsManquants.Count) { Dire "- créer les $($venvsManquants.Count) environnements Python qui manquent : $($venvsManquants -join ', ')" }
Dire "- récupérer le code des outils sur leurs dépôts officiels"
if (-not $SansPoids) {
    if ($poidsLa.Count) { Dire "- réutiliser les $($poidsLa.Count) modèles d'IA déjà téléchargés (aucune deuxième copie, aucun nouveau téléchargement)" }
    if ($poidsManquants.Count -eq $poidsTous.Count) { Dire "- télécharger les modèles d'IA depuis Hugging Face (environ 60 Go, plusieurs heures selon la connexion)" }
    elseif ($poidsManquants.Count) { Dire "- télécharger les $($poidsManquants.Count) modèles d'IA qui manquent : $(($poidsManquants | ForEach-Object { $_.depot }) -join ', ')" }
}
if ($besoin) { Dire "Place qu'il faut encore sur le disque : environ $besoin Go." } else { Dire "Aucun gros téléchargement : tout ce qui pèse lourd est déjà là." }
Dire "- créer le raccourci « Atelier IA » sur le Bureau"
Dire "Rien de payant. Les moteurs préparés pour une carte plus grande ne sont pas installés."
if ($Essai) { Write-Host ""; Attention "Fin du mode essai : rien n'a été fait."; return }
if (-not $Oui) {
    $r = Read-Host "`nOn y va ? (O = oui, N = non)"
    if ($r -notmatch '^[oOyY]') { Write-Host "Installation annulée : rien n'a été modifié."; try { Stop-Transcript | Out-Null } catch { }; return }
}

# ---------------------------------------------------------------- 3 bis. installation de ce qui manque
if ($manquants.Count -and $winget) {
    Titre "Installation des programmes manquants"
    foreach ($p in $manquants) {
        Dire "$($p.Nom)…"
        try {
            $arguments = @('install', '--id', $p.Winget, '-e', '--accept-package-agreements', '--accept-source-agreements') + $p.Plus
            & winget @arguments | Out-Host
        } catch { Attention "winget a échoué pour $($p.Nom) : $($_.Exception.Message)" }
    }
    # Les programmes fraîchement installés ne sont pas encore dans le PATH de cette fenêtre.
    $env:Path = [Environment]::GetEnvironmentVariable('Path', 'Machine') + ';' + [Environment]::GetEnvironmentVariable('Path', 'User')
    foreach ($p in (Etat-Prerequis)) {
        if ($p.Ok) { Noter $p.Nom 'ok' '' } else { Attention "$($p.Nom) manque encore. À installer à la main : $($p.Lien)"; Noter $p.Nom 'manque' $p.Lien }
    }
}
$blender = Blender-Trouve
if ($blender -and $blender -ne $C.blender) {
    $texte = Get-Content $CONFIG -Raw -Encoding utf8
    $ecrit = $blender.Replace('\', '\\')
    $texte = [regex]::Replace($texte, '("blender"\s*:\s*")[^"]*(")', { param($m) $m.Groups[1].Value + $ecrit + $m.Groups[2].Value })
    [IO.File]::WriteAllText($CONFIG, $texte, (New-Object Text.UTF8Encoding $false))
    Bien "Blender trouvé : $blender (écrit dans config.json)"
}

# ---------------------------------------------------------------- 5. jeton Hugging Face
Titre "5. Jeton Hugging Face"
if (Test-Path $C.jeton_hf_fichier) { Bien "Jeton déjà en place (non affiché)." }
elseif ($SansPoids) { Dire "Pas de téléchargement de modèles demandé : le jeton n'est pas nécessaire maintenant." }
else {
    Dire "Trois modèles demandent un compte Hugging Face gratuit et un jeton (une sorte de mot de passe)."
    Dire "1. Crée un jeton de type « Read » ici : https://huggingface.co/settings/tokens"
    Dire "2. Accepte la licence sur la page de chaque modèle marqué « jeton » dans installation\poids.json."
    if (-not $Oui) {
        try { Start-Process 'https://huggingface.co/settings/tokens' } catch { }
        $secret = Read-Host "Colle ton jeton ici puis Entrée (il ne s'affiche pas ; Entrée seule = plus tard)" -AsSecureString
        $clair = [Runtime.InteropServices.Marshal]::PtrToStringAuto([Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret))
        if ($clair) {
            New-Item -ItemType Directory -Force (Split-Path $C.jeton_hf_fichier) | Out-Null
            [IO.File]::WriteAllText($C.jeton_hf_fichier, $clair.Trim(), (New-Object Text.UTF8Encoding $false))
            $clair = $null
            Bien "Jeton enregistré dans $($C.jeton_hf_fichier)"
        }
    }
    if (-not (Test-Path $C.jeton_hf_fichier)) { Attention "Pas de jeton : les modèles qui en demandent un seront sautés. Relance l'installeur quand tu l'auras."; Noter 'Jeton Hugging Face' 'manque' 'trois modèles seront sautés' }
}

# ---------------------------------------------------------------- 6. installation, étape par étape
$installer = Join-Path $ICI 'installer.ps1'
function Etape($nom, [string[]]$sauter) {
    Titre $nom
    try {
        $p = @{}
        foreach ($s in $sauter) { $p[$s] = $true }
        if ($Reparer) { $p['Reparer'] = $true }
        & $installer @p
        Bien "$nom : fait"
        Noter $nom 'ok' ''
    } catch {
        Attention "$nom : raté ($($_.Exception.Message)). Les autres étapes continuent."
        Noter $nom 'raté' $_.Exception.Message
    }
}
if ($venvsManquants.Count) { Etape "6a. Environnements Python" @('SansCode', 'SansPoids', 'SansRaccourcis') }
else { Titre "6a. Environnements Python"; Bien "Déjà installés : gardés tels quels."; Noter "6a. Environnements Python" 'ok' 'déjà installés' }
Etape "6b. Code des outils et extensions" @('SansVenv', 'SansPoids', 'SansRaccourcis')
if (-not $SansPoids) {
    if ($poidsManquants.Count -or $Reparer) { Etape "6c. Modèles d'IA (le plus long)" @('SansVenv', 'SansCode', 'SansRaccourcis') }
    else { Titre "6c. Modèles d'IA"; Bien "Déjà téléchargés : réutilisés, rien n'est copié."; Noter "6c. Modèles d'IA" 'ok' 'déjà téléchargés' }
}
Etape "6d. Raccourci du Bureau" @('SansVenv', 'SansCode', 'SansPoids')

# ---------------------------------------------------------------- 7. démarrage et vérification
Titre "7. Démarrage de l'Atelier"
$python = $C.python_serveur
$adresse = "http://$($C.hote):$($C.port)"
if (Test-Path $python) {
    try {
        & $python (Join-Path $ATELIER 'atelier.py') demarrer | Out-Null
        $ok = $false
        for ($i = 0; $i -lt 40 -and -not $ok; $i++) {
            try { $ok = (Invoke-RestMethod "$adresse/api/sante" -TimeoutSec 3).ok } catch { Start-Sleep -Seconds 2 }
        }
        if ($ok) {
            Bien "L'Atelier répond : $adresse/accueil"
            Noter "Démarrage de l'Atelier" 'ok' "$adresse/accueil"
            if (-not $SansOuvrir) { Start-Process "$adresse/accueil" }
        } else { Attention "L'Atelier n'a pas répondu. Lance lancer_atelier.bat pour voir l'erreur."; Noter "Démarrage de l'Atelier" 'raté' 'pas de réponse' }
    } catch { Attention "Démarrage raté : $($_.Exception.Message)"; Noter "Démarrage de l'Atelier" 'raté' $_.Exception.Message }
} else { Attention "Python du serveur introuvable ($python) : l'étape 6a n'a pas abouti."; Noter "Démarrage de l'Atelier" 'raté' 'environnement Python absent' }

# ---------------------------------------------------------------- bilan
Titre "Bilan"
$bilan | Format-Table -AutoSize -Wrap | Out-Host
$rates = @($bilan | Where-Object { $_.Etat -ne 'ok' })
if ($rates.Count) { Attention "$($rates.Count) point(s) à reprendre. Corrige ce qui est indiqué puis relance l'installeur : il ne refait que ce qui manque." }
else { Write-Host "Tout est installé. Le raccourci « Atelier IA » est sur le Bureau." -ForegroundColor Green }
try { Stop-Transcript | Out-Null } catch { }
