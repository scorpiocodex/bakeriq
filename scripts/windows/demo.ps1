<#
.SYNOPSIS
  One command for the whole BakeriQ demo: Docker, Ollama, ngrok, the phone emulator, and a readiness check.

.DESCRIPTION
  demo.bat                  Start everything, then run the readiness check (default). If this PC is missing
                            something, it lists it and offers to install it first.
  demo.bat setup            Only check/install what this PC needs (-DryRun to just look).
  demo.bat pack             On your own laptop: bundle everything into portable\ for a USB stick.
  demo.bat cleanup          On a borrowed PC afterwards: remove your keys, logins and data (-DryRun to look).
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
    [ValidateSet('start', 'stop', 'check', 'reset', 'customer', 'phone', 'emulator', 'setup', 'pack', 'cleanup', 'help')]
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
    [string]$Endpoint,
    [switch]$DryRun,
    [switch]$Yes,
    [switch]$Force,
    [switch]$NoPhone,
    [switch]$NoImages
)

$here = $PSScriptRoot
. (Join-Path $here 'common.ps1')     # same Docker project name and PATH for every command, whatever the folder is called
Update-SessionPath
# the called script's exit code is left in $LASTEXITCODE (its output goes straight to the console)
function Run($script, $splat) { $global:LASTEXITCODE = 0; & (Join-Path $here $script) @splat }

switch ($Command) {
    'help' {
        Write-Host ""
        Write-Host "BakeriQ demo launcher" -ForegroundColor White
        Write-Host "  demo.bat                Start everything (Docker, Ollama, ngrok, phone emulator) and check it"
        Write-Host "  demo.bat setup          Check this PC and install what is missing (-DryRun to just look)"
        Write-Host "  demo.bat pack           On your laptop: bundle everything into portable\ for a USB stick"
        Write-Host "  demo.bat cleanup        On a borrowed PC afterwards: remove your keys, logins and data"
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
    'setup' {
        $s = @{}
        if ($DryRun)     { $s.DryRun = $true }
        if ($Yes)        { $s.Yes = $true }
        if ($NoEmulator) { $s.NoEmulator = $true }
        Run 'setup.ps1' $s
        exit $LASTEXITCODE
    }
    'pack' {
        $s = @{}
        if ($Yes)      { $s.Yes = $true }
        if ($NoPhone)  { $s.NoPhone = $true }
        if ($NoImages) { $s.NoImages = $true }
        Run 'pack.ps1' $s
        exit $LASTEXITCODE
    }
    'cleanup' {
        $s = @{}
        if ($DryRun) { $s.DryRun = $true }
        if ($Force)  { $s.Force = $true }
        Run 'cleanup.ps1' $s
        exit $LASTEXITCODE
    }
    'start' {
        # first make sure this PC has what is needed; silent when nothing is missing
        $s = @{ Quiet = $true }
        if ($NoEmulator) { $s.NoEmulator = $true }
        Run 'setup.ps1' $s
        if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        $p = @{}
        if (-not $NoEmulator) { $p.Emulator = $true }
        if ($NoBrowser)       { $p.NoBrowser = $true }
        if ($Rebuild)         { $p.Rebuild = $true }
        if ($ColdBoot)        { $p.ColdBoot = $true }
        if ($Endpoint)        { $p.Endpoint = $Endpoint }
        Run 'start-demo.ps1' $p
        $code = $LASTEXITCODE
        if ($code -ne 0) { Write-Host ""; Write-Host "Start failed (see above). Nothing else was run." -ForegroundColor Red; exit $code }
        Write-Host ""
        Write-Host "------------------------------------------------------------" -ForegroundColor DarkGray
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'demo-check.ps1' $c
    }
    'stop' {
        $s = @{}
        if ($Down) { $s.Down = $true }
        Run 'stop-demo.ps1' $s
        if (-not $KeepEmulator) { Run 'emulator.ps1' @{ Stop = $true } }
    }
    'check' {
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'demo-check.ps1' $c
    }
    'reset' {
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'reset-demo-phone.ps1' $c
    }
    'customer' {
        $cfg = Join-Path $Root 'demo.local.json'
        if (-not $Phone) {
            $cur = Get-DemoCustomerPhone
            if ($cur) { Write-Host "Demo customer number: $cur" }
            else { Write-Host 'No demo customer saved. Run: demo.bat customer -Phone +91XXXXXXXXXX' -ForegroundColor Yellow }
        } else {
            $n = $Phone.Replace('whatsapp:', '').Replace(' ', '').Replace('-', '')
            if ($n -notmatch '^\+\d{8,15}$') { Write-Host 'Use international format with a leading +, e.g. +919876543210' -ForegroundColor Red; exit 1 }
            @{ customerPhone = $n } | ConvertTo-Json | Set-Content -Path $cfg -Encoding UTF8
            Write-Host "Saved. The demo customer is $($n.Substring(0,6))*****$($n.Substring($n.Length-2)) (stored in demo.local.json in the project folder, not in git)." -ForegroundColor Green
            Write-Host 'demo.bat check and demo.bat reset now use this number. Owner alerts still go to your main number.' -ForegroundColor Gray
        }
    }
    'phone' {
        $c = @{}
        if ($Phone) { $c.Phone = $Phone }
        Run 'set-demo-phone.ps1' $c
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
        Run 'emulator.ps1' $e
    }
}
exit 0
