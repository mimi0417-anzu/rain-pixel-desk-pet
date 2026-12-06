Set WshShell = CreateObject("WScript.Shell")
Set Fso = CreateObject("Scripting.FileSystemObject")
Dir = Fso.GetParentFolderName(WScript.ScriptFullName)
Cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File """ & Dir & "\pet.ps1"""
WshShell.Run Cmd, 0, False
