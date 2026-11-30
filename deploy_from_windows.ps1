<#
.SYNOPSIS
    Deploys Jeep Power Manager scripts from your Windows laptop to your jailbroken iPad 7 over Wi-Fi.
.EXAMPLE
    .\deploy_from_windows.ps1 -IpadIP 192.168.1.45
#>
param(
    [Parameter(Mandatory = $true)]
    [string]$IpadIP,

    [int]$Port = 22,

    [string]$User = "root"
)

$ErrorActionPreference = "Stop"
$LocalDir = Split-Path -Parent $MyInvocation.MyCommand.Path
$RemoteTmp = "/var/jb/var/tmp/jeep-power-install"

Write-Host "=== Deploying Jeep Power Manager to ${User}@${IpadIP}:${Port} ===" -ForegroundColor Cyan
Write-Host "You will be prompted for your iPad root password (the one you set in palera1n/Sileo)." -ForegroundColor Yellow

ssh -p $Port "${User}@${IpadIP}" "mkdir -p $RemoteTmp"
scp -P $Port `
    "$LocalDir\jeep-power" `
    "$LocalDir\jeep_sleep.sh" `
    "$LocalDir\jeep_wake.sh" `
    "$LocalDir\jeep_status.sh" `
    "$LocalDir\install_on_ipad.sh" `
    "${User}@${IpadIP}:${RemoteTmp}/"

ssh -p $Port "${User}@${IpadIP}" "tr -d '\r' < $RemoteTmp/install_on_ipad.sh > $RemoteTmp/run_install.sh && /var/jb/bin/sh $RemoteTmp/run_install.sh && rm -rf $RemoteTmp"

Write-Host ""
Write-Host "Deployment complete! Now follow README.md to create the 2 Apple Shortcuts automations." -ForegroundColor Green
