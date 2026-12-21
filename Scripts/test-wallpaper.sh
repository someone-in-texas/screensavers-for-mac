#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
export SCREENSAVERS_DISABLE_WALLPAPER=1
mkdir -p build/focused
printf 'enum BuildVersion { static let value = "%s" }\n' "$(cat VERSION)" > build/focused/BuildVersion.swift
sources=()
while IFS= read -r file; do sources+=("$file"); done < <(find Shared Savers -name '*.swift' ! -name '*View.swift' | sort)
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$(uname -m)-apple-macos14.6" -swift-version 5 -Onone -framework AppKit -framework ScreenSaver -framework CoreImage "${sources[@]}" build/focused/BuildVersion.swift Shared/SaverCore/SceneSaverView.swift CollectionApp/Wallpaper*.swift Tests/WallpaperTests.swift Tests/Wallpaper/ArtworkTests.swift Tests/Wallpaper/main.swift -o build/focused/wallpaper-tests
build/focused/wallpaper-tests
