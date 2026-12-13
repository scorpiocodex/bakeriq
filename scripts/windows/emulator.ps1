<#
.SYNOPSIS
  Starts (or stops) the Android emulator used for the phone demo.

.DESCRIPTION
  Uses the AVD "BakeriQ_Phone" (Pixel 6, Android 14, Google Play) from the Android SDK on this PC
  (normally %USERPROFILE%\Android\Sdk). Creates the AVD if it does not exist yet, starts it, waits until it
  has booted, and tells you whether WhatsApp is installed. Your WhatsApp login lives inside the
  emulator and survives restarts (the emulator saves its state when you close it).

.PARAMETER Stop
  Shut the running emulator down.

.PARAMETER Wipe
  Start from a factory-fresh phone (this logs WhatsApp out and removes everything in the emulator).

.PARAMETER NoWait
  Do not wait for the boot to finish.

.PARAMETER Name
  AVD name. Default: BakeriQ_Phone.

.PARAMETER NoFit
  Do not resize/move the window to fit the screen (by default the window is fitted into the usable
  area of your main screen and centred, because the phone is taller than most laptop screens).

.PARAMETER Reconnect
  Toggle airplane mode on the phone to force WhatsApp to reconnect. Use it when messages sit on the clock icon.

.PARAMETER ColdBoot
  Boot from scratch instead of the saved snapshot. Use it if the phone's picture freezes or glitches.

.PARAMETER Gpu
  Graphics mode. Default angle_indirect (stable on most laptops). Others: host (fastest, can freeze on some
  drivers), swiftshader_indirect (software, slowest, always works).

.PARAMETER FitOnly
  Only fit the already-running emulator window to the screen, then exit.
#>
[CmdletBinding()]
param(
    [switch]$Stop,
    [switch]$Wipe,
    [switch]$NoWait,
    [string]$Name = 'BakeriQ_Phone',
    [switch]$NoFit,
    [switch]$FitOnly,
    [switch]$ColdBoot,
    [switch]$Reconnect,
    [string]$Gpu = 'angle_indirect'
)

# 'Continue': adb writes to stderr while the phone boots, which Windows PowerShell 5.1 would treat as fatal.
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'common.ps1')
function Ok($t)   { Write-Host "  OK    $t" -ForegroundColor Green }
function Warn($t) { Write-Host "  WARN  $t" -ForegroundColor Yellow }
function Info($t) { Write-Host "        $t" -ForegroundColor Gray }
function Fail($t) { Write-Host ""; Write-Host "  FAILED  $t" -ForegroundColor Red; exit 1 }

# ---- locate the SDK
$Sdk = Get-SdkRoot
if (-not (Test-Path (Join-Path $Sdk 'platform-tools\adb.exe'))) { Fail 'Android SDK not found. Run:  demo.bat setup' }
$env:ANDROID_SDK_ROOT = $Sdk
$adb = Join-Path $Sdk 'platform-tools\adb.exe'
$emu = Join-Path $Sdk 'emulator\emulator.exe'
$avdm = Join-Path $Sdk 'cmdline-tools\latest\bin\avdmanager.bat'
if (-not (Test-Path $emu)) { Fail "Emulator not installed in $Sdk. Run:  demo.bat setup" }
if (-not $env:JAVA_HOME) {
    $jdk = Get-ChildItem 'C:\Program Files\Eclipse Adoptium' -Directory -Filter 'jdk-17*' -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($jdk) { $env:JAVA_HOME = $jdk.FullName }
}


function Set-EmulatorWindowFit {
    # The Pixel 6 window can be taller than a laptop screen. Resize it (the emulator keeps the
    # phone's proportions) to fit the main screen's usable area, and centre it.
    try {
        Add-Type -AssemblyName System.Windows.Forms
        Add-Type -Namespace Win -Name Fit -MemberDefinition @'
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetProcessDPIAware();
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool SetWindowPos(System.IntPtr h, System.IntPtr after, int x, int y, int cx, int cy, uint flags);
[System.Runtime.InteropServices.DllImport("user32.dll")] public static extern bool GetWindowRect(System.IntPtr h, out RECT r);
public struct RECT { public int L, T, R, B; }
'@ -ErrorAction SilentlyContinue
        [Win.Fit]::SetProcessDPIAware() | Out-Null
        $h = [IntPtr]::Zero
        for ($i = 0; $i -lt 20 -and $h -eq [IntPtr]::Zero; $i++) {
            $p = Get-Process -Name 'qemu-system-x86_64*' -ErrorAction SilentlyContinue | Where-Object { $_.MainWindowHandle -ne 0 } | Select-Object -First 1
            if ($p) { $h = $p.MainWindowHandle } else { Start-Sleep -Seconds 1 }
        }
        if ($h -eq [IntPtr]::Zero) { return }
        $r = New-Object Win.Fit+RECT
        [Win.Fit]::GetWindowRect($h, [ref]$r) | Out-Null
        $w0 = $r.R - $r.L; $h0 = $r.B - $r.T
        $wa = [System.Windows.Forms.Screen]::PrimaryScreen.WorkingArea
        $f = ($wa.Height - 40) / $h0
        if ($f -gt 1) { $f = 1 }
        $w = [int]($w0 * $f); $hh = [int]($h0 * $f)
        $x = [int]($wa.X + ($wa.Width - $w) / 2); $y = [int]($wa.Y + 10)
        [Win.Fit]::SetWindowPos($h, [IntPtr]::Zero, $x, $y, $w, $hh, 0x0044) | Out-Null  # NOZORDER | SHOWWINDOW
        Info "window fitted to your screen (${w}x${hh})"
    } catch { }
}

function Get-Device { (& $adb devices) | Where-Object { $_ -match '^emulator-\d+\s+device' } | Select-Object -First 1 }

Write-Host ""
Write-Host "BakeriQ phone emulator" -ForegroundColor White

if ($FitOnly) { Set-EmulatorWindowFit; exit 0 }

function Reset-PhoneNetwork {
    & $adb shell cmd connectivity airplane-mode enable | Out-Null
    Start-Sleep -Seconds 4
    & $adb shell cmd connectivity airplane-mode disable | Out-Null
}

if ($Reconnect) {
    if (-not (Get-Device)) { Fail 'The phone is not running.' }
    Reset-PhoneNetwork
    Ok 'reconnecting: give WhatsApp about 30 seconds'
    exit 0
}

if ($Stop) {
    if (Get-Device) { & $adb emu kill | Out-Null; Ok 'emulator is shutting down' } else { Info 'emulator was not running' }
    exit 0
}

# ---- create the AVD once
$avdList = (& $emu -list-avds) -join ' '
if ($avdList -notmatch [regex]::Escape($Name)) {
    Write-Host "Creating the phone '$Name' (first time only)..." -ForegroundColor Cyan
    $img = 'system-images;android-34;google_apis_playstore;x86_64'
    'no' | & $avdm create avd -n $Name -k $img -d pixel_6 --force | Out-Null
    if ($LASTEXITCODE -ne 0) { Fail 'avdmanager could not create the phone. Is the system image installed?' }
    $cfg = Join-Path (Get-AvdHome) "$Name.avd\config.ini"
    if (Test-Path $cfg) {
        $set = @{ 'hw.ramSize' = '3072'; 'disk.dataPartition.size' = '8G'; 'hw.keyboard' = 'yes'; 'hw.gpu.mode' = 'auto'; 'showDeviceFrame' = 'yes' }
        $text = Get-Content $cfg
        foreach ($k in $set.Keys) {
            if ($text -match "^$([regex]::Escape($k))\s*=") { $text = $text -replace "^$([regex]::Escape($k))\s*=.*", "$k=$($set[$k])" } else { $text += "$k=$($set[$k])" }
        }
        Set-Content $cfg $text
    }
    Ok "phone '$Name' created (3 GB RAM, 8 GB storage)"
}

# ---- start
if (Get-Device) {
    Ok 'emulator is already running'
} else {
    $acc = (& $emu -accel-check 2>&1) -join ' '
    if ($acc -match 'not installed|disabled|not available|cannot|failed' -and $acc -notmatch 'is installed and usable') {
        Warn 'Hardware acceleration may be unavailable, so the phone could be very slow or fail to start.'
        Info 'Turn on "Windows Hypervisor Platform": Windows Features > tick it > restart. See docs/EMULATOR-DEMO.md.'
    }
    $coldMark = Join-Path (Get-AvdHome) "$Name.avd\needs-cold-boot"     # left by setup after copying the phone here
    if (Test-Path $coldMark) { $ColdBoot = $true }
    $emuArgs = @('-avd', $Name, '-no-boot-anim', '-netdelay', 'none', '-netspeed', 'full', '-dns-server', '8.8.8.8', '-gpu', $Gpu)
    if ($ColdBoot) { $emuArgs += '-no-snapshot-load' }
    if ($Wipe) { $emuArgs += '-wipe-data'; Warn 'Wiping the phone: WhatsApp will need to be set up again.' }
    Write-Host "Starting the phone (the window opens; first boot takes a few minutes)..." -ForegroundColor Cyan
    Start-Process -FilePath $emu -ArgumentList $emuArgs -WindowStyle Normal | Out-Null
    if (-not $NoWait) {
        $deadline = (Get-Date).AddMinutes(8)
        $booted = $false
        while ((Get-Date) -lt $deadline) {
            Start-Sleep -Seconds 5
            if (Get-Device) {
                $b = (& $adb shell getprop sys.boot_completed 2>$null)
                if ($b -and $b.Trim() -eq '1') { $booted = $true; break }
            }
            Write-Host '  ...booting' -ForegroundColor DarkGray
        }
        if (-not $booted) { Fail 'The phone did not finish booting in 8 minutes. Open the emulator window to see why.' }
        Ok 'phone is booted'
        Remove-Item $coldMark -Force -ErrorAction SilentlyContinue
        # A phone resumed from its saved state keeps dead connections, and WhatsApp can take minutes to notice
        # (messages sit on a clock icon). Dropping the network briefly makes it reconnect now.
        Reset-PhoneNetwork
        Ok 'phone network refreshed'
    }
    if (-not $NoFit) { Set-EmulatorWindowFit }
}

# ---- status
if (Get-Device) {
    $wa = (& $adb shell pm list packages com.whatsapp 2>$null) -join ''
    if ($wa -match 'com.whatsapp') { Ok 'WhatsApp is installed' } else { Warn 'WhatsApp is not installed yet. One-time setup: see docs/EMULATOR-DEMO.md.' }
    & $adb shell input keyevent KEYCODE_WAKEUP 2>$null | Out-Null
}
exit 0
