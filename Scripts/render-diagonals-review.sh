#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/diagonals
sources=()
while IFS= read -r file; do sources+=("$file"); done < <(find Shared Savers -name '*.swift' ! -name '*View.swift' | sort)
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macos14.6" -swift-version 5 -Onone -framework AppKit -framework ScreenSaver -framework CoreImage "${sources[@]}" build/generated/BuildVersion.swift Scripts/DiagonalReview/main.swift -o build/diagonals/review
build/diagonals/review "${1:-build/diagonals/round-1}" "${2:-}"
