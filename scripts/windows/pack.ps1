<#
.SYNOPSIS
  Run on YOUR OWN laptop: bundles everything the demo needs into portable\ so the folder can go on a USB stick.

.DESCRIPTION
  Puts into portable\ : the Android SDK, your demo phone (with its WhatsApp and Google logins), the AI model,
  the Docker images, a copy of the database, ngrok and your ngrok config. Together with .env this is
  everything needed to run the demo on another PC, INCLUDING YOUR KEYS AND LOGINS. Treat the USB stick like a
  wallet, and run "demo.bat cleanup" on the other PC afterwards.

.PARAMETER Yes      Do not ask for confirmation.
.PARAMETER NoPhone  Leave the demo phone out (WhatsApp must then be set up by hand on the other PC).
.PARAMETER NoImages Leave the Docker images out (the other PC builds them, needs internet).
#>
[CmdletBinding()]
param([switch]$Yes, [switch]$NoPhone, [switch]$NoImages)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'common.ps1')
Update-SessionPath
Set-Location $Root
function Ok($t)   { Write-Host "  OK    $t" -ForegroundColor Green }
function Warn($t) { Write-Host "  WARN  $t" -ForegroundColor Yellow }
function Fail($t) { Write-Host ""; Write-Host "  FAILED  $t" -ForegroundColor Red; exit 1 }

Write-Host ""
Write-Host "Pack the demo into portable\ for a USB stick" -ForegroundColor White
Write-Host "This copies, among other things:" -ForegroundColor Yellow
Write-Host "   - your ngrok authtoken (.env, which also has your Twilio keys, travels with the folder)"
if (-not $NoPhone) { Write-Host "   - your demo phone: its WhatsApp login AND the Google account signed in on it" }
Write-Host "   - a copy of the database"
Write-Host "Anyone who gets the stick can use them. It stops the emulator while copying. Needs about 20 GB." -ForegroundColor Yellow
if (-not $Yes -and (Read-Host 'Type YES to continue') -ne 'YES') { Write-Host 'Cancelled. Nothing was changed.'; exit 1 }

New-Item -ItemType Directory -Force $Portable | Out-Null
Set-Content (Join-Path $Portable 'home.txt') $env:COMPUTERNAME     # cleanup refuses to run on this PC
New-Item -ItemType Directory -Force (Split-Path $HomeMarker) | Out-Null
Set-Content $HomeMarker 'This PC packed the BakeriQ demo. demo.bat cleanup refuses to run here.'

$phone = Get-DemoCustomerPhone
if ($phone) { @{ customerPhone = $phone } | ConvertTo-Json | Set-Content (Join-Path $Root 'demo.local.json') -Encoding UTF8; Ok 'demo customer number saved with the folder' }

# ngrok
$dir = Join-Path $Portable 'ngrok'; New-Item -ItemType Directory -Force $dir | Out-Null
$cfg = Find-NgrokUserConfig
if ($cfg) { Copy-Item $cfg (Join-Path $dir 'ngrok.yml') -Force; Ok 'ngrok config' }
elseif (Test-Path (Join-Path $dir 'ngrok.yml')) { Ok 'ngrok config (already packed)' }
else { Warn 'no ngrok config with the bakeriq-api endpoint found; the other PC will ask for your authtoken' }
$tool = Join-Path $Portable 'tools\ngrok'
if (-not (Test-Path (Join-Path $tool 'ngrok.exe'))) {
    New-Item -ItemType Directory -Force $tool | Out-Null
    try {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        $zip = Join-Path $tool 'ngrok.zip'
        Invoke-WebRequest 'https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-windows-amd64.zip' -OutFile $zip -UseBasicParsing
        Expand-Zip $zip $tool; Remove-Item $zip -Force
    } catch { Warn "could not download ngrok.exe: $($_.Exception.Message)" }
}
if (Test-Path (Join-Path $tool 'ngrok.exe')) { Ok 'ngrok program' }

# database and docker images
$docker = Get-DockerExe
if (-not $docker) { Fail 'Docker is not installed.' }
if (-not (Test-DockerRunning)) { Fail 'Docker is not running. Run demo.bat first, then pack.' }
$ErrorActionPreference = 'Continue'
& $docker compose up -d db *> $null
$user = Get-EnvValue 'POSTGRES_USER'; $dbn = Get-EnvValue 'POSTGRES_DB'
for ($i = 0; $i -lt 30; $i++) { & $docker compose exec -T db pg_isready -U $user *> $null; if ($LASTEXITCODE -eq 0) { break }; Start-Sleep 2 }
$dbdir = Join-Path $Portable 'db'; New-Item -ItemType Directory -Force $dbdir | Out-Null
& $docker compose exec -T db pg_dump -U $user -d $dbn --no-owner -f /tmp/bakeriq.sql
if ($LASTEXITCODE -ne 0) { Fail 'database copy failed' }
& $docker compose cp db:/tmp/bakeriq.sql (Join-Path $dbdir 'bakeriq.sql') *> $null
if (-not (Test-Path (Join-Path $dbdir 'bakeriq.sql'))) { Fail 'database copy failed' }
Ok 'database copy'
if (-not $NoImages) {
    $images = @(& $docker compose config --images | Where-Object { $_ } | Sort-Object -Unique)
    $idir = Join-Path $Portable 'images'; New-Item -ItemType Directory -Force $idir | Out-Null
    Write-Host '  ...saving Docker images (a few minutes)' -ForegroundColor DarkGray
    $saveArgs = @('save', '-o', (Join-Path $idir 'bakeriq-images.tar')) + $images
    & $docker @saveArgs
    if ($LASTEXITCODE -ne 0) { Fail 'docker save failed. Run demo.bat once so all images exist, then pack again.' }
    Ok "Docker images ($($images.Count))"
}
$ErrorActionPreference = 'Stop'

try {
    # AI model
    $model = Get-ModelName
    $files = Get-ModelFiles (Get-ModelsDir) $model
    if (-not $files) { Fail "model $model is not installed here. Run: ollama pull $model" }
    foreach ($rel in $files) {
        $to = Join-Path $Portable "ollama\$rel"; New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
        if (-not (Test-Path $to)) { Copy-Item (Join-Path (Get-ModelsDir) $rel) $to }
    }
    Ok "AI model $model"

    # Android SDK
    if (-not (Test-Sdk)) { Fail 'the Android SDK or system image is not installed here.' }
    Write-Host '  ...copying the Android SDK' -ForegroundColor DarkGray
    Invoke-Robocopy (Get-SdkRoot) (Join-Path $Portable 'sdk') @('/XD', '.temp', '.downloadIntermediates')
    Ok 'Android SDK'

    # demo phone
    if (-not $NoPhone) {
        if (-not (Test-Avd)) { Fail "the demo phone $AvdName does not exist here." }
        $adb = Join-Path (Get-SdkRoot) 'platform-tools\adb.exe'
        if ((& $adb devices) -match '^emulator-\d+\s+device') { & $adb emu kill | Out-Null }
        for ($i = 0; $i -lt 40 -and (Get-Process -Name 'qemu-system-x86_64*' -ErrorAction SilentlyContinue); $i++) { Start-Sleep 2 }
        if (Get-Process -Name 'qemu-system-x86_64*' -ErrorAction SilentlyContinue) { Fail 'an emulator is still running. Close it and pack again.' }
        Write-Host '  ...copying the demo phone' -ForegroundColor DarkGray
        Invoke-Robocopy (Join-Path (Get-AvdHome) "$AvdName.avd") (Join-Path $Portable "avd\$AvdName.avd") @('/MIR', '/XD', 'snapshots', 'tmpAdbCmds', '/XF', '*.lock')
        Ok 'demo phone (WhatsApp login included)'
    }
    if ($NoPhone -and (Get-ChildItem -LiteralPath $Portable -Force | Where-Object Name -EQ 'avd')) {
        Fail 'portable\avd still contains a previous phone bundle. Move it outside the project folder and rerun pack -NoPhone before transferring.'
    }
} catch { Fail $_.Exception.Message }

$total = Get-FolderGB $Portable
Write-Host ""
Ok "portable\ is ready: $total GB"
Write-Host @"

Next:
  1. Copy the WHOLE project folder to a USB stick formatted exFAT or NTFS (FAT32 cannot hold the big files).
  2. On the other PC copy it to the local disk first (for example C:\bakeriq). Do not run it from the stick.
  3. Run 'demo.bat stop' on THIS laptop first: ngrok's free plan allows one tunnel at a time, and the same
     WhatsApp login must not run on two phones at once.
  4. On the other PC double-click demo.bat. Afterwards run 'demo.bat cleanup' there.
"@
exit 0
