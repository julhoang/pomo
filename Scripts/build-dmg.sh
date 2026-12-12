#!/bin/bash
# Package the exact source tag, independently of local edits and dist/Pomo.app.
set -euo pipefail
cd "$(dirname "$0")/.."
fail() { echo "$*" >&2; exit 1; }
preview=no
if [[ ${1:-} == --preview ]]; then preview=yes; shift; fi
[[ $# == 1 && $1 =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || fail "Usage: $0 [--preview] vX.Y.Z"
version=${1#v}
commit=$(git rev-parse --verify "refs/tags/$1^{commit}")
name="Pomo-$version"
if [[ $preview == yes ]]; then
    name="$name-local-preview"
else
    : "${POMO_SIGN_IDENTITY:?Set POMO_SIGN_IDENTITY to your Developer ID Application certificate name}"
    : "${POMO_NOTARY_PROFILE:?Set POMO_NOTARY_PROFILE to your notarytool Keychain profile name}"
    [[ $POMO_SIGN_IDENTITY == "Developer ID Application: "* ]] || fail "Expected a Developer ID Application identity."
    identities=$(security find-identity -v -p codesigning)
    grep -Fq "\"$POMO_SIGN_IDENTITY\"" <<< "$identities" || fail "Signing identity unavailable."
    xcrun notarytool history --keychain-profile "$POMO_NOTARY_PROFILE" >/dev/null
fi

mkdir -p dist
work=$(mktemp -d "$PWD/dist/.dmg.XXXXXXXX")
mounted=no
cleanup() {
    if [[ $mounted == yes ]]; then
        hdiutil detach "$work/mount" || return
    fi
    rm -rf "$work"
}
trap cleanup EXIT
mkdir "$work/source" "$work/image" "$work/mount"
git archive "$commit" | tar -x -C "$work/source"
app="$work/image/Pomo.app"
dmg="$work/$name.dmg"
SECONDS=0
echo "Packaging $1 ($commit)"
(
    cd "$work/source"
    [[ $(plutil -extract CFBundleShortVersionString raw Resources/Info.plist) == "$version" ]] || fail "Tag and app versions differ."
    Scripts/build-app.sh --no-install
    case $(uname -m) in
        arm64) other=x86_64 ;;
        x86_64) other=arm64 ;;
        *) fail "Unsupported build host" ;;
    esac
    target="$other-apple-macosx13.0"
    swift build -c release --triple "$target" --product Pomo --disable-sandbox
    bin=$(swift build -c release --triple "$target" --show-bin-path)
    strip -S -x -o "$work/other" "$bin/Pomo"
    ditto dist/Pomo.app "$app"
    lipo -create dist/Pomo.app/Contents/MacOS/Pomo "$work/other" -output "$app/Contents/MacOS/Pomo"
)
notarize() {
    xcrun notarytool submit "$1" --keychain-profile "$POMO_NOTARY_PROFILE" --wait --output-format json > "$work/result.json"
    cat "$work/result.json"
    [[ $(plutil -extract status raw "$work/result.json") == Accepted ]] || fail "Notarization was not accepted."
    xcrun stapler staple "$2"
    xcrun stapler validate "$2"
}
if [[ $preview == yes ]]; then
    codesign --force --sign - "$app"
else
    codesign --force --options runtime --timestamp --sign "$POMO_SIGN_IDENTITY" "$app"
    ditto -c -k --keepParent "$app" "$work/Pomo.zip"
    notarize "$work/Pomo.zip" "$app"
fi
codesign --verify --strict --all-architectures "$app"
ln -s /Applications "$work/image/Applications"
hdiutil create -volname Pomo -srcfolder "$work/image" -format UDZO -fs HFS+ "$dmg"
if [[ $preview == no ]]; then
    codesign --timestamp --sign "$POMO_SIGN_IDENTITY" "$dmg"
    notarize "$dmg" "$dmg"
    codesign --verify --strict "$dmg"
    spctl --assess --type open --context context:primary-signature "$dmg"
fi
hdiutil verify "$dmg"
hdiutil attach -readonly -nobrowse -mountpoint "$work/mount" "$dmg"
mounted=yes
installed="$work/mount/Pomo.app"
[[ $(readlink "$work/mount/Applications") == /Applications ]] || fail "Missing Applications link."
codesign --verify --strict --all-architectures "$installed"
lipo "$installed/Contents/MacOS/Pomo" -verify_arch arm64 x86_64
"$installed/Contents/MacOS/Pomo" --smoke
if [[ $preview == no ]]; then
    xcrun stapler validate "$installed"
    spctl --assess --type execute "$installed"
fi
hdiutil detach "$work/mount"
mounted=no
mv "$dmg" "dist/$name.dmg"
(cd dist && shasum -a 256 "$name.dmg" > "$name.dmg.sha256")
echo "Verified dist/$name.dmg"
python3 Scripts/performance.py dmg --image "dist/$name.dmg" --tag "$1" --seconds "$SECONDS"
