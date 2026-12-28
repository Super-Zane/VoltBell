#!/bin/bash
set -eu
cd "$(dirname "$0")"
bash build.sh
bin=build/VoltBell.app/Contents/MacOS/VoltBell
"$bin" --check
tmp=$(mktemp -d)
trap 'rm -f "$tmp/state"; rmdir "$tmp"' EXIT
"$bin" --write-cycle "$tmp/state"
"$bin" --read-cycle "$tmp/state"
swiftc -module-cache-path "${TMPDIR:-/tmp}/VoltBell-SwiftCache-$UID" -swift-version 5 Core.swift Playback.swift PlaybackTests.swift -o build/PlaybackTests
build/PlaybackTests
