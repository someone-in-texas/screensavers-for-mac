#!/bin/bash
set -euo pipefail
for name in 'World Clock Room' 'City Drift' 'Voxel Cosmos' 'Paper Sky' 'Dapple' 'Flourish' 'Lattice' 'Strawberry Fields Forever' 'Good Research Takes Time' 'Years in Bloom' 'Diagonals' 'Collection Shuffle'; do
    target="$HOME/Library/Screen Savers/$name.saver"
    [[ -d "$target" ]] || continue
    id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$target/Contents/Info.plist")
    case "$id" in
        com.someoneintexas.screensavers.worldclockroom|com.someoneintexas.screensavers.citydrift|com.someoneintexas.screensavers.voxelcosmos|com.someoneintexas.screensavers.papersky|com.someoneintexas.screensavers.dapple|com.someoneintexas.screensavers.flourish|com.someoneintexas.screensavers.lattice|com.someoneintexas.screensavers.strawberryfieldsforever|com.someoneintexas.screensavers.goodresearchtakestime|com.someoneintexas.screensavers.yearsinbloom|com.someoneintexas.screensavers.diagonals|com.someoneintexas.screensavers.collectionshuffle) rm -rf "$target" ;;
        *) echo "Refusing to remove unrelated bundle: $target" >&2; exit 1 ;;
    esac
done
target="$HOME/Applications/Screensavers for Mac.app"
if [[ -d "$target" && ! -L "$target" ]]; then
    id=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$target/Contents/Info.plist")
    [[ "$id" == com.someoneintexas.screensavers.collection ]] || { echo "Refusing unrelated app: $target" >&2; exit 1; }
    rm -rf "$target"
fi
echo 'Removed the twelve standard savers. Preferences and the tile cache are retained.'
