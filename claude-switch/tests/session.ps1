$ErrorActionPreference = 'Stop'
$src = "$PSScriptRoot\..\ClaudeSwitch.ps1"
$ast = [Management.Automation.Language.Parser]::ParseFile($src, [ref]$null, [ref]$null)
function Show-Error($m) { $script:lastError = $m }
$names = 'Write-Log', 'Get-Accounts', 'Clean-Name', 'Rename-Account', 'Get-Current','Read-Config', 'Write-Config', 'Test-Session', 'Clear-Session', 'Save-Into', 'Restore-From', 'Save-Active', 'Clear-Items', 'Get-SavedUuid', 'Set-Session', 'Get-ClaudeProcs', 'Move-Dir', 'Get-Window', 'Get-Usage'
foreach ($f in $ast.FindAll({ $args[0] -is [Management.Automation.Language.FunctionDefinitionAst] }, $false)) {
    if ($names -contains $f.Name) { . ([scriptblock]::Create($f.Extent.Text)) }
}
$root = Join-Path $env:TEMP "claudeswitch-test-$PID"
$data = "$root\data"; $store = "$root\store"; $cur = "$store\.current"
$items = 'Network\Cookies', 'Network\Cookies-journal', 'Local Storage', 'IndexedDB'
$keys = 'oauth:tokenCache', 'oauth:tokenCacheV2', 'lastKnownAccountUuid', 'lastActiveOrgUuid'
function Set-Fake($who) {
    New-Item -ItemType Directory -Force "$data\Network", "$data\Local Storage\leveldb", "$data\IndexedDB\x" | Out-Null
    Set-Content "$data\Network\Cookies" "cookies-$who"
    Set-Content "$data\Local Storage\leveldb\a.ldb" "ls-$who"
    Set-Content "$data\IndexedDB\x\b" "idb-$who"
    $c = Read-Config
    foreach ($k in $keys) { $c.PSObject.Properties.Remove($k) }
    $c | Add-Member 'oauth:tokenCache' "tok-$who"; $c | Add-Member lastKnownAccountUuid "uuid-$who"; $c | Add-Member lastActiveOrgUuid "org-$who"
    Write-Config $c
}
New-Item -ItemType Directory -Force $data, $store | Out-Null
'{"locale":"fr-FR","nested":{"a":[1,{"b":[2,3]}]},"userThemeMode":"dark"}' | Set-Content "$data\config.json"
try {
    Set-Fake A; Save-Into A
    if (-not (Test-Session)) { throw 'session A non detectee' }
    Clear-Session
    if (Test-Session) { throw 'session encore presente apres Clear' }
    if (Test-Path "$data\Local Storage") { throw 'Local Storage pas vide' }
    Remove-Item $cur
    Set-Fake B; Save-Active
    if ((Get-Content "$store\A\Network\Cookies") -ne 'cookies-A') { throw 'A ecrase pendant un ajout' }
    Save-Into B
    $c = Read-Config; $c | Add-Member userAfter 'keep'; Write-Config $c
    foreach ($i in $items) { Remove-Item "$data\$i" -Recurse -Force -ErrorAction SilentlyContinue }
    Restore-From A
    $c = Read-Config
    if ((Get-Content "$data\Network\Cookies") -ne 'cookies-A') { throw 'cookies A non restaures' }
    if ((Get-Content "$data\Local Storage\leveldb\a.ldb") -ne 'ls-A') { throw 'Local Storage A non restaure' }
    if ($c.'oauth:tokenCache' -ne 'tok-A' -or $c.lastKnownAccountUuid -ne 'uuid-A') { throw 'cles auth A non restaurees' }
    if ($c.userAfter -ne 'keep' -or $c.nested.a[1].b[1] -ne 3) { throw 'reglages non lies au compte perdus' }
    if ((Get-Current) -ne 'A') { throw 'compte courant faux' }
    New-Item -ItemType Directory "$store\.tmp" | Out-Null
    if ((Get-Accounts) -join ',' -ne 'A,B') { throw "liste fausse: $((Get-Accounts) -join ',')" }
    Remove-Item "$store\.tmp"
    Rename-Account A 'Perso:/'
    if (-not (Test-Path "$store\Perso\auth.json") -or (Get-Current) -ne 'Perso') { throw 'renommage du compte actif rate' }
    Rename-Account Perso B
    if ($script:lastError -notlike '*existe*' -or -not (Test-Path "$store\Perso")) { throw 'doublon accepte' }
    Rename-Account Perso perso
    if (-not ((Get-ChildItem $store -Directory).Name -ccontains 'perso')) { throw 'changement de casse rate' }
    function Assert($ok, $m) { if (-not $ok) { throw $m } }
    function Cookie($d) { Get-Content "$d\Network\Cookies" }
    # limite d'utilisation
    function Smp($minAgo, $fh, $sd, $org = 'org-U') { "{`"t`":$([DateTimeOffset]::Now.AddMinutes(-$minAgo).ToUnixTimeMilliseconds()),`"org`":`"$org`",`"u`":{`"fh`":$fh,`"sd`":$sd}}" }
    function Hist($l) { [IO.File]::WriteAllText("$data\plan-usage-history.json", "{`"version`":2,`"samples`":[$($l -join ',')]}") }
    Set-Fake U
    Hist @((Smp 400 0 10), (Smp 120 20 12), (Smp 30 58 20), (Smp 5 99 99 'autre')); $x = Get-Usage 'U' $true
    Assert ($x.Five.Pct -eq 58 -and $x.Week.Pct -eq 20 -and [Math]::Abs(($x.Five.End - (Get-Date)).TotalMinutes - 180) -lt 2) 'utilisation fausse'
    Hist @((Smp 330 40 10), (Smp 290 100 12)); $x = Get-Usage 'U' $true
    Assert ($x.Five.Pct -eq 0 -and $x.Five.Over -and $x.Week.Pct -eq 12) 'fenetre de 5 h pas remise a zero'
    Hist @((Smp 300 100 90), (Smp 60 10 5)); $x = Get-Usage 'U' $true
    Assert ($x.Five.Pct -eq 10 -and $x.Week.Pct -eq 5 -and ($x.Week.End - (Get-Date)).TotalHours -gt 166) 'remise a zero mal vue'
    Hist @(); Assert (-not (Get-Usage 'U' $true)) 'historique vide'
    Set-Content "$data\plan-usage-history.json" '{cass'; Assert (-not (Get-Usage 'U' $true)) 'historique abime'
    Remove-Item "$data\plan-usage-history.json"; Assert (-not (Get-Usage 'U' $true)) 'historique absent'
    # Claude mis a jour pendant que le widget tourne : l'appli doit rester visible
    function Get-Process { [pscustomobject]@{ Path = 'C:\Program Files\WindowsApps\Claude_99.1.0.0_x64__pub\app\Claude.exe' }; [pscustomobject]@{ Path = "$data\claude-code\claude.exe" }; [pscustomobject]@{ Path = 'C:\x\claude.exe' } }
    $appDir = '*\WindowsApps\Claude_*_pub'
    Assert (@(Get-ClaudeProcs).Count -eq 2) 'appli non vue apres une mise a jour'
    # bascule complete, avec l'organisation
    Set-Fake A; Save-Into A; Set-Fake B; Save-Into B
    Save-Active; Set-Session A
    Assert ((Cookie $data) -eq 'cookies-A' -and (Read-Config).lastActiveOrgUuid -eq 'org-A' -and (Get-Current) -eq 'A') 'bascule B vers A ratee'
    # connecte a la main a un autre compte : A ne doit pas etre ecrase
    Set-Fake B; Save-Active
    Assert ((Cookie "$store\A") -eq 'cookies-A' -and (Get-Current) -eq 'B') 'A ecrase par B'
    Set-Fake Z; Save-Active
    Assert ((Cookie "$store\B") -eq 'cookies-B' -and (Cookie "$store\Compte 2") -eq 'cookies-Z') 'compte inconnu perdu'
    # deconnecte : la derniere sauvegarde reste
    Clear-Session; Save-Active
    Assert ((Cookie "$store\Compte 2") -eq 'cookies-Z') 'sauvegarde perdue apres deconnexion'
    # sauvegarde illisible : rien ne bouge
    Set-Fake A; Set-Content $cur A; Set-Content "$store\B\auth.json" '{cass'
    $err = $null; try { Set-Session B } catch { $err = $_ }
    Assert ($err -and (Cookie $data) -eq 'cookies-A' -and (Get-Current) -eq 'A') 'session touchee malgre une sauvegarde illisible'
    # fichier verrouille : retour au compte de depart
    Set-Fake B; Save-Into B; Set-Fake A; Set-Content $cur A; Save-Into A
    $lock = [IO.File]::Open("$store\B\IndexedDB\x\b", 'Open', 'Read', 'None')
    $err = $null; try { Set-Session B } catch { $err = $_ } finally { $lock.Close() }
    Assert ($err -and (Cookie $data) -eq 'cookies-A' -and (Get-Content "$data\IndexedDB\x\b") -eq 'idb-A' -and (Get-Current) -eq 'A' -and (Read-Config).lastKnownAccountUuid -eq 'uuid-A') 'pas de retour au compte de depart'
    $lock = [IO.File]::Open("$data\Network\Cookies", 'Open', 'Read', 'None')
    $err = $null; try { Set-Session B } catch { $err = $_ } finally { $lock.Close() }
    Assert ($err -and (Cookie $data) -eq 'cookies-A' -and (Read-Config).lastKnownAccountUuid -eq 'uuid-A') 'melange de comptes avec Claude ouvert'
    # sauvegarde verrouillee pendant l'enregistrement : l'ancienne copie reste entiere
    Set-Fake A; Save-Into A
    $lock = [IO.File]::Open("$store\A\IndexedDB\x\b", 'Open', 'Read', 'None')
    $err = $null; try { Save-Into A } catch { $err = $_ } finally { $lock.Close() }
    Assert ($err -and (Cookie "$store\A") -eq 'cookies-A' -and (Get-SavedUuid A) -eq 'uuid-A' -and (Test-Path "$store\A\IndexedDB\x\b") -and (Test-Path "$store\A\Local Storage\leveldb\a.ldb")) 'compte coupe en deux'
    # 20 bascules de suite, avec reglages intacts
    Set-Fake A; Set-Content $cur A
    1..20 | ForEach-Object { Save-Active; Set-Session $(if ($_ % 2) { 'B' } else { 'A' }) }
    Assert ((Cookie $data) -eq 'cookies-A' -and (Cookie "$store\A") -eq 'cookies-A' -and (Cookie "$store\B") -eq 'cookies-B' -and (Get-SavedUuid A) -eq 'uuid-A' -and (Get-SavedUuid B) -eq 'uuid-B') '20 bascules : comptes melanges'
    Assert ((Read-Config).userAfter -eq 'keep' -and (Read-Config).userThemeMode -eq 'dark') '20 bascules : reglages perdus'
    # reglages de Claude abimes : on ne touche a rien
    $good = [IO.File]::ReadAllText("$data\config.json"); Set-Content "$data\config.json" '{cass'
    $err = $null; try { Save-Active; Set-Session B } catch { $err = $_ }
    Assert ($err -and (Cookie $data) -eq 'cookies-A' -and (Cookie "$store\A") -eq 'cookies-A') 'reglages abimes : session touchee'
    [IO.File]::WriteAllText("$data\config.json", $good)
    Set-Session $null
    Assert (-not (Test-Session) -and -not (Get-Current)) 'ajout : session non videe'
    'OK'
} finally { Remove-Item $root -Recurse -Force }
