param([switch]$Show, [string]$ExportIcon)
$version = '2.1.1'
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

function New-IconPng([int]$s) {
    $g = New-Object Windows.Media.LinearGradientBrush((Col '#E8906F'), (Col '#B9532F'), 45)
    $t = New-Object Windows.Controls.TextBlock -Property @{
        Text = [string][char]0xE748; FontFamily = $iconFont; FontSize = $s * 0.52; Foreground = (Br 'White')
        HorizontalAlignment = 'Center'; VerticalAlignment = 'Center'
    }
    $b = New-Object Windows.Controls.Border -Property @{ Width = $s; Height = $s; CornerRadius = $s * 0.28; Background = $g; Child = $t }
    $b.Measure((New-Object Windows.Size($s, $s))); $b.Arrange((New-Object Windows.Rect(0, 0, $s, $s)))
    $rtb = New-Object Windows.Media.Imaging.RenderTargetBitmap($s, $s, 96, 96, [Windows.Media.PixelFormats]::Pbgra32)
    $rtb.Render($b)
    $enc = New-Object Windows.Media.Imaging.PngBitmapEncoder
    $enc.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($rtb))
    $ms = New-Object IO.MemoryStream; $enc.Save($ms)
    , $ms.ToArray()
}
function Save-Ico($path) {
    $sizes = 16, 24, 32, 48, 256
    $imgs = foreach ($s in $sizes) { , (New-IconPng $s) }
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
$mutex = New-Object Threading.Mutex($true, 'ClaudeSwitchApp', [ref]$created)
$wake = New-Object Threading.EventWaitHandle($false, 'AutoReset', 'ClaudeSwitchShow')
if (-not $created) { [void]$wake.Set(); return }

function Find-Claude {
    $pkg = Get-AppxPackage -Name Claude -ErrorAction SilentlyContinue | Where-Object { $_.PackageFamilyName -like 'Claude_*' } | Select-Object -First 1
    if ($pkg) {
        $script:appDir = "*\WindowsApps\Claude_*_$($pkg.PublisherId)"
        $script:appId = "$($pkg.PackageFamilyName)!$(@((Get-AppxPackageManifest $pkg).Package.Applications.Application)[0].Id)"
        $script:data = Get-ChildItem "$env:LOCALAPPDATA\Claude-Data" -Directory -Filter 'claude_*' -ErrorAction SilentlyContinue |
            Where-Object { Test-Path "$($_.FullName)\config.json" } | Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty FullName
    } else {
        $script:appDir = "$env:LOCALAPPDATA\AnthropicClaude"
        $script:appId = $null
        $script:data = "$env:APPDATA\Claude"
    }
    $script:appOk = [bool]($data -and (Test-Path "$data\config.json") -and ($appId -or (Test-Path "$appDir\claude.exe")))
}
Find-Claude
$store = "$env:APPDATA\ClaudeSwitch"
$cur   = "$store\.current"
$items = 'Network\Cookies', 'Network\Cookies-journal', 'Local Storage', 'IndexedDB'
$keys  = 'oauth:tokenCache', 'oauth:tokenCacheV2', 'lastKnownAccountUuid', 'lastActiveOrgUuid'
New-Item -ItemType Directory -Force $store | Out-Null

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
function Read-Config { Get-Content "$data\config.json" -Raw -Encoding UTF8 | ConvertFrom-Json }
function Write-Config($c) {
    Copy-Item "$data\config.json" "$store\.config-backup.json" -Force
    [IO.File]::WriteAllText("$data\config.json.switch", ($c | ConvertTo-Json -Depth 100), (New-Object Text.UTF8Encoding $false))
    Move-Item -LiteralPath "$data\config.json.switch" "$data\config.json" -Force -ErrorAction Stop
}
function Test-Session {
    try { [bool](Read-Config).lastKnownAccountUuid -and (Test-Path "$data\Network\Cookies") } catch { $false }
}
function Get-ClaudeProcs {
    Get-Process claude -ErrorAction SilentlyContinue | Where-Object { $_.Path -and ($_.Path -like "$appDir\*" -or $_.Path -like "$data\*") }
}
function Get-CodeSessions { @(Get-Process claude -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path -like "$data\*" }).Count }
$startLnk = "$([Environment]::GetFolderPath('Startup'))\Claude Switch.lnk"
$vbs = "$PSScriptRoot\ClaudeSwitch.vbs"
$approved = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\StartupApproved\StartupFolder'
function Test-Autostart {
    if (-not (Test-Path $startLnk)) { return $false }
    $v = (Get-ItemProperty $approved -ErrorAction SilentlyContinue).'Claude Switch.lnk'
    -not ($v -and ($v[0] -band 1))
}
function Set-Autostart([bool]$on) {
    if (-not $on) { Remove-Item $startLnk -ErrorAction SilentlyContinue; return }
    $s = (New-Object -ComObject WScript.Shell).CreateShortcut($startLnk)
    $s.TargetPath = "$env:WINDIR\System32\wscript.exe"; $s.Arguments = "`"$vbs`""
    $s.IconLocation = "$PSScriptRoot\ClaudeSwitch.ico,0"; $s.Description = 'Basculer entre tes comptes Claude'
    $s.Save()
    Remove-ItemProperty $approved 'Claude Switch.lnk' -ErrorAction SilentlyContinue
}
function Start-Claude { if ($appId) { Start-Process "shell:AppsFolder\$appId" } else { Start-Process "$appDir\claude.exe" } }
function Clear-Items {
    foreach ($i in $items) {
        for ($t = 1; Test-Path "$data\$i"; $t++) {
            try { Remove-Item "$data\$i" -Recurse -Force -ErrorAction Stop } catch { if ($t -ge 8) { throw }; Start-Sleep -Milliseconds 150 }
        }
    }
}
function Clear-Session {
    Clear-Items
    $c = Read-Config
    foreach ($k in $keys) { $c.PSObject.Properties.Remove($k) }
    Write-Config $c
}
function Save-Into($n) {
    $dir = "$store\.tmp"
    Remove-Item -LiteralPath $dir -Recurse -Force -ErrorAction SilentlyContinue
    New-Item -ItemType Directory -Force "$dir\Network" | Out-Null
    foreach ($i in $items) { if (Test-Path "$data\$i") { Copy-Item -LiteralPath "$data\$i" "$dir\$i" -Recurse -ErrorAction Stop } }
    $c = Read-Config; $auth = [ordered]@{}
    foreach ($k in $keys) { if ($c.PSObject.Properties[$k]) { $auth[$k] = $c.$k } }
    [IO.File]::WriteAllText("$dir\auth.json", ($auth | ConvertTo-Json -Depth 100), (New-Object Text.UTF8Encoding $false))
    $old = "$store\.ancien~$n"
    Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
    if (Test-Path -LiteralPath "$store\$n") { Move-Dir "$store\$n" $old }
    try { Move-Dir $dir "$store\$n" }
    catch { if (Test-Path -LiteralPath $old) { Move-Dir $old "$store\$n" }; throw }
    Remove-Item -LiteralPath $old -Recurse -Force -ErrorAction SilentlyContinue
    Set-Content $cur $n
}
function Restore-From($n) {
    $dir = "$store\$n"
    foreach ($i in $items) { if (Test-Path "$dir\$i") { Copy-Item -LiteralPath "$dir\$i" "$data\$i" -Recurse -Force -ErrorAction Stop } }
    $c = Read-Config
    foreach ($k in $keys) { $c.PSObject.Properties.Remove($k) }
    $auth = Get-Content "$dir\auth.json" -Raw -Encoding UTF8 | ConvertFrom-Json
    foreach ($p in $auth.PSObject.Properties) { $c | Add-Member -NotePropertyName $p.Name -NotePropertyValue $p.Value }
    Write-Config $c
    Set-Content $cur $n
}
function Get-SavedUuid($n) { try { (Get-Content -LiteralPath "$store\$n\auth.json" -Raw -Encoding UTF8 -ErrorAction Stop | ConvertFrom-Json).lastKnownAccountUuid } catch { } }
function Save-Active {
    $old = Get-Current
    if (-not $old -or -not (Test-Path -LiteralPath "$store\$old")) { return }
    $live = (Read-Config).lastKnownAccountUuid
    if (-not $live -or -not (Test-Session)) { Write-Log "« $old » est déconnecté dans Claude : dernière sauvegarde gardée"; return }
    $saved = Get-SavedUuid $old
    if ($saved -and $saved -ne $live) {
        $n = Get-Accounts | ForEach-Object { $_ } | Where-Object { (Get-SavedUuid $_) -eq $live } | Select-Object -First 1
        for ($i = 2; -not $n; $i++) { if (-not (Test-Path -LiteralPath "$store\Compte $i")) { $n = "Compte $i" } }
        Write-Log "Claude est connecté à un autre compte que « $old » : enregistré dans « $n »"
        $old = $n
    }
    Save-Into $old
}
function Set-Session($n) {
    if ($n -and -not (Get-SavedUuid $n)) { throw "la session de « $n » est illisible" }
    [void](Read-Config)
    $old = Get-Current
    Remove-Item $cur -ErrorAction SilentlyContinue
    try { if ($n) { Clear-Items; Restore-From $n } else { Clear-Session } }
    catch {
        $e = $_
        if ($old -and (Get-SavedUuid $old)) { try { Clear-Items; Restore-From $old } catch { Write-Log "Retour à « $old » impossible : $($_.Exception.Message)" } }
        throw $e
    }
}
function Get-Ago($a) {
    $m = ((Get-Date) - (Get-Item "$store\$a").LastWriteTime).TotalMinutes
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
          <Border Background="#FF35332F" BorderBrush="#1FFFFFFF" BorderThickness="1" CornerRadius="7" Padding="9,5" Margin="2">
            <ContentPresenter TextElement.Foreground="#ECE8E1" TextElement.FontSize="11.5" TextElement.FontFamily="Segoe UI Variable Text, Segoe UI"/>
          </Border>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="IconBtn" TargetType="Button">
      <Setter Property="Width" Value="32"/><Setter Property="Height" Value="32"/>
      <Setter Property="Foreground" Value="#A8A29A"/><Setter Property="Cursor" Value="Hand"/>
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
    <Border x:Name="Card" CornerRadius="18" Background="#FF1F1E1B" BorderBrush="#1FFFFFFF" BorderThickness="1" RenderTransformOrigin="1,1">
      <Border.Effect><DropShadowEffect BlurRadius="24" ShadowDepth="4" Opacity="0.5" Color="#000000"/></Border.Effect>
      <Border.RenderTransform>
        <TransformGroup><ScaleTransform x:Name="Zoom"/><TranslateTransform x:Name="Slide"/></TransformGroup>
      </Border.RenderTransform>
      <StackPanel Margin="12,10,12,12">
        <Grid Margin="4,0,0,10">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <ContentControl x:Name="Logo" Width="24" Height="24" Focusable="False"/>
          <StackPanel Grid.Column="1" Margin="10,0,0,0" Orientation="Horizontal" VerticalAlignment="Center">
            <TextBlock Text="Claude Switch" FontSize="15" FontFamily="Georgia" Foreground="#F5F2EC"/>
            <TextBlock x:Name="Sub" FontSize="12" Foreground="#918B82" Margin="8,1,0,0"/>
          </StackPanel>
          <Button x:Name="Plus" Grid.Column="2" Style="{StaticResource IconBtn}" ToolTip="Ajouter un compte">
            <TextBlock Text="&#xE710;" RenderTransformOrigin="0.5,0.5">
              <TextBlock.RenderTransform><RotateTransform x:Name="PlusRot"/></TextBlock.RenderTransform>
            </TextBlock>
          </Button>
          <Button x:Name="Quit" Grid.Column="3" Style="{StaticResource IconBtn}" Content="&#xE7E8;" ToolTip="Quitter Claude Switch"/>
        </Grid>
        <Border x:Name="AddBox" CornerRadius="10" Background="#FF2A2926" BorderBrush="#FFD97757" BorderThickness="1" Height="42" Padding="12,0,5,0" Margin="0,0,0,10" Visibility="Collapsed" ClipToBounds="True">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock x:Name="Ph" Text="Nom du compte" Foreground="#918B82" FontSize="13" VerticalAlignment="Center" IsHitTestVisible="False"/>
            <TextBox x:Name="NameBox" Background="Transparent" BorderThickness="0" Foreground="#F5F2EC" CaretBrush="#D97757" FontSize="13" VerticalAlignment="Center" Padding="-2,0,0,0" MaxLength="40"/>
            <Border x:Name="AddGo" Grid.Column="1" CornerRadius="7" Background="#FFB9552F" Padding="12,5,12,6" VerticalAlignment="Center" Cursor="Hand">
              <TextBlock Text="Ajouter" FontSize="12" FontWeight="SemiBold" Foreground="White"/>
            </Border>
          </Grid>
        </Border>
        <Border x:Name="Pending" CornerRadius="12" Background="#FF2A2926" Padding="14,12" Margin="0,0,0,10" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
            <Grid Width="16" Height="16" Margin="0,1,12,0" VerticalAlignment="Top">
              <Ellipse Stroke="#30FFFFFF" StrokeThickness="2"/>
              <Path Width="16" Height="16" Stretch="None" Stroke="#D97757" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
                    Data="M8,1 A7,7 0 0 1 15,8" RenderTransformOrigin="0.5,0.5">
                <Path.RenderTransform><RotateTransform x:Name="Rot"/></Path.RenderTransform>
              </Path>
            </Grid>
            <StackPanel Grid.Column="1">
              <TextBlock x:Name="PendTitle" TextWrapping="Wrap" FontSize="13" FontWeight="SemiBold" Foreground="#F5F2EC"/>
              <TextBlock Text="Connecte-toi à l'autre compte dans l'app Claude qui vient de s'ouvrir." TextWrapping="Wrap" FontSize="12" Foreground="#A8A29A" Margin="0,3,0,8"/>
              <TextBlock x:Name="Cancel" Text="Annuler" FontSize="12" FontWeight="SemiBold" Foreground="#EDA287" Cursor="Hand" HorizontalAlignment="Left"/>
            </StackPanel>
          </Grid>
        </Border>
        <StackPanel x:Name="Empty" Margin="0,22,0,24" HorizontalAlignment="Center">
          <TextBlock Text="Aucun compte" FontSize="17" FontFamily="Georgia" Foreground="#F5F2EC" HorizontalAlignment="Center"/>
          <TextBlock x:Name="EmptyHint" TextAlignment="Center" TextWrapping="Wrap" FontSize="12" Foreground="#A8A29A" HorizontalAlignment="Center" Margin="0,4,0,0"/>
        </StackPanel>
        <ScrollViewer x:Name="Scroll" MaxHeight="430" VerticalScrollBarVisibility="Auto" Focusable="False"><StackPanel x:Name="List"/></ScrollViewer>
        <Border x:Name="Status" CornerRadius="10" Background="#26D97757" Padding="12,9" Margin="0,8,0,0" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
            <TextBlock Text="&#xE7BA;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="13" Foreground="#EDA287" Margin="0,2,10,0"/>
            <TextBlock x:Name="StatusText" Grid.Column="1" FontSize="12" Foreground="#F6D9CD" TextWrapping="Wrap"/>
          </Grid>
        </Border>
        <Border x:Name="Undo" CornerRadius="10" Background="#FF35332F" Padding="12,9" Margin="0,8,0,0" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock x:Name="UndoText" FontSize="12" Foreground="#ECE8E1" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="UndoGo" Grid.Column="1" Text="Annuler" FontSize="12" FontWeight="SemiBold" Foreground="#EDA287" Cursor="Hand" Margin="12,0,0,0"/>
          </Grid>
        </Border>
        <StackPanel x:Name="Footer">
        <Border Height="1" Background="#14FFFFFF" Margin="4,12,4,0"/>
        <Grid x:Name="AutoRow" Margin="4,12,2,0" Background="#00FFFFFF" Cursor="Hand">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBlock Text="Lancer avec Windows" FontSize="12" Foreground="#CFC9C0" VerticalAlignment="Center"/>
          <Border x:Name="Track" Grid.Column="1" Width="36" Height="20" CornerRadius="10">
            <Ellipse Width="14" Height="14" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0">
              <Ellipse.RenderTransform><TranslateTransform x:Name="KnobX"/></Ellipse.RenderTransform>
            </Ellipse>
          </Border>
        </Grid>
        </StackPanel>
      </StackPanel>
    </Border>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
foreach ($n in 'Card', 'Zoom', 'Slide', 'Logo', 'Sub', 'Plus', 'PlusRot', 'Quit', 'Empty', 'EmptyHint', 'Scroll', 'List', 'AddBox', 'AddGo', 'Ph', 'NameBox',
    'Pending', 'Rot', 'PendTitle', 'Cancel', 'Status', 'StatusText', 'Undo', 'UndoText', 'UndoGo', 'Footer', 'AutoRow', 'Track', 'KnobX') {
    Set-Variable "x$n" $win.FindName($n) -Scope Script
}
$xLogo.Content = New-Object Windows.Controls.Image -Property @{ Source = [Windows.Media.Imaging.BitmapFrame]::Create((New-Object IO.MemoryStream(, (New-IconPng 72)))) }
$xTrack.Background = New-Object Windows.Media.SolidColorBrush((Col '#33FFFFFF'))
if (-not (Test-Path $vbs)) { $xFooter.Visibility = 'Collapsed' }
function Show-Autostart([bool]$animate) {
    $on = Test-Autostart; $x = $(if ($on) { 16 } else { 0 }); $ms = $(if ($animate) { 220 } else { 1 })
    $xKnobX.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, (Anim $x $ms))
    Fade-Bg $xTrack $(if ($on) { '#D97757' } else { '#33FFFFFF' }) $ms
}
$xAutoRow.Add_MouseLeftButtonUp({
    try { Set-Autostart (-not (Test-Autostart)) } catch { Show-Error 'Impossible de modifier le démarrage automatique.' }
    Show-Autostart $true
})

$palette = '#E8906F', '#8FB0E8', '#7CC4AE', '#E0B56C', '#B9A3E3', '#E29BB4'
$avatarXaml = @'
    <Border x:Name="Av" Width="{AV}" Height="{AV}" CornerRadius="{AR}" Background="{ABG}" VerticalAlignment="Center" RenderTransformOrigin="0.5,0.5">
      <Border.RenderTransform><ScaleTransform/></Border.RenderTransform>
      <TextBlock Text="{INITIAL}" Foreground="{AFG}" FontSize="{AF}" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border>
    <StackPanel Grid.Column="1" Margin="12,0,6,0" VerticalAlignment="Center">
      <StackPanel x:Name="NameLine" Orientation="Horizontal">
        <TextBlock x:Name="Name" Text="{NAME}" FontSize="{NF}" {NX} Foreground="#F5F2EC" TextTrimming="CharacterEllipsis" MaxWidth="{NW}"/>
      </StackPanel>
      <TextBox x:Name="Edit" Visibility="Collapsed" FontSize="13" Foreground="#F5F2EC" Background="#FF151412" BorderThickness="0" CaretBrush="#D97757" Padding="4,2" Margin="-6,-2,0,-1" MaxLength="40"/>
      <TextBlock x:Name="Sub" Text="{SUB}" FontSize="11.5" Foreground="{SUBC}" Margin="0,2,0,0" TextTrimming="CharacterEllipsis"/>
    </StackPanel>
    <Path x:Name="Spin" Grid.Column="2" Width="14" Height="14" Stretch="None" Stroke="#D97757" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
          Data="M7,1 A6,6 0 0 1 13,7" RenderTransformOrigin="0.5,0.5" VerticalAlignment="Center" Margin="0,0,6,0" Visibility="Collapsed">
      <Path.RenderTransform><RotateTransform/></Path.RenderTransform>
    </Path>
    <Border x:Name="More" Grid.Column="3" Width="30" Height="30" CornerRadius="8" Background="#00FFFFFF" ToolTip="Options du compte" VerticalAlignment="Center">
      <TextBlock Text="&#xE712;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="13" Foreground="#918B82" HorizontalAlignment="Center" VerticalAlignment="Center"/>
    </Border>
'@
$cols = '<Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>'
$ns = 'xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"'
$rowXaml = "<Border $ns CornerRadius=`"12`" Padding=`"8,8,6,8`" Margin=`"0,0,0,2`" Cursor=`"Hand`" Focusable=`"True`" FocusVisualStyle=`"{x:Null}`"><Border.RenderTransform><TranslateTransform/></Border.RenderTransform><Grid>$cols$avatarXaml</Grid></Border>"
$heroXaml = "<Border $ns CornerRadius=`"14`" Padding=`"12,12,8,12`" Margin=`"0,0,0,10`"><Border.RenderTransform><TranslateTransform/></Border.RenderTransform><StackPanel><Grid>$cols$avatarXaml</Grid>" + @'
  <StackPanel x:Name="Usage" Margin="2,12,6,0" Visibility="Collapsed"/>
  <Grid Margin="0,12,4,0">
    <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <StackPanel Orientation="Horizontal" VerticalAlignment="Center" Margin="2,0,0,0">
      <Ellipse x:Name="Dot" Width="8" Height="8" Fill="#78736B" VerticalAlignment="Center" Margin="0,1,8,0"/>
      <TextBlock x:Name="State" FontSize="12" Foreground="#CFC9C0"/>
    </StackPanel>
    <Border x:Name="Play" Grid.Column="1" CornerRadius="9" Background="#FFB9552F" Padding="16,7,16,8" Cursor="Hand">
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
# L'app Claude note elle-même l'utilisation de chaque organisation : fh = fenêtre de 5 h, sd = 7 jours, en %
function Get-Window($samples, $key, [int]$hours) {
    $s = @($samples | Where-Object { $null -ne $_.u.$key })
    if (-not $s) { return }
    $last = $s[-1]; $first = $last
    for ($i = $s.Count - 2; $i -ge 0 -and $s[$i].u.$key -gt 0 -and $s[$i].u.$key -le $first.u.$key -and $last.t - $s[$i].t -lt $hours * 3600000; $i--) { $first = $s[$i] }
    $end = [DateTimeOffset]::FromUnixTimeMilliseconds($first.t).LocalDateTime.AddHours($hours)
    $over = (Get-Date) -ge $end
    @{ Pct = $(if ($over) { 0 } else { [int]$last.u.$key }); End = $end; At = [DateTimeOffset]::FromUnixTimeMilliseconds($last.t).LocalDateTime; Over = $over }
}
function Get-Usage($a, $on) {
    try {
        $id = $(if ($on) { Read-Config } else { [IO.File]::ReadAllText("$store\$a\auth.json") | ConvertFrom-Json })
        $org = $id.lastActiveOrgUuid
        if (-not $org) { $org = Get-ChildItem -LiteralPath "$data\claude-code-sessions\$($id.lastKnownAccountUuid)" -Directory -ErrorAction Stop | Sort-Object LastWriteTime -Descending | Select-Object -First 1 -ExpandProperty Name }
        $h = @(([IO.File]::ReadAllText("$data\plan-usage-history.json") | ConvertFrom-Json).samples | Where-Object { $_.org -eq $org } | Sort-Object t)
        $f = Get-Window $h 'fh' 5; $w = Get-Window $h 'sd' 168
        if ($f -and $w) { @{ Five = $f; Week = $w; At = $f.At } }
    } catch { }
}
function Get-When($d) { if ($d.Date -eq (Get-Date).Date) { $d.ToString('HH:mm') } else { $d.ToString('dd/MM à HH:mm') } }
function Get-UseColor($p) { if ($p -ge 90) { '#EF7F72' } elseif ($p -ge 70) { '#E8B45C' } else { '#7CB88A' } }
function New-Gauge($label, $w) {
    $g = New-Object Windows.Controls.Grid -Property @{ Margin = '0,0,0,7' }
    foreach ($x in 58, 0, 42) { $g.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{ Width = $(if ($x) { New-Object Windows.GridLength($x) } else { New-Object Windows.GridLength(1, 'Star') }) })) }
    $t = New-Object Windows.Controls.TextBlock -Property @{ Text = $label; FontSize = 11.5; Foreground = (Br '#A8A29A') }
    $n = New-Object Windows.Controls.TextBlock -Property @{ Text = "$($w.Pct) %"; FontSize = 11.5; FontWeight = 'SemiBold'; Foreground = (Br (Get-UseColor $w.Pct)); HorizontalAlignment = 'Right' }
    $bar = New-Object Windows.Controls.Grid -Property @{ Height = 5; VerticalAlignment = 'Center'; Margin = '0,1,0,0' }
    $bar.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{ Width = (New-Object Windows.GridLength([Math]::Min(100, $w.Pct), 'Star')) }))
    $bar.ColumnDefinitions.Add((New-Object Windows.Controls.ColumnDefinition -Property @{ Width = (New-Object Windows.GridLength((100 - [Math]::Min(100, $w.Pct)), 'Star')) }))
    $bg = New-Object Windows.Controls.Border -Property @{ CornerRadius = 2.5; Background = (Br '#1FFFFFFF') }; [Windows.Controls.Grid]::SetColumnSpan($bg, 2)
    [void]$bar.Children.Add($bg); [void]$bar.Children.Add((New-Object Windows.Controls.Border -Property @{ CornerRadius = 2.5; Background = (Br (Get-UseColor $w.Pct)) }))
    [Windows.Controls.Grid]::SetColumn($bar, 1); [Windows.Controls.Grid]::SetColumn($n, 2)
    foreach ($e in $t, $bar, $n) { [void]$g.Children.Add($e) }
    $g.Background = Br '#00FFFFFF'; $g.ToolTip = $(if ($w.Over) { 'Remis à zéro depuis la dernière mesure' } else { "Remis à zéro au plus tard le $($w.End.ToString('dd/MM à HH:mm'))" })
    $g
}

function New-Row($a, $on) {
    $e = { param($t) [Security.SecurityElement]::Escape($t) }
    $use = Get-Usage $a $on
    $sub = if ($on) { $(if ($use) { "Compte actif · mesuré $(if ($use.At.Date -eq (Get-Date).Date) { 'à' } else { 'le' }) $(Get-When $use.At)" } else { 'Compte actif' }) }
        elseif (-not $use) { Get-Ago $a }
        elseif ($use.Five.Pct -ge 100) { "Limite atteinte, libre avant $(Get-When $use.Five.End)" }
        else { "5 h : $($use.Five.Pct) % · Semaine : $($use.Week.Pct) %" }
    $sum = 0; foreach ($ch in $a.ToCharArray()) { $sum += [int]$ch }
    $tint = $palette[$sum % $palette.Count]
    $x = $(if ($on) { $heroXaml } else { $rowXaml })
    $map = [ordered]@{ '{AV}' = $(if ($on) { '46' } else { '36' }); '{AR}' = $(if ($on) { '13' } else { '10' }); '{AF}' = $(if ($on) { '19' } else { '14.5' })
        '{NF}' = $(if ($on) { '17' } else { '13' }); '{NW}' = $(if ($on) { '194' } else { '208' }); '{NX}' = $(if ($on) { 'FontFamily="Georgia"' } else { 'FontWeight="SemiBold"' })
        '{ABG}' = ($tint -replace '^#', '#33'); '{AFG}' = $tint
        '{SUBC}' = $(if (-not $on -and $use -and [Math]::Max($use.Five.Pct, $use.Week.Pct) -ge 100) { '#EF7F72' } else { '#A8A29A' }); '{INITIAL}' = (& $e $a.Substring(0, 1).ToUpper()); '{SUB}' = (& $e $sub); '{NAME}' = (& $e $a) }
    foreach ($k in $map.Keys) { $x = $x.Replace($k, $map[$k]) }
    $row = [Windows.Markup.XamlReader]::Parse($x)
    $row.Tag = $a
    if ($use -and $on) { $u = $row.FindName('Usage'); [void]$u.Children.Add((New-Gauge '5 heures' $use.Five)); [void]$u.Children.Add((New-Gauge 'Semaine' $use.Week)); $u.Visibility = 'Visible' }
    elseif ($use) { $row.FindName('Sub').ToolTip = "Déjà utilisé, mesuré le $($use.At.ToString('dd/MM à HH:mm'))`nCompte utilisé : $((Get-Ago $a).ToLower())" }
    $row.Background = New-Object Windows.Media.SolidColorBrush((Col $(if ($on) { '#FF2A2926' } else { '#00FFFFFF' })))
    if ($on) {
        $pl = $row.FindName('Play'); $pl.Background = Br '#FFB9552F'
        $pl.Add_MouseEnter({ $this.Opacity = 0.88 }); $pl.Add_MouseLeave({ $this.Opacity = 1 })
        $pl.Add_MouseLeftButtonUp({ $_.Handled = $true; Open-Claude })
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
    $more.Add_MouseLeave({ $this.Background = Br '#00FFFFFF'; $this.Child.Foreground = Br '#918B82' })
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

function New-Chip($text, $color, [bool]$on, $tag) {
    $t = New-Object Windows.Controls.TextBlock -Property @{ Text = $text; FontSize = 11.5; FontWeight = 'SemiBold'; Foreground = (Br $(if ($on) { '#17171B' } else { $color })) }
    $b = New-Object Windows.Controls.Border -Property @{ CornerRadius = 7; Padding = '9,3,9,4'; Margin = '0,0,5,5'; Cursor = 'Hand'; Child = $t; Tag = $tag
        Background = (Br $(if ($on) { $color } else { $color -replace '^#', '#1F' })) }
    $b.Add_MouseEnter({ $this.Opacity = 0.8 })
    $b.Add_MouseLeave({ $this.Opacity = 1 })
    $b.Add_MouseLeftButtonUp({
        $a, $kind, $v = $this.Tag
        switch ($kind) {
            'edit' { $r = Find-Row $a; Toggle-Picker $r; Start-Edit $r }
            'del' { Remove-Account $a }
        }
    })
    $b
}
function Toggle-Picker($row) {
    if (-not $row -or $script:busy) { return }
    $open = $xList.Children | Where-Object { $_.Tag -eq '#picker' } | Select-Object -First 1
    if ($open) { $xList.Children.Remove($open); if ($open.Uid -eq $row.Tag) { return } }
    $a = $row.Tag
    $acts = New-Object Windows.Controls.WrapPanel
    [void]$acts.Children.Add((New-Chip 'Renommer' '#D8D3CB' $false @($a, 'edit', '')))
    [void]$acts.Children.Add((New-Chip 'Supprimer' '#EDA287' $false @($a, 'del', '')))
    $p = New-Object Windows.Controls.Border -Property @{ Tag = '#picker'; Uid = $a; CornerRadius = 12; Padding = '12,11,7,6'; Child = $acts
        Margin = $(if ($a -eq (Get-Current)) { '0,-4,0,10' } else { '0,0,0,8' }); Background = (Br '#FF262522'); RenderTransform = (New-Object Windows.Media.TranslateTransform) }
    $xList.Children.Insert($xList.Children.IndexOf($row) + 1, $p)
    $p.UpdateLayout(); $p.BringIntoView()
}

function Find-Row($a) { $xList.Children | Where-Object { $_.Tag -eq $a } | Select-Object -First 1 }

function Animate-Rows {
    $i = 0
    foreach ($r in $xList.Children) {
        $r.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0 ($i * 25)))
        if ($r.RenderTransform -is [Windows.Media.TranslateTransform]) { $r.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 240 6 ($i * 25) (Ease Quintic))) }
        $i++
    }
}

function Update-State {
    $h = $xList.Children | Where-Object { $_ -is [Windows.Controls.Border] -and $_.FindName('State') } | Select-Object -First 1
    if (-not $h) { return }
    $k = Get-CodeSessions
    $s, $c = if ($script:busy) { 'Un instant…', '#FFC06B' }
        elseif ($k) { $(if ($k -gt 1) { "$k sessions Code ouvertes" } else { '1 session Code ouverte' }), '#7CB88A' }
        elseif (Get-ClaudeProcs) { 'Claude est ouvert', '#7CB88A' } else { 'Claude est fermé', '#78736B' }
    $h.FindName('State').Text = $s; $h.FindName('Dot').Fill = Br $c; $h.FindName('PlayText').Text = 'Ouvrir Claude'
}
function Open-Claude { if (Test-CanAct) { Start-Claude; $hideTimer.Start() } }

function Update-List([switch]$Animate) {
    $script:editing = $null
    $accounts = Get-Accounts
    $c = Get-Current; if ($c -notin $accounts) { $c = $null }
    $script:others = @($accounts | Where-Object { $_ -ne $c })
    if ($script:tray) { $t = $(if ($c) { "Claude Switch · $c" } else { 'Claude Switch' }); $script:tray.Text = $t.Substring(0, [Math]::Min(63, $t.Length)) }
    $xList.Children.Clear()
    foreach ($a in @($c) + $script:others) {
        if (-not $a) { continue }
        try { [void]$xList.Children.Add((New-Row $a ($a -eq $c))) } catch { Write-Log "New-Row $a : $($_.Exception.Message)" }
    }
    $xEmpty.Visibility = $(if ($accounts) { 'Collapsed' } else { 'Visible' })
    $xEmptyHint.Text = $(if (Test-Session) { 'Enregistre le compte connecté avec le bouton +' } else { 'Ajoute ton premier compte avec le bouton +' })
    $xSub.Text = switch ($accounts.Count) { 0 { '' } 1 { '1 compte' } default { "$_ comptes" } }
    Update-State
    if ($Animate -and $win.IsVisible) { Animate-Rows }
}

$script:trashed = $null
$undoTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(8) }
$undoTimer.Add_Tick({ Clear-Trash })
function Clear-Trash {
    $undoTimer.Stop(); $xUndo.Visibility = 'Collapsed'
    Remove-Item -LiteralPath "$store\.corbeille" -Recurse -Force -ErrorAction SilentlyContinue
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
    } catch { Write-Log "Rename: $($_.Exception.Message)"; Show-Error 'Renommage impossible.' }
    Update-List
}

$script:errTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(4) }
$script:errTimer.Add_Tick({ $script:errTimer.Stop(); $xStatus.Visibility = 'Collapsed' })
function Show-Error($t) {
    if (-not $win.IsVisible -or $script:hiding) { if ($tray) { $tray.ShowBalloonTip(6000, 'Claude Switch', $t, 'Warning') }; return }
    $hideTimer.Stop()
    $xStatusText.Text = $t; $xStatus.Visibility = 'Visible'
    $xStatus.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0))
    $script:errTimer.Stop(); $script:errTimer.Interval = [TimeSpan]::FromSeconds([Math]::Max(4, $t.Length / 14)); $script:errTimer.Start()
}

$script:busy = $false
$script:pending = $null
function Test-CanAct {
    if (-not $appOk) { Find-Claude }
    if (-not $appOk) { Show-Error 'App Claude introuvable sur ce PC.'; return $false }
    if ($script:busy -or $script:pending) { return $false }
    $true
}

$closeTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(150) }
$closeTimer.Add_Tick({
    $alive = @(Get-ClaudeProcs)
    if ($alive) { $script:goneAt = $null; $alive | Stop-Process -Force -ErrorAction SilentlyContinue }
    elseif (-not $script:goneAt) { $script:goneAt = Get-Date }
    $late = (Get-Date) -gt $script:killDeadline
    if (-not $late -and -not ($script:goneAt -and ((Get-Date) - $script:goneAt).TotalMilliseconds -gt 600)) { return }
    $closeTimer.Stop()
    try {
        if ($alive) { throw 'Claude refuse de se fermer, réessaie' }
        Complete-Step
        Write-Log "$($script:mode) « $($script:target) » : réussi"
    } catch {
        Write-Log "$($script:mode) « $($script:target) » : $($_.Exception.Message)"
        $script:busy = $false; Update-List; Show-Error "Échec : $($_.Exception.Message)"; Start-Claude
    }
})
function Close-ClaudeThen($mode, $target) {
    $script:busy = $true; $script:mode = $mode; $script:target = $target
    # ponytail: kill net comme Riot Switch ; un cookie renouvelé dans les ~30 dernières secondes peut manquer au snapshot
    Get-ClaudeProcs | Stop-Process -Force -ErrorAction SilentlyContinue
    $script:goneAt = $null; $script:killDeadline = (Get-Date).AddSeconds(12)
    $closeTimer.Start()
}

$hideTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(900) }
$hideTimer.Add_Tick({ $hideTimer.Stop(); Hide-Window })

function Complete-Step {
    Save-Active
    if ($script:mode -eq 'switch') {
        Set-Session $script:target
        Start-Claude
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
        Set-Session $null
        Start-Claude
        $script:busy = $false
        $script:pending = $script:target; $script:deadline = (Get-Date).AddMinutes(5)
        $xPendTitle.Text = "Ajout de « $script:target »"
        Update-List
        Show-Block $xPending
        $poll.Start()
    }
}

$script:confirm = $null
function Test-Confirmed($key) {
    $k = Get-CodeSessions
    if (-not $k) { return $true }
    if ($script:confirm -and $script:confirm.Key -eq $key -and (Get-Date) -lt $script:confirm.Until) { $script:confirm = $null; return $true }
    $script:confirm = @{ Key = $key; Until = (Get-Date).AddSeconds(5) }
    $s = $(if ($k -gt 1) { "$k sessions Claude Code ouvertes seront coupées" } else { '1 session Claude Code ouverte sera coupée' })
    Show-Error "$s. $(if ($key -like 'add:*') { 'Entrée' } else { 'Reclique' }) pour confirmer."
    $false
}

function Switch-To($n, [switch]$Force) {
    if (-not (Test-CanAct)) { return }
    if (-not (Test-Path "$store\$n\auth.json")) { Show-Error "Session de « $n » absente, supprime-le et ajoute-le à nouveau."; return }
    if (-not $Force -and -not (Test-Confirmed "switch:$n")) { return }
    $r = Find-Row $n
    if ($r) {
        $sp = $r.FindName('Spin'); $sp.Visibility = 'Visible'; Start-Spin $sp.RenderTransform 800
        $r.FindName('Sub').Text = 'Connexion…'
    }
    $xStatus.Visibility = 'Collapsed'
    Close-ClaudeThen 'switch' $n
    Update-State
}

function Add-Account($n) {
    $n = Clean-Name $n
    if (-not $n) { return $true }
    if (Test-Path "$store\$n") { Show-Error "« $n » existe déjà."; return $false }
    if (-not (Test-CanAct)) { return $false }
    if (-not (Get-Current) -and (Test-Session)) {
        New-Item -ItemType Directory "$store\$n" | Out-Null
        Set-Content $cur $n
        if (-not (Get-ClaudeProcs)) { Save-Into $n }
        Update-List -Animate
        return $true
    }
    if (-not (Test-Confirmed "add:$n")) { return $false }
    $xStatus.Visibility = 'Collapsed'
    $script:prev = Get-Current
    Close-ClaudeThen 'add' $n
    $true
}

function Stop-Pending($msg) {
    $poll.Stop(); $script:pending = $null
    Hide-Block $xPending
    if ($msg) { Show-Error $msg }
    if ($script:prev -and (Test-Path "$store\$script:prev")) { Switch-To $script:prev -Force }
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

$xAddGo.Add_MouseLeftButtonUp({ if (Add-Account $xNameBox.Text) { Close-AddBox } })
$xPlus.Add_Click({ if ($xAddBox.Visibility -eq 'Visible') { Close-AddBox } else { Open-AddBox } })
$xNameBox.Add_TextChanged({ $xPh.Visibility = $(if ($xNameBox.Text) { 'Collapsed' } else { 'Visible' }) })
$xNameBox.Add_KeyDown({
    if ($_.Key -eq 'Return') { $_.Handled = $true; if (Add-Account $xNameBox.Text) { Close-AddBox } }
    elseif ($_.Key -eq 'Escape') { $_.Handled = $true; Close-AddBox }
})
$xCancel.Add_MouseLeftButtonUp({ Stop-Pending '' })
$xQuit.Add_Click({
    $f = Anim 0 160
    $f.Add_Completed({ $tray.Visible = $false; $app.Shutdown() })
    $xCard.BeginAnimation([Windows.UIElement]::OpacityProperty, $f)
})

$win.Add_KeyDown({
    if ($_.Key -eq 'Escape') { Hide-Window; return }
    if ([Windows.Input.Keyboard]::FocusedElement -is [Windows.Controls.TextBox]) { return }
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
    $xScroll.MaxHeight = [Math]::Max(240, [Windows.SystemParameters]::WorkArea.Height - 260)
    Update-List
    $win.Show(); $win.UpdateLayout(); Set-Position; [void]$win.Activate()
    $xCard.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (Anim 1 300 0.94 0 (Ease Quintic)))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (Anim 1 300 0.94 0 (Ease Quintic)))
    $xSlide.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 300 16 0 (Ease Quintic)))
    if ($xPending.Visibility -eq 'Visible') { Start-Spin $xRot }
    Animate-Rows
    Show-Autostart $false
    if (-not $appOk) { Find-Claude }
    if (-not $appOk) { Show-Error 'App Claude introuvable sur ce PC.' }
}
function Hide-Window {
    if (-not $win.IsVisible -or $script:hiding) { return }
    $script:hiding = $true; $script:hiddenAt = Get-Date
    Close-AddBox
    $f = Anim 0 140 $null 0 (Ease Cubic EaseIn)
    $f.Add_Completed({ if ($script:hiding) { $win.Hide(); $script:hiding = $false; Stop-Idle; $xList.Children.Clear(); Trim-Memory } })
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
    Text = 'Claude Switch'; Visible = $true
}
function Switch-Window {
    if ($win.IsVisible -and -not $script:hiding) { Hide-Window }
    elseif (((Get-Date) - $script:hiddenAt).TotalMilliseconds -gt 300) { Show-Window }
}
$tray.Add_MouseUp({ if ($_.Button -eq 'Left') { Switch-Window } })
Add-Type -ReferencedAssemblies System.Windows.Forms, System.Drawing -TypeDefinition @'
using System; using System.Drawing; using System.Drawing.Drawing2D; using System.Runtime.InteropServices; using System.Windows.Forms;
public class ClaudeSwitchHotkey : NativeWindow {
    [DllImport("user32.dll")] static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);
    public event EventHandler Pressed;
    public bool Ok;
    public ClaudeSwitchHotkey(uint mods, uint vk) { CreateHandle(new CreateParams()); Ok = RegisterHotKey(Handle, 1, mods | 0x4000, vk); }
    protected override void WndProc(ref Message m) { if (m.Msg == 0x0312 && Pressed != null) Pressed(this, EventArgs.Empty); base.WndProc(ref m); }
}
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
$menuLook = New-Object SwitchMenu -Property @{ Back = [Drawing.ColorTranslator]::FromHtml('#201F1C'); Hover = [Drawing.ColorTranslator]::FromHtml('#33312D'); Fore = [Drawing.ColorTranslator]::FromHtml('#F5F2EC'); Muted = [Drawing.ColorTranslator]::FromHtml('#CFC9C0'); Accent = [Drawing.ColorTranslator]::FromHtml('#D97757'); Line = [Drawing.ColorTranslator]::FromHtml('#3D3B36') }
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
    $w = New-Object Windows.Forms.ToolStripMenuItem('Ouvrir Claude Switch'); $w.Add_Click({ Show-Window }); [void]$menu.Items.Add($w)
    $q = New-Object Windows.Forms.ToolStripMenuItem('Quitter'); $q.Add_Click({ $tray.Visible = $false; $app.Shutdown() }); [void]$menu.Items.Add($q)
    Set-MenuSize
}
$menu.Add_Opening({ Update-Menu; $_.Cancel = $false })
# Windows place le menu avant Opening : sa taille doit déjà être connue
$tray.Add_MouseDown({ if ($_.Button -eq 'Right') { Update-Menu } })
$tray.ContextMenuStrip = $menu

try {
    $hotkey = New-Object ClaudeSwitchHotkey(3, 0x43)
    $hotkey.add_Pressed({ Switch-Window })
} catch { $hotkey = $null }
$xLogo.ToolTip = "Claude Switch $version$(if ($hotkey.Ok) { ' · Ctrl+Alt+C' })"

$poll = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(2) }
$poll.Add_Tick({
    if (Test-Session) {
        $poll.Stop()
        New-Item -ItemType Directory -Force "$store\$script:pending" | Out-Null
        Set-Content $cur $script:pending
        $script:pending = $null; $script:prev = $null
        Hide-Block $xPending
        Update-List -Animate
        if (-not $win.IsVisible) { Show-Window }
    } elseif ((Get-Date) -gt $script:deadline) { Stop-Pending 'Ajout annulé : pas de connexion en 5 min.' }
})
$wakeTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromMilliseconds(400) }
$wakeTimer.Add_Tick({ if ($wake.WaitOne(0)) { Show-Window } })
$wakeTimer.Start()

$app = New-Object Windows.Application
$app.ShutdownMode = 'OnExplicitShutdown'
foreach ($p in Get-ChildItem "$env:LOCALAPPDATA\Packages" -Directory -Filter 'Claude_*' -ErrorAction SilentlyContinue) {
    $old = "$($p.FullName)\LocalCache\Roaming\ClaudeSwitch"
    if (-not (Test-Path $old)) { continue }
    foreach ($d in Get-ChildItem -LiteralPath $old -Force) { if (-not (Test-Path -LiteralPath "$store\$($d.Name)")) { Copy-Item -LiteralPath $d.FullName "$store\$($d.Name)" -Recurse } }
    Rename-Item -LiteralPath $old 'ClaudeSwitch.recupere' -ErrorAction SilentlyContinue
    Write-Log "Comptes récupérés depuis $old"
}
Write-Log "Démarrage $version : $((Get-Accounts).Count) comptes"
$app.Add_DispatcherUnhandledException({ Write-Log "Crash évité: $($_.Exception)"; $_.Handled = $true; $script:busy = $false })
Remove-Item -LiteralPath "$store\.corbeille" -Recurse -Force -ErrorAction SilentlyContinue
foreach ($d in Get-ChildItem $store -Directory -Force -Filter '.ancien~*') { $n = $d.Name.Substring(8); if (Test-Path -LiteralPath "$store\$n") { Remove-Item -LiteralPath $d.FullName -Recurse -Force } else { Move-Dir $d.FullName "$store\$n"; Write-Log "Compte « $n » récupéré après une coupure" } }
$stateTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(3) }
$script:trimAt = Get-Date
$stateTimer.Add_Tick({ if ($win.IsVisible) { Update-State } elseif (((Get-Date) - $script:trimAt).TotalMinutes -gt 5) { $script:trimAt = Get-Date; Trim-Memory } }); $stateTimer.Start()
Update-List
if ($Show) { Show-Window }
[void]$app.Run()
$tray.Dispose(); $mutex.ReleaseMutex()
