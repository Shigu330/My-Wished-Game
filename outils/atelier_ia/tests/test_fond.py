"""L'Atelier en arrière-plan, sans fenêtre console (demande de jonathan, P-117) : il se lance caché, ce qu'il écrit
va dans un journal lisible depuis le site, et une icône près de l'horloge (PowerShell) permet de l'ouvrir, de voir son
état et de l'arrêter."""
import glob
import os
import shutil
import subprocess

import pytest

from conftest import ATELIER

PAGE = {"origine": "page"}


def test_journal_du_serveur_lisible_depuis_le_site(atelier):
    """Ce que montrait la fenêtre noire (démarrage, erreurs) se lit dans la page « Journal »."""
    t = atelier.demander("image", **PAGE, titre="lanterne cassée", params={"description": "panne simulée"})
    assert t["etat"] == "échec"
    j = atelier.appel("GET", "/api/journal?lignes=200")
    assert "=== Atelier démarré ===" in j["texte"]
    ligne = next(l for l in j["texte"].splitlines() if f"demande {t['id']}" in l)
    assert "ÉCHEC" in ligne and "lanterne cassée" in ligne and "le moteur d'images a planté" in ligne
    assert ligne.startswith("[20"), "chaque ligne du journal porte sa date"
    assert j["echecs"][0]["id"] == t["id"] and "a planté" in j["echecs"][0]["message"], "le plus récent d'abord"
    assert os.path.samefile(j["fichier"], os.path.join(atelier.projets, "atelier_serveur.log"))
    assert atelier.appel("GET", "/api/sante")["dernier_echec"]["id"] == t["id"], "l'icône s'en sert pour prévenir"
    page = atelier.page("/journal")
    assert "Journal de l'Atelier" in page and "/api/journal" in page
    assert 'href="/journal"' in atelier.page("/tableau"), "le tableau de bord mène au journal"


def test_demarrer_en_arriere_plan(atelier_neuf):
    """« atelier.py demarrer » (ce que fait l'icône) lance l'Atelier détaché, sans fenêtre, et rend la main."""
    a = atelier_neuf()
    try:
        code, r, err = a.cli("demarrer")
        assert code == 0 and r["ok"], err
        code, r2, _ = a.cli("demarrer")
        assert code == 0 and r2["ok"], "déjà en marche : rien de plus à faire"
        assert a.reussir("bruitage", **PAGE, params={"description": "ok", "duree": 1})
        with open(os.path.join(a.projets, "atelier_serveur.log"), encoding="utf-8") as f:
            assert f.read().count("=== Atelier démarré ===") == 1, "un seul Atelier a démarré"
    finally:
        code, r, err = a.cli("arreter", "--maintenant", "--attendre")
    assert code == 0, err
    with pytest.raises(OSError):
        a.appel("GET", "/api/sante", delai=2)


def test_lanceur_sans_fenetre():
    """Le raccourci passe par lancer_atelier.vbs : fenêtre cachée (style 0) et icône, plus de console visible."""
    with open(os.path.join(ATELIER, "lancer_atelier.vbs"), encoding="ascii") as f:
        vbs = f.read()
    assert "atelier_icone.ps1" in vbs and "-WindowStyle Hidden" in vbs and vbs.rstrip().endswith(", 0, False")
    assert "lancer_atelier.bat" not in vbs.split("Set sh")[1], "le lanceur n'ouvre plus la console"
    with open(os.path.join(ATELIER, "atelier_icone.ps1"), "rb") as f:
        icone = f.read()
    assert icone.startswith(b"\xef\xbb\xbf"), "PowerShell 5 ne lit les accents qu'avec la marque UTF-8 (BOM)"
    texte = icone.decode("utf-8-sig")
    for attendu in ("NotifyIcon", "api/sante", "api/arret", "'demarrer'", "journal", "Startup"):
        assert attendu in texte, attendu


def test_scripts_powershell_sans_erreur_de_syntaxe():
    """PowerShell analyse chaque script de l'Atelier sans erreur (sur GitHub : Windows et Linux)."""
    powershell = shutil.which("powershell") or shutil.which("pwsh")
    if not powershell:
        pytest.skip("PowerShell n'est pas installé sur cette machine")
    scripts = sorted(glob.glob(os.path.join(ATELIER, "*.ps1")) + glob.glob(os.path.join(ATELIER, "installation", "*.ps1")))
    assert len(scripts) >= 4
    for script in scripts:
        commande = ("$e = $null; [void][System.Management.Automation.Language.Parser]::ParseFile($args[0], [ref]$null, "
                    "[ref]$e); if ($e.Count) { $e | ForEach-Object { Write-Output $_.ToString() }; exit 1 }")
        r = subprocess.run([powershell, "-NoProfile", "-NonInteractive", "-Command", f"& {{ {commande} }} '{script}'"],
                           capture_output=True, text=True, timeout=120)
        assert r.returncode == 0, f"{os.path.basename(script)} : {r.stdout}{r.stderr}"
