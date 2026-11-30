<#
.SYNOPSIS
  Stops the BakeriQ demo: closes the ngrok tunnel and stops the Docker containers.

.DESCRIPTION
  Data is kept: containers are stopped, not removed, and the database volume is untouched.
  Use -Down to also remove the containers (data volume is still kept).
#>
[CmdletBinding()]
param([switch]$Down)

$Root = (Resolve-Path (Join-Path $PSScriptRoot '..\..')).Path
Set-Location $Root

Write-Host ""
Write-Host "Stopping BakeriQ demo" -ForegroundColor White

$ng = Get-Process ngrok -ErrorAction SilentlyContinue
if ($ng) {
    $ng | Stop-Process -Force
    Write-Host "  OK    ngrok tunnel closed" -ForegroundColor Green
} else {
    Write-Host "        ngrok was not running" -ForegroundColor Gray
}

if (Get-Command docker -ErrorAction SilentlyContinue) {
    & docker info *> $null
    if ($LASTEXITCODE -eq 0) {
        if ($Down) { & docker compose down } else { & docker compose stop }
        if ($LASTEXITCODE -eq 0) { Write-Host "  OK    containers stopped (data kept)" -ForegroundColor Green }
        else { Write-Host "  WARN  docker compose reported an error" -ForegroundColor Yellow }
    } else {
        Write-Host "        Docker is not running, nothing to stop" -ForegroundColor Gray
    }
}
Write-Host ""
Write-Host "Done. Ollama and Docker Desktop themselves are left running." -ForegroundColor DarkGray
exit 0
