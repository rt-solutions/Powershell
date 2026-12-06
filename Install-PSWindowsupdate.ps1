if (-not (Get-Module -ListAvailable -Name PSWindowsUpdate)) {
    Write-Host "PSWindowsUpdate is not installed. Installing now...";
    Install-Module -Name PSWindowsUpdate -Scope AllUsers -Force
    # Proceed with installation
} else {
    Write-Host "PSWindowsUpdate is already installed." -BackgroundColor green
}