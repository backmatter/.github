#!/usr/bin/env bash
# Outside of a tag it checks the same, and nothing is published afterwards.
set -euo pipefail

version="$(cargo pkgid --package "$PACKAGE" | sed -E 's/.*[@#]([^@#]+)$/\1/')"
tag="v$version"
if [[ ! "$tag" =~ ^v[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "::error::$PACKAGE has the version $version, which is no release"
  exit 1
fi
if [[ "$GITHUB_REF" == refs/tags/* ]]; then
  if [[ "$GITHUB_REF_NAME" != "$tag" ]]; then
    echo "::error::The tag is $GITHUB_REF_NAME, but $PACKAGE has the version $version"
    exit 1
  fi
  git fetch --quiet origin main
  if ! git merge-base --is-ancestor "$GITHUB_SHA" FETCH_HEAD; then
    echo "::error::$tag is not on main"
    exit 1
  fi
fi
read -ra names <<<"$CRATES"
# Together, because one of them may need the new version of another, which
# crates.io does not have yet.
cargo publish --dry-run --locked "${names[@]/#/--package=}"
{
  echo "version=$version"
  echo "tag=$tag"
} >>"$GITHUB_OUTPUT"
