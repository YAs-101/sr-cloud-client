<#
  Launch-SrCloud.ps1 -- opens 云·星穹铁道 as a standalone app window.

  Called by Launch-SrCloud.vbs so no console window flashes.
  If an instance is already running, brings that window to the front instead
  of opening a second one.

  -Kiosk : true fullscreen kiosk mode (exit with Alt+F4)
#>
param([switch]$Kiosk)

$ErrorActionPreference = 'Stop'

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $Root 'SrCloud.Common.ps1')

$ProfileDir = Join-Path $Root 'EdgeProfile'
$Edge = Get-SrCloudEdgePath

if (-not $Edge) {
    Add-Type -AssemblyName System.Windows.Forms
    [void][System.Windows.Forms.MessageBox]::Show(
        "Microsoft Edge was not found.`n`nThis tool reuses the Edge engine already on your PC;`ninstall Edge (or WebView2 runtime) and try again.",
        $SrCloudTitle, 0, 16)
    exit 1
}

foreach ($d in @($ProfileDir, (Join-Path $ProfileDir 'Default'))) {
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

if (-not ('SrCloud.Win' -as [type])) {
    Add-Type -Namespace SrCloud -Name Win -MemberDefinition @"
[DllImport("user32.dll")] public static extern bool EnumWindows(EnumWindowsProc cb, IntPtr p);
public delegate bool EnumWindowsProc(IntPtr h, IntPtr p);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetWindowTextW(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll", CharSet=CharSet.Unicode)] public static extern int GetClassNameW(IntPtr h, System.Text.StringBuilder s, int n);
[DllImport("user32.dll")] public static extern bool IsWindowVisible(IntPtr h);
[DllImport("user32.dll")] public static extern bool ShowWindow(IntPtr h, int c);
[DllImport("user32.dll")] public static extern bool SetForegroundWindow(IntPtr h);
[DllImport("user32.dll")] public static extern bool IsIconic(IntPtr h);
[DllImport("user32.dll")] public static extern IntPtr GetForegroundWindow();
[DllImport("user32.dll")] public static extern uint GetWindowThreadProcessId(IntPtr h, out uint pid);
[DllImport("user32.dll")] public static extern bool AttachThreadInput(uint a, uint b, bool f);
"@
}

# A window counts as "our app" only when its title matches AND it was opened in
# app mode from this install's profile. Title alone is not enough -- a normal
# browser tab showing the same page carries the same title.
function Test-IsOurProcess {
    param([uint32]$ProcessId, [string]$ProfileDir)
    $proc = Get-CimInstance Win32_Process -Filter ("ProcessId=" + $ProcessId) -ErrorAction SilentlyContinue
    if (-not $proc -or -not $proc.CommandLine) { return $false }
    $cmd = $proc.CommandLine
    if ($ProfileDir -and $cmd.IndexOf($ProfileDir, [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    if ($cmd.IndexOf('--app=https://sr.mihoyo.com', [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    if ($cmd.IndexOf('--kiosk', [StringComparison]::OrdinalIgnoreCase) -ge 0) { return $true }
    return $false
}

function Find-AppWindow {
    param([string]$Needle, [string]$ProfileDir)
    $script:foundWindow = [IntPtr]::Zero
    $cb = [SrCloud.Win+EnumWindowsProc]{
        param($h, $p)
        if (-not [SrCloud.Win]::IsWindowVisible($h)) { return $true }

        $cls = New-Object System.Text.StringBuilder 256
        [void][SrCloud.Win]::GetClassNameW($h, $cls, 256)
        if ($cls.ToString() -ne 'Chrome_WidgetWin_1') { return $true }   # skip non-browser windows

        $sb = New-Object System.Text.StringBuilder 512
        [void][SrCloud.Win]::GetWindowTextW($h, $sb, 512)
        if (-not $sb.ToString().Contains($Needle)) { return $true }

        $procId = [uint32]0
        [void][SrCloud.Win]::GetWindowThreadProcessId($h, [ref]$procId)
        if (Test-IsOurProcess -ProcessId $procId -ProfileDir $ProfileDir) {
            $script:foundWindow = $h
            return $false
        }
        return $true
    }
    [void][SrCloud.Win]::EnumWindows($cb, [IntPtr]::Zero)
    return $script:foundWindow
}

function Focus-Window {
    param([IntPtr]$Handle)
    if ($Handle -eq [IntPtr]::Zero) { return }
    if ([SrCloud.Win]::IsIconic($Handle)) {
        [void][SrCloud.Win]::ShowWindow($Handle, 9)   # SW_RESTORE
    } else {
        [void][SrCloud.Win]::ShowWindow($Handle, 5)   # SW_SHOW
    }
    # SetForegroundWindow alone is often ignored; attach to the foreground
    # thread first so Windows honours the request.
    $fg = [SrCloud.Win]::GetForegroundWindow()
    $pid1 = 0; $pid2 = 0
    $t1 = [SrCloud.Win]::GetWindowThreadProcessId($fg, [ref]$pid1)
    $t2 = [SrCloud.Win]::GetWindowThreadProcessId($Handle, [ref]$pid2)
    $attached = $false
    if ($t1 -ne $t2) { $attached = [SrCloud.Win]::AttachThreadInput($t1, $t2, $true) }
    [void][SrCloud.Win]::SetForegroundWindow($Handle)
    if ($attached) { [void][SrCloud.Win]::AttachThreadInput($t1, $t2, $false) }
}

# ---- one window only -------------------------------------------------------
$existing = Find-AppWindow -Needle $SrCloudTitle -ProfileDir $ProfileDir
if ($existing -ne [IntPtr]::Zero) {
    Focus-Window -Handle $existing
    exit 0
}

# ---- shared switches -------------------------------------------------------
# Every switch below earns its place; see README for the reasoning.
$commonArgs = @(
    "--user-data-dir=$ProfileDir"
    '--profile-directory=Default'
    '--no-first-run'
    '--no-default-browser-check'
    '--no-service-autorun'
    '--disable-sync'
    '--disable-component-update'
    '--disable-extensions'
    '--disable-popup-blocking'
    '--hide-crash-restore-bubble'
    '--autoplay-policy=no-user-gesture-required'
    '--disable-features=CalculateNativeWinOcclusion,SleepingTabs'
    '--disable-backgrounding-occluded-windows'
    '--disable-renderer-backgrounding'
    '--disable-background-timer-throttling'
    '--lang=zh-CN'
)

if ($Kiosk) {
    $argList = @($SrCloudAppUrl, '--kiosk', '--edge-kiosk-type=fullscreen') + $commonArgs
} else {
    # --window-size is multiplied by the display scale factor, so convert the
    # real screen size into CSS pixels first. Without this the window overflows
    # off-screen on any machine running above 100% scaling.
    $screen = Get-SrCloudScreenSize
    $scale  = Get-SrCloudDpiScale
    $cssW = [int][Math]::Floor(($screen.Width  - 24) / $scale)
    $cssH = [int][Math]::Floor(($screen.Height - 80) / $scale)
    $cssX = [int][Math]::Floor(8 / $scale)
    $cssY = [int][Math]::Floor(8 / $scale)
    $argList = @(
        "--app=$SrCloudAppUrl"
        "--window-size=$cssW,$cssH"
        "--window-position=$cssX,$cssY"
    ) + $commonArgs
}

Start-Process -FilePath $Edge -ArgumentList $argList | Out-Null
