# Shared helpers for the BakeriQ demo scripts. Dot-source it:  . (Join-Path $PSScriptRoot 'common.ps1')
# Everything machine-specific or secret that travels with the folder lives under portable\ (git-ignored).

$script:Root     = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
$script:Portable = Join-Path $script:Root 'portable'
$script:AvdName  = 'BakeriQ_Phone'
$script:Image    = 'system-images;android-34;google_apis_playstore;x86_64'
$script:ImageDir = 'system-images\android-34\google_apis_playstore\x86_64'
$script:Marker   = Join-Path $env:LOCALAPPDATA 'bakeriq-demo\restored.json'
$script:HomeMarker = Join-Path $env:LOCALAPPDATA 'bakeriq-demo\home-pc'   # written by pack: never clean this PC
# Compose takes a variable already set in the terminal over the same one in .env, so a terminal that
# once loaded .env would keep passing old passwords. For these scripts, .env is the only source.
$envFile = Join-Path $script:Root '.env'
if (Test-Path $envFile) {
    foreach ($line in Get-Content $envFile) {
        if ($line -match '^\s*([A-Za-z_][A-Za-z0-9_]*)\s*=') { Remove-Item "env:$($Matches[1])" -ErrorAction SilentlyContinue }
    }
}
$env:COMPOSE_PROJECT_NAME = 'bakeriq'    # same container and image names whatever the folder is called

# "localhost" means ::1 first on Windows, so publish there too when this PC can. A PC that cannot
# use ::1 gets 127.0.0.1 only and still starts. Set BAKERIQ_IPV4_ONLY=1 to force that.
function Test-Ipv6Loopback {
    try {
        $listener = [System.Net.Sockets.TcpListener]::new([System.Net.IPAddress]::IPv6Loopback, 0)
        $listener.Start(); $listener.Stop(); return $true
    } catch { return $false }
}
$env:COMPOSE_FILE = Join-Path $script:Root 'docker-compose.yml'
if (-not $env:BAKERIQ_IPV4_ONLY -and (Test-Ipv6Loopback)) {
    $env:COMPOSE_FILE += ';' + (Join-Path $script:Root 'docker-compose.ipv6.yml')
}

function Update-SessionPath {
    # Pick up tools installed a moment ago, without losing anything already on this session's PATH.
    $extra = @([Environment]::GetEnvironmentVariable('Path', 'Machine'), [Environment]::GetEnvironmentVariable('Path', 'User'),
               (Join-Path $env:ProgramFiles 'Docker\Docker\resources\bin'), (Join-Path $env:LOCALAPPDATA 'Programs\Ollama'))
    $env:Path = (@($env:Path) + $extra | Where-Object { $_ }) -join ';'
}

function Invoke-Quiet([scriptblock]$Cmd) {
    # Runs a native command silently and returns its exit code. Windows PowerShell 5.1 turns redirected
    # stderr into a terminating error under ErrorActionPreference=Stop, so relax it just here.
    $ErrorActionPreference = 'Continue'
    & $Cmd *> $null
    return $LASTEXITCODE
}

function Test-DockerRunning {
    $exe = Get-DockerExe
    if (-not $exe) { return $false }
    return ((Invoke-Quiet { & $exe info }) -eq 0)
}

function Test-Accel {
    # $false only when the emulator itself says hardware acceleration is not usable.
    $ErrorActionPreference = 'Continue'
    $emu = Join-Path (Get-SdkRoot) 'emulator\emulator.exe'
    if (-not (Test-Path $emu)) { return $true }
    $out = (& $emu -accel-check 2>&1 | Out-String)
    return (-not $out.Trim() -or $out -match 'is installed and usable')
}

function Get-EnvValue([string]$Name) {
    $f = Join-Path $script:Root '.env'
    if (-not (Test-Path $f)) { return $null }
    $l = Get-Content $f | Where-Object { $_ -match "^\s*$Name\s*=" } | Select-Object -First 1
    if (-not $l) { return $null }
    return (($l -split '=', 2)[1]).Trim().Trim('"').Trim("'")
}

function Get-DemoCustomerPhone {
    # The folder's own file wins, so the number travels on the USB; the old per-user file is still read.
    foreach ($cfg in (Join-Path $script:Root 'demo.local.json'), (Join-Path $env:USERPROFILE '.bakeriq-demo.json')) {
        if (Test-Path $cfg) { try { $n = (Get-Content -Raw $cfg | ConvertFrom-Json).customerPhone; if ($n) { return $n } } catch { } }
    }
    return $null
}

function Get-SdkRoot {
    if ($env:ANDROID_SDK_ROOT) { return $env:ANDROID_SDK_ROOT }
    foreach ($p in $env:ANDROID_HOME, (Join-Path $env:USERPROFILE 'Android\Sdk'), (Join-Path $env:LOCALAPPDATA 'Android\Sdk')) {
        if ($p -and (Test-Path (Join-Path $p 'platform-tools\adb.exe'))) { return $p }
    }
    return (Join-Path $env:USERPROFILE 'Android\Sdk')
}

function Get-AvdHome {
    if ($env:ANDROID_AVD_HOME) { return $env:ANDROID_AVD_HOME }
    return (Join-Path $env:USERPROFILE '.android\avd')
}

function Test-Sdk {
    $s = Get-SdkRoot
    return ((Test-Path (Join-Path $s 'platform-tools\adb.exe')) -and (Test-Path (Join-Path $s 'emulator\emulator.exe')) -and (Test-Path (Join-Path $s "$script:ImageDir\system.img")))
}

function Test-Avd { return (Test-Path (Join-Path (Get-AvdHome) "$script:AvdName.avd\config.ini")) }

function Get-ModelName { $m = Get-EnvValue 'OLLAMA_MODEL'; if (-not $m) { $m = 'llama3.2:3b' }; return $m }

function Get-ModelsDir {
    if ($env:OLLAMA_MODELS) { return $env:OLLAMA_MODELS }
    return (Join-Path $env:USERPROFILE '.ollama\models')
}

function Get-ModelFiles([string]$ModelsDir, [string]$Model) {
    # Relative paths (manifest + blobs) that make up one library model, or $null if it is not complete there.
    $name, $tag = $Model -split ':', 2
    if (-not $tag) { $tag = 'latest' }
    $manifest = "manifests\registry.ollama.ai\library\$name\$tag"
    $full = Join-Path $ModelsDir $manifest
    if (-not (Test-Path $full)) { return $null }
    $j = Get-Content -Raw $full | ConvertFrom-Json
    $files = @($manifest)
    foreach ($d in @($j.config.digest) + @($j.layers | ForEach-Object { $_.digest })) {
        $rel = 'blobs\' + ($d -replace ':', '-')
        if (-not (Test-Path (Join-Path $ModelsDir $rel))) { return $null }
        $files += $rel
    }
    return $files
}

function Get-DockerExe {
    $c = Get-Command docker -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $p = Join-Path $env:ProgramFiles 'Docker\Docker\resources\bin\docker.exe'
    if (Test-Path $p) { return $p }
    return $null
}

function Get-NgrokExe {
    $c = Get-Command ngrok -ErrorAction SilentlyContinue
    if ($c) { return $c.Source }
    $p = Join-Path $script:Portable 'tools\ngrok\ngrok.exe'
    if (Test-Path $p) { return $p }
    return $null
}

function Find-NgrokUserConfig {
    $list = @((Join-Path $env:LOCALAPPDATA 'ngrok\ngrok.yml'))
    $list += Get-ChildItem (Join-Path $env:LOCALAPPDATA 'Packages') -Directory -Filter 'ngrok.ngrok_*' -ErrorAction SilentlyContinue |
        ForEach-Object { Join-Path $_.FullName 'LocalCache\Local\ngrok\ngrok.yml' }
    foreach ($f in $list) {
        if ((Test-Path $f) -and (Select-String -Path $f -Pattern 'authtoken' -Quiet) -and (Select-String -Path $f -Pattern 'bakeriq-api' -Quiet)) { return $f }
    }
    return $null
}

function Get-NgrokConfig {
    # Returns the config file to use, or $null when no usable one exists.
    $p = Join-Path $script:Portable 'ngrok\ngrok.yml'
    if (Test-Path $p) { return $p }
    return (Find-NgrokUserConfig)
}

function Invoke-Robocopy([string]$From, [string]$To, [string[]]$Extra) {
    $a = @($From, $To, '/E', '/NFL', '/NDL', '/NJH', '/NJS', '/NP', '/R:1', '/W:1') + $Extra
    & robocopy @a | Out-Null
    if ($LASTEXITCODE -ge 8) { throw "copy failed ($LASTEXITCODE): $From -> $To" }
}

function Expand-Zip([string]$Zip, [string]$Dest) {
    # Expand-Archive breaks when Windows PowerShell inherits PowerShell 7's module path, so use .NET directly.
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $tmp = Join-Path $env:TEMP ('bakeriq-unzip-' + [guid]::NewGuid().ToString('N'))
    [IO.Compression.ZipFile]::ExtractToDirectory($Zip, $tmp)
    New-Item -ItemType Directory -Force $Dest | Out-Null
    Copy-Item (Join-Path $tmp '*') $Dest -Recurse -Force
    Remove-Item $tmp -Recurse -Force
}

function Get-FolderGB([string]$Path) {
    if (-not (Test-Path $Path)) { return 0 }
    return [math]::Round(((Get-ChildItem $Path -Recurse -File -ErrorAction SilentlyContinue | Measure-Object Length -Sum).Sum) / 1GB, 2)
}

function Add-Restored([string]$What) {
    # Remember what setup put on this PC, so cleanup removes only that.
    New-Item -ItemType Directory -Force (Split-Path $script:Marker) | Out-Null
    $list = @()
    if (Test-Path $script:Marker) { $list = @((Get-Content -Raw $script:Marker | ConvertFrom-Json).items) }
    if ($list -notcontains $What) { $list += $What }
    @{ items = $list } | ConvertTo-Json | Set-Content $script:Marker
}
