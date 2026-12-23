param([string]$Notes = '', [ValidateSet('Riot', 'Claude')][string]$App = 'Riot')
$ErrorActionPreference = 'Stop'
Set-Location $PSScriptRoot
$out = & "$PSScriptRoot\build.ps1" -App $App
$v = [regex]::Match($out, ' ([\d.]+)\.cmd$').Groups[1].Value
# La « dernière version » du dépôt doit rester Riot Switch : c'est elle que lisent ses mises à jour automatiques
$tag, $latest = $(if ($App -eq 'Claude') { "claude-v$v", 'false' } else { "v$v", 'true' })
if (git status --porcelain) { git add -A; git commit -m "$App Switch $v" }
git push origin HEAD
gh release create $tag "$out" "--latest=$latest" --repo Rub19/riot-claude-switch --title "$App Switch $v" --notes $(if ($Notes) { $Notes } else { "Télécharge **Installer.$App.Switch.$v.cmd** et double-clique dessus. Tes comptes sont gardés." })
"Publié : $tag"
