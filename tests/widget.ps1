# Vérifie les actions du widget sur de faux comptes : aucune fenêtre, Riot n'est ni lu ni touché.
# powershell -NoProfile -ExecutionPolicy Bypass -STA -File tests/widget.ps1
$root = "$env:TEMP\riotswitch-test-$PID"
$src = [IO.File]::ReadAllText("$PSScriptRoot\..\RiotSwitch.ps1")
$i = $src.IndexOf('$iconBytes = New-IconPng 32'); $j = $src.IndexOf('$valTiers ='); $k = $src.IndexOf('$script:guardAt =')
$tail = $src.Substring($j, $k - $j)
$head = $src.Substring(0, $i).Replace("'RiotSwitchApp'", "'RiotSwitchTest$PID'").Replace("'RiotSwitchShow'", "'RiotSwitchTestShow$PID'")
$head = $head.Replace('$store = "$env:APPDATA\RiotSwitch"', '$store = "$root\store"').Replace('$data  = "$env:LOCALAPPDATA\Riot Games\Riot Client\Data"', '$data = "$root\Data"')
if ($head -notmatch '\$store = "\$root' -or $head -notmatch '\$data = "\$root') { throw 'dossiers de test non remplaces' }
. ([scriptblock]::Create($head)); . ([scriptblock]::Create($tail))
$script:launched = 0; $script:msg = $null
function Start-RiotProduct { $script:launched++ }
function Start-Process { $script:launched++ }
function Get-RiotProcs { }
function Request-RiotQuit { $false }
function Test-InGame { $false }
function Show-Error($t) { $script:msg = $t }
$rcOk = $true
$script:ko = 0
function Check($name, $ok) { if ($ok) { "OK  $name" } else { $script:ko++; "KO  $name" } }
function Yaml($sub, $sess, $n) {
    $b = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes("{`"sub`":`"$sub`",`"acct`":{`"game_name`":`"$sub`",`"tag_line`":`"EUW`"}}")).TrimEnd('=').Replace('+', '-').Replace('/', '_')
    "    id_token: `"x.$b.x`"`n    refresh_token: `"r-$sub`"`n    refresh_tokens_session_id: `"$sess`"`n    refresh_token_write_count: $n`n"
}
function Live($sub, $sess, $n) { New-Item -ItemType Directory -Force "$data\sub" | Out-Null; [IO.File]::WriteAllText("$data\RiotGamesPrivateSettings.yaml", (Yaml $sub $sess $n)); Set-Content "$data\sub\marque" $sub }
function Who($d) { (Get-Claims $d).sub }
function Swap($mode, $target) { $script:mode = $mode; $script:target = $target; $script:busy = $true; try { Complete-Step; $null } catch { $script:busy = $false; $_.Exception.Message } finally { $refuseTimer.Stop(); $poll.Stop(); $hideTimer.Stop() } }
if (-not $poll) { $poll = New-Object Windows.Threading.DispatcherTimer }
try {
    Live 'alpha' 'aaaaaaaa' 1; Save-Into 'Alpha'; Live 'bravo' 'bbbbbbbb' 1; Save-Into 'Bravo'; Live 'charlie' 'cccccccc' 1; Save-Into 'Été & Co'
    Update-List
    Check '3 comptes affiches, 1 actif' (@($xList.Children).Count -eq 3 -and (Get-Current) -eq 'Été & Co')
    $e = Swap 'switch' 'Alpha'
    Check 'bascule vers Alpha' (-not $e -and (Who $data) -eq 'alpha' -and (Get-Current) -eq 'Alpha' -and $launched -eq 1)
    Check 'rien ne traine apres la bascule' (-not (Test-Path "$data.ancien") -and -not (Test-Path "$data.nouveau") -and -not (Test-Path "$data\Alpha"))
    1..10 | ForEach-Object { [void](Swap 'switch' $(if ($_ % 2) { 'Bravo' } else { 'Alpha' })) }
    Check '10 bascules : chacun garde sa session' ((Who "$store\Alpha") -eq 'alpha' -and (Who "$store\Bravo") -eq 'bravo' -and (Who "$store\Été & Co") -eq 'charlie' -and (Who $data) -eq 'alpha')
    Live 'alpha' 'aaaaaaaa' 7; [void](Swap 'switch' 'Bravo'); [void](Swap 'switch' 'Alpha')
    Check 'session renouvelee gardee' ((Get-SessInfo $data) -eq 'session aaaaaaaa n°7')
    $lock = [IO.File]::Open("$data\sub\marque", 'Open', 'Read', 'None'); $e = Swap 'switch' 'Bravo'; $lock.Close()
    Check 'fichier verrouille : refus propre, rien ne change' ($e -and (Who $data) -eq 'alpha' -and (Get-Current) -eq 'Alpha' -and -not (Test-Path "$data\Bravo"))
    $lock = [IO.File]::Open("$store\Bravo\sub\marque", 'Open', 'Read', 'None'); $e = Swap 'switch' 'Bravo'; $lock.Close()
    Check 'sauvegarde illisible : la session en cours reste' ($e -and (Who $data) -eq 'alpha')
    $e = Swap 'switch' 'Bravo'; Check 'nouvel essai reussi' (-not $e -and (Who $data) -eq 'bravo')
    $e = Swap 'switch' 'Fantome'; Check 'compte absent : session en cours intacte' ($e -and (Who $data) -eq 'bravo')
    Live 'inconnu' 'dddddddd' 1; Save-Active
    Check 'compte inconnu : aucun compte ecrase' ((Who "$store\Bravo") -eq 'bravo' -and (Who "$store\Alpha") -eq 'alpha')
    Live 'alpha' 'eeeeeeee' 1; Save-Active
    Check 'reconnexion a la main : range dans le bon compte' ((Get-Current) -eq 'Alpha' -and (Get-SessInfo "$store\Alpha") -eq 'session eeeeeeee n°1')
    [IO.File]::WriteAllText("$data\RiotGamesPrivateSettings.yaml", "vide`n"); Save-Active
    Check 'deconnecte de Riot : sauvegarde conservee' ((Who "$store\Alpha") -eq 'alpha')
    [void](Swap 'add' 'Nouveau')
    Check 'ajout : Riot vide, comptes intacts, attente' (-not (Test-Path $data) -and $script:pending -eq 'Nouveau' -and (Get-Accounts).Count -eq 3)
    $script:pending = $null; Live 'alpha' 'eeeeeeee' 2; Set-Content $cur 'Alpha'

    Set-Tag 'Alpha' 'Main'; Set-Tag 'Alpha' 'Gold 2' $rankFile; Set-Tag 'Alpha' 'valorant' $gameFile
    Rename-Account 'Alpha' 'Zoé:/'
    Check 'renommage : type, rang et jeu suivent' ((Get-Current) -eq 'Zoé' -and (Get-Tags)['Zoé'] -eq 'Main' -and (Get-Tags $rankFile)['Zoé'] -eq 'Gold 2' -and (Get-Launch) -eq 'valorant')
    Rename-Account 'Zoé' 'bravo'; Check 'nom deja pris refuse' ($msg -like '*existe*' -and (Get-Accounts) -contains 'Zoé')
    Rename-Account 'Zoé' 'ZOÉ'; Check 'changement de majuscules' ((Get-Accounts) -ccontains 'ZOÉ' -and (Get-Tags)['ZOÉ'] -eq 'Main')
    Remove-Account 'ZOÉ'; $gone = (Get-Accounts) -notcontains 'ZOÉ'; Restore-Trash
    Check 'suppression puis annulation' ($gone -and (Who "$store\ZOÉ") -eq 'alpha' -and (Get-Current) -eq 'ZOÉ')
    Remove-Account 'Bravo'; Clear-Trash; Check 'suppression definitive' ((Get-Accounts).Count -eq 2 -and -not (Test-Path "$store\.corbeille"))

    Check 'rangs' ((Get-TierName 3) -eq 'Iron 1' -and (Get-TierName 17) -eq 'Platinum 3' -and (Get-TierName 27) -eq 'Radiant' -and -not (Get-TierName 0) -and -not (Get-TierName 28))
    $art = New-Object Windows.Media.Imaging.PngBitmapEncoder; $art.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create([Windows.Media.Imaging.BitmapSource]::Create(8, 8, 96, 96, [Windows.Media.PixelFormats]::Bgr24, $null, (New-Object byte[] 192), 24)))
    New-Item -ItemType Directory -Force "$profDir\img" | Out-Null
    foreach ($n in 'val-c1-icone.png', 'val-c1-large.png', 'lol-5-icone.jpg', 'lol-157001-large.jpg') { $f = [IO.File]::Create("$profDir\img\$n"); $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder; $enc.Frames.Add($art.Frames[0]); $enc.Save($f); $f.Close() }
    [IO.File]::WriteAllText("$profDir\alpha.json", '{"card":"c1","icon":5,"skin":157001}')
    [IO.File]::WriteAllText($rankFile, '{"ZOÉ":"Gold 2"}'); [IO.File]::WriteAllText("$profDir\alpha.json", '{"card":"c1","icon":5,"skin":157001,"rr":45,"gain":-18}'); Update-List
    Check 'points de rang affiches' ((Find-Row 'ZOÉ').FindName('Sub').Text -eq 'alpha#EUW · 45 RR (-18)')
    [IO.File]::WriteAllText("$profDir\alpha.json", '{"card":"c1","icon":5,"skin":157001,"rr":0,"gain":0}'); Update-List
    Check '0 RR affiche, sans gain' ((Find-Row 'ZOÉ').FindName('Sub').Text -eq 'alpha#EUW · 0 RR')
    [IO.File]::WriteAllText("$profDir\alpha.json", '{"card":"c1","icon":5,"skin":157001}'); Update-List
    Check 'ancienne fiche sans points' ((Find-Row 'ZOÉ').FindName('Sub').Text -eq 'alpha#EUW')
    function Ban { Update-List; (Find-Row 'ZOÉ').FindName('Banner') }
    Check 'jeu VALORANT : une banniere' ((Ban).ColumnDefinitions.Count -eq 1)
    Set-Tag 'ZOÉ' 'riot_client' $gameFile; Check 'client : VALORANT et LoL cote a cote' ((Ban).ColumnDefinitions.Count -eq 2)
    Check 'sans image : initiale affichee' ((Find-Row 'Été & Co').FindName('Av').Child.Visibility -eq 'Visible')
    Set-Content "$profDir\img\val-c1-large.png" 'casse'; Set-Content "$profDir\img\lol-157001-large.jpg" 'casse'; $script:pics = @{}
    Check 'image abimee : pas de plantage, retiree' ((Ban).Visibility -eq 'Collapsed' -and -not (Test-Path "$profDir\img\val-c1-large.png"))
    [IO.File]::WriteAllText("$profDir\alpha.json", '{cass'); Check 'fiche abimee : pas de plantage' ((Ban).Visibility -eq 'Collapsed')
    [IO.File]::WriteAllText($tagFile, '{cass'); Update-List; Check 'reglages abimes : comptes toujours la' (@($xList.Children).Count -eq 2)
    $err = @(Get-Content "$store\.log" -Encoding UTF8 | Where-Object { $_ -match 'New-Row|Image de' }); Check "aucune erreur d'affichage $err" (-not $err)
} finally { Set-Location $env:TEMP; Remove-Item $root -Recurse -Force -ErrorAction SilentlyContinue }
"Echecs : $ko"
