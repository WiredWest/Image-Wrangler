Option Explicit

Dim shell, fso, scriptDir, verb, itemPath, psScript, cmd

If WScript.Arguments.Count < 2 Then
    WScript.Quit 2
End If

verb = WScript.Arguments(0)
itemPath = WScript.Arguments(1)

Set shell = CreateObject("WScript.Shell")
Set fso = CreateObject("Scripting.FileSystemObject")

scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
psScript = fso.BuildPath(scriptDir, "Invoke-ImageWranglerShell.ps1")

cmd = "powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " _
    & Chr(34) & psScript & Chr(34) _
    & " -Verb " & Chr(34) & verb & Chr(34) _
    & " -Path " & Chr(34) & itemPath & Chr(34)

shell.Run cmd, 0, False
