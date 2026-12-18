# Turns narration.json (array of {id, text}) into one WAV per scene with the Windows voice.
# Usage: powershell -File tts.ps1 -Json narration.json -OutDir <folder> [-Voice "Microsoft Zira Desktop"]
# IDs may contain ASCII letters, digits, underscores, and hyphens, excluding Windows device names.
param(
    [Parameter(Mandatory = $true)][string]$Json,
    [Parameter(Mandatory = $true)][string]$OutDir,
    [string]$Voice = 'Microsoft Zira Desktop',
    [int]$Rate = 0
)
$items = Get-Content -Raw -Encoding UTF8 $Json | ConvertFrom-Json
foreach ($it in $items) {
    $id = $it.id
    if ($id -isnot [string] -or $id -cnotmatch '\A[A-Za-z0-9_-]+\z' -or
        $id -match '\A(?:CON|PRN|AUX|NUL|COM[1-9]|LPT[1-9])\z') {
        throw 'Invalid narration ID. Use a nonempty filename stem containing only ASCII letters, digits, underscores, or hyphens, and avoid Windows device names.'
    }
}

Add-Type -AssemblyName System.Speech
New-Item -ItemType Directory -Force $OutDir | Out-Null
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.SelectVoice($Voice)
$s.Rate = $Rate
foreach ($it in $items) {
    $path = Join-Path $OutDir ("{0}.wav" -f $it.id)
    $s.SetOutputToWaveFile($path)
    $s.Speak($it.text)
    $s.SetOutputToNull()
    Write-Host ("wrote {0}" -f $path)
}
