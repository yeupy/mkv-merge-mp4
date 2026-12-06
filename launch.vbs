Option Explicit

If WScript.Arguments.Count < 1 Then
    WScript.Quit 0
End If

Dim shell, fso, scriptDir, collectorScript, filePath, cmd
Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
collectorScript = fso.BuildPath(scriptDir, "collect.ps1")
filePath = WScript.Arguments(0)

' Escape double quotes if any
filePath = Replace(filePath, """", """""")

cmd = "powershell.exe -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File """ & collectorScript & """ -FilePath """ & filePath & """"
shell.Run cmd, 0, False
