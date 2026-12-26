#!/usr/bin/env bash
set -euo pipefail

while read -r path name; do
  [[ -z "$path" ]] || cp "$path" "$RELEASE/${name:-${path##*/}}"
done <<<"$FILES"
cd "$RELEASE"
# One list for everything takes the place of the sums from the single jobs.
find . -maxdepth 1 -type f \( -name '*.sha256' -o -name SHA256SUMS \) -delete
if [[ -z "$(find . -maxdepth 1 -type f)" ]]; then
  echo "::error::There is nothing to release"
  exit 1
fi
sums="$(find . -maxdepth 1 -type f -printf '%f\0' | sort -z | xargs -0 sha256sum)"
echo "$sums" >SHA256SUMS
cat SHA256SUMS
