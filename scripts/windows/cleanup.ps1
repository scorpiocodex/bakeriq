<#
.SYNOPSIS
  Run on a BORROWED PC after the demo: removes your keys, logins and data from it.

.DESCRIPTION
  Stops everything, deletes the containers, database and project images, removes the demo phone and AI model
  that setup copied there, and deletes .env, backend\.env, portable\ and the saved number from this folder.
  Installed programs (Docker, Ollama, Java) stay; uninstall them from Windows Settings if wanted.
  It refuses to run on the laptop the bundle was packed on.

.PARAMETER DryRun  Show what would be removed.
.PARAMETER Force   Run even though nothing shows this is a borrowed PC (a hand-copied folder where setup
                   found everything already installed). Never overrides the refusal on your own laptop.
#>
[CmdletBinding()]
param([switch]$DryRun, [switch]$Force)

. (Join-Path $PSScriptRoot 'common.ps1')
Update-SessionPath
Set-Location $Root

$homeFile = Join-Path $Portable 'home.txt'
if ((Test-Path $HomeMarker) -or ((Test-Path $homeFile) -and ((Get-Content $homeFile | Select-Object -First 1).Trim() -eq $env:COMPUTERNAME))) {
    Write-Host "Refusing: this is the laptop the demo was packed on ($env:COMPUTERNAME). Cleanup is only for a borrowed PC." -ForegroundColor Red
    exit 1
}
if (-not $Force -and -not (Test-Path $homeFile) -and -not (Test-Path $Marker)) {
    Write-Host "Refusing: nothing shows this is a borrowed PC (no packed folder, and setup changed nothing here)." -ForegroundColor Red
    Write-Host "If it really is not your own laptop, run: demo.bat cleanup -Force" -ForegroundColor Yellow
    exit 1
}
$restored = @()
if (Test-Path $Marker) { $restored = @((Get-Content -Raw $Marker | ConvertFrom-Json).items) }

Write-Host ""
Write-Host "This will remove from THIS PC ($env:COMPUTERNAME):" -ForegroundColor Yellow
Write-Host "   - the demo containers, their database and the project's Docker images"
if ($restored -contains 'avd')   { Write-Host "   - the demo phone (WhatsApp and Google logins)" }
if ($restored -contains 'model') { Write-Host "   - the AI model copied here" }
if ($restored -contains 'sdk')   { Write-Host "   - the Android SDK copied here ($(Get-SdkRoot))" }
Write-Host "   - .env, backend\.env, demo.local.json and portable\ in $Root"
if ($DryRun) { Write-Host '  Dry run: nothing was changed.'; exit 0 }
if ((Read-Host "Type DELETE $env:COMPUTERNAME to continue") -ne "DELETE $env:COMPUTERNAME") { Write-Host 'Cancelled. Nothing was changed.'; exit 1 }

& (Join-Path $PSScriptRoot 'stop-demo.ps1') | Out-Null
$adb = Join-Path (Get-SdkRoot) 'platform-tools\adb.exe'
if (Test-Path $adb) { & $adb emu kill *> $null; Start-Sleep 5; & $adb kill-server *> $null }
if ($restored -contains 'avd') { Get-Process -Name 'qemu-system-x86_64*' -ErrorAction SilentlyContinue | Stop-Process -Force }

$docker = Get-DockerExe
if ($docker) { & $docker info *> $null; if ($LASTEXITCODE -eq 0) { & $docker compose down -v --rmi local } else { Write-Host '  WARN  Docker is not running: start it and run cleanup again to remove the database.' -ForegroundColor Yellow; exit 1 } }
if ($restored -contains 'avd') {
    Remove-Item (Join-Path (Get-AvdHome) "$AvdName.avd") -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item (Join-Path (Get-AvdHome) "$AvdName.ini") -Force -ErrorAction SilentlyContinue
}
if ($restored -contains 'model' -and (Get-Command ollama -ErrorAction SilentlyContinue)) { & ollama rm (Get-ModelName) *> $null }
if ($restored -contains 'sdk') { Remove-Item (Get-SdkRoot) -Recurse -Force -ErrorAction SilentlyContinue }
foreach ($f in '.env', 'backend\.env', 'demo.local.json') { Remove-Item (Join-Path $Root $f) -Force -ErrorAction SilentlyContinue }
Remove-Item (Join-Path $env:USERPROFILE '.bakeriq-demo.json') -Force -ErrorAction SilentlyContinue
Remove-Item $Portable -Recurse -Force -ErrorAction SilentlyContinue
Remove-Item $Marker -Force -ErrorAction SilentlyContinue

$left = @('.env', 'backend\.env', 'portable', 'demo.local.json' | Where-Object { Test-Path (Join-Path $Root $_) })
if ($left.Count) { Write-Host "  WARN  could not remove: $($left -join ', '). Delete them by hand." -ForegroundColor Yellow; exit 1 }
Write-Host ""
Write-Host "  OK    your keys, logins and data are removed. Now delete this folder, and sign out of anything you opened in the browser." -ForegroundColor Green
exit 0
