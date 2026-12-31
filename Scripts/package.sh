#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/identity.sh
tag="${1:?Expected a vX.Y.Z tag}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || exit 1
profile="${SUNSYNK_NOTARY_PROFILE:-sunsynk-release}"
case "${2:-release}" in
  release) variant="" ;;
  signed-test) variant=-signed-unnotarized ;;
  *) exit 1 ;;
esac
if ! security find-identity -v -p codesigning | grep -F "$identity" | grep 'Developer ID Application' >/dev/null; then
  echo "The pinned Developer ID Application identity is missing from Keychain." >&2
  exit 1
fi
if [[ -z "${SUNSYNK_SIGN_KEYCHAIN:-}" ]]; then
  ./test.sh
  ./build.sh
fi
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app="$tmp/Sunsynk.app"
widget="$app/Contents/PlugIns/SunsynkWidgetExtension.appex"
ditto .build/DerivedData/Build/Products/Release/Sunsynk.app "$app"
build="${GITHUB_RUN_NUMBER:-$(git rev-list --count HEAD)}"
[[ "$build" =~ ^[0-9]+$ ]]
for bundle in "$widget" "$app"; do
  plutil -replace CFBundleShortVersionString -string "${tag#v}" "$bundle/Contents/Info.plist"
  plutil -replace CFBundleVersion -string "$build" "$bundle/Contents/Info.plist"
done
sign=(--force --sign "$identity" --timestamp --options runtime)
notary=(--keychain-profile "$profile")
if [[ -n "${SUNSYNK_SIGN_KEYCHAIN:-}" ]]; then
  sign+=(--keychain "$SUNSYNK_SIGN_KEYCHAIN")
  notary+=(--keychain "$SUNSYNK_SIGN_KEYCHAIN")
fi
codesign "${sign[@]}" --entitlements Widget/SunsynkWidget.entitlements "$widget"
codesign "${sign[@]}" "$app"
codesign --verify --deep --strict "$app"
if [[ -z "$variant" ]]; then
  ditto -c -k --keepParent "$app" "$tmp/submit.zip"
  xcrun notarytool submit "$tmp/submit.zip" "${notary[@]}" \
    --wait --timeout 30m --output-format json > "$tmp/result.json"
  cat "$tmp/result.json"
  test "$(plutil -extract status raw "$tmp/result.json")" = Accepted
  xcrun stapler staple "$app"
fi
zip="Sunsynk-$tag-universal$variant.zip"
mkdir -p .build/release
ditto -c -k --keepParent "$app" "$tmp/$zip"
mv "$tmp/$zip" ".build/release/$zip"
(cd .build/release && shasum -a 256 "$zip" > "$zip.sha256")
Scripts/verify.sh "$tag" "${2:-release}"
