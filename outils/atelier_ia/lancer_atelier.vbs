' Lance l'Atelier IA sans fenetre de console.
Set sh = CreateObject("WScript.Shell")
dossier = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
sh.Run """" & dossier & "\lancer_atelier.bat""", 0, False
