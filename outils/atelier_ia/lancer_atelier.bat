@echo off
rem Console de depannage : lance l'Atelier dans une fenetre visible (fermer la fenetre l'arrete).
rem En temps normal, l'Atelier tourne sans fenetre : raccourci du Bureau ou lancer_atelier.vbs (icone pres de l'horloge),
rem et ce qu'il ecrit se lit dans le site, page Journal.
title Atelier IA - console de depannage (fermer cette fenetre arrete l'atelier)
cd /d "%~dp0"
rem Python du serveur : venv_flux, a cote du dossier de l'Atelier (pas de chemin absolu ; voir config.json).
"%~dp0..\venv_flux\Scripts\python.exe" atelier.py serveur
