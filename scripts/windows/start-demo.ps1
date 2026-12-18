<#
.SYNOPSIS
  Starts the whole BakeriQ demo on Windows: Docker stack + Ollama + ngrok tunnel.

.DESCRIPTION
  1. Makes sure Docker Desktop is running (starts it if needed).
  2. Loads packed Docker images if this PC has none, then runs `docker compose up -d` for the full stack.
  3. Waits until the API, dashboard and customer app answer.
  4. On an EMPTY database only: restores the packed copy, or creates the tables and sample data.
  5. Makes sure Ollama is running and the model from .env is installed (free-text orders need it).
  6. Starts the ngrok tunnel (endpoint "bakeriq-api") in its own window.
  7. Checks the public URL works and matches PUBLIC_BASE_URL in .env.
  8. Prints the Twilio sandbox steps and copies the webhook URL to the clipboard.

  Safe to run again: anything already running is reused. Your data is never reset.

.PARAMETER NoBrowser
  Do not open browser tabs at the end.

.PARAMETER Emulator
  Also start the Android phone emulator (see docs/EMULATOR-DEMO.md) so you can demo without a real phone.

.PARAMETER ColdBoot
  With -Emulator: boot the phone from scratch (use if its picture freezes).

.PARAMETER Rebuild
  Pass --build to docker compose (use after code or dependency changes).

.PARAMETER Endpoint
  Name of the endpoint in ngrok.yml. Default: bakeriq-api.
#>
[CmdletBinding()]
param(
    [switch]$NoBrowser,
    [switch]$Emulator,
    [switch]$ColdBoot,
    [switch]$Rebuild,
    [string]$Endpoint = 'bakeriq-api'
)

# 'Continue': Windows PowerShell 5.1 would otherwise abort on the progress text docker writes to stderr.
# Every step below checks its own result.
$ErrorActionPreference = 'Continue'
. (Join-Path $PSScriptRoot 'common.ps1')
Update-SessionPath
Set-Location $Root

function Step($n, $text) { Write-Host ""; Write-Host "[$n/8] $text" -ForegroundColor Cyan }
function Ok($text)   { Write-Host "  OK    $text" -ForegroundColor Green }
function Warn($text) { Write-Host "  WARN  $text" -ForegroundColor Yellow }
function Info($text) { Write-Host "        $text" -ForegroundColor Gray }
function Fail($text) {
    Write-Host ""
    Write-Host "  FAILED  $text" -ForegroundColor Red
    exit 1
}

function Test-Url([string]$Url, [int]$TimeoutSec = 5) {
    try {
        $r = Invoke-WebRequest -Uri $Url -UseBasicParsing -TimeoutSec $TimeoutSec `
             -Headers @{ 'ngrok-skip-browser-warning' = '1' } -ErrorAction Stop
        return ($r.StatusCode -ge 200 -and $r.StatusCode -lt 400)
    } catch { return $false }
}

function Wait-Url([string]$Url, [string]$Label, [int]$TimeoutSec = 90) {
    $deadline = (Get-Date).AddSeconds($TimeoutSec)
    while ((Get-Date) -lt $deadline) {
        if (Test-Url $Url) { Ok "$Label is up ($Url)"; return $true }
        Start-Sleep -Seconds 2
    }
    Warn "$Label did not answer within $TimeoutSec s ($Url)"
    return $false
}

function Get-NgrokUrl {
    try {
        $t = Invoke-RestMethod -Uri 'http://127.0.0.1:4040/api/tunnels' -TimeoutSec 3 -ErrorAction Stop
        $https = $t.tunnels | Where-Object { $_.public_url -like 'https://*' } | Select-Object -First 1
        if ($https) { return $https.public_url }
    } catch { }
    return $null
}

Write-Host ""
Write-Host "BakeriQ demo launcher" -ForegroundColor White
Write-Host "Project: $Root" -ForegroundColor DarkGray

# ---------------------------------------------------------------- 1 preflight
Step 1 'Checking prerequisites'
if (-not (Get-DockerExe)) { Fail 'Docker is not installed. Run:  demo.bat setup' }
$ngrok = Get-NgrokExe
if (-not $ngrok) { Fail 'ngrok is not installed. Run:  demo.bat setup' }
$ngrokCfg = Get-NgrokConfig
if (-not $ngrokCfg) { Fail "No ngrok config with the '$Endpoint' endpoint. Run:  demo.bat setup" }
if (-not (Test-Path (Join-Path $Root '.env'))) { Fail "No .env file in $Root. Copy the whole project folder from your own laptop." }
Ok 'docker, ngrok and .env found'

if (-not (Test-DockerRunning)) {
    Warn 'Docker is not running. Starting Docker Desktop...'
    $dd = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
    if (-not (Test-Path $dd)) { Fail 'Docker Desktop is not running and was not found at the default path. Start it manually and run this again.' }
    Start-Process $dd
    $deadline = (Get-Date).AddSeconds(300)
    $ready = $false
    while ((Get-Date) -lt $deadline) {
        Start-Sleep -Seconds 4
        if (Test-DockerRunning) { $ready = $true; break }
        Write-Host '  ...waiting for Docker to start' -ForegroundColor DarkGray
    }
    if (-not $ready) { Fail 'Docker Desktop did not become ready within 5 minutes. If its window asks you to accept terms, update WSL or restart the PC, do that, then run demo.bat again.' }
}
Ok 'Docker engine is running'

# ---------------------------------------------------------------- 2 compose up
Step 2 'Starting the stack (docker compose up)'
$packedImages = Join-Path $Portable 'images\bakeriq-images.tar'
if ((Test-Path $packedImages) -and -not $Rebuild -and (Invoke-Quiet { docker image inspect bakeriq-api bakeriq-worker bakeriq-frontend bakeriq-frontend-customer }) -ne 0) {
    Write-Host '  ...loading the packed Docker images (a few minutes, first time only)' -ForegroundColor DarkGray
    & docker load -i $packedImages
    if ($LASTEXITCODE -ne 0) { Warn 'Could not load the packed images; Docker will build them instead (needs internet).' }
    else { Ok 'packed images loaded'; Add-Restored 'images' }
}
$composeArgs = @('compose', 'up', '-d')
if ($Rebuild) { $composeArgs += '--build' }
& docker @composeArgs
if ($LASTEXITCODE -ne 0) { Fail 'docker compose up failed. Run "docker compose logs" to see why.' }
Ok 'containers started'

# ---------------------------------------------------------------- 3 wait
Step 3 'Waiting for the services to answer'
$apiUp  = Wait-Url 'http://localhost:8000/docs'        'API' 180
$dashUp = Wait-Url 'http://localhost:5173/app/'        'Owner dashboard'
$custUp = Wait-Url 'http://localhost:8000/web/'        'Customer web app (through the API proxy)'
if (-not $apiUp) { Fail 'The API did not start. Run "docker compose logs api" to see why.' }

# ---------------------------------------------------------------- 4 database
Step 4 'Checking the database'
$dbUser = Get-EnvValue 'POSTGRES_USER'; $dbName = Get-EnvValue 'POSTGRES_DB'
$hasTables = "$(& docker compose exec -T db psql -U $dbUser -d $dbName -tAc "select to_regclass('public.alembic_version') is not null")".Trim()
if ($hasTables -eq 't') {
    Ok 'database already set up (left as it is)'
} elseif ($hasTables -ne 'f') {
    Fail 'Could not read the database. Run "docker compose logs db" to see why.'
} else {
    $dump = Join-Path $Portable 'db\bakeriq.sql'
    if (Test-Path $dump) {
        Write-Host '  ...empty database: restoring the packed copy' -ForegroundColor DarkGray
        & docker compose cp $dump db:/tmp/bakeriq.sql
        if ($LASTEXITCODE -ne 0) { Fail 'Could not copy the database into the container.' }
        & docker compose exec -T db psql -U $dbUser -d $dbName -q -v ON_ERROR_STOP=1 --single-transaction -o /dev/null -f /tmp/bakeriq.sql
        if ($LASTEXITCODE -ne 0) { Fail 'Restoring the database copy failed (nothing was written).' }
    }
    & docker compose exec -T api alembic upgrade head
    if ($LASTEXITCODE -ne 0) { Fail 'Creating the database tables failed. Run "docker compose logs api".' }
    if (-not (Test-Path $dump)) {
        Write-Host '  ...empty database: adding the sample products, customers and owner login' -ForegroundColor DarkGray
        & docker compose exec api python -m scripts.seed_phase_2
        if ($LASTEXITCODE -ne 0) { Fail 'Adding the sample data failed. Retry with: docker compose exec api python -m scripts.seed_phase_2' }
    }
    Ok 'database ready'
}

# ---------------------------------------------------------------- 5 ollama
Step 5 'Checking Ollama (reads free-text WhatsApp orders)'
$model = Get-EnvValue 'OLLAMA_MODEL'
if (-not $model) { $model = 'llama3.2:3b' }
$ollamaUp = Test-Url 'http://localhost:11434/api/tags'
if (-not $ollamaUp -and (Get-Command ollama -ErrorAction SilentlyContinue)) {
    Warn 'Ollama is not running. Starting it...'
    Start-Process ollama -ArgumentList 'serve' -WindowStyle Hidden
    for ($i = 0; $i -lt 15 -and -not $ollamaUp; $i++) { Start-Sleep -Seconds 2; $ollamaUp = Test-Url 'http://localhost:11434/api/tags' }
}
if ($ollamaUp) {
    $tags = (Invoke-RestMethod -Uri 'http://localhost:11434/api/tags' -TimeoutSec 5).models.name
    if ($tags -contains $model) { Ok "Ollama is running and has $model" }
    else { Warn "Ollama is running but model '$model' is not installed. Run:  ollama pull $model" }
} else {
    Warn 'Ollama is not available. Keyword and button messages still work; free-text orders will get the fallback reply.'
    Info "Install from https://ollama.com and run:  ollama pull $model"
}

# ---------------------------------------------------------------- 6 ngrok
Step 6 "Starting the ngrok tunnel ($Endpoint)"
$publicUrl = Get-NgrokUrl
if ($publicUrl) {
    Ok "ngrok is already running: $publicUrl"
} else {
    $log = Join-Path $env:TEMP 'bakeriq-ngrok.log'
    Start-Process -FilePath $ngrok -ArgumentList @('start', $Endpoint, '--config', "`"$ngrokCfg`"", '--log', 'stdout') `
        -WindowStyle Minimized -RedirectStandardOutput $log -RedirectStandardError (Join-Path $env:TEMP 'bakeriq-ngrok.err') | Out-Null
    $deadline = (Get-Date).AddSeconds(40)
    while ((Get-Date) -lt $deadline -and -not $publicUrl) {
        Start-Sleep -Seconds 2
        $publicUrl = Get-NgrokUrl
    }
    if (-not $publicUrl) {
        $detail = ''
        if (Test-Path $log) { $detail = (Get-Content $log -Tail 5) -join "`n" }
        if ($detail -match 'ERR_NGROK_(108|334)') { Fail "Your ngrok tunnel is already running somewhere else (usually your own laptop). Run 'demo.bat stop' there, then run demo.bat here again.`n$detail" }
        Fail "ngrok did not start a tunnel. Check your authtoken ('ngrok config check') and that endpoint '$Endpoint' exists in ngrok.yml.`n$detail"
    }
    Ok "tunnel is up: $publicUrl"
}

# ---------------------------------------------------------------- 7 verify
Step 7 'Checking the public URL'
if (Test-Url "$publicUrl/docs" 10) { Ok 'The public URL reaches the API' }
else { Warn "$publicUrl/docs did not answer. Twilio will not be able to reach the bot." }

$envBase = Get-EnvValue 'PUBLIC_BASE_URL'
if ($envBase -and ($envBase.TrimEnd('/') -ne $publicUrl.TrimEnd('/'))) {
    Warn "PUBLIC_BASE_URL in .env is $envBase but the tunnel is $publicUrl."
    Info 'WhatsApp button cards have their links baked in, so they will point at the old address.'
    Info 'Use the same static ngrok domain every time (see docs/DEVELOPMENT.md, "The ngrok hostname problem").'
} elseif ($envBase) {
    Ok 'PUBLIC_BASE_URL in .env matches the tunnel'
}

$webhook = "$($publicUrl.TrimEnd('/'))/api/v1/webhooks/twilio"
try { Set-Clipboard -Value $webhook } catch { }

# ---------------------------------------------------------------- 8 summary
Step 8 'Ready'
Write-Host ""
Write-Host "  Owner dashboard : http://localhost:5173/app/        (owner@bakeriq.com and the password you chose)" -ForegroundColor White
Write-Host "    Login refused on a restored copy? Run: docker compose exec api python -m scripts.seed_phase_2 --rotate-owner-password" -ForegroundColor DarkGray
Write-Host "  Same, public    : $publicUrl/app/" -ForegroundColor White
Write-Host "  API docs        : http://localhost:8000/docs" -ForegroundColor White
Write-Host "  ngrok inspector : http://127.0.0.1:4040   (shows every message Twilio sends in)" -ForegroundColor White
Write-Host ""
Write-Host "  CONNECT TWILIO WHATSAPP SANDBOX (once per demo):" -ForegroundColor Yellow
Write-Host "   1. Twilio Console > Messaging > Try it out > Send a WhatsApp message > Sandbox settings" -ForegroundColor Yellow
Write-Host "   2. 'When a message comes in' =" -ForegroundColor Yellow
Write-Host "        $webhook" -ForegroundColor Green
Write-Host "      Method POST, then Save.  (Already copied to your clipboard.)" -ForegroundColor Yellow
Write-Host "   3. On the demo phone, WhatsApp +1 415 523 8886 with your 'join <two-words>' code." -ForegroundColor Yellow
Write-Host "      The join lasts 72 hours, so you only repeat this if it has expired." -ForegroundColor Yellow
Write-Host "   4. Send 'Hi' to that number. Watch it arrive in the ngrok inspector." -ForegroundColor Yellow
Write-Host ""
Write-Host "  Stop everything with demo.bat stop" -ForegroundColor DarkGray

if ($Emulator) {
    Write-Host ""
    Write-Host "Starting the phone emulator..." -ForegroundColor Cyan
    $emuArgs = @{}
    if ($ColdBoot) { $emuArgs.ColdBoot = $true }
    & (Join-Path $PSScriptRoot 'emulator.ps1') @emuArgs
}

if (-not $NoBrowser) {
    Start-Process 'http://localhost:5173/app/'
    Start-Process 'http://127.0.0.1:4040'
    Start-Process 'https://console.twilio.com/us1/develop/sms/try-it-out/whatsapp-learn'
}
exit 0
