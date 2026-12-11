#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
ARCH="${ARCH:-$(uname -m)}"
[[ "$ARCH" == arm64 || "$ARCH" == x86_64 ]] || exit 1
app='build/products/Screensavers for Mac.app'
mkdir -p build/generated "$app/Contents/MacOS" "$app/Contents/Resources"
printf 'enum BuildVersion { static let value = "%s" }\n' "$(cat VERSION)" > build/generated/BuildVersion.swift
sources=()
while IFS= read -r file; do sources+=("$file"); done < <(find Shared Savers -name '*.swift' ! -name '*View.swift' | sort)
xcrun swiftc -sdk "$(xcrun --sdk macosx --show-sdk-path)" -target "$ARCH-apple-macos14.6" -swift-version 5 "${COLLECTION_OPTIMIZATION:--O}" -framework AppKit -framework ScreenSaver -framework CoreImage "${sources[@]}" Shared/SaverCore/SceneSaverView.swift build/generated/BuildVersion.swift CollectionApp/WallpaperController.swift CollectionApp/main.swift -o "$app/Contents/MacOS/ScreensaversForMac"
ditto Assets/StarterMaps "$app/Contents/Resources/StarterMaps"
cat > "$app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleName</key><string>Screensavers for Mac</string>
<key>CFBundleIdentifier</key><string>com.someoneintexas.screensavers.collection</string>
<key>CFBundleExecutable</key><string>ScreensaversForMac</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleShortVersionString</key><string>$(cat VERSION)</string>
<key>CFBundleVersion</key><string>$(cat VERSION)</string>
<key>LSMinimumSystemVersion</key><string>14.6</string>
<key>NSPrincipalClass</key><string>NSApplication</string>
<key>NSHighResolutionCapable</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"
