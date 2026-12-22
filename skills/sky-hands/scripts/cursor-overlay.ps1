param(
    [string]$StateFile = "$env:TEMP\sky-hands-pointer.json",
    [int]$IdleSeconds = 300
)
# sky-hands pointer overlay - a transparent, click-through cursor + click ripple
# drawn above every other window so the user can see where sky-hands is acting.
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName PresentationFramework, PresentationCore, WindowsBase, System.Windows.Forms

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class OverlayWin {
    [DllImport("user32.dll")] public static extern int GetWindowLong(IntPtr h, int i);
    [DllImport("user32.dll")] public static extern int SetWindowLong(IntPtr h, int i, int v);
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
}
"@

$xaml = @'
<Window xmlns="http://schemas.microsoft.com/winfx/2006/xaml/presentation"
        xmlns:x="http://schemas.microsoft.com/winfx/2006/xaml"
        WindowStyle="None" AllowsTransparency="True" Background="Transparent"
        Topmost="True" ShowInTaskbar="False" ResizeMode="NoResize"
        IsHitTestVisible="False" Focusable="False" ShowActivated="False">
  <Canvas x:Name="Root" IsHitTestVisible="False">
    <Canvas x:Name="Ripples" IsHitTestVisible="False"/>
    <Canvas x:Name="PointerHost" Width="0" Height="0" IsHitTestVisible="False">
      <Path x:Name="Arrow" Data="M 0 0 L 0 27 L 6.5 21 L 10.8 30.5 L 14.8 28.6 L 10.6 19.4 L 19.5 19.4 Z"
            Fill="#FFF7F8FF" Stroke="#E6000000" StrokeThickness="1.7" StrokeLineJoin="Round">
        <Path.RenderTransform>
          <ScaleTransform x:Name="ArrowScale" ScaleX="1.35" ScaleY="1.35"/>
        </Path.RenderTransform>
        <Path.Effect>
          <DropShadowEffect Color="#000000" BlurRadius="6" ShadowDepth="2" Opacity="0.55"/>
        </Path.Effect>
      </Path>
    </Canvas>
    <Border x:Name="Badge" Background="#F0181B2C" CornerRadius="9" Padding="11,5"
            BorderBrush="#66FFFFFF" BorderThickness="1" Visibility="Collapsed" IsHitTestVisible="False">
      <TextBlock x:Name="BadgeText" Foreground="#FFF4F6FF" FontFamily="Segoe UI" FontSize="14" FontWeight="SemiBold"/>
    </Border>
  </Canvas>
</Window>
'@

$reader = New-Object System.Xml.XmlNodeReader ([xml]$xaml)
$window = [Windows.Markup.XamlReader]::Load($reader)
$vs = [System.Windows.Forms.SystemInformation]::VirtualScreen
$window.Left = $vs.Left
$window.Top = $vs.Top
$window.Width = $vs.Width
$window.Height = $vs.Height

$root = $window.FindName('Root')
$ripplesLayer = $window.FindName('Ripples')
$pointerHost = $window.FindName('PointerHost')
$arrow = $window.FindName('Arrow')
$arrowScale = $window.FindName('ArrowScale')
$badge = $window.FindName('Badge')
$badgeText = $window.FindName('BadgeText')

$S = @{
    lastRaw = $null
    lastChange = [DateTime]::UtcNow
    click = 0
    x = -9999
    y = -9999
    ripples = New-Object System.Collections.ArrayList
    badgeStart = [DateTime]::MinValue
    pulseStart = [DateTime]::MinValue
    lastLabel = ''
}

function Hex-Brush([string]$hex) {
    $c = [Windows.Media.ColorConverter]::ConvertFromString($hex)
    return New-Object Windows.Media.SolidColorBrush($c)
}

$timer = New-Object System.Windows.Threading.DispatcherTimer
$timer.Interval = [TimeSpan]::FromMilliseconds(33)
$timer.Add_Tick({
    $now = [DateTime]::UtcNow
    $raw = $null
    try { if (Test-Path -LiteralPath $StateFile) { $raw = [IO.File]::ReadAllText($StateFile) } } catch {}
    if ($raw -and $raw -ne $S.lastRaw) {
        $S.lastRaw = $raw
        $S.lastChange = $now
        $j = $null
        try { $j = $raw | ConvertFrom-Json } catch {}
        if ($j) {
            if ($j.quit -eq $true) { $timer.Stop(); $window.Close(); return }
            if ($null -ne $j.x -and $null -ne $j.y) {
                $S.x = [int]$j.x
                $S.y = [int]$j.y
                $S.lastLabel = [string]$j.label
            }
            $clickNow = 0
            if ($null -ne $j.click) { $clickNow = [int]$j.click }
            if ($clickNow -gt $S.click) {
                $S.click = $clickNow
                $kind = [string]$j.clickKind
                $colorHex = '#FFFF4D6D'
                $ring = 2.6
                if ($kind -eq 'right') { $colorHex = '#FF45C9FF' }
                elseif ($kind -eq 'double') { $colorHex = '#FFFFD24D'; $ring = 2.0 }
                elseif ($kind -eq 'press') { $colorHex = '#FF7CF5A2' }
                $el = New-Object System.Windows.Shapes.Ellipse
                $el.Stroke = (Hex-Brush $colorHex)
                $el.StrokeThickness = $ring
                $el.Fill = [Windows.Media.Brushes]::Transparent
                $el.Width = 12
                $el.Height = 12
                $el.IsHitTestVisible = $false
                $ripplesLayer.Children.Add($el) | Out-Null
                [void]$S.ripples.Add(@{ El = $el; X = $S.x; Y = $S.y; Start = $now; Index = $S.click })
                $S.badgeStart = $now
                $S.pulseStart = $now
                if ($S.lastLabel) {
                    $badgeText.Text = $S.lastLabel
                    $badge.Visibility = [Windows.Visibility]::Visible
                }
            }
        }
    }

    # Pointer position (hotspot is the arrow tip at 0,0)
    [Windows.Controls.Canvas]::SetLeft($pointerHost, ($S.x - $vs.Left - 1))
    [Windows.Controls.Canvas]::SetTop($pointerHost, ($S.y - $vs.Top - 1))

    # Click pulse on the arrow
    $pulse = 1.35
    if ($S.pulseStart -ne [DateTime]::MinValue) {
        $age = ($now - $S.pulseStart).TotalMilliseconds
        if ($age -lt 220) {
            $k = $age / 220.0
            $pulse = 1.35 - 0.42 * [Math]::Sin($k * [Math]::PI)
            if ($k -gt 0.5) { $pulse = 1.35 - 0.42 * (1 - $k) * 2 }
        }
    }
    $arrowScale.ScaleX = $pulse
    $arrowScale.ScaleY = $pulse

    # Ripples expand and fade out
    for ($i = $S.ripples.Count - 1; $i -ge 0; $i--) {
        $r = $S.ripples[$i]
        $age = ($now - $r.Start).TotalMilliseconds
        if ($age -ge 560) {
            $ripplesLayer.Children.Remove($r.El) | Out-Null
            $S.ripples.RemoveAt($i)
            continue
        }
        $t = $age / 560.0
        $size = 12 + 54 * $t
        $r.El.Width = $size
        $r.El.Height = $size
        $r.El.Opacity = [Math]::Max(0, 0.95 * (1 - $t))
        [Windows.Controls.Canvas]::SetLeft($r.El, ($r.X - $vs.Left - $size / 2))
        [Windows.Controls.Canvas]::SetTop($r.El, ($r.Y - $vs.Top - $size / 2))
    }

    # Badge text near the pointer, fading out
    if ($badge.Visibility -eq [Windows.Visibility]::Visible) {
        $age = ($now - $S.badgeStart).TotalMilliseconds
        [Windows.Controls.Canvas]::SetLeft($badge, ($S.x - $vs.Left + 24))
        [Windows.Controls.Canvas]::SetTop($badge, ($S.y - $vs.Top + 22))
        if ($age -gt 1250) {
            $badge.Opacity = [Math]::Max(0, 1 - ($age - 1250) / 350.0)
        } else {
            $badge.Opacity = 1
        }
        if ($age -gt 1600) {
            $badge.Visibility = [Windows.Visibility]::Collapsed
            $badge.Opacity = 1
        }
    }

    # Exit after a long idle period
    if (($now - $S.lastChange).TotalSeconds -gt $IdleSeconds) {
        $timer.Stop()
        $window.Close()
    }
})

$window.Add_Loaded({
    $helper = New-Object System.Windows.Interop.WindowInteropHelper($window)
    $hwnd = $helper.Handle
    $ex = [OverlayWin]::GetWindowLong($hwnd, -20)
    $ex = $ex -bor 0x20 -bor 0x80000 -bor 0x80 -bor 0x08000000
    [void][OverlayWin]::SetWindowLong($hwnd, -20, $ex)
    [void][OverlayWin]::SetWindowPos($hwnd, [IntPtr](-1), 0, 0, 0, 0, 0x0003 -bor 0x0010 -bor 0x0020)
    $timer.Start()
})

$window.ShowDialog() | Out-Null
