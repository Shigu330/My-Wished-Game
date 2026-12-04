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


def test_l_installeur_reutilise_ce_qui_est_deja_installe(tmp_path, monkeypatch):
    """Essai du PC du 04/12 : « -Essai » annonçait 60 Go de modèles et 40 Go d'environnements sur un PC où tout était
    déjà là. Ce qui est installé est gardé ; un modèle d'IA déjà téléchargé n'est jamais retéléchargé ni copié."""
    import json
    import os
    import sys
    import types
    complet = _lire("installer_complet.ps1").decode("utf-8-sig")
    simple = _lire("installer.ps1").decode("utf-8-sig")
    # L'annonce (avant l'accord, donc aussi en mode essai) compte ce qui est là et ce qui manque.
    for promis in ("function Poids-Present", "function Venv-Present", "déjà téléchargés", "déjà installés",
                   "aucune deuxième copie", "[switch]$Reparer"):
        assert promis in complet, promis
    assert complet.index("function Poids-Present") < complet.index("Fin du mode essai")
    assert complet.index("$poidsManquants.Count -eq $poidsTous.Count") < complet.index("environ 60 Go, plusieurs heures")
    # installer.ps1 : un environnement déjà là est gardé, sauf demande de réparation.
    assert "[switch]$Reparer" in simple and "-not $Reparer) {" in simple and "atelier_installation_en_cours.txt" in simple
    # Le script de téléchargement (dans installer.ps1) saute vraiment un modèle déjà là : on le fait tourner ici avec
    # un faux huggingface_hub qui note ce qu'on lui demande.
    script = simple[simple.index("$script = @'") + len("$script = @'"):simple.index("\n'@")].replace("\r\n", "\n")
    local = tmp_path / "local"
    poids = {"poids": [
        {"depot": "a/local-la", "revision": "r1", "dossier": "local", "vers": "${local}\\la".replace("\\", os.sep)},
        {"depot": "a/local-vide", "revision": "r1", "dossier": "local", "vers": "${local}\\vide".replace("\\", os.sep)},
        {"depot": "b/cache-la", "revision": "r2", "dossier": "cache", "motifs": ["x.gguf"]},
        {"depot": "b/cache-autre-fichier", "revision": "r2", "dossier": "cache", "motifs": ["y.gguf"]},
        {"depot": "c/cache-absent", "revision": "r3", "dossier": "cache"}]}
    (local / "la").mkdir(parents=True)
    (local / "la" / "modele.safetensors").write_bytes(b"\0" * (2 << 20))
    (local / "vide").mkdir()
    (local / "vide" / "LISEZMOI.txt").write_text("rien", encoding="utf-8")
    for depot, fichier in (("b--cache-la", "x.gguf"), ("b--cache-autre-fichier", "x.gguf")):
        d = local / "modeles_hf" / f"models--{depot}" / "snapshots" / "ancienne_revision"
        d.mkdir(parents=True)
        (d / fichier).write_bytes(b"1")
    f = tmp_path / "poids.json"
    f.write_text(json.dumps(poids), encoding="utf-8")

    def lancer(*plus):
        demandes = []
        faux = types.ModuleType("huggingface_hub")
        faux.snapshot_download = lambda **kw: demandes.append(kw["repo_id"])
        monkeypatch.setitem(sys.modules, "huggingface_hub", faux)
        monkeypatch.setattr(sys, "argv", ["atelier_poids.py", str(f), str(local), str(tmp_path / "pas_de_jeton"), *plus])
        exec(compile(script, "atelier_poids.py", "exec"), {"__name__": "__main__"})
        return demandes
    assert lancer("garder") == ["a/local-vide", "b/cache-autre-fichier", "c/cache-absent"], \
        "un modèle déjà là (même à une autre révision) n'est pas retéléchargé"
    assert len(lancer("reparer")) == 5, "-Reparer refait tout"


def test_l_exe_se_fabrique_et_le_config_du_pc_ne_part_pas():
    """Essai du PC du 04/12 : le chemin du .sed passé à IExpress avec des guillemets en trop donnait le code 1 (pas
    d'exe) ; et une archive fabriquée depuis l'Atelier installé emportait le config.json du PC. Le chemin part seul,
    config.json est écarté de la copie et remplacé par celui du dépôt."""
    f = _lire("fabriquer_installeur.ps1").decode("utf-8-sig")
    assert "'/Q', \"$fichierSed\" -Wait" in f and '"`"$fichierSed`""' not in f
    copie = next(ligne for ligne in f.splitlines() if ligne.startswith("robocopy $ATELIER"))
    assert re.search(r"/XF [^\n]*\bconfig\.json\b", copie), "le config.json du PC n'est jamais copié"
    assert "show HEAD:./config.json" in f, "celui du dépôt le remplace"
