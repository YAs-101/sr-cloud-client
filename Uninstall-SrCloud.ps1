<#
  Uninstall-SrCloud.ps1 -- remove everything this tool created.

  -KeepProfile : keep the saved login session and browser profile
  -Force       : no questions, no confirmation prompt
  -NoPause     : never wait for a keypress (used by the .cmd wrapper and tests)
#>
param([switch]$KeepProfile, [switch]$Force, [switch]$NoPause)

$ErrorActionPreference = 'SilentlyContinue'

$Root = Split-Path -Parent $MyInvocation.MyCommand.Path
. (Join-Path $Root 'SrCloud.Common.ps1')

$profileDir = Join-Path $Root 'EdgeProfile'

# Refuse while the app is running: the profile files would be locked.
$busy = Get-SrCloudProfileProcesses -ProfileDir $profileDir
if ($busy.Count -gt 0) {
    if (-not $Force) {
        Write-Host ('Close the app window first ("' + $SrCloudTitle + '") -- ' + $busy.Count + ' process(es) still using it.')
        Write-Host 'Nothing was changed.'
        if (-not $NoPause) { Write-Host 'Press any key to close.'; try { $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { } }
        exit 2
    }
    $busy | ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }
    Start-Sleep -Seconds 2
}

if (-not $KeepProfile -and -not $Force) {
    $ans = Read-Host 'Also delete the saved login session and profile data? [y/N]'
    if ($ans -notmatch '^(y|Y)') { $KeepProfile = $true }
}

# ---- shortcuts -------------------------------------------------------------
$desktop  = [Environment]::GetFolderPath('Desktop')
$programs = [Environment]::GetFolderPath('Programs')
$links = @(
    (Join-Path $desktop  ($SrCloudTitle + '.lnk')),
    (Join-Path $desktop  ($SrCloudTitleFull + '.lnk')),
    (Join-Path $programs ($SrCloudTitle + '.lnk')),
    (Join-Path $programs ($SrCloudTitleFull + '.lnk'))
)
foreach ($l in $links) {
    if (Test-Path -LiteralPath $l) { Remove-Item -LiteralPath $l -Force; Write-Host ('  removed ' + $l) }
}

# ---- GPU preference --------------------------------------------------------
$gpuKey = 'HKCU:\Software\Microsoft\DirectX\UserGpuPreferences'
$edge = Get-SrCloudEdgePath
if ($edge -and (Test-Path -LiteralPath $gpuKey)) {
    if ((Get-ItemProperty -Path $gpuKey -ErrorAction SilentlyContinue).$edge) {
        Remove-ItemProperty -Path $gpuKey -Name $edge -Force
        Write-Host '  removed GPU preference for msedge.exe'
    }
}

# ---- files -----------------------------------------------------------------
if (Test-Path -LiteralPath $profileDir) {
    if ($KeepProfile) {
        Write-Host ('  kept profile: ' + $profileDir)
    } else {
        Remove-Item -LiteralPath $profileDir -Recurse -Force
        Write-Host '  removed profile (login session cleared)'
    }
}

$keep = @('Uninstall-SrCloud.ps1','Uninstall-SrCloud.cmd','README.md','LICENSE','VERSION','SrCloud.Common.ps1')
Get-ChildItem -LiteralPath $Root -Force -ErrorAction SilentlyContinue |
    Where-Object { $keep -notcontains $_.Name } |
    ForEach-Object { Remove-Item -LiteralPath $_.FullName -Recurse -Force -ErrorAction SilentlyContinue }

# A running script cannot delete its own folder; hand that to a detached job.
$self = @"
Start-Sleep -Seconds 2
Remove-Item -LiteralPath '$Root' -Recurse -Force -ErrorAction SilentlyContinue
"@
$tmp = Join-Path $env:TEMP ('srcloud_cleanup_' + [guid]::NewGuid().ToString('N') + '.ps1')
Set-Content -LiteralPath $tmp -Value $self -Encoding UTF8
Start-Process -FilePath 'powershell.exe' -WindowStyle Hidden -ArgumentList @(
    '-NoProfile','-WindowStyle','Hidden','-ExecutionPolicy','Bypass','-File', $tmp
) | Out-Null

Write-Host ''
Write-Host '  Done. The installation folder is removed in the background.'
Write-Host ''
if (-not $NoPause) {
    Write-Host 'Press any key to close.'
    try { $null = $Host.UI.RawUI.ReadKey('NoEcho,IncludeKeyDown') } catch { }
}
