# Ouvre l'Atelier IA : lance l'icône près de l'horloge et le serveur (sans fenêtre) s'ils ne tournent pas, puis une
# nouvelle fenêtre Firefox (le navigateur de jonathan) sur http://127.0.0.1:7860. Le serveur s'arrête seul après
# 10 min sans page ouverte ni travail (atelier.py) ; l'icône reste et le relance d'un double-clic.
$cfg = Get-Content (Join-Path $PSScriptRoot 'config.json') -Raw -Encoding utf8 | ConvertFrom-Json
$adresse = "http://$($cfg.hote):$($cfg.port)/"
function EnMarche { try { (Invoke-WebRequest ($adresse + 'api/sante') -UseBasicParsing -TimeoutSec 2).StatusCode -eq 200 } catch { $false } }
Start-Process -FilePath 'wscript.exe' -ArgumentList "`"$PSScriptRoot\lancer_atelier.vbs`""  # icône (une seule) + serveur
if (-not (EnMarche)) {
    for ($i = 0; $i -lt 90 -and -not (EnMarche); $i++) { Start-Sleep -Milliseconds 700 }
}
$firefox = @("$env:ProgramFiles\Mozilla Firefox\firefox.exe", "${env:ProgramFiles(x86)}\Mozilla Firefox\firefox.exe") | Where-Object { Test-Path $_ } | Select-Object -First 1
if ($firefox) { Start-Process -FilePath $firefox -ArgumentList '-new-window', $adresse } else { Start-Process $adresse }
