<#
Fabrique l'installeur de l'Atelier IA en UN fichier, rangé directement à la racine du OneDrive :

  AtelierIA_Installeur.exe   double-clic : il se déballe dans C:\AtelierIA et lance installer_complet.ps1
  AtelierIA_Installeur.zip   la même chose en archive (si l'exe ne peut pas être fabriqué, ou si Windows le bloque) :
                             on la décompresse puis on double-clique sur INSTALLER.cmd

L'exe est fait avec IExpress, un outil fourni avec Windows (rien à télécharger). Il n'est pas signé : au premier
lancement, Windows peut afficher « Windows a protégé votre ordinateur » ; cliquer sur « Informations
complémentaires » puis « Exécuter quand même ».
Dans l'installeur : le code de l'Atelier seulement (quelques Mo). Jamais de modèles (ils se téléchargent pendant
l'installation), jamais le jeton Hugging Face, jamais les résultats ni les tests.

Usage : powershell -ExecutionPolicy Bypass -File fabriquer_installeur.ps1 [-Destination dossier] [-SansExe]
#>
param([string]$Destination = "", [switch]$SansExe)
$ErrorActionPreference = 'Stop'
$ATELIER = Split-Path $PSScriptRoot -Parent
if (-not $Destination) { $Destination = if ($env:OneDrive -and (Test-Path $env:OneDrive)) { $env:OneDrive } else { [Environment]::GetFolderPath('Desktop') } }
$tmp = Join-Path $env:TEMP 'atelier_installeur'
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory -Force "$tmp\contenu\atelier", "$tmp\paquet" | Out-Null

# Le code, sans caches, sans journaux, sans tests, sans le journal d'une installation précédente.
# config.json n'est pas copié : celui d'un Atelier installé porte les chemins et les réglages du PC (vu le 04/12).
robocopy $ATELIER "$tmp\contenu\atelier" /E /XD __pycache__ tests .pytest_cache /XF *.pyc *.log *.err atelier_log.txt journal_installation.txt *_ancien.py config.json | Out-Null
if ($LASTEXITCODE -ge 8) { throw "La copie du code a échoué (robocopy $LASTEXITCODE)." }
# À sa place, celui du dépôt (réglages par défaut), lu par git. Passé par cmd : il écrit les octets tels quels.
$configDefaut = "$tmp\contenu\atelier\config.json"
$git = Get-Command git -ErrorAction SilentlyContinue
if ($git) { cmd /c "git -C `"$ATELIER`" show HEAD:./config.json > `"$configDefaut`" 2>nul" }
if (-not $git -or $LASTEXITCODE -ne 0 -or -not (Test-Path $configDefaut) -or (Get-Item $configDefaut).Length -eq 0) {
    Copy-Item (Join-Path $ATELIER 'config.json') $configDefaut -Force
    Write-Host "  config.json pris tel quel (pas de dépôt git ici) : fabrique l'installeur depuis un code propre, jamais depuis l'Atelier installé." -ForegroundColor Yellow
}
Copy-Item (Join-Path $PSScriptRoot 'INSTALLER.cmd') "$tmp\contenu\INSTALLER.cmd"

# Contrôle : aucun secret ni poids de modèle ne doit partir.
$interdits = Get-ChildItem "$tmp\contenu" -Recurse -File | Where-Object { $_.Name -match 'hf_token|\.safetensors$|\.gguf$|\.ckpt$' }
if ($interdits) { throw "Fichiers à ne jamais distribuer trouvés : $($interdits.Name -join ', ')" }

function Ranger($fichier, $nom) {
    # Copie par un fichier provisoire renommé : OneDrive ne synchronise jamais un fichier à moitié écrit.
    $cible = Join-Path $Destination $nom
    $provisoire = "$cible.tmp"
    Copy-Item $fichier $provisoire -Force
    Move-Item $provisoire $cible -Force
    $h = (Get-FileHash $cible -Algorithm SHA256).Hash.Substring(0, 12)
    Write-Host "  [ok] $cible ($([math]::Round((Get-Item $cible).Length / 1MB, 1)) Mo, empreinte $h)" -ForegroundColor Green
}

Write-Host "Archive…"
$zip = Join-Path $tmp 'AtelierIA_Installeur.zip'
Compress-Archive -Path "$tmp\contenu\*" -DestinationPath $zip -Force
Ranger $zip 'AtelierIA_Installeur.zip'

if (-not $SansExe) {
    $iexpress = Join-Path $env:SystemRoot 'System32\iexpress.exe'
    if (-not (Test-Path $iexpress)) { Write-Host "  IExpress est absent de ce Windows : seule l'archive .zip est faite." -ForegroundColor Yellow }
    else {
        Write-Host "Exécutable…"
        Copy-Item $zip "$tmp\paquet\atelier.zip"
        # Lanceur exécuté par l'exe : il déballe l'archive puis passe la main à l'installeur complet.
        $lanceur = @(
            '@echo off',
            'title Installation de l''Atelier IA',
            'set "CIBLE=%SystemDrive%\AtelierIA"',
            'echo Preparation de l''installation dans %CIBLE% ...',
            'powershell -NoProfile -ExecutionPolicy Bypass -Command "New-Item -ItemType Directory -Force ''%CIBLE%\local'' | Out-Null; Expand-Archive -Force ''%~dp0atelier.zip'' ''%CIBLE%\local''"',
            'powershell -NoProfile -ExecutionPolicy Bypass -File "%CIBLE%\local\atelier\installation\installer_complet.ps1" -Base "%CIBLE%"',
            'pause'
        )
        [IO.File]::WriteAllLines("$tmp\paquet\lancer.cmd", $lanceur, [Text.Encoding]::ASCII)
        $exe = Join-Path $tmp 'AtelierIA_Installeur.exe'
        $sed = @"
[Version]
Class=IEXPRESS
SEDVersion=3
[Options]
PackagePurpose=InstallApp
ShowInstallProgramWindow=0
HideExtractAnimation=1
UseLongFileName=1
InsideCompressed=0
CAB_FixedSize=0
CAB_ResvCodeSigning=0
RebootMode=N
InstallPrompt=%InstallPrompt%
DisplayLicense=%DisplayLicense%
FinishMessage=%FinishMessage%
TargetName=%TargetName%
FriendlyName=%FriendlyName%
AppLaunched=%AppLaunched%
PostInstallCmd=%PostInstallCmd%
AdminQuietInstCmd=%AdminQuietInstCmd%
UserQuietInstCmd=%UserQuietInstCmd%
SourceFiles=SourceFiles
[Strings]
InstallPrompt=
DisplayLicense=
FinishMessage=
TargetName=$exe
FriendlyName=Atelier IA
AppLaunched=cmd /c lancer.cmd
PostInstallCmd=<None>
AdminQuietInstCmd=
UserQuietInstCmd=
FILE0="atelier.zip"
FILE1="lancer.cmd"
[SourceFiles]
SourceFiles0=$tmp\paquet\
[SourceFiles0]
%FILE0%=
%FILE1%=
"@
        $fichierSed = Join-Path $tmp 'installeur.sed'
        [IO.File]::WriteAllText($fichierSed, $sed, [Text.Encoding]::Default)
        # Le chemin seul : des guillemets en plus font échouer IExpress (code 1, vu sur le PC le 04/12).
        Start-Process $iexpress -ArgumentList '/N', '/Q', "$fichierSed" -Wait
        if (Test-Path $exe) { Ranger $exe 'AtelierIA_Installeur.exe' }
        else { Write-Host "  IExpress n'a pas produit l'exe : l'archive .zip reste utilisable." -ForegroundColor Yellow }
    }
}
Remove-Item $tmp -Recurse -Force
Write-Host "`nInstalleur prêt dans : $Destination"
