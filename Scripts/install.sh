#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${SKIP_BUILD:-0}" == 1 ]] || Scripts/build.sh
# Reuse the validated public installer's preflight, staging and rollback.
source ./install.sh
trap cleanup EXIT
work=$(mktemp -d "${TMPDIR:-/tmp}/screensavers-local.XXXXXX")
mkdir "$work/products"
for ((i=0; i<${#NAMES[@]}; i++)); do
    name=$(bundle_name "$i")
    ditto "build/products/$name" "$work/products/$name"
done
validate_bundles "$work/products" "$(cat VERSION)"
install_bundles "$work/products" "$HOME/Library/Screen Savers" "$HOME/Applications"
echo 'Installed savers and Screensavers for Mac.app for local review. Preferences are retained.'
echo 'Quit and reopen System Settings after updates. Use the collection app for previews and Options.'
