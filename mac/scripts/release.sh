#!/bin/bash
# Tests, builds and zips Ember for Mac for a GitHub release. Publishes nothing.
# Signed ad hoc on purpose: a personal development certificate would put its owner's email address in every copy.
set -euo pipefail
cd "$(dirname "$0")/.."
xcodegen generate -q
xcodebuild -project Ember.xcodeproj -scheme Ember -derivedDataPath build test -quiet
xcodebuild -project Ember.xcodeproj -scheme Ember -configuration Release -derivedDataPath build/rel \
  -destination 'generic/platform=macOS' CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM= build -quiet
app=build/rel/Build/Products/Release/Ember.app
version=$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' "$app/Contents/Info.plist")
codesign --verify --strict "$app"
mkdir -p build/release
zip="build/release/Ember-macOS-v$version.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"
lipo -archs "$app/Contents/MacOS/Ember"
shasum -a 256 "$zip"
