<#
.SYNOPSIS
    Checks for a Windows feature-update version pin (TargetReleaseVersion). Changes nothing.

.DESCRIPTION
    Reports the current OS version and any feature-update pin in
    HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate, plus whether
    Intune/MDM or Local Group Policy is also setting one.

    Designed to run from N-central as SYSTEM. Output is plain text for the
    task output window. Read-only: makes no changes to the device.

.NOTES
    Exit codes:
      0 = No pin found
      1 = Pin found (task shows as failed in N-central, so pinned devices are easy to spot)
      2 = Script error
#>

# Relaunch in 64-bit PowerShell if started from a 32-bit host (some RMM agents
# run scripts as 32-bit, which redirects registry and System32 paths).
if ([Environment]::Is64BitOperatingSystem -and -not [Environment]::Is64BitProcess) {
    $ps64 = "$env:SystemRoot\Sysnative\WindowsPowerShell\v1.0\powershell.exe"
    & $ps64 -NoProfile -ExecutionPolicy Bypass -File "$PSCommandPath"
    exit $LASTEXITCODE
}

$ErrorActionPreference = 'Stop'

$PolicyPath   = 'HKLM:\SOFTWARE\Policies\Microsoft\Windows\WindowsUpdate'
$IntunePath   = 'HKLM:\SOFTWARE\Microsoft\PolicyManager\current\device\Update'
$LocalGpoFile = "$env:SystemRoot\System32\GroupPolicy\Machine\Registry.pol"
$PinValues    = 'TargetReleaseVersion', 'TargetReleaseVersionInfo', 'ProductVersion'

try {
    # --- OS info ---
    $cv = Get-ItemProperty 'HKLM:\SOFTWARE\Microsoft\Windows NT\CurrentVersion'
    Write-Output "Computer      : $env:COMPUTERNAME"
    Write-Output "Version       : $($cv.DisplayVersion)  (build $($cv.CurrentBuild).$($cv.UBR))"
    Write-Output ""

    # --- Pin ---
    $props = Get-ItemProperty -Path $PolicyPath -ErrorAction SilentlyContinue
    $pin = [ordered]@{}
    foreach ($name in $PinValues) {
        $pin[$name] = if ($props) { $props.$name } else { $null }
    }
    $pinned = $false
    foreach ($name in $PinValues) {
        if ($null -ne $pin[$name] -and "$($pin[$name])" -ne '') { $pinned = $true }
    }

    Write-Output "Pin:"
    Write-Output "  TargetReleaseVersion     : $($pin.TargetReleaseVersion)"
    Write-Output "  ProductVersion           : $($pin.ProductVersion)"
    Write-Output "  TargetReleaseVersionInfo : $($pin.TargetReleaseVersionInfo)"
    Write-Output ""

    # --- Possible sources ---
    $intune = Get-ItemProperty -Path $IntunePath -ErrorAction SilentlyContinue
    $intunePin = [bool]($intune -and ($intune.TargetReleaseVersion -or $intune.ProductVersion))

    $gpoPin = $false
    if (Test-Path $LocalGpoFile) {
        $gpoPin = [bool](Select-String -Path $LocalGpoFile -Pattern 'TargetReleaseVersion' -Encoding Unicode -Quiet)
    }

    Write-Output "Source checks:"
    Write-Output "  Intune/MDM pin present   : $intunePin"
    Write-Output "  Local Group Policy pin   : $gpoPin"
    Write-Output ""

    if ($pinned -or $intunePin) {
        Write-Output "RESULT: PINNED to $($pin.ProductVersion) $($pin.TargetReleaseVersionInfo) (running $($cv.DisplayVersion))."
        exit 1
    }

    Write-Output "RESULT: Not pinned (running $($cv.DisplayVersion))."
    exit 0
}
catch {
    Write-Output "RESULT: ERROR - $($_.Exception.Message)"
    exit 2
}
