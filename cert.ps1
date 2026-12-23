param([string]$Out = "$env:USERPROFILE\.riotswitch\chat.pfx", [switch]$Force)
$ErrorActionPreference = 'Stop'
$dir = "$env:USERPROFILE\.riotswitch"
$env:POSHACME_HOME = "$dir\acme"
New-Item -ItemType Directory -Force $env:POSHACME_HOME | Out-Null
Import-Module Posh-ACME
Set-PAServer LE_PROD
if (-not (Get-PAAccount)) { New-PAAccount -AcceptTOS | Out-Null }
$token = ConvertTo-SecureString ([IO.File]::ReadAllText("$dir\cf-token").Trim()) -AsPlainText -Force
$cert = New-PACertificate 'chat-local.ethone.dev' -Plugin Cloudflare -PluginArgs @{ CFToken = $token } -CertKeyLength 2048 -PfxPass 'riotswitch' -Force:$Force
if (-not $cert) { $cert = Get-PACertificate 'chat-local.ethone.dev' }
Copy-Item $cert.PfxFullChain $Out -Force
gh release upload chat-cert $Out --clobber --repo Rub19/riot-claude-switch
"$Out valable jusqu'au $($cert.NotAfter)"
