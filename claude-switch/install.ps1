param([string]$AppCode, [switch]$Uninstall, [switch]$Quiet)
$ErrorActionPreference = 'Stop'
$dir = "$env:LOCALAPPDATA\Programs\ClaudeSwitch"
$lnks = "$([Environment]::GetFolderPath('Programs'))\Claude Switch.lnk", "$([Environment]::GetFolderPath('Startup'))\Claude Switch.lnk"
$reg = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\ClaudeSwitch'
if (-not $AppCode -and -not $Uninstall) { $AppCode = [IO.File]::ReadAllText("$PSScriptRoot\ClaudeSwitch.ps1", [Text.Encoding]::UTF8) }
$version = if ($AppCode -match "\`$version = '([^']+)'") { $Matches[1] } else { '?' }
$keepStartup = -not (Test-Path "$dir\ClaudeSwitch.ps1") -or (Test-Path $lnks[1])

Get-CimInstance Win32_Process -Filter "Name='powershell.exe'" |
    Where-Object { $_.CommandLine -match 'ClaudeSwitch\.ps1' -and $_.ProcessId -ne $PID } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
Start-Sleep -Milliseconds 500

if ($Uninstall) {
    $lnks | Remove-Item -ErrorAction SilentlyContinue
    Remove-Item $dir -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item $reg -Recurse -ErrorAction SilentlyContinue
    Write-Host 'Claude Switch est désinstallé.'
    Write-Host "Tes comptes sont toujours dans $env:APPDATA\ClaudeSwitch (supprime ce dossier pour tout effacer)."
    Start-Sleep 4
    return
}

New-Item -ItemType Directory -Force $dir | Out-Null
$bom = New-Object Text.UTF8Encoding $true
[IO.File]::WriteAllText("$dir\ClaudeSwitch.ps1", $AppCode, $bom)
[IO.File]::WriteAllText("$dir\uninstall.ps1", $MyInvocation.MyCommand.ScriptBlock.ToString(), $bom)
Set-Content "$dir\ClaudeSwitch.vbs" -Encoding Unicode -Value @"
Set a = WScript.Arguments: s = "": If a.Count > 0 Then s = " -Show"
CreateObject("WScript.Shell").Run "powershell -NoProfile -ExecutionPolicy Bypass -STA -WindowStyle Hidden -File ""$dir\ClaudeSwitch.ps1""" & s, 0, False
"@
& powershell -NoProfile -ExecutionPolicy Bypass -STA -File "$dir\ClaudeSwitch.ps1" -ExportIcon "$dir\ClaudeSwitch.ico"

$sh = New-Object -ComObject WScript.Shell
foreach ($l in $lnks) {
    if ($l -eq $lnks[1] -and -not $keepStartup) { continue }
    $s = $sh.CreateShortcut($l)
    $s.TargetPath = "$env:WINDIR\System32\wscript.exe"
    $s.Arguments = "`"$dir\ClaudeSwitch.vbs`"" + $(if ($l -notmatch 'Startup') { ' show' } else { '' })
    $s.IconLocation = "$dir\ClaudeSwitch.ico,0"
    $s.Description = 'Basculer entre tes comptes Claude'
    $s.Save()
}

New-Item $reg -Force | Out-Null
$vals = @{
    DisplayName = 'Claude Switch'; DisplayVersion = $version; DisplayIcon = "$dir\ClaudeSwitch.ico"; InstallLocation = $dir
    UninstallString = "powershell -NoProfile -ExecutionPolicy Bypass -File `"$dir\uninstall.ps1`" -Uninstall"
}
foreach ($k in $vals.Keys) { Set-ItemProperty $reg $k $vals[$k] }
Set-ItemProperty $reg NoModify 1 -Type DWord; Set-ItemProperty $reg NoRepair 1 -Type DWord

Start-Process "$env:WINDIR\System32\wscript.exe" -ArgumentList "`"$dir\ClaudeSwitch.vbs`"$(if (-not $Quiet) { ' show' })"
Write-Host "C'est fait : Claude Switch $version est lancé (icône près de l'heure, Ctrl+Alt+C)."
Start-Sleep 4
