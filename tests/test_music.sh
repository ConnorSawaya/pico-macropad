#!/bin/bash
# Checks music mode without a pad or a speaker: that notes are in tune, start right away and never clip, that beats keep time,
# and that the screen and the pad draw the same light shows.
cd "$(dirname "$0")/.." || exit 1
T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
build(){ mkdir -p "$T/$1" && cp "tests/music/$1.swift" "$T/$1/main.swift" && swiftc -O -swift-version 5 -target arm64-apple-macos15.0 "${@:2}" "$T/$1/main.swift" -o "$T/$1/run" 2>&1 | grep -A3 "error:"; }
build engine app/Sources/SoundKits.swift app/Sources/SoundPlayer.swift & build shows app/Sources/Shows.swift & wait
"$T/engine/run" || exit 1
"$T/shows/run" > "$T/screen.txt" && python3 tests/music/shows.py > "$T/pad.txt" && [ -s "$T/pad.txt" ] && cmp "$T/screen.txt" "$T/pad.txt" && echo "the screen and the pad draw the same shows ($(wc -l < "$T/pad.txt" | tr -d ' ') frames)" || exit 1
