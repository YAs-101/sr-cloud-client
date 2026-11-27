<#
  Install-SrCloud.ps1 -- install or repair this tool.

  What it does:
    1. copies the runtime files to %LOCALAPPDATA%\SrCloud (unless already there)
    2. builds the multi-size icon from the official favicon
    3. prepares the isolated browser profile with pre-granted permissions
    4. creates desktop + Start Menu shortcuts
    5. sets the high-performance GPU preference

  Idempotent -- run it as often as you like. No admin rights needed.
  Everything it creates is removed by Uninstall-SrCloud.cmd.
#>
param(
    [string]$Target = (Join-Path $env:LOCALAPPDATA 'SrCloud'),
    [switch]$NoShortcuts,
    [switch]$NoKiosk,
    [switch]$NoGpuPreference
)

$ErrorActionPreference = 'Stop'

$Source = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $Source 'SrCloud.Common.ps1')

Write-Host ''
Write-Host '  Cloud Star Rail -> standalone app window' -ForegroundColor Cyan
Write-Host ('  target: ' + $Target)
Write-Host ''

# ---- 1. deploy files -------------------------------------------------------
if ((Resolve-Path -LiteralPath $Source).Path -ne (Resolve-Path -LiteralPath $Target -ErrorAction SilentlyContinue).Path) {
    if (-not (Test-Path -LiteralPath $Target)) { New-Item -ItemType Directory -Path $Target -Force | Out-Null }
    $copy = @(
        'SrCloud.Common.ps1','Launch-SrCloud.ps1','Launch-SrCloud.vbs','Launch-SrCloud-Kiosk.vbs',
        'Install-SrCloud.ps1','Install-SrCloud.cmd','Uninstall-SrCloud.ps1','Uninstall-SrCloud.cmd',
        'README.md','LICENSE','VERSION'
    )
    foreach ($f in $copy) {
        $from = Join-Path $Source $f
        if (Test-Path -LiteralPath $from) { Copy-Item -LiteralPath $from -Destination $Target -Force }
    }
    $assets = Join-Path $Source 'assets'
    if (Test-Path -LiteralPath $assets) {
        if (-not (Test-Path -LiteralPath (Join-Path $Target 'assets'))) { New-Item -ItemType Directory -Path (Join-Path $Target 'assets') -Force | Out-Null }
        Copy-Item -Path (Join-Path $assets '*') -Destination (Join-Path $Target 'assets') -Recurse -Force -ErrorAction SilentlyContinue
    }
    Write-Host '  [1/5] files copied'
} else {
    Write-Host '  [1/5] already running from the install folder'
}

# ---- 2. icon ---------------------------------------------------------------
# Prefer the official favicon (so the icon tracks the live game version); fall
# back to the copy bundled in assets\ when Python/Pillow or the network is not
# available.
$icoPath = Join-Path $Target 'SrCloud.ico'
$iconSource = ''

if (-not (Test-Path -LiteralPath $icoPath)) {
    $python = $null
    foreach ($c in @('python','py','python3')) {
        $cmd = Get-Command $c -ErrorAction SilentlyContinue
        if ($cmd) { $python = $cmd.Source; break }
    }
    if ($python) {
        $py = @'
import io, os, re, sys, urllib.request
from PIL import Image

target = sys.argv[1]
ua = {"User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Safari/537.36"}
try:
    import ssl
    ctx = ssl.create_default_context()
    html = urllib.request.urlopen(urllib.request.Request("https://sr.mihoyo.com/cloud/", headers=ua), timeout=25, context=ctx).read().decode("utf-8", "ignore")
    cands = re.findall(r'<link[^>]+rel="icon"[^>]+href="([^"]+)"', html)
    cands += re.findall(r'<link[^>]+href="([^"]+)"[^>]*rel="icon"', html)
except Exception:
    cands = []
pick = None
for c in cands:
    if "favicon_128" in c:
        pick = c
        break
if not pick and cands:
    pick = cands[0]

raw = None
if pick:
    try:
        raw = urllib.request.urlopen(urllib.request.Request(pick, headers=ua), timeout=25).read()
    except Exception:
        raw = None

if raw:
    im = Image.open(io.BytesIO(raw)).convert("RGBA")
    best = im if im.size[0] >= 256 else im.resize((256, 256), Image.LANCZOS)
    sizes = [16, 24, 32, 48, 64, 128, 256]
    best.save(os.path.join(target, "SrCloud.ico"), format="ICO", sizes=[(s, s) for s in sizes])
    best.save(os.path.join(target, "SrCloud-256.png"), format="PNG")
    print("OK")
else:
    print("NOICON")
'@
        $pyFile = Join-Path $env:TEMP ('srcloud_icon_' + [guid]::NewGuid().ToString('N') + '.py')
        Set-Content -LiteralPath $pyFile -Value $py -Encoding UTF8
        $r = & $python $pyFile $Target 2>&1
        Remove-Item -LiteralPath $pyFile -Force -ErrorAction SilentlyContinue
        if (Test-Path -LiteralPath $icoPath) { $iconSource = 'official favicon' }
    }
}

if (-not $iconSource -and (Test-Path -LiteralPath $icoPath)) {
    $iconSource = 'existing install'
}

if (-not $iconSource) {
    $bundled = Join-Path $Target 'assets\SrCloud.ico'
    if (Test-Path -LiteralPath $bundled) {
        Copy-Item -LiteralPath $bundled -Destination $icoPath -Force
        $iconSource = 'bundled assets\SrCloud.ico'
    }
}

$haveIcon = [bool]$iconSource
if ($haveIcon) {
    Write-Host ('  [2/5] icon ready (' + $iconSource + ')')
} else {
    Write-Host '  [2/5] no icon -- shortcuts will use the default Edge icon' -ForegroundColor Yellow
}

# ---- 3. profile with pre-granted permissions -------------------------------
$profileDir = Join-Path $Target 'EdgeProfile'
$defaultDir = Join-Path $profileDir 'Default'
foreach ($d in @($profileDir, $defaultDir)) {
    if (-not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
}

$prefsFile = Join-Path $defaultDir 'Preferences'
$busy = Get-SrCloudProfileProcesses -ProfileDir $profileDir
if ($busy.Count -gt 0) {
    Write-Host '  [3/5] profile in use -- skipping permission preset (already granted once?)' -ForegroundColor Yellow
} elseif (Test-Path -LiteralPath $prefsFile) {
    Write-Host '  [3/5] profile already prepared'
} else {
    # Chromium timestamps: microseconds since 1601-01-01 UTC.
    $chromeEpoch = [datetime]'1601-01-01T00:00:00Z'
    $ts = [string][long]((([datetime]::UtcNow) - $chromeEpoch).TotalMilliseconds * 1000)
    $origin = 'https://sr.mihoyo.com:443,*'
    $prefs = [ordered]@{
        profile = [ordered]@{
            content_settings = [ordered]@{
                exceptions = [ordered]@{
                    pointer_lock         = @{ $origin = @{ setting = 1; last_modified = $ts } }
                    keyboard_lock        = @{ $origin = @{ setting = 1; last_modified = $ts } }
                    automatic_fullscreen = @{ $origin = @{ setting = 1; last_modified = $ts } }
                    autoplay             = @{ $origin = @{ setting = 1; last_modified = $ts } }
                    sound                = @{ $origin = @{ setting = 1; last_modified = $ts } }
                }
            }
            exit_type = 'Normal'
            exited_cleanly = $true
        }
        browser = [ordered]@{
            has_seen_welcome_page = $true
            check_default_browser = $false
        }
        distribution = [ordered]@{
            skip_first_run_ui              = $true
            import_bookmarks               = $false
            import_history                 = $false
            import_search_engine           = $false
            do_not_create_desktop_shortcut = $true
            do_not_create_quick_launch_shortcut = $true
            do_not_create_taskbar_shortcut = $true
        }
        credentials_enable_service = $false
        session = [ordered]@{ restore_on_startup = 4; startup_urls = @() }
    }
    $json = $prefs | ConvertTo-Json -Depth 12
    [System.IO.File]::WriteAllText($prefsFile, $json, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host '  [3/5] profile prepared (mouse + keyboard lock pre-granted)'
}

# ---- 4. shortcuts ----------------------------------------------------------
if ($NoShortcuts) {
    Write-Host '  [4/5] shortcuts skipped (-NoShortcuts)'
} else {
    $wscript = Join-Path $env:WINDIR 'System32\wscript.exe'
    $desktop  = [Environment]::GetFolderPath('Desktop')
    $programs = [Environment]::GetFolderPath('Programs')
    $sh = New-Object -ComObject WScript.Shell

    function New-AppShortcut {
        param([string]$Path, [string]$ScriptName, [string]$Desc)
        $s = $sh.CreateShortcut($Path)
        $s.TargetPath       = $wscript
        $s.Arguments        = '"' + (Join-Path $Target $ScriptName) + '"'
        $s.WorkingDirectory = $Target
        if ($haveIcon) { $s.IconLocation = "$icoPath,0" }
        $s.Description      = $Desc
        $s.WindowStyle      = 1
        $s.Save()
    }

    New-AppShortcut -Path (Join-Path $desktop  ($SrCloudTitle + '.lnk'))     -ScriptName 'Launch-SrCloud.vbs'      -Desc $SrCloudTitle
    New-AppShortcut -Path (Join-Path $programs ($SrCloudTitle + '.lnk'))     -ScriptName 'Launch-SrCloud.vbs'      -Desc $SrCloudTitle
    if (-not $NoKiosk) {
        New-AppShortcut -Path (Join-Path $desktop  ($SrCloudTitleFull + '.lnk')) -ScriptName 'Launch-SrCloud-Kiosk.vbs' -Desc $SrCloudTitleFull
        New-AppShortcut -Path (Join-Path $programs ($SrCloudTitleFull + '.lnk')) -ScriptName 'Launch-SrCloud-Kiosk.vbs' -Desc $SrCloudTitleFull
    }
    Write-Host '  [4/5] shortcuts created (Desktop + Start Menu)'
}

# ---- 5. GPU preference -----------------------------------------------------
if ($NoGpuPreference) {
    Write-Host '  [5/5] GPU preference skipped (-NoGpuPreference)'
} else {
    $edge = Get-SrCloudEdgePath
    if ($edge) {
        $gpuKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
        if (-not (Test-Path -LiteralPath $gpuKey)) { New-Item -Path $gpuKey -Force | Out-Null }
        Set-ItemProperty -Path $gpuKey -Name $edge -Value 'GpuPreference=2;' -Type String
        Write-Host '  [5/5] Edge pinned to the high-performance GPU'
    } else {
        Write-Host '  [5/5] Edge not found, GPU preference skipped' -ForegroundColor Yellow
    }
}

Write-Host ''
Write-Host '  Done. Launch it from your Desktop or Start Menu:' -ForegroundColor Green
Write-Host ('    ' + $SrCloudTitle)
Write-Host ''
Write-Host '  First run needs one sign-in with your miHoYo account.'
Write-Host '  Uninstall any time: Uninstall-SrCloud.cmd in the install folder.'
Write-Host ''
