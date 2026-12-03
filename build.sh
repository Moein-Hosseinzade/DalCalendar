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
xcrun swiftc -plugin-path "$plugins" -parse-as-library -module-cache-path build/module-cache -O -target arm64-apple-macos27.0 Sources/*.swift -o "$app/MacOS/DalCalendar"
codesign --force --sign "${CODESIGN_IDENTITY:--}" --timestamp=none "$stage/DalCalendar.app"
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
mkdir -p build/old
for artifact in build/DalCalendar-*.(dmg|dmg.sha256|zip|sha256)(N); do
    base=${artifact:t}
    if [[ "$base" != "$dmg_name" && "$base" != "${dmg_name}.sha256" ]]; then
        mv "$artifact" build/old/
    fi
done
