<#
  SrCloud.Common.ps1 -- shared helpers, dot-sourced by the other scripts.
  Nothing here writes anywhere; it only reads system state and defines functions.
#>

$script:SrCloudTitle     = [char]0x4E91 + [char]0x00B7 + [char]0x661F + [char]0x7A79 + [char]0x94C1 + [char]0x9053
$script:SrCloudTitleFull = $script:SrCloudTitle + [char]0xFF08 + [char]0x5168 + [char]0x5C4F + [char]0xFF09
$script:SrCloudAppUrl    = 'https://sr.mihoyo.com/cloud/#/'
$script:SrCloudInstallDir = Join-Path $env:LOCALAPPDATA 'SrCloud'

function Get-SrCloudEdgePath {
    $candidates = @(
        (Join-Path ${env:ProgramFiles(x86)} 'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:ProgramFiles        'Microsoft\Edge\Application\msedge.exe'),
        (Join-Path $env:LOCALAPPDATA        'Microsoft\Edge\Application\msedge.exe')
    )
    foreach ($c in $candidates) {
        if ($c -and (Test-Path -LiteralPath $c)) { return $c }
    }
    return $null
}

# Returns the display scale factor (1.0 = 96 DPI). Used to convert physical
# pixels into the CSS pixels that --window-size expects.
function Get-SrCloudDpiScale {
    $scale = 1.0
    try {
        $applied = (Get-ItemProperty 'HKCU:\Control Panel\Desktop\WindowMetrics' -Name AppliedDPI -ErrorAction Stop).AppliedDPI
        if ($applied -gt 0) { $scale = $applied / 96.0 }
    } catch { $scale = 1.0 }
    if ($scale -le 0.5) { $scale = 1.0 }
    return $scale
}

# Physical screen size, ignoring DPI virtualisation.
function Get-SrCloudScreenSize {
    if (-not ('SrCloud.DpiQuery' -as [type])) {
        Add-Type -Namespace SrCloud -Name DpiQuery -MemberDefinition @"
[DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[DllImport("gdi32.dll")] public static extern int GetDeviceCaps(IntPtr hdc, int index);
[DllImport("user32.dll")] public static extern IntPtr GetDC(IntPtr hWnd);
[DllImport("user32.dll")] public static extern int ReleaseDC(IntPtr hWnd, IntPtr hDC);
"@
    }
    [void][SrCloud.DpiQuery]::SetProcessDPIAware()
    $hdc = [SrCloud.DpiQuery]::GetDC([IntPtr]::Zero)
    $w = [SrCloud.DpiQuery]::GetDeviceCaps($hdc, 118)   # DESKTOPHORZRES
    $h = [SrCloud.DpiQuery]::GetDeviceCaps($hdc, 117)   # DESKTOPVERTRES
    [void][SrCloud.DpiQuery]::ReleaseDC([IntPtr]::Zero, $hdc)
    if ($w -le 0 -or $h -le 0) {
        Add-Type -AssemblyName System.Windows.Forms
        $b = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
        $w = $b.Width; $h = $b.Height
    }
    return [pscustomobject]@{ Width = $w; Height = $h }
}

# Is any Edge process currently using a given user-data-dir?
function Get-SrCloudProfileProcesses {
    param([Parameter(Mandatory=$true)][string]$ProfileDir)
    $marker = $ProfileDir.TrimEnd('\')
    return @(Get-CimInstance Win32_Process -Filter "Name='msedge.exe'" -ErrorAction SilentlyContinue |
             Where-Object { $_.CommandLine -and $_.CommandLine.IndexOf($marker, [StringComparison]::OrdinalIgnoreCase) -ge 0 })
}

function Test-SrCloudElevated {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p  = New-Object Security.Principal.WindowsPrincipal($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
