param([switch]$Show, [string]$ExportIcon, [string]$Profils, [string]$RiotLock, [string]$LolLock)
$version = '2.2.1'
# Tourne dans un petit programme à part, fermé aussitôt, pour ne pas gonfler la mémoire du widget : lit cartes, rangs et profils LoL auprès de Riot, garde les images dans .profils
$profWork = {
    param($dir, $subs, $riotLock, $lolLock)
    $ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
    [Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
    New-Item -ItemType Directory -Force "$dir\img" | Out-Null
    function Local($lock, $path) { $p = (Get-Content -LiteralPath $lock -Raw).Split(':'); (& curl.exe -s -k -f --max-time 4 -u "riot:$($p[3])" "https://127.0.0.1:$($p[2])/$path" 2>$null) -join "`n" | ConvertFrom-Json }
    function Web($u, $h = @{}) { Invoke-RestMethod $u -Headers $h -TimeoutSec 10 -UseBasicParsing }
    function Pic($u, $file) {
        $f = "$dir\img\$file"; if (Test-Path -LiteralPath $f) { return }
        try { Invoke-WebRequest $u -OutFile "$f.tmp" -TimeoutSec 15 -UseBasicParsing; Move-Item -LiteralPath "$f.tmp" $f -Force; "NEUF $file" } catch { Remove-Item -LiteralPath "$f.tmp" -ErrorAction SilentlyContinue; "ERREUR image $file : $($_.Exception.Message)" }
    }
    $now = [DateTimeOffset]::UtcNow.ToUnixTimeMilliseconds()
    $prof = @{}; $was = @{}
    foreach ($s in $subs) {
        $o = @{ card = ''; cardAt = 0; icon = 0; skin = 0; at = 0; rr = -1; gain = 0 }
        try { $j = [IO.File]::ReadAllText("$dir\$s.json") | ConvertFrom-Json; foreach ($k in @($o.Keys)) { if ($null -ne $j.$k) { $o[$k] = $j.$k } }; if ($null -eq $j.rr) { $o.at = 0 } } catch { }
        $prof[$s] = $o; $was[$s] = "$($o.card)|$($o.icon)|$($o.skin)|$($o.rr)|$($o.gain)"
    }
    try {
        $t = Local $riotLock 'entitlements/v1/token'
        if ($t.accessToken) {
            $reg = "$((Local $riotLock 'riotclient/region-locale').region)"
            $shard = switch -Regex ($reg) { '^(EU|TR|RU|ME)' { 'eu' } '^(NA|BR|LA)' { 'na' } '^KR' { 'kr' } default { 'ap' } }
            $pd = "https://pd.$shard.a.pvp.net"
            $h = @{ Authorization = "Bearer $($t.accessToken)"; 'X-Riot-Entitlements-JWT' = $t.token; 'X-Riot-ClientVersion' = (Web 'https://valorant-api.com/v1/version').data.riotClientVersion
                'X-Riot-ClientPlatform' = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes('{"platformType":"PC","platformOS":"Windows","platformOSVersion":"10.0.19042.1.256.64bit","platformChipset":"Unknown"}')) }
            $d = Get-Date
            $act = ((Web 'https://valorant-api.com/v1/seasons').data | Where-Object { $_.type -match 'Act' -and [datetime]$_.startTime -le $d -and [datetime]$_.endTime -gt $d } | Select-Object -First 1).uuid
            foreach ($s in $subs) {
                $o = $prof[$s]; $me = $s -eq $t.subject
                if (-not $me -and $now - $o.at -lt 3600000) { continue }
                try {
                    if ($me) { $c = (Web "$pd/personalization/v3/players/$s/playerloadout" $h).Identity.PlayerCardID; if ($c) { $o.card = $c; $o.cardAt = $now } }
                    else {
                        $m = (Web "$pd/match-history/v1/history/$s`?startIndex=0&endIndex=1" $h).History | Select-Object -First 1
                        if ($m -and $m.GameStartTime -gt $o.cardAt) {
                            $c = ((Web "$pd/match-details/v1/matches/$($m.MatchID)" $h).players | Where-Object { $_.subject -eq $s }).playerCard
                            if ($c) { $o.card = $c; $o.cardAt = $m.GameStartTime }
                        }
                    }
                    $mmr = Web "$pd/mmr/v1/players/$s" $h; $si = $mmr.QueueSkills.competitive.SeasonalInfoBySeasonID; $last = $mmr.LatestCompetitiveUpdate
                    $o.rr = -1; $o.gain = 0
                    if ($si -and $act -and $si.$act.CompetitiveTier) {
                        "RANG $s $($si.$act.CompetitiveTier)"
                        $o.rr = [int]$si.$act.RankedRating; if ($last.SeasonID -eq $act) { $o.gain = [int]$last.RankedRatingEarned }
                    }
                    $o.at = $now
                } catch { "ERREUR valorant : $($_.Exception.Message)" }
            }
        }
    } catch { "ERREUR riot : $($_.Exception.Message)" }
    if ($lolLock) {
        foreach ($s in $subs) {
            $o = $prof[$s]
            try { $x = (Local $lolLock "lol-summoner/v2/summoners/puuid/$s").profileIconId; if ($x) { $o.icon = $x } } catch { }
            try { $x = (Local $lolLock "lol-summoner/v1/summoner-profile?puuid=$s").backgroundSkinId; if ($x) { $o.skin = $x } } catch { }
        }
    }
    foreach ($s in $subs) {
        $o = $prof[$s]
        if ("$($o.card)" -match '^[0-9a-f-]{36}$') { $u = "https://media.valorant-api.com/playercards/$($o.card)"; Pic "$u/smallart.png" "val-$($o.card)-icone.png"; Pic "$u/wideart.png" "val-$($o.card)-large.png" }
        $cd = 'https://raw.communitydragon.org/latest/plugins/rcp-be-lol-game-data/global/default/v1'
        if ([int]$o.icon) { Pic "$cd/profile-icons/$([int]$o.icon).jpg" "lol-$([int]$o.icon)-icone.jpg" }
        if ([int]$o.skin) { Pic "https://cdn.communitydragon.org/latest/champion/$([Math]::Floor([int]$o.skin / 1000))/splash-art/centered/skin/$([int]$o.skin % 1000)" "lol-$([int]$o.skin)-large.jpg" }
        [IO.File]::WriteAllText("$dir\$s.json", ($o | ConvertTo-Json -Compress))
        if ("$($o.card)|$($o.icon)|$($o.skin)|$($o.rr)|$($o.gain)" -ne $was[$s]) { "NEUF $s" }
    }
    $keep = $prof.Values | ForEach-Object { "val-$($_.card)-"; "lol-$($_.icon)-"; "lol-$($_.skin)-" }
    Get-ChildItem "$dir\img" -File | Where-Object { $n = $_.Name; -not ($keep | Where-Object { $n.StartsWith($_) }) } | Remove-Item -ErrorAction SilentlyContinue
}
if ($Profils) { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false; & $profWork "$env:APPDATA\RiotSwitch\.profils" $Profils.Split(',') $RiotLock $LolLock; return }
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing
[Windows.Media.RenderOptions]::ProcessRenderMode = 'SoftwareOnly'

$bc = New-Object Windows.Media.BrushConverter
function Br($h) { $bc.ConvertFromString($h) }
function Col($h) { [Windows.Media.ColorConverter]::ConvertFromString($h) }
function Ms($n) { [Windows.Duration][TimeSpan]::FromMilliseconds($n) }
function Ease($kind = 'Cubic', $mode = 'EaseOut') {
    $e = New-Object "Windows.Media.Animation.$($kind)Ease"; $e.EasingMode = $mode; $e
}
function Anim($to, $ms, $from = $null, $delay = 0, $ease = (Ease)) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation
    $a.To = [double]$to; if ($null -ne $from) { $a.From = [double]$from }
    if (-not [Windows.SystemParameters]::ClientAreaAnimation) { $ms = 1; $delay = 0 }
    $a.Duration = Ms $ms; $a.BeginTime = [TimeSpan]::FromMilliseconds($delay); $a.EasingFunction = $ease
    $a
}
$iconFont = 'Segoe Fluent Icons, Segoe MDL2 Assets'

$logoXaml = @'
<Grid xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" Width="{S}" Height="{S}">
  <Border CornerRadius="{R}">
    <Border.Background>
      <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#FF6873" Offset="0"/><GradientStop Color="#C8102E" Offset="1"/></LinearGradientBrush>
    </Border.Background>
  </Border>
  <Border CornerRadius="{R}">
    <Border.Background>
      <LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#38FFFFFF" Offset="0"/><GradientStop Color="#00FFFFFF" Offset="0.55"/></LinearGradientBrush>
    </Border.Background>
  </Border>
  <Viewbox Margin="{M}">
    <Canvas Width="24" Height="24">
      <Rectangle Canvas.Left="2" Canvas.Top="6.5" Width="20" Height="11" RadiusX="5.5" RadiusY="5.5" Fill="#45FFFFFF"/>
      <Ellipse Canvas.Left="5" Canvas.Top="10.5" Width="3" Height="3" Fill="#90FFFFFF"/>
      <Canvas>
        <Canvas.RenderTransform><TranslateTransform/></Canvas.RenderTransform>
        <Ellipse Canvas.Left="12" Canvas.Top="7.5" Width="9" Height="9" Fill="White"/>
        <Ellipse Canvas.Left="15.1" Canvas.Top="9.1" Width="2.8" Height="2.8" Fill="#D91E36"/>
        <Path Data="M14.2,15.3 C14.2,13.7 15.3,12.8 16.5,12.8 C17.7,12.8 18.8,13.7 18.8,15.3 Z" Fill="#D91E36"/>
      </Canvas>
    </Canvas>
  </Viewbox>
</Grid>
'@
function New-Logo([double]$s) {
    $inv = [Globalization.CultureInfo]::InvariantCulture
    $m = if ($s -le 24) { $s * 0.1 } else { $s * 0.17 }
    [Windows.Markup.XamlReader]::Parse($logoXaml.Replace('{S}', $s.ToString($inv)).Replace('{R}', ($s * 0.28).ToString($inv)).
        Replace('{M}', $m.ToString($inv)))
}
function Get-LogoBitmap([int]$s) {
    $b = New-Logo $s
    $b.Measure((New-Object Windows.Size($s, $s))); $b.Arrange((New-Object Windows.Rect(0, 0, $s, $s)))
    $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap($s, $s, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($b)
    $rtb
}
function New-IconDib([int]$s) {
    $bmp = New-Object Windows.Media.Imaging.FormatConvertedBitmap((Get-LogoBitmap $s), [Windows.Media.PixelFormats]::Bgra32, $null, 0)
    $px = New-Object byte[] ($s * $s * 4); $bmp.CopyPixels($px, $s * 4, 0)
    $mask = [Math]::Ceiling($s / 32) * 4 * $s
    $ms = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter($ms)
    $w.Write([uint32]40); $w.Write([int32]$s); $w.Write([int32]($s * 2)); $w.Write([uint16]1); $w.Write([uint16]32)
    $w.Write([uint32]0); $w.Write([uint32]($s * $s * 4 + $mask)); $w.Write([int32]0); $w.Write([int32]0); $w.Write([uint32]0); $w.Write([uint32]0)
    for ($y = $s - 1; $y -ge 0; $y--) { $w.Write($px, $y * $s * 4, $s * 4) }
    $w.Write((New-Object byte[] $mask))
    , $ms.ToArray()
}
function New-IconPng([int]$s) {
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create((Get-LogoBitmap $s)))
    $ms = New-Object IO.MemoryStream; $enc.Save($ms)
    , $ms.ToArray()
}
function Save-Ico($path) {
    $sizes = 16, 24, 32, 48, 256
    $imgs = foreach ($s in $sizes) { if ($s -ge 256) { , (New-IconPng $s) } else { , (New-IconDib $s) } }
    $ms = New-Object IO.MemoryStream; $w = New-Object IO.BinaryWriter($ms)
    $w.Write([uint16]0); $w.Write([uint16]1); $w.Write([uint16]$sizes.Count)
    $off = 6 + 16 * $sizes.Count
    for ($i = 0; $i -lt $sizes.Count; $i++) {
        $d = if ($sizes[$i] -ge 256) { 0 } else { $sizes[$i] }
        $w.Write([byte]$d); $w.Write([byte]$d); $w.Write([byte]0); $w.Write([byte]0)
        $w.Write([uint16]1); $w.Write([uint16]32); $w.Write([uint32]$imgs[$i].Length); $w.Write([uint32]$off)
        $off += $imgs[$i].Length
    }
    foreach ($im in $imgs) { $w.Write([byte[]]$im) }
    [IO.File]::WriteAllBytes($path, $ms.ToArray())
}
if ($ExportIcon) { Save-Ico $ExportIcon; return }

$created = $false
$mutex = New-Object Threading.Mutex($true, 'RiotSwitchApp', [ref]$created)
$wake = New-Object Threading.EventWaitHandle($false, 'AutoReset', 'RiotSwitchShow')
if (-not $created) { [void]$wake.Set(); return }

$data  = "$env:LOCALAPPDATA\Riot Games\Riot Client\Data"
$store = "$env:APPDATA\RiotSwitch"
$cur   = "$store\.current"
$launchFile = "$store\.launch"
$rc = try { (Get-Content "$env:ProgramData\Riot Games\RiotClientInstalls.json" -Raw | ConvertFrom-Json).rc_default } catch { $null }
$rcOk = $rc -and (Test-Path $rc)
New-Item -ItemType Directory -Force $store | Out-Null

foreach ($f in "$store\.log", "$store\.relay.log") { if ((Test-Path $f) -and (Get-Item $f -Force).Length -gt 500KB) { $l = Get-Content $f -Encoding UTF8 -Tail 1500; [IO.File]::WriteAllLines($f, [string[]]$l) } }
# Move-Item déplace fichier par fichier et peut laisser un dossier coupé en deux : ici, tout ou rien
function Move-Dir($from, $to) { [IO.Directory]::Move($from, $to) }
function Write-Log($m) { try { [IO.File]::AppendAllText("$store\.log", "$(Get-Date -Format s) $m`r`n") } catch { } }
$script:lastAccounts = @()
function Get-Accounts {
    try {
        $r = New-Object Collections.Generic.List[string]
        foreach ($d in ([IO.DirectoryInfo]$store).GetDirectories()) { if (-not $d.Name.StartsWith('.')) { $r.Add($d.Name) } }
        $r.Sort([StringComparer]::OrdinalIgnoreCase)
        $script:lastAccounts = $r.ToArray()
    } catch { Write-Log "Get-Accounts: $($_.Exception.Message)" }
    , $script:lastAccounts
}
function Get-Current { if (Test-Path $cur) { (Get-Content $cur -Raw).Trim() } }
function Get-GlobalLaunch { if (Test-Path $launchFile) { (Get-Content $launchFile -Raw).Trim() } else { 'riot_client' } }
function Get-Launch { $c = Get-Current; $g = if ($c) { (Get-Tags $gameFile)[$c] }; if ($g) { $g } else { Get-GlobalLaunch } }
function Get-LaunchArgs { $p = Get-Launch; if ($p -eq 'riot_client') { '--launch-product=riot_client' } else { "--launch-product=$p --launch-patchline=live" } }
function Test-Session { (Test-Path "$data\RiotGamesPrivateSettings.yaml") -and (Select-String "$data\RiotGamesPrivateSettings.yaml" -Pattern 'ssid|^\s+refresh_token:\s*"' -Quiet) }
function Test-InGame { [bool](Get-Process VALORANT-Win64-Shipping, 'League of Legends' -ErrorAction SilentlyContinue) }
function Get-RiotProcs { Get-Process RiotClientServices, 'Riot Client', RiotClientCrashHandler, LeagueClient*, VALORANT*, Deceive -ErrorAction SilentlyContinue }
function Save-Into($n) {
    $tmp = "$store\.tmp"
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Copy-Item -LiteralPath $data $tmp -Recurse -ErrorAction Stop
    $old = "$store\.ancien~$n"
    Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath "$store\$n") { Move-Dir "$store\$n" $old }
    try { Move-Dir $tmp "$store\$n" }
    catch { if (Test-Path -LiteralPath $old) { Move-Dir $old "$store\$n" }; throw }
    Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath "$store\$n\.relogin" -ErrorAction SilentlyContinue
    Set-Content $cur $n
}
function Get-Claims($dir) {
    try {
        $m = Select-String -LiteralPath "$dir\RiotGamesPrivateSettings.yaml" -Pattern '^\s+id_token:\s*"([^"]+)"' -ErrorAction Stop | Select-Object -First 1
        if (-not $m) { return $null }
        $p = $m.Matches[0].Groups[1].Value.Split('.')[1].Replace('-', '+').Replace('_', '/')
        switch ($p.Length % 4) { 2 { $p += '==' } 3 { $p += '=' } }
        [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String($p)) | ConvertFrom-Json
    } catch { $null }
}
function Get-RiotId($claims) { if ($claims -and $claims.acct -and $claims.acct.game_name) { "$($claims.acct.game_name)#$($claims.acct.tag_line)" } }
function Get-LiveSub { if (Test-Session) { $c = Get-Claims $data; if ($c) { $c.sub } } }
function Find-AccountBySub($sub) {
    if (-not $sub) { return $null }
    $list = Get-Accounts
    foreach ($a in $list) { $c = Get-Claims "$store\$a"; if ($c -and $c.sub -eq $sub) { return $a } }
    $null
}
function Save-Active {
    if (-not (Test-Session)) { return }
    $sub = Get-LiveSub
    $target = Find-AccountBySub $sub
    if (-not $target) {
        $old = Get-Current
        $known = if ($old) { Get-Claims "$store\$old" }
        if ($old -and (Test-Path -LiteralPath "$store\$old") -and -not ($sub -and $known -and $known.sub)) { $target = $old }
    }
    if ($target) {
        $was = Get-SessInfo "$store\$target"; $now = Get-SessInfo $data
        if ($was -eq $now -and $now -match 'session \S{8}') { Set-Content $cur $target; return }
        if ($was.Split(' ')[1] -ne $now.Split(' ')[1]) { Write-Log "Reconnexion manuelle détectée sur « $target » ($was -> $now)" }
        Save-Into $target
        Write-Log "Sauvegarde de « $target » ($now)"
    } else { Write-Log 'Session ouverte sur un compte non enregistré : aucun compte écrasé' }
}
function Sync-Current {
    $live = Find-AccountBySub (Get-LiveSub)
    if ($live -and $live -ne (Get-Current)) { Set-Content $cur $live }
}

$gameFile = "$store\.jeux.json"
$tagFile = "$store\.tags.json"
$rankFile = "$store\.ranks.json"
$tagColors = [ordered]@{ Main = '#FF6A76'; Smurf = '#7AA2FF'; Alt = '#C29BFF' }
$rankColors = [ordered]@{ Iron = '#9A9AA2'; Bronze = '#C08552'; Silver = '#C9D1D6'; Gold = '#E8C252'; Platinum = '#4CC3C7'; Diamond = '#C688F2'; Ascendant = '#3FCB7E'; Immortal = '#F0566E'; Radiant = '#FFE29A' }
$kindFiles = @{ tag = $tagFile; rank = $rankFile; game = $gameFile }
function Get-Tags($f = $tagFile) {
    $h = @{}
    try { if (Test-Path $f) { (Get-Content $f -Raw -Encoding UTF8 | ConvertFrom-Json).PSObject.Properties | ForEach-Object { $h[$_.Name] = $_.Value } } } catch { }
    $h
}
function Set-Tag($a, $t, $f = $tagFile) {
    $h = Get-Tags $f
    if ($t) { $h[$a] = $t } else { $h.Remove($a) }
    [IO.File]::WriteAllText($f, ($h | ConvertTo-Json -Compress), (New-Object Text.UTF8Encoding $false))
}
function Get-Ago($a) {
    $y = "$store\$a\RiotGamesPrivateSettings.yaml"
    $m = ((Get-Date) - (Get-Item -LiteralPath $(if (Test-Path -LiteralPath $y) { $y } else { "$store\$a" })).LastWriteTime).TotalMinutes
    if ($m -lt 1) { 'À l''instant' } elseif ($m -lt 60) { "Il y a $([Math]::Floor($m)) min" } elseif ($m -lt 1440) { "Il y a $([Math]::Floor($m / 60)) h" } else { "Il y a $([Math]::Floor($m / 1440)) j" }
}

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ShowInTaskbar="False" Topmost="True"
        ResizeMode="NoResize" SizeToContent="Height" Width="372" UseLayoutRounding="True"
        FontFamily="Segoe UI Variable Text, Segoe UI" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style TargetType="ToolTip">
      <Setter Property="OverridesDefaultStyle" Value="True"/><Setter Property="HasDropShadow" Value="False"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToolTip">
          <Border Background="#FF2A2A32" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="7" Padding="9,5" Margin="2">
            <ContentPresenter TextElement.Foreground="#ECECF1" TextElement.FontSize="11.5" TextElement.FontFamily="Segoe UI Variable Text, Segoe UI"/>
          </Border>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="IconBtn" TargetType="Button">
      <Setter Property="Width" Value="32"/><Setter Property="Height" Value="32"/>
      <Setter Property="Foreground" Value="#9C9CA8"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/><Setter Property="FontSize" Value="13"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="B" CornerRadius="8" Background="#00FFFFFF">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True">
              <Setter TargetName="B" Property="Background" Value="#14FFFFFF"/><Setter Property="Foreground" Value="#FFFFFF"/>
            </Trigger>
            <Trigger Property="IsPressed" Value="True"><Setter TargetName="B" Property="Background" Value="#0AFFFFFF"/></Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style TargetType="ScrollBar">
      <Setter Property="Width" Value="6"/><Setter Property="MinWidth" Value="6"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ScrollBar">
          <Track x:Name="PART_Track" IsDirectionReversed="True">
            <Track.Thumb><Thumb><Thumb.Template><ControlTemplate TargetType="Thumb"><Border CornerRadius="2" Background="#3AFFFFFF" Margin="2,0,0,0"/></ControlTemplate></Thumb.Template></Thumb></Track.Thumb>
          </Track>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid Margin="16">
    <Border x:Name="Card" CornerRadius="18" Background="#FF17171B" BorderBrush="#1FFFFFFF" BorderThickness="1" RenderTransformOrigin="1,1">
      <Border.Effect><DropShadowEffect BlurRadius="24" ShadowDepth="4" Opacity="0.5" Color="#000000"/></Border.Effect>
      <Border.RenderTransform>
        <TransformGroup><ScaleTransform x:Name="Zoom"/><TranslateTransform x:Name="Slide"/></TransformGroup>
      </Border.RenderTransform>
      <StackPanel Margin="12,10,12,12">
        <Grid Margin="4,0,0,10">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <ContentControl x:Name="Logo" Width="24" Height="24" Focusable="False"/>
          <StackPanel Grid.Column="1" Margin="10,0,0,0" Orientation="Horizontal" VerticalAlignment="Center">
            <TextBlock Text="Riot Switch" FontSize="13.5" FontWeight="SemiBold" Foreground="#F4F4F6"/>
            <TextBlock x:Name="Sub" FontSize="12" Foreground="#8A8A96" Margin="8,1,0,0"/>
          </StackPanel>
          <Button x:Name="Plus" Grid.Column="2" Style="{StaticResource IconBtn}" ToolTip="Ajouter un compte">
            <TextBlock Text="&#xE710;" RenderTransformOrigin="0.5,0.5">
              <TextBlock.RenderTransform><RotateTransform x:Name="PlusRot"/></TextBlock.RenderTransform>
            </TextBlock>
          </Button>
          <Button x:Name="Quit" Grid.Column="3" Style="{StaticResource IconBtn}" Content="&#xE7E8;" ToolTip="Quitter Riot Switch"/>
        </Grid>
        <Border x:Name="AddBox" CornerRadius="10" Background="#FF202027" BorderBrush="#FFFF4655" BorderThickness="1" Height="42" Padding="12,0,5,0" Margin="0,0,0,10" Visibility="Collapsed" ClipToBounds="True">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock x:Name="Ph" Text="Nom (vide = pseudo Riot)" Foreground="#8A8A96" FontSize="13" VerticalAlignment="Center" IsHitTestVisible="False"/>
            <TextBox x:Name="NameBox" Background="Transparent" BorderThickness="0" Foreground="#F4F4F6" CaretBrush="#FF4655" FontSize="13" VerticalAlignment="Center" Padding="-2,0,0,0" MaxLength="40"/>
            <Border x:Name="AddGo" Grid.Column="1" CornerRadius="7" Background="#FFD9303F" Padding="12,5,12,6" VerticalAlignment="Center" Cursor="Hand">
              <TextBlock Text="Ajouter" FontSize="12" FontWeight="SemiBold" Foreground="White"/>
            </Border>
          </Grid>
        </Border>
        <Border x:Name="Pending" CornerRadius="12" Background="#FF202027" Padding="14,12" Margin="0,0,0,10" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
            <Grid Width="16" Height="16" Margin="0,1,12,0" VerticalAlignment="Top">
              <Ellipse Stroke="#30FFFFFF" StrokeThickness="2"/>
              <Path Width="16" Height="16" Stretch="None" Stroke="#FF4655" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
                    Data="M8,1 A7,7 0 0 1 15,8" RenderTransformOrigin="0.5,0.5">
                <Path.RenderTransform><RotateTransform x:Name="Rot"/></Path.RenderTransform>
              </Path>
            </Grid>
            <StackPanel Grid.Column="1">
              <TextBlock x:Name="PendTitle" TextWrapping="Wrap" FontSize="13" FontWeight="SemiBold" Foreground="#F4F4F6"/>
              <TextBlock Text="Connecte-toi dans le Riot Client avec « Rester connecté » coché." TextWrapping="Wrap" FontSize="12" Foreground="#A6A6B2" Margin="0,3,0,8"/>
              <TextBlock x:Name="Cancel" Text="Annuler" FontSize="12" FontWeight="SemiBold" Foreground="#FF7A85" Cursor="Hand" HorizontalAlignment="Left"/>
            </StackPanel>
          </Grid>
        </Border>
        <Border x:Name="Unk" CornerRadius="12" Background="#FF202027" Padding="14,10" Margin="0,0,0,10" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <StackPanel>
              <TextBlock x:Name="UnkText" FontSize="13" FontWeight="SemiBold" Foreground="#F4F4F6" TextTrimming="CharacterEllipsis"/>
              <TextBlock Text="Connecté, mais pas encore enregistré" FontSize="11.5" Foreground="#A6A6B2" Margin="0,1,0,0"/>
            </StackPanel>
            <Border x:Name="UnkGo" Grid.Column="1" CornerRadius="7" Background="#FFD9303F" Padding="12,5,12,6" Margin="10,0,0,0" VerticalAlignment="Center" Cursor="Hand">
              <TextBlock Text="Enregistrer" FontSize="12" FontWeight="SemiBold" Foreground="White"/>
            </Border>
          </Grid>
        </Border>
        <StackPanel x:Name="Empty" Margin="0,22,0,24" HorizontalAlignment="Center">
          <TextBlock Text="Aucun compte" FontSize="15" FontWeight="SemiBold" Foreground="#F4F4F6" HorizontalAlignment="Center"/>
          <TextBlock Text="Ajoute ton premier compte avec le bouton +" FontSize="12" Foreground="#A6A6B2" HorizontalAlignment="Center" Margin="0,4,0,0"/>
        </StackPanel>
        <ScrollViewer x:Name="Scroll" MaxHeight="430" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="List"/></ScrollViewer>
        <Border x:Name="Status" CornerRadius="10" Background="#26FF4655" Padding="12,9" Margin="0,8,0,0" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
            <TextBlock Text="&#xE7BA;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="13" Foreground="#FF7A85" Margin="0,2,10,0"/>
            <TextBlock x:Name="StatusText" Grid.Column="1" FontSize="12" Foreground="#FFD0D4" TextWrapping="Wrap"/>
          </Grid>
        </Border>
        <Border x:Name="Undo" CornerRadius="10" Background="#FF2A2A32" Padding="12,9" Margin="0,8,0,0" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock x:Name="UndoText" FontSize="12" Foreground="#ECECF1" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="UndoGo" Grid.Column="1" Text="Annuler" FontSize="12" FontWeight="SemiBold" Foreground="#FF7A85" Cursor="Hand" Margin="12,0,0,0"/>
          </Grid>
        </Border>
        <Border x:Name="Upd" CornerRadius="10" Background="#213FCB7E" Padding="12,9" Margin="0,8,0,0" Cursor="Hand" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock x:Name="UpdText" FontSize="12" Foreground="#CDF5DD" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="UpdBtn" Grid.Column="1" Text="Installer" FontSize="12" FontWeight="SemiBold" Foreground="#5FE39A" Margin="12,0,0,0"/>
          </Grid>
        </Border>
        <Border Height="1" Background="#14FFFFFF" Margin="4,12,4,10"/>
        <Grid Margin="4,0,0,0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <TextBlock Text="Jeu à lancer" FontSize="12" Foreground="#C4C4CE" VerticalAlignment="Center"/>
          <Border Grid.Column="1" HorizontalAlignment="Right" CornerRadius="9" Background="#FF0F0F12" Padding="2">
            <Grid>
              <Border x:Name="Thumb" Width="0" CornerRadius="7" HorizontalAlignment="Left" Background="#FF34343E">
                <Border.RenderTransform><TranslateTransform x:Name="ThumbX"/></Border.RenderTransform>
              </Border>
              <StackPanel x:Name="Seg" Orientation="Horizontal"/>
            </Grid>
          </Border>
        </Grid>
        <Grid x:Name="OffRow" Margin="4,12,2,0" Background="#00FFFFFF" Cursor="Hand">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <StackPanel>
            <TextBlock Text="Apparaître hors ligne" FontSize="12" Foreground="#C4C4CE"/>
            <TextBlock Text="Tes amis ne te voient plus, le chat marche toujours" FontSize="11" Foreground="#8A8A96" Margin="0,1,0,0"/>
          </StackPanel>
          <Border x:Name="OffTog" Grid.Column="1" Width="36" Height="20" CornerRadius="10" VerticalAlignment="Center">
            <Ellipse Width="14" Height="14" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0">
              <Ellipse.RenderTransform><TranslateTransform x:Name="OffTogX"/></Ellipse.RenderTransform>
            </Ellipse>
          </Border>
        </Grid>
        <Grid x:Name="StartRow" Margin="4,12,2,0" Background="#00FFFFFF" Cursor="Hand">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBlock Text="Lancer avec Windows" FontSize="12" Foreground="#C4C4CE" VerticalAlignment="Center"/>
          <Border x:Name="Tog" Grid.Column="1" Width="36" Height="20" CornerRadius="10">
            <Ellipse Width="14" Height="14" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0">
              <Ellipse.RenderTransform><TranslateTransform x:Name="TogX"/></Ellipse.RenderTransform>
            </Ellipse>
          </Border>
        </Grid>
      </StackPanel>
    </Border>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
foreach ($n in 'Card', 'Zoom', 'Slide', 'Logo', 'Sub', 'Plus', 'PlusRot', 'Quit', 'Empty', 'Scroll', 'List', 'AddBox', 'AddGo', 'Ph', 'NameBox',
    'Pending', 'Rot', 'PendTitle', 'Cancel', 'Unk', 'UnkText', 'UnkGo', 'Status', 'StatusText', 'Undo', 'UndoText', 'UndoGo', 'Thumb', 'ThumbX', 'Seg',
    'StartRow', 'Tog', 'TogX', 'OffRow', 'OffTog', 'OffTogX', 'Upd', 'UpdText', 'UpdBtn') {
    Set-Variable "x$n" $win.FindName($n) -Scope Script
}
$xLogo.ToolTip = "Riot Switch $version · Ctrl+Alt+R"
$xLogo.Content = New-Logo 24

$avatarXaml = @'
    <Border x:Name="Av" Width="{AV}" Height="{AV}" CornerRadius="{AR}" Background="{ABG}" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
      <Border.RenderTransform><ScaleTransform/></Border.RenderTransform>
      <TextBlock Text="{INITIAL}" Foreground="{AFG}" FontSize="{AF}" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border>
    <StackPanel Grid.Column="1" Margin="12,0,6,0" VerticalAlignment="Center">
      <StackPanel x:Name="NameLine" Orientation="Horizontal">
        <TextBlock x:Name="Name" Text="{NAME}" FontSize="{NF}" FontWeight="SemiBold" Foreground="#F4F4F6" TextTrimming="CharacterEllipsis" MaxWidth="{NW}"/>
        <TextBlock x:Name="RankTxt" FontSize="11.5" FontWeight="SemiBold" Margin="8,1,0,0" VerticalAlignment="Center" Visibility="Collapsed"/>
        <Border x:Name="TagPill" CornerRadius="5" Padding="6,0,6,1" Margin="8,1,0,0" VerticalAlignment="Center" Visibility="Collapsed">
          <TextBlock x:Name="TagText" FontSize="10.5" FontWeight="SemiBold"/>
        </Border>
      </StackPanel>
      <TextBox x:Name="Edit" Visibility="Collapsed" FontSize="13" Foreground="#F4F4F6" Background="#FF0F0F12" BorderThickness="0" CaretBrush="#FF4655" Padding="4,2" Margin="-6,-2,0,-1" MaxLength="40"/>
      <TextBlock x:Name="Sub" Text="{SUB}" FontSize="11.5" Foreground="{SUBC}" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
    </StackPanel>
    <Path x:Name="Spin" Grid.Column="2" Width="14" Height="14" Stretch="None" Stroke="#FF4655" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
          Data="M7,1 A6,6 0 0 1 13,7" RenderTransformOrigin="0.5,0.5" VerticalAlignment="Center" Margin="0,0,6,0" Visibility="Collapsed">
      <Path.RenderTransform><RotateTransform/></Path.RenderTransform>
    </Path>
    <Border x:Name="More" Grid.Column="3" Width="30" Height="30" CornerRadius="8" Background="#00FFFFFF" ToolTip="Options du compte" VerticalAlignment="Center">
      <TextBlock Text="&#xE712;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="13" Foreground="#8A8A96" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border>
'@
$cols = '<Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>'
$ns = 'xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"'
$rowXaml = "<Border $ns CornerRadius=`"12`" Padding=`"8,8,6,8`" Margin=`"0,0,0,2`" Cursor=`"Hand`" Focusable=`"True`" FocusVisualStyle=`"{x:Null}`"><Border.RenderTransform><TranslateTransform/></Border.RenderTransform><Grid>$cols$avatarXaml</Grid></Border>"
$heroXaml = "<Border $ns CornerRadius=`"14`" Padding=`"12,12,8,12`" Margin=`"0,0,0,10`"><Border.RenderTransform><TranslateTransform/></Border.RenderTransform><StackPanel><Grid x:Name=`"Banner`" Height=`"88`" Margin=`"-12,-12,-8,12`" Visibility=`"Collapsed`"/><Grid>$cols$avatarXaml</Grid>" + @'
  <Grid Margin="0,12,4,0">
    <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="2,0,0,0">
      <Ellipse x:Name="Dot" Width="8" Height="8" Fill="#6E6E7A" VerticalAlignment="Center" Margin="0,1,8,0"/>
      <TextBlock x:Name="State" FontSize="12" Foreground="#C4C4CE"/>
    </StackPanel>
    <Border x:Name="Play" Grid.Column="1" CornerRadius="9" Background="#FFD9303F" Padding="16,7,16,8" Cursor="Hand">
      <TextBlock x:Name="PlayText" FontSize="12.5" FontWeight="SemiBold" Foreground="White"/>
    </Border>
  </Grid>
</StackPanel></Border>
'@

function Fade-Bg($el, $hex, $ms = 150) {
    $an = New-Object Windows.Media.Animation.ColorAnimation((Col $hex), (Ms $ms))
    $el.Background.BeginAnimation([Windows.Media.SolidColorBrush]::ColorProperty, $an)
}
function Set-Scale($el, $v, $ms = 160) {
    $st = $el.RenderTransform
    $st.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (Anim $v $ms))
    $st.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (Anim $v $ms))
}
function Start-Spin($rotate, $ms = 900) {
    $a = New-Object Windows.Media.Animation.DoubleAnimation(0, 360, (Ms $ms))
    $a.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
    $rotate.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, $a)
}
function Get-RankColor($r) { if ($r) { $k = $r.Split(' ')[0]; if ($rankColors.Contains($k)) { $rankColors[$k] } } }

$profDir = "$store\.profils"
$script:pics = @{}
function Get-Pic($file) {
    $f = "$profDir\img\$file"
    if ($file -and $script:pics.ContainsKey($file)) { return $script:pics[$file] }
    if (-not $file -or -not (Test-Path -LiteralPath $f)) { return }
    try {
        $b = New-Object Windows.Media.Imaging.BitmapImage
        $m = New-Object IO.MemoryStream(, [IO.File]::ReadAllBytes($f))
        $b.BeginInit(); $b.CacheOption = 'OnLoad'; if ($file -notlike 'val-*') { $b.DecodePixelWidth = $(if ($file -like '*-icone*') { 128 } else { 640 }) }
        $b.StreamSource = $m; $b.EndInit(); $b.Freeze()
        $script:pics[$file] = $b; $b
    } catch { Write-Log "Image $file illisible, elle sera retéléchargée"; Remove-Item -LiteralPath $f -ErrorAction SilentlyContinue }
}
function Get-Profile($sub) { if ($sub) { try { [IO.File]::ReadAllText("$profDir\$sub.json") | ConvertFrom-Json } catch { } } }
function New-PicBrush($b, $y = 0.5) {
    $br = New-Object Windows.Media.ImageBrush($b); $br.Stretch = 'UniformToFill'; $br.Viewbox = New-Object Windows.Rect(0.06, 0.06, 0.88, 0.88); $br.AlignmentY = $(if ($y -lt 0.5) { 'Top' } else { 'Center' })
    [Windows.Media.RenderOptions]::SetBitmapScalingMode($br, 'HighQuality'); $br
}
function Set-RowArt($row, $sub, $game) {
    $pf = Get-Profile $sub
    if (-not $pf) { return }
    $val = $(if ($pf.card) { @{ Icon = Get-Pic "val-$($pf.card)-icone.png"; Wide = Get-Pic "val-$($pf.card)-large.png"; Top = 0.5 } })
    $lol = $(if ($pf.icon -or $pf.skin) { @{ Icon = Get-Pic "lol-$($pf.icon)-icone.jpg"; Wide = Get-Pic "lol-$($pf.skin)-large.jpg"; Top = 0.2 } })
    $set = @($(if ($game -eq 'league_of_legends') { $lol, $val } else { $val, $lol }) | Where-Object { $_ })
    $ic = $set | Where-Object { $_.Icon } | Select-Object -First 1
    if ($ic) { $av = $row.FindName('Av'); $av.Background = New-PicBrush $ic.Icon; $av.Child.Visibility = 'Collapsed' }
    $ban = $row.FindName('Banner')
    $wide = @($set | Where-Object { $_.Wide }); if ($game -ne 'riot_client') { $wide = @($wide | Select-Object -First 1) }
    if (-not $ban -or -not $wide) { return }
    for ($i = 0; $i -lt $wide.Count; $i++) {
        $ban.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition))
        $b = New-Object Windows.Controls.Border -Property @{ Background = (New-PicBrush $wide[$i].Wide $wide[$i].Top)
            CornerRadius = (New-Object Windows.CornerRadius($(if ($i -eq 0) { 14 } else { 0 }), $(if ($i -eq $wide.Count - 1) { 14 } else { 0 }), 0, 0)) }
        [Windows.Controls.Grid]::SetColumn($b, $i); [void]$ban.Children.Add($b)
    }
    $fade = New-Object Windows.Controls.Border -Property @{ Background = (New-Object Windows.Media.LinearGradientBrush((Col '#00222229'), (Col '#FF222229'), (New-Object Windows.Point(0, 0.55)), (New-Object Windows.Point(0, 1)))); Margin = '0,0,0,-1' }
    [Windows.Controls.Grid]::SetColumnSpan($fade, $wide.Count); [void]$ban.Children.Add($fade)
    $ban.Visibility = 'Visible'
}

function New-Row($a, $on) {
    $e = { param($t) [Security.SecurityElement]::Escape($t) }
    $rank = (Get-Tags $rankFile)[$a]; $rc2 = Get-RankColor $rank
    $re = Test-Path -LiteralPath "$store\$a\.relogin"
    $claims = Get-Claims "$store\$a"; $id = Get-RiotId $claims
    $pf = Get-Profile $claims.sub
    $rr = $(if ($rank -and $pf -and $null -ne $pf.rr -and $pf.rr -ge 0) { "$($pf.rr) RR$(if ($pf.gain) { ' ({0:+0;-0})' -f [int]$pf.gain })" })
    $sub = if ($re) { 'Reconnexion nécessaire' } else { (@($id, $(if ($rr) { $rr } elseif (-not $on) { Get-Ago $a })) | Where-Object { $_ }) -join ' · ' }
    $tg = (Get-Tags)[$a]
    $nw = [int]($(if ($on) { 194 } else { 208 }) - $(if ($rank) { $rank.Length * 6.8 + 8 } else { 0 }) - $(if ($tg) { $tg.Length * 6.5 + 20 } else { 0 }))
    $x = $(if ($on) { $heroXaml } else { $rowXaml })
    $map = [ordered]@{ '{AV}' = $(if ($on) { '46' } else { '36' }); '{AR}' = $(if ($on) { '13' } else { '10' }); '{AF}' = $(if ($on) { '19' } else { '14.5' })
        '{NF}' = $(if ($on) { '16' } else { '13' }); '{NW}' = "$nw"
        '{ABG}' = $(if ($rc2) { $rc2 -replace '^#', '#30' } else { '#FF2E2E37' }); '{AFG}' = $(if ($rc2) { $rc2 } else { '#D2D2DA' })
        '{SUBC}' = $(if ($re) { '#FF7A85' } else { '#9C9CA8' }); '{INITIAL}' = (& $e $a.Substring(0, 1).ToUpper()); '{SUB}' = (& $e $sub); '{NAME}' = (& $e $a) }
    foreach ($k in $map.Keys) { $x = $x.Replace($k, $map[$k]) }
    $row = [Windows.Markup.XamlReader]::Parse($x)
    $row.Tag = $a
    $row.Background = New-Object Windows.Media.SolidColorBrush((Col $(if ($on) { '#FF222229' } else { '#00FFFFFF' })))
    if ($rc2) { $rt = $row.FindName('RankTxt'); $rt.Text = $rank; $rt.Foreground = Br $rc2; $rt.Visibility = 'Visible' }
    if ($rr -and -not $re) { $row.FindName('Sub').ToolTip = "$rr$(if ($pf.gain) { ', dernière partie classée entre parenthèses' })$(if (-not $on) { "`nCompte utilisé : $((Get-Ago $a).ToLower())" })" }
    Set-RowTag $row $tg
    $gm = (Get-Tags $gameFile)[$a]
    try { Set-RowArt $row $claims.sub $(if ($gm) { $gm } else { Get-GlobalLaunch }) } catch { Write-Log "Image de « $a » : $($_.Exception.Message)" }
    if ($on) {
        $pl = $row.FindName('Play'); $pl.Background = Br '#FFD9303F'
        $pl.Add_MouseEnter({ $this.Opacity = 0.88 }); $pl.Add_MouseLeave({ $this.Opacity = 1 })
        $pl.Add_MouseLeftButtonUp({ $_.Handled = $true; Start-Current })
    } else {
        $row.Add_MouseEnter({ Fade-Bg $this '#12FFFFFF' })
        $row.Add_MouseLeave({ if (-not $this.IsKeyboardFocused) { Fade-Bg $this '#00FFFFFF' } })
        $row.Add_GotKeyboardFocus({ if ($_.NewFocus -eq $this) { Fade-Bg $this '#1CFFFFFF' } })
        $row.Add_LostKeyboardFocus({ Fade-Bg $this '#00FFFFFF' })
        $row.Add_KeyDown({ if ($_.Key -eq 'Return' -and -not $script:editing -and $this.IsKeyboardFocused) { $_.Handled = $true; Switch-To $this.Tag } })
        $row.Add_MouseLeftButtonDown({ if (-not $script:editing) { Set-Scale $this.FindName('Av') 0.94 90 } })
        $row.Add_MouseLeftButtonUp({ if (-not $script:editing) { Set-Scale $this.FindName('Av') 1; Switch-To $this.Tag } })
    }
    $row.Add_MouseRightButtonUp({ $_.Handled = $true; Toggle-Picker $this })
    $more = $row.FindName('More'); $more.Tag = $row; $more.Cursor = 'Hand'
    $more.Add_MouseEnter({ $this.Background = Br '#1AFFFFFF'; $this.Child.Foreground = Br '#FFFFFF' })
    $more.Add_MouseLeave({ $this.Background = Br '#00FFFFFF'; $this.Child.Foreground = Br '#8A8A96' })
    $more.Add_MouseLeftButtonDown({ $_.Handled = $true })
    $more.Add_MouseLeftButtonUp({ $_.Handled = $true; Toggle-Picker $this.Tag })
    $ed = $row.FindName('Edit'); $ed.Tag = $a
    $ed.Add_KeyDown({
        if ($_.Key -eq 'Return') { $_.Handled = $true; Rename-Account $this.Tag $this.Text }
        elseif ($_.Key -eq 'Escape') { $_.Handled = $true; $script:editing = $null; Update-List }
    })
    $ed.Add_LostKeyboardFocus({ if ($script:editing -eq $this.Tag) { Rename-Account $this.Tag $this.Text } })
    $row
}

function Set-RowTag($row, $t) {
    $p = $row.FindName('TagPill')
    if (-not $t -or -not $tagColors.Contains($t)) { $p.Visibility = 'Collapsed'; return }
    $c = $tagColors[$t]
    $row.FindName('TagText').Text = $t
    $row.FindName('TagText').Foreground = Br $c
    $p.Background = Br ($c -replace '^#', '#26')
    $p.Visibility = 'Visible'
}

$script:stateText = $null
function Update-State {
    $h = $xList.Children | Where-Object { $_ -is [Windows.Controls.Border] -and $_.FindName('State') } | Select-Object -First 1
    if (-not $h) { return }
    $game = Test-InGame; $open = [bool](Get-Process 'Riot Client', LeagueClient -ErrorAction SilentlyContinue)
    $hid = ((Test-RelayLive) -and [RsOffline]::Status -ne 'chat') -or (Get-Process Deceive -ErrorAction SilentlyContinue)
    $s, $c = if ($script:busy) { 'Un instant…', '#FFC06B' }
        elseif ($game) { $(if ($hid) { 'En jeu, invisible' } else { 'En jeu' }), '#FF7A85' }
        elseif ($open) { if ($hid) { 'Invisible pour tes amis', '#C29BFF' } else { 'En ligne', '#3FCB7E' } }
        else { 'Riot est fermé', '#6E6E7A' }
    $h.FindName('State').Text = $s; $h.FindName('Dot').Fill = Br $c
    $pl = $h.FindName('Play')
    $pl.Visibility = $(if ($game) { 'Collapsed' } else { 'Visible' })
    $h.FindName('PlayText').Text = @{ riot_client = 'Ouvrir Riot'; valorant = 'Lancer VALORANT'; league_of_legends = 'Lancer LoL' }[(Get-Launch)]
}
function Start-Current {
    if (-not (Test-CanAct)) { return }
    if (Get-Process 'Riot Client' -ErrorAction SilentlyContinue) { Start-Process $rc (Get-LaunchArgs) }
    else { Close-RiotThen 'relaunch' $null }
    Update-State; $hideTimer.Start()
}

function New-Chip($text, $color, [bool]$on, $tag) {
    $t = New-Object Windows.Controls.TextBlock -Property @{ Text = $text; FontSize = 11.5; FontWeight = 'SemiBold'; Foreground = (Br $(if ($on) { '#17171B' } else { $color })) }
    $b = New-Object Windows.Controls.Border -Property @{ CornerRadius = 7; Padding = '9,3,9,4'; Margin = '0,0,5,5'; Cursor = 'Hand'; Child = $t; Tag = $tag
        Background = (Br $(if ($on) { $color } else { $color -replace '^#', '#1F' })) }
    $b.Add_MouseEnter({ $this.Opacity = 0.8 })
    $b.Add_MouseLeave({ $this.Opacity = 1 })
    $b.Add_MouseLeftButtonUp({
        $a, $kind, $v = $this.Tag
        switch ($kind) {
            'copy' { [Windows.Clipboard]::SetDataObject($v, $true); $this.Child.Text = 'Copié' }
            'edit' { $r = Find-Row $a; Toggle-Picker $r; Start-Edit $r }
            'del' { Remove-Account $a }
            default {
                $f = $kindFiles[$kind]; $now = "$((Get-Tags $f)[$a])".Split(' ')[0]
                Set-Tag $a $(if ($v -eq $now) { $null } else { $v }) $f
                Update-List; Toggle-Picker (Find-Row $a) -Still
            }
        }
    })
    $b
}
function Toggle-Picker($row, [switch]$Still) {
    if (-not $row -or $script:busy) { return }
    $open = $xList.Children | Where-Object { $_.Tag -eq '#picker' } | Select-Object -First 1
    if ($open) { $xList.Children.Remove($open); if ($open.Uid -eq $row.Tag) { return } }
    $a = $row.Tag; $on = $a -eq (Get-Current)
    $stack = New-Object Windows.Controls.StackPanel
    $games = [ordered]@{ riot_client = '#B8B8C4'; valorant = '#FF7A85'; league_of_legends = '#E8C252' }
    foreach ($set in @(@('Type', 'tag', $tagColors), @('Rang', 'rank', $rankColors), @('Jeu', 'game', $games))) {
        $now = "$((Get-Tags $kindFiles[$set[1]])[$a])".Split(' ')[0]
        $g = New-Object Windows.Controls.DockPanel
        [void]$g.Children.Add((New-Object Windows.Controls.TextBlock -Property @{ Text = $set[0]; Width = 42; FontSize = 11.5; Foreground = (Br '#9C9CA8'); Margin = '0,4,0,0' }))
        $wrap = New-Object Windows.Controls.WrapPanel
        foreach ($k in $set[2].Keys) { [void]$wrap.Children.Add((New-Chip $(if ($set[1] -eq 'game') { $products[$k] } else { $k }) $set[2][$k] ($k -eq $now) @($a, $set[1], $k))) }
        [void]$g.Children.Add($wrap); [void]$stack.Children.Add($g)
    }
    [void]$stack.Children.Add((New-Object Windows.Controls.Border -Property @{ Height = 1; Background = (Br '#14FFFFFF'); Margin = '0,4,5,9' }))
    $acts = New-Object Windows.Controls.WrapPanel
    $id = Get-RiotId (Get-Claims "$store\$a")
    if ($id) { [void]$acts.Children.Add((New-Chip 'Copier le Riot ID' '#D2D2DA' $false @($a, 'copy', $id))) }
    [void]$acts.Children.Add((New-Chip 'Renommer' '#D2D2DA' $false @($a, 'edit', '')))
    [void]$acts.Children.Add((New-Chip 'Supprimer' '#FF7A85' $false @($a, 'del', '')))
    [void]$stack.Children.Add($acts)
    $p = New-Object Windows.Controls.Border -Property @{ Tag = '#picker'; Uid = $a; CornerRadius = 12; Padding = '12,11,7,6'; Margin = $(if ($on) { '0,-4,0,10' } else { '0,0,0,8' }); Child = $stack
        Background = (Br '#FF1E1E24'); RenderTransform = (New-Object Windows.Media.TranslateTransform) }
    $xList.Children.Insert($xList.Children.IndexOf($row) + 1, $p)
    $p.UpdateLayout(); $p.BringIntoView()
    if ($Still) { return }
    $p.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 160 0))
    $p.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 200 -6 0 (Ease Quintic)))
}
function Test-Idle { -not $script:busy -and -not $script:pending -and -not $script:editing -and -not ($xList.Children | Where-Object { $_.Tag -eq '#picker' }) }

function Find-Row($a) { $xList.Children | Where-Object { $_.Tag -eq $a } | Select-Object -First 1 }

function Animate-Rows {
    $i = 0
    foreach ($r in $xList.Children) {
        $r.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0 ($i * 25)))
        if ($r.RenderTransform -is [Windows.Media.TranslateTransform]) { $r.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 240 6 ($i * 25) (Ease Quintic))) }
        $i++
    }
}

function Update-List([switch]$Animate) {
    $script:editing = $null
    if (-not $script:busy -and -not $script:pending) { try { Sync-Current } catch { Write-Log "Sync: $($_.Exception.Message)" } }
    $accounts = Get-Accounts
    $c = Get-Current; if ($c -notin $accounts) { $c = $null }
    $script:others = @($accounts | Where-Object { $_ -ne $c })
    $xList.Children.Clear()
    foreach ($a in @($c) + $script:others) {
        if (-not $a) { continue }
        try { [void]$xList.Children.Add((New-Row $a ($a -eq $c))) } catch { Write-Log "New-Row $a : $($_.Exception.Message)" }
    }
    $xEmpty.Visibility = $(if ($accounts) { 'Collapsed' } else { 'Visible' })
    $xSub.Text = switch ($accounts.Count) { 0 { '' } 1 { '1 compte' } default { "$_ comptes" } }
    $live = if (-not $script:busy -and -not $script:pending -and (Test-Session)) { Get-Claims $data }
    $script:unk = if ($live -and $live.sub -and -not (Find-AccountBySub $live.sub)) { $live }
    if ($script:unk) { $xUnkText.Text = $(if ($n = Get-RiotId $live) { $n } else { 'Compte Riot' }) }
    $xUnk.Visibility = $(if ($script:unk) { 'Visible' } else { 'Collapsed' })
    Update-State
    if ($Animate -and $win.IsVisible) { Animate-Rows }
    if ($tray) { $t = $(if ($c) { "Riot Switch · $c" } else { 'Riot Switch' }); $tray.Text = $t.Substring(0, [Math]::Min(63, $t.Length)) }
}

$script:trashed = $null
$undoTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(8) }
$undoTimer.Add_Tick({ Clear-Trash })
function Clear-Trash {
    $undoTimer.Stop(); $xUndo.Visibility = 'Collapsed'
    Remove-Item -LiteralPath "$store\.corbeille" -Recurse -Force -ErrorAction SilentlyContinue
    if ($script:trashed -and -not (Test-Path -LiteralPath "$store\$script:trashed")) { foreach ($f in $kindFiles.Values) { Set-Tag $script:trashed $null $f } }
    $script:trashed = $null
}
function Remove-Account($a) {
    if (-not $a -or $script:busy -or $script:pending) { return }
    Clear-Trash
    try { Move-Dir "$store\$a" "$store\.corbeille" } catch { Show-Error 'Suppression impossible, réessaie.'; return }
    $script:trashed = $a; $script:trashCur = (Get-Current) -eq $a
    if ($script:trashCur) { Remove-Item $cur -ErrorAction SilentlyContinue }
    Update-List
    $xUndoText.Text = "« $a » supprimé"; $xUndo.Visibility = 'Visible'; $undoTimer.Start()
}
function Restore-Trash {
    $a = $script:trashed
    if (-not $a) { return }
    if (Test-Path -LiteralPath "$store\$a") { Show-Error "« $a » existe déjà."; return }
    try { Move-Dir "$store\.corbeille" "$store\$a" } catch { Show-Error 'Restauration impossible.'; return }
    if ($script:trashCur) { Set-Content $cur $a }
    $script:trashed = $null; Clear-Trash; Update-List
}
$xUndoGo.Add_MouseLeftButtonUp({ Restore-Trash })

function Clean-Name($n) { ($n -replace '[\\/:*?"<>|#\[\]]', '').Trim().Trim('.').Trim() }
$script:editing = $null
function Start-Edit($row) {
    if ($script:busy -or $script:pending) { return }
    $script:editing = $row.Tag
    $row.FindName('NameLine').Visibility = 'Collapsed'
    $ed = $row.FindName('Edit'); $ed.Text = $row.Tag; $ed.Visibility = 'Visible'
    $row.UpdateLayout(); [void]$ed.Focus(); $ed.SelectAll()
}
function Rename-Account($old, $new) {
    $script:editing = $null
    $new = Clean-Name $new
    if (-not $new -or $new -ceq $old -or $script:busy -or $script:pending) { Update-List; return }
    if ($new -ine $old -and (Test-Path -LiteralPath "$store\$new")) { Update-List; Show-Error "« $new » existe déjà."; return }
    try {
        Move-Dir "$store\$old" "$store\.renommage"
        try { Move-Dir "$store\.renommage" "$store\$new" }
        catch { Move-Dir "$store\.renommage" "$store\$old"; throw }
        if ((Get-Current) -eq $old) { Set-Content $cur $new }
        foreach ($f in $kindFiles.Values) { $t = (Get-Tags $f)[$old]; if ($t) { Set-Tag $old $null $f; Set-Tag $new $t $f } }
    } catch { Write-Log "Rename: $($_.Exception.Message)"; Show-Error 'Renommage impossible.' }
    Update-List
}

$script:errTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(4) }
$script:errTimer.Add_Tick({ $script:errTimer.Stop(); $xStatus.Visibility = 'Collapsed' })
function Show-Error($t) {
    if (-not $win.IsVisible -or $script:hiding) { if ($tray) { $tray.ShowBalloonTip(6000, 'Riot Switch', $t, 'Warning') }; return }
    $hideTimer.Stop()
    $xStatusText.Text = $t; $xStatus.Visibility = 'Visible'
    $xStatus.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0))
    $script:errTimer.Stop(); $script:errTimer.Interval = [TimeSpan]::FromSeconds([Math]::Max(4, $t.Length / 14)); $script:errTimer.Start()
}

$products = [ordered]@{ riot_client = 'Client'; valorant = 'VALORANT'; league_of_legends = 'LoL' }
foreach ($k in $products.Keys) {
    $t = New-Object Windows.Controls.TextBlock -Property @{ Text = $products[$k]; FontSize = 11.5; FontWeight = 'SemiBold'; Foreground = (Br '#A6A6B2') }
    $b = New-Object Windows.Controls.Border -Property @{ CornerRadius = 7; Padding = '10,4'; Cursor = 'Hand'; Tag = $k; Child = $t; Background = (Br '#00FFFFFF') }
    $b.Add_MouseEnter({ if ($this.Tag -ne (Get-GlobalLaunch)) { $this.Child.Foreground = Br '#D8D8E0' } })
    $b.Add_MouseLeave({ if ($this.Tag -ne (Get-GlobalLaunch)) { $this.Child.Foreground = Br '#A6A6B2' } })
    $b.Add_MouseLeftButtonUp({ Set-Content $launchFile $this.Tag; Move-Thumb $true; Update-State })
    [void]$xSeg.Children.Add($b)
}
function Move-Thumb([bool]$animate) {
    $sel = Get-GlobalLaunch
    $item = $xSeg.Children | Where-Object { $_.Tag -eq $sel } | Select-Object -First 1
    foreach ($c in $xSeg.Children) { $c.Child.Foreground = Br $(if ($c.Tag -eq $sel) { '#FFFFFF' } else { '#A6A6B2' }) }
    if (-not $item -or $item.ActualWidth -eq 0) { return }
    $x = $item.TranslatePoint((New-Object Windows.Point(0, 0)), $xSeg).X
    if ($animate) {
        $xThumbX.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, (Anim $x 300 $null 0 (Ease Quintic)))
        $xThumb.BeginAnimation([Windows.FrameworkElement]::WidthProperty, (Anim $item.ActualWidth 300 $null 0 (Ease Quintic)))
    } else {
        $xThumbX.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, $null)
        $xThumb.BeginAnimation([Windows.FrameworkElement]::WidthProperty, $null)
        $xThumbX.X = $x; $xThumb.Width = $item.ActualWidth
    }
}

$startLnk = "$([Environment]::GetFolderPath('Startup'))\Riot Switch.lnk"
$vbs = "$PSScriptRoot\RiotSwitch.vbs"
$xTog.Background = New-Object Windows.Media.SolidColorBrush((Col '#26FFFFFF'))
$xOffTog.Background = New-Object Windows.Media.SolidColorBrush((Col '#26FFFFFF'))
function Set-Toggle([bool]$on, [bool]$animate, $tog = $xTog, $knob = $xTogX) {
    $ms = if ($animate) { 260 } else { 1 }
    Fade-Bg $tog $(if ($on) { '#FF4655' } else { '#26FFFFFF' }) $ms
    $knob.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, (Anim $(if ($on) { 15 } else { 0 }) $ms $null 0 (Ease Quintic)))
}
$approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder'
function Test-Startup {
    if (-not (Test-Path $startLnk)) { return $false }
    $v = (Get-ItemProperty $approved -ErrorAction SilentlyContinue).'Riot Switch.lnk'
    -not ($v -and ($v[0] -band 1))
}
function Set-Startup([bool]$on) {
    if (-not $on) { Remove-Item $startLnk -ErrorAction SilentlyContinue; return }
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($startLnk)
    $s.TargetPath = "$env:WINDIR\System32\wscript.exe"; $s.Arguments = "`"$vbs`""
    $s.IconLocation = "$PSScriptRoot\RiotSwitch.ico,0"; $s.Save()
    Remove-ItemProperty $approved 'Riot Switch.lnk' -ErrorAction SilentlyContinue
}
$xStartRow.Add_MouseLeftButtonUp({
    try { Set-Startup (-not (Test-Startup)) } catch { Show-Error 'Impossible de modifier le démarrage automatique.' }
    Set-Toggle (Test-Startup) $true
})
if (-not (Test-Path $vbs)) { $xStartRow.Visibility = 'Collapsed' }

$offFile = "$store\.offline"
function Test-Offline { Test-Path $offFile }
function Get-Deceive {
    foreach ($p in "$PSScriptRoot\Deceive.exe", "$env:USERPROFILE\Downloads\Deceive.exe") { if (Test-Path $p) { return $p } }
    try {
        $rel = Invoke-RestMethod 'https://api.github.com/repos/molenzwiebel/Deceive/releases/latest' -TimeoutSec 15
        $url = ($rel.assets | Where-Object name -eq 'Deceive.exe' | Select-Object -First 1).browser_download_url
        Invoke-WebRequest $url -OutFile "$PSScriptRoot\Deceive.exe" -UseBasicParsing -TimeoutSec 60
        "$PSScriptRoot\Deceive.exe"
    } catch { Write-Log "Deceive: $($_.Exception.Message)"; Show-Error 'Téléchargement de Deceive impossible.' }
}
$relayCs = @'
using System;
using System.Collections.Generic;
using System.IO;
using System.Linq;
using System.Net;
using System.Net.Security;
using System.Net.Sockets;
using System.Security.Authentication;
using System.Security.Cryptography;
using System.Security.Cryptography.X509Certificates;
using System.Text;
using System.Threading;
using System.Web.Script.Serialization;
using System.Xml;
using System.Xml.Linq;

public static class RsOffline
{
    public static string Status = "offline";
    public static string LocalHost = "127.0.0.1";
    public static string LogPath;
    public static int ChatPort, ConfigPort;
    public static string RealHost;
    public static int RealPort;
    static X509Certificate2 cert;
    static TcpListener chatL, cfgL;
    static readonly List<Conn> conns = new List<Conn>();
    static readonly object logLock = new object();

    public static void Log(string m)
    {
        if (LogPath == null) return;
        try { lock (logLock) File.AppendAllText(LogPath, DateTime.Now.ToString("HH:mm:ss.fff") + " " + m + "\r\n"); } catch { }
    }


    public static X509Certificate2 LoadPfx(string path, string pass)
    {
        var all = new X509Certificate2Collection();
        all.Import(path, pass, X509KeyStorageFlags.UserKeySet | X509KeyStorageFlags.PersistKeySet);
        X509Certificate2 leaf = null;
        var ca = new X509Store(StoreName.CertificateAuthority, StoreLocation.CurrentUser);
        ca.Open(OpenFlags.ReadWrite);
        foreach (var c in all)
        {
            if (c.HasPrivateKey) leaf = c;
            else if (c.Subject != c.Issuer) ca.Add(c);
        }
        ca.Close();
        return leaf;
    }

    public static void Start(X509Certificate2 certificate)
    {
        Stop();
        greeted = false;
        cert = certificate;
        ServicePointManager.SecurityProtocol = SecurityProtocolType.Tls12;
        chatL = new TcpListener(IPAddress.Loopback, 0); chatL.Start(); ChatPort = ((IPEndPoint)chatL.LocalEndpoint).Port;
        cfgL = new TcpListener(IPAddress.Loopback, 0); cfgL.Start(); ConfigPort = ((IPEndPoint)cfgL.LocalEndpoint).Port;
        var cl = cfgL; var ch = chatL;
        Spawn(() => Accept(cl, ServeConfig));
        Spawn(() => Accept(ch, ServeChat));
        Log("relais prêt config=" + ConfigPort + " chat=" + ChatPort);
    }

    public static void Stop()
    {
        try { if (chatL != null) chatL.Stop(); } catch { }
        try { if (cfgL != null) cfgL.Stop(); } catch { }
        lock (conns) { foreach (var c in conns.ToArray()) c.Close(); conns.Clear(); }
        chatL = cfgL = null;
    }

    public static bool Running { get { return chatL != null; } }

    public static string OffFile;
    public static bool Bot = true;
    static bool greeted;
    static int changes;
    public static int GreetMs = 8000;
    const string BotId = "5b7e2c41-9d3a-4f6e-8c12-7a0e4d9b3f61";
    const string BotJid = BotId + "@eu1.pvp.net";
    const string BotName = "Ethone";

    public static void SetStatus(string s)
    {
        if (s == Status) return;
        Status = s;
        try { if (OffFile != null) { if (s == "chat") File.Delete(OffFile); else File.WriteAllText(OffFile, s); } } catch { }
        changes++;
        Conn[] all; lock (conns) all = conns.ToArray();
        foreach (var c in all) { c.Resend(); c.BotPresence(); }
        if (s != "chat") { var last = all.LastOrDefault(c => c.HasBot); if (last != null) last.Say(StatusText()); }
    }

    static string StatusText()
    {
        if (Status == "offline") return "Hors ligne. Écris « on » pour revenir.";
        if (Status == "mobile") return "Sur mobile. Écris « on » ou « off ».";
        return "En ligne. Écris « off » pour disparaître.";
    }

    static string Command(string body)
    {
        var b = body.Trim().ToLowerInvariant().Replace("-", " ");
        if (b == "online" || b == "en ligne" || b == "on" || b == "visible") return "chat";
        if (b == "offline" || b == "hors ligne" || b == "off" || b == "invisible") return "offline";
        if (b == "mobile") return "mobile";
        return null;
    }

    static void Spawn(ThreadStart f) { new Thread(() => { try { f(); } catch (Exception e) { Log("erreur: " + e.Message); } }) { IsBackground = true }.Start(); }

    static void Accept(TcpListener l, Action<TcpClient> serve)
    {
        while (true)
        {
            TcpClient c;
            try { c = l.AcceptTcpClient(); } catch { return; }
            Spawn(() => { try { serve(c); } catch (Exception e) { Log("erreur: " + e.Message + (e.InnerException != null ? " | " + e.InnerException.Message : "")); try { c.Close(); } catch { } } });
        }
    }

    static void ServeConfig(TcpClient client)
    {
        using (client)
        {
            var s = client.GetStream();
            var head = ReadHead(s);
            if (head == null) return;
            var lines = head.Split(new[] { "\r\n" }, StringSplitOptions.None);
            var path = lines[0].Split(' ')[1];
            var h = new Dictionary<string, string>(StringComparer.OrdinalIgnoreCase);
            foreach (var line in lines.Skip(1)) { var i = line.IndexOf(':'); if (i > 0) h[line.Substring(0, i).Trim()] = line.Substring(i + 1).Trim(); }

            var req = (HttpWebRequest)WebRequest.Create("https://clientconfig.rpg.riotgames.com" + path);
            req.AutomaticDecompression = DecompressionMethods.GZip | DecompressionMethods.Deflate;
            string v;
            if (h.TryGetValue("User-Agent", out v)) req.UserAgent = v;
            if (h.TryGetValue("Authorization", out v)) req.Headers["Authorization"] = v;
            if (h.TryGetValue("X-Riot-Entitlements-JWT", out v)) req.Headers["X-Riot-Entitlements-JWT"] = v;
            int code; string body;
            try { using (var r = (HttpWebResponse)req.GetResponse()) { code = (int)r.StatusCode; body = new StreamReader(r.GetResponseStream()).ReadToEnd(); } }
            catch (WebException e)
            {
                var r = e.Response as HttpWebResponse;
                if (r == null) throw;
                code = (int)r.StatusCode; body = new StreamReader(r.GetResponseStream()).ReadToEnd();
            }
            Log("config " + code + " " + path.Split('?')[0]);
            if (code == 200) body = Rewrite(body, h.TryGetValue("Authorization", out v) ? v : null);
            var bytes = Encoding.UTF8.GetBytes(body);
            var hdr = Encoding.ASCII.GetBytes("HTTP/1.1 " + code + " OK\r\nContent-Type: application/json\r\nContent-Length: " + bytes.Length + "\r\nConnection: close\r\n\r\n");
            s.Write(hdr, 0, hdr.Length); s.Write(bytes, 0, bytes.Length);
        }
    }

    static string ReadHead(Stream s)
    {
        var sb = new StringBuilder(); var b = new byte[1];
        while (s.Read(b, 0, 1) == 1) { sb.Append((char)b[0]); if (sb.Length > 4 && sb.ToString(sb.Length - 4, 4) == "\r\n\r\n") return sb.ToString(); if (sb.Length > 65536) break; }
        return null;
    }

    static string Rewrite(string body, string auth)
    {
        var js = new JavaScriptSerializer { MaxJsonLength = int.MaxValue };
        Dictionary<string, object> o;
        try { o = js.Deserialize<Dictionary<string, object>>(body); } catch { return body; }
        if (o == null || !o.ContainsKey("chat.host")) return body;
        var host = o["chat.host"] as string;
        var port = o.ContainsKey("chat.port") ? Convert.ToInt32(o["chat.port"]) : 5223;
        var aff = o.ContainsKey("chat.affinities") ? o["chat.affinities"] as Dictionary<string, object> : null;
        if (aff != null)
        {
            object en;
            if (o.TryGetValue("chat.affinity.enabled", out en) && en is bool && (bool)en && auth != null)
            {
                try
                {
                    var pr = (HttpWebRequest)WebRequest.Create("https://riot-geo.pas.si.riotgames.com/pas/v1/service/chat");
                    pr.Headers["Authorization"] = auth;
                    string jwt; using (var r = pr.GetResponse()) jwt = new StreamReader(r.GetResponseStream()).ReadToEnd();
                    var p = jwt.Split('.')[1].Replace('-', '+').Replace('_', '/'); p = p.PadRight(p.Length + (4 - p.Length % 4) % 4, '=');
                    var claims = js.Deserialize<Dictionary<string, object>>(Encoding.UTF8.GetString(Convert.FromBase64String(p)));
                    object a; object ah;
                    if (claims.TryGetValue("affinity", out a) && aff.TryGetValue(a.ToString(), out ah)) host = ah.ToString();
                }
                catch (Exception e) { Log("affinité inconnue: " + e.Message); }
            }
            foreach (var k in aff.Keys.ToList()) aff[k] = LocalHost;
        }
        o["chat.host"] = LocalHost;
        o["chat.port"] = ChatPort;
        o["chat.allow_bad_cert.enabled"] = true;
        RealHost = host; RealPort = port;
        Log("chat réel " + host + ":" + port);
        return js.Serialize(o);
    }

    static void ServeChat(TcpClient client)
    {
        if (RealHost == null) { client.Close(); return; }
        var inc = new SslStream(client.GetStream(), false);
        inc.AuthenticateAsServer(cert, false, SslProtocols.None, false);
        var up = new TcpClient(RealHost, RealPort);
        var outg = new SslStream(up.GetStream(), false);
        outg.AuthenticateAsClient(RealHost);
        Log("chat connecté (statut " + Status + ")");
        var c = new Conn { In = inc, Out = outg, A = client, B = up };
        lock (conns) conns.Add(c);
        Spawn(() => c.Pump(outg, inc, false));
        c.Pump(inc, outg, true);
    }

    class Conn
    {
        public SslStream In, Out;
        public TcpClient A, B;
        public string LastPresence;
        bool botAdded, boundary = true;
        public bool HasBot { get { return botAdded; } }
        readonly List<string> queue = new List<string>();
        readonly object wl = new object();
        static readonly System.Text.RegularExpressions.Regex stanzaEnd = new System.Text.RegularExpressions.Regex(@"(</iq>|</presence>|</message>|<(iq|presence|message)\b[^<>]*/>)\s*$");

        static readonly System.Text.RegularExpressions.Regex directed = new System.Text.RegularExpressions.Regex(@"^<presence\b[^>]*\sto=");

        void ToClient(string stanza)
        {
            lock (wl)
            {
                if (boundary) { var b = Encoding.UTF8.GetBytes(stanza); In.Write(b, 0, b.Length); In.Flush(); }
                else queue.Add(stanza);
            }
        }

        void FromServer(byte[] b, int n, string raw)
        {
            lock (wl)
            {
                In.Write(b, 0, n);
                boundary = stanzaEnd.IsMatch(raw);
                if (boundary && queue.Count > 0)
                {
                    foreach (var q in queue) { var qb = Encoding.UTF8.GetBytes(q); In.Write(qb, 0, qb.Length); }
                    queue.Clear();
                }
                In.Flush();
            }
        }

        public void Say(string msg)
        {
            if (!botAdded) return;
            Log("Ethone dit: " + msg);
            var stamp = DateTime.UtcNow.ToString("yyyy-MM-dd HH:mm:ss.fff");
            try { ToClient("<message from='" + BotJid + "/RC-RiotSwitch' stamp='" + stamp + "' id='rs-" + Guid.NewGuid() + "' type='chat'><body>" + System.Security.SecurityElement.Escape(msg) + "</body></message>"); } catch { }
        }

        public void BotPresence()
        {
            if (!botAdded) return;
            var label = Status == "chat" ? "Tu es en ligne" : Status == "mobile" ? "Tu es sur mobile" : "Tu es hors ligne";
            var t = DateTimeOffset.Now.ToUnixTimeMilliseconds();
            var lol = System.Security.SecurityElement.Escape("{\"championId\":\"\",\"gameStatus\":\"outOfGame\",\"level\":\"999\",\"profileIcon\":\"29\",\"puuid\":\"" + BotId + "\",\"rankedLeagueDivision\":\"I\",\"rankedLeagueQueue\":\"RANKED_SOLO_5x5\",\"rankedLeagueTier\":\"CHALLENGER\",\"rankedPrevSeasonTier\":\"CHALLENGER\",\"rankedPrevSeasonDivision\":\"I\",\"regalia\":\"{\\\"bannerType\\\":2,\\\"crestType\\\":1,\\\"selectedPrestigeCrest\\\":0}\"}");
            try { ToClient("<presence from='" + BotJid + "/RC-RiotSwitch' id='rs-p'><games><keystone><st>chat</st><s.t>" + t + "</s.t><s.p>keystone</s.p></keystone><league_of_legends><st>chat</st><s.t>" + t + "</s.t><s.p>league_of_legends</s.p><s.r>EUW1</s.r><m>" + label + "</m><p>" + lol + "</p></league_of_legends></games><show>chat</show><platform>riot</platform><status>" + label + "</status></presence>"); } catch { }
        }

        void AddBot(string raw, byte[] buf, int n)
        {
            const string roster = "<query xmlns='jabber:iq:riotgames:roster'>";
            var at = raw.IndexOf(roster, StringComparison.Ordinal) + roster.Length;
            var item = Encoding.UTF8.GetBytes("<item jid='" + BotJid + "' subscription='both' puuid='" + BotId + "'><state>online</state>" +
                "<id name='" + BotName + "' tagline='ETH'/><platforms><riot name='" + BotName + "' tagline='ETH'/></platforms></item>");
            var outb = new byte[n + item.Length];
            Buffer.BlockCopy(buf, 0, outb, 0, at);
            Buffer.BlockCopy(item, 0, outb, at, item.Length);
            Buffer.BlockCopy(buf, at, outb, at + item.Length, n - at);
            lock (wl) boundary = false;
            botAdded = true;
            BotPresence();
            if (!greeted && Status != "chat") { greeted = true; var me = this; var v = changes; Spawn(() => { Thread.Sleep(GreetMs); if (v == changes) me.Say(StatusText()); }); }
            FromServer(outb, outb.Length, raw);
            Log("contact Ethone ajouté à la liste");
        }

        void FromBot(string text)
        {
            var m = System.Text.RegularExpressions.Regex.Match(text, "<body>(.*?)</body>", System.Text.RegularExpressions.RegexOptions.Singleline);
            if (!m.Success) return;
            var body = WebUtility.HtmlDecode(m.Groups[1].Value);
            var s = Command(body);
            if (s == null) Say("Écris « on », « off » ou « mobile ».");
            else if (s == Status) Say(StatusText());
            else { Log("statut changé par un message à Ethone : " + s); SetStatus(s); }
        }

        public void Pump(Stream from, Stream to, bool toServer)
        {
            var buf = new byte[16384]; var pend = "";
            try
            {
                int n;
                while ((n = from.Read(buf, 0, buf.Length)) > 0)
                {
                    var raw = Encoding.GetEncoding(28591).GetString(buf, 0, n);
                    if (!toServer)
                    {
                        if (Bot && !botAdded && raw.Contains("<query xmlns='jabber:iq:riotgames:roster'>")) AddBot(raw, buf, n);
                        else FromServer(buf, n, raw);
                        continue;
                    }
                    pend += raw;
                    foreach (var piece in Split(ref pend)) FromClient(piece);
                }
            }
            catch { }
            Close();
        }

        void FromClient(string piece)
        {
            var bytes = Encoding.GetEncoding(28591).GetBytes(piece);
            var text = Encoding.UTF8.GetString(bytes);
            var head = text.TrimStart();
            if (text.Contains(BotId)) { if (head.StartsWith("<message")) FromBot(text); }
            else if (head.StartsWith("<presence") && !directed.IsMatch(head))
            {
                LastPresence = text;
                var masked = Mask(text, Status);
                var i = masked.IndexOf("<show>");
                Log("présence envoyée: " + (i < 0 ? "?" : masked.Substring(i, Math.Min(22, masked.Length - i))));
                Send(Out, masked);
            }
            else Send(Out, bytes, bytes.Length);
        }

        public void Resend()
        {
            var p = LastPresence;
            if (p == null) return;
            var m = Mask(p, Status);
            var i = m.IndexOf("<show>");
            Log("présence renvoyée: " + (i < 0 ? "?" : m.Substring(i, Math.Min(22, m.Length - i))));
            try { Send(Out, m); } catch { }
        }

        void Send(Stream s, string t) { var b = Encoding.UTF8.GetBytes(t); Send(s, b, b.Length); }
        void Send(Stream s, byte[] b, int n) { lock (wl) { s.Write(b, 0, n); s.Flush(); } }

        public void Close()
        {
            lock (conns) conns.Remove(this);
            try { A.Close(); } catch { }
            try { B.Close(); } catch { }
        }
    }

    static readonly System.Text.RegularExpressions.Regex tag = new System.Text.RegularExpressions.Regex(@"<(\?|/?)([\w:.\-]+)((?:[^<>""']|""[^""]*""|'[^']*')*?)(/?)>");
    public static List<string> Split(ref string pend)
    {
        var res = new List<string>(); int start = 0, depth = 0;
        foreach (System.Text.RegularExpressions.Match m in tag.Matches(pend))
        {
            var loose = m.Groups[1].Value == "?" || m.Groups[2].Value == "stream:stream";
            if (!loose && m.Groups[4].Value == "") depth += m.Groups[1].Value == "/" ? -1 : 1;
            if (depth <= 0) { depth = 0; res.Add(pend.Substring(start, m.Index + m.Length - start)); start = m.Index + m.Length; }
        }
        pend = pend.Substring(start);
        if (pend.Length > 0 && (pend.IndexOf('<') < 0 || pend.Length > 1048576)) { res.Add(pend); pend = ""; }
        return res;
    }

    static string MaskText(string xml, string status)
    {
        var o = System.Text.RegularExpressions.RegexOptions.Singleline;
        xml = System.Text.RegularExpressions.Regex.Replace(xml, "<games>.*?</games>|<status>.*?</status>", "", o);
        return System.Text.RegularExpressions.Regex.Replace(xml, "<show>.*?</show>", "<show>" + status + "</show>", o);
    }

    public static string Mask(string xml, string status)
    {
        if (status == "chat") return xml;
        XElement root;
        try { root = XElement.Parse("<x>" + xml + "</x>"); } catch { return MaskText(xml, status); }
        foreach (var p in root.Elements("presence"))
        {
            if (p.Attribute("to") != null) continue;
            var show = p.Element("show");
            if (show != null) show.Value = status;
            else if (p.Attribute("type") == null) p.AddFirst(new XElement("show", status));
            var st = p.Element("status"); if (st != null) st.Remove();
            var games = p.Element("games");
            if (games == null) continue;
            foreach (var g in games.Elements().ToList())
            {
                if (status == "mobile" && g.Name == "league_of_legends")
                {
                    var s = g.Element("st"); if (s != null) s.Value = "mobile";
                    foreach (var k in new[] { "p", "m" }) { var e = g.Element(k); if (e != null) e.Remove(); }
                }
                else g.Remove();
            }
        }
        var sb = new StringBuilder();
        using (var w = XmlWriter.Create(sb, new XmlWriterSettings { OmitXmlDeclaration = true, ConformanceLevel = ConformanceLevel.Fragment }))
            foreach (var e in root.Elements()) e.WriteTo(w);
        return sb.ToString();
    }
}
'@
$certUrl = 'https://github.com/Rub19/riot-claude-switch/releases/download/chat-cert/chat.pfx'
$script:certTry = [datetime]::MinValue
function Test-CertOk($p) {
    if (-not (Test-Path $p)) { return $false }
    try { (New-Object Security.Cryptography.X509Certificates.X509Certificate2($p, 'riotswitch')).NotAfter -gt (Get-Date).AddDays(1) } catch { $false }
}
function Get-ChatCert {
    foreach ($p in "$env:USERPROFILE\.riotswitch\chat.pfx", "$store\chat.pfx") { if (Test-CertOk $p) { return $p } }
    if ((Get-Date) -lt $script:certTry) { return }
    $script:certTry = (Get-Date).AddHours(6)
    try { Invoke-WebRequest $certUrl -OutFile "$store\chat.pfx" -UseBasicParsing -TimeoutSec 20; if (Test-CertOk "$store\chat.pfx") { "$store\chat.pfx" } } catch { }
}
function Test-ChatDns { try { '127.0.0.1' -in ([Net.Dns]::GetHostAddresses('chat-local.ethone.dev') | ForEach-Object { "$_" }) } catch { $false } }
function Start-Relay($pfx) {
    if (-not ('RsOffline' -as [type])) { Add-Type -TypeDefinition $relayCs -ReferencedAssemblies System.Web.Extensions, System.Xml, System.Xml.Linq, System.Core, System.Security }
    [RsOffline]::LogPath = "$store\.relay.log"
    [RsOffline]::LocalHost = 'chat-local.ethone.dev'
    [RsOffline]::OffFile = $offFile
    [RsOffline]::Status = $(if (-not (Test-Offline)) { 'chat' } elseif ((Get-Content $offFile -Raw) -match 'mobile') { 'mobile' } else { 'offline' })
    [RsOffline]::Start([RsOffline]::LoadPfx($pfx, 'riotswitch'))
}
function Test-RelayLive { ('RsOffline' -as [type]) -and [RsOffline]::Running -and [bool](Get-Process RiotClientServices -ErrorAction SilentlyContinue) }

function Invoke-OffToggle { try { Switch-Offline } catch { Write-Log "Hors ligne: $($_.Exception.Message)"; Show-Error "Échec : $($_.Exception.Message)" }; Update-State }
$xOffRow.Add_MouseLeftButtonUp({ Invoke-OffToggle })
function Switch-Offline {
    $on = -not (Test-Offline)
    Write-Log "Hors ligne -> $on (relais actif=$(Test-RelayLive), occupé=$($script:busy), attente=$($script:pending))"
    if ($on -and -not (Test-RelayLive) -and -not (Get-ChatCert) -and -not (Get-Deceive)) { return }
    if ('RsOffline' -as [type] -and [RsOffline]::Running) { [RsOffline]::SetStatus($(if ($on) { 'offline' } else { 'chat' })) }
    if ($on) { Set-Content $offFile 1 } else { Remove-Item $offFile -ErrorAction SilentlyContinue }
    Set-Toggle $on $true $xOffTog $xOffTogX
    if (Test-RelayLive) { return }
    if (Test-InGame) { Show-Error 'Ferme le jeu : le changement s''appliquera au prochain lancement.' }
    elseif ((Get-Process 'Riot Client', LeagueClient -ErrorAction SilentlyContinue) -and -not $script:busy -and -not $script:pending) { Close-RiotThen 'relaunch' $null }
}

function Start-RiotProduct {
    $p = Get-Launch; $arg = Get-LaunchArgs
    if (Test-Offline) {
        $pfx = Get-ChatCert
        if ($pfx -and -not (Test-ChatDns)) { Write-Log 'Relais: chat-local.ethone.dev ne répond pas 127.0.0.1 (DNS bloqué ?)'; $pfx = $null }
        if ($pfx) {
            try { Start-Relay $pfx; Start-Process $rc "--client-config-url=`"http://127.0.0.1:$([RsOffline]::ConfigPort)`" $arg"; return }
            catch { Write-Log "Relais: $($_.Exception.Message)" }
        }
        $exe = Get-Deceive
        if ($exe) {
            $dd = "$env:APPDATA\Deceive"; New-Item -ItemType Directory -Force $dd | Out-Null
            [IO.File]::WriteAllText("$dd\startupStatus", 'offline'); [IO.File]::WriteAllText("$dd\introductionShown", '')
            Start-Process $exe @{ riot_client = 'RiotClient'; valorant = 'VALORANT'; league_of_legends = 'LoL' }[$p]
            return
        }
    }
    if ('RsOffline' -as [type]) { [RsOffline]::Stop() }
    Start-Process $rc $arg
}

$script:busy = $false
$script:pending = $null
function Test-CanAct {
    if (-not $rcOk) { Show-Error 'Riot Client introuvable sur ce PC.'; return $false }
    if ($script:busy -or $script:pending) { return $false }
    if (Test-InGame) { Show-Error 'Une partie est en cours, ferme le jeu d''abord.'; return $false }
    $true
}

$closeTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(150) }
$closeTimer.Add_Tick({
    $procs = Get-RiotProcs
    if (-not $procs -and -not $script:goneAt) { $script:goneAt = Get-Date }
    if ($procs -and -not $script:forced -and (Get-Date) -gt $script:forceAt) {
        $script:forced = $true
        Write-Log "Riot ne s'est pas fermé seul : fermeture forcée"
        $procs | Stop-Process -Force -ErrorAction SilentlyContinue
    }
    if (($script:goneAt -and ((Get-Date) - $script:goneAt).TotalMilliseconds -gt 450) -or (Get-Date) -gt $script:killDeadline) {
        $closeTimer.Stop()
        try { Complete-Step } catch { Write-Log "Complete-Step: $($_.Exception.Message)"; $script:busy = $false; Update-List; Show-Error "Échec : $($_.Exception.Message)" }
    }
})
function Request-RiotQuit {
    if (-not (Get-Process RiotClientServices -ErrorAction SilentlyContinue)) { return $false }
    try { $p = (Get-Content "$env:LOCALAPPDATA\Riot Games\Riot Client\Config\lockfile" -Raw -ErrorAction Stop).Split(':') } catch { return $false }
    $code = & curl.exe -s -k --max-time 3 -o NUL -w '%{http_code}' -X POST -u "riot:$($p[3])" "https://127.0.0.1:$($p[2])/process-control/v1/process/quit" 2>$null
    Write-Log "Fermeture propre de Riot demandée : $code"
    $code -match '^2'
}
function Get-SessInfo($dir) {
    $t = try { [IO.File]::ReadAllText("$dir\RiotGamesPrivateSettings.yaml") } catch { '' }
    $sid = [regex]::Match($t, 'refresh_tokens_session_id: "([^"]{8})').Groups[1].Value
    $wc = [regex]::Match($t, 'refresh_token_write_count: (\d+)').Groups[1].Value
    "session $sid n°$wc"
}
$refuseTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(2) }
$refuseTimer.Add_Tick({
    if (((Get-Date) - $script:checkSince).TotalSeconds -gt 45) { $refuseTimer.Stop(); return }
    $logs = Get-ChildItem "$env:LOCALAPPDATA\Riot Games\Riot Client\Logs" -Recurse -Filter '*_Riot Client.log' -ErrorAction SilentlyContinue | Where-Object { $_.CreationTime -ge $script:checkSince.AddSeconds(-2) }
    foreach ($l in $logs) {
        $hit = Select-String -LiteralPath $l.FullName -Pattern 'invalid_grant|Refreshing tokens in' -ErrorAction SilentlyContinue | Select-Object -First 1
        if (-not $hit) { continue }
        $refuseTimer.Stop()
        if ($hit.Line -match 'invalid_grant' -and (Test-Path -LiteralPath "$store\$script:checkAcct")) {
            New-Item -ItemType File -Force -Path "$store\$script:checkAcct\.relogin" | Out-Null
            Write-Log "Session de « $script:checkAcct » refusée par Riot : reconnexion nécessaire"
            Update-List
            Show-Error "Riot a refusé la session enregistrée de « $script:checkAcct ». Reconnecte-toi une fois avec « Rester connecté » coché, elle sera gardée."
        }
        return
    }
})
function Close-RiotThen($mode, $target) {
    $script:busy = $true; $script:mode = $mode; $script:target = $target
    $script:forced = -not (Request-RiotQuit)
    Get-RiotProcs | Where-Object { $script:forced -or $_.Name -notin 'RiotClientServices', 'Riot Client' } | Stop-Process -Force -ErrorAction SilentlyContinue
    $script:goneAt = $null; $script:forceAt = (Get-Date).AddSeconds(10); $script:killDeadline = (Get-Date).AddSeconds(14)
    $closeTimer.Start()
}

$hideTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(900) }
$hideTimer.Add_Tick({ $hideTimer.Stop(); Hide-Window })

function Set-RiotData($from) {
    $new = "$data.nouveau"; $old = "$data.ancien"
    Remove-Item -LiteralPath $new -Recurse -Force -ErrorAction SilentlyContinue
    if ($from) { try { Copy-Item -LiteralPath $from $new -Recurse -ErrorAction Stop } catch { Remove-Item -LiteralPath $new -Recurse -Force -ErrorAction SilentlyContinue; throw }; Remove-Item -LiteralPath "$new\.relogin" -ErrorAction SilentlyContinue }
    if (Test-Path -LiteralPath $data) {
        Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
        for ($t = 1; ; $t++) { try { Move-Dir $data $old; break } catch { if ($t -ge 8) { Remove-Item -LiteralPath $new -Recurse -Force -ErrorAction SilentlyContinue; throw 'Riot utilise encore ses fichiers, réessaie' }; Start-Sleep -Milliseconds 200 } }
    }
    try { if ($from) { Move-Dir $new $data } }
    catch { if (Test-Path -LiteralPath $old) { Move-Dir $old $data }; throw }
    Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
}
function Complete-Step {
    Save-Active
    if ($script:mode -eq 'relaunch') { Start-RiotProduct; $script:busy = $false; return }
    if ($script:mode -eq 'switch' -and -not (Test-Path -LiteralPath "$store\$script:target\RiotGamesPrivateSettings.yaml")) { throw "le compte « $script:target » est introuvable" }
    Set-RiotData $(if ($script:mode -eq 'switch') { "$store\$script:target" })
    if ($script:mode -eq 'switch') {
        Set-Content $cur $script:target
        Write-Log "Bascule vers « $script:target » ($(Get-SessInfo $data))"
        Start-RiotProduct
        $script:checkAcct = $script:target; $script:checkSince = Get-Date; $refuseTimer.Start()
        $script:busy = $false
        Update-List
        $r = Find-Row $script:target
        if ($r) {
            $av = $r.FindName('Av')
            $pop = New-Object Windows.Media.Animation.DoubleAnimation(0.7, 1, (Ms 420))
            $pop.EasingFunction = New-Object Windows.Media.Animation.BackEase -Property @{ Amplitude = 0.6; EasingMode = 'EaseOut' }
            $av.RenderTransform.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, $pop)
            $av.RenderTransform.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, $pop)
        }
        if ($win.IsVisible) { $hideTimer.Start() }
    } else {
        Start-Process $rc '--launch-product=riot_client'
        $script:busy = $false
        $script:pending = $script:target; $script:deadline = (Get-Date).AddMinutes(5)
        $xPendTitle.Text = $(if ($script:target -eq '*') { 'Ajout d''un compte' } else { "Ajout de « $script:target »" })
        Show-Block $xPending
        $script:seenAt = $null; $poll.Start()
    }
}

function Switch-To($n) {
    if (-not (Test-CanAct)) { return }
    if (-not (Test-Path -LiteralPath "$store\$n\RiotGamesPrivateSettings.yaml")) { Show-Error "La session de « $n » est introuvable : supprime ce compte puis ajoute-le."; return }
    $r = Find-Row $n
    if ($r) {
        $sp = $r.FindName('Spin'); $sp.Visibility = 'Visible'; Start-Spin $sp.RenderTransform 800
        $r.FindName('Sub').Text = 'Connexion…'
        $r.FindName('Sub').Foreground = Br '#9C9CA8'
    }
    $xStatus.Visibility = 'Collapsed'
    Close-RiotThen 'switch' $n
    Update-State
}

function Add-Account($n) {
    $n = Clean-Name $n
    if (-not $n) { $n = '*' }
    elseif (Test-Path -LiteralPath "$store\$n") { Show-Error "« $n » existe déjà."; return }
    if (-not (Test-CanAct)) { return }
    $script:prev = Get-Current
    Close-RiotThen 'add' $n
}

function Stop-Pending($msg) {
    $poll.Stop(); $script:pending = $null
    Hide-Block $xPending
    if ($msg) { Show-Error $msg }
    if ($script:prev -and (Test-Path -LiteralPath "$store\$script:prev")) { Switch-To $script:prev }
}

function Show-Block($el) {
    $el.Visibility = 'Visible'
    $el.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 220 0))
    if ($el -eq $xPending) { Start-Spin $xRot }
}
function Hide-Block($el) {
    $el.BeginAnimation([Windows.UIElement]::OpacityProperty, $null)
    $el.Visibility = 'Collapsed'
    if ($el -eq $xPending) { $xRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, $null) }
}

function Open-AddBox {
    $xNameBox.Text = ''
    $xAddBox.Visibility = 'Visible'
    $xAddBox.BeginAnimation([Windows.FrameworkElement]::HeightProperty, (Anim 42 240 0 0 (Ease Quintic)))
    $xAddBox.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 240 0))
    $xPlusRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, (Anim 45 260 $null 0 (Ease Quintic)))
    [void]$xNameBox.Focus()
}
function Close-AddBox {
    if ($xAddBox.Visibility -ne 'Visible') { return }
    $h = Anim 0 180 $null 0 (Ease Cubic EaseIn)
    $h.Add_Completed({ $xAddBox.Visibility = 'Collapsed' })
    $xAddBox.BeginAnimation([Windows.FrameworkElement]::HeightProperty, $h)
    $xAddBox.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 0 150))
    $xPlusRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, (Anim 0 220))
}

$xAddGo.Add_MouseLeftButtonUp({ $n = $xNameBox.Text; Close-AddBox; Add-Account $n })
$xPlus.Add_Click({ if ($xAddBox.Visibility -eq 'Visible') { Close-AddBox } else { Open-AddBox } })
$xNameBox.Add_TextChanged({ $xPh.Visibility = $(if ($xNameBox.Text) { 'Collapsed' } else { 'Visible' }) })
$xNameBox.Add_KeyDown({
    if ($_.Key -eq 'Return') { $_.Handled = $true; $n = $xNameBox.Text; Close-AddBox; Add-Account $n }
    elseif ($_.Key -eq 'Escape') { $_.Handled = $true; Close-AddBox }
})
$xCancel.Add_MouseLeftButtonUp({ Stop-Pending '' })
$script:quitAsk = [datetime]::MinValue
function Test-QuitOk {
    if (-not (Test-RelayLive) -or ((Get-Date) - $script:quitAsk).TotalSeconds -lt 8) { return $true }
    $script:quitAsk = Get-Date
    Show-Error 'Le mode hors ligne passe par Riot Switch : si tu quittes, le chat Riot se coupe. Reclique pour quitter quand même.'
    $false
}
$xQuit.Add_Click({
    if (-not (Test-QuitOk)) { return }
    $f = Anim 0 160
    $f.Add_Completed({ $tray.Visible = $false; $app.Shutdown() })
    $xCard.BeginAnimation([Windows.UIElement]::OpacityProperty, $f)
})

$win.Add_KeyDown({
    if ($_.Key -eq 'Escape') { Hide-Window; return }
    if ($xNameBox.IsKeyboardFocused -or $script:editing) { return }
    if ("$($_.Key)" -match '^(D|NumPad)([1-9])$') {
        $a = $script:others[[int]$Matches[2] - 1]
        if ($a) { Switch-To $a }
    }
})

function Set-Position {
    $wa = [Windows.SystemParameters]::WorkArea
    $win.Left = $wa.Right - $win.ActualWidth
    $win.Top = $wa.Bottom - $win.ActualHeight
}
$win.Add_SizeChanged({ Set-Position })

$script:hiding = $false
$script:hiddenAt = [datetime]::MinValue
function Show-Window {
    $script:hiding = $false
    $xScroll.MaxHeight = [Math]::Max(240, [Windows.SystemParameters]::WorkArea.Height - 360)
    Update-List
    $win.Show(); $win.UpdateLayout(); Set-Position; [void]$win.Activate()
    $xCard.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (Anim 1 300 0.94 0 (Ease Quintic)))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (Anim 1 300 0.94 0 (Ease Quintic)))
    $xSlide.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 300 16 0 (Ease Quintic)))
    if ($xPending.Visibility -eq 'Visible') { Start-Spin $xRot }
    Animate-Rows
    Move-Thumb $false
    Set-Toggle (Test-Startup) $false
    Set-Toggle (Test-Offline) $false $xOffTog $xOffTogX
    if (-not $rcOk) { Show-Error 'Riot Client introuvable sur ce PC.' }
}
function Hide-Window {
    if (-not $win.IsVisible -or $script:hiding) { return }
    $script:hiding = $true; $script:hiddenAt = Get-Date
    Close-AddBox
    $f = Anim 0 140 $null 0 (Ease Cubic EaseIn)
    $f.Add_Completed({ if ($script:hiding) { $win.Hide(); $script:hiding = $false; Stop-Idle; $xList.Children.Clear(); $script:pics = @{}; Trim-Memory } })
    $xCard.BeginAnimation([Windows.UIElement]::OpacityProperty, $f)
    $xSlide.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 10 140 $null 0 (Ease Cubic EaseIn)))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (Anim 0.97 140))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (Anim 0.97 140))
}
$win.Add_Deactivated({ if (-not $script:busy -and -not $script:pending) { Hide-Window } })

function Stop-Idle {
    $xRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, $null)
}
function Trim-Memory {
    [Runtime.GCSettings]::LargeObjectHeapCompactionMode = 'CompactOnce'; [GC]::Collect(); [GC]::WaitForPendingFinalizers(); [GC]::Collect()
    try { $p = [Diagnostics.Process]::GetCurrentProcess(); $mn = $p.MinWorkingSet; $mx = $p.MaxWorkingSet; $p.MaxWorkingSet = [IntPtr]2MB; $p.MinWorkingSet = $mn; $p.MaxWorkingSet = $mx } catch { }
}
$trimTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(3) }
$trimTimer.Add_Tick({ $trimTimer.Stop(); if (-not $win.IsVisible) { Trim-Memory } })
$trimTimer.Start()

$iconBytes = New-IconPng 32
$tray = New-Object Windows.Forms.NotifyIcon -Property @{
    Icon = [Drawing.Icon]::FromHandle((New-Object Drawing.Bitmap((New-Object IO.MemoryStream(, $iconBytes)))).GetHicon())
    Text = 'Riot Switch'; Visible = $true
}
function Toggle-Window {
    if ($win.IsVisible -and -not $script:hiding) { Hide-Window }
    elseif (((Get-Date) - $script:hiddenAt).TotalMilliseconds -gt 300) { Show-Window }
}
$tray.Add_MouseUp({ if ($_.Button -eq 'Left') { Toggle-Window } })
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Runtime.InteropServices; using System.Windows.Forms;
namespace RS { public static class Hk { [DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk); } }
public class SwitchMenu : ToolStripRenderer {
    [DllImport("dwmapi.dll")] static extern int DwmSetWindowAttribute(IntPtr h, int attr, ref int v, int size);
    public Color Back, Hover, Fore, Muted, Accent, Line; public float S = 1;
    bool round;
    public void Round(IntPtr h) {
        int two = 2, line = Line.R | Line.G << 8 | Line.B << 16;
        try { round = DwmSetWindowAttribute(h, 33, ref two, 4) == 0; DwmSetWindowAttribute(h, 34, ref line, 4); } catch { }
    }
    static GraphicsPath Box(float x, float y, float w, float h, float r) {
        var p = new GraphicsPath(); float d = r * 2;
        p.AddArc(x, y, d, d, 180, 90); p.AddArc(x + w - d, y, d, d, 270, 90); p.AddArc(x + w - d, y + h - d, d, d, 0, 90); p.AddArc(x, y + h - d, d, d, 90, 90); p.CloseFigure(); return p;
    }
    static void Fill(Graphics g, Color c, float x, float y, float w, float h, float r) { using (var p = Box(x, y, w, h, r)) using (var b = new SolidBrush(c)) g.FillPath(b, p); }
    protected override void OnRenderToolStripBackground(ToolStripRenderEventArgs e) { e.Graphics.Clear(Back); }
    protected override void OnRenderToolStripBorder(ToolStripRenderEventArgs e) { if (!round) using (var p = new Pen(Line)) e.Graphics.DrawRectangle(p, 0, 0, e.ToolStrip.Width - 1, e.ToolStrip.Height - 1); }
    protected override void OnRenderSeparator(ToolStripSeparatorRenderEventArgs e) { using (var b = new SolidBrush(Line)) e.Graphics.FillRectangle(b, 14 * S, e.Item.Height / 2, e.Item.Width - 28 * S, Math.Max(1, (int)S)); }
    protected override void OnRenderItemText(ToolStripItemTextRenderEventArgs e) { }
    protected override void OnRenderMenuItemBackground(ToolStripItemRenderEventArgs e) {
        var g = e.Graphics; var it = (ToolStripMenuItem)e.Item; float w = it.Width, h = it.Height; bool toggle = "#toggle".Equals(it.Tag);
        g.SmoothingMode = SmoothingMode.AntiAlias;
        if (it.Selected) Fill(g, Hover, 5 * S, S, w - 10 * S, h - 2 * S, 7 * S);
        if (it.Checked && !toggle) using (var b = new SolidBrush(Accent)) g.FillEllipse(b, 16 * S, h / 2 - 3.5f * S, 7 * S, 7 * S);
        if (toggle) {
            float tw = 28 * S, th = 16 * S, tx = w - tw - 14 * S, ty = (h - th) / 2;
            Fill(g, it.Checked ? Accent : Line, tx, ty, tw, th, th / 2);
            g.FillEllipse(Brushes.White, it.Checked ? tx + tw - th + 3 * S : tx + 3 * S, ty + 3 * S, th - 6 * S, th - 6 * S);
        }
        var r = new Rectangle((int)(32 * S), 0, (int)(w - (toggle ? 82 : 46) * S), (int)h);
        TextRenderer.DrawText(g, it.Text, it.Font, r, it.Checked || it.Selected ? Fore : Muted, TextFormatFlags.VerticalCenter | TextFormatFlags.Left | TextFormatFlags.EndEllipsis | TextFormatFlags.NoPadding | TextFormatFlags.NoPrefix);
    }
}
'@
$menuLook = New-Object SwitchMenu -Property @{ Back = [Drawing.ColorTranslator]::FromHtml('#17171B'); Hover = [Drawing.ColorTranslator]::FromHtml('#2A2A32'); Fore = [Drawing.ColorTranslator]::FromHtml('#F4F4F6'); Muted = [Drawing.ColorTranslator]::FromHtml('#C4C4CE'); Accent = [Drawing.ColorTranslator]::FromHtml('#FF4655'); Line = [Drawing.ColorTranslator]::FromHtml('#34343C') }
$menuDpi = [Drawing.Graphics]::FromHwnd([IntPtr]::Zero); $menuLook.S = $menuDpi.DpiX / 96; $menuDpi.Dispose()
$menuFont = New-Object Drawing.Font('Segoe UI', 9.5); $menuBold = New-Object Drawing.Font('Segoe UI Semibold', 9.5)
$menu = New-Object Windows.Forms.ContextMenuStrip -Property @{ ShowImageMargin = $false; ShowCheckMargin = $false; Renderer = $menuLook; Font = $menuFont; DropShadowEnabled = $false
    BackColor = $menuLook.Back; AutoSize = $false }
$menu.Add_HandleCreated({ $menuLook.Round($menu.Handle) })
function Set-MenuSize {
    $s = $menuLook.S; $w = 170 * $s
    foreach ($i in $menu.Items) { if ($i -is [Windows.Forms.ToolStripMenuItem]) { if ($i.Checked -and $i.Tag -ne '#toggle') { $i.Font = $menuBold }; $w = [Math]::Max($w, [Windows.Forms.TextRenderer]::MeasureText($i.Text, $i.Font).Width + $(if ($i.Tag -eq '#toggle') { 92 } else { 54 }) * $s) } }
    $w = [int][Math]::Min($w, 300 * $s)
    $pad = [int](5 * $s); $h = 0; $last = $menu.Items.Count - 1
    for ($k = 0; $k -le $last; $k++) {
        $i = $menu.Items[$k]; $ih = [int]($(if ($i -is [Windows.Forms.ToolStripSeparator]) { 11 } else { 32 }) * $s)
        $i.AutoSize = $false; $i.Size = New-Object Drawing.Size $w, $ih; $h += $ih
        $i.Margin = New-Object Windows.Forms.Padding 0, $(if ($k -eq 0) { $pad } else { 0 }), 0, 0
    }
    $menu.Size = New-Object Drawing.Size $w, ($h + 2 * $pad)
    $menu.PerformLayout()
    $off = $menu.Items[0].Bounds.Y - $pad
    if ($off -gt 0) { $menu.Height += $off }
}
function Update-Menu {
    $menu.Items.Clear()
    $c = Get-Current
    foreach ($a in (Get-Accounts)) {
        $it = New-Object Windows.Forms.ToolStripMenuItem($a) -Property @{ Tag = $a; Checked = ($a -eq $c) }
        $it.Add_Click({ if ($this.Tag -ne (Get-Current)) { Switch-To $this.Tag } })
        [void]$menu.Items.Add($it)
    }
    [void]$menu.Items.Add((New-Object Windows.Forms.ToolStripSeparator))
    $o = New-Object Windows.Forms.ToolStripMenuItem('Apparaître hors ligne') -Property @{ Checked = (Test-Offline); Tag = '#toggle' }
    $o.Add_Click({ Invoke-OffToggle }); [void]$menu.Items.Add($o)
    $w = New-Object Windows.Forms.ToolStripMenuItem('Ouvrir Riot Switch'); $w.Add_Click({ Show-Window }); [void]$menu.Items.Add($w)
    $q = New-Object Windows.Forms.ToolStripMenuItem('Quitter'); $q.Add_Click({ if (-not (Test-QuitOk)) { return }; $tray.Visible = $false; $app.Shutdown() }); [void]$menu.Items.Add($q)
    Set-MenuSize
}
$menu.Add_Opening({ Update-Menu; $_.Cancel = $false })
# Windows place le menu avant Opening : sa taille doit déjà être connue
$tray.Add_MouseDown({ if ($_.Button -eq 'Right') { Update-Menu } })
$tray.ContextMenuStrip = $menu

$hwnd = (New-Object Windows.Interop.WindowInteropHelper $win).EnsureHandle()
[void][RS.Hk]::RegisterHotKey($hwnd, 0x5253, 0x4003, 0x52)
[Windows.Interop.HwndSource]::FromHwnd($hwnd).AddHook({
    param($h, $msg, $wp, $lp, [ref]$handled)
    if ($msg -eq 0x0312) { $handled.Value = $true; Toggle-Window }
    [IntPtr]::Zero
})

function New-AccountName($c) {
    $base = if ($c -and $c.acct.game_name) { Clean-Name $c.acct.game_name }
    if (-not $base) { $base = 'Compte' }
    $n = $base; $i = 2
    while (Test-Path -LiteralPath "$store\$n") { $n = "$base $i"; $i++ }
    $n
}
$xUnkGo.Add_MouseLeftButtonUp({
    if (-not $script:unk -or -not (Test-Idle)) { return }
    try { Save-Into (New-AccountName $script:unk) } catch { Write-Log "Enregistrer: $($_.Exception.Message)"; Show-Error 'Enregistrement impossible, réessaie.' }
    Update-List
})
$poll = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(2) }
$poll.Add_Tick({
    if (Test-Session) {
        if (-not $script:seenAt) { $script:seenAt = Get-Date }
        if (((Get-Date) - $script:seenAt).TotalSeconds -lt 3) { return }
        $poll.Stop()
        $n = $script:pending
        try {
            $c = Get-Claims $data
            $dup = if ($c) { Find-AccountBySub $c.sub }
            if ($dup) { $n = $dup }
            elseif ($n -eq '*') {
                $n = New-AccountName $c
            }
            if ($dup) { Remove-Item -LiteralPath "$store\$dup\.relogin" -ErrorAction SilentlyContinue }
            Save-Into $n
            if ($dup) { Show-Error "Ce compte était déjà enregistré sous « $dup » : mis à jour." }
        } catch { Write-Log "Ajout: $($_.Exception.Message)"; Show-Error 'Enregistrement du compte impossible, réessaie.' }
        $script:pending = $null; $script:prev = $null
        Hide-Block $xPending
        Update-List -Animate
        if (-not $win.IsVisible) { Show-Window }
    } elseif ((Get-Date) -gt $script:deadline) { Stop-Pending 'Ajout annulé : pas de connexion en 5 min.' }
    elseif (($script:deadline - (Get-Date)).TotalSeconds -lt 270) {
        $xPendTitle.Text = "Connecté mais rien ne se passe ? « Rester connecté » n'était pas coché : clique sur ton profil → Sign Out, puis reconnecte-toi en le cochant."
    }
})
$wakeTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(400) }
$wakeTimer.Add_Tick({ if ($wake.WaitOne(0)) { Show-Window } })
$wakeTimer.Start()

$updateRepo = 'Rub19/riot-claude-switch'
Add-Type -AssemblyName System.Net.Http
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
$http = New-Object Net.Http.HttpClient
$http.Timeout = [TimeSpan]::FromSeconds(90)
$http.DefaultRequestHeaders.UserAgent.ParseAdd("RiotSwitch/$version")
$script:upd = $null; $script:updTask = $null
$updTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(500) }
$updTimer.Add_Tick({
    $t = $script:updTask
    if (-not $t -or -not $t.IsCompleted) { return }
    $updTimer.Stop(); $script:updTask = $null
    try {
        if ($t.IsFaulted -or $t.IsCanceled) { throw $(if ($t.Exception) { $t.Exception.GetBaseException().Message } else { 'annulé' }) }
        if ($script:updMode -eq 'check') {
            $r = $t.Result | ConvertFrom-Json
            $v = "$($r.tag_name)" -replace '^v', ''
            $asset = $r.assets | Where-Object { $_.name -like '*.cmd' } | Select-Object -First 1
            if ($asset -and [version]$v -gt [version]$version) {
                $script:upd = @{ v = $v; url = $asset.browser_download_url }
                $xUpdText.Text = "Version $v disponible"; $xUpdBtn.Text = 'Installer'
                Show-Block $xUpd
                if (-not $script:updNotified) { $script:updNotified = $true; $tray.ShowBalloonTip(6000, 'Riot Switch', "La version $v est disponible. Ouvre le widget pour l'installer.", 'Info') }
            }
        } else {
            $bytes = $t.Result
            $head = [Text.Encoding]::UTF8.GetString($bytes, 0, [Math]::Min(400, $bytes.Length))
            if ($head -notmatch '^@echo off' -or [Text.Encoding]::UTF8.GetString($bytes) -notmatch '(?m)^##APP##') { throw 'fichier reçu invalide' }
            $f = "$env:TEMP\RiotSwitch-Update.cmd"
            [IO.File]::WriteAllBytes($f, $bytes)
            Write-Log "Mise à jour vers $($script:upd.v)"
            Start-Process "$env:WINDIR\System32\cmd.exe" -ArgumentList '/c', "`"$f`""
        }
    } catch {
        Write-Log "MAJ ($script:updMode): $_"
        if ($script:updMode -eq 'dl') { $xUpdBtn.Text = 'Réessayer'; Show-Error 'Téléchargement de la mise à jour impossible.' }
    }
})
function Start-UpdateCheck {
    if ($script:updTask) { return }
    $script:updMode = 'check'
    $script:updTask = $http.GetStringAsync("https://api.github.com/repos/$updateRepo/releases/latest")
    $updTimer.Start()
}
$xUpd.Add_MouseLeftButtonUp({
    if (-not $script:upd -or $script:updTask -or $script:busy -or $script:pending) { return }
    if (Test-InGame) { Show-Error 'Une partie est en cours, ferme le jeu d''abord.'; return }
    $script:updMode = 'dl'; $xUpdBtn.Text = 'Téléchargement…'
    $script:updTask = $http.GetByteArrayAsync($script:upd.url)
    $updTimer.Start()
})
$checkTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(10) }
$checkTimer.Add_Tick({ $checkTimer.Interval = [TimeSpan]::FromHours(6); Start-UpdateCheck })
$checkTimer.Start()

$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
foreach ($p in Get-ChildItem "$env:LOCALAPPDATA\Packages" -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue) {
    $old = "$($p.FullName)\LocalCache\Roaming\RiotSwitch"
    if (-not (Test-Path $old)) { continue }
    foreach ($d in Get-ChildItem -LiteralPath $old -Force) { if (-not (Test-Path -LiteralPath "$store\$($d.Name)")) { Copy-Item -LiteralPath $d.FullName "$store\$($d.Name)" -Recurse } }
    Rename-Item -LiteralPath $old 'RiotSwitch.recupere' -ErrorAction SilentlyContinue
    Write-Log "Comptes récupérés depuis $old"
}
Remove-Item -LiteralPath "$store\.corbeille" -Recurse -Force -ErrorAction SilentlyContinue
foreach ($d in Get-ChildItem $store -Directory -Force -Filter '.ancien~*') { $n = $d.Name.Substring(8); if (Test-Path -LiteralPath "$store\$n") { Remove-Item -LiteralPath $d.FullName -Recurse -Force } else { Move-Dir $d.FullName "$store\$n"; Write-Log "Compte « $n » récupéré après une coupure" } }
if (-not (Test-Path -LiteralPath $data) -and (Test-Path -LiteralPath "$data.ancien")) { Move-Dir "$data.ancien" $data; Write-Log 'Changement de compte interrompu : session Riot remise en place' }
foreach ($d in Get-ChildItem $store -Directory -Force -Filter '.renommage') { Write-Log 'Renommage interrompu : compte remis sous le nom « Compte récupéré »'; if (-not (Test-Path -LiteralPath "$store\Compte récupéré")) { Move-Dir $d.FullName "$store\Compte récupéré" } }
Write-Log "Démarrage $version : $((Get-Accounts).Count) comptes dans $store (existe=$(Test-Path $store)) user=$env:USERNAME"
$app.Add_DispatcherUnhandledException({ Write-Log "Crash évité: $($_.Exception)"; $_.Handled = $true; $script:busy = $false })
Update-List
$valTiers = 'Iron', 'Bronze', 'Silver', 'Gold', 'Platinum', 'Diamond', 'Ascendant', 'Immortal', 'Radiant'
function Get-TierName([int]$n) { if ($n -ge 3 -and $n -le 27) { $r = $valTiers[[Math]::Floor($n / 3) - 1]; if ($n -eq 27) { $r } else { "$r $($n % 3 + 1)" } } }
$self = $PSCommandPath
$script:profJob = $null; $script:profAt = [datetime]::MinValue; $script:profKey = ''; $script:profErr = ''
function Update-Profiles([int]$minutes = 20) {
    if ($script:profJob) {
        $j = $script:profJob
        if (-not $j.Proc.HasExited) { if (((Get-Date) - $script:profAt).TotalMinutes -gt 3) { try { $j.Proc.Kill() } catch { }; $j.Proc.Dispose(); $script:profJob = $null; Write-Log 'Images : trop long, abandonné' }; return }
        $script:profJob = $null
        $out = @($j.Proc.StandardOutput.ReadToEnd() -split "`r?`n"); $j.Proc.Dispose()
        $new = $false
        foreach ($l in $out) {
            if ("$l" -match '^RANG (\S+) (\d+)$') {
                $a = $j.Names[$Matches[1]]; $r = Get-TierName $Matches[2]
                if ($a -and $r -and (Test-Path -LiteralPath "$store\$a") -and $r -ne (Get-Tags $rankFile)[$a]) { Set-Tag $a $r $rankFile; Write-Log "Rang de « $a » : $r"; $new = $true }
            } elseif ("$l" -like 'NEUF *') { $new = $true }
        }
        $err = @($out | Where-Object { "$_" -like 'ERREUR*' }) -join ' ; '
        if ($err -and $err -ne $script:profErr) { Write-Log "Images : $err" }; $script:profErr = $err
        if ($new) { $script:profNew = $true }
        if (-not $win.IsVisible) { Trim-Memory }
    }
    if ($script:profNew -and (Test-Idle)) { $script:profNew = $false; if ($win.IsVisible) { Update-List } }
    $riotLock = "$env:LOCALAPPDATA\Riot Games\Riot Client\Config\lockfile"
    if ((Test-InGame) -or -not (Test-Path $riotLock) -or -not (Get-Process RiotClientServices -ErrorAction SilentlyContinue)) { return }
    $lol = Get-Process LeagueClient -ErrorAction SilentlyContinue | Select-Object -First 1
    $lolLock = $(if ($lol.Path) { "$(Split-Path $lol.Path)\lockfile" })
    if ($lolLock -and (-not (Test-Path -LiteralPath $lolLock) -or ((Get-Date) - $lol.StartTime).TotalSeconds -lt 40)) { $lolLock = $null }
    $key = "$(Get-Current)|$([bool]$lolLock)"
    $age = ((Get-Date) - $script:profAt).TotalMinutes
    if ($age -lt $minutes -and ($key -eq $script:profKey -or $age -lt 0.5)) { return }
    $names = @{}
    foreach ($a in (Get-Accounts)) { $c = Get-Claims "$store\$a"; if ("$($c.sub)" -match '^[0-9a-f-]{36}$') { $names[$c.sub] = $a } }
    if (-not $names.Count) { return }
    $script:profAt = Get-Date; $script:profKey = $key
    $q = '"'; $arg = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -File $q$self$q -Profils $($names.Keys -join ',') -RiotLock $q$riotLock$q"
    if ($lolLock) { $arg += " -LolLock $q$lolLock$q" }
    $si = New-Object Diagnostics.ProcessStartInfo("$PSHOME\powershell.exe", $arg)
    $si.UseShellExecute = $false; $si.CreateNoWindow = $true; $si.RedirectStandardOutput = $true; $si.StandardOutputEncoding = [Text.Encoding]::UTF8
    $script:profJob = @{ Proc = [Diagnostics.Process]::Start($si); Names = $names }
}
$script:yamlSeen = $null
function Save-Live {
    $w = (Get-Item "$data\RiotGamesPrivateSettings.yaml" -ErrorAction SilentlyContinue).LastWriteTimeUtc
    if (-not $w -or $w -eq $script:yamlSeen -or ([datetime]::UtcNow - $w).TotalSeconds -lt 5) { return }
    $script:yamlSeen = $w
    if (-not (Test-Session)) { return }
    $a = Find-AccountBySub (Get-LiveSub)
    if ($a) {
        $was = Get-SessInfo "$store\$a"; $now = Get-SessInfo $data
        $s1, $n1 = $was -split ' n°'; $s2, $n2 = $now -split ' n°'
        if ($n2 -and ($s1 -ne $s2 -or [int]$n2 -gt [int]$n1)) { Save-Into $a; Write-Log "Sauvegarde automatique de « $a » ($was -> $now)" }
    }
    if ($win.IsVisible -and (Test-Idle)) { Update-List }
}
$script:guardAt = [datetime]::MinValue
$guard = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(3) }
$script:guardPid = 0
$script:shownOff = $null
$script:beat = 0; $script:trimAt = Get-Date
$guard.Add_Tick({
    if (-not $win.IsVisible) {
        if (((Get-Date) - $script:trimAt).TotalMinutes -gt 5) { $script:trimAt = Get-Date; Trim-Memory }
        if (++$script:beat % 3) { return }
    }
    $off = Test-Offline
    if ($off -ne $script:shownOff) { $script:shownOff = $off; Set-Toggle $off $win.IsVisible $xOffTog $xOffTogX }
    if ($win.IsVisible) { Update-State }
    if ($script:busy -or $script:pending) { return }
    try { Save-Live; Update-Profiles } catch { Write-Log "Suivi: $($_.Exception.Message)" }
    if (((Get-Date) - $script:guardAt).TotalSeconds -lt 90) { return }
    $svc = Get-Process RiotClientServices -ErrorAction SilentlyContinue | Select-Object -First 1
    if (-not $svc -or $svc.Id -eq $script:guardPid -or (Get-Process Deceive -ErrorAction SilentlyContinue) -or (Test-RelayLive) -or (Test-InGame)) { return }
    if (((Get-Date) - $svc.StartTime).TotalSeconds -lt 20) { return }
    $script:guardPid = $svc.Id
    $deadRelay = (Get-CimInstance Win32_Process -Filter "ProcessId=$($svc.Id)" -ErrorAction SilentlyContinue).CommandLine -match 'client-config-url'
    $wantOff = (Test-Offline) -and (Get-ChatCert)
    if (-not $deadRelay -and -not $wantOff) { return }
    $script:guardAt = Get-Date
    Write-Log $(if ($wantOff) { 'Riot lancé sans le relais alors que hors ligne est activé : relance en hors ligne' } else { 'Riot lancé par un ancien relais : relance normale' })
    Close-RiotThen 'relaunch' $null
})
$guard.Start()
if ($Show) { Show-Window }
[void]$app.Run()
$tray.Dispose(); $mutex.ReleaseMutex()
