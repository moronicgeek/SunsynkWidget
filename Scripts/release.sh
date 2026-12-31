#!/bin/bash
# Convenience wrapper. The release runs entirely on GitHub.
set -euo pipefail
tag="${1:?Usage: Scripts/release.sh vX.Y.Z}"
[[ "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "Use vX.Y.Z" >&2; exit 1; }
gh workflow run release.yml --repo moronicgeek/SunsynkWidget --ref main -f "version=$tag"
