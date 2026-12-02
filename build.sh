#!/bin/zsh
set -eu
cd "${0:A:h}"
mkdir -p build/module-cache
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
plugins="$DEVELOPER_DIR/Platforms/MacOSX.platform/Developer/usr/lib/swift/host/plugins"
stage=$(mktemp -d "$PWD/build/stage.XXXXXX")
trap 'rm -rf "$stage"' EXIT
app="$stage/DalCalendar.app/Contents"
mkdir -p "$app/MacOS" "$app/Resources"
cp -R Resources/. "$app/Resources/"
cp Info.plist "$app/"
flags=()
if [[ -n "${DAL_UPDATE_FEED:-}" || -n "${DAL_UPDATE_PUBLIC_KEY:-}" ]]; then
    [[ "${DAL_UPDATE_FEED:-}" == https://* && -n "${DAL_UPDATE_PUBLIC_KEY:-}" ]] || { echo "Supply an HTTPS appcast and its Ed25519 public key."; exit 1; }
    python3 -c 'import os,base64; assert len(base64.b64decode(os.environ["DAL_UPDATE_PUBLIC_KEY"],validate=True)) == 32'
    package=build/Sparkle-2.10.1.zip
    if [[ ! -f "$package" ]]; then
        curl -fLsS 'https://github.com/sparkle-project/Sparkle/releases/download/2.10.1/Sparkle-for-Swift-Package-Manager.zip' -o "$stage/Sparkle.zip"
        mv "$stage/Sparkle.zip" "$package"
    fi
    echo "4c2e48a3e50ebcc2c88a58a4c7264a1a99c3c31857ce754357afb9cdb323022a  $package" | shasum -a 256 -c -
    ditto -x -k "$package" "$stage/dependency"
    framework=$(find "$stage/dependency" -name Sparkle.framework -type d | head -1)
    mkdir -p "$app/Frameworks"
    ditto "$framework" "$app/Frameworks/Sparkle.framework"
    flags=(-D DAL_SPARKLE -F "${framework:h}" -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks)
    plutil -insert SUFeedURL -string "$DAL_UPDATE_FEED" "$app/Info.plist"
    plutil -insert SUPublicEDKey -string "$DAL_UPDATE_PUBLIC_KEY" "$app/Info.plist"
fi
xcrun swiftc "${flags[@]}" -plugin-path "$plugins" -parse-as-library -module-cache-path build/module-cache -O -target arm64-apple-macos27.0 Sources/*.swift -o "$app/MacOS/DalCalendar"
codesign --force --sign - --timestamp=none "$stage/DalCalendar.app"
codesign --verify --deep --strict "$stage/DalCalendar.app"
if [[ -d build/DalCalendar.app ]]; then mv build/DalCalendar.app "$stage/previous.app"; fi
mv "$stage/DalCalendar.app" build/DalCalendar.app || { [[ ! -d "$stage/previous.app" ]] || mv "$stage/previous.app" build/DalCalendar.app; exit 1; }

version=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Info.plist)
build_num=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" Info.plist)
dmg_name="DalCalendar-${version}-build${build_num}.dmg"
dmg_path="build/$dmg_name"
dmg_stage="$stage/dmg"
mkdir -p "$dmg_stage"
cp -R build/DalCalendar.app "$dmg_stage/"
ln -s /Applications "$dmg_stage/Applications"
cp Install.txt "$dmg_stage/install.txt"
hdiutil create -volname "DalCalendar" -srcfolder "$dmg_stage" -ov -format UDZO "$dmg_path" >/dev/null
(cd build && shasum -a 256 "$dmg_name" > "${dmg_name}.sha256")
