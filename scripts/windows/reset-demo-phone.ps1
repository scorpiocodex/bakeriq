<#
.SYNOPSIS
  Optional: wipes everything BakeriQ holds for the DEMO PHONE only, so you can replay onboarding.

.DESCRIPTION
  Deletes, for that one phone number: the customer record and its default orders, its orders,
  its WhatsApp conversation log, pending registrations and registration links. Other customers,
  products and data are untouched. It shows what it found and asks you to type YES first.

.PARAMETER Phone
  The demo customer's number in international format. Default: the number saved with demo.bat customer,
  otherwise OWNER_WHATSAPP_PHONE from .env.
#>
[CmdletBinding()]
param([string]$Phone)

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $Root

function Get-EnvValue([string]$Name) {
    $f = Join-Path $Root '.env'
    if (-not (Test-Path $f)) { return $null }
    $l = Get-Content $f | Where-Object { $_ -match "^\s*$Name\s*=" } | Select-Object -First 1
    if (-not $l) { return $null }
    return (($l -split '=', 2)[1]).Trim().Trim('"').Trim("'")
}

function Get-DemoCustomerPhone {
    $cfg = Join-Path $env:USERPROFILE '.bakeriq-demo.json'
    if (Test-Path $cfg) { try { return (Get-Content -Raw $cfg | ConvertFrom-Json).customerPhone } catch { } }
    return $null
}
if (-not $Phone) { $Phone = Get-DemoCustomerPhone }
if (-not $Phone) { $Phone = Get-EnvValue 'OWNER_WHATSAPP_PHONE' }
if (-not $Phone) { Write-Host 'No phone. Run: demo.bat reset -Phone +91XXXXXXXXXX' -ForegroundColor Red; exit 1 }
$Phone = $Phone.Replace('whatsapp:', '').Replace(' ', '')
$py = Join-Path $PSScriptRoot 'demo-phone.py'

& docker info *> $null
if ($LASTEXITCODE -ne 0) { Write-Host 'Docker is not running. Run demo.bat first.' -ForegroundColor Red; exit 1 }

$out = (Get-Content -Raw $py | & docker compose exec -T -e PYTHONPATH=/app api python - $Phone 2>$null) -join "`n"
$line = ($out -split "`n" | Where-Object { $_ -like 'STATE:*' } | Select-Object -First 1)
if (-not $line) { Write-Host "Could not read the state for $Phone. Is the stack running?" -ForegroundColor Red; exit 1 }
$s = $line.Substring(6) | ConvertFrom-Json

Write-Host ""
Write-Host "Demo customer: $Phone" -ForegroundColor White
Write-Host "  Customer record(s)      : $(if ($s.customers.Count) { $s.customers -join ', ' } else { 'none' })"
Write-Host "  Orders                  : $($s.orders)"
Write-Host "  Logged chat messages    : $($s.messages)"
Write-Host "  Pending registrations   : $($s.pending_registration)"
Write-Host "  Registration links      : $($s.registration_links)"
Write-Host ""
if (($s.customers.Count + $s.orders + $s.messages + $s.pending_registration + $s.registration_links) -eq 0) {
    Write-Host 'Nothing to remove: this phone is already unknown to BakeriQ.' -ForegroundColor Green
    exit 0
}
Write-Host 'This permanently deletes the items above for THIS phone only.' -ForegroundColor Yellow
$answer = Read-Host 'Type YES to continue'
if ($answer -ne 'YES') { Write-Host 'Cancelled. Nothing was changed.'; exit 0 }

$out = (Get-Content -Raw $py | & docker compose exec -T -e PYTHONPATH=/app api python - $Phone --yes 2>$null) -join "`n"
$del = ($out -split "`n" | Where-Object { $_ -like 'DELETED:*' } | Select-Object -First 1)
if ($del) { Write-Host "Done. $($del.Substring(8))" -ForegroundColor Green; Write-Host 'The phone is now a brand-new number for the bot: send Hi to start onboarding.' }
else { Write-Host 'Something went wrong; nothing may have been deleted.' -ForegroundColor Red; exit 1 }
exit 0
