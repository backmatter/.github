#!/usr/bin/env bash
set -euo pipefail

if [[ "$GITHUB_REF" != refs/tags/v* ]]; then
  echo "::error::A release is only published from a tag"
  exit 1
fi
tag="$GITHUB_REF_NAME"
# Where nothing has made the draft yet, its text comes from the changelog.
if ! gh release view "$tag" >/dev/null 2>&1; then
  notes="$(awk -v version="${tag#v}" '
    index($0, "## [" version "]") == 1 { found = 1; next }
    /^## \[/ { found = 0 }
    found && (text || NF) { text = 1; print }
  ' CHANGELOG.md)"
  if [[ -z "$notes" ]]; then
    echo "::error::CHANGELOG.md has no entry for ${tag#v}"
    exit 1
  fi
  gh release create "$tag" --draft --verify-tag --title "$tag" --notes "$notes"
fi
gh release upload "$tag" "$RELEASE"/* --clobber
gh release edit "$tag" --draft=false --latest
