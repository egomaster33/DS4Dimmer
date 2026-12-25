#!/bin/sh
# Runs the tests, then builds "build/DS4 Dimmer.app".
set -e
cd "$(dirname "$0")"
APP="build/DS4 Dimmer.app"
rm -rf build
mkdir -p "$APP/Contents/MacOS"
swiftc Sources/LightReport.swift Tests/main.swift -o build/tests
build/tests
swiftc -O -parse-as-library -target "$(uname -m)-apple-macos13.0" Sources/*.swift -o "$APP/Contents/MacOS/DS4Dimmer"
cp Info.plist "$APP/Contents/"
codesign --force --sign - "$APP"
echo "Built $APP"
