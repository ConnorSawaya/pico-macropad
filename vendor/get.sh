#!/bin/bash
# Downloads the two things this project builds on, and checks that they are exactly the versions it was tested with:
# CircuitPython for the Raspberry Pi Pico, and Adafruit's keyboard and mouse library.
cd "$(dirname "$0")" || exit 1
good(){ [ -f "$1" ] && echo "$2  $1" | shasum -a 256 -c --status; }
get(){ # file, checksum, address
  good "$1" "$2" && return
  mkdir -p "$(dirname "$1")"; echo "downloading $(basename "$1")"
  curl -fsSL -o "$1" "$3" && good "$1" "$2" && return
  rm -f "$1"; echo "FAILED: couldn't get $3"; exit 1
}
get firmware/adafruit-circuitpython-raspberry_pi_pico-en_US-11.0.1.uf2 ce8943f41f8e04aee73f86dc36ffe707f2886f83a80959442b1c24a09fae2765 \
  https://downloads.circuitpython.org/bin/raspberry_pi_pico/en_US/adafruit-circuitpython-raspberry_pi_pico-en_US-11.0.1.uf2
get hid/hid.zip 312e7593f06eb515ef4f94114d6cd71ab2bec2cc2d8978a8800256ff2a839a07 \
  https://github.com/adafruit/Adafruit_CircuitPython_HID/releases/download/6.1.10/adafruit-circuitpython-hid-py-6.1.10.zip
[ -d hid/adafruit-circuitpython-hid-py-6.1.10 ] || unzip -q hid/hid.zip -d hid
