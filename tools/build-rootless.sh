#!/bin/bash
# Build the native companion and package the already signed app.
set -euo pipefail
cd "$(dirname "$0")/.."
app="build/DerivedData/Build/Products/Release-iphoneos/SevenSeas.app"
[[ -x "$app/SevenSeas" ]] || { echo "Build and sign the iPhone app first." >&2; exit 1; }
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Info.plist")"
stage="$(mktemp -d "$PWD/build/rootless.XXXXXX")"
trap 'rm -rf "$stage"' EXIT
chmod 0755 "$stage"
root="$stage/var/jb"
dylibs="$root/Library/MobileSubstrate/DynamicLibraries"
daemon="$root/usr/libexec/sevenseasd"
mkdir -p "$root/usr/libexec" "$root/usr/bin" "$dylibs" "$root/Applications" "$root/Library/LaunchDaemons" "$stage/DEBIAN"
sdk="$(xcrun --sdk iphoneos --show-sdk-path)"
cc=(xcrun --sdk iphoneos clang -isysroot "$sdk" -Os -Wall -Werror=implicit-function-declaration -fblocks)
"${cc[@]}" -target arm64-apple-ios16.0 -fobjc-arc Backend/Controller.m Backend/AppleHotspot.m \
  -framework Foundation -framework CoreFoundation -o "$daemon"
"${cc[@]}" -target arm64-apple-ios16.0 -fobjc-arc Backend/ctl.m SevenSeas/Support/HotspotClient.m \
  -framework Foundation -o "$root/usr/bin/sevenseasctl"
for arch in arm64 arm64e; do
  "${cc[@]}" -target "$arch-apple-ios16.0" -dynamiclib -Wl,-install_name,@rpath/SevenSeasMIS.dylib \
    Backend/MISPolicy.c -o "$stage/hook-$arch"
done
xcrun lipo -create "$stage/hook-arm64" "$stage/hook-arm64e" -output "$dylibs/SevenSeasMIS.dylib"
rm "$stage/hook-arm64" "$stage/hook-arm64e"
ldid -SBackend/daemon.entitlements.plist "$daemon"
ldid -S "$root/usr/bin/sevenseasctl"
ldid -S "$dylibs/SevenSeasMIS.dylib"
install -m644 Backend/SevenSeasMIS.plist "$dylibs/SevenSeasMIS.plist"
install -m644 Backend/com.johnjailbreak.sevenseasd.plist "$root/Library/LaunchDaemons/"
cp -R "$app" "$root/Applications/SevenSeas.app"
touch "$root/Applications/SevenSeas.app/RootlessInstall"
for script in postinst prerm postrm; do install -m755 "Backend/package/$script" "$stage/DEBIAN/$script"; done
sed "s/@VERSION@/$version/" Backend/package/control > "$stage/DEBIAN/control"
COPYFILE_DISABLE=1 dpkg-deb --root-owner-group -Zgzip --build "$stage" build/SevenSeas.deb
dpkg-deb --info build/SevenSeas.deb
