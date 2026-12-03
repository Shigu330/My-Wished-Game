@echo off
rem Installeur de l'Atelier IA : double-clic. Tout le travail est fait par installation\installer_complet.ps1.
rem Ce fichier marche a deux endroits : dans le dossier installation\ de l'Atelier, et a la racine de l'archive
rem AtelierIA_Installeur.zip (a cote du dossier atelier\).
title Installation de l'Atelier IA
cd /d "%~dp0"
if exist "%~dp0installer_complet.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer_complet.ps1" %*
if exist "%~dp0atelier\installation\installer_complet.ps1" powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0atelier\installation\installer_complet.ps1" %*
pause
