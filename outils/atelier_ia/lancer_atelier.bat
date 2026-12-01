@echo off
title Atelier IA (fermer cette fenetre arrete l'atelier)
set HF_HUB_DISABLE_SYMLINKS_WARNING=1
set HF_HUB_DISABLE_PROGRESS_BARS=1
set HF_HUB_OFFLINE=1
set GRADIO_ANALYTICS_ENABLED=False
cd /d "%~dp0"
rem Python du serveur : venv_flux, a cote du dossier de l'Atelier (pas de chemin absolu ; voir config.json).
"%~dp0..\venv_flux\Scripts\python.exe" atelier.py serveur
