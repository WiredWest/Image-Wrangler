Option Explicit
Dim shell, base, keys, i, cmd
Set shell = CreateObject("WScript.Shell")
base = "HKCU\Software\Microsoft\Windows\CurrentVersion\Uninstall\"
keys = Array("{A35F168F-809C-47A8-BAB9-B9AA92D018DA}_is1\UninstallString", _
             "A35F168F-809C-47A8-BAB9-B9AA92D018DA_is1\UninstallString")
For i = 0 To UBound(keys)
  On Error Resume Next
  cmd = shell.RegRead(base & keys(i))
  If Err.Number = 0 Then
    On Error GoTo 0
    shell.Run cmd, 1, False
    WScript.Quit 0
  End If
  Err.Clear
  On Error GoTo 0
Next
MsgBox "The Image Wrangler uninstaller could not be found. Open Windows Settings > Apps > Installed apps and remove Image Wrangler there.", 48, "Image Wrangler"
