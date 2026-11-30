<#
.SYNOPSIS
  One command for the whole BakeriQ demo: Docker, Ollama, ngrok, the phone emulator, and a readiness check.

.DESCRIPTION
  demo.bat                  Start everything, then run the readiness check (default).
  demo.bat stop             Stop the tunnel, the containers and the phone emulator (data is kept).
  demo.bat check            Read-only readiness check. Sends nothing.
  demo.bat customer         Remember the demo CUSTOMER's number (the emulator's WhatsApp): demo.bat customer -Phone +91XXXXXXXXXX
  demo.bat reset            Wipe what BakeriQ holds for the demo customer so onboarding can be replayed (asks for YES).
  demo.bat phone            Change which number receives OWNER alerts (default: your main number from .env).
  demo.bat emulator         Just the phone emulator (start it, or -Stop / -FitOnly / -ColdBoot / -Wipe).
  demo.bat help             This list.

  Options for the default start:
    -NoEmulator   do not start the phone emulator (saves about 3 GB of memory)
    -NoBrowser    do not open browser tabs
    -Rebuild      rebuild the Docker images first
    -ColdBoot     boot the phone from scratch (use if its picture freezes)
    -Endpoint X   ngrok endpoint name (default bakeriq-api)
#>
[CmdletBinding()]
param(
    [Parameter(Position = 0)]
    [ValidateSet('start', 'stop', 'check', 'reset', 'customer', 'phone', 'emulator', 'help')]
    [string]$Command = 'start',
    [string]$Phone,
    [switch]$NoEmulator,
    [switch]$NoBrowser,
    [switch]$Rebuild,
    [switch]$Down,
    [switch]$KeepEmulator,
    [switch]$ColdBoot,
    [switch]$Reconnect,
    [switch]$FitOnly,
    [switch]$Wipe,
    [switch]$Stop,
    [switch]$NoFit,
    [string]$Gpu,
    [string]$Endpoint
)

$here = $PSScriptRoot
function Run($script, $splat) { & (Join-Path $here $script) @splat; return $LASTEXITCODE }

switch ($Command) {
    'help' {
        Write-Host ""
        Write-Host "BakeriQ demo launcher" -ForegroundColor White
        Write-Host "  demo.bat                Start everything (Docker, Ollama, ngrok, phone emulator) and check it"
        Write-Host "  demo.bat stop           Stop the tunnel, containers and phone emulator (data kept)"
        Write-Host "  demo.bat check          Readiness check, sends nothing"
        Write-Host "  demo.bat customer       Save the demo customer's number (the emulator's WhatsApp)"
        Write-Host "  demo.bat reset          Replay onboarding: wipe the demo customer's data (asks for YES)"
        Write-Host "  demo.bat phone          Change which number gets OWNER alerts (default: your main number)"
        Write-Host "  demo.bat emulator       Only the phone emulator (-Stop, -FitOnly, -ColdBoot, -Reconnect, -Wipe)"
        Write-Host ""
        Write-Host "  Options for the start: -NoEmulator  -NoBrowser  -Rebuild  -ColdBoot"
        Write-Host ""
    }
    'start' {
        $p = @{}
        if (-not $NoEmulator) { $p.Emulator = $true }
        if ($NoBrowser)       { $p.NoBrowser = $true }
        if ($Rebuild)         { $p.Rebuild = $true }
        if ($ColdBoot)        { $p.ColdBoot = $true }
        if ($Endpoint)        { $p.Endpoint = $Endpoint }
        $code = Run 'start-demo.ps1' $p
        if ($code -ne 0) { Write-Host ""; Write-Host "Start failed (see above). Nothing else was run." -ForegroundColor Red; exit $code }
        Write-Host ""
        Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'demo-check.ps1' $c | Out-Null
    }
    'stop' {
        $s = @{}
        if ($Down) { $s.Down = $true }
        Run 'stop-demo.ps1' $s | Out-Null
        if (-not $KeepEmulator) { Run 'emulator.ps1' @{ Stop = $true } | Out-Null }
    }
    'check' {
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'demo-check.ps1' $c | Out-Null
    }
    'reset' {
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'reset-demo-phone.ps1' $c | Out-Null
    }
    'customer' {
        $cfg = Join-Path $env:USERPROFILE '.bakeriq-demo.json'
        if (-not $Phone) {
            if (Test-Path $cfg) { $cur = (Get-Content -Raw $cfg | ConvertFrom-Json).customerPhone; Write-Host "Demo customer number: $cur" }
            else { Write-Host 'No demo customer saved. Run: demo.bat customer -Phone +91XXXXXXXXXX' -ForegroundColor Yellow }
        } else {
            $n = $Phone.Replace('whatsapp:', '').Replace(' ', '').Replace('-', '')
            if ($n -notmatch '^\+\d{8,15}$') { Write-Host 'Use international format with a leading +, e.g. +919876543210' -ForegroundColor Red; exit 1 }
            @{ customerPhone = $n } | ConvertTo-Json | Set-Content -Path $cfg -Encoding UTF8
            Write-Host "Saved. The demo customer is $($n.Substring(0,6))*****$($n.Substring($n.Length-2)) (stored in $cfg, outside the project)." -ForegroundColor Green
            Write-Host 'demo.bat check and demo.bat reset now use this number. Owner alerts still go to your main number.' -ForegroundColor Gray
        }
    }
    'phone' {
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'set-demo-phone.ps1' $c | Out-Null
    }
    'emulator' {
        $e = @{}
        if ($Stop)     { $e.Stop = $true }
        if ($Wipe)     { $e.Wipe = $true }
        if ($NoFit)    { $e.NoFit = $true }
        if ($FitOnly)  { $e.FitOnly = $true }
        if ($ColdBoot) { $e.ColdBoot = $true }
        if ($Reconnect) { $e.Reconnect = $true }
        if ($Gpu)      { $e.Gpu = $Gpu }
        Run 'emulator.ps1' $e | Out-Null
    }
}
exit 0
