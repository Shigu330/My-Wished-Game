' Lance l'Atelier IA en arriere-plan, SANS fenetre : une icone pres de l'horloge (atelier_icone.ps1) permet
' d'ouvrir le site, de voir l'etat, de lire le journal et d'arreter. Pour depanner avec une console visible :
' lancer_atelier.bat.
Set sh = CreateObject("WScript.Shell")
dossier = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
sh.Run "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & dossier & "\atelier_icone.ps1""", 0, False
