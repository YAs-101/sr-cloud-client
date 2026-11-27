' Launch-SrCloud-Kiosk.vbs -- same as Launch-SrCloud.vbs but in true fullscreen.
' Exit fullscreen with Alt+F4.
Option Explicit

Dim fso, sh, root, ps1, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
Set sh  = CreateObject("WScript.Shell")

root = fso.GetParentFolderName(WScript.ScriptFullName)
ps1  = root & "\Launch-SrCloud.ps1"

If Not fso.FileExists(ps1) Then
    MsgBox "Launch-SrCloud.ps1 is missing next to this file." & vbCrLf & _
           "Re-run Install-SrCloud.cmd to repair the installation.", 16, "SrCloud"
    WScript.Quit 1
End If

cmd = "powershell.exe -NoProfile -NonInteractive -ExecutionPolicy Bypass " & _
      "-WindowStyle Hidden -File """ & ps1 & """ -Kiosk"

sh.Run cmd, 0, False
