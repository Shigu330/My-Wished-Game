"""L'installeur complet (installation/installer_complet.ps1, fabriquer_installeur.ps1, INSTALLER.cmd) : ce que les
scripts promettent, vérifié sans Windows. Leur syntaxe PowerShell est analysée par test_fond.py là où PowerShell
existe (vérification GitHub « Tests », PC).

    python -m pytest outils/atelier_ia/tests/test_installeur.py -q"""
import json
import os
import re

from conftest import ATELIER

INSTALLATION = os.path.join(ATELIER, "installation")


def _lire(nom):
    with open(os.path.join(INSTALLATION, nom), "rb") as f:
        return f.read()


def test_les_scripts_se_lisent_sous_powershell_5():
    for nom in ("installer_complet.ps1", "fabriquer_installeur.ps1", "installer.ps1", "exporter.ps1"):
        assert _lire(nom).startswith(b"\xef\xbb\xbf"), f"{nom} : il faut la marque UTF-8 (BOM) pour les accents"
    cmd = _lire("INSTALLER.cmd")
    cmd.decode("ascii")  # cmd.exe : pas d'accents
    assert b"installer_complet.ps1" in cmd and b"-ExecutionPolicy Bypass" in cmd and b"pause" in cmd


def test_l_installeur_demande_l_accord_une_fois_et_sait_ne_rien_faire():
    t = _lire("installer_complet.ps1").decode("utf-8-sig")
    assert t.count("Read-Host \"`nOn y va ?") == 1, "une seule demande d'accord"
    # -Essai s'arrête avant toute installation : avant winget, avant installer.ps1.
    fin_essai = t.index("Fin du mode essai")
    assert fin_essai < t.index("& winget @arguments") and fin_essai < t.index("& $installer @p")
    for promis in ("winget", "Python.Python.3.12", "Git.Git", "BlenderFoundation.Blender", "nvidia-smi",
                   "journal_installation.txt", "api/sante", "/accueil", "Les autres étapes continuent"):
        assert promis in t, promis
    # Les étapes d'installer.ps1 sont lancées une par une, avec des options qui existent.
    options = set(re.findall(r"\[switch\]\$(Sans\w+)", _lire("installer.ps1").decode("utf-8-sig")))
    for demandee in set(re.findall(r"'(Sans\w+)'", t)):
        assert demandee in options, f"installer.ps1 n'a pas l'option -{demandee}"


def test_le_jeton_n_est_jamais_affiche_ni_distribue():
    t = _lire("installer_complet.ps1").decode("utf-8-sig")
    assert "-AsSecureString" in t and "$clair = $null" in t
    assert not re.search(r"Write-Host[^\n]*\$clair|Dire[^\n]*\$clair", t), "le jeton ne s'écrit jamais à l'écran"
    assert not re.search(r"hf_[A-Za-z0-9]{20,}", t)
    f = _lire("fabriquer_installeur.ps1").decode("utf-8-sig")
    for motif in ("hf_token", "safetensors", "gguf", "journal_installation.txt", "tests"):
        assert motif in f, f"la fabrication doit écarter « {motif} »"
    assert "$env:OneDrive" in f and ".tmp" in f and "Move-Item" in f, "rangé dans OneDrive par un fichier provisoire"
    assert "iexpress" in f.lower() and "AtelierIA_Installeur.zip" in f, "un exe, et l'archive en secours"


def test_rien_de_prepare_ni_d_ecarte_n_est_installe():
    with open(os.path.join(ATELIER, "modeles.json"), encoding="utf-8") as f:
        registre = json.load(f)
    with open(os.path.join(INSTALLATION, "poids.json"), encoding="utf-8") as f:
        poids = json.dumps(json.load(f)).lower()
    tout = poids + "".join(_lire(n).decode("utf-8-sig").lower() for n in ("installer_complet.ps1", "installer.ps1"))
    for k, m in registre["modeles"].items():
        if m.get("prepare"):
            assert m["venv"].lower() not in tout, f"{k} est seulement préparé : l'installeur ne doit pas le connaître"
    for mot in ("hunyuan", "musicgen", "rmbg-2.0"):
        assert mot not in tout, mot
