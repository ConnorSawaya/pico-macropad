# Puts CircuitPython (if the Pico is in bootloader mode) and the macro pad's program on the pad, on Windows.
# Run it from PowerShell in this folder:  powershell -ExecutionPolicy Bypass -File install.ps1
param([string]$Boot, [string]$Pad, [int]$Wait = 300)   # Boot and Pad: folders to use in place of the Pico's own drives, for testing
$ErrorActionPreference = 'Stop'; $ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor [Net.SecurityProtocolType]::Tls12
Set-Location $PSScriptRoot

function Get-Drive($name, $override) {
    if ($override) { if (Test-Path $override) { return $override } else { return $null } }
    $d = Get-CimInstance Win32_LogicalDisk | Where-Object { $_.VolumeName -eq $name } | Select-Object -First 1
    if ($d) { return $d.DeviceID + '\' }
}
function Test-Sum($file, $sum) { (Test-Path $file) -and ((Get-FileHash $file -Algorithm SHA256).Hash -eq $sum) }
function Get-Checked($file, $sum, $url) {
    if (Test-Sum $file $sum) { return }
    New-Item -ItemType Directory -Force (Split-Path $file) | Out-Null
    Write-Host "downloading $(Split-Path $file -Leaf)"
    Invoke-WebRequest -UseBasicParsing $url -OutFile $file
    if (-not (Test-Sum $file $sum)) { Remove-Item $file; throw "The download of $url isn't what it should be. Try again." }
}

$uf2 = 'vendor\firmware\adafruit-circuitpython-raspberry_pi_pico-en_US-11.0.1.uf2'; $lib = 'vendor\hid\adafruit-circuitpython-hid-py-6.1.10'
Get-Checked $uf2 'ce8943f41f8e04aee73f86dc36ffe707f2886f83a80959442b1c24a09fae2765' 'https://downloads.circuitpython.org/bin/raspberry_pi_pico/en_US/adafruit-circuitpython-raspberry_pi_pico-en_US-11.0.1.uf2'
Get-Checked 'vendor\hid\hid.zip' '312e7593f06eb515ef4f94114d6cd71ab2bec2cc2d8978a8800256ff2a839a07' 'https://github.com/adafruit/Adafruit_CircuitPython_HID/releases/download/6.1.10/adafruit-circuitpython-hid-py-6.1.10.zip'
if (-not (Test-Path $lib)) { Expand-Archive 'vendor\hid\hid.zip' 'vendor\hid' }

Write-Host 'Looking for the pad. If it is new, hold its BOOTSEL button while you plug it in.'
$end = (Get-Date).AddSeconds($Wait)
while (-not ($b = Get-Drive 'RPI-RP2' $Boot) -and -not (Get-Drive 'CIRCUITPY' $Pad)) { if ((Get-Date) -gt $end) { throw 'No pad found.' }; Start-Sleep -Milliseconds 500 }
if ($b) {
    Write-Host 'installing CircuitPython'
    try { Copy-Item $uf2 (Join-Path $b 'firmware.uf2') } catch { }   # the Pico restarts by itself, sometimes before Windows is done
}
$end = (Get-Date).AddSeconds([Math]::Min($Wait, 90))
while (-not ($p = Get-Drive 'CIRCUITPY' $Pad)) { if ((Get-Date) -gt $end) { throw 'CircuitPython did not start. Unplug the pad and run this again.' }; Start-Sleep -Milliseconds 500 }
Start-Sleep -Seconds 2

# Keep whatever was on the pad before, then copy the program. Settings that are already there stay.
$old = Join-Path 'backups' (Get-Date -Format 'yyyyMMdd-HHmmss'); New-Item -ItemType Directory -Force $old | Out-Null
foreach ($f in 'code.py', 'shows.py', 'config.json', 'config.bak', 'main.py', 'boot.py') { $x = Join-Path $p $f; if (Test-Path $x) { Copy-Item $x $old } }
$to = Join-Path $p 'lib\adafruit_hid'; New-Item -ItemType Directory -Force $to | Out-Null
Copy-Item "$lib\lib\adafruit_hid\*.py" $to -Force
if (-not (Test-Path (Join-Path $p 'config.json'))) { Copy-Item 'device\config-windows.json' (Join-Path $p 'config.json') }
foreach ($f in 'shows.py', 'code.py') { Copy-Item "device\$f" $p -Force; if (-not (Test-Sum (Join-Path $p $f) (Get-FileHash "device\$f").Hash)) { throw "$f didn't copy correctly. Run this again." } }
Write-Host "INSTALLED. The pad works now. To change its keys, open web\index.html in Edge or Chrome. (Old files are in $old)"
