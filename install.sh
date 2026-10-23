#!/bin/bash
# Download and install published bundles. No checkout or compiler is required.
set -euo pipefail

REPOSITORY=https://github.com/someone-in-texas/screensavers-for-mac
NAMES=('World Clock Room' 'City Drift' 'Voxel Cosmos' 'Paper Sky' 'Dapple' 'Flourish' 'Lattice' 'Strawberry Fields Forever' 'Good Research Takes Time' 'Years in Bloom' 'Diagonals' 'Collection Shuffle' 'Screensavers for Mac')
IDS=(worldclockroom citydrift voxelcosmos papersky dapple flourish lattice strawberryfieldsforever goodresearchtakestime yearsinbloom diagonals collectionshuffle collection)
transactions=()
destinations=()
work=''
transaction=''
destination=''
committed=0
touched=()
had_old=()
selected=()

fail() { echo "Error: $*" >&2; exit 1; }
usage() {
    cat <<'EOF'
Usage: bash install.sh [--version VERSION] [--verify-only]

Downloads the latest published stable release, or a specific version (e.g. 0.8.1).
Installs its screen savers and optional collection preview app for the current user, replacing matching collection
bundles while preserving settings and cached maps. The preview app goes in ~/Applications. Requires Apple Silicon and
macOS 14.6+. No sudo, Homebrew, Git, or developer tools required.

  --version VERSION  Install this release instead of the latest (v prefix optional).
  --verify-only      Download and validate without installing anything.
  --help             Show this help.

Quit System Settings and stop any running screen saver before installing.
Commonplace and Screensavers AI Helper use the separate install-ai.sh installer.
Neither is installed by this script. This does not change Gatekeeper settings
or remove quarantine attributes. Releases may be ad-hoc signed, not notarized.
EOF
}

bundle_name() {
    local extension=saver
    [[ "${IDS[$1]}" != collection ]] || extension=app
    printf '%s.%s' "${NAMES[$1]}" "$extension"
}

cleanup() {
    local status=$? position i name stage dest recovery_failed=0
    trap - EXIT INT TERM
    if [[ "$committed" == 0 ]]; then
        for ((position=${#touched[@]}-1; position>=0; position--)); do
            i=${touched[$position]}; name=$(bundle_name "$i"); stage=${transactions[$i]}; dest=${destinations[$i]}
            if [[ -e "$stage/old/$name" ]]; then
                rm -rf "$dest/$name" && mv "$stage/old/$name" "$dest/$name" || recovery_failed=1
            elif [[ "${had_old[$i]}" == 0 && ! -e "$stage/new/$name" ]]; then
                rm -rf "$dest/$name" || recovery_failed=1
            fi
        done
    fi
    if [[ "$recovery_failed" == 1 ]]; then
        echo "Restore failed. Previous bundles remain in: ${transactions[*]}" >&2; status=1
    elif (( ${#transactions[@]} > 0 )); then
        for stage in "${transactions[@]}"; do rm -rf "$stage"; done
    fi
    [[ -z "$work" ]] || rm -rf "$work"
    exit "$status"
}

fetch() {
    curl --fail --location --show-error --silent --retry 3 \
        --connect-timeout 20 --max-time 600 --proto '=https' --proto-redir '=https' "$@"
}

check_platform() {
    [[ "$(uname -s)" == Darwin ]] || fail 'This installer requires macOS.'
    [[ "$(/usr/sbin/sysctl -n hw.optional.arm64 2>/dev/null || true)" == 1 ]] || fail 'Published bundles require Apple Silicon.'
    local os major minor
    os=$(/usr/bin/sw_vers -productVersion)
    major=${os%%.*}; minor=${os#*.}; minor=${minor%%.*}
    (( major > 14 || (major == 14 && minor >= 6) )) || fail 'macOS 14.6 or later is required.'
    [[ "$EUID" != 0 ]] || fail 'Run as your normal user, without sudo.'
}

verify_archive() {
    local archive=$1 manifest=$2 asset=$3 expected actual entry
    expected=$(awk -v name="$asset" '$2 == name {print $1}' "$manifest")
    [[ "$expected" =~ ^[[:xdigit:]]{64}$ ]] || fail "Missing or ambiguous checksum for $asset."
    actual=$(shasum -a 256 "$archive"); actual=${actual%% *}
    [[ "$actual" == "$expected" ]] || fail 'Download checksum mismatch; nothing installed.'
    # Reject links and paths that could escape the extraction directory.
    zipinfo -1 "$archive" > "$work/entries"
    while IFS= read -r entry; do
        case "$entry" in
            /*|../*|*/../*|*/..|..|*\\*) fail 'Unsafe path in release ZIP.' ;;
        esac
    done < "$work/entries"
    zipinfo -l "$archive" > "$work/zip-details"
    if awk 'substr($1,1,1) == "l" {found=1} END {exit !found}' "$work/zip-details"; then
        fail 'Unexpected symbolic link in release ZIP.'
    fi
}

validate_bundles() {
    local source=$1 version=$2 i bundle plist executable identifier actual_version architecture expected_type count=0
    selected=()
    for ((i=0; i<${#NAMES[@]}; i++)); do
        bundle="$source/$(bundle_name "$i")"
        [[ -e "$bundle" ]] || continue
        plist="$bundle/Contents/Info.plist"
        identifier=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$plist")
        [[ "$identifier" == "com.someoneintexas.screensavers.${IDS[$i]}" ]] || fail "Unexpected bundle identifier: $bundle"
        actual_version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$plist")
        [[ "$actual_version" == "$version" ]] || fail "Unexpected bundle version: $bundle"
        executable=$(/usr/libexec/PlistBuddy -c 'Print CFBundleExecutable' "$plist")
        [[ -n "$executable" && "$executable" != */* && "$executable" != . && "$executable" != .. ]] || fail 'Invalid bundle executable.'
        [[ -x "$bundle/Contents/MacOS/$executable" ]] || fail "Missing executable: $bundle"
        /usr/bin/codesign --verify --strict "$bundle"
        # /usr/bin/lipo is a developer-tools shim on a clean Mac; file is standalone.
        architecture=$(/usr/bin/file -b "$bundle/Contents/MacOS/$executable")
        expected_type=bundle; [[ "${IDS[$i]}" != collection ]] || expected_type=executable
        [[ "$architecture" == "Mach-O 64-bit $expected_type arm64" || "$architecture" == *"[arm64:Mach-O 64-bit $expected_type arm64]"* ]] || fail "Expected an arm64 $expected_type: $bundle"
        selected+=("$i")
    done
    # Older releases may contain fewer savers, but never silently ignore unknown ones.
    for bundle in "$source"/*.saver "$source"/*.app; do
        [[ -e "$bundle" ]] || continue
        count=$((count+1))
    done
    (( count > 0 && count == ${#selected[@]} )) || fail 'Release contains missing or unrecognized screen savers.'
}

# Called only for selected, identity-checked bundles. Version metadata may be
# damaged even when the bundle identity is valid; never fail a repair for that.
installation_outcome() {
    local target=$1 replacement=$2 name=$3 old='none' new outcome='Installed'
    new=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$replacement/Contents/Info.plist")
    if [[ -e "$target" ]]; then
        old=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$target/Contents/Info.plist" 2>/dev/null) || old='unknown'
        [[ "$old" =~ ^[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || old='unknown'
        if [[ "$old" == "$new" ]]; then outcome='Reinstalled'; else outcome='Updated'; fi
        if [[ "$old" != unknown && "$old" != "$new" ]]; then
            # Compare numeric components without relying on developer tools or sort -V.
            local -a before after
            local part a b
            IFS=. read -r -a before <<< "$old"
            IFS=. read -r -a after <<< "$new"
            for part in 0 1 2 3; do
                a=${before[$part]:-0}; b=${after[$part]:-0}
                # Avoid shell integer overflow from malformed metadata.
                if (( ${#a} > 8 || ${#b} > 8 )); then break; fi
                if (( 10#$b > 10#$a )); then outcome='Upgraded'; break; fi
                if (( 10#$b < 10#$a )); then outcome='Downgraded'; break; fi
            done
        fi
    fi
    printf '%s %s: %s -> %s\n' "$outcome" "$name" "$old" "$new"
}

install_bundles() {
    local source=$1 saver_destination=$2 app_destination=${3:-"$HOME/Applications"} i name target identifier stage dest
    local -a outcomes=()
    for i in "${selected[@]}"; do
        dest=$saver_destination; [[ "${IDS[$i]}" != collection ]] || dest=$app_destination
        destinations[$i]=$dest; name=$(bundle_name "$i"); target="$dest/$name"
        [[ ! -L "$dest" && ! -L "$target" ]] || fail "Refusing to replace a symbolic link: $target"
        if [[ -e "$target" ]]; then
            identifier=$(/usr/libexec/PlistBuddy -c 'Print CFBundleIdentifier' "$target/Contents/Info.plist")
            [[ "$identifier" == "com.someoneintexas.screensavers.${IDS[$i]}" ]] || fail "Refusing to replace unrelated bundle: $target"
        fi
    done
    for i in "${selected[@]}"; do
        dest=${destinations[$i]}; name=$(bundle_name "$i")
        outcomes+=("$(installation_outcome "$dest/$name" "$source/$name" "${NAMES[$i]}")")
        mkdir -p "$dest"; stage=$(mktemp -d "$dest/.screensavers-install.XXXXXX"); transactions[$i]=$stage
        mkdir "$stage/new" "$stage/old"
        ditto "$source/$name" "$stage/new/$name"
        /usr/bin/codesign --verify --strict "$stage/new/$name"
    done
    for i in "${selected[@]}"; do
        dest=${destinations[$i]}; name=$(bundle_name "$i"); stage=${transactions[$i]}; touched+=("$i")
        if [[ -e "$dest/$name" ]]; then had_old[$i]=1; mv "$dest/$name" "$stage/old/$name"; else had_old[$i]=0; fi
        mv "$stage/new/$name" "$dest/$name"
    done
    committed=1
    printf '%s\n' "${outcomes[@]}"
}

main() {
    local version='' verify_only=0 latest tag asset base
    while (( $# )); do
        case "$1" in
            --version) (( $# >= 2 )) || fail '--version needs a value.'; version=${2#v}; shift 2 ;;
            --verify-only) verify_only=1; shift ;;
            --help|-h) usage; return ;;
            *) fail "Unknown argument: $1 (use --help)." ;;
        esac
    done
    [[ -z "$version" || "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail 'Expected a stable version such as 0.8.1.'
    check_platform
    trap cleanup EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM
    work=$(mktemp -d "${TMPDIR:-/tmp}/screensavers-download.XXXXXX")
    if [[ -z "$version" ]]; then
        echo 'Finding the latest published release…'
        latest=$(fetch --output /dev/null --write-out '%{url_effective}' "$REPOSITORY/releases/latest")
        [[ "$latest" == "$REPOSITORY/releases/tag/"* ]] || fail 'Could not resolve the latest release.'
        tag=${latest##*/}; version=${tag#v}
        [[ "$tag" == v* && "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || fail 'Latest release has an unexpected version.'
    fi
    tag="v$version"
    asset="ScreensaversForMac-$tag-arm64.zip"
    base="$REPOSITORY/releases/download/$tag"
    echo "Downloading ${tag}..."
    fetch --output "$work/$asset" "$base/$asset"
    fetch --output "$work/SHA256SUMS" "$base/SHA256SUMS"
    verify_archive "$work/$asset" "$work/SHA256SUMS" "$asset"
    mkdir "$work/extracted"
    unzip -q "$work/$asset" -d "$work/extracted"
    validate_bundles "$work/extracted" "$version"
    local saver_count=0
    for i in "${selected[@]}"; do [[ "${IDS[$i]}" == collection ]] || saver_count=$((saver_count+1)); done
    echo "Verified $saver_count savers from $tag (checksum, bundle identities, signatures, and architecture)."
    echo 'Signature verification checks integrity; it does not establish Apple notarization.'
    if [[ "$verify_only" == 1 ]]; then
        echo 'Verification complete. Nothing installed.'
        return
    fi
    install_bundles "$work/extracted" "$HOME/Library/Screen Savers"
    echo "Installed $tag for this user. Preferences and cached maps are retained."
    echo 'Quit and reopen System Settings > Wallpaper > Screen Saver (or Screen Saver on older macOS).'
    echo 'If an older version is still running, log out and back in to reload the saver host.'
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
    main "$@"
fi
