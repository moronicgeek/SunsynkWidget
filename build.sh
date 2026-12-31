#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .build
# Use the checked-in project on CI. Regenerate with xcodegen after editing project.yml.
xcodebuild -project SunsynkWidget.xcodeproj -scheme Sunsynk -configuration Release \
  -derivedDataPath .build/DerivedData -destination 'generic/platform=macOS' \
  ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO build > .build/build.log 2>&1 || {
  tail -80 .build/build.log >&2
  exit 1
}
app=.build/DerivedData/Build/Products/Release/Sunsynk.app
icon=$(plutil -extract CFBundleIconFile raw "$app/Contents/Info.plist")
test -s "$app/Contents/Resources/${icon%.icns}.icns"
codesign --verify --strict --deep "$app"
for arch in arm64 x86_64; do
  lipo "$app/Contents/MacOS/Sunsynk" -verify_arch "$arch"
  lipo "$app/Contents/PlugIns/SunsynkWidgetExtension.appex/Contents/MacOS/SunsynkWidgetExtension" -verify_arch "$arch"
done
echo "$PWD/$app"
