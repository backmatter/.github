#!/usr/bin/env bash
set -euo pipefail

if [[ "$GITHUB_REF" != refs/tags/v* ]]; then
  echo "::error::Crates are only published from a tag"
  exit 1
fi
version="${GITHUB_REF_NAME#v}"
read -ra names <<<"$CRATES"
for crate in "${names[@]}"; do
  status="$(
    curl --silent --show-error \
      --user-agent "$crate-release/$version" \
      --output /dev/null \
      --write-out '%{http_code}' \
      "https://crates.io/api/v1/crates/$crate/$version"
  )"
  case "$status" in
    200) echo "$crate $version already exists; skipping" ;;
    404) cargo publish --package "$crate" --locked ;;
    *)
      echo "::error::crates.io returned HTTP $status for $crate $version"
      exit 1
      ;;
  esac
done
