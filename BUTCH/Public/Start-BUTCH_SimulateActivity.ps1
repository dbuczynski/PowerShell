function Start-BUTCH_SimulateActivity {
    <#
    .SYNOPSIS
        Simulates user activity to prevent the operating system from sleeping, turning off the display, or locking due to inactivity.

    .DESCRIPTION
        This function keeps the Windows operating system awake and active by:
        1. Requesting continuous system and display execution states via SetThreadExecutionState (ES_CONTINUOUS, ES_SYSTEM_REQUIRED, ES_DISPLAY_REQUIRED).
        2. Monitoring user idle time via the GetLastInputInfo API.
        3. Simulating a subtle mouse movement event via mouse_event whenever the user idle time reaches or exceeds the specified threshold ($MaxIdleSeconds).
        4. Optionally restricting activity simulation to specific days of the week and hours of the day.
        5. Optionally playing a short audio beep (-Beep) each time the idle activity counter is reset.
        6. Optionally locating and refreshing a specific exact URL in Microsoft Edge using the Default profile (-Refresh, -URL, -RefreshEvery).

        The function supports three modes of operation:
        - Foreground (default): Runs in the current console session with an optional live progress bar (-Verbose), restoring the default power state upon termination (e.g., Ctrl+C). If schedule parameters are omitted, it operates continuously (24/7).
        - Background (-Background): Launches a detached hidden background process and immediately releases the console. In background mode, schedule parameters default to SimulateOnDays '1-5' (Monday-Friday) and SimulateOnHours '8-15' (08:00 - 15:59). If an instance is already running in the background, it takes no action.
        - Break (-Break): Finds and terminates all background instances of Start-BUTCH_SimulateActivity (equivalent to running Stop-BUTCH_SimulateActivity).

        When -Refresh is enabled:
        - Every Nth idle activity reset (controlled by -RefreshEvery, default 2), the script inspects Microsoft Edge windows belonging exclusively to the Default profile (ignoring all other profiles).
        - It searches across all tabs (at any position) in Default-profile Edge windows for an exact match to -URL.
        - If found, the matching tab is selected, the Edge window is moved to the primary monitor, maximized, brought to the foreground (on top), and the page is refreshed.
        - If the URL is not open in any Default-profile Edge window, Microsoft Edge is launched with the Default profile on the primary monitor, maximized, brought to the foreground, and navigated to -URL.

    .PARAMETER MaxIdleSeconds
        The maximum duration in seconds that the system is permitted to remain idle before resetting the inactivity timer.
        Default is 60 seconds. Value must be at least 1.

    .PARAMETER SimulateOnDays
        Days of the week to simulate activity where 1=Monday through 7=Sunday.
        Supports single days, ranges, and comma-separated lists (e.g., '1,3-4,7' or '1-5').
        If omitted, inherits SimulateActivityOnDays from Initialize-BUTCH when configured, or defaults to '1-5' in background mode (ignored in foreground if not configured).

    .PARAMETER SimulateOnHours
        Hours of the day (0..23) to simulate activity.
        Supports single hours, ranges, and comma-separated lists (e.g., '8-10,12-16' or '8-16' covering 08:00 to 16:59).
        If omitted, inherits SimulateActivityOnHours from Initialize-BUTCH when configured, or defaults to '8-15' in background mode (ignored in foreground if not configured).

    .PARAMETER Refresh
        Enables periodic refreshing of the exact webpage specified by -URL in Microsoft Edge (Default profile only).
        Requires -URL to be specified.

    .PARAMETER URL
        The exact URL to find and refresh in Microsoft Edge (Default profile) when -Refresh is enabled.
        If the page is not open in any Default-profile Edge window, it is opened on the primary screen using the Default profile.

    .PARAMETER RefreshEvery
        Specifies how many idle activity counter resets must occur between each Microsoft Edge refresh check.
        Default is 2 (checks and refreshes on every second activity reset). Value must be at least 1.

    .PARAMETER Beep
        Generates a short audio beep (800 Hz, 150 ms) on standard activity resets, or a double high-pitched beep (2x 4200 Hz, 150 ms) on resets that trigger a Microsoft Edge page refresh.
        If omitted, defaults to the value configured in Initialize-BUTCH (SimulateActivityBeep).

    .PARAMETER Background
        Runs the activity simulation process in the background as a detached hidden process and returns control to the console.
        If a background instance is already active, the function takes no action.
        If explicitly specified (e.g., -Background or -Background:$false), the SimulateActivityBackground setting from Initialize-BUTCH is ignored; otherwise, the value from Initialize-BUTCH is applied.

    .PARAMETER Break
        Terminates all instances of Start-BUTCH_SimulateActivity currently running in the background.

    .EXAMPLE
        Start-BUTCH_SimulateActivity
        Simulates activity continuously in the foreground using default settings (no schedule restrictions).

    .EXAMPLE
        Start-BUTCH_SimulateActivity -Background
        Starts activity simulation in the background with the default working hours schedule: Monday-Friday (1-5) and 08:00-15:59 (8-15).

    .EXAMPLE
        Start-BUTCH_SimulateActivity -SimulateOnDays 1,3-4,7 -SimulateOnHours 8-10,12-16 -Beep
        Runs in the foreground on specified days and hours, emitting a short beep on every activity reset.

    .EXAMPLE
        Start-BUTCH_SimulateActivity -MaxIdleSeconds 60 -Refresh -URL "https://portal.company.com/dashboard" -RefreshEvery 2 -Beep
        Simulates activity in the foreground, beeps on every idle reset, and refreshes the exact URL in Edge (Default profile) on every second idle reset.

    .EXAMPLE
        Start-BUTCH_SimulateActivity -Refresh -URL "https://portal.company.com/dashboard" -RefreshEvery 3 -Background
        Runs in the background during default working hours, refreshing the specified URL in Edge (Default profile) on every third idle reset.

    .EXAMPLE
        Start-BUTCH_SimulateActivity -Break
        Stops and terminates all background activity simulation instances.

    .INPUTS
        None. This function does not accept pipeline input.

    .OUTPUTS
        None. This function does not produce pipeline output objects.

    .NOTES
        Author: DanielBuczynski@gmail.com
        Release: 2026.12.4 12:40
        Version: 2026.12.4.7
        License: MIT
        This function is a part of the BUTCH PowerShell module.

    .LINK
        Latest version: https://github.com/dbuczynski/PowerShell
    #>
    [CmdletBinding(DefaultParameterSetName = 'Run')]
    param (
        [Parameter(ParameterSetName = 'Run', Position = 0, HelpMessage = "Maximum allowed idle time in seconds before triggering activity to keep the system awake.")]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$MaxIdleSeconds = 60,

        [Parameter(ParameterSetName = 'Run', HelpMessage = "Days of week to simulate activity (1=Monday .. 7=Sunday). Example: '1,3-4,7' or '1-5'. Defaults to 1-5 in background.")]
        [string]$SimulateOnDays,

        [Parameter(ParameterSetName = 'Run', HelpMessage = "Hours of day to simulate activity (0..23). Example: '8-10,12-16' or '8-15'. Defaults to 8-15 in background.")]
        [string]$SimulateOnHours,

        [Parameter(ParameterSetName = 'Run', HelpMessage = "Enable periodic refreshing of a specific exact URL in Microsoft Edge (Default profile).")]
        [switch]$Refresh,

        [Parameter(ParameterSetName = 'Run', HelpMessage = "Exact URL to locate and refresh in Microsoft Edge (Default profile) when -Refresh is specified.")]
        [string]$URL,

        [Parameter(ParameterSetName = 'Run', HelpMessage = "Number of activity resets between each Edge page refresh check. Default is 2 (every second reset).")]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$RefreshEvery = 2,

        [Parameter(ParameterSetName = 'Run', HelpMessage = "Emit a short audio beep each time the idle activity counter is reset.")]
        [switch]$Beep,

        [Parameter(ParameterSetName = 'Run', HelpMessage = "Run the activity simulation process in the background and return control to the console.")]
        [switch]$Background,

        [Parameter(ParameterSetName = 'Break', Mandatory = $true, HelpMessage = "Stop and terminate all background activity simulation instances.")]
        [switch]$Break
    )

    $workerMarker       = 'BUTCH_SIMULATE_ACTIVITY_BACKGROUND_WORKER'
    $legacyWorkerMarker = 'BUTCH_KEEPAWAKE_BACKGROUND_WORKER'
    $pidDir             = Join-Path $env:LOCALAPPDATA 'BUTCH'
    $pidFile            = Join-Path $pidDir 'Start-BUTCH_SimulateActivity.pid'
    $legacyPidFile      = Join-Path $pidDir 'Keep-BUTCH_SystemAwake.pid'
    $workerLauncherFile = Join-Path $pidDir 'Start-BUTCH_SimulateActivity_Worker.ps1'

    function Convert-ScheduleRange {
        param([string]$RangeString, [int]$MinVal, [int]$MaxVal)
        if ([string]::IsNullOrWhiteSpace($RangeString)) { return $null }
        $result = [System.Collections.Generic.HashSet[int]]::new()
        $parts = $RangeString -split ','
        foreach ($part in $parts) {
            $trimmed = $part.Trim()
            if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
            if ($trimmed -match '^(\d+)\s*-\s*(\d+)$') {
                $start = [int]$matches[1]
                $end   = [int]$matches[2]
                if ($start -le $end) {
                    for ($i = $start; $i -le $end; $i++) {
                        if ($i -ge $MinVal -and $i -le $MaxVal) { [void]$result.Add($i) }
                    }
                }
                else {
                    for ($i = $start; $i -ge $end; $i--) {
                        if ($i -ge $MinVal -and $i -le $MaxVal) { [void]$result.Add($i) }
                    }
                }
            }
            elseif ($trimmed -match '^(\d+)$') {
                $val = [int]$matches[1]
                if ($val -ge $MinVal -and $val -le $MaxVal) { [void]$result.Add($val) }
            }
        }
        return @($result)
    }

    function Get-BackgroundInstances {
        $pids = [System.Collections.Generic.HashSet[int]]::new()

        # Check PID files if present
        foreach ($pf in @($pidFile, $legacyPidFile)) {
            if (Test-Path $pf) {
                $rawPid = Get-Content -Path $pf -ErrorAction SilentlyContinue | Where-Object { $_ -match '^\d+$' } | Select-Object -First 1
                if ($rawPid) {
                    $savedPid = [int]$rawPid
                    $proc = Get-Process -Id $savedPid -ErrorAction SilentlyContinue
                    if ($proc -and ($proc.Name -match '^(powershell|pwsh)$')) {
                        [void]$pids.Add($savedPid)
                    }
                }
            }
        }

        # Query CIM for any processes running the background worker marker
        try {
            $cimProcs = Get-CimInstance Win32_Process -Filter "Name = 'pwsh.exe' OR Name = 'powershell.exe'" -Verbose:$false -ErrorAction SilentlyContinue |
                Where-Object {
                    ($_.ProcessId -ne $PID) -and (
                        ($_.CommandLine -like "*$workerMarker*") -or
                        ($_.CommandLine -like "*$legacyWorkerMarker*")
                    )
                }
            foreach ($cp in $cimProcs) {
                [void]$pids.Add([int]$cp.ProcessId)
            }
        }
        catch {}

        # Validate that all collected PIDs are currently alive
        $alivePids = @()
        foreach ($id in $pids) {
            if (Get-Process -Id $id -ErrorAction SilentlyContinue) {
                $alivePids += $id
            }
        }

        return $alivePids
    }

    # Handle -Break: Stop all background instances
    if ($Break) {
        if (Get-Command -Name 'Stop-BUTCH_SimulateActivity' -ErrorAction SilentlyContinue) {
            Stop-BUTCH_SimulateActivity
            return
        }

        $runningPids = Get-BackgroundInstances
        if ($runningPids.Count -gt 0) {
            foreach ($id in $runningPids) {
                Stop-Process -Id $id -Force -ErrorAction SilentlyContinue
            }
            foreach ($pf in @($pidFile, $legacyPidFile, $workerLauncherFile)) {
                if (Test-Path $pf) {
                    Remove-Item -Path $pf -Force -ErrorAction SilentlyContinue
                }
            }
            Write-Host "Terminated background instance(s) of Start-BUTCH_SimulateActivity (PID: $($runningPids -join ', '))."
        }
        else {
            foreach ($pf in @($pidFile, $legacyPidFile, $workerLauncherFile)) {
                if (Test-Path $pf) {
                    Remove-Item -Path $pf -Force -ErrorAction SilentlyContinue
                }
            }
            Write-Host "No background instances of Start-BUTCH_SimulateActivity are currently running."
        }
        return
    }

    # Resolve defaults from Initialize-BUTCH when parameters were not explicitly provided
    $initSimUrl     = Get-Variable -Name 'BUTCH_SimulateActivityURL'            -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $initSimBeep    = Get-Variable -Name 'BUTCH_SimulateActivityBeep'           -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $initSimRefEv   = Get-Variable -Name 'BUTCH_SimulateActivityRefreshEvery'   -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $initSimRefresh = Get-Variable -Name 'BUTCH_SimulateActivityRefresh'        -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $initSimMaxIdle = Get-Variable -Name 'BUTCH_SimulateActivityMaxIdleSeconds' -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $initSimBg      = Get-Variable -Name 'BUTCH_SimulateActivityBackground'     -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $initSimDays    = Get-Variable -Name 'BUTCH_SimulateActivityOnDays'         -Scope Script -ValueOnly -ErrorAction SilentlyContinue
    $initSimHours   = Get-Variable -Name 'BUTCH_SimulateActivityOnHours'        -Scope Script -ValueOnly -ErrorAction SilentlyContinue

    if (-not $PSBoundParameters.ContainsKey('URL') -and -not [string]::IsNullOrWhiteSpace($initSimUrl)) {
        $URL = [string]$initSimUrl
    }
    if (-not $PSBoundParameters.ContainsKey('Beep') -and ($null -ne $initSimBeep)) {
        $Beep = [switch]([bool]$initSimBeep)
    }
    if (-not $PSBoundParameters.ContainsKey('RefreshEvery') -and ($null -ne $initSimRefEv) -and ([int]$initSimRefEv -ge 1)) {
        $RefreshEvery = [int]$initSimRefEv
    }
    if (-not $PSBoundParameters.ContainsKey('Refresh') -and ($null -ne $initSimRefresh)) {
        $Refresh = [switch]([bool]$initSimRefresh)
    }
    if (-not $PSBoundParameters.ContainsKey('MaxIdleSeconds') -and ($null -ne $initSimMaxIdle) -and ([int]$initSimMaxIdle -ge 1)) {
        $MaxIdleSeconds = [int]$initSimMaxIdle
    }
    if (-not $PSBoundParameters.ContainsKey('Background') -and ($null -ne $initSimBg)) {
        $Background = [switch]([bool]$initSimBg)
    }
    if (-not $PSBoundParameters.ContainsKey('SimulateOnDays') -and -not [string]::IsNullOrWhiteSpace($initSimDays)) {
        $SimulateOnDays = [string]$initSimDays
    }
    if (-not $PSBoundParameters.ContainsKey('SimulateOnHours') -and -not [string]::IsNullOrWhiteSpace($initSimHours)) {
        $SimulateOnHours = [string]$initSimHours
    }

    # Validate -Refresh and -URL parameters
    if ($Refresh) {
        if ([string]::IsNullOrWhiteSpace($URL)) {
            throw "Parameter -URL is required when -Refresh is specified (provide -URL or set SimulateActivityURL via Initialize-BUTCH)."
        }
        $URL = $URL.Trim()
        if ($URL -notmatch '^[a-zA-Z][a-zA-Z0-9+\-.]*://') {
            $URL = "https://$URL"
            Write-Verbose "No URI scheme detected in -URL; normalized to '$URL'."
        }
        $parsedUri = $null
        if (-not [System.Uri]::TryCreate($URL, [System.UriKind]::Absolute, [ref]$parsedUri)) {
            throw "Parameter -URL value '$URL' is not a valid absolute URL."
        }
    }
    elseif ($PSBoundParameters.ContainsKey('URL') -and -not [string]::IsNullOrWhiteSpace($URL)) {
        Write-Warning "Parameter -URL was provided without -Refresh. Edge tab refreshing is disabled unless -Refresh is also specified."
    }

    # Shared Edge automation helper (loaded on demand when -Refresh is active)
    $edgeHelperCode = @'
Add-Type -AssemblyName UIAutomationClient, UIAutomationTypes

$edgeSuffix = [guid]::NewGuid().ToString("N")
$edgeWin32ClassName = "ButchEdgeWin32_$edgeSuffix"

Add-Type -TypeDefinition @"
using System;
using System.Collections.Generic;
using System.Diagnostics;
using System.Runtime.InteropServices;
using System.Text;

public class $edgeWin32ClassName {
    public delegate bool EnumWindowsProc(IntPtr hWnd, IntPtr lParam);

    [StructLayout(LayoutKind.Sequential)]
    public struct RECT {
        public int Left;
        public int Top;
        public int Right;
        public int Bottom;
    }

    [StructLayout(LayoutKind.Sequential)]
    public struct POINT {
        public int X;
        public int Y;
    }

    [StructLayout(LayoutKind.Sequential, CharSet = CharSet.Auto)]
    public struct MONITORINFO {
        public int cbSize;
        public RECT rcMonitor;
        public RECT rcWork;
        public uint dwFlags;
    }

    [StructLayout(LayoutKind.Sequential, Pack = 4)]
    public struct PROPERTYKEY {
        public Guid fmtid;
        public uint pid;
    }

    [StructLayout(LayoutKind.Explicit, Size = 24)]
    public struct PROPVARIANT {
        [FieldOffset(0)] public ushort vt;
        [FieldOffset(8)] public IntPtr ptr;
    }

    [ComImport, Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99"), InterfaceType(ComInterfaceType.InterfaceIsIUnknown)]
    public interface IPropertyStore {
        int GetCount(out uint cProps);
        int GetAt(uint iProp, out PROPERTYKEY pkey);
        int GetValue(ref PROPERTYKEY key, out PROPVARIANT pv);
        int SetValue(ref PROPERTYKEY key, ref PROPVARIANT pv);
        int Commit();
    }

    [DllImport("user32.dll")]
    public static extern bool EnumWindows(EnumWindowsProc lpEnumFunc, IntPtr lParam);

    [DllImport("user32.dll")]
    public static extern bool IsWindowVisible(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool IsIconic(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool IsZoomed(IntPtr hWnd);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetClassName(IntPtr hWnd, StringBuilder lpClassName, int nMaxCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowText(IntPtr hWnd, StringBuilder lpString, int nMaxCount);

    [DllImport("user32.dll", CharSet = CharSet.Unicode)]
    public static extern int GetWindowTextLength(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern uint GetWindowThreadProcessId(IntPtr hWnd, out uint lpdwProcessId);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool BringWindowToTop(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool AttachThreadInput(uint idAttach, uint idAttachTo, bool fAttach);

    [DllImport("kernel32.dll")]
    public static extern uint GetCurrentThreadId();

    [DllImport("user32.dll")]
    public static extern bool GetWindowRect(IntPtr hWnd, out RECT lpRect);

    [DllImport("user32.dll")]
    public static extern bool SetWindowPos(IntPtr hWnd, IntPtr hWndInsertAfter, int X, int Y, int cx, int cy, uint uFlags);

    [DllImport("user32.dll")]
    public static extern IntPtr MonitorFromWindow(IntPtr hwnd, uint dwFlags);

    [DllImport("user32.dll")]
    public static extern IntPtr MonitorFromPoint(POINT pt, uint dwFlags);

    [DllImport("user32.dll", CharSet = CharSet.Auto)]
    public static extern bool GetMonitorInfo(IntPtr hMonitor, ref MONITORINFO lpmi);

    [DllImport("user32.dll")]
    public static extern void keybd_event(byte bVk, byte bScan, uint dwFlags, UIntPtr dwExtraInfo);

    [DllImport("shell32.dll")]
    public static extern int SHGetPropertyStoreForWindow(IntPtr hwnd, ref Guid iid, [MarshalAs(UnmanagedType.Interface)] out IPropertyStore propertyStore);

    [DllImport("ole32.dll")]
    public static extern int PropVariantClear(ref PROPVARIANT pvar);

    public const int SW_MAXIMIZE = 3;
    public const int SW_SHOWNOACTIVATE = 4;
    public const int SW_SHOW = 5;
    public const int SW_MINIMIZE = 6;
    public const int SW_RESTORE = 9;
    public const uint SWP_NOZORDER = 0x0004;
    public const uint SWP_SHOWWINDOW = 0x0040;
    public const uint MONITOR_DEFAULTTOPRIMARY = 1;
    public const uint MONITOR_DEFAULTTONEAREST = 2;
    public const byte VK_MENU = 0x12;
    public const byte VK_F5 = 0x74;
    public const uint KEYEVENTF_KEYUP = 0x0002;

    public static List<IntPtr> GetEdgeWindows() {
        var result = new List<IntPtr>();
        var edgePids = new HashSet<uint>();
        try {
            foreach (var p in Process.GetProcessesByName("msedge")) {
                edgePids.Add((uint)p.Id);
            }
        } catch {}

        if (edgePids.Count == 0) return result;

        EnumWindows(delegate(IntPtr hWnd, IntPtr lParam) {
            if (!IsWindowVisible(hWnd)) return true;
            if (GetWindowTextLength(hWnd) <= 0) return true;

            uint pid;
            GetWindowThreadProcessId(hWnd, out pid);
            if (!edgePids.Contains(pid)) return true;

            var cls = new StringBuilder(256);
            GetClassName(hWnd, cls, cls.Capacity);
            if (cls.ToString() == "Chrome_WidgetWin_1") {
                result.Add(hWnd);
            }
            return true;
        }, IntPtr.Zero);

        return result;
    }

    public static string GetTitle(IntPtr hWnd) {
        int len = GetWindowTextLength(hWnd);
        if (len <= 0) return string.Empty;
        var sb = new StringBuilder(len + 1);
        GetWindowText(hWnd, sb, sb.Capacity);
        return sb.ToString();
    }

    public static string GetAppUserModelId(IntPtr hWnd) {
        IPropertyStore store = null;
        PROPVARIANT pv = new PROPVARIANT();
        try {
            Guid iid = new Guid("886D8EEB-8CF2-4446-8D02-CDBA1DBDCF99");
            int hr = SHGetPropertyStoreForWindow(hWnd, ref iid, out store);
            if (hr != 0 || store == null) return string.Empty;

            PROPERTYKEY key = new PROPERTYKEY {
                fmtid = new Guid("9F4C2855-9F79-4B39-A8D0-E1D42DE1D5F3"),
                pid = 5
            };
            hr = store.GetValue(ref key, out pv);
            if (hr == 0 && pv.vt == 31 && pv.ptr != IntPtr.Zero) {
                return Marshal.PtrToStringUni(pv.ptr) ?? string.Empty;
            }
            return string.Empty;
        }
        catch {
            return string.Empty;
        }
        finally {
            try { PropVariantClear(ref pv); } catch {}
            if (store != null) {
                try { Marshal.ReleaseComObject(store); } catch {}
            }
        }
    }

    public static void ForceForeground(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return;

        if (IsIconic(hWnd)) {
            ShowWindow(hWnd, SW_RESTORE);
        }
        else {
            ShowWindow(hWnd, SW_SHOW);
        }

        IntPtr fgWnd = GetForegroundWindow();
        uint currentThread = GetCurrentThreadId();
        uint dummy;
        uint fgThread = (fgWnd != IntPtr.Zero) ? GetWindowThreadProcessId(fgWnd, out dummy) : 0;
        uint targetThread = GetWindowThreadProcessId(hWnd, out dummy);

        bool attachedFg = false;
        bool attachedTarget = false;
        try {
            if (fgThread != 0 && fgThread != currentThread) {
                attachedFg = AttachThreadInput(currentThread, fgThread, true);
            }
            if (targetThread != 0 && targetThread != currentThread) {
                attachedTarget = AttachThreadInput(currentThread, targetThread, true);
            }

            BringWindowToTop(hWnd);
            SetForegroundWindow(hWnd);

            if (GetForegroundWindow() != hWnd) {
                keybd_event(VK_MENU, 0, 0, UIntPtr.Zero);
                keybd_event(VK_MENU, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
                BringWindowToTop(hWnd);
                SetForegroundWindow(hWnd);
            }
        }
        finally {
            if (attachedTarget) AttachThreadInput(currentThread, targetThread, false);
            if (attachedFg) AttachThreadInput(currentThread, fgThread, false);
        }
    }

    public static void MoveToPrimaryScreenAndMaximize(IntPtr hWnd) {
        if (hWnd == IntPtr.Zero) return;

        IntPtr primaryMon = MonitorFromPoint(new POINT { X = 0, Y = 0 }, MONITOR_DEFAULTTOPRIMARY);
        IntPtr currentMon = MonitorFromWindow(hWnd, MONITOR_DEFAULTTONEAREST);

        if (currentMon != primaryMon) {
            MONITORINFO mi = new MONITORINFO();
            mi.cbSize = Marshal.SizeOf(typeof(MONITORINFO));
            if (GetMonitorInfo(primaryMon, ref mi)) {
                if (IsIconic(hWnd) || IsZoomed(hWnd)) {
                    ShowWindow(hWnd, SW_RESTORE);
                }

                int workW = mi.rcWork.Right - mi.rcWork.Left;
                int workH = mi.rcWork.Bottom - mi.rcWork.Top;
                SetWindowPos(hWnd, IntPtr.Zero, mi.rcWork.Left, mi.rcWork.Top, workW, workH, SWP_NOZORDER | SWP_SHOWWINDOW);
                System.Threading.Thread.Sleep(50);
            }
        }

        ShowWindow(hWnd, SW_MAXIMIZE);
    }

    public static void SendF5() {
        keybd_event(VK_F5, 0, 0, UIntPtr.Zero);
        keybd_event(VK_F5, 0, KEYEVENTF_KEYUP, UIntPtr.Zero);
    }
}
"@

$script:EdgeWin32Type = $edgeWin32ClassName -as [type]

function Get-EdgeProfileMetadata {
    $meta = [PSCustomObject]@{
        DefaultNames    = @()
        NonDefaultNames = @()
    }
    $localStatePath = Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\User Data\Local State'
    if (-not (Test-Path $localStatePath)) { return $meta }

    try {
        $json = Get-Content -Path $localStatePath -Raw -Encoding UTF8 -ErrorAction SilentlyContinue | ConvertFrom-Json
        if ($json -and $json.profile -and $json.profile.info_cache) {
            $defNames = [System.Collections.Generic.List[string]]::new()
            $nonDefNames = [System.Collections.Generic.List[string]]::new()
            foreach ($prop in $json.profile.info_cache.PSObject.Properties) {
                $candidates = @($prop.Value.name, $prop.Value.shortcut_name) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique
                if ($prop.Name -eq 'Default') {
                    foreach ($c in $candidates) { $defNames.Add([string]$c) }
                }
                else {
                    foreach ($c in $candidates) { $nonDefNames.Add([string]$c) }
                }
            }
            $meta.DefaultNames    = @($defNames)
            $meta.NonDefaultNames = @($nonDefNames)
        }
    }
    catch {}
    return $meta
}

function Test-IsDefaultProfileEdgeWindow {
    param(
        [IntPtr]$Hwnd,
        [psobject]$ProfileMeta
    )
    $appId = $script:EdgeWin32Type::GetAppUserModelId($Hwnd)
    if (-not [string]::IsNullOrWhiteSpace($appId)) {
        # Chromium/Edge sets:
        # - Default profile: "MSEdge" (or "MSEdge.UserData.Default")
        # - Non-default profiles: "MSEdge.UserData.Profile 1", "MSEdge.UserData.Guest Profile", etc.
        # - Installed PWAs/Apps: "MSEdge._<hash>"
        if ($appId -eq 'MSEdge' -or $appId -eq 'MSEdge.UserData.Default') {
            return $true
        }
        if ($appId -like 'MSEdge.UserData.*' -or $appId -like 'MSEdge._*') {
            return $false
        }
    }

    # Fallback when AppUserModelID is unavailable: check window title against non-default profile names
    $title = $script:EdgeWin32Type::GetTitle($Hwnd)
    if ([string]::IsNullOrWhiteSpace($title)) { return $false }

    if ($ProfileMeta -and $ProfileMeta.NonDefaultNames) {
        foreach ($otherName in $ProfileMeta.NonDefaultNames) {
            if ($title -like "*- $otherName - Microsoft*Edge*") {
                return $false
            }
        }
    }
    return $true
}

function Get-DefaultProfileEdgeWindows {
    $meta = Get-EdgeProfileMetadata
    $allWindows = $script:EdgeWin32Type::GetEdgeWindows()
    $defaultWindows = @()
    foreach ($hwnd in $allWindows) {
        if (Test-IsDefaultProfileEdgeWindow -Hwnd $hwnd -ProfileMeta $meta) {
            $defaultWindows += $hwnd
        }
    }
    return $defaultWindows
}

function Format-CanonicalExactUrl {
    param(
        [string]$RawUrl,
        [string]$FallbackScheme = 'https'
    )
    if ([string]::IsNullOrWhiteSpace($RawUrl)) { return $null }
    $candidate = $RawUrl.Trim()

    # Edge Omnibox often hides "https://" for HTTPS pages; restore scheme when missing
    if ($candidate -notmatch '^[a-zA-Z][a-zA-Z0-9+\-.]*://') {
        $candidate = "${FallbackScheme}://${candidate}"
    }

    $uri = $null
    if (-not [System.Uri]::TryCreate($candidate, [System.UriKind]::Absolute, [ref]$uri)) {
        return $candidate
    }

    $scheme = $uri.Scheme.ToLowerInvariant()
    $hostPart = $uri.Host.ToLowerInvariant()
    $portPart = if ($uri.IsDefaultPort) { '' } else { ":$($uri.Port)" }
    $pathPart = $uri.AbsolutePath
    if ($pathPart -eq '/') { $pathPart = '' }
    $queryPart = $uri.Query
    $fragmentPart = $uri.Fragment

    return "${scheme}://${hostPart}${portPart}${pathPart}${queryPart}${fragmentPart}"
}

function Test-EdgeUrlExactMatch {
    param(
        [string]$OmniboxValue,
        [string]$TargetUrl
    )
    if ([string]::IsNullOrWhiteSpace($OmniboxValue) -or [string]::IsNullOrWhiteSpace($TargetUrl)) {
        return $false
    }

    $targetUri = $null
    $targetScheme = 'https'
    if ([System.Uri]::TryCreate($TargetUrl.Trim(), [System.UriKind]::Absolute, [ref]$targetUri)) {
        $targetScheme = $targetUri.Scheme.ToLowerInvariant()
    }

    $normTarget  = Format-CanonicalExactUrl -RawUrl $TargetUrl -FallbackScheme $targetScheme
    $normOmnibox = Format-CanonicalExactUrl -RawUrl $OmniboxValue -FallbackScheme $targetScheme

    return [string]::Equals($normOmnibox, $normTarget, [System.StringComparison]::Ordinal)
}

function Get-EdgeChromeControls {
    param([System.Windows.Automation.AutomationElement]$WindowElement)

    $tabs = [System.Collections.Generic.List[System.Windows.Automation.AutomationElement]]::new()
    $edits = [System.Collections.Generic.List[System.Windows.Automation.AutomationElement]]::new()
    $refreshBtn = $null

    $walker = [System.Windows.Automation.TreeWalker]::ControlViewWalker
    $queue = [System.Collections.Generic.Queue[object]]::new()
    $queue.Enqueue(@($WindowElement, 0))

    $docType    = [System.Windows.Automation.ControlType]::Document
    $tabType    = [System.Windows.Automation.ControlType]::TabItem
    $editType   = [System.Windows.Automation.ControlType]::Edit
    $buttonType = [System.Windows.Automation.ControlType]::Button

    while ($queue.Count -gt 0) {
        $item = $queue.Dequeue()
        $el = $item[0]
        $depth = $item[1]
        if ($depth -gt 12) { continue }

        try {
            $child = $walker.GetFirstChild($el)
        }
        catch {
            continue
        }

        while ($null -ne $child) {
            try {
                $ct = $child.Current.ControlType
                if ($ct -eq $docType) {
                    # Skip the rendered web page DOM for fast traversal
                }
                else {
                    if ($ct -eq $tabType) {
                        $tabs.Add($child)
                    }
                    elseif ($ct -eq $editType) {
                        $edits.Add($child)
                    }
                    elseif ($ct -eq $buttonType -and $null -eq $refreshBtn) {
                        $btnName = $child.Current.Name
                        if ($btnName -match '^(Refresh|Reload|Odśwież|Aktualisieren|Actualiser|Actualizar|Aggiorna)$') {
                            $refreshBtn = $child
                        }
                    }

                    # Do not descend into TabItem children (close button, icon, text)
                    if ($ct -ne $tabType) {
                        $queue.Enqueue(@($child, ($depth + 1)))
                    }
                }
            }
            catch {}

            try {
                $child = $walker.GetNextSibling($child)
            }
            catch {
                $child = $null
            }
        }
    }

    # Select the best Edit control corresponding to Edge's Address Bar
    $addressBar = $null
    foreach ($ed in $edits) {
        try {
            $edName = $ed.Current.Name
            if ($edName -match '(Address|Pasek adresu|Adress|Barre d''adresse|Barra de direcciones|Barra degli indirizzi)') {
                $addressBar = $ed
                break
            }
        }
        catch {}
    }
    if ($null -eq $addressBar -and $edits.Count -gt 0) {
        foreach ($ed in $edits) {
            try {
                $vp = $null
                if ($ed.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$vp)) {
                    $addressBar = $ed
                    break
                }
            }
            catch {}
        }
    }

    return [PSCustomObject]@{
        Tabs          = @($tabs)
        AddressBar    = $addressBar
        RefreshButton = $refreshBtn
    }
}

function Get-AddressBarUrl {
    param([System.Windows.Automation.AutomationElement]$AddressBar)
    if ($null -eq $AddressBar) { return $null }
    try {
        $vp = $null
        if ($AddressBar.TryGetCurrentPattern([System.Windows.Automation.ValuePattern]::Pattern, [ref]$vp)) {
            return [string]$vp.Current.Value
        }
    }
    catch {}
    return $null
}

function Invoke-EdgePageRefresh {
    param(
        [IntPtr]$Hwnd,
        [System.Windows.Automation.AutomationElement]$RefreshButton
    )
    $script:EdgeWin32Type::MoveToPrimaryScreenAndMaximize($Hwnd)
    $script:EdgeWin32Type::ForceForeground($Hwnd)
    Start-Sleep -Milliseconds 120

    $refreshed = $false
    if ($null -ne $RefreshButton) {
        try {
            $ip = $null
            if ($RefreshButton.TryGetCurrentPattern([System.Windows.Automation.InvokePattern]::Pattern, [ref]$ip)) {
                $ip.Invoke()
                $refreshed = $true
            }
        }
        catch {}
    }

    if (-not $refreshed) {
        $script:EdgeWin32Type::SendF5()
    }
}

function Get-EdgeExecutablePath {
    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:LOCALAPPDATA 'Microsoft\Edge\Application\msedge.exe')
    )
    foreach ($p in $candidates) {
        if ($p -and (Test-Path $p)) { return $p }
    }
    $cmd = Get-Command msedge.exe -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($cmd) { return $cmd.Source }
    return 'msedge.exe'
}

function Invoke-EdgeTabRefresh {
    param([string]$TargetUrl)

    $defaultWindows = @(Get-DefaultProfileEdgeWindows)

    foreach ($hwnd in $defaultWindows) {
        $wasMinimized = $script:EdgeWin32Type::IsIconic($hwnd)
        if ($wasMinimized) {
            [void]$script:EdgeWin32Type::ShowWindow($hwnd, $script:EdgeWin32Type::SW_RESTORE)
            Start-Sleep -Milliseconds 150
        }

        try {
            $winEl = [System.Windows.Automation.AutomationElement]::FromHandle($hwnd)
            if ($null -eq $winEl) {
                if ($wasMinimized) { [void]$script:EdgeWin32Type::ShowWindow($hwnd, $script:EdgeWin32Type::SW_MINIMIZE) }
                continue
            }

            $controls = Get-EdgeChromeControls -WindowElement $winEl
            if ($null -eq $controls.AddressBar) {
                if ($wasMinimized) { [void]$script:EdgeWin32Type::ShowWindow($hwnd, $script:EdgeWin32Type::SW_MINIMIZE) }
                continue
            }

            # Fast path: check currently active tab first
            $currentUrl = Get-AddressBarUrl -AddressBar $controls.AddressBar
            if (Test-EdgeUrlExactMatch -OmniboxValue $currentUrl -TargetUrl $TargetUrl) {
                Invoke-EdgePageRefresh -Hwnd $hwnd -RefreshButton $controls.RefreshButton
                return $true
            }

            # Remember currently selected tab so we can restore it if URL is not in this window
            $originalTab = $null
            foreach ($t in $controls.Tabs) {
                try {
                    $sp = $null
                    if ($t.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$sp)) {
                        if ($sp.Current.IsSelected) {
                            $originalTab = $t
                            break
                        }
                    }
                }
                catch {}
            }

            # Iterate through all other tabs in this Default-profile window
            $found = $false
            foreach ($t in $controls.Tabs) {
                try {
                    $sp = $null
                    if (-not $t.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$sp)) {
                        continue
                    }
                    if ($sp.Current.IsSelected) { continue }

                    $prevUrl = Get-AddressBarUrl -AddressBar $controls.AddressBar
                    $sp.Select()

                    # Wait briefly for Omnibox to update after tab switch
                    $tabUrl = $prevUrl
                    for ($wait = 0; $wait -lt 8; $wait++) {
                        Start-Sleep -Milliseconds 35
                        $tabUrl = Get-AddressBarUrl -AddressBar $controls.AddressBar
                        if ($tabUrl -ne $prevUrl) { break }
                    }

                    if (Test-EdgeUrlExactMatch -OmniboxValue $tabUrl -TargetUrl $TargetUrl) {
                        $found = $true
                        # Re-fetch refresh button in case its state updated for the active tab
                        $refControls = Get-EdgeChromeControls -WindowElement $winEl
                        Invoke-EdgePageRefresh -Hwnd $hwnd -RefreshButton $refControls.RefreshButton
                        return $true
                    }
                }
                catch {}
            }

            if (-not $found) {
                if ($null -ne $originalTab) {
                    try {
                        $spOrig = $null
                        if ($originalTab.TryGetCurrentPattern([System.Windows.Automation.SelectionItemPattern]::Pattern, [ref]$spOrig)) {
                            $spOrig.Select()
                        }
                    }
                    catch {}
                }
                if ($wasMinimized) {
                    [void]$script:EdgeWin32Type::ShowWindow($hwnd, $script:EdgeWin32Type::SW_MINIMIZE)
                }
            }
        }
        catch {
            if ($wasMinimized) {
                [void]$script:EdgeWin32Type::ShowWindow($hwnd, $script:EdgeWin32Type::SW_MINIMIZE)
            }
        }
    }

    # Not found in any Default-profile Edge window -> open in Default profile on the primary screen
    $existingSet = [System.Collections.Generic.HashSet[long]]::new()
    foreach ($h in $defaultWindows) { [void]$existingSet.Add($h.ToInt64()) }

    $edgeExe = Get-EdgeExecutablePath
    Start-Process -FilePath $edgeExe -ArgumentList @('--profile-directory=Default', '--new-window', "`"$TargetUrl`"") | Out-Null

    # Wait up to 6 seconds for the newly created Default-profile window to appear
    $newHwnd = [IntPtr]::Zero
    for ($attempt = 0; $attempt -lt 30; $attempt++) {
        Start-Sleep -Milliseconds 200
        $currentDefaultWindows = @(Get-DefaultProfileEdgeWindows)
        foreach ($h in $currentDefaultWindows) {
            if (-not $existingSet.Contains($h.ToInt64())) {
                $newHwnd = $h
                break
            }
        }
        if ($newHwnd -ne [IntPtr]::Zero) { break }
    }

    if ($newHwnd -ne [IntPtr]::Zero) {
        $script:EdgeWin32Type::MoveToPrimaryScreenAndMaximize($newHwnd)
        $script:EdgeWin32Type::ForceForeground($newHwnd)
    }

    return $false
}
'@

    function Write-StartupVerboseConfig {
        param([string]$Mode)
        $daysLabel  = if ([string]::IsNullOrWhiteSpace($SimulateOnDays))  { 'All (no restriction)' } else { $SimulateOnDays }
        $hoursLabel = if ([string]::IsNullOrWhiteSpace($SimulateOnHours)) { 'All (no restriction)' } else { $SimulateOnHours }
        $urlLabel   = if ([string]::IsNullOrWhiteSpace($URL))             { '(none)' }               else { $URL }

        Write-Verbose "Start-BUTCH_SimulateActivity configuration:"
        Write-Verbose "  Mode            : $Mode"
        Write-Verbose "  MaxIdleSeconds  : $MaxIdleSeconds"
        Write-Verbose "  SimulateOnDays  : $daysLabel"
        Write-Verbose "  SimulateOnHours : $hoursLabel"
        Write-Verbose "  Beep            : $([bool]$Beep)"
        Write-Verbose "  Refresh         : $([bool]$Refresh)"
        if ($Refresh) {
            Write-Verbose "  RefreshEvery    : $RefreshEvery"
            Write-Verbose "  URL             : $urlLabel"
        }
    }

    # Handle -Background: Run in background if not already running
    if ($Background) {
        $runningPids = Get-BackgroundInstances
        if ($runningPids.Count -gt 0) {
            Write-Verbose "Start-BUTCH_SimulateActivity is already running in the background (PID: $($runningPids -join ', '))."
            return
        }

        # Apply background defaults if schedule was not provided
        if ([string]::IsNullOrWhiteSpace($SimulateOnDays)) {
            $SimulateOnDays = '1-5'
        }
        if ([string]::IsNullOrWhiteSpace($SimulateOnHours)) {
            $SimulateOnHours = '8-15'
        }

        Write-StartupVerboseConfig -Mode 'Background'

        if (-not (Test-Path $pidDir)) {
            New-Item -ItemType Directory -Path $pidDir -Force | Out-Null
        }

        $powerShellExe = (Get-Process -Id $PID).Path
        if (-not $powerShellExe -or -not (Test-Path $powerShellExe)) {
            $powerShellExe = (Get-Command pwsh, powershell -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1).Source
        }

        $workerScript = @'
param(
    [int]$MaxIdleSeconds = 60,
    [string]$SimulateOnDays,
    [string]$SimulateOnHours,
    [bool]$EnableRefresh = $false,
    [string]$UrlBase64 = '',
    [int]$RefreshEvery = 2,
    [bool]$EnableBeep = $false,
    [string]$EdgeHelperBase64 = ''
)

function Convert-ScheduleRange {
    param([string]$RangeString, [int]$MinVal, [int]$MaxVal)
    if ([string]::IsNullOrWhiteSpace($RangeString)) { return $null }
    $result = [System.Collections.Generic.HashSet[int]]::new()
    $parts = $RangeString -split ','
    foreach ($part in $parts) {
        $trimmed = $part.Trim()
        if ([string]::IsNullOrWhiteSpace($trimmed)) { continue }
        if ($trimmed -match '^(\d+)\s*-\s*(\d+)$') {
            $start = [int]$matches[1]
            $end   = [int]$matches[2]
            if ($start -le $end) {
                for ($i = $start; $i -le $end; $i++) {
                    if ($i -ge $MinVal -and $i -le $MaxVal) { [void]$result.Add($i) }
                }
            }
            else {
                for ($i = $start; $i -ge $end; $i--) {
                    if ($i -ge $MinVal -and $i -le $MaxVal) { [void]$result.Add($i) }
                }
            }
        }
        elseif ($trimmed -match '^(\d+)$') {
            $val = [int]$matches[1]
            if ($val -ge $MinVal -and $val -le $MaxVal) { [void]$result.Add($val) }
        }
    }
    return @($result)
}

$targetUrl = ''
if ($EnableRefresh -and -not [string]::IsNullOrWhiteSpace($UrlBase64) -and -not [string]::IsNullOrWhiteSpace($EdgeHelperBase64)) {
    $targetUrl = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($UrlBase64))
    $helperCode = [System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String($EdgeHelperBase64))
    . ([scriptblock]::Create($helperCode))
}

$allowedDays  = Convert-ScheduleRange $SimulateOnDays 1 7
$allowedHours = Convert-ScheduleRange $SimulateOnHours 0 23

$suffix = [guid]::NewGuid().ToString("N")
$sleepClassName = "SleepPreventer_$suffix"
$idleClassName = "IdleTime_$suffix"

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class $sleepClassName {
    [DllImport("kernel32.dll")]
    public static extern uint SetThreadExecutionState(uint esFlags);
    [DllImport("user32.dll")]
    public static extern void mouse_event(uint dwFlags, int dx, int dy, uint dwData, int dwExtraInfo);
}
"@

Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public class $idleClassName {
    [StructLayout(LayoutKind.Sequential)]
    public struct LASTINPUTINFO {
        public uint cbSize;
        public uint dwTime;
    }
    [DllImport("user32.dll")]
    public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
    public static uint GetIdleMilliseconds() {
        LASTINPUTINFO lii = new LASTINPUTINFO();
        lii.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
        GetLastInputInfo(ref lii);
        return unchecked((uint)Environment.TickCount) - lii.dwTime;
    }
}
"@

$SleepType = $sleepClassName -as [type]
$IdleType = $idleClassName -as [type]

$ES_CONTINUOUS = [uint32]::Parse("80000000", "HexNumber")
$ES_SYSTEM_REQUIRED = [uint32]::Parse("00000001", "HexNumber")
$ES_DISPLAY_REQUIRED = [uint32]::Parse("00000002", "HexNumber")
$MOUSEEVENTF_MOVE = 0x0001

$resetCount = 0
$isExecutionStateSet = $false

try {
    while ($true) {
        $now = Get-Date
        $currentDay = if ($now.DayOfWeek -eq [System.DayOfWeek]::Sunday) { 7 } else { [int]$now.DayOfWeek }
        $currentHour = $now.Hour

        $isDayAllowed  = ($null -eq $allowedDays)  -or ($allowedDays -contains $currentDay)
        $isHourAllowed = ($null -eq $allowedHours) -or ($allowedHours -contains $currentHour)
        $isActiveWindow = $isDayAllowed -and $isHourAllowed

        if ($isActiveWindow) {
            if (-not $isExecutionStateSet) {
                $SleepType::SetThreadExecutionState($ES_CONTINUOUS -bor $ES_SYSTEM_REQUIRED -bor $ES_DISPLAY_REQUIRED) | Out-Null
                $isExecutionStateSet = $true
            }

            $idleSeconds = [math]::Round($IdleType::GetIdleMilliseconds() / 1000, 1)
            if ($idleSeconds -ge $MaxIdleSeconds) {
                $SleepType::mouse_event($MOUSEEVENTF_MOVE, 0, 0, 0, 0)
                $resetCount++
                $idleSeconds = 0

                $isRefreshReset = $EnableRefresh -and ($resetCount % $RefreshEvery -eq 0)

                if ($EnableBeep) {
                    try {
                        if ($isRefreshReset) {
                            [console]::Beep(4200, 150)
                            Start-Sleep -Milliseconds 100
                            [console]::Beep(4200, 150)
                        }
                        else {
                            [console]::Beep(800, 150)
                        }
                    }
                    catch {}
                }

                if ($isRefreshReset) {
                    try { Invoke-EdgeTabRefresh -TargetUrl $targetUrl | Out-Null } catch {}
                }
            }
            Start-Sleep -Seconds 1
        }
        else {
            if ($isExecutionStateSet) {
                $SleepType::SetThreadExecutionState($ES_CONTINUOUS) | Out-Null
                $isExecutionStateSet = $false
            }
            Start-Sleep -Seconds 5
        }
    }
}
finally {
    $SleepType::SetThreadExecutionState($ES_CONTINUOUS) | Out-Null
}
'@

        $bytes = [System.Text.Encoding]::Unicode.GetBytes($workerScript)
        $base64 = [Convert]::ToBase64String($bytes)

        $refreshBool = if ($Refresh) { '$true' } else { '$false' }
        $beepBool    = if ($Beep)    { '$true' } else { '$false' }
        $urlB64      = if ($Refresh -and -not [string]::IsNullOrWhiteSpace($URL)) {
            [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($URL))
        } else { '' }
        $helperB64   = if ($Refresh) {
            [Convert]::ToBase64String([System.Text.Encoding]::Unicode.GetBytes($edgeHelperCode))
        } else { '' }

        # Store large worker payload in a local file when -Refresh is enabled to stay well under Windows command-line length limits
        if ($Refresh) {
            $launcherContent = @"
# $workerMarker
& ([scriptblock]::Create([System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('$base64')))) ``
    -MaxIdleSeconds $MaxIdleSeconds ``
    -SimulateOnDays '$SimulateOnDays' ``
    -SimulateOnHours '$SimulateOnHours' ``
    -EnableRefresh $refreshBool ``
    -UrlBase64 '$urlB64' ``
    -RefreshEvery $RefreshEvery ``
    -EnableBeep $beepBool ``
    -EdgeHelperBase64 '$helperB64'
"@
            [System.IO.File]::WriteAllText($workerLauncherFile, $launcherContent, (New-Object System.Text.UTF8Encoding($false)))
            $workerCommand = "& ([scriptblock]::Create([System.IO.File]::ReadAllText('$workerLauncherFile', [System.Text.Encoding]::UTF8).TrimStart([char]65279))) # $workerMarker"
        }
        else {
            $workerCommand = "& ([scriptblock]::Create([System.Text.Encoding]::Unicode.GetString([Convert]::FromBase64String('$base64')))) -MaxIdleSeconds $MaxIdleSeconds -SimulateOnDays '$SimulateOnDays' -SimulateOnHours '$SimulateOnHours' -EnableRefresh $refreshBool -UrlBase64 '$urlB64' -RefreshEvery $RefreshEvery -EnableBeep $beepBool -EdgeHelperBase64 '' # $workerMarker"
        }

        $bgProcess = Start-Process -FilePath $powerShellExe -ArgumentList @('-NoProfile', '-WindowStyle', 'Hidden', '-Command', $workerCommand) -PassThru
        if ($bgProcess) {
            Set-Content -Path $pidFile -Value $bgProcess.Id -Force
            Write-Host "Start-BUTCH_SimulateActivity started in the background (PID: $($bgProcess.Id))."
            Write-Host "Schedule: Days [$SimulateOnDays], Hours [$SimulateOnHours]." -ForegroundColor DarkGray
            if ($Refresh) {
                Write-Host "Edge Refresh: Enabled (URL: $URL | Every $RefreshEvery reset(s))." -ForegroundColor DarkGray
            }
            if ($Beep) {
                Write-Host "Beep on reset: Enabled." -ForegroundColor DarkGray
            }
        }
        else {
            Write-Error "Failed to start Start-BUTCH_SimulateActivity in the background."
        }
        return
    }

    # Foreground execution
    $runningPids = Get-BackgroundInstances
    if ($runningPids.Count -gt 0) {
        Write-Warning "A background instance of Start-BUTCH_SimulateActivity is already running (PID: $($runningPids -join ', '))."
    }

    Write-StartupVerboseConfig -Mode 'Foreground'

    if ($Refresh) {
        . ([scriptblock]::Create($edgeHelperCode))
    }

    $allowedDays  = Convert-ScheduleRange $SimulateOnDays 1 7
    $allowedHours = Convert-ScheduleRange $SimulateOnHours 0 23

    $suffix = [guid]::NewGuid().ToString("N")
    $sleepClassName = "SleepPreventer_$suffix"
    $idleClassName = "IdleTime_$suffix"

    Add-Type -TypeDefinition @"
        using System;
        using System.Runtime.InteropServices;
        public class $sleepClassName {
            [DllImport("kernel32.dll")]
            public static extern uint SetThreadExecutionState(uint esFlags);
            
            [DllImport("user32.dll")]
            public static extern void mouse_event(uint dwFlags, int dx, int dy, uint dwData, int dwExtraInfo);
        }
"@

    Add-Type -TypeDefinition @"
        using System;
        using System.Runtime.InteropServices;
        public class $idleClassName {
            [StructLayout(LayoutKind.Sequential)]
            public struct LASTINPUTINFO {
                public uint cbSize;
                public uint dwTime;
            }
            [DllImport("user32.dll")]
            public static extern bool GetLastInputInfo(ref LASTINPUTINFO plii);
            
            public static uint GetIdleMilliseconds() {
                LASTINPUTINFO lii = new LASTINPUTINFO();
                lii.cbSize = (uint)Marshal.SizeOf(typeof(LASTINPUTINFO));
                GetLastInputInfo(ref lii);
                return unchecked((uint)Environment.TickCount) - lii.dwTime;
            }
        }
"@

    $SleepType = $sleepClassName -as [type]
    $IdleType = $idleClassName -as [type]

    $ES_CONTINUOUS = [uint32]::Parse("80000000", "HexNumber")
    $ES_SYSTEM_REQUIRED = [uint32]::Parse("00000001", "HexNumber")
    $ES_DISPLAY_REQUIRED = [uint32]::Parse("00000002", "HexNumber")
    $MOUSEEVENTF_MOVE = 0x0001

    $resetCount = 0
    $refreshCount = 0
    $isVerbose = $PSBoundParameters.ContainsKey('Verbose') -and ($PSBoundParameters['Verbose'] -eq $true)
    $isExecutionStateSet = $false

    try {
        while ($true) {
            $now = Get-Date
            $currentDay = if ($now.DayOfWeek -eq [System.DayOfWeek]::Sunday) { 7 } else { [int]$now.DayOfWeek }
            $currentHour = $now.Hour

            $isDayAllowed  = ($null -eq $allowedDays)  -or ($allowedDays -contains $currentDay)
            $isHourAllowed = ($null -eq $allowedHours) -or ($allowedHours -contains $currentHour)
            $isActiveWindow = $isDayAllowed -and $isHourAllowed

            if ($isActiveWindow) {
                if (-not $isExecutionStateSet) {
                    $SleepType::SetThreadExecutionState($ES_CONTINUOUS -bor $ES_SYSTEM_REQUIRED -bor $ES_DISPLAY_REQUIRED) | Out-Null
                    $isExecutionStateSet = $true
                }

                $idleSeconds = [math]::Round($IdleType::GetIdleMilliseconds() / 1000, 1)

                if ($idleSeconds -ge $MaxIdleSeconds) {
                    $SleepType::mouse_event($MOUSEEVENTF_MOVE, 0, 0, 0, 0)
                    $resetCount++
                    $idleSeconds = 0

                    $isRefreshReset = $Refresh -and ($resetCount % $RefreshEvery -eq 0)

                    if ($Beep) {
                        try {
                            if ($isRefreshReset) {
                                [console]::Beep(4200, 150)
                                Start-Sleep -Milliseconds 100
                                [console]::Beep(4200, 150)
                            }
                            else {
                                [console]::Beep(800, 150)
                            }
                        }
                        catch {}
                    }

                    if ($isRefreshReset) {
                        try {
                            Invoke-EdgeTabRefresh -TargetUrl $URL | Out-Null
                            $refreshCount++
                        }
                        catch {
                            Write-Warning "Failed to refresh Edge URL '$URL': $_"
                        }
                    }
                }

                if ($isVerbose) {
                    $percent = [math]::Min([int](($idleSeconds / $MaxIdleSeconds) * 100), 100)
                    $statusText = "Active Schedule | Idle: $idleSeconds / $MaxIdleSeconds s | Resets: $resetCount"
                    if ($Refresh) {
                        $statusText += " | Refreshes: $refreshCount (every $RefreshEvery)"
                    }
                    Write-Progress -Activity "Simulating user activity" `
                        -Status $statusText `
                        -PercentComplete $percent
                }

                Start-Sleep -Seconds 1
            }
            else {
                if ($isExecutionStateSet) {
                    $SleepType::SetThreadExecutionState($ES_CONTINUOUS) | Out-Null
                    $isExecutionStateSet = $false
                }

                if ($isVerbose) {
                    Write-Progress -Activity "Simulating user activity" `
                        -Status "Paused (Outside schedule: Day $currentDay, Hour $currentHour`:00) | Resets: $resetCount" `
                        -PercentComplete 0
                }

                Start-Sleep -Seconds 5
            }
        }
    }
    finally {
        $SleepType::SetThreadExecutionState($ES_CONTINUOUS) | Out-Null
        if ($isVerbose) {
            Write-Progress -Activity "Simulating user activity" -Completed
        }
    }
}
