<#
Exporte l'Atelier IA pour le reprendre sur un autre PC (avec installer.ps1 là-bas).

  atelier_ia_<date>.zip            code, config.json, modeles.json, installation\ (requirements figés, poids.json,
                                   correctifs), et pour chaque projet : projet.json, prompts, validation, historique,
                                   tableau.json, catalogues 3D et audio, orientations
  atelier_ia_resultats_<date>.zip  (facultatif, -AvecResultats) les résultats des projets (images, modèles, sons)
Jamais de poids de modèles (ils se retéléchargent), jamais le jeton Hugging Face.
Usage : powershell -ExecutionPolicy Bypass -File exporter.ps1 [-Destination dossier] [-AvecResultats]
#>
param([string]$Destination = [Environment]::GetFolderPath('Desktop'), [switch]$AvecResultats)
$ErrorActionPreference = 'Stop'
$ATELIER = Split-Path $PSScriptRoot -Parent
$cfg = Get-Content (Join-Path $ATELIER 'config.json') -Raw -Encoding utf8 | ConvertFrom-Json
$base = $cfg.base; $projets = $cfg.projets -replace '\$\{base\}', $base; $nuit = $cfg.nuit -replace '\$\{base\}', $base
$date = Get-Date -Format 'yyyy-MM-dd'
$tmp = Join-Path $env:TEMP "atelier_export_$date"
if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
New-Item -ItemType Directory -Force "$tmp\atelier", "$tmp\projets", "$tmp\donnees_jeu" | Out-Null

# Code et configuration (sans caches ni anciennes versions).
robocopy $ATELIER "$tmp\atelier" /E /XD __pycache__ /XF *_ancien.py *.pyc *.log *.err atelier_log.txt | Out-Null
# Données de chaque projet (petits fichiers JSON seulement).
Get-ChildItem $projets -Directory | ForEach-Object {
    $d = New-Item -ItemType Directory -Force (Join-Path "$tmp\projets" $_.Name)
    Get-ChildItem $_.FullName -File -Filter *.json | Copy-Item -Destination $d
}
Copy-Item (Join-Path $projets 'file.json') "$tmp\projets\" -ErrorAction SilentlyContinue
# Données du projet Pacte de Cendre rangées dans nuit_3d (prompts, validation, catalogues, orientations, boîtes).
foreach ($f in 'prompts.json', 'prompts_origine.json', 'validation.json', 'orientations.json', 'orientations_manuelles.json',
               'boites.json', 'perf.json', 'modeles\catalogue.json', 'audio\catalogue_audio.json', 'file_nuit.json',
               'file_legendaires.json') {
    $s = Join-Path $nuit $f
    if (Test-Path $s) { $c = Join-Path "$tmp\donnees_jeu" $f; New-Item -ItemType Directory -Force (Split-Path $c) | Out-Null; Copy-Item $s $c }
}
# Squelettes Quaternius (CC0) et script de rig.
$rig = $cfg.rig -replace '\$\{base\}', $base
New-Item -ItemType Directory -Force "$tmp\rig" | Out-Null
Get-ChildItem $rig -File | Where-Object { $_.Name -like '*_copie.glb' -or $_.Name -eq 'rigger.py' } | Copy-Item -Destination "$tmp\rig"
# Manifeste : d'où viennent les chemins (le PC d'arrivée les réécrit s'il range ailleurs).
@{ base = $base; nuit = $nuit; projets = $projets; date = $date; carte = ((nvidia-smi --query-gpu=name,memory.total --format=csv,noheader) -join ' ') } |
    ConvertTo-Json | Set-Content "$tmp\manifeste.json" -Encoding utf8
$zip = Join-Path $Destination "atelier_ia_$date.zip"
Compress-Archive -Path "$tmp\*" -DestinationPath $zip -Force
Write-Host "Archive du code et des réglages : $zip ($([math]::Round((Get-Item $zip).Length / 1MB, 1)) Mo)"

if ($AvecResultats) {
    $zr = Join-Path $Destination "atelier_ia_resultats_$date.zip"
    $sources = @(Get-ChildItem $projets -Directory | ForEach-Object { Join-Path $_.FullName 'resultats' } | Where-Object { Test-Path $_ })
    $sources += @('atelier', 'modeles', 'audio', 'images', 'miniatures') | ForEach-Object { Join-Path $nuit $_ } | Where-Object { Test-Path $_ }
    Compress-Archive -Path $sources -DestinationPath $zr -Force
    Write-Host "Archive des résultats : $zr ($([math]::Round((Get-Item $zr).Length / 1MB, 1)) Mo)"
}
Remove-Item $tmp -Recurse -Force
