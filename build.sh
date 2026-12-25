#!/bin/sh
# Runs the tests, then builds a universal "build/DS4 Dimmer.app" plus a zip and checksum for release.
set -e
cd "$(dirname "$0")"
APP="build/DS4 Dimmer.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
swiftc Sources/LightReport.swift Sources/Flashy.swift Sources/Battery.swift Sources/MusicMeter.swift Tests/main.swift -o build/tests
build/tests

compile() {
    swiftc -O -parse-as-library -target "$1-apple-macos13.0" Sources/*.swift -o "build/$1"
}
compile arm64 & ARM=$!
compile x86_64 & INTEL=$!
wait $ARM
wait $INTEL
lipo -create build/arm64 build/x86_64 -output "$APP/Contents/MacOS/DS4Dimmer"
cp Info.plist "$APP/Contents/"
cp Icon/AppIcon.icns "$APP/Contents/Resources/"

# Sandbox: no network or file access, only USB and Bluetooth devices.
# Hardened runtime: other programs can't inject code.
codesign --force --sign - --options runtime --entitlements App.entitlements "$APP"

ditto -c -k --norsrc --keepParent "$APP" build/DS4-Dimmer.zip
(cd build && shasum -a 256 DS4-Dimmer.zip > DS4-Dimmer.zip.sha256)
echo "Built $APP and build/DS4-Dimmer.zip"
