#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export SCREENSAVERS_DISABLE_WALLPAPER=1
Scripts/test-wallpaper.sh
python3 Scripts/check-installation.py
python3 Tests/ReleaseInstallerTests.py
[[ -f build/generated/BuildVersion.swift ]] || Scripts/build.sh
SOURCES=()
while IFS= read -r file; do SOURCES+=("$file"); done < <(find Shared Savers -name '*.swift' ! -name '*View.swift' | sort)
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macos14.6" -swift-version 5 -O -framework AppKit -framework ScreenSaver -framework CoreImage "${SOURCES[@]}" build/generated/BuildVersion.swift Tests/VectorTests.swift Tests/CosmosTests.swift Tests/PaperSkyTests.swift Tests/DappleTests.swift Tests/FlourishTests.swift Tests/LatticeTests.swift Tests/ContemplativeTests.swift Tests/FineArtTests.swift Tests/NewSaverTests.swift Tests/VersionOneTests.swift Tests/ConfigurationTestLookup.swift Tests/ResourceSoakTests.swift Tests/SettingsRecoveryTests.swift Tests/ConfigurationTests.swift Tests/main.swift -o build/tests
if build/tests; then
    :
else
    test_status=$?
    # Only this disposable CI runner's test crash reports; never inspect the
    # maintainer's diagnostic reports or unrelated applications.
    if [[ "${GITHUB_ACTIONS:-}" == true ]]; then
        shopt -s nullglob
        for report in "$HOME"/Library/Logs/DiagnosticReports/tests*.ips "$HOME"/Library/Logs/DiagnosticReports/tests*.crash; do
            cat "$report" || true
        done
    fi
    exit "$test_status"
fi
build/products/PreviewHost.app/Contents/MacOS/PreviewHost --smoke
build/products/PreviewHost.app/Contents/MacOS/PreviewHost --launch-smoke
build/products/PreviewHost.app/Contents/MacOS/PreviewHost --launch-smoke --force-preview-timer

"build/products/Screensavers for Mac.app/Contents/MacOS/ScreensaversForMac" --smoke

Scripts/test-ai-helper.sh
python3 Scripts/test-scaffold.py
