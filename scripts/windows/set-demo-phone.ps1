<#
.SYNOPSIS
  Points the owner alerts at the demo phone (or back at your main phone) and restarts the bot.

.DESCRIPTION
  BakeriQ sends the "new registration" alert to OWNER_WHATSAPP_PHONE in .env. For a demo where the
  emulator is both the buyer and the owner, set it to the emulator's number so the alert shows up
  in the emulator's chat. Run it again with your main number to switch back.
  The old value is shown (masked). Only that one line of .env is changed.

.PARAMETER Phone
  International format, e.g. +919876543210. If omitted you are asked.
#>
[CmdletBinding()]
param([string]$Phone)

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $Root
$envFile = Join-Path $Root '.env'
if (-not (Test-Path $envFile)) { Write-Host 'No .env file found.' -ForegroundColor Red; exit 1 }

if (-not $Phone) { $Phone = Read-Host 'Phone number the emulator WhatsApp uses (e.g. +919876543210)' }
$Phone = $Phone.Replace('whatsapp:', '').Replace(' ', '').Replace('-', '')
if ($Phone -notmatch '^\+\d{8,15}$') { Write-Host 'Use international format with a leading +, e.g. +919876543210' -ForegroundColor Red; exit 1 }

function Mask($p) { if ($p.Length -gt 8) { $p.Substring(0, 5) + '*****' + $p.Substring($p.Length - 2) } else { '***' } }

$lines = Get-Content $envFile
$idx = -1
for ($i = 0; $i -lt $lines.Count; $i++) { if ($lines[$i] -match '^\s*#?\s*OWNER_WHATSAPP_PHONE\s*=') { $idx = $i; break } }
$old = ''
if ($idx -ge 0 -and $lines[$idx] -match '^\s*OWNER_WHATSAPP_PHONE\s*=\s*(.*)$') { $old = $Matches[1].Trim().Trim('"').Replace('whatsapp:', '') }
$newLine = "OWNER_WHATSAPP_PHONE=whatsapp:$Phone"
if ($idx -ge 0) { $lines[$idx] = $newLine } else { $lines += $newLine }
Set-Content -Path $envFile -Value $lines

Write-Host ""
if ($old) { Write-Host "Owner alerts were going to: $(Mask $old)" -ForegroundColor Gray }
Write-Host "Owner alerts now go to    : $(Mask $Phone)" -ForegroundColor Green

& docker info *> $null
if ($LASTEXITCODE -eq 0 -and (& docker ps --format '{{.Names}}') -match 'bakeriq-api') {
    Write-Host 'Restarting the API and worker so they pick it up...' -ForegroundColor Cyan
    & docker compose up -d --force-recreate api worker 2>&1 | Out-Null
    Write-Host 'Done.' -ForegroundColor Green
} else {
    Write-Host 'The stack is not running; the new value is used next time you run demo.bat.' -ForegroundColor Yellow
}
exit 0
