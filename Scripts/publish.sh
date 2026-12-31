#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
[[ "${GITHUB_ACTIONS:-}" == true && "${GITHUB_REPOSITORY:-}" == moronicgeek/SunsynkWidget ]]
tag="${RELEASE_TAG:?Missing release tag}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]
[[ "$GITHUB_SHA" == "$(git rev-parse HEAD)" ]]
export GH_REPO="$GITHUB_REPOSITORY"
test "$(gh api "repos/$GH_REPO/commits/main" --jq .sha)" = "$GITHUB_SHA"
# A manually requested release may have no tag yet. Never retarget an existing tag.
tag_sha=$(gh api "repos/$GH_REPO/git/matching-refs/tags/$tag" --jq ".[] | select(.ref == \"refs/tags/$tag\") | .object.sha")
if [[ -n "$tag_sha" ]]; then
  test "$(gh api "repos/$GH_REPO/commits/$tag" --jq .sha)" = "$GITHUB_SHA"
fi
zip="Sunsynk-$tag-universal.zip"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
title="Sunsynk for Mac $tag"
cat > "$tmp/notes.md" <<EOF
Download **$zip** for Apple silicon or Intel Macs running macOS 14 or later. The app and widget are Developer ID signed and Apple notarized.

Unzip Sunsynk, move it to Applications and open it. Allow Local Network access and connect to your E-Linter logger. Right-click the desktop, choose **Edit Widgets** and search for **Sunsynk**.

Leave Sunsynk running in the menu bar for updates. The app reads local telemetry every 20 seconds by default. macOS controls the widget refresh schedule.

[Compatibility and battery reporting](https://github.com/$GH_REPO/blob/$GITHUB_SHA/README.md#readings)
EOF
if gh release view "$tag" --json isDraft,assets,targetCommitish > "$tmp/existing.json"; then
  # Reuse the initial empty draft or retry an interrupted upload of the same commit.
  jq -e --arg sha "$GITHUB_SHA" --arg zip "$zip" '
    .isDraft and ((.assets | length) == 0 or
      (.targetCommitish == $sha and all(.assets[]; .name == $zip or .name == ($zip + ".sha256"))))
  ' "$tmp/existing.json" >/dev/null
  gh release edit "$tag" --target "$GITHUB_SHA" --title "$title" --notes-file "$tmp/notes.md"
else
  gh release create "$tag" --draft --target "$GITHUB_SHA" --title "$title" --notes-file "$tmp/notes.md"
fi
gh release view "$tag" --json isDraft,targetCommitish |
  jq -e --arg sha "$GITHUB_SHA" '.isDraft and .targetCommitish == $sha' >/dev/null
gh release upload "$tag" ".build/release/$zip" ".build/release/$zip.sha256" --clobber
gh release download "$tag" --dir "$tmp/download"
for file in "$zip" "$zip.sha256"; do
  cmp ".build/release/$file" "$tmp/download/$file"
done
gh release view "$tag" --json isDraft,targetCommitish,assets |
  jq -e --arg sha "$GITHUB_SHA" --arg zip "$zip" '
    .isDraft and .targetCommitish == $sha and
    ([.assets[].name] | sort) == [$zip, ($zip + ".sha256")]
  ' >/dev/null
gh release edit "$tag" --target "$GITHUB_SHA" --draft=false
test "$(gh api "repos/$GH_REPO/commits/$tag" --jq .sha)" = "$GITHUB_SHA"
