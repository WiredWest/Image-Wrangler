Option Explicit
Dim shell,fso,scriptDir,psScript,mode,itemPath,cmd
If WScript.Arguments.Count < 2 Then WScript.Quit 2
mode=WScript.Arguments(0)
itemPath=WScript.Arguments(1)
Set shell=CreateObject("WScript.Shell")
Set fso=CreateObject("Scripting.FileSystemObject")
scriptDir=fso.GetParentFolderName(WScript.ScriptFullName)
psScript=fso.BuildPath(scriptDir,"ImageWrangler.ResizeQuick.ps1")
cmd="powershell.exe -NoLogo -NoProfile -ExecutionPolicy Bypass -WindowStyle Hidden -File " & Chr(34) & psScript & Chr(34) & " -Mode " & Chr(34) & mode & Chr(34) & " -Path " & Chr(34) & itemPath & Chr(34)
shell.Run cmd,0,False
