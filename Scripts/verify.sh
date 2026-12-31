#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/identity.sh
tag="${1:?Expected a vX.Y.Z tag}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
variant=""
case "${2:-release}" in
  release) ;;
  signed-test) variant=-signed-unnotarized ;;
  *) exit 1 ;;
esac
dir=".build/release"
zip="Sunsynk-$tag-universal$variant.zip"
(cd "$dir" && test "$(shasum -a 256 "$zip")" = "$(cat "$zip.sha256")")
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
ditto -x -k "$dir/$zip" "$tmp"
app="$tmp/Sunsynk.app"
widget="$app/Contents/PlugIns/SunsynkWidgetExtension.appex"
verify_bundle() {
  local bundle="$1" id="$2" binary="$3"
  local plist="$bundle/Contents/Info.plist"
  test "$(plutil -extract CFBundleShortVersionString raw "$plist")" = "${tag#v}"
  test "$(plutil -extract CFBundleIdentifier raw "$plist")" = "$id"
  for arch in arm64 x86_64; do
    lipo "$bundle/Contents/MacOS/$binary" -verify_arch "$arch"
  done
  codesign --verify --all-architectures --strict \
    -R="anchor apple generic and identifier \"$id\" and certificate leaf = H\"$identity\"" "$bundle"
}
verify_bundle "$widget" com.moronicgeek.sunsynk.widget SunsynkWidgetExtension
verify_bundle "$app" com.moronicgeek.sunsynk Sunsynk
codesign --verify --deep --strict "$app"
if [[ -z "$variant" ]]; then
  xcrun stapler validate "$app"
  syspolicy_check distribution "$app"
fi
echo "Verified $zip"
