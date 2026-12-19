Add-Type -AssemblyName System.Speech
$out = Join-Path $PSScriptRoot "samples\sample_fraud_call.wav"
New-Item -ItemType Directory -Force -Path (Split-Path $out) | Out-Null
$s = New-Object System.Speech.Synthesis.SpeechSynthesizer
$s.Rate = 0
$s.SetOutputToWaveFile($out)
$s.Speak("Hello, this is an urgent call from the investment desk. Send forty two thousand rupees to U P I wealth gain dot help at y b l. Call me back from 9 8 1 2 3 4 5 6 7 0. Do not tell anyone about this transfer. The app link is fast profit invest dot x y z.")
$s.Dispose()
Write-Output $out
