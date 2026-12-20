param([switch]$Show, [string]$ExportIcon)
$version = '1.9.4'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms, System.Drawing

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
function Get-Launch { if (Test-Path $launchFile) { (Get-Content $launchFile -Raw).Trim() } else { 'riot_client' } }
function Test-Session { (Test-Path "$data\RiotGamesPrivateSettings.yaml") -and (Select-String "$data\RiotGamesPrivateSettings.yaml" -Pattern 'ssid|^\s+refresh_token:\s*"' -Quiet) }
function Test-InGame { [bool](Get-Process VALORANT-Win64-Shipping, 'League of Legends' -ErrorAction SilentlyContinue) }
function Get-RiotProcs { Get-Process RiotClientServices, 'Riot Client', RiotClientCrashHandler, LeagueClient*, VALORANT*, Deceive -ErrorAction SilentlyContinue }
function Save-Into($n) {
    $tmp = "$store\.tmp"
    Remove-Item -LiteralPath $tmp -Recurse -Force -ErrorAction SilentlyContinue
    Copy-Item -LiteralPath $data $tmp -Recurse -ErrorAction Stop
    Remove-Item -LiteralPath "$store\$n" -Recurse -Force -ErrorAction SilentlyContinue
    Move-Item -LiteralPath $tmp "$store\$n" -ErrorAction Stop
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
        if ($was.Split(' ')[1] -ne $now.Split(' ')[1]) { Write-Log "Reconnexion manuelle détectée sur « $target » ($was -> $now)" }
        Save-Into $target
        Write-Log "Sauvegarde de « $target » ($now)"
    } else { Write-Log 'Session ouverte sur un compte non enregistré : aucun compte écrasé' }
}
function Sync-Current {
    $live = Find-AccountBySub (Get-LiveSub)
    if ($live -and $live -ne (Get-Current)) { Set-Content $cur $live }
}

$tagFile = "$store\.tags.json"
$rankFile = "$store\.ranks.json"
$tagColors = [ordered]@{ Main = '#FF6A76'; Smurf = '#7AA2FF'; Alt = '#C29BFF' }
$rankColors = [ordered]@{ Iron = '#9A9AA2'; Bronze = '#C08552'; Silver = '#C9D1D6'; Gold = '#E8C252'; Platinum = '#4CC3C7'; Diamond = '#C688F2'; Ascendant = '#3FCB7E'; Immortal = '#F0566E'; Radiant = '#FFE29A' }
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
    if ($m -lt 1) { 'À l''instant' } elseif ($m -lt 60) { "Il y a $([int]$m) min" } elseif ($m -lt 1440) { "Il y a $([int]($m / 60)) h" } else { "Il y a $([int]($m / 1440)) j" }
}

[xml]$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent" ShowInTaskbar="False" Topmost="True"
        ResizeMode="NoResize" SizeToContent="Height" Width="324" UseLayoutRounding="True"
        FontFamily="Segoe UI Variable Text, Segoe UI" TextOptions.TextFormattingMode="Display">
  <Window.Resources>
    <Style TargetType="ToolTip">
      <Setter Property="OverridesDefaultStyle" Value="True"/><Setter Property="HasDropShadow" Value="False"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="ToolTip">
          <Border Background="#F21E1E25" BorderBrush="#24FFFFFF" BorderThickness="1" CornerRadius="7" Padding="9,4" Margin="2">
            <ContentPresenter TextElement.Foreground="#E6E6EC" TextElement.FontSize="11.5" TextElement.FontFamily="Segoe UI Variable Text, Segoe UI"/>
          </Border>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
    <Style x:Key="IconBtn" TargetType="Button">
      <Setter Property="Width" Value="30"/><Setter Property="Height" Value="30"/>
      <Setter Property="Foreground" Value="#8E8E9A"/><Setter Property="Cursor" Value="Hand"/>
      <Setter Property="FontFamily" Value="Segoe Fluent Icons, Segoe MDL2 Assets"/><Setter Property="FontSize" Value="12"/>
      <Setter Property="Focusable" Value="False"/>
      <Setter Property="Template"><Setter.Value>
        <ControlTemplate TargetType="Button">
          <Border x:Name="B" CornerRadius="8" Background="#00FFFFFF">
            <ContentPresenter HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Border>
          <ControlTemplate.Triggers>
            <Trigger Property="IsMouseOver" Value="True">
              <Setter TargetName="B" Property="Background" Value="#1AFFFFFF"/><Setter Property="Foreground" Value="#FFFFFF"/>
            </Trigger>
            <Trigger Property="IsPressed" Value="True">
              <Setter TargetName="B" Property="Background" Value="#10FFFFFF"/>
            </Trigger>
          </ControlTemplate.Triggers>
        </ControlTemplate>
      </Setter.Value></Setter>
    </Style>
  </Window.Resources>
  <Grid Margin="16">
    <Border x:Name="Card" CornerRadius="16" BorderBrush="#1CFFFFFF" BorderThickness="1" RenderTransformOrigin="1,1">
      <Border.Background>
        <LinearGradientBrush StartPoint="0,0" EndPoint="0,1"><GradientStop Color="#FD1E1E25" Offset="0"/><GradientStop Color="#FD121216" Offset="1"/></LinearGradientBrush>
      </Border.Background>
      <Border.Effect><DropShadowEffect BlurRadius="26" ShadowDepth="4" Opacity="0.6" Color="#000000"/></Border.Effect>
      <Border.RenderTransform>
        <TransformGroup><ScaleTransform x:Name="Zoom"/><TranslateTransform x:Name="Slide"/></TransformGroup>
      </Border.RenderTransform>
      <StackPanel Margin="12,12,12,10">
        <Border Height="1" Margin="56,-12,56,11">
          <Border.Background>
            <LinearGradientBrush StartPoint="0,0" EndPoint="1,0"><GradientStop Color="#00FF4655" Offset="0"/><GradientStop Color="#B0FF4655" Offset="0.5"/><GradientStop Color="#00FF4655" Offset="1"/></LinearGradientBrush>
          </Border.Background>
        </Border>
        <Grid Margin="2,0,0,10">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <ContentControl x:Name="Logo" Width="34" Height="34" Focusable="False">
            <ContentControl.Effect><DropShadowEffect BlurRadius="14" ShadowDepth="0" Opacity="0.45" Color="#FF4655"/></ContentControl.Effect>
          </ContentControl>
          <StackPanel Grid.Column="1" Margin="11,0,0,0" VerticalAlignment="Center">
            <TextBlock Text="Riot Switch" FontSize="14.5" FontWeight="SemiBold" Foreground="#F2F2F6"/>
            <TextBlock x:Name="Sub" FontSize="11" Foreground="#7E7E8A" Margin="0,1,0,0"/>
          </StackPanel>
          <Button x:Name="Plus" Grid.Column="2" Style="{StaticResource IconBtn}" ToolTip="Ajouter un compte">
            <TextBlock Text="&#xE710;" RenderTransformOrigin="0.5,0.5">
              <TextBlock.RenderTransform><RotateTransform x:Name="PlusRot"/></TextBlock.RenderTransform>
            </TextBlock>
          </Button>
          <Button x:Name="Quit" Grid.Column="3" Style="{StaticResource IconBtn}" Content="&#xE7E8;" ToolTip="Quitter Riot Switch" Margin="2,0,0,0"/>
        </Grid>
        <Border Height="1" Background="#12FFFFFF" Margin="0,0,0,8"/>
        <StackPanel x:Name="Empty" Margin="0,16,0,16" HorizontalAlignment="Center">
          <Grid Width="52" Height="52" HorizontalAlignment="Center">
            <Grid.RenderTransform><TranslateTransform x:Name="Float"/></Grid.RenderTransform>
            <Ellipse Fill="#0DFFFFFF" Stroke="#14FFFFFF" StrokeThickness="1"/>
            <TextBlock Text="&#xE77B;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="20" Foreground="#6A6A76" HorizontalAlignment="Center" VerticalAlignment="Center"/>
          </Grid>
          <TextBlock Text="Aucun compte" FontSize="13" FontWeight="SemiBold" Foreground="#D2D2DA" HorizontalAlignment="Center" Margin="0,10,0,2"/>
          <TextBlock Text="Ajoute ton premier compte avec +" FontSize="11.5" Foreground="#7E7E8A" HorizontalAlignment="Center"/>
        </StackPanel>
        <StackPanel x:Name="List"/>
        <Border x:Name="AddBox" CornerRadius="11" Background="#10FFFFFF" BorderBrush="#99FF4655" BorderThickness="1" Height="42" Padding="12,0" Margin="0,4,0,2" Visibility="Collapsed" ClipToBounds="True">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock x:Name="Ph" Text="Nom (vide = pseudo Riot)" Foreground="#6A6A76" FontSize="13" VerticalAlignment="Center" IsHitTestVisible="False"/>
            <TextBox x:Name="NameBox" Background="Transparent" BorderThickness="0" Foreground="#F2F2F6" CaretBrush="#FF4655" FontSize="13" VerticalAlignment="Center" Padding="-2,0,0,0"/>
            <Border Grid.Column="1" CornerRadius="5" Background="#14FFFFFF" Padding="6,1" VerticalAlignment="Center">
              <TextBlock Text="Entrée" FontSize="10.5" Foreground="#8E8E9A"/>
            </Border>
          </Grid>
        </Border>
        <Border x:Name="Pending" CornerRadius="11" Background="#12FF4655" BorderBrush="#30FF4655" BorderThickness="1" Padding="12,10" Margin="0,4,0,2" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
            <Grid Width="16" Height="16" Margin="0,1,11,0" VerticalAlignment="Top">
              <Ellipse Stroke="#30FF4655" StrokeThickness="2"/>
              <Path Width="16" Height="16" Stretch="None" Stroke="#FF4655" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
                    Data="M8,1 A7,7 0 0 1 15,8" RenderTransformOrigin="0.5,0.5">
                <Path.RenderTransform><RotateTransform x:Name="Rot"/></Path.RenderTransform>
              </Path>
            </Grid>
            <StackPanel Grid.Column="1">
              <TextBlock x:Name="PendTitle" TextWrapping="Wrap" FontSize="12.5" FontWeight="SemiBold" Foreground="#F2F2F6"/>
              <TextBlock Text="Connecte-toi dans le Riot Client avec « Rester connecté » coché." TextWrapping="Wrap" FontSize="11.5" Foreground="#9A9AA6" Margin="0,3,0,7"/>
              <TextBlock x:Name="Cancel" Text="Annuler" FontSize="11.5" FontWeight="SemiBold" Foreground="#FF6A76" Cursor="Hand" HorizontalAlignment="Left"/>
            </StackPanel>
          </Grid>
        </Border>
        <Border x:Name="Status" CornerRadius="9" Background="#14FF4655" Padding="10,7" Margin="0,4,0,2" Visibility="Collapsed">
          <StackPanel Orientation="Horizontal">
            <TextBlock Text="&#xE7BA;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="#FF6A76" VerticalAlignment="Center" Margin="0,0,8,0"/>
            <TextBlock x:Name="StatusText" FontSize="11.5" Foreground="#FFB3BA" TextWrapping="Wrap" MaxWidth="240"/>
          </StackPanel>
        </Border>
        <Border x:Name="Upd" CornerRadius="9" Background="#163FCB7E" BorderBrush="#2E3FCB7E" BorderThickness="1" Padding="10,7" Margin="0,4,0,2" Cursor="Hand" Visibility="Collapsed">
          <Grid>
            <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
            <TextBlock Text="&#xE896;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12" Foreground="#5FE39A" VerticalAlignment="Center" Margin="0,0,8,0"/>
            <TextBlock x:Name="UpdText" Grid.Column="1" FontSize="11.5" Foreground="#BFF2D4" VerticalAlignment="Center" TextTrimming="CharacterEllipsis"/>
            <TextBlock x:Name="UpdBtn" Grid.Column="2" Text="Installer" FontSize="11.5" FontWeight="SemiBold" Foreground="#5FE39A" VerticalAlignment="Center" Margin="8,0,0,0"/>
          </Grid>
        </Border>
        <Border Height="1" Background="#12FFFFFF" Margin="0,8,0,8"/>
        <Grid Margin="4,0,0,0">
          <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/></Grid.ColumnDefinitions>
          <TextBlock Text="Ouvrir ensuite" FontSize="11" Foreground="#7E7E8A" VerticalAlignment="Center"/>
          <Border Grid.Column="1" HorizontalAlignment="Right" CornerRadius="9" Background="#0EFFFFFF" BorderBrush="#0AFFFFFF" BorderThickness="1" Padding="2">
            <Grid>
              <Border x:Name="Thumb" Width="0" CornerRadius="7" HorizontalAlignment="Left">
                <Border.Background>
                  <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="#FF5A67" Offset="0"/><GradientStop Color="#E02B40" Offset="1"/></LinearGradientBrush>
                </Border.Background>
                <Border.RenderTransform><TranslateTransform x:Name="ThumbX"/></Border.RenderTransform>
              </Border>
              <StackPanel x:Name="Seg" Orientation="Horizontal"/>
            </Grid>
          </Border>
        </Grid>
        <Grid x:Name="StartRow" Margin="4,9,2,1">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBlock Text="Lancer avec Windows" FontSize="11" Foreground="#7E7E8A" VerticalAlignment="Center"/>
          <Border x:Name="Tog" Grid.Column="1" Width="34" Height="19" CornerRadius="9.5" Cursor="Hand">
            <Ellipse Width="13" Height="13" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0">
              <Ellipse.RenderTransform><TranslateTransform x:Name="TogX"/></Ellipse.RenderTransform>
            </Ellipse>
          </Border>
        </Grid>
        <Grid Margin="4,9,2,1" ToolTip="Lance le jeu en hors ligne dans le chat Riot (via Deceive)">
          <Grid.ColumnDefinitions><ColumnDefinition/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
          <TextBlock Text="Apparaître hors ligne" FontSize="11" Foreground="#7E7E8A" VerticalAlignment="Center"/>
          <Border x:Name="OffTog" Grid.Column="1" Width="34" Height="19" CornerRadius="9.5" Cursor="Hand">
            <Ellipse Width="13" Height="13" Fill="White" HorizontalAlignment="Left" Margin="3,0,0,0">
              <Ellipse.RenderTransform><TranslateTransform x:Name="OffTogX"/></Ellipse.RenderTransform>
            </Ellipse>
          </Border>
        </Grid>
      </StackPanel>
    </Border>
  </Grid>
</Window>
'@
$win = [Windows.Markup.XamlReader]::Load((New-Object Xml.XmlNodeReader $xaml))
foreach ($n in 'Card', 'Zoom', 'Slide', 'Logo', 'Sub', 'Plus', 'PlusRot', 'Quit', 'Empty', 'Float', 'List', 'AddBox', 'Ph', 'NameBox',
    'Pending', 'Rot', 'PendTitle', 'Cancel', 'Status', 'StatusText', 'Thumb', 'ThumbX', 'Seg', 'StartRow', 'Tog', 'TogX', 'OffTog', 'OffTogX','Upd', 'UpdText', 'UpdBtn') {
    Set-Variable "x$n" $win.FindName($n) -Scope Script
}
$xLogo.ToolTip = "Riot Switch $version · Ctrl+Alt+R"
$xLogo.Content = New-Logo 34
$xKnob = $xLogo.Content.Children[2].Child.Children[2].RenderTransform

$palette = @('#FF6B77', '#D81E35'), @('#7AA2FF', '#3D63E0'), @('#4BE0CF', '#159C8F'), @('#FFC06B', '#E0862A'), @('#C29BFF', '#7C4DDB'), @('#FF9BBC', '#D9487A')
$rowXaml = @'
<Border xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation" xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        CornerRadius="11" Padding="7,6" Margin="0,0,0,3" Cursor="Hand">
  <Border.RenderTransform><TranslateTransform/></Border.RenderTransform>
  <Grid>
    <Grid.ColumnDefinitions><ColumnDefinition Width="Auto"/><ColumnDefinition/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/><ColumnDefinition Width="Auto"/></Grid.ColumnDefinitions>
    <Grid Width="40" Height="40">
      <Ellipse Stroke="#FF4655" StrokeThickness="2" Visibility="{ACTIVE}"/>
      <Border x:Name="Av" Width="32" Height="32" CornerRadius="16" RenderTransformOrigin="0.5,0.5">
        <Border.Background>
          <LinearGradientBrush StartPoint="0,0" EndPoint="1,1"><GradientStop Color="{C1}" Offset="0"/><GradientStop Color="{C2}" Offset="1"/></LinearGradientBrush>
        </Border.Background>
        <Border.RenderTransform><ScaleTransform/></Border.RenderTransform>
        <TextBlock Text="{INITIAL}" Foreground="White" FontSize="13" FontWeight="SemiBold" HorizontalAlignment="Center" VerticalAlignment="Center"/>
      </Border>
    </Grid>
    <StackPanel Grid.Column="1" Margin="10,0,8,0" VerticalAlignment="Center">
      <StackPanel x:Name="NameLine" Orientation="Horizontal">
        <TextBlock x:Name="Name" Text="{NAME}" FontSize="13" FontWeight="{WEIGHT}" Foreground="#ECECF1" TextTrimming="CharacterEllipsis" MaxWidth="120"/>
        <Border x:Name="TagPill" CornerRadius="5" Padding="6,0,6,1" Margin="7,1,0,0" VerticalAlignment="Center" Visibility="Collapsed">
          <TextBlock x:Name="TagText" FontSize="10" FontWeight="SemiBold"/>
        </Border>
      </StackPanel>
      <TextBox x:Name="Edit" Visibility="Collapsed" FontSize="13" Foreground="#F2F2F6" Background="#16FFFFFF" BorderThickness="0" CaretBrush="#FF4655" Padding="3,1" Margin="-4,-2,0,-1"/>
      <TextBlock x:Name="Sub" FontSize="10.5" Foreground="#757582" Margin="0,1,0,0" TextTrimming="CharacterEllipsis"><Run x:Name="RankRun" FontWeight="SemiBold"/><Run Text="{AGO}"/></TextBlock>
    </StackPanel>
    <Border x:Name="Pill" Grid.Column="2" CornerRadius="6" Background="#24FF4655" Padding="7,2" VerticalAlignment="Center" Visibility="{ACTIVE}">
      <StackPanel Orientation="Horizontal">
        <Ellipse Width="5" Height="5" Fill="#FF6A76" VerticalAlignment="Center" Margin="0,0,5,0"/>
        <TextBlock Text="Actif" FontSize="10.5" FontWeight="SemiBold" Foreground="#FF6A76"/>
      </StackPanel>
    </Border>
    <Path x:Name="Spin" Grid.Column="2" Width="14" Height="14" Stretch="None" Stroke="#FF4655" StrokeThickness="2" StrokeStartLineCap="Round" StrokeEndLineCap="Round"
          Data="M7,1 A6,6 0 0 1 13,7" RenderTransformOrigin="0.5,0.5" VerticalAlignment="Center" Margin="0,0,6,0" Visibility="Collapsed">
      <Path.RenderTransform><RotateTransform/></Path.RenderTransform>
    </Path>
    <TextBlock x:Name="TagBtn" Grid.Column="3" Text="&#xE8EC;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12.5" Foreground="#7E7E8A"
               Width="28" Height="28" TextAlignment="Center" Padding="0,7,0,0" Margin="4,0,0,0" Opacity="0" Visibility="Collapsed" ToolTip="Étiquette et rang" Background="#00FFFFFF"/>
    <TextBlock x:Name="Pen" Grid.Column="4" Text="&#xE70F;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12.5" Foreground="#7E7E8A"
               Width="28" Height="28" TextAlignment="Center" Padding="0,7,0,0" Margin="0" Opacity="0" Visibility="Collapsed" ToolTip="Renommer" Background="#00FFFFFF"/>
    <TextBlock x:Name="Trash" Grid.Column="5" Text="&#xE74D;" FontFamily="Segoe Fluent Icons, Segoe MDL2 Assets" FontSize="12.5" Foreground="#7E7E8A"
               Width="28" Height="28" TextAlignment="Center" Padding="0,7,0,0" Margin="0" Opacity="0" Visibility="Collapsed" ToolTip="Supprimer" Background="#00FFFFFF"/>
  </Grid>
</Border>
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

function New-Row($a, $on) {
    $sum = 0; foreach ($ch in $a.ToCharArray()) { $sum += [int]$ch }
    $p = $palette[$sum % $palette.Count]
    $esc = [Security.SecurityElement]::Escape($a)
    $x = $rowXaml.Replace('{C1}', $p[0]).Replace('{C2}', $p[1]).Replace('{INITIAL}', [Security.SecurityElement]::Escape($a.Substring(0, 1).ToUpper())).
        Replace('{NAME}', $esc).Replace('{AGO}', [Security.SecurityElement]::Escape((@((Get-RiotId (Get-Claims "$store\$a")), $(if ($on) { 'Connecté' } else { Get-Ago $a })) | Where-Object { $_ }) -join ' · ')).
        Replace('{ACTIVE}', $(if ($on) { 'Visible' } else { 'Collapsed' })).Replace('{WEIGHT}', $(if ($on) { 'SemiBold' } else { 'Normal' }))
    $row = [Windows.Markup.XamlReader]::Parse($x)
    $row.Tag = $a
    $row.Background = New-Object Windows.Media.SolidColorBrush((Col $(if ($on) { '#12FF4655' } else { '#00FFFFFF' })))
    $trash = $row.FindName('Trash'); $trash.Tag = $a
    $pen = $row.FindName('Pen'); $pen.Tag = $row
    $ed = $row.FindName('Edit'); $ed.Tag = $a
    $tb = $row.FindName('TagBtn'); $tb.Tag = $row
    Set-RowTag $row (Get-Tags)[$a]
    $row.Add_MouseEnter({
        if ($this.Tag -ne (Get-Current)) { Fade-Bg $this '#10FFFFFF' }
        Set-Scale $this.FindName('Av') 1.08
        foreach ($n in 'TagBtn', 'Pen', 'Trash') { $e = $this.FindName($n); $e.Visibility = 'Visible'; $e.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 150)) }
    })
    $row.Add_MouseLeave({
        if ($this.Tag -ne (Get-Current)) { Fade-Bg $this '#00FFFFFF' }
        Set-Scale $this.FindName('Av') 1
        foreach ($n in 'TagBtn', 'Pen', 'Trash') { $e = $this.FindName($n); $e.BeginAnimation([Windows.UIElement]::OpacityProperty, $null); $e.Opacity = 0; $e.Visibility = 'Collapsed' }
        $t = $this.FindName('Trash')
        $t.Text = [string][char]0xE74D; $t.Foreground = Br '#7E7E8A'; $t.ToolTip = 'Supprimer'
    })
    $row.Add_MouseLeftButtonDown({ if (-not $script:editing) { Set-Scale $this.FindName('Av') 0.94 90 } })
    $row.Add_MouseLeftButtonUp({
        if ($script:editing) { return }
        if ($this.Tag -ne (Get-Current)) { Switch-To $this.Tag }
        else {
            Set-Scale $this.FindName('Av') 1.08
            if (-not (Get-Process 'Riot Client', LeagueClient, VALORANT* -ErrorAction SilentlyContinue) -and (Test-CanAct)) { Close-RiotThen 'relaunch' $null; $hideTimer.Start() }
        }
    })
    $tb.Add_MouseEnter({ $this.Foreground = Br '#E6E6EC' })
    $tb.Add_MouseLeave({ $this.Foreground = Br '#7E7E8A' })
    $tb.Add_MouseLeftButtonDown({ $_.Handled = $true })
    $tb.Add_MouseLeftButtonUp({ $_.Handled = $true; Toggle-Picker $this.Tag })
    $rk = (Get-Tags $rankFile)[$a]
    if ($rk -and $rankColors.Contains($rk)) { $rr = $row.FindName('RankRun'); $rr.Text = "$rk · "; $rr.Foreground = Br $rankColors[$rk] }
    if (Test-Path -LiteralPath "$store\$a\.relogin") { $rr = $row.FindName('RankRun'); $rr.Text = 'Reconnexion nécessaire · '; $rr.Foreground = Br '#FF6A76' }
    $pen.Add_MouseEnter({ $this.Foreground = Br '#E6E6EC' })
    $pen.Add_MouseLeave({ $this.Foreground = Br '#7E7E8A' })
    $pen.Add_MouseLeftButtonDown({ $_.Handled = $true })
    $pen.Add_MouseLeftButtonUp({ $_.Handled = $true; Start-Edit $this.Tag })
    $ed.Add_KeyDown({
        if ($_.Key -eq 'Return') { $_.Handled = $true; Rename-Account $this.Tag $this.Text }
        elseif ($_.Key -eq 'Escape') { $_.Handled = $true; $script:editing = $null; Update-List }
    })
    $ed.Add_LostKeyboardFocus({ if ($script:editing -eq $this.Tag) { Rename-Account $this.Tag $this.Text } })
    $trash.Add_MouseEnter({ if ($this.ToolTip -ne 'Confirmer') { $this.Foreground = Br '#E6E6EC' } })
    $trash.Add_MouseLeave({ if ($this.ToolTip -ne 'Confirmer') { $this.Foreground = Br '#7E7E8A' } })
    $trash.Add_MouseLeftButtonDown({ $_.Handled = $true })
    $trash.Add_MouseLeftButtonUp({
        $_.Handled = $true
        if ($this.ToolTip -eq 'Confirmer') { Remove-Account $this.Tag }
        else { $this.Text = [string][char]0xE8FB; $this.Foreground = Br '#FF6A76'; $this.ToolTip = 'Confirmer' }
    })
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

function New-Chip($text, $color, [bool]$on, $tag) {
    $t = New-Object Windows.Controls.TextBlock -Property @{ Text = $text; FontSize = 10.5; FontWeight = 'SemiBold'; Foreground = (Br $(if ($on) { '#FFFFFF' } else { $color })) }
    $b = New-Object Windows.Controls.Border -Property @{ CornerRadius = 6; Padding = '7,2'; Margin = '0,0,4,4'; Cursor = 'Hand'; Child = $t; Tag = $tag
        Background = (Br $(if ($on) { $color -replace '^#', '#B0' } else { $color -replace '^#', '#1E' })) }
    $b.Add_MouseEnter({ $this.Opacity = 0.8 })
    $b.Add_MouseLeave({ $this.Opacity = 1 })
    $b.Add_MouseLeftButtonUp({
        $a, $kind, $v = $this.Tag
        $f = if ($kind -eq 'rank') { $rankFile } else { $tagFile }
        Set-Tag $a $(if ($v -eq (Get-Tags $f)[$a]) { $null } else { $v }) $f
        Update-List
    })
    $b
}
function Toggle-Picker($row) {
    $open = $xList.Children | Where-Object { $_.Tag -eq '#picker' } | Select-Object -First 1
    if ($open) { $xList.Children.Remove($open); if ($open.Uid -eq $row.Tag) { return } }
    $a = $row.Tag
    $tag = (Get-Tags)[$a]; $rank = (Get-Tags $rankFile)[$a]
    $stack = New-Object Windows.Controls.StackPanel
    foreach ($set in @(@('tag', $tagColors, $tag), @('rank', $rankColors, $rank))) {
        $wrap = New-Object Windows.Controls.WrapPanel
        foreach ($k in $set[1].Keys) { [void]$wrap.Children.Add((New-Chip $k $set[1][$k] ($k -eq $set[2]) @($a, $set[0], $k))) }
        [void]$stack.Children.Add($wrap)
    }
    $p = New-Object Windows.Controls.Border -Property @{ Tag = '#picker'; Uid = $a; CornerRadius = 9; Padding = '8,8,4,4'; Margin = '8,0,8,6'; Child = $stack
        Background = (Br '#0EFFFFFF'); RenderTransform = (New-Object Windows.Media.TranslateTransform) }
    $xList.Children.Insert($xList.Children.IndexOf($row) + 1, $p)
    $p.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0))
    $p.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 260 -6 0 (Ease Quintic)))
}

function Find-Row($a) { $xList.Children | Where-Object { $_.Tag -eq $a } | Select-Object -First 1 }

function Animate-Rows {
    $i = 0
    foreach ($r in $xList.Children) {
        $r.Opacity = 0
        $r.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 260 0 (60 + $i * 40)))
        $r.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 320 10 (60 + $i * 40) (Ease Quintic)))
        $i++
    }
}

function Update-List([switch]$Animate) {
    $script:editing = $null
    if (-not $script:busy -and -not $script:pending) { try { Sync-Current } catch { Write-Log "Sync: $($_.Exception.Message)" } }
    $c = Get-Current
    $accounts = Get-Accounts
    $xList.Children.Clear()
    foreach ($a in $accounts) { try { [void]$xList.Children.Add((New-Row $a ($a -eq $c))) } catch { Write-Log "New-Row $a : $($_.Exception.Message)" } }
    if (-not $accounts.Count) { Write-Log "Liste vide : $(@([IO.Directory]::GetDirectories($store)).Count) dossiers dans $store" }
    $xEmpty.Visibility = $(if ($accounts) { 'Collapsed' } else { 'Visible' })
    $xSub.Text = switch ($accounts.Count) { 0 { 'Aucun compte' } 1 { '1 compte' } default { "$_ comptes" } }
    if ($Animate -and $win.IsVisible) { Animate-Rows }
    if ($tray) { $t = $(if ($c) { "Riot Switch · $c" } else { 'Riot Switch' }); $tray.Text = $t.Substring(0, [Math]::Min(63, $t.Length)) }
}

function Remove-Account($a) {
    $r = Find-Row $a
    if (-not $a -or -not $r) { return }
    $script:delTag = $a
    $fade = Anim 0 180
    $fade.Add_Completed({
        if ($script:delTag) { Remove-Item -LiteralPath "$store\$script:delTag" -Recurse -Force -ErrorAction SilentlyContinue; Set-Tag $script:delTag $null; Set-Tag $script:delTag $null $rankFile }
        if ((Get-Current) -eq $script:delTag) { Remove-Item $cur -ErrorAction SilentlyContinue }
        Update-List
    })
    $r.RenderTransform.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, (Anim 24 180 0 0 (Ease Cubic EaseIn)))
    $r.BeginAnimation([Windows.UIElement]::OpacityProperty, $fade)
}

$script:editing = $null
function Start-Edit($row) {
    if ($script:busy -or $script:pending) { return }
    $script:editing = $row.Tag
    $row.FindName('NameLine').Visibility = 'Collapsed'
    $ed = $row.FindName('Edit'); $ed.Text = $row.Tag; $ed.Visibility = 'Visible'
    [void]$ed.Focus(); $ed.SelectAll()
}
function Rename-Account($old, $new) {
    $script:editing = $null
    $new = ($new -replace '[\\/:*?"<>|]', '').Trim()
    if (-not $new -or $new -ceq $old -or $script:busy -or $script:pending) { Update-List; return }
    if ($new -ine $old -and (Test-Path -LiteralPath "$store\$new")) { Update-List; Show-Error "« $new » existe déjà."; return }
    try {
        Move-Item -LiteralPath "$store\$old" "$store\.renommage" -ErrorAction Stop
        Move-Item -LiteralPath "$store\.renommage" "$store\$new" -ErrorAction Stop
        if ((Get-Current) -eq $old) { Set-Content $cur $new }
        foreach ($f in $tagFile, $rankFile) { $t = (Get-Tags $f)[$old]; if ($t) { Set-Tag $old $null $f; Set-Tag $new $t $f } }
    } catch { Write-Log "Rename: $($_.Exception.Message)"; Show-Error 'Renommage impossible.' }
    Update-List
}

$script:errTimer = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(4) }
$script:errTimer.Add_Tick({ $script:errTimer.Stop(); $xStatus.Visibility = 'Collapsed' })
function Show-Error($t) {
    $xStatusText.Text = $t; $xStatus.Visibility = 'Visible'
    $xStatus.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0))
    $shake = New-Object Windows.Media.Animation.DoubleAnimation(-7, 0, (Ms 420))
    $shake.EasingFunction = New-Object Windows.Media.Animation.ElasticEase -Property @{ Oscillations = 3; Springiness = 4; EasingMode = 'EaseOut' }
    $xSlide.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, $shake)
    $script:errTimer.Stop(); $script:errTimer.Start()
}

$products = [ordered]@{ riot_client = 'Client'; valorant = 'VALORANT'; league_of_legends = 'LoL' }
foreach ($k in $products.Keys) {
    $t = New-Object Windows.Controls.TextBlock -Property @{ Text = $products[$k]; FontSize = 11; FontWeight = 'SemiBold'; Foreground = (Br '#8E8E9A') }
    $b = New-Object Windows.Controls.Border -Property @{ CornerRadius = 7; Padding = '10,4'; Cursor = 'Hand'; Tag = $k; Child = $t; Background = (Br '#00FFFFFF') }
    $b.Add_MouseEnter({ if ($this.Tag -ne (Get-Launch)) { $this.Child.Foreground = Br '#D8D8E0' } })
    $b.Add_MouseLeave({ if ($this.Tag -ne (Get-Launch)) { $this.Child.Foreground = Br '#8E8E9A' } })
    $b.Add_MouseLeftButtonUp({ Set-Content $launchFile $this.Tag; Move-Thumb $true })
    [void]$xSeg.Children.Add($b)
}
function Move-Thumb([bool]$animate) {
    $sel = Get-Launch
    $item = $xSeg.Children | Where-Object { $_.Tag -eq $sel } | Select-Object -First 1
    foreach ($c in $xSeg.Children) { $c.Child.Foreground = Br $(if ($c.Tag -eq $sel) { '#FFFFFF' } else { '#8E8E9A' }) }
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
    $knob.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, (Anim $(if ($on) { 15 } else { 0 }) $ms $null 0 (Ease Back)))
}
function Set-Startup([bool]$on) {
    if ($on) {
        $s = (New-Object -ComObject WScript.Shell).CreateShortcut($startLnk)
        $s.TargetPath = "$env:WINDIR\System32\wscript.exe"; $s.Arguments = "`"$vbs`""
        $s.IconLocation = "$PSScriptRoot\RiotSwitch.ico,0"; $s.Save()
    } else { Remove-Item $startLnk -ErrorAction SilentlyContinue }
}
$xTog.Add_MouseLeftButtonUp({ $on = -not (Test-Path $startLnk); Set-Startup $on; Set-Toggle $on $true })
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
        Spawn(() => Accept(cfgL, ServeConfig));
        Spawn(() => Accept(chatL, ServeChat));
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
    const string BotId = "5b7e2c41-9d3a-4f6e-8c12-7a0e4d9b3f61";
    const string BotJid = BotId + "@eu1.pvp.net";
    const string BotName = "Ethone";

    public static void SetStatus(string s)
    {
        if (s == Status) return;
        Status = s;
        try { if (OffFile != null) { if (s == "chat") File.Delete(OffFile); else File.WriteAllText(OffFile, "1"); } } catch { }
        lock (conns) foreach (var c in conns) { c.Resend(); c.BotPresence(); if (s != "chat") c.Say(StatusText()); }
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

    static void Spawn(ThreadStart f) { new Thread(f) { IsBackground = true }.Start(); }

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
        readonly List<string> queue = new List<string>();
        readonly object wl = new object();
        static readonly System.Text.RegularExpressions.Regex stanzaEnd = new System.Text.RegularExpressions.Regex(@"(</iq>|</presence>|</message>|<(iq|presence|message)\b[^<>]*/>)\s*$");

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
            ToClient("<presence from='" + BotJid + "/RC-RiotSwitch' id='rs-p'><games><keystone><st>chat</st><s.t>" + t + "</s.t><s.p>keystone</s.p></keystone><league_of_legends><st>chat</st><s.t>" + t + "</s.t><s.p>league_of_legends</s.p><s.r>EUW1</s.r><m>" + label + "</m><p>" + lol + "</p></league_of_legends></games><show>chat</show><platform>riot</platform><status>" + label + "</status></presence>");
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
            if (!greeted && Status != "chat") { greeted = true; var me = this; Spawn(() => { Thread.Sleep(8000); me.Say(StatusText()); }); }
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
            var buf = new byte[16384];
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
                    var text = Encoding.UTF8.GetString(buf, 0, n);
                    if (text.Contains(BotId)) { if (text.Contains("<message")) FromBot(text); }
                    else if (text.Contains("<presence"))
                    {
                        LastPresence = text;
                        var masked = Mask(text, Status);
                        var i = masked.IndexOf("<show>");
                        Log("présence envoyée: " + (i < 0 ? "?" : masked.Substring(i, Math.Min(22, masked.Length - i))));
                        Send(Out, masked);
                    }
                    else Send(to, buf, n);
                }
            }
            catch { }
            Close();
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

    public static string Mask(string xml, string status)
    {
        if (status == "chat") return xml;
        XElement root;
        try { root = XElement.Parse("<x>" + xml + "</x>"); } catch { return xml; }
        foreach (var p in root.Elements("presence"))
        {
            if (p.Attribute("to") != null) continue;
            var show = p.Element("show");
            if (show != null) show.Value = status;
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
$certUrl = 'https://github.com/Rub19/riot-switch/releases/download/chat-cert/chat.pfx'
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
function Start-Relay($pfx) {
    if (-not ('RsOffline' -as [type])) { Add-Type -TypeDefinition $relayCs -ReferencedAssemblies System.Web.Extensions, System.Xml, System.Xml.Linq, System.Core, System.Security }
    [RsOffline]::LogPath = "$store\.relay.log"
    [RsOffline]::LocalHost = 'chat-local.ethone.dev'
    [RsOffline]::OffFile = $offFile
    [RsOffline]::Status = $(if (Test-Offline) { 'offline' } else { 'chat' })
    [RsOffline]::Start([RsOffline]::LoadPfx($pfx, 'riotswitch'))
}
function Test-RelayLive { ('RsOffline' -as [type]) -and [RsOffline]::Running -and [bool](Get-Process RiotClientServices -ErrorAction SilentlyContinue) }

$xOffTog.Add_MouseLeftButtonUp({ try { Switch-Offline } catch { Write-Log "Hors ligne: $($_.Exception.Message)"; Show-Error "Échec : $($_.Exception.Message)" } })
function Switch-Offline {
    $on = -not (Test-Offline)
    Write-Log "Hors ligne -> $on (relais actif=$(Test-RelayLive), occupé=$($script:busy), attente=$($script:pending))"
    if ($on -and -not (Test-RelayLive) -and -not (Get-ChatCert) -and -not (Get-Deceive)) { return }
    if ($on) { Set-Content $offFile 1 } else { Remove-Item $offFile -ErrorAction SilentlyContinue }
    Set-Toggle $on $true $xOffTog $xOffTogX
    if (Test-RelayLive) { [RsOffline]::SetStatus($(if ($on) { 'offline' } else { 'chat' })); return }
    if (Test-InGame) { Show-Error 'Ferme le jeu : le changement s''appliquera au prochain lancement.' }
    elseif ((Get-Process 'Riot Client', LeagueClient -ErrorAction SilentlyContinue) -and -not $script:busy -and -not $script:pending) { Close-RiotThen 'relaunch' $null }
}

function Start-RiotProduct {
    $p = Get-Launch
    $arg = if ($p -eq 'riot_client') { '--launch-product=riot_client' } else { "--launch-product=$p --launch-patchline=live" }
    if (Test-Offline) {
        $pfx = Get-ChatCert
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

function Complete-Step {
    Save-Active
    if ($script:mode -eq 'relaunch') { Start-RiotProduct; $script:busy = $false; return }
    if ($script:mode -eq 'switch' -and -not (Test-Path -LiteralPath "$store\$script:target\RiotGamesPrivateSettings.yaml")) { throw "le compte « $script:target » est introuvable" }
    Remove-Item $data -Recurse -Force -ErrorAction SilentlyContinue
    if ($script:mode -eq 'switch') {
        Copy-Item -LiteralPath "$store\$script:target" $data -Recurse -ErrorAction Stop
        Set-Content $cur $script:target
        Remove-Item -LiteralPath "$data\.relogin" -ErrorAction SilentlyContinue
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
        $poll.Start()
    }
}

function Switch-To($n) {
    if (-not (Test-CanAct)) { return }
    $r = Find-Row $n
    if ($r) {
        $r.FindName('Pill').Visibility = 'Collapsed'
        $sp = $r.FindName('Spin'); $sp.Visibility = 'Visible'; Start-Spin $sp.RenderTransform 800
        $r.FindName('Sub').Text = 'Connexion…'
        Fade-Bg $r '#12FF4655'
    }
    $xStatus.Visibility = 'Collapsed'
    Close-RiotThen 'switch' $n
}

function Add-Account($n) {
    $n = ($n -replace '[\\/:*?"<>|]', '').Trim()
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
    $xPlusRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, (Anim 45 260 $null 0 (Ease Back)))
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

$xPlus.Add_Click({ if ($xAddBox.Visibility -eq 'Visible') { Close-AddBox } else { Open-AddBox } })
$xNameBox.Add_TextChanged({ $xPh.Visibility = $(if ($xNameBox.Text) { 'Collapsed' } else { 'Visible' }) })
$xNameBox.Add_KeyDown({
    if ($_.Key -eq 'Return') { $_.Handled = $true; $n = $xNameBox.Text; Close-AddBox; Add-Account $n }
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
    if ($xNameBox.IsKeyboardFocused -or $script:editing) { return }
    if ("$($_.Key)" -match '^(D|NumPad)([1-9])$') {
        $a = (Get-Accounts)[[int]$Matches[2] - 1]
        if ($a -and $a -ne (Get-Current)) { Switch-To $a }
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
    Update-List
    $win.Show(); $win.UpdateLayout(); Set-Position; [void]$win.Activate()
    $xCard.BeginAnimation([Windows.UIElement]::OpacityProperty, (Anim 1 200 0))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (Anim 1 300 0.94 0 (Ease Quintic)))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (Anim 1 300 0.94 0 (Ease Quintic)))
    $xSlide.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 0 300 16 0 (Ease Quintic)))
    $xKnob.BeginAnimation([Windows.Media.TranslateTransform]::XProperty, (Anim 0 520 -9 120 (Ease Back)))
    $xFloat.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $float)
    if ($xPending.Visibility -eq 'Visible') { Start-Spin $xRot }
    Animate-Rows
    Move-Thumb $false
    Set-Toggle (Test-Path $startLnk) $false
    Set-Toggle (Test-Offline) $false $xOffTog $xOffTogX
    if (-not $rcOk) { Show-Error 'Riot Client introuvable sur ce PC.' }
}
function Hide-Window {
    if (-not $win.IsVisible -or $script:hiding) { return }
    $script:hiding = $true; $script:hiddenAt = Get-Date
    Close-AddBox
    $f = Anim 0 140 $null 0 (Ease Cubic EaseIn)
    $f.Add_Completed({ if ($script:hiding) { $win.Hide(); $script:hiding = $false; Stop-Idle; Trim-Memory } })
    $xCard.BeginAnimation([Windows.UIElement]::OpacityProperty, $f)
    $xSlide.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, (Anim 10 140 $null 0 (Ease Cubic EaseIn)))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleXProperty, (Anim 0.97 140))
    $xZoom.BeginAnimation([Windows.Media.ScaleTransform]::ScaleYProperty, (Anim 0.97 140))
}
$win.Add_Deactivated({ if (-not $script:busy -and -not $script:pending) { Hide-Window } })

$float = New-Object Windows.Media.Animation.DoubleAnimation(0, -4, (Ms 1600))
$float.AutoReverse = $true; $float.RepeatBehavior = [Windows.Media.Animation.RepeatBehavior]::Forever
$float.EasingFunction = Ease Sine EaseInOut
function Stop-Idle {
    $xFloat.BeginAnimation([Windows.Media.TranslateTransform]::YProperty, $null)
    $xRot.BeginAnimation([Windows.Media.RotateTransform]::AngleProperty, $null)
}
function Trim-Memory {
    [GC]::Collect()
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
$tray.Add_MouseUp({ Toggle-Window })

Add-Type -Namespace RS -Name Hk -MemberDefinition '[DllImport("user32.dll")] public static extern bool RegisterHotKey(IntPtr h, int id, uint mods, uint vk);'
$hwnd = (New-Object Windows.Interop.WindowInteropHelper $win).EnsureHandle()
[void][RS.Hk]::RegisterHotKey($hwnd, 0x5253, 0x4003, 0x52)
[Windows.Interop.HwndSource]::FromHwnd($hwnd).AddHook({
    param($h, $msg, $wp, $lp, [ref]$handled)
    if ($msg -eq 0x0312) { $handled.Value = $true; Toggle-Window }
    [IntPtr]::Zero
})

$poll = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(2) }
$poll.Add_Tick({
    if (Test-Session) {
        $poll.Stop()
        $n = $script:pending
        Start-Sleep 3
        try {
            $c = Get-Claims $data
            $dup = if ($c) { Find-AccountBySub $c.sub }
            if ($dup) { $n = $dup }
            elseif ($n -eq '*') {
                $base = if ($c -and $c.acct.game_name) { ($c.acct.game_name -replace '[\\/:*?"<>|]', '').Trim() } else { 'Compte' }
                if (-not $base) { $base = 'Compte' }
                $n = $base; $i = 2
                while (Test-Path -LiteralPath "$store\$n") { $n = "$base $i"; $i++ }
            }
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

$updateRepo = 'Rub19/riot-switch'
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
Update-List
Write-Log "Démarrage $version : $((Get-Accounts).Count) comptes dans $store (existe=$(Test-Path $store)) user=$env:USERNAME"
$app.Add_DispatcherUnhandledException({ Write-Log "Crash évité: $($_.Exception)"; $_.Handled = $true; $script:busy = $false })
Update-List
$script:guardAt = [datetime]::MinValue
$guard = New-Object Windows.Threading.DispatcherTimer -Property @{ Interval = [TimeSpan]::FromSeconds(3) }
$script:guardPid = 0
$script:shownOff = $null
$guard.Add_Tick({
    $off = Test-Offline
    if ($off -ne $script:shownOff) { $script:shownOff = $off; Set-Toggle $off $win.IsVisible $xOffTog $xOffTogX }
    if ($script:busy -or $script:pending -or ((Get-Date) - $script:guardAt).TotalSeconds -lt 90) { return }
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
