# sky-hands.ps1 - UI Automation + input helper for the sky-hands CLI.
# Reads a JSON request from $env:SKY_HANDS_REQ and prints text output.
$ErrorActionPreference = 'Stop'
[Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)

Add-Type -AssemblyName UIAutomationClient
Add-Type -AssemblyName UIAutomationTypes

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
using System.Text;
using System.Collections.Generic;
using System.Threading;

public class SkyWin {
    [DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
    [DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int n);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
    [DllImport("user32.dll")] public static extern bool GetCursorPos(out POINT p);
    [DllImport("user32.dll")] public static extern void mouse_event(uint f, uint dx, uint dy, uint d, UIntPtr e);
    [DllImport("user32.dll")] public static extern void keybd_event(byte vk, byte scan, uint flags, UIntPtr e);
    [DllImport("user32.dll")] public static extern uint MapVirtualKey(uint code, uint mapType);
    [DllImport("user32.dll", CharSet = CharSet.Unicode)] public static extern int GetWindowText(IntPtr h, StringBuilder sb, int n);
    [DllImport("user32.dll")] public static extern int GetWindowTextLength(IntPtr h);
    [DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
    [DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr h, out RECT r);
    [DllImport("user32.dll")] public static extern bool BringWindowToTop(IntPtr h);
    [DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool attach);
    [DllImport("kernel32.dll")] public static extern uint GetCurrentThreadId();
    [DllImport("user32.dll")] public static extern bool SetWindowPos(IntPtr h, IntPtr after, int x, int y, int cx, int cy, uint flags);
    public delegate bool EnumProc(IntPtr h, IntPtr l);
    [DllImport("user32.dll")] public static extern bool EnumWindows(EnumProc p, IntPtr l);

    public struct POINT { public int X, Y; }
    public struct RECT { public int L, T, R, B; }

    [StructLayout(LayoutKind.Sequential)] struct KEYBDINPUT { public ushort wVk; public ushort wScan; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Sequential)] struct MOUSEINPUT { public int dx; public int dy; public uint mouseData; public uint dwFlags; public uint time; public IntPtr dwExtraInfo; }
    [StructLayout(LayoutKind.Explicit)] struct INPUTUNION { [FieldOffset(0)] public MOUSEINPUT mi; [FieldOffset(0)] public KEYBDINPUT ki; }
    [StructLayout(LayoutKind.Sequential)] struct INPUT { public uint type; public INPUTUNION u; }
    [DllImport("user32.dll", SetLastError = true)] static extern uint SendInput(uint n, INPUT[] inputs, int size);

    public static List<IntPtr> Top() {
        var l = new List<IntPtr>();
        EnumWindows((h, x) => { if (IsWindowVisible(h) && GetWindowTextLength(h) > 0) l.Add(h); return true; }, IntPtr.Zero);
        return l;
    }
    public static List<IntPtr> All() {
        var l = new List<IntPtr>();
        EnumWindows((h, x) => { if (GetWindowTextLength(h) > 0) l.Add(h); return true; }, IntPtr.Zero);
        return l;
    }
    public static string Title(IntPtr h) {
        var sb = new StringBuilder(512);
        GetWindowText(h, sb, 512);
        return sb.ToString();
    }
    public static void Unhide(IntPtr h) {
        if (!IsWindowVisible(h)) {
            ShowWindow(h, 4);
            Thread.Sleep(40);
            ShowWindow(h, 9);
            Thread.Sleep(40);
            ShowWindow(h, 5);
            Thread.Sleep(80);
        }
    }
    public static void Activate(IntPtr h) {
        if (IsIconic(h)) ShowWindow(h, 9);
        else Unhide(h);
        uint fgPid;
        uint fgThread = GetWindowThreadProcessId(GetForegroundWindow(), out fgPid);
        uint me = GetCurrentThreadId();
        if (fgThread != 0 && fgThread != me) AttachThreadInput(me, fgThread, true);
        BringWindowToTop(h);
        SetWindowPos(h, IntPtr.Zero, 0, 0, 0, 0, 0x0001 | 0x0002 | 0x0040);
        SetForegroundWindow(h);
        if (fgThread != 0 && fgThread != me) AttachThreadInput(me, fgThread, false);
        Thread.Sleep(150);
    }
    public static void Move(int x, int y) { SetCursorPos(x, y); }
    public static void Click(int x, int y, bool right, int count) {
        SetCursorPos(x, y);
        Thread.Sleep(60);
        uint down = right ? 0x8u : 0x2u, up = right ? 0x10u : 0x4u;
        for (int i = 0; i < count; i++) {
            mouse_event(down, 0, 0, 0, UIntPtr.Zero);
            Thread.Sleep(45);
            mouse_event(up, 0, 0, 0, UIntPtr.Zero);
            Thread.Sleep(70);
        }
    }
    public static void Drag(int x1, int y1, int x2, int y2) {
        SetCursorPos(x1, y1);
        Thread.Sleep(80);
        mouse_event(0x2u, 0, 0, 0, UIntPtr.Zero);
        Thread.Sleep(80);
        int steps = 24;
        for (int i = 1; i <= steps; i++) {
            SetCursorPos(x1 + (x2 - x1) * i / steps, y1 + (y2 - y1) * i / steps);
            Thread.Sleep(12);
        }
        Thread.Sleep(60);
        mouse_event(0x4u, 0, 0, 0, UIntPtr.Zero);
    }
    public static void Wheel(int delta) { mouse_event(0x800u, 0, 0, unchecked((uint)delta), UIntPtr.Zero); }
    static void Key(ushort vk, bool down, bool extended = false) {
        uint flags = (down ? 0u : 2u) | (extended ? 1u : 0u);
        keybd_event((byte)vk, (byte)MapVirtualKey(vk, 0), flags, UIntPtr.Zero);
    }
    public static void Keys(int[] vks) {
        foreach (int vk in vks) { Key((ushort)vk, true); Thread.Sleep(15); }
        for (int i = vks.Length - 1; i >= 0; i--) { Key((ushort)vks[i], false); Thread.Sleep(15); }
    }
    public static void Text(string text) {
        var list = new List<INPUT>();
        foreach (char ch in text) {
            if (ch == '\r') continue;
            if (ch == '\n') {
                list.Add(new INPUT { type = 1, u = new INPUTUNION { ki = new KEYBDINPUT { wVk = 0x0D, dwFlags = 0 } } });
                list.Add(new INPUT { type = 1, u = new INPUTUNION { ki = new KEYBDINPUT { wVk = 0x0D, dwFlags = 2 } } });
                continue;
            }
            uint downFlags = 4;
            list.Add(new INPUT { type = 1, u = new INPUTUNION { ki = new KEYBDINPUT { wVk = 0, wScan = ch, dwFlags = downFlags } } });
            list.Add(new INPUT { type = 1, u = new INPUTUNION { ki = new KEYBDINPUT { wVk = 0, wScan = ch, dwFlags = downFlags | 2 } } });
        }
        if (list.Count > 0) SendInput((uint)list.Count, list.ToArray(), Marshal.SizeOf(typeof(INPUT)));
    }
}
"@

$req = $null
if ($env:SKY_HANDS_REQ) { $req = $env:SKY_HANDS_REQ | ConvertFrom-Json }
if (-not $req) { throw "No request" }

# ---------- pointer overlay (visible cursor + click ripples + action badge) ----------
$StatePath = Join-Path $env:TEMP 'sky-hands-pointer.json'
$OverlayPidPath = Join-Path $env:TEMP 'sky-hands-overlay.pid'
$OverlayPs1 = Join-Path $PSScriptRoot 'cursor-overlay.ps1'
$ShowPointer = ($env:SKY_HANDS_SHOW_POINTER -ne '0')

function Write-State([int]$x, [int]$y, [int]$click, [string]$kind, [string]$label) {
    $obj = [ordered]@{ x = $x; y = $y; click = $click; clickKind = $kind; label = $label }
    [IO.File]::WriteAllText($StatePath, ($obj | ConvertTo-Json -Compress), [Text.UTF8Encoding]::new($false))
}

function Ensure-Overlay {
    if (-not $ShowPointer -or -not (Test-Path -LiteralPath $OverlayPs1)) { return }
    try {
        if (Test-Path -LiteralPath $OverlayPidPath) {
            $raw = Get-Content -LiteralPath $OverlayPidPath -ErrorAction Stop | Select-Object -First 1
            $op = [int]([string]$raw).Trim()
            $p = Get-Process -Id $op -ErrorAction Stop
            if ($p.ProcessName -match '^powershell') { return }
        }
    } catch {}
    try {
        $cmd = 'powershell.exe -NoProfile -STA -ExecutionPolicy Bypass -WindowStyle Hidden -File "' + $OverlayPs1 + '" "' + $StatePath + '"'
        $r = Invoke-CimMethod -ClassName Win32_Process -MethodName Create -Arguments @{ CommandLine = $cmd }
        if ($r.ReturnValue -eq 0) {
            [IO.File]::WriteAllText($OverlayPidPath, [string]$r.ProcessId, [Text.UTF8Encoding]::new($false))
            $cp = New-Object SkyWin+POINT
            [void][SkyWin]::GetCursorPos([ref]$cp)
            Write-State $cp.X $cp.Y 0 '' ''
            Start-Sleep -Milliseconds 800
        }
    } catch {}
}

function Set-Overlay([int]$x, [int]$y, [string]$label, [bool]$click = $false, [string]$kind = 'left') {
    if (-not $ShowPointer) { return }
    Ensure-Overlay
    try {
        $n = 0
        if (Test-Path -LiteralPath $StatePath) {
            try {
                $cur = [IO.File]::ReadAllText($StatePath) | ConvertFrom-Json
                if ($null -ne $cur.click) { $n = [int]$cur.click }
            } catch {}
        }
        if ($click) { $n++ }
        Write-State $x $y $n $kind $label
    } catch {}
}

function Get-CursorPoint {
    $p = New-Object SkyWin+POINT
    [void][SkyWin]::GetCursorPos([ref]$p)
    return $p
}

function Get-AppName([uint32]$procId) {
    try { return (Get-Process -Id $procId -ErrorAction Stop).ProcessName } catch { return "?" }
}

function Get-Windows([switch]$All) {
    $out = @()
    $handles = if ($All) { [SkyWin]::All() } else { [SkyWin]::Top() }
    foreach ($h in $handles) {
        $title = [SkyWin]::Title($h)
        $procId = [uint32]0
        [void][SkyWin]::GetWindowThreadProcessId($h, [ref]$procId)
        $r = New-Object SkyWin+RECT
        [void][SkyWin]::GetWindowRect($h, [ref]$r)
        $out += [pscustomobject]@{
            Hwnd = [int64]$h; Title = $title; App = (Get-AppName $procId); Pid = $procId
            X = $r.L; Y = $r.T; W = ($r.R - $r.L); H = ($r.B - $r.T)
            Visible = [bool][SkyWin]::IsWindowVisible($h)
        }
    }
    return $out
}

function Find-Window([string]$app) {
    $wins = Get-Windows | Where-Object { $_.App -notmatch '^(powershell|pwsh|conhost|WindowsTerminal)$' -and $_.W -gt 80 -and $_.H -gt 60 }
    if (-not [string]::IsNullOrWhiteSpace($app)) {
        $needle = $app.ToLowerInvariant()
        $exactApp = $wins | Where-Object { $_.App.ToLowerInvariant() -eq $needle }
        if ($exactApp) { return $exactApp[0] }
        $byApp = $wins | Where-Object { $_.App.ToLowerInvariant().Contains($needle) }
        if ($byApp) { return $byApp[0] }
        $byTitle = $wins | Where-Object { $_.Title.ToLowerInvariant().Contains($needle) }
        if ($byTitle) { return $byTitle[0] }
    } else {
        $fg = [SkyWin]::GetForegroundWindow()
        foreach ($w in $wins) { if ($w.Hwnd -eq [int64]$fg) { return $w } }
        foreach ($w in $wins) { if ($w.Title -notmatch 'sky-hands') { return $w } }
    }
    # Fallback: hidden windows (some apps hide their main window after focus changes)
    $all = Get-Windows -All | Where-Object { $_.App -notmatch '^(powershell|pwsh|conhost|WindowsTerminal)$' -and $_.W -gt 200 -and $_.H -gt 150 }
    if (-not [string]::IsNullOrWhiteSpace($app)) {
        $needle = $app.ToLowerInvariant()
        $hit = $all | Where-Object { $_.App.ToLowerInvariant().Contains($needle) -or $_.Title.ToLowerInvariant().Contains($needle) } | Select-Object -First 1
        if ($hit) {
            [SkyWin]::Unhide([IntPtr]$hit.Hwnd)
            Start-Sleep -Milliseconds 120
            return $hit
        }
    }
    return $null
}

$ACT = @('Button','Hyperlink','CheckBox','RadioButton','TabItem','MenuItem','Edit','ComboBox','ListItem','Slider','Spinner','TreeItem','SplitButton','DataItem','Pane')
$EXT = @('Button','Hyperlink','CheckBox','RadioButton','TabItem','MenuItem','Edit','ComboBox','ListItem','Slider','Spinner','TreeItem','SplitButton')

function Collect-Elements([int64]$hwnd) {
    $root = [Windows.Automation.AutomationElement]::FromHandle([IntPtr]$hwnd)
    $walker = [Windows.Automation.TreeWalker]::ControlViewWalker
    $actions = New-Object System.Collections.ArrayList
    $texts = New-Object System.Collections.ArrayList
    $script:visited = 0
    function Walk($el, [int]$depth) {
        if ($depth -gt 12 -or $script:visited -gt 900) { return }
        $script:visited++
        $c = $null
        try { $c = $el.Current } catch { return }
        $ct = $c.ControlType.ProgrammaticName -replace '^ControlType\.', ''
        try {
            if (-not $c.IsOffscreen -and $ACT -contains $ct) {
                $rect = $c.BoundingRectangle
                if ($rect.Width -ge 1 -and $rect.Height -ge 1) {
                    $name = ($c.Name + '').Trim()
                    $value = $null
                    if ($ct -eq 'Edit' -and -not $c.IsPassword) {
                        try {
                            $vp = $el.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern)
                            if ($vp) { $value = $vp.Current.Value }
                        } catch {}
                    }
                    if (($name.Length -gt 0) -or ($ct -eq 'Edit') -or ($ct -eq 'Pane' -and $c.AutomationId -match '^-319(3[0-9]|4[0-9]|5[0-9])$')) {
                        $state = $null
                        if ($ct -eq 'Pane' -and $value -eq $null -and $name.Length -gt 0) {
                            try {
                                $vp = $el.GetCurrentPattern([Windows.Automation.ValuePattern]::Pattern)
                                if ($vp) { $value = $vp.Current.Value }
                            } catch {}
                        }
                        if ($ct -eq 'CheckBox') {
                            try {
                                $tp = $el.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern)
                                if ($tp) { $state = $tp.Current.ToggleState.ToString() }
                            } catch {}
                        } elseif ($ct -eq 'TabItem' -or $ct -eq 'RadioButton') {
                            try {
                                $sp = $el.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern)
                                if ($sp) { $state = if ($sp.Current.IsSelected) { 'selected' } else { '' } }
                            } catch {}
                        }
                        [void]$actions.Add([pscustomobject]@{
                            El = $el; Role = $ct; Name = $name; Value = $value; State = $state
                            X = [int]$rect.X; Y = [int]$rect.Y; W = [int]$rect.Width; H = [int]$rect.Height
                            Aid = $c.AutomationId; Password = $c.IsPassword
                        })
                    }
                }
            } elseif ($ct -eq 'Text' -and -not $c.IsOffscreen) {
                $rect = $c.BoundingRectangle
                $name = ($c.Name + '').Trim()
                if ($name.Length -gt 0 -and $rect.Width -ge 1 -and $rect.Height -ge 1) {
                    [void]$texts.Add([pscustomobject]@{
                        Name = $name; X = [int]$rect.X; Y = [int]$rect.Y; W = [int]$rect.Width; H = [int]$rect.Height; Aid = $c.AutomationId
                    })
                }
            }
        } catch {}
        $child = $null
        try { $child = $walker.GetFirstChild($el) } catch {}
        while ($child -ne $null) {
            Walk $child ($depth + 1)
            try { $child = $walker.GetNextSibling($child) } catch { break }
        }
    }
    Walk $root 0
    return [pscustomobject]@{ Actions = $actions; Texts = $texts; Root = $root }
}

switch ($req.cmd) {
    'windows' {
        $fg = [int64][SkyWin]::GetForegroundWindow()
        $wins = Get-Windows | Where-Object { $_.App -notmatch '^(powershell|pwsh|conhost)$' }
        foreach ($w in $wins) {
            $mark = if ($w.Hwnd -eq $fg) { '*' } else { ' ' }
            Write-Output ("{0} [{1}] {2} - {3}  ({4},{5} {6}x{7})" -f $mark, $w.Pid, $w.App, $w.Title, $w.X, $w.Y, $w.W, $w.H)
        }
    }
    'cursor' {
        $p = New-Object SkyWin+POINT
        [void][SkyWin]::GetCursorPos([ref]$p)
        Write-Output ("cursor: {0},{1}" -f $p.X, $p.Y)
    }
    'focus' {
        $w = Find-Window $req.app
        if (-not $w) { Write-Error "Window not found: $($req.app)"; exit 1 }
        [SkyWin]::Activate([IntPtr]$w.Hwnd)
        $fg = [int64][SkyWin]::GetForegroundWindow()
        $cp = Get-CursorPoint
        Set-Overlay $cp.X $cp.Y ("focus " + $w.App) $false 'left'
        Write-Output ("focused: [{0}] {1} - {2}  hwnd={3} foreground={4}" -f $w.Pid, $w.App, $w.Title, $w.Hwnd, ($fg -eq $w.Hwnd))
    }
    'look' {
        $w = Find-Window $req.app
        if (-not $w) { Write-Error "Window not found: $($req.app)"; exit 1 }
        $res = Collect-Elements $w.Hwnd
        Write-Output ("Window: [{0}] {1} - {2}  ({3},{4} {5}x{6})" -f $w.Pid, $w.App, $w.Title, $w.X, $w.Y, $w.W, $w.H)
        $i = 0
        foreach ($a in $res.Actions) {
            $i++
            $extra = ''
            if ($null -ne $a.Value) { $extra += "  value=`"$($a.Value)`"" }
            if ($a.State) { $extra += "  [$($a.State)]" }
            if ($a.Aid) { $extra += "  aid=$($a.Aid)" }
            Write-Output ("{0,3}. {1} `"{2}`"  @ ({3},{4}) {5}x{6}{7}" -f $i, $a.Role, $a.Name, ($a.X + [int]($a.W/2)), ($a.Y + [int]($a.H/2)), $a.W, $a.H, $extra)
        }
        if ($res.Texts.Count -gt 0) {
            Write-Output "--- text ---"
            foreach ($t in ($res.Texts | Select-Object -First 60)) {
                Write-Output ("     text `"{0}`"  @ ({1},{2})" -f $t.Name, ($t.X + [int]($t.W/2)), ($t.Y + [int]($t.H/2)))
            }
        }
    }
    'press' {
        $w = Find-Window $req.app
        if (-not $w) { Write-Error "Window not found: $($req.app)"; exit 1 }
        [SkyWin]::Activate([IntPtr]$w.Hwnd)
        Start-Sleep -Milliseconds 120
        $res = Collect-Elements $w.Hwnd
        $target = $null
        $idx = 0
        if ($req.idx -and $req.idx -gt 0) {
            if ($req.idx -gt $res.Actions.Count) { Write-Error "Index $($req.idx) out of range (1..$($res.Actions.Count))"; exit 1 }
            $target = $res.Actions[$req.idx - 1]
            $idx = [int]$req.idx
        } else {
            $needle = ([string]$req.name).ToLowerInvariant()
            $exact = @(); $part = @()
            for ($k = 0; $k -lt $res.Actions.Count; $k++) {
                $n = $res.Actions[$k].Name.ToLowerInvariant()
                if ($n -eq $needle) { $exact += $k + 1 }
                elseif ($n.Contains($needle)) { $part += $k + 1 }
            }
            $pick = if ($exact.Count -gt 0) { $exact } else { $part }
            if ($pick.Count -eq 0) { Write-Error "No control matching `"$($req.name)`""; exit 1 }
            if ($pick.Count -gt 1) {
                Write-Output "Ambiguous: matches $($pick -join ', '):"
                foreach ($k in $pick) { $a = $res.Actions[$k - 1]; Write-Output ("{0,3}. {1} `"{2}`"" -f $k, $a.Role, $a.Name) }
                exit 2
            }
            $idx = $pick[0]; $target = $res.Actions[$idx - 1]
        }
        $done = $false; $how = ''
        try {
            if ($target.Role -in @('Button','Hyperlink','SplitButton')) {
                $p = $target.El.GetCurrentPattern([Windows.Automation.InvokePattern]::Pattern)
                if ($p) { $p.Invoke(); $done = $true; $how = 'invoke' }
            }
        } catch {}
        if (-not $done) {
            try {
                if ($target.Role -in @('TabItem','ListItem','RadioButton','DataItem')) {
                    $p = $target.El.GetCurrentPattern([Windows.Automation.SelectionItemPattern]::Pattern)
                    if ($p) { $p.Select(); $done = $true; $how = 'select' }
                }
            } catch {}
        }
        if (-not $done) {
            try {
                if ($target.Role -eq 'CheckBox') {
                    $p = $target.El.GetCurrentPattern([Windows.Automation.TogglePattern]::Pattern)
                    if ($p) { $p.Toggle(); $done = $true; $how = 'toggle' }
                }
            } catch {}
        }
        $cx = $target.X + [int]($target.W / 2); $cy = $target.Y + [int]($target.H / 2)
        if (-not $done) {
            [SkyWin]::Click($cx, $cy, $false, 1); $done = $true; $how = "click ($cx,$cy)"
        }
        $lbl = "press " + $target.Role
        if ($target.Name) { $lbl += ' "' + $target.Name + '"' }
        Set-Overlay $cx $cy $lbl $true 'press'
        $val = if ($null -ne $target.Value) { " value=`"$($target.Value)`"" } else { '' }
        Write-Output ("Pressed #{0} {1} `"{2}`"{3} -> {4}" -f $idx, $target.Role, $target.Name, $val, $how)
    }
    'click' {
        [SkyWin]::Click([int]$req.x, [int]$req.y, [bool]$req.right, $(if ($req.double) { 2 } else { 1 }))
        $kind = if ($req.right) { 'right' } elseif ($req.double) { 'double' } else { 'left' }
        $verb = if ($req.right) { 'right-click' } elseif ($req.double) { 'double-click' } else { 'click' }
        Set-Overlay ([int]$req.x) ([int]$req.y) ("$verb ($($req.x),$($req.y))") $true $kind
        Write-Output ("clicked ({0},{1}){2}" -f $req.x, $req.y, $(if ($req.right) { ' right' } elseif ($req.double) { ' double' } else { '' }))
    }
    'move' {
        [SkyWin]::Move([int]$req.x, [int]$req.y)
        Set-Overlay ([int]$req.x) ([int]$req.y) ("move ($($req.x),$($req.y))") $false 'left'
        Write-Output ("moved ({0},{1})" -f $req.x, $req.y)
    }
    'drag' {
        Set-Overlay ([int]$req.x1) ([int]$req.y1) ("drag -> ($($req.x2),$($req.y2))") $false 'left'
        Start-Sleep -Milliseconds 120
        [SkyWin]::Drag([int]$req.x1, [int]$req.y1, [int]$req.x2, [int]$req.y2)
        Set-Overlay ([int]$req.x2) ([int]$req.y2) ("drop ($($req.x2),$($req.y2))") $true 'left'
        Write-Output ("dragged ({0},{1}) -> ({2},{3})" -f $req.x1, $req.y1, $req.x2, $req.y2)
    }
    'type' {
        [SkyWin]::Text([string]$req.text)
        $t = [string]$req.text; if ($t.Length -gt 30) { $t = $t.Substring(0, 30) + '...' }
        $cp = Get-CursorPoint
        Set-Overlay $cp.X $cp.Y ("type " + $t) $false 'left'
        Write-Output ("typed {0} chars" -f ([string]$req.text).Length)
    }
    'keys' {
        [int[]]$vks = @($req.vks | ForEach-Object { [int]$_ })
        [SkyWin]::Keys($vks)
        $kl = if ($req.label) { [string]$req.label } else { ($vks -join '+') }
        $cp = Get-CursorPoint
        Set-Overlay $cp.X $cp.Y ("keys " + $kl) $false 'left'
        Write-Output ("keys sent: {0}" -f ($vks -join '+'))
    }
    'scroll' {
        $w = Find-Window $req.app
        if ($w) {
            [SkyWin]::Activate([IntPtr]$w.Hwnd)
            $cx = $w.X + [int]($w.W / 2); $cy = $w.Y + [int]($w.H / 2)
            [SkyWin]::Move($cx, $cy)
        }
        Start-Sleep -Milliseconds 120
        $n = if ($req.notches) { [int]$req.notches } else { 3 }
        $delta = if ($req.dir -eq 'up') { 120 * $n } else { -120 * $n }
        for ($i = 0; $i -lt $n; $i++) { [SkyWin]::Wheel($delta / $n); Start-Sleep -Milliseconds 40 }
        $sp = Get-CursorPoint
        Set-Overlay $sp.X $sp.Y ("scroll $($req.dir) x$n") $false 'left'
        Write-Output ("scrolled {0} x{1}" -f $req.dir, $n)
    }
    'open' {
        $file = [string]$req.file
        $argList = @($req.args | Where-Object { $_ -ne $null })
        if ($argList.Count -gt 0) { Start-Process -FilePath $file -ArgumentList $argList }
        else { Start-Process -FilePath $file }
        $cp = Get-CursorPoint
        Set-Overlay $cp.X $cp.Y ("open " + [IO.Path]::GetFileName($file)) $false 'left'
        Write-Output ("opened: {0}" -f $file)
    }
    default { Write-Error "Unknown command: $($req.cmd)"; exit 2 }
}
