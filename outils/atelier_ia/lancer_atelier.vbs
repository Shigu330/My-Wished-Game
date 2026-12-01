' Lance l'Atelier IA avec sa console reduite dans la barre des taches.
Set sh = CreateObject("WScript.Shell")
dossier = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
sh.Run """" & dossier & "\lancer_atelier.bat""", 7, False
