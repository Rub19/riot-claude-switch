param([ValidateSet('Riot', 'Claude')][string]$App = 'Riot')
$ErrorActionPreference = 'Stop'
$utf8 = [Text.Encoding]::UTF8
$src = $(if ($App -eq 'Claude') { "$PSScriptRoot\claude-switch" } else { $PSScriptRoot })
$code = [IO.File]::ReadAllText("$src\${App}Switch.ps1", $utf8)
$setup = [IO.File]::ReadAllText("$src\install.ps1", $utf8)
$v = [regex]::Match($code, "\`$version = '([^']+)'").Groups[1].Value
$head = @'
@echo off
title Riot Switch
set "RS_SELF=%~f0"
powershell -NoProfile -ExecutionPolicy Bypass -STA -Command "$f = [IO.File]::ReadAllText($env:RS_SELF, [Text.Encoding]::UTF8); $p = $f -split '(?m)^##(?:APP|SETUP)##\r?$'; & ([ScriptBlock]::Create($p[2])) -AppCode $p[1].Trim()"
exit /b
'@
$body = ($head.Replace('title Riot Switch', "title $App Switch").TrimEnd() + "`r`n##APP##`r`n" + $code.TrimEnd() + "`r`n##SETUP##`r`n" + $setup.TrimEnd() + "`r`n") -replace "(?<!`r)`n", "`r`n"
New-Item -ItemType Directory -Force "$PSScriptRoot\dist" | Out-Null
Get-ChildItem "$PSScriptRoot\dist" -File | Where-Object { $_.Name -match "^Installer $App Switch .*\.cmd$" } | Remove-Item
$out = "$PSScriptRoot\dist\Installer $App Switch $v.cmd"
[IO.File]::WriteAllText($out, $body, (New-Object Text.UTF8Encoding $false))
$out
