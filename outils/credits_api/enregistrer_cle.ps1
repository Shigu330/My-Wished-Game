# Enregistre la clé API Claude sur ce PC, hors du dépôt (P-92).
# Lancer : clic droit > « Exécuter avec PowerShell », puis coller la clé (elle ne s'affiche pas).
# Le fichier va dans %USERPROFILE%\.pacte_de_cendre\credits_api\cle_api.txt, lisible par ce compte seulement.
$dossier = Join-Path $HOME ".pacte_de_cendre\credits_api"
New-Item -ItemType Directory -Force $dossier | Out-Null
$secret = Read-Host "Colle ta clé API Claude (commence par sk-ant-) puis Entrée" -AsSecureString
$cle = [System.Net.NetworkCredential]::new("", $secret).Password.Trim()
if (-not $cle.StartsWith("sk-ant-")) { Write-Host "Ce n'est pas une clé API Claude (elle doit commencer par sk-ant-). Rien n'est enregistré."; Read-Host "Entrée pour fermer"; exit 1 }
$fichier = Join-Path $dossier "cle_api.txt"
Set-Content -Path $fichier -Value $cle -NoNewline -Encoding ascii
icacls $fichier /inheritance:r /grant:r "$($env:USERNAME):(R,W)" | Out-Null
Write-Host "Clé enregistrée dans $fichier"
Read-Host "Entrée pour fermer"
