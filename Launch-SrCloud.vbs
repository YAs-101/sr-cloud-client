' Launch-SrCloud.vbs -- start 云·星穹铁道 as a standalone app window.
' Using a .vbs launcher means no console window flashes on every launch.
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
      "-WindowStyle Hidden -File """ & ps1 & """"

sh.Run cmd, 0, False
