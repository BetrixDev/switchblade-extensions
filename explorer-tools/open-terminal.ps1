# Opens Windows Terminal in the folder shown by the frontmost File Explorer window.
$ErrorActionPreference = 'Stop'

Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;

[ComImport, Guid("6D5140C1-7436-11CE-8034-00AA006009FA"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IServiceProvider {
    void QueryService(ref Guid service, ref Guid iid, [MarshalAs(UnmanagedType.IUnknown)] out object result);
}

[ComImport, Guid("000214E2-0000-0000-C000-000000000046"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
interface IShellBrowser {
    void GetWindow(out IntPtr hwnd);
}

public static class Explorer {
    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    static extern IntPtr FindWindowEx(IntPtr parent, IntPtr after, string className, IntPtr title);
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr hwnd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr hwnd);

    // FindWindowEx walks windows front to back, so the first match is the one last used.
    public static IntPtr FrontWindow() {
        IntPtr hwnd = IntPtr.Zero;
        while ((hwnd = FindWindowEx(IntPtr.Zero, hwnd, "CabinetWClass", IntPtr.Zero)) != IntPtr.Zero)
            if (IsWindowVisible(hwnd) && !IsIconic(hwnd)) return hwnd;
        return IntPtr.Zero;
    }

    // The active tab is the frontmost ShellTabWindowClass child.
    public static IntPtr ActiveTab(IntPtr window) {
        return FindWindowEx(window, IntPtr.Zero, "ShellTabWindowClass", IntPtr.Zero);
    }

    public static IntPtr TabOf(object shellWindow) {
        Guid service = new Guid("4C96BE40-915C-11CF-99D3-00AA004AE837"); // SID_STopLevelBrowser
        Guid iid = typeof(IShellBrowser).GUID;
        object browser;
        ((IServiceProvider)shellWindow).QueryService(ref service, ref iid, out browser);
        IntPtr hwnd;
        ((IShellBrowser)browser).GetWindow(out hwnd);
        return hwnd;
    }
}
'@

try {
    $front = [Explorer]::FrontWindow()
    if ($front -eq [IntPtr]::Zero) { throw 'No File Explorer window is open' }
    $activeTab = [Explorer]::ActiveTab($front)

    # Every tab is listed separately, and tabs in one window share its HWND.
    $tab = $null
    foreach ($w in (New-Object -ComObject Shell.Application).Windows()) {
        if ($w.HWND -ne $front.ToInt64()) { continue }
        if ($activeTab -eq [IntPtr]::Zero -or [Explorer]::TabOf($w) -eq $activeTab) { $tab = $w; break }
    }
    if (-not $tab) { throw 'Could not read the File Explorer folder' }

    $path = $tab.Document.Folder.Self.Path
    if (-not (Test-Path -LiteralPath $path -PathType Container)) {
        throw "$($tab.LocationName) isn't a regular folder"
    }

    # Launch through Explorer's own process: Switchblade kills this script's children when it exits.
    # Passing the folder as the working directory avoids quoting problems in the path.
    $tab.Document.Application.ShellExecute('wt.exe', '-d .', $path, 'open', 1)
    Write-Output "Opened terminal in $path"
} catch {
    Write-Output $_.Exception.Message
    exit 1
}
