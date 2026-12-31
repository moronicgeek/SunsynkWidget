#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
source Scripts/identity.sh
[[ "${GITHUB_ACTIONS:-}" == true && "${GITHUB_REPOSITORY:-}" == moronicgeek/SunsynkWidget ]]
[[ "${RELEASE_TAG:-}" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
case "$GITHUB_EVENT_NAME:$GITHUB_REF" in
  "push:refs/tags/$RELEASE_TAG"|workflow_dispatch:refs/heads/main) ;;
  *) exit 1 ;;
esac
missing=0
for name in CSC_LINK CSC_KEY_PASSWORD APPLE_API_KEY_ID APPLE_API_ISSUER APPLE_API_KEY_P8; do
  if [[ -z "${!name:-}" ]]; then
    echo "::error::Missing release environment secret $name"
    missing=1
  fi
done
test "$missing" = 0

umask 077
dir=$(mktemp -d "$RUNNER_TEMP/sunsynk-signing.XXXXXX")
keychain="$dir/signing.keychain-db"
cleanup() {
  security delete-keychain "$keychain" 2>/dev/null || true
  rm -rf "$dir"
}
trap cleanup EXIT
password=$(openssl rand -hex 32)
security create-keychain -p "$password" "$keychain"
security set-keychain-settings -lut 3600 "$keychain"
security unlock-keychain -p "$password" "$keychain"
printf '%s' "$CSC_LINK" | base64 -D > "$dir/certificate.p12"
security import "$dir/certificate.p12" -k "$keychain" -P "$CSC_KEY_PASSWORD" -f pkcs12 -T /usr/bin/codesign
security set-key-partition-list -S apple-tool:,apple:,codesign: -s -k "$password" "$keychain" >/dev/null
security list-keychains -d user -s "$keychain"
security find-identity -v -p codesigning "$keychain" | grep -F "$identity" | grep 'Developer ID Application' >/dev/null || {
  echo "::error::The certificate does not match the pinned Developer ID Application identity."
  exit 1
}
printf '%s' "$APPLE_API_KEY_P8" > "$dir/notary.p8"
xcrun notarytool store-credentials sunsynk-release --keychain "$keychain" --key "$dir/notary.p8" \
  --key-id "$APPLE_API_KEY_ID" --issuer "$APPLE_API_ISSUER"
rm -f "$dir/certificate.p12" "$dir/notary.p8"
unset CSC_LINK CSC_KEY_PASSWORD APPLE_API_KEY_ID APPLE_API_ISSUER APPLE_API_KEY_P8 password
umask 022
SUNSYNK_SIGN_KEYCHAIN="$keychain" SUNSYNK_NOTARY_PROFILE=sunsynk-release Scripts/package.sh "$RELEASE_TAG"
