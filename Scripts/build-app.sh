#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

configuration="${1:-release}"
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
cp Resources/Info.plist "$app/Contents/Info.plist"
python3 Scripts/generate-assets.py "$app/Contents/Resources"
codesign --force --sign - "$app"
echo "Built $PWD/$app"
