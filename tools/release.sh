#!/bin/sh
# Pitch's release tooling. Every check or mutation the release process needs is
# here, so that the pitch-release agent skill and a maintainer doing the same
# steps by hand run exactly the same thing. See "Versions and releases" in
# README.md for the policy this enforces.
#
#   tools/release.sh check              is VERSION releasable? writes nothing
#   tools/release.sh layout BASELINE    does build/pitch format anything
#                                       differently from BASELINE?
#   tools/release.sh tag SHA            tag a merged main commit and publish
#                                       its GitHub release
#   tools/release.sh status [X.Y.Z]     where a version stands
#
# check prints one `stage=NAME status=ok|fail` line per stage and exits 1 if
# any stage fails. Nothing here moves a tag, deletes one, or replaces a
# published release: a defect is fixed by a later version.
#
# Environment:
#   RELEASE_REMOTE  remote that holds main and the tags (default origin)
#   RELEASE_GH      the gh command (default gh); tests substitute a stub
#   RELEASE_WIDTHS  widths `layout` compares at (default "20 40 88")
set -u

cd "$(dirname "$0")/.."

remote=${RELEASE_REMOTE:-origin}
gh_command=${RELEASE_GH:-gh}

die () {
  echo "release: $*" >&2
  exit 1
}

usage () {
  sed -n '2,23p' "$0" | sed 's/^# \{0,1\}//' >&2
  exit 2
}

# A well-formed MAJOR.MINOR.PATCH, digits only, no leading zeros.
well_formed () {
  printf '%s\n' "$1" | grep -Eq '^(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)$'
}

# Exit 0 when version $1 is numerically greater than $2, component by
# component, so 0.10.0 follows 0.9.0.
version_gt () {
  awk -v a="$1" -v b="$2" 'BEGIN {
    split(a, x, "."); split(b, y, ".")
    for (i = 1; i <= 3; i++) {
      if (x[i] + 0 > y[i] + 0) exit 0
      if (x[i] + 0 < y[i] + 0) exit 1
    }
    exit 1
  }'
}

release_tags () {
  git tag -l 'v[0-9]*' | sed 's/^v//' | while read -r t; do
    well_formed "$t" && printf '%s\n' "$t"
  done
}

newest_tag () {
  newest=
  for t in $(release_tags); do
    if [ -z "$newest" ] || version_gt "$t" "$newest"; then
      newest=$t
    fi
  done
  printf '%s' "$newest"
}

# The body of `## VERSION` in the changelog on stdin: every line after the
# heading up to the next `## ` heading, with surrounding blank lines dropped.
changelog_section () {
  awk -v v="$1" '
    $0 == "## " v { inside = 1; next }
    inside && /^## / { exit }
    inside { lines[++n] = $0 }
    END {
      first = 1; while (first <= n && lines[first] ~ /^[[:space:]]*$/) first++
      last = n; while (last >= first && lines[last] ~ /^[[:space:]]*$/) last--
      for (i = first; i <= last; i++) print lines[i]
    }'
}

# ---------------------------------------------------------------------------

cmd_check () {
  failed=0
  report () {
    printf 'stage=%s status=%s %s\n' "$1" "$2" "$3"
    [ "$2" = ok ] || failed=1
  }

  if [ ! -f VERSION ]; then
    report version fail "no VERSION file"
    exit 1
  fi
  version=$(cat VERSION)
  if ! well_formed "$version"; then
    report version fail "VERSION is not MAJOR.MINOR.PATCH: $version"
    exit 1
  fi

  stale=
  for t in $(release_tags); do
    if ! version_gt "$version" "$t"; then
      stale="$stale v$t"
    fi
  done
  if [ -n "$stale" ]; then
    report version fail "$version does not advance over existing tag(s):$stale; choose a higher version and changelog heading"
  else
    newest=$(newest_tag)
    report version ok "$version${newest:+ advances over v$newest}"
  fi

  if [ ! -f CHANGELOG.md ]; then
    report changelog fail "no CHANGELOG.md"
  elif [ -z "$(changelog_section "$version" < CHANGELOG.md)" ]; then
    report changelog fail "CHANGELOG.md has no nonempty '## $version' section"
  else
    report changelog ok "## $version"
  fi

  # The version is spelled once, in VERSION. A literal in application source
  # is the defect issue #19 was: a number that never moves with the code.
  literal=$(grep -rlF "\"$version\"" src/pitch 2>/dev/null)
  if [ -n "$literal" ]; then
    report literal fail "application source spells \"$version\": $(echo $literal)"
  else
    report literal ok "no version literal under src/pitch"
  fi

  exit $failed
}

# ---------------------------------------------------------------------------

# The files `layout` formats: the bench corpus, the fixtures, and pitch's own
# sources and tests. Fixed and checked in, so two runs compare like with like.
layout_inputs () {
  for f in tests/bench/*.scm tests/fixtures/*.scm \
           src/pitch/*.sld src/pitch/*.sls src/pitch/*.scm tests/*.scm; do
    [ -f "$f" ] && printf '%s\n' "$f"
  done
}

cmd_layout () {
  [ "$#" -ge 1 ] || die "layout needs a BASELINE pitch executable"
  baseline=$1
  candidate=${2:-build/pitch}
  [ -x "$baseline" ] || die "baseline is not executable: $baseline"
  [ -x "$candidate" ] || die "candidate is not executable: $candidate (run make pitch-build)"
  widths=${RELEASE_WIDTHS:-20 40 88}

  work=$(mktemp -d)
  trap 'rm -rf "$work"' EXIT HUP INT TERM

  echo "layout: baseline  $("$baseline" --version)"
  echo "layout: candidate $("$candidate" --version)"
  compared=0
  differing=0
  for f in $(layout_inputs); do
    for w in $widths; do
      for side in baseline candidate; do
        if [ "$side" = baseline ]; then exe=$baseline; else exe=$candidate; fi
        "$exe" --stdout --width "$w" "$f" >"$work/$side.out" 2>"$work/$side.err"
        echo "$?" >"$work/$side.status"
      done
      compared=$((compared + 1))
      if ! cmp -s "$work/baseline.out" "$work/candidate.out" ||
         ! cmp -s "$work/baseline.err" "$work/candidate.err" ||
         ! cmp -s "$work/baseline.status" "$work/candidate.status"; then
        differing=$((differing + 1))
        echo "layout: DIFFERS $f at width $w"
      fi
    done
  done

  if [ "$differing" -eq 0 ]; then
    echo "layout: identical ($compared file-width pairs, widths $widths)"
    exit 0
  fi
  echo "layout: $differing of $compared file-width pairs differ"
  exit 1
}

# ---------------------------------------------------------------------------

cmd_tag () {
  [ "$#" -eq 1 ] || die "tag needs exactly one commit"
  # Fetch before resolving: the commit to tag is normally a merge commit made
  # on the remote, which a local clone has not seen until it fetches.
  git fetch --quiet "$remote" main --tags || die "could not fetch $remote"
  sha=$(git rev-parse --verify --quiet "$1^{commit}") || die "not a commit: $1"

  git merge-base --is-ancestor "$sha" "$remote/main" ||
    die "refusing to tag $sha: it is not reachable from $remote/main"

  version=$(git show "$sha:VERSION" 2>/dev/null) || die "$sha has no VERSION"
  well_formed "$version" || die "VERSION at $sha is not MAJOR.MINOR.PATCH: $version"
  tag=v$version

  notes=$(mktemp)
  trap 'rm -f "$notes"' EXIT HUP INT TERM
  git show "$sha:CHANGELOG.md" 2>/dev/null | changelog_section "$version" >"$notes"
  [ -s "$notes" ] || die "CHANGELOG.md at $sha has no '## $version' section"

  if existing=$(git rev-parse --verify --quiet "refs/tags/$tag^{commit}"); then
    [ "$existing" = "$sha" ] ||
      die "$tag already exists at $existing, not $sha; a published tag is never moved"
    echo "tag: $tag already at $sha"
  else
    for t in $(release_tags); do
      version_gt "$version" "$t" ||
        die "$version does not advance over existing tag v$t"
    done
    git tag -a "$tag" -m "pitch $version" "$sha" || die "could not create $tag"
    echo "tag: created $tag at $sha"
  fi

  # Pushing an existing identical tag is a no-op, so a rerun after a failed
  # push or a failed release creation picks up where it stopped.
  git push --quiet "$remote" "refs/tags/$tag" || die "could not push $tag to $remote"
  echo "tag: $tag pushed to $remote"

  if "$gh_command" release view "$tag" >/dev/null 2>&1; then
    echo "release: $tag already published"
  else
    "$gh_command" release create "$tag" --verify-tag --title "pitch $version" \
      --notes-file "$notes" >/dev/null || die "could not create the GitHub release for $tag"
    echo "release: published $tag"
  fi
  url=$("$gh_command" release view "$tag" --json url --jq .url 2>/dev/null) &&
    echo "release: $url"
  exit 0
}

# ---------------------------------------------------------------------------

cmd_status () {
  git fetch --quiet "$remote" main --tags 2>/dev/null ||
    echo "status: could not fetch $remote; reporting local state"
  newest=$(newest_tag)
  echo "newest_tag=${newest:+v$newest}"
  echo "head_version=$(cat VERSION 2>/dev/null)"
  main_version=$(git show "$remote/main:VERSION" 2>/dev/null)
  echo "main_version=$main_version"

  version=${1:-${main_version:-$(cat VERSION 2>/dev/null)}}
  tag=v$version
  if at=$(git rev-parse --verify --quiet "refs/tags/$tag^{commit}"); then
    echo "tag=$tag commit=$(git rev-parse --short=7 "$at")"
    if url=$("$gh_command" release view "$tag" --json url --jq .url 2>/dev/null); then
      echo "release=$url"
      echo "next=none"
    else
      echo "release=none"
      echo "next=tools/release.sh tag $(git rev-parse --short=7 "$at")"
    fi
  else
    echo "tag=none"
    if [ -n "$main_version" ] && [ "$main_version" = "$version" ]; then
      echo "next=tools/release.sh tag $(git rev-parse --short=7 "$remote/main")"
    else
      echo "next=merge the pull request that sets VERSION to $version"
    fi
  fi
  exit 0
}

[ "$#" -ge 1 ] || usage
verb=$1
shift
case $verb in
  check) cmd_check "$@" ;;
  layout) cmd_layout "$@" ;;
  tag) cmd_tag "$@" ;;
  status) cmd_status "$@" ;;
  *) usage ;;
esac
