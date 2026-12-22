q = Chr(34)
d = CreateObject("Scripting.FileSystemObject").GetParentFolderName(WScript.ScriptFullName)
WScript.Quit CreateObject("WScript.Shell").Run("cmd /c powershell -NoProfile -NonInteractive -ExecutionPolicy Bypass -File " & q & d & "\cert.ps1" & q & " > " & q & "%USERPROFILE%\.riotswitch\cert.log" & q & " 2>&1", 0, True)
