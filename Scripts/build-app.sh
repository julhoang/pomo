#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

configuration=release
install=yes
force=no
for argument in "$@"; do
    case "$argument" in
        debug|release) configuration="$argument" ;;
        --no-install) install=no ;;
        --force) force=yes ;;
        *) echo "Usage: $0 [release|debug] [--no-install | --force]" >&2; exit 2 ;;
    esac
done
if [[ "$force" == yes && ( "$configuration" != release || "$install" != yes ) ]]; then
    echo "--force requires a release install and cannot be combined with debug or --no-install." >&2
    exit 2
fi
SECONDS=0
swift build -c "$configuration" --product Pomo --disable-sandbox
binary_directory="$(swift build -c "$configuration" --show-bin-path)"
app="dist/Pomo.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary_directory/Pomo" "$app/Contents/MacOS/Pomo"
if [[ "$configuration" == "release" ]]; then
    # Keep debug builds intact; strip the packaged copy before signing.
    strip -S -x "$app/Contents/MacOS/Pomo"
fi
cp -R Sources/Pomo/Fonts "$app/Contents/Resources/"
cp Resources/AppIcon.icns "$app/Contents/Resources/"
cp Resources/Info.plist "$app/Contents/Info.plist"
python3 Scripts/generate-assets.py "$app/Contents/Resources"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "Built $PWD/$app"
python3 Scripts/performance.py "$configuration" --seconds "$SECONDS"

# Never launch the menu bar process from a build or test host.
if [[ "$configuration" == release && "$install" == yes ]]; then
    if [[ "$force" == yes ]]; then
        swift Scripts/install-app.swift --force
    else
        swift Scripts/install-app.swift
    fi
fi
