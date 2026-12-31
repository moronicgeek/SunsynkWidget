#!/bin/bash
# Run on the signing Mac. No credentials or key material are uploaded to GitHub.
set -euo pipefail
cd "$(dirname "$0")/.."
tag="${1:?Usage: Scripts/release.sh vX.Y.Z}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Use vX.Y.Z" >&2; exit 1; }
repo=moronicgeek/SunsynkWidget
sha=$(git rev-parse HEAD)
test -z "$(git status --porcelain)" || { echo "Use a clean checkout." >&2; exit 1; }
test "$(gh api "repos/$repo/commits/main" --jq .sha)" = "$sha" || { echo "Push main first." >&2; exit 1; }
case "$(git remote get-url --push origin)" in
  "git@github.com:$repo.git"|"https://github.com/$repo.git"|"https://github.com/$repo") ;;
  *) echo "Check the origin push URL." >&2; exit 1 ;;
esac
test -z "$(git ls-remote --tags origin "refs/tags/$tag")" || { echo "Tag already exists." >&2; exit 1; }
xcrun notarytool history --keychain-profile "${SUNSYNK_NOTARY_PROFILE:-sunsynk-release}" --output-format json >/dev/null
Scripts/package.sh "$tag"
test "$(git rev-parse HEAD)" = "$sha"
test -z "$(git status --porcelain)"
zip=".build/release/Sunsynk-$tag-universal.zip"
gh release create "$tag" --repo "$repo" --draft --target "$sha" \
  --title "Sunsynk for Mac $tag" \
  --notes "Requires macOS 14 or later. Unzip Sunsynk, move it to Applications and open it. Allow Local Network access, then choose Edit Widgets on the desktop and search for Sunsynk. The same download runs on Apple silicon and Intel." \
  "$zip" "$zip.sha256"
git push origin "$sha:refs/tags/$tag"
