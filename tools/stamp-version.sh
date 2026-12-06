#!/bin/sh
# Write build/version.sld, the (pitch version) library: the release version
# from VERSION and the source commit the build is made from.
#
# This is what makes `pitch --version` identify a formatter mechanically. The
# version alone moves only when someone bumps it; the commit moves on every
# commit, whether or not anyone recognized the change as layout-affecting.
#
# The file is rewritten only when its content would change, so rebuilding the
# same tree does not recompile (pitch cli) and everything that depends on it.
#
# Usage: tools/stamp-version.sh [OUTPUT]   (default build/version.sld)
set -eu

cd "$(dirname "$0")/.."
output=${1:-build/version.sld}

version=$(cat VERSION)
case $version in
  *[!0-9.]* | '' | .* | *. | *..*)
    echo "stamp-version: VERSION is not MAJOR.MINOR.PATCH: $version" >&2
    exit 1 ;;
esac
dots=$(printf '%s' "$version" | tr -cd . | wc -c | tr -d ' ')
if [ "$dots" -ne 2 ]; then
  echo "stamp-version: VERSION is not MAJOR.MINOR.PATCH: $version" >&2
  exit 1
fi

# Untracked files do not make a build dirty: build/, scratch files and editor
# backups are always present, and none of them is compiled.
commit='#f'
if git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  sha=$(git rev-parse --short=7 HEAD)
  if [ -n "$(git status --porcelain --untracked-files=no)" ]; then
    sha="$sha-dirty"
  fi
  commit="\"$sha\""
fi

mkdir -p "$(dirname "$output")"
tmp="$output.tmp.$$"
trap 'rm -f "$tmp"' EXIT HUP INT TERM
cat > "$tmp" <<EOF
;;; GENERATED FILE -- DO NOT EDIT. Written by tools/stamp-version.sh.
(define-library (pitch version)
  (export pitch-version pitch-commit)
  (import (scheme base))
  (begin
    ;; The release version, from VERSION.
    (define pitch-version "$version")
    ;; The abbreviated source commit, with -dirty for uncommitted tracked
    ;; changes, or #f when the build had no Git metadata.
    (define pitch-commit $commit)))
EOF

if [ -f "$output" ] && cmp -s "$tmp" "$output"; then
  exit 0
fi
mv "$tmp" "$output"
