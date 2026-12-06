<#
.SYNOPSIS
    Reports and removes the Windows feature-update version pin (TargetReleaseVersion).

.DESCRIPTION
    Checks HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate for
    TargetReleaseVersion / TargetReleaseVersionInfo / ProductVersion, reports
    the current OS version and where the pin may be coming from (Intune,
    local Group Policy), removes the pin if present, verifies, and triggers
    a Windows Update scan.

    Designed to run from N-central as SYSTEM. Output is plain text for the
    task output window.

.PARAMETER ReportOnly
    Check and report only. Do not remove anything.

.NOTES
    Exit codes:
      0 = No pin found, or pin removed successfully (or ReportOnly ran)
      1 = Pin found but removal failed or pin still present afterward
      2 = Script error
#>

param(
    [switch]$ReportOnly
)

# Relaunch in 64-bit PowerShell if started from a 32-bit host (some RMM agents
# run scripts as 32-bit, which redirects registry and System32 paths).
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $ps64 = "$env:SystemRoot\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
    $argList = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', "`"$PSCommandPath`"")
    if ($ReportOnly) { $argList += '-ReportOnly' }
    & $ps64 @argList
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'

$PolicyPath   = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$IntunePath   = 'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update'
$LocalGpoFile = "$env:SystemRoot\System32\GroupPolicy\Machine\Registry.pol"
$PinValues    = 'TargetReleaseVersion', 'TargetReleaseVersionInfo', 'ProductVersion'

function Get-Pin {
    $result = [ordered]@{}
    $props = Get-ItemProperty -Path $PolicyPath -ErrorAction SilentlyContinue
    foreach ($name in $PinValues) {
        $result[$name] = if ($props) { $props.$name } else { $null }
    }
    [pscustomobject]$result
}

function Test-PinPresent($pin) {
    foreach ($name in $PinValues) {
        if ($null -ne $pin.$name -and "$($pin.$name)" -ne '') { return $true }
    }
    return $false
}

try {
    # --- OS info ---
    $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    Write-Output "Computer      : $env:COMPUTERNAME"
    Write-Output "OS            : $($cv.ProductName)"
    Write-Output "Version       : $($cv.DisplayVersion)  (build $($cv.CurrentBuild).$($cv.UBR))"
    Write-Output ""

    # --- Current pin ---
    $before = Get-Pin
    $pinned = Test-PinPresent $before

    Write-Output "Pin before:"
    Write-Output "  TargetReleaseVersion     : $($before.TargetReleaseVersion)"
    Write-Output "  ProductVersion           : $($before.ProductVersion)"
    Write-Output "  TargetReleaseVersionInfo : $($before.TargetReleaseVersionInfo)"
    Write-Output ""

    # --- Possible sources (report only) ---
    $intune = Get-ItemProperty -Path $IntunePath -ErrorAction SilentlyContinue
    $intunePin = $intune -and ($intune.TargetReleaseVersion -or $intune.ProductVersion)
    Write-Output "Source checks:"
    Write-Output "  Intune/MDM pin present   : $([bool]$intunePin)"

    $gpoPin = $false
    if (Test-Path $LocalGpoFile) {
        $gpoPin = [bool](Select-String -Path $LocalGpoFile -Pattern 'TargetReleaseVersion' -Encoding Unicode -Quiet)
    }
    Write-Output "  Local Group Policy pin   : $gpoPin"
    Write-Output ""

    if (-not $pinned) {
        Write-Output "RESULT: No feature-update pin found. Nothing to do."
        exit 0
    }

    if ($ReportOnly) {
        Write-Output "RESULT: Pin found ($($before.ProductVersion) $($before.TargetReleaseVersionInfo)). ReportOnly set, not removed."
        exit 0
    }

    if ($intunePin -or $gpoPin) {
        Write-Output "WARNING: Pin is also set by Intune or local Group Policy. It will likely be rewritten."
        Write-Output "         Fix it at the source as well."
        Write-Output ""
    }

    # --- Remove ---
    foreach ($name in $PinValues) {
        Remove-ItemProperty -Path $PolicyPath -Name $name -ErrorAction SilentlyContinue
    }

    # --- Verify ---
    $after = Get-Pin
    Write-Output "Pin after:"
    Write-Output "  TargetReleaseVersion     : $($after.TargetReleaseVersion)"
    Write-Output "  ProductVersion           : $($after.ProductVersion)"
    Write-Output "  TargetReleaseVersionInfo : $($after.TargetReleaseVersionInfo)"
    Write-Output ""

    if (Test-PinPresent $after) {
        Write-Output "RESULT: FAILED. Pin still present after removal."
        exit 1
    }

    # --- Trigger Windows Update scan ---
    try {
        Start-Process -FilePath "$env:SystemRoot\System32\UsoClient.exe" -ArgumentList 'StartScan' -WindowStyle Hidden
        Write-Output "Windows Update scan triggered."
    } catch {
        Write-Output "Could not trigger Windows Update scan: $($_.Exception.Message)"
    }

    Write-Output "RESULT: Pin removed (was $($before.ProductVersion) $($before.TargetReleaseVersionInfo))."
    exit 0
}
catch {
    Write-Output "RESULT: ERROR - $($_.Exception.Message)"
    exit 2
}
