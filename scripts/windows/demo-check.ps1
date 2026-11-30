<#
.SYNOPSIS
  Read-only readiness check before a live WhatsApp demo. Sends nothing.

.DESCRIPTION
  Checks the stack, the ngrok tunnel and public URL, Ollama, your Twilio account, whether Twilio
  has recently delivered a message to the bot, and what BakeriQ already knows about the demo
  phone (so you know which flow to start with).

.PARAMETER Phone
  The demo customer's number. Default: the number saved with demo.bat customer, otherwise OWNER_WHATSAPP_PHONE.
#>
[CmdletBinding()]
param([string]$Phone)

$ErrorActionPreference = 'Continue'
$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $Root

$script:problems = 0
function Ok($t)   { Write-Host "  OK    $t" -ForegroundColor Green }
function Bad($t)  { Write-Host "  FIX   $t" -ForegroundColor Red; $script:problems++ }
function Note($t) { Write-Host "  NOTE  $t" -ForegroundColor Yellow }
function Head($t) { Write-Host ""; Write-Host $t -ForegroundColor Cyan }

function Get-EnvValue([string]$Name) {
    $f = Join-Path $Root '.env'
    if (-not (Test-Path $f)) { return $null }
    $l = Get-Content $f | Where-Object { $_ -match "^\s*$Name\s*=" } | Select-Object -First 1
    if (-not $l) { return $null }
    return (($l -split '=', 2)[1]).Trim().Trim('"').Trim("'")
}
function Test-Url([string]$Url, [int]$T = 5) {
    try { $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec $T -Headers @{ 'ngrok-skip-browser-warning' = '1' } -ErrorAction Stop; return ($r.StatusCode -lt 400) } catch { return $false }
}


function Get-DemoCustomerPhone {
    $cfg = Join-Path $env:USERPROFILE '.bakeriq-demo.json'
    if (Test-Path $cfg) { try { return (Get-Content -Raw $cfg | ConvertFrom-Json).customerPhone } catch { } }
    return $null
}

Write-Host ""
Write-Host "BakeriQ live-demo readiness check (sends nothing)" -ForegroundColor White

$ownerPhone = (Get-EnvValue 'OWNER_WHATSAPP_PHONE')
if (-not $Phone) { $Phone = Get-DemoCustomerPhone }
$usingCustomer = [bool]$Phone
if (-not $Phone) { $Phone = $ownerPhone }
if ($Phone) { $Phone = $Phone.Replace('whatsapp:', '').Replace(' ', '') }

Head 'Stack'
& docker info *> $null
if ($LASTEXITCODE -ne 0) { Bad 'Docker is not running. Run demo.bat.' }
else {
    $names = (& docker ps --format '{{.Names}}') -join ' '
    foreach ($n in 'bakeriq-api', 'bakeriq-worker', 'bakeriq-db', 'bakeriq-redis', 'bakeriq-frontend', 'bakeriq-frontend-customer') {
        if ($names -match $n) { Ok "$n running" } else { Bad "$n is not running. Run demo.bat." }
    }
}
if (Test-Url 'http://localhost:8000/docs') { Ok 'API answers' } else { Bad 'API does not answer on http://localhost:8000' }

Head 'Tunnel (Twilio reaches the bot through this)'
$public = $null
try {
    $t = Invoke-RestMethod -Uri 'http://127.0.0.1:4040/api/tunnels' -TimeoutSec 3
    $public = ($t.tunnels | Where-Object { $_.public_url -like 'https://*' } | Select-Object -First 1).public_url
} catch { }
if (-not $public) { Bad 'ngrok is not running. Run demo.bat.' }
else {
    Ok "ngrok tunnel: $public"
    if (Test-Url "$public/docs" 10) { Ok 'public URL reaches the API' } else { Bad 'public URL does not reach the API' }
    $envBase = Get-EnvValue 'PUBLIC_BASE_URL'
    if ($envBase -and $envBase.TrimEnd('/') -ne $public.TrimEnd('/')) { Bad "PUBLIC_BASE_URL in .env ($envBase) differs from the tunnel. Button links will be wrong." }
    else { Ok 'PUBLIC_BASE_URL matches the tunnel' }
    Write-Host "        Twilio webhook must be: $public/api/v1/webhooks/twilio  (POST)" -ForegroundColor Gray
}

Head 'Free-text orders (Ollama)'
$model = Get-EnvValue 'OLLAMA_MODEL'; if (-not $model) { $model = 'llama3.2:3b' }
try {
    $tags = (Invoke-RestMethod -Uri 'http://localhost:11434/api/tags' -TimeoutSec 4).models.name
    if ($tags -contains $model) { Ok "Ollama running with $model" } else { Bad "model $model missing. Run: ollama pull $model" }
} catch { Bad 'Ollama is not running. Run demo.bat (or open the Ollama app).' }

Head 'Twilio'
$sid = Get-EnvValue 'TWILIO_ACCOUNT_SID'; $tok = Get-EnvValue 'TWILIO_AUTH_TOKEN'
if (-not $sid -or -not $tok) { Bad 'Twilio credentials are missing in .env' }
else {
    try {
        $auth = [Convert]::ToBase64String([Text.Encoding]::ASCII.GetBytes("${sid}:${tok}"))
        $acc = Invoke-RestMethod -Uri "https://api.twilio.com/2010-04-01/Accounts/$sid.json" -Headers @{ Authorization = "Basic $auth" } -TimeoutSec 10
        if ($acc.status -eq 'active') { Ok "Twilio account is $($acc.status) ($($acc.type))" } else { Bad "Twilio account status: $($acc.status)" }
    } catch { Bad 'Could not reach Twilio with the credentials in .env (check them, or your internet)' }
}
if ($public) {
    $hit = $null
    try {
        $reqs = (Invoke-RestMethod -Uri 'http://127.0.0.1:4040/api/requests/http?limit=100' -TimeoutSec 5).requests
        $hit = $reqs | Where-Object { $_.request.uri -like '*/api/v1/webhooks/twilio*' } | Select-Object -First 1
    } catch { }
    if ($hit) {
        $when = [DateTime]::Parse($hit.start).ToLocalTime()
        $mins = [int]((Get-Date) - $when).TotalMinutes
        Ok "Twilio last delivered a message to the bot $mins min ago (HTTP $($hit.response.status_code)). The webhook is connected."
    } else {
        Note "No message from Twilio since the tunnel started. Send 'Hi' from the phone to test. If nothing arrives, set the Sandbox webhook (see above) and re-join the sandbox."
    }
}
Note 'The sandbox join expires after 72 hours. If the bot stops replying, send your "join <two-words>" code again to +1 415 523 8886.'

Head 'Phone emulator (only if you demo without a real phone)'
$adbPath = Join-Path $env:USERPROFILE 'Android\Sdk\platform-tools\adb.exe'
if (-not (Test-Path $adbPath)) { Note 'No Android emulator installed. Fine if you use a real phone.' }
else {
    $dev = (& $adbPath devices) | Where-Object { $_ -match '^emulator-\d+\s+device' } | Select-Object -First 1
    if (-not $dev) { Note 'Emulator is not running. Run demo.bat emulator (or demo.bat) if you want it.' }
    else {
        Ok 'emulator is running'
        $wa = (& $adbPath shell pm list packages com.whatsapp 2>$null) -join ''
        if ($wa -match 'com.whatsapp') { Ok 'WhatsApp is installed in the emulator' } else { Bad 'WhatsApp is not installed in the emulator yet (docs\EMULATOR-DEMO.md, one-time setup).' }
        if ($ownerPhone) { Note 'Owner alerts and updates go to your main number (OWNER_WHATSAPP_PHONE). Keep that phone with you, or approve from the dashboard on the laptop.' }
    }
}

Head $(if ($usingCustomer) { 'Demo customer (the emulator number)' } else { 'Demo phone (no demo customer saved: run demo.bat customer -Phone +91...)' })
if (-not $Phone) { Note 'No phone known. Pass -Phone +91XXXXXXXXXX or set OWNER_WHATSAPP_PHONE in .env.' }
else {
    $py = Join-Path $PSScriptRoot 'demo-phone.py'
    $out = (Get-Content -Raw $py | & docker compose exec -T -e PYTHONPATH=/app api python - $Phone 2>$null) -join "`n"
    $line = ($out -split "`n" | Where-Object { $_ -like 'STATE:*' } | Select-Object -First 1)
    if (-not $line) { Note "Could not read the phone's state ($Phone)." }
    else {
        $s = $line.Substring(6) | ConvertFrom-Json
        $masked = $Phone.Substring(0, [Math]::Min(6, $Phone.Length)) + '*****' + $Phone.Substring([Math]::Max(0, $Phone.Length - 2))
        Write-Host "        Phone $masked" -ForegroundColor Gray
        if ($s.customers.Count -gt 0) {
            Ok "Already a customer ($($s.customers -join ', ')), $($s.orders) order(s), $($s.messages) logged message(s)."
            Write-Host "        You can demo ordering straight away. To replay onboarding from scratch, run demo.bat reset." -ForegroundColor Gray
        } elseif ($s.pending_registration -gt 0) {
            Ok "A registration is waiting for approval. Start at the Approvals page on the dashboard."
        } else {
            Ok 'Unknown to BakeriQ: the demo starts with onboarding (send Hi, get the Register card).'
        }
    }
}

Write-Host ""
if ($script:problems -eq 0) { Write-Host "All set. Follow docs\MOBILE-DEMO.md." -ForegroundColor Green }
else { Write-Host "$($script:problems) thing(s) to fix before the demo (marked FIX)." -ForegroundColor Red }
exit 0
