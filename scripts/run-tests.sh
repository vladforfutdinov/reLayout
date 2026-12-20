#!/bin/bash
# Compile and run reLayout's unit tests. -DTESTING swaps main.swift's GUI bootstrap
# for tests.swift's entry point; both files compile together so the tests exercise
# the real conversion engine + helpers, not copies.
set -euo pipefail
cd "$(dirname "$0")/.."

BIN="$(mktemp -d)/relayout-tests"
ARCH="${RELAYOUT_TEST_ARCH:-$(uname -m)}"   # x86_64: the Intel half of a release, under Rosetta
swiftc -DTESTING -parse-as-library -target "$ARCH-apple-macosx12.0" -o "$BIN" macos/main.swift macos/tests.swift Core/*.swift \
    -framework Cocoa -framework Carbon
arch "-$ARCH" "$BIN"
