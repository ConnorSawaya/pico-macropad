#!/bin/bash
# Installs CircuitPython (if the Pico is in bootloader mode) and the macro pad code.
# --replug: wait for the Pico to be unplugged first.
cd "$(dirname "$0")" || exit 1
vendor/get.sh || exit 1
BOOT=/Volumes/RPI-RP2; CP=/Volumes/CIRCUITPY
has(){ /sbin/mount | grep -q " on $1 "; }
if [ "$1" = --replug ]; then
  for i in $(seq 600); do has $BOOT || break; sleep 0.5; done
  has $BOOT && { echo "TIMEOUT: Pico was never unplugged"; exit 2; }
  echo "unplugged"
fi
for i in $(seq 600); do has $BOOT && break; has $CP && break; sleep 0.5; done
if has $BOOT; then
  echo "bootloader found, copying firmware"
  cat vendor/firmware/*.uf2 > $BOOT/firmware.uf2 & P=$!
  for i in $(seq 100); do has $CP && break; sleep 0.5; done
  has $CP || { kill -9 $P 2>/dev/null; echo "FAILED: no CIRCUITPY drive 50s after the copy started"; exit 3; }
fi
has $CP || { echo "TIMEOUT: no Pico found"; exit 2; }
sleep 1; cat $CP/boot_out.txt
# keep whatever was on the drive before
B=backups/$(date +%Y%m%d-%H%M%S); mkdir -p $B
for f in code.py shows.py config.json config.bak main.py keys.py boot.py settings.toml lib; do [ -e $CP/$f ] && cp -RX $CP/$f $B/; done
mkdir -p $CP/lib/adafruit_hid
for f in vendor/hid/*/lib/adafruit_hid/*.py; do cat "$f" > $CP/lib/adafruit_hid/$(basename "$f"); done
[ -e $CP/config.json ] || cat device/config.json > $CP/config.json
cat device/shows.py > $CP/shows.py; cat device/code.py > $CP/code.py; sync
cmp device/shows.py $CP/shows.py && cmp device/code.py $CP/code.py && echo "INSTALLED (old files in $B)"
