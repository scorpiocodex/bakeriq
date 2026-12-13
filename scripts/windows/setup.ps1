<#
.SYNOPSIS
  Checks that this PC has everything the demo needs, and installs or restores what is missing.

.DESCRIPTION
  Restores from the portable\ folder (made with "demo.bat pack") when it can, and downloads only what is
  missing. Asks once before changing anything. Safe to run again after a restart: finished steps are skipped.

  Needs Windows 10/11 x64. Installing Docker Desktop and switching on virtualization needs administrator
  rights and usually a restart. It cannot register WhatsApp on a brand-new phone (that needs a code by SMS).

.PARAMETER CheckOnly  Only report. Exit 0 = nothing missing, 2 = something is missing.
.PARAMETER DryRun     Show what would be done, change nothing.
.PARAMETER Yes        Do not ask for confirmation.
.PARAMETER NoEmulator Skip the Android emulator parts.
.PARAMETER Quiet      With -CheckOnly: print nothing when all is present.
.PARAMETER Simulate   With -DryRun/-CheckOnly: pretend these ids are missing (for testing).
#>
[CmdletBinding()]
param([switch]$CheckOnly, [switch]$DryRun, [switch]$Yes, [switch]$NoEmulator, [switch]$Quiet, [string[]]$Simulate = @())

$ErrorActionPreference = 'Stop'
# Windows PowerShell 5.1 redraws a progress bar for every chunk, which turns a one-minute download into hours
$ProgressPreference = 'SilentlyContinue'
. (Join-Path $PSScriptRoot 'common.ps1')
Update-SessionPath
Set-Location $Root

function Ok($t)   { Write-Host "  OK    $t" -ForegroundColor Green }
function Info($t) { Write-Host "        $t" -ForegroundColor Gray }
function Warn($t) { Write-Host "  WARN  $t" -ForegroundColor Yellow }
function Fail($t) { Write-Host ""; Write-Host "  FAILED  $t" -ForegroundColor Red; exit 1 }

$sim = @(); if ($DryRun -or $CheckOnly) { $sim = @($Simulate | ForEach-Object { $_ -split ',' } | Where-Object { $_ }) }
function Missing($id, [scriptblock]$present) { if ($sim -contains $id) { return $true }; return (-not (& $present)) }

function Test-HypervisorFeature {
    # readable without administrator rights; InstallState 1 = switched on
    $f = Get-CimInstance Win32_OptionalFeature -Filter "Name='HypervisorPlatform'" -ErrorAction SilentlyContinue
    return [bool]($f -and $f.InstallState -eq 1)
}
function Warn-NoAccel {
    Warn 'Windows Hypervisor Platform is on, but the phone still has no hardware acceleration.'
    Info 'Restart if you have not since it was switched on. Otherwise virtualization is off in the BIOS.'
    Info 'You can demo without the phone: demo.bat -NoEmulator (use a real phone).'
}

# ---------------------------------------------------------------- things that cannot be installed
if (-not [Environment]::Is64BitOperatingSystem -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { Fail 'This demo needs 64-bit Intel/AMD Windows.' }
$noEnv = @('.env', 'backend\.env' | Where-Object { Missing 'env' { Test-Path (Join-Path $Root $_) } })
if ($noEnv.Count) {
    Fail "Missing $($noEnv -join ', '). These hold your keys and are not in git: copy the WHOLE project folder from your own laptop (a git clone does not include them)."
}

$model     = Get-ModelName
$packSdk   = Join-Path $Portable 'sdk'
$packAvd   = Join-Path $Portable "avd\$AvdName.avd"
$packModel = Join-Path $Portable 'ollama'
$hasPackSdk   = Test-Path (Join-Path $packSdk 'emulator\emulator.exe')
$hasPackAvd   = Test-Path (Join-Path $packAvd 'config.ini')
$hasPackModel = [bool](Get-ModelFiles $packModel $model)

# ---------------------------------------------------------------- what is missing
$plan = @()
function Plan($id, $text, $admin = $false) { $script:plan += [pscustomobject]@{ Id = $id; Text = $text; Admin = $admin } }

if (Missing 'docker' { [bool](Get-DockerExe) }) { Plan 'docker' 'Docker Desktop (with WSL 2): download about 600 MB with winget, then restart the PC' $true }
if (Missing 'ngrok' { [bool](Get-NgrokExe) })   { Plan 'ngrok' 'ngrok: download from ngrok.com into portable\tools' }
if (Missing 'ngrokcfg' { [bool](Get-NgrokConfig) }) { Plan 'ngrokcfg' 'ngrok config: you will be asked to paste your authtoken' }
if (Missing 'ollama' { [bool](Get-Command ollama -ErrorAction SilentlyContinue) }) { Plan 'ollama' 'Ollama: download with winget (about 1 GB)' }
if (Missing 'model' { [bool](Get-ModelFiles (Get-ModelsDir) $model) }) {
    if ($hasPackModel) { Plan 'model' "AI model $model : copy from portable\ollama" } else { Plan 'model' "AI model $model : download with Ollama (about 2 GB)" }
}
if (-not $NoEmulator) {
    $needAvd = Missing 'avd' { Test-Avd }
    $needSdk = Missing 'sdk' { Test-Sdk }
    # making a brand-new phone also needs the command-line tools
    if ($needAvd -and -not $hasPackAvd -and -not (Test-Path (Join-Path (Get-SdkRoot) 'cmdline-tools\latest\bin\avdmanager.bat'))) { $needSdk = $true }
    if (($needSdk -and -not $hasPackSdk) -or ($needAvd -and -not $hasPackAvd)) {
        if (Missing 'jdk' { [bool](Get-ChildItem "$env:ProgramFiles\Eclipse Adoptium" -Directory -Filter 'jdk-17*' -ErrorAction SilentlyContinue) -or [bool](Get-Command java -ErrorAction SilentlyContinue) }) {
            Plan 'jdk' 'Java 17 (needed by the Android tools): download with winget' $true
        }
    }
    if ($needSdk) { if ($hasPackSdk) { Plan 'sdk' 'Android emulator and system image: copy from portable\sdk' } else { Plan 'sdk' 'Android emulator and system image: download from Google (about 2 GB, accepts the Android SDK licence)' } }
    if ($needAvd) { if ($hasPackAvd) { Plan 'avd' 'Your demo phone (with its WhatsApp login): copy from portable\avd' } else { Plan 'avd' 'A new empty demo phone (WhatsApp must then be installed and registered by hand)' } }
    if (Missing 'hypervisor' { Test-Accel }) {
        if (($sim -notcontains 'hypervisor') -and (Test-HypervisorFeature)) { Warn-NoAccel }
        else { Plan 'hypervisor' 'Windows Hypervisor Platform (so the phone is usable), then restart the PC' $true }
    }
}

if ($plan.Count -eq 0) {
    if (-not $Quiet) { Ok 'everything the demo needs is already on this PC' }
    exit 0
}

Write-Host ""
Write-Host "This PC is missing $($plan.Count) thing(s) the demo needs:" -ForegroundColor Yellow
foreach ($p in $plan) { Write-Host ("   - " + $p.Text + $(if ($p.Admin) { '   [needs administrator]' } else { '' })) }
# rough space each item takes once installed (Docker includes WSL and the demo's images)
$sizeGB = @{ docker = 10; ngrok = 0.1; ngrokcfg = 0; ollama = 5; model = 2; jdk = 0.5; sdk = 6; avd = 8; hypervisor = 0 }
$needGB = 2
foreach ($p in $plan) { $needGB += $sizeGB[$p.Id] }
$needGB = [math]::Ceiling($needGB)
$freeGB = [math]::Round((Get-PSDrive ($env:SystemDrive.TrimEnd(':'))).Free / 1GB, 1)
Info "Space needed on $env:SystemDrive : about $needGB GB. Free now: $freeGB GB."
if ($CheckOnly) { exit 2 }
if ($DryRun) { Info 'Dry run: nothing was changed.'; exit 0 }
if ($freeGB -lt $needGB) { Fail "Not enough free space on $env:SystemDrive. Free up about $([math]::Ceiling($needGB - $freeGB)) GB, or use demo.bat -NoEmulator." }

if (-not $Yes) {
    Write-Host ""
    Write-Host "Setting these up installs software and accepts the vendors' licences (Docker Desktop, Ollama, ngrok, Android SDK)." -ForegroundColor Yellow
    Write-Host "Only do this on a PC where you are allowed to install software." -ForegroundColor Yellow
    if ((Read-Host 'Type YES to continue') -ne 'YES') { Write-Host 'Cancelled. Nothing was changed.'; exit 1 }
}

# ---------------------------------------------------------------- do it
$needRestart = $false
function Has($id) { return [bool]($plan | Where-Object { $_.Id -eq $id }) }
function Install-Winget($id, $extra) {
    if (-not (Get-Command winget -ErrorAction SilentlyContinue)) { Fail "winget is not available on this PC, so '$id' cannot be installed automatically. Install 'App Installer' from the Microsoft Store, or install it by hand." }
    $a = @('install', '-e', '--id', $id, '--accept-package-agreements', '--accept-source-agreements') + $extra
    & winget @a
    if ($LASTEXITCODE -ne 0) { Fail "winget could not install $id (exit $LASTEXITCODE). You may need administrator rights." }
    Update-SessionPath
}
function Run-Elevated($command) {
    try { $p = Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList '-NoProfile', '-Command', $command; return $p.ExitCode }
    catch { Fail 'Administrator rights were refused. This step cannot be done on this PC without them.' }
}

function Enable-Hypervisor {
    # only the phone depends on this, so a refusal is a warning and the rest of the demo carries on
    if (Test-HypervisorFeature) { Warn-NoAccel; return }
    Write-Host "`nSwitching on Windows Hypervisor Platform..." -ForegroundColor Cyan
    $code = 1
    try { $code = (Start-Process powershell -Verb RunAs -Wait -PassThru -ArgumentList '-NoProfile', '-Command', 'Enable-WindowsOptionalFeature -Online -FeatureName HypervisorPlatform,VirtualMachinePlatform -All -NoRestart -ErrorAction Stop').ExitCode } catch { }
    if ($code -ne 0) {
        Warn 'Could not switch it on (administrator rights needed). The phone may be unusably slow or not start.'
        Info 'You can demo without it: demo.bat -NoEmulator (use a real phone).'
        return
    }
    $script:needRestart = $true
}

try {
    Add-Restored 'setup'     # marks this PC as one that setup has changed (used by cleanup)
    if (Has 'docker') {
        Write-Host "`nInstalling WSL 2 and Docker Desktop..." -ForegroundColor Cyan
        if ((Invoke-Quiet { wsl --status }) -ne 0) { Run-Elevated 'wsl --install --no-distribution' | Out-Null }
        Install-Winget 'Docker.DockerDesktop' @('--override', 'install --quiet --accept-license --backend=wsl-2')
        $needRestart = $true
        Ok 'Docker Desktop installed'
    }
    if (Has 'ngrok') {
        Write-Host "`nDownloading ngrok..." -ForegroundColor Cyan
        $dir = Join-Path $Portable 'tools\ngrok'; New-Item -ItemType Directory -Force $dir | Out-Null
        $zip = Join-Path $dir 'ngrok.zip'
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
        Invoke-WebRequest 'https://bin.equinox.io/c/bNyj1mQVY4c/ngrok-v3-stable-windows-amd64.zip' -OutFile $zip -UseBasicParsing
        Expand-Zip $zip $dir; Remove-Item $zip -Force
        Ok 'ngrok downloaded'
    }
    if (Has 'ngrokcfg') {
        Write-Host "`nngrok needs your authtoken (dashboard.ngrok.com > Your Authtoken)." -ForegroundColor Cyan
        $secure = Read-Host 'Paste the authtoken (it stays hidden)' -AsSecureString
        $tok = (New-Object Net.NetworkCredential('', $secure)).Password.Trim()
        $url = Get-EnvValue 'PUBLIC_BASE_URL'
        if ($tok.Length -lt 20 -or -not $url) { Fail 'No authtoken given, or PUBLIC_BASE_URL is empty in .env.' }
        $dir = Join-Path $Portable 'ngrok'; New-Item -ItemType Directory -Force $dir | Out-Null
        Set-Content (Join-Path $dir 'ngrok.yml') -Value @('version: "3"', 'agent:', "    authtoken: $tok", 'endpoints:', '    - name: bakeriq-api', "      url: $url", '      upstream:', '        url: 8000')
        Ok 'ngrok configured'
    }
    if (Has 'ollama') { Write-Host "`nInstalling Ollama..." -ForegroundColor Cyan; Install-Winget 'Ollama.Ollama' @('--silent'); Ok 'Ollama installed' }
    if (Has 'model') {
        if ($hasPackModel) {
            Write-Host "`nCopying the AI model..." -ForegroundColor Cyan
            $dest = Get-ModelsDir
            foreach ($rel in Get-ModelFiles $packModel $model) {
                $to = Join-Path $dest $rel; New-Item -ItemType Directory -Force (Split-Path $to) | Out-Null
                if (-not (Test-Path $to)) { Copy-Item (Join-Path $packModel $rel) $to }
            }
            Add-Restored 'model'
        } else {
            Write-Host "`nDownloading the AI model ($model)..." -ForegroundColor Cyan
            Start-Process ollama -ArgumentList 'serve' -WindowStyle Hidden -ErrorAction SilentlyContinue; Start-Sleep 5
            & ollama pull $model
            if ($LASTEXITCODE -ne 0) { Fail "ollama pull $model failed (check the internet connection)." }
            Add-Restored 'model'
        }
        Ok "model $model ready"
    }
    if (Has 'jdk') { Write-Host "`nInstalling Java 17..." -ForegroundColor Cyan; Install-Winget 'EclipseAdoptium.Temurin.17.JDK' @('--silent'); Ok 'Java installed' }
    if (Has 'sdk') {
        $sdk = Get-SdkRoot
        $sdkIsNew = -not (Test-Path (Join-Path $sdk 'platform-tools\adb.exe'))     # cleanup must never delete an SDK that was already here
        New-Item -ItemType Directory -Force $sdk | Out-Null
        if ($hasPackSdk) {
            Write-Host "`nCopying the Android emulator (a few GB, several minutes)..." -ForegroundColor Cyan
            Invoke-Robocopy $packSdk $sdk @()
        } else {
            Write-Host "`nDownloading the Android tools from Google..." -ForegroundColor Cyan
            $tmp = Join-Path $env:TEMP 'bakeriq-android'; New-Item -ItemType Directory -Force $tmp | Out-Null
            $zip = Join-Path $tmp 'cmdline-tools.zip'
            [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
            Invoke-WebRequest 'https://dl.google.com/android/repository/commandlinetools-win-16111833_latest.zip' -OutFile $zip -UseBasicParsing
            if ((Get-FileHash $zip -Algorithm SHA1).Hash -ne '57D04F2D75EB8E8FFFC5000A987E5DE4B5A63E9D') { Fail 'The Android tools download does not match its published checksum.' }
            $ex = Join-Path $tmp 'x'; if (Test-Path $ex) { Remove-Item $ex -Recurse -Force }
            Expand-Zip $zip $ex
            New-Item -ItemType Directory -Force (Join-Path $sdk 'cmdline-tools') | Out-Null
            if (-not (Test-Path (Join-Path $sdk 'cmdline-tools\latest'))) { Move-Item (Join-Path $ex 'cmdline-tools') (Join-Path $sdk 'cmdline-tools\latest') }
            $jdk = Get-ChildItem "$env:ProgramFiles\Eclipse Adoptium" -Directory -Filter 'jdk-17*' -ErrorAction SilentlyContinue | Select-Object -First 1
            if ($jdk) { $env:JAVA_HOME = $jdk.FullName }
            $sm = Join-Path $sdk 'cmdline-tools\latest\bin\sdkmanager.bat'
            (1..40 | ForEach-Object { 'y' }) | & $sm "--sdk_root=$sdk" --licenses | Out-Null
            # the quotes are part of the argument: newer sdkmanager.bat splits an unquoted name at its semicolons
            & $sm "--sdk_root=$sdk" 'platform-tools' 'emulator' "`"$Image`""
            # it also exits 0 after "Package ... not found", so look for the image itself
            if ($LASTEXITCODE -ne 0 -or -not (Test-Path (Join-Path $sdk "$ImageDir\system.img"))) { Fail 'sdkmanager could not download the emulator.' }
        }
        if ($sdkIsNew) { Add-Restored 'sdk' }
        Ok "Android SDK ready in $sdk"
    }
    if (Has 'avd') {
        if ($hasPackAvd) {
            Write-Host "`nCopying your demo phone (several GB)..." -ForegroundColor Cyan
            $avdHome = Get-AvdHome; $dest = Join-Path $avdHome "$AvdName.avd"
            New-Item -ItemType Directory -Force $dest | Out-Null
            Invoke-Robocopy $packAvd $dest @()
            # these two hold paths from the old PC; the emulator rewrites them
            Remove-Item (Join-Path $dest 'hardware-qemu.ini'), (Join-Path $dest 'emu-launch-params.txt') -Force -ErrorAction SilentlyContinue
            Set-Content (Join-Path $avdHome "$AvdName.ini") -Encoding ASCII -Value @('avd.ini.encoding=UTF-8', "path=$dest", "path.rel=avd\$AvdName.avd", 'target=android-34')
            New-Item -ItemType File -Force (Join-Path $dest 'needs-cold-boot') | Out-Null
            Add-Restored 'avd'
            Ok 'demo phone restored'
        } else {
            Info 'A new phone will be created when the emulator starts.'
            Warn 'On a new phone WhatsApp must be installed and registered by hand: see docs\EMULATOR-DEMO.md.'
        }
    }
    # checked again here: a freshly copied or downloaded emulator could not be asked before
    if (-not $NoEmulator -and ((Has 'hypervisor') -or -not (Test-Accel))) { Enable-Hypervisor }
} catch {
    Fail "$($_.Exception.Message)  (Run demo.bat again to continue where it stopped.)"
}

if ($needRestart) {
    Write-Host ""
    Write-Host "RESTART THIS PC NOW, then double-click demo.bat again. Setup will carry on from here." -ForegroundColor Yellow
    exit 3
}
Write-Host ""
Ok 'setup finished'
exit 0
