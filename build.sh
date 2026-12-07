#!/bin/zsh
set -eu
cd "${0:A:h}"
if [[ -f developer_docs/iranian_observances_1406.xlsx && -f scripts/import_observances.py ]]; then
    python3 scripts/import_observances.py
fi
mkdir -p build/module-cache
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
plugins="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins"

sparkle_version="2.10.1"
sparkle_archive="build/Sparkle-${sparkle_version}.tar.xz"
sparkle_sha256="1a856d2a9edb8e628de88121d7be04cf0e2167f8641650b78fca00b14244cf27"
sparkle_dir="build/Sparkle-${sparkle_version}"

if [[ ! -f "$sparkle_archive" ]]; then
    curl -fLsS "https://github.com/sparkle-project/Sparkle/releases/download/${sparkle_version}/Sparkle-${sparkle_version}.tar.xz" -o "${sparkle_archive}.tmp"
    mv "${sparkle_archive}.tmp" "$sparkle_archive"
fi
echo "${sparkle_sha256}  ${sparkle_archive}" | shasum -a 256 -c - >/dev/null
if [[ ! -d "$sparkle_dir/Sparkle.framework" ]]; then
    mkdir -p "$sparkle_dir"
    tar -xf "$sparkle_archive" -C "$sparkle_dir"
fi

stage=$(mktemp -d "$PWD/build/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/DalCalendar.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources" "$app/Frameworks"
cp -R Resources/. "$app/Resources/"
cp Info.plist "$app/"
ditto "$sparkle_dir/Sparkle.framework" "$app/Frameworks/Sparkle.framework"

if [[ -n "${DAL_UPDATE_FEED:-}" ]]; then
    /usr/libexec/PlistBuddy -c "Delete :SUFeedURL" "$app/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Add :SUFeedURL string $DAL_UPDATE_FEED" "$app/Info.plist"
fi
if [[ -n "${DAL_UPDATE_PUBLIC_KEY:-}" ]]; then
    python3 -c 'import os,base64; assert len(base64.b64decode(os.environ["DAL_UPDATE_PUBLIC_KEY"],validate=True)) == 32'
    /usr/libexec/PlistBuddy -c "Delete :SUPublicEDKey" "$app/Info.plist" 2>/dev/null || true
    /usr/libexec/PlistBuddy -c "Add :SUPublicEDKey string $DAL_UPDATE_PUBLIC_KEY" "$app/Info.plist"
fi

xcrun swiftc \
    -D DAL_SPARKLE \
    -F "$sparkle_dir" \
    -framework Sparkle \
    -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -plugin-path "$plugins" \
    -parse-as-library \
    -module-cache-path build/module-cache \
    -O \
    -target arm64-apple-macos27.0 \
    Sources/*.swift \
    -o "$app/MacOS/DalCalendar"

sign_identity="${CODESIGN_IDENTITY:-DalCalendar Code Signing}"
if [[ "$sign_identity" != "-" ]] && ! security find-identity -p codesigning 2>/dev/null | grep -Fq "\"$sign_identity\""; then
    echo "warning: signing identity \"$sign_identity\" not found in Keychain; falling back to ad-hoc signing (Calendar/Reminders permissions will reset across updates)" >&2
    sign_identity="-"
fi

sign_args=(--force --sign "$sign_identity" --timestamp=none)
sparkle_v="$app/Frameworks/Sparkle.framework/Versions/B"
codesign "${sign_args[@]}" "$sparkle_v/XPCServices/Installer.xpc"
codesign "${sign_args[@]}" "$sparkle_v/XPCServices/Downloader.xpc"
codesign "${sign_args[@]}" "$sparkle_v/Autoupdate"
codesign "${sign_args[@]}" "$sparkle_v/Updater.app"
codesign "${sign_args[@]}" "$app/Frameworks/Sparkle.framework"
codesign "${sign_args[@]}" "$stage/DalCalendar.app"
if ! verify_out=$(codesign --verify --deep --strict "$stage/DalCalendar.app" 2>&1); then
    if [[ "$sign_identity" != "-" && "$verify_out" == *"CSSMERR_TP_NOT_TRUSTED"* ]]; then
        echo "note: self-signed root \"$sign_identity\" is not in the system trust store; skipping root trust check" >&2
        codesign -dvv "$stage/DalCalendar.app" 2>&1 | grep -Fq "Authority=$sign_identity"
    else
        echo "$verify_out" >&2
        exit 1
    fi
fi

if [[ -d build/DalCalendar.app ]]; then mv build/DalCalendar.app "$stage/previous.app"; fi
mv "$stage/DalCalendar.app" build/DalCalendar.app || { [[ ! -d "$stage/previous.app" ]] || mv "$stage/previous.app" build/DalCalendar.app; exit 1; }

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
zip_name="DalCalendar-${version}-arm64.zip"
zip_path="build/$zip_name"
rm -f "$zip_path"
ditto -c -k --sequesterRsrc --keepParent build/DalCalendar.app "$zip_path"
(cd build && shasum -a 256 "$zip_name" > "${zip_name}.sha256")

dmg_name="DalCalendar-${version}-arm64.dmg"
dmg_path="build/$dmg_name"
dmg_stage="$stage/dmg"
mkdir -p "$dmg_stage"
ditto build/DalCalendar.app "$dmg_stage/DalCalendar.app"
ln -s /Applications "$dmg_stage/Applications"
cp Install.txt "$dmg_stage/install.txt"
rm -f "$dmg_path"
diskutil image create from --volumeName "DalCalendar" --format UDZO "$dmg_stage" "$dmg_path" >/dev/null
(cd build && shasum -a 256 "$dmg_name" > "${dmg_name}.sha256")

mkdir -p build/old
for artifact in build/DalCalendar-*.(dmg|dmg.sha256|zip|zip.sha256|sha256)(N); do
    base=${artifact:t}
    if [[ "$base" != "$dmg_name" && "$base" != "${dmg_name}.sha256" && "$base" != "$zip_name" && "$base" != "${zip_name}.sha256" ]]; then
        mv "$artifact" build/old/
    fi
done
