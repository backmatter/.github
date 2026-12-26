#!/usr/bin/env bash
# Tries the scripts of the shared release steps with stand-ins for cargo, curl and gh.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "${work:?}"' EXIT
mkdir "$work/bin"
export PATH="$work/bin:$PATH" CALLS="$work/calls" GITHUB_OUTPUT="$work/output"
cat >"$work/bin/cargo" <<'S'
#!/usr/bin/env bash
if [[ "$1" == pkgid ]]; then echo "path+file:///x#tool@$VERSION"; else echo "cargo $*" >>"$CALLS"; fi
S
cat >"$work/bin/curl" <<'S'
#!/usr/bin/env bash
case "${*: -1}" in */there/*) echo 200 ;; */broken/*) echo 500 ;; *) echo 404 ;; esac
S
cat >"$work/bin/gh" <<'S'
#!/usr/bin/env bash
if [[ "$2" == view ]]; then [[ -n "${DRAFT:-}" ]]; else printf '%s|' gh "$@" >>"$CALLS"; echo >>"$CALLS"; fi
S
chmod +x "$work/bin/"*

expect() { # what, wanted, found
  if [[ "$2" != "$3" ]]; then
    printf 'FAIL: %s\nwanted: %s\nfound:  %s\n' "$1" "$2" "$3"
    exit 1
  fi
  echo "ok: $1"
}
refuses() { # what, command
  local what="$1"
  shift
  if "$@" >"$work/log" 2>&1; then echo "FAIL: $what went through"; exit 1; fi
  grep -q '^::error::' "$work/log" || { echo "FAIL: $what says nothing"; cat "$work/log"; exit 1; }
  echo "ok: refuses $what"
}
fresh() { : >"$CALLS"; : >"$GITHUB_OUTPUT"; }

# A repository with a release on main and one beside it.
git init --quiet --initial-branch main "$work/origin"
cd "$work/origin"
git config user.name test
git config user.email test@example.invalid
printf '# Changelog\n\n## [1.2.30](x) - later\n\nNot this.\n\n## [1.2.3](x) - today\n\n### Fixed\n- One\n\n## [1.2.2](x)\n\n- Old\n' >CHANGELOG.md
echo script >install.sh
git add .
git commit --quiet -m main
git checkout --quiet -b side
git commit --quiet --allow-empty -m side
git clone --quiet "$work/origin" "$work/clone"
cd "$work/clone"
on_main="$(git rev-parse origin/main)" beside="$(git rev-parse origin/side)"

export PACKAGE=tool CRATES="one two" VERSION=1.2.3 GITHUB_REF=refs/tags/v1.2.3 GITHUB_REF_NAME=v1.2.3 GITHUB_SHA="$on_main"
fresh
"$here/verify/verify.sh"
expect "a good tag" "version=1.2.3 tag=v1.2.3" "$(xargs <"$GITHUB_OUTPUT")"
expect "all crates are tried" "cargo publish --dry-run --package one --locked cargo publish --dry-run --package two --locked" "$(xargs <"$CALLS")"
refuses "a commit that is not on main" env GITHUB_SHA="$beside" "$here/verify/verify.sh"
refuses "another version" env VERSION=1.2.4 "$here/verify/verify.sh"
refuses "a preview" env VERSION=1.2.3-rc.1 "$here/verify/verify.sh"
env GITHUB_REF=refs/heads/side GITHUB_REF_NAME=side GITHUB_SHA="$beside" "$here/verify/verify.sh"
echo "ok: a branch can be tried"

fresh
CRATES="there one" "$here/crates/publish.sh" >/dev/null
expect "only what is new is published" "cargo publish --package one --locked" "$(cat "$CALLS")"
refuses "an answer that nobody understands" env CRATES=broken "$here/crates/publish.sh"
refuses "crates from a branch" env GITHUB_REF=refs/heads/main "$here/crates/publish.sh"

export RELEASE="$work/release"
mkdir "$RELEASE"
echo linux >"$RELEASE/b.tar.gz"
echo windows >"$RELEASE/a.zip"
echo wrong >"$RELEASE/a.zip.sha256"
FILES=$'install.sh\n  install.sh setup.sh\n' "$here/github/collect.sh" >/dev/null
expect "what goes along" "SHA256SUMS a.zip b.tar.gz install.sh setup.sh" "$(find "$RELEASE" -type f -printf '%f\n' | LC_ALL=C sort | xargs)"
(cd "$RELEASE" && sha256sum --check --quiet SHA256SUMS)
expect "everything has a sum" 4 "$(wc -l <"$RELEASE/SHA256SUMS")"
mkdir "$work/empty"
refuses "nothing" env RELEASE="$work/empty" FILES="" "$here/github/collect.sh"

fresh
"$here/github/publish.sh"
expect "the text from the changelog" $'gh|release|create|v1.2.3|--draft|--verify-tag|--title|v1.2.3|--notes|### Fixed\n- One|' "$(head -2 "$CALLS")"
expect "opened at the end" "gh|release|edit|v1.2.3|--draft=false|--latest|" "$(tail -1 "$CALLS")"
fresh
DRAFT=yes "$here/github/publish.sh"
expect "a draft keeps its text" 2 "$(wc -l <"$CALLS")"
refuses "a version without a text" env GITHUB_REF=refs/tags/v9.9.9 GITHUB_REF_NAME=v9.9.9 "$here/github/publish.sh"
refuses "a release from a branch" env GITHUB_REF=refs/heads/main "$here/github/publish.sh"
