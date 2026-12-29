# Starts Escape from Tarkov or Arena through the Battlestate Games Launcher.
#
# The games only start from the launcher, which has no "start this game" argument and exposes no
# accessible controls. So this selects the game's tab and presses Play with real clicks, and uses
# the launcher's log to decide when that's safe and to confirm it worked.
param(
    [Parameter(Mandatory)][ValidateSet('eft', 'arena')][string]$Game,
    [switch]$Worker,  # Set when this script restarts itself in the background
    [switch]$NoPlay   # Testing: do everything except press Play
)
$ErrorActionPreference = 'Stop'

$Title = @{ eft = 'Escape from Tarkov'; arena = 'Escape from Tarkov: Arena' }[$Game]
$Process = @{ eft = 'EscapeFromTarkov'; arena = 'EscapeFromTarkovArena' }[$Game]

# Positions inside the launcher window, measured at its standard size.
$BaseWidth = 1432
$TabPoint = @{ eft = @(115, 160); arena = @(115, 240) }[$Game]
$PlayPoint = @(1249, 643)

function Get-LauncherPath {
    foreach ($root in 'HKLM:\SOFTWARE\WOW6432Node', 'HKLM:\SOFTWARE', 'HKCU:\SOFTWARE') {
        $key = "$root\Microsoft\Windows\CurrentVersion\Uninstall\{B0FDA062-7581-4D67-B085-C4E7C358037F}_is1"
        $dir = (Get-ItemProperty $key -ErrorAction SilentlyContinue).InstallLocation
        if ($dir -and (Test-Path (Join-Path $dir 'BsgLauncher.exe'))) { return Join-Path $dir 'BsgLauncher.exe' }
    }
    $default = 'C:\Battlestate Games\BsgLauncher\BsgLauncher.exe'
    if (Test-Path $default) { return $default }
    throw "The Battlestate Games Launcher isn't installed"
}

# Runs a program from Explorer's process. Switchblade kills a command's own child processes.
function Start-Detached($file, $arguments, $dir, $show) {
    $hwnd = 0
    $desktop = (New-Object -ComObject Shell.Application).Windows().FindWindowSW(0, $null, 8, [ref]$hwnd, 1)
    $desktop.Document.Application.ShellExecute($file, $arguments, $dir, 'open', $show)
}

if (Get-Process $Process -ErrorAction SilentlyContinue) {
    Write-Output "$Title is already running"
    exit 0
}

if (-not $Worker) {
    # A cold launcher start can outlast Switchblade's 15 second limit, so continue in the background.
    try {
        [void](Get-LauncherPath)
        $flags = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Game $Game -Worker"
        if ($NoPlay) { $flags += ' -NoPlay' }
        Start-Detached 'powershell.exe' $flags $PSScriptRoot 0
        Write-Output "Starting $Title"
        exit 0
    } catch {
        Write-Output $_.Exception.Message
        exit 1
    }
}

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
using System.Threading;

public static class Win {
    [StructLayout(LayoutKind.Sequential)] public struct Rect { public int Left, Top, Right, Bottom; }
    [StructLayout(LayoutKind.Sequential)] public struct Point { public int X, Y; }
    [DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
    [DllImport("user32.dll")] public static extern bool GetWindowRect(IntPtr hwnd, out Rect rect);
    [DllImport("user32.dll")] public static extern bool IsIconic(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool ShowWindow(IntPtr hwnd, int command);
    [DllImport("user32.dll")] static extern bool SetForegroundWindow(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool SetWindowPos(IntPtr hwnd, IntPtr after, int x, int y, int w, int h, uint flags);
    [DllImport("user32.dll")] static extern bool GetCursorPos(out Point point);
    [DllImport("user32.dll")] static extern bool SetCursorPos(int x, int y);
    [DllImport("user32.dll")] static extern IntPtr WindowFromPoint(Point point);
    [DllImport("user32.dll")] static extern IntPtr GetAncestor(IntPtr hwnd, uint flags);
    [DllImport("user32.dll")] static extern void mouse_event(uint flags, int x, int y, uint data, UIntPtr extra);

    public static void Raise(IntPtr hwnd) {
        if (IsIconic(hwnd)) ShowWindow(hwnd, 9);
        // Briefly topmost: works even when Windows refuses to hand over focus.
        SetWindowPos(hwnd, new IntPtr(-1), 0, 0, 0, 0, 0x13);
        SetWindowPos(hwnd, new IntPtr(-2), 0, 0, 0, 0, 0x13);
        SetForegroundWindow(hwnd);
    }

    // Clicks only if hwnd is really under the cursor, then puts the cursor back.
    public static bool Click(IntPtr hwnd, int x, int y) {
        Point before, now;
        GetCursorPos(out before);
        SetCursorPos(x, y);
        Thread.Sleep(80);
        GetCursorPos(out now);
        bool ok = now.X == x && now.Y == y && GetAncestor(WindowFromPoint(now), 2) == hwnd;
        if (ok) {
            mouse_event(0x0002, 0, 0, 0, UIntPtr.Zero);
            Thread.Sleep(50);
            mouse_event(0x0004, 0, 0, 0, UIntPtr.Zero);
            Thread.Sleep(50);
        }
        SetCursorPos(before.X, before.Y);
        return ok;
    }
}
'@
[void][Win]::SetProcessDPIAware()

# Log lines from the current launcher session. The log rolls over at midnight, so read two files.
function Get-SessionLog {
    $dir = Join-Path $env:LOCALAPPDATA 'Battlestate Games\BsgLauncher\Logs'
    $text = ''
    foreach ($file in Get-ChildItem $dir -Filter 'BSG_Launcher_*.log' -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -Last 2) {
        $stream = [IO.File]::Open($file.FullName, 'Open', 'Read', 'ReadWrite, Delete')
        try { $text += (New-Object IO.StreamReader $stream).ReadToEnd() } finally { $stream.Dispose() }
    }
    $start = $text.LastIndexOf('[INFO] Game platform:')
    if ($start -ge 0) { $text.Substring($start) } else { $text }
}

function Get-LastMatch($text, $pattern) {
    $found = [regex]::Matches($text, $pattern)
    if ($found.Count) { $found[$found.Count - 1].Groups[1].Value }
}
function Get-GameState { Get-LastMatch (Get-SessionLog) "\] State changed\. $Game\.\w+: \w+ -> (\w+)" }
function Get-UpdateState { Get-LastMatch (Get-SessionLog) "Update state changed\. $Game\.\w+: \w+ -> (\w+)" }
function Get-Count($pattern) { [regex]::Matches((Get-SessionLog), $pattern).Count }

function Wait-Until($seconds, [scriptblock]$condition) {
    $timer = [Diagnostics.Stopwatch]::StartNew()
    while ($timer.Elapsed.TotalSeconds -lt $seconds) {
        $value = & $condition
        if ($value) { return $value }
        Start-Sleep -Milliseconds 200
    }
}

function Get-LauncherWindow {
    foreach ($p in Get-Process BsgLauncher -ErrorAction SilentlyContinue) {
        if ($p.MainWindowHandle -ne [IntPtr]::Zero) { return $p.MainWindowHandle }
    }
}

# Clicks a point until the log shows the expected line. Returns whether it appeared.
function Invoke-LauncherClick($point, $pattern, $attempts) {
    $count = Get-Count $pattern
    for ($i = 0; $i -lt $attempts; $i++) {
        $hwnd = Get-LauncherWindow
        if ($hwnd) {
            [Win]::Raise($hwnd)
            Start-Sleep -Milliseconds 300
            $r = New-Object Win+Rect
            [void][Win]::GetWindowRect($hwnd, [ref]$r)
            $scale = ($r.Right - $r.Left) / $BaseWidth
            $x = [int]($r.Left + $point[0] * $scale)
            $y = [int]($r.Top + $point[1] * $scale)
            if ([Win]::Click($hwnd, $x, $y) -and (Wait-Until 3 { (Get-Count $pattern) -gt $count })) { return $true }
        }
        Start-Sleep -Milliseconds 500
    }
    $false
}

try {
    $launcher = Get-LauncherPath
    if (-not (Get-LauncherWindow)) {
        $sessionStarted = Get-Date
        $wasRunning = [bool](Get-Process BsgLauncher -ErrorAction SilentlyContinue)
        Start-Detached $launcher '' (Split-Path $launcher) 1
        if (-not (Wait-Until 30 { Get-LauncherWindow })) { throw "The launcher window didn't open" }
        # Don't mistake the previous session's log for this one.
        if (-not $wasRunning) {
            [void](Wait-Until 10 {
                $p = Get-Process BsgLauncher -ErrorAction SilentlyContinue | Select-Object -First 1
                $stamp = Get-LastMatch (Get-SessionLog) '(\d{4}\.\d\d\.\d\d \d\d:\d\d:\d\d)\.\d+ [^\r\n]*Loading settings'
                $stamp -and [datetime]::ParseExact($stamp, 'yyyy.MM.dd HH:mm:ss', $null) -ge $sessionStarted.AddSeconds(-2)
            })
        }
    }
    if (-not (Wait-Until 45 { (Get-SessionLog).Contains('MainWindow loaded') })) {
        throw "The launcher isn't ready. You may need to sign in."
    }

    if (-not (Invoke-LauncherClick $TabPoint "SelectGame\(`"$Game`"\)" 4)) {
        throw "Couldn't select $Title in the launcher"
    }

    # Selecting a game can trigger an update check. Let it finish before trusting the state.
    Start-Sleep -Milliseconds 700
    [void](Wait-Until 20 { (Get-GameState) -and (Get-UpdateState) -ne 'CheckingForUpdate' })
    Start-Sleep -Milliseconds 500

    $state = Get-GameState
    if ($state -ne 'ReadyToGame') {
        throw $(switch ($state) {
            'UpdateRequired' { "$Title needs an update. Start it in the launcher." }
            'InstallRequired' { "$Title isn't installed" }
            { $_ -in 'RepairRequired', 'ReinstallRequired' } { "$Title needs a repair. Start it in the launcher." }
            { $_ -in 'PreparingForGame', 'InGame' } { "$Title is already starting" }
            default { "$Title isn't ready to play (launcher state: $state)" }
        })
    }
    if ($NoPlay) { Write-Output "Ready: would press Play for $Title"; exit 0 }

    # One attempt only: a second click could cancel a queue.
    if (-not (Invoke-LauncherClick $PlayPoint 'MainWindow\.StartGame\(\)' 1)) {
        throw "Couldn't press Play for $Title"
    }
    Write-Output "Started $Title"
} catch {
    Write-Output $_.Exception.Message
    if (-not $NoPlay) {
        # Nobody sees a background script's output, so show the reason. Closes itself after 15 seconds.
        [void](New-Object -ComObject WScript.Shell).Popup($_.Exception.Message, 15, $Title, 48)
    }
    exit 1
}
