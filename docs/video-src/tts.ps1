# Turns narration.json (array of {id, text}) into one WAV per scene with the Windows voice.
# Usage: powershell -File tts.ps1 -Json narration.json -OutDir <folder> [-Voice "Microsoft Zira Desktop"]
param(
    [Parameter(Mandatory = $true)][string]$Json,
    [Parameter(Mandatory = $true)][string]$OutDir,
    [string]$Voice = 'Microsoft Zira Desktop',
    [int]$Rate = 0
)
Add-Type -AssemblyName System.Speech
$items = Get-Content -Raw -Encoding UTF8 $Json | ConvertFrom-Json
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
