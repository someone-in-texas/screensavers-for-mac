#!/bin/bash
# Production sources, disposable preferences; no saver build/install required.
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/focused
printf 'enum BuildVersion { static let value = "%s" }\n' "$(cat VERSION)" > build/focused/BuildVersion.swift
SOURCES=()
while IFS= read -r file; do SOURCES+=("$file"); done < <(find Shared Savers -name '*.swift' ! -name '*View.swift' | sort)
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macos14.6" -swift-version 5 -Onone -framework AppKit -framework ScreenSaver -framework CoreImage "${SOURCES[@]}" build/focused/BuildVersion.swift Tests/VersionOneTests.swift Tests/ConfigurationTestLookup.swift Tests/ResourceSoakTests.swift Tests/SettingsRecoveryTests.swift Tests/ConfigurationTests.swift Tests/Focused/main.swift -o build/focused/options-tests
if build/focused/options-tests "$@"; then
    :
else
    test_status=$?
    if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
        shopt -s nullglob
        for report in "$HOME"/Library/Logs/DiagnosticReports/options-tests*.ips "$HOME"/Library/Logs/DiagnosticReports/options-tests*.crash; do
            cat "$report" || true
        done
    fi
    exit "$test_status"
fi
