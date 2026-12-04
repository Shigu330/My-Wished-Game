# Icône de l'Atelier IA près de l'horloge : l'Atelier tourne en arrière-plan, sans fenêtre.
#   double-clic : ouvrir le site · clic droit : état, journal, redémarrer, arrêter, lancer à l'ouverture de Windows.
# Lancé sans fenêtre par lancer_atelier.vbs (raccourci du Bureau, ouverture de Windows). Rien à installer : tout est
# dans Windows (PowerShell et Windows Forms). L'icône ne fait que parler à l'Atelier (atelier.py et son API).
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ici = $PSScriptRoot
$cfg = Get-Content (Join-Path $ici 'config.json') -Raw -Encoding utf8 | ConvertFrom-Json
$adresse = "http://$($cfg.hote):$($cfg.port)/"

function Resoudre([string]$valeur) {
    # config.json : ${nom} reprend la valeur d'une autre clé (comme noyau/config.py).
    for ($i = 0; $i -lt 10 -and $valeur -match '\$\{(\w+)\}'; $i++) {
        $valeur = $valeur.Replace($Matches[0], [string]$cfg.($Matches[1]))
    }
    return $valeur
}
$python = Resoudre ([string]$cfg.python_serveur)
if (-not ($python -and (Test-Path $python))) { $python = Join-Path $ici '..\venv_flux\Scripts\python.exe' }
if (-not (Test-Path $python)) { $python = 'python.exe' }

function Sante {
    try { return Invoke-RestMethod ($adresse + 'api/sante') -TimeoutSec 2 } catch { return $null }
}
function Demarrer {
    # « atelier.py demarrer » lance le serveur sans fenêtre s'il ne tourne pas (et ne fait rien sinon).
    Start-Process -FilePath $python -ArgumentList ('"' + (Join-Path $ici 'atelier.py') + '"'), 'demarrer' `
        -WorkingDirectory $ici -WindowStyle Hidden
}
function Ouvrir([string]$page) {
    $cible = $adresse + $page
    $firefox = @("$env:ProgramFiles\Mozilla Firefox\firefox.exe", "${env:ProgramFiles(x86)}\Mozilla Firefox\firefox.exe") |
        Where-Object { Test-Path $_ } | Select-Object -First 1
    if ($firefox) { Start-Process -FilePath $firefox -ArgumentList '-new-window', $cible } else { Start-Process $cible }
}
function Demander([string]$corps) {
    try {
        Invoke-RestMethod ($adresse + 'api/arret') -Method Post -ContentType 'application/json' -Body $corps -TimeoutSec 5 | Out-Null
    } catch { }
}

# Une seule icône à la fois. Relancée alors qu'elle existe déjà (raccourci du Bureau) : on s'assure seulement que
# l'Atelier tourne, puis on laisse la première icône en place.
$nouvelle = $false
$verrou = New-Object System.Threading.Mutex($true, 'Local\AtelierIA_Icone', [ref]$nouvelle)
if (-not $nouvelle) {
    if (-not (Sante)) { Demarrer }
    exit 0
}

$fichierIcone = Join-Path $ici 'statique\favicon.ico'
$icone = New-Object System.Windows.Forms.NotifyIcon
if (Test-Path $fichierIcone) { $icone.Icon = New-Object System.Drawing.Icon $fichierIcone }
else { $icone.Icon = [System.Drawing.SystemIcons]::Application }
$icone.Text = 'Atelier IA'
$icone.Visible = $true

$menu = New-Object System.Windows.Forms.ContextMenuStrip
$mOuvrir = $menu.Items.Add("Ouvrir l'Atelier")
$mOuvrir.Font = New-Object System.Drawing.Font($mOuvrir.Font, [System.Drawing.FontStyle]::Bold)
$mEtat = $menu.Items.Add('État : …')
$mEtat.Enabled = $false
[void]$menu.Items.Add('-')
$mJournal = $menu.Items.Add('Journal et erreurs')
$mRedemarrer = $menu.Items.Add("Redémarrer l'Atelier (après les travaux en cours)")
$mArreter = $menu.Items.Add("Arrêter l'Atelier (après les travaux en cours)")
[void]$menu.Items.Add('-')
$mAuto = $menu.Items.Add("Lancer à l'ouverture de Windows")
$mQuitter = $menu.Items.Add("Retirer l'icône (l'Atelier continue)")
$icone.ContextMenuStrip = $menu

$raccourci = Join-Path ([Environment]::GetFolderPath('Startup')) 'Atelier IA.lnk'
$mAuto.Checked = Test-Path $raccourci

$script:dernierEchec = $null
$script:premierPassage = $true
$script:demarrageDemande = $false

function Rafraichir {
    $s = Sante
    if (-not $s) {
        if ($script:demarrageDemande) { $texte = 'démarrage en cours…' } else { $texte = 'arrêté ou en veille (double-clic pour le lancer)' }
        $mRedemarrer.Enabled = $false; $mArreter.Enabled = $false
    } else {
        $script:demarrageDemande = $false
        $enCours = @($s.travaux_en_cours).Count
        if ($s.arret) { $texte = "arrêt demandé, $enCours travail(aux) à finir" }
        elseif ($enCours -or $s.en_attente) { $texte = "$enCours en cours, $($s.en_attente) en attente" }
        else { $texte = 'en marche, au repos' }
        $mRedemarrer.Enabled = $true; $mArreter.Enabled = $true
        $echec = $s.dernier_echec
        if ($echec -and $echec.id -ne $script:dernierEchec) {
            if (-not $script:premierPassage) {
                $icone.ShowBalloonTip(8000, 'Atelier IA : un travail a échoué', [string]$echec.titre, [System.Windows.Forms.ToolTipIcon]::Warning)
            }
            $script:dernierEchec = $echec.id
        }
        $script:premierPassage = $false
    }
    $mEtat.Text = 'État : ' + $texte
    $bulle = 'Atelier IA : ' + $texte
    if ($bulle.Length -gt 63) { $bulle = $bulle.Substring(0, 63) }
    $icone.Text = $bulle
}

function OuvrirSite([string]$page) {
    if (-not (Sante)) {
        Demarrer
        $script:demarrageDemande = $true
        for ($i = 0; $i -lt 120 -and -not (Sante); $i++) { Start-Sleep -Milliseconds 700; [System.Windows.Forms.Application]::DoEvents() }
    }
    Ouvrir $page
}

$mOuvrir.add_Click({ OuvrirSite 'accueil' })
$icone.add_DoubleClick({ OuvrirSite 'accueil' })
$icone.add_BalloonTipClicked({ OuvrirSite 'journal' })
$mJournal.add_Click({ OuvrirSite 'journal' })
$mRedemarrer.add_Click({ Demander '{"mode": "apres", "redemarrer": true}'; Rafraichir })
$mArreter.add_Click({ Demander '{"mode": "apres"}'; Rafraichir })
$mAuto.add_Click({
    if (Test-Path $raccourci) { Remove-Item $raccourci }
    else {
        $l = (New-Object -ComObject WScript.Shell).CreateShortcut($raccourci)
        $l.TargetPath = 'wscript.exe'
        $l.Arguments = '"' + (Join-Path $ici 'lancer_atelier.vbs') + '"'
        $l.IconLocation = $fichierIcone
        $l.WorkingDirectory = $ici
        $l.Save()
    }
    $mAuto.Checked = Test-Path $raccourci
})
$mQuitter.add_Click({ $icone.Visible = $false; [System.Windows.Forms.Application]::Exit() })

$minuteur = New-Object System.Windows.Forms.Timer
$minuteur.Interval = 5000
$minuteur.add_Tick({ Rafraichir })
$minuteur.Start()

if (-not (Sante)) { Demarrer; $script:demarrageDemande = $true }
Rafraichir
try { [System.Windows.Forms.Application]::Run() }
finally { $icone.Visible = $false; $icone.Dispose(); $verrou.ReleaseMutex() }
