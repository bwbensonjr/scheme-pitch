#!/bin/sh
# tools/release.sh against scratch repositories: a local bare remote and a stub
# gh, so nothing here touches the network or a real GitHub repository.
set -u

cd "$(dirname "$0")/.."
repo=$(pwd -P)
fixture_dir=$(mktemp -d)
trap 'rm -rf "$fixture_dir"' EXIT HUP INT TERM

fail () {
  echo "test-release: $1" >&2
  exit 1
}

# A gh that remembers which releases exist, and logs every call.
mkdir "$fixture_dir/bin"
cat > "$fixture_dir/bin/gh" <<'EOF'
#!/bin/sh
state=$GH_STUB_STATE
echo "$*" >> "$state.log"
case "$1 $2" in
  "release view")
    grep -qx "$3" "$state" 2>/dev/null || exit 1
    case "$*" in *--json*) echo "https://example.invalid/releases/$3" ;; esac
    exit 0 ;;
  "release create")
    echo "$3" >> "$state"
    exit 0 ;;
esac
exit 1
EOF
chmod +x "$fixture_dir/bin/gh"
export RELEASE_GH="$fixture_dir/bin/gh"

# A fresh project: release.sh, VERSION, a changelog section, application source.
new_project () {
  dir=$fixture_dir/$1
  mkdir -p "$dir/tools" "$dir/src/pitch"
  cp "$repo/tools/release.sh" "$dir/tools/"
  printf '%s\n' "$2" > "$dir/VERSION"
  printf '# Changelog\n\n## %s\n\nLayout: unchanged.\n' "$2" > "$dir/CHANGELOG.md"
  printf '(define-library (pitch x) (begin (define v (version))))\n' > "$dir/src/pitch/x.sld"
  git -C "$dir" init --quiet -b main
  git -C "$dir" -c user.name=t -c user.email=t@example.invalid add -A
  git -C "$dir" -c user.name=t -c user.email=t@example.invalid commit --quiet -m init
  printf '%s' "$dir"
}

commit () {
  git -C "$1" -c user.name=t -c user.email=t@example.invalid add -A
  git -C "$1" -c user.name=t -c user.email=t@example.invalid commit --quiet --allow-empty -m "$2"
}

tag_at () {
  git -C "$1" -c user.name=t -c user.email=t@example.invalid tag -a "$2" -m "$2" ${3:-}
}

check () {
  sh "$1/tools/release.sh" check > "$fixture_dir/out" 2>&1
}

# --- check -------------------------------------------------------------------

p=$(new_project ok 0.2.0)
check "$p" || fail "a releasable version was refused: $(cat "$fixture_dir/out")"
grep -q '^stage=version status=ok' "$fixture_dir/out" || fail "no version stage"
grep -q '^stage=changelog status=ok' "$fixture_dir/out" || fail "no changelog stage"
grep -q '^stage=literal status=ok' "$fixture_dir/out" || fail "no literal stage"

p=$(new_project stale 0.2.0)
tag_at "$p" v0.2.0
if check "$p"; then fail "an already-tagged version was accepted"; fi
grep -q '^stage=version status=fail.*v0\.2\.0' "$fixture_dir/out" ||
  fail "a stale version did not name the conflicting tag: $(cat "$fixture_dir/out")"

p=$(new_project behind 0.2.0)
tag_at "$p" v0.3.0
if check "$p"; then fail "a version behind the newest tag was accepted"; fi

p=$(new_project nochangelog 0.2.0)
printf '# Changelog\n\n## 0.1.0\n\nOld.\n' > "$p/CHANGELOG.md"
if check "$p"; then fail "a missing changelog section was accepted"; fi
grep -q "^stage=changelog status=fail.*## 0.2.0" "$fixture_dir/out" ||
  fail "a missing section did not name its heading"

p=$(new_project emptysection 0.2.0)
printf '# Changelog\n\n## 0.2.0\n\n## 0.1.0\n\nOld.\n' > "$p/CHANGELOG.md"
if check "$p"; then fail "an empty changelog section was accepted"; fi

p=$(new_project literal 0.2.0)
printf '(define pitch-version "0.2.0")\n' > "$p/src/pitch/cli.sld"
if check "$p"; then fail "a version literal in application source was accepted"; fi
grep -q '^stage=literal status=fail.*cli\.sld' "$fixture_dir/out" ||
  fail "a version literal did not name its file"

p=$(new_project numeric 0.10.0)
tag_at "$p" v0.9.0
check "$p" || fail "0.10.0 was not seen to advance over v0.9.0: $(cat "$fixture_dir/out")"

p=$(new_project malformed 1.2)
if check "$p"; then fail "a malformed VERSION was accepted"; fi

# --- tag ---------------------------------------------------------------------

p=$(new_project tagging 0.2.0)
git init --quiet --bare "$fixture_dir/remote.git"
git -C "$p" remote add origin "$fixture_dir/remote.git"
git -C "$p" push --quiet origin main
export GH_STUB_STATE="$fixture_dir/gh-state"

# A commit that is not on main is refused, and nothing is created.
git -C "$p" switch --quiet -c topic
commit "$p" "unmerged work"
unmerged=$(git -C "$p" rev-parse HEAD)
if sh "$p/tools/release.sh" tag "$unmerged" > "$fixture_dir/out" 2>&1; then
  fail "an unmerged commit was tagged"
fi
grep -q 'not reachable from origin/main' "$fixture_dir/out" ||
  fail "the unmerged refusal did not say why: $(cat "$fixture_dir/out")"
[ -z "$(git -C "$p" tag -l v0.2.0)" ] || fail "a refused tag was created"
[ ! -f "$GH_STUB_STATE" ] || fail "a refused tag published a release"
git -C "$p" switch --quiet main

# A merged commit is tagged, pushed, and released. It is made the way a merge
# on GitHub arrives: in another clone, pushed to the remote, and never seen by
# the repository doing the tagging until tag fetches it.
git clone --quiet "$fixture_dir/remote.git" "$fixture_dir/merger"
commit "$fixture_dir/merger" "merge pull request"
git -C "$fixture_dir/merger" push --quiet origin main
merged=$(git -C "$fixture_dir/merger" rev-parse HEAD)
if git -C "$p" cat-file -e "$merged^{commit}" 2>/dev/null; then
  fail "the fixture's merge commit is already local; the test proves nothing"
fi
sh "$p/tools/release.sh" tag "$merged" > "$fixture_dir/out" 2>&1 ||
  fail "a merged commit was not tagged: $(cat "$fixture_dir/out")"
[ "$(git -C "$p" rev-parse 'v0.2.0^{commit}')" = "$merged" ] || fail "the tag is not at the merge commit"
[ "$(git -C "$fixture_dir/remote.git" rev-parse 'v0.2.0^{commit}')" = "$merged" ] ||
  fail "the tag was not pushed"
[ "$(git -C "$p" cat-file -t v0.2.0)" = tag ] || fail "the tag is not annotated"
grep -qx v0.2.0 "$GH_STUB_STATE" || fail "no release was published"
grep -q 'release create v0.2.0 --verify-tag' "$GH_STUB_STATE.log" ||
  fail "the release was not created from the pushed tag"

# Rerunning at the same commit creates nothing and moves nothing.
creates_before=$(grep -c 'release create' "$GH_STUB_STATE.log")
sh "$p/tools/release.sh" tag "$merged" > "$fixture_dir/out" 2>&1 ||
  fail "a rerun at the same commit failed: $(cat "$fixture_dir/out")"
grep -q 'already at' "$fixture_dir/out" || fail "a rerun did not report the existing tag"
[ "$(grep -c 'release create' "$GH_STUB_STATE.log")" = "$creates_before" ] ||
  fail "a rerun published a second release"

# An existing tag at a different commit is a failure, and the tag stays put.
commit "$fixture_dir/merger" "later work, VERSION unchanged"
git -C "$fixture_dir/merger" push --quiet origin main
later=$(git -C "$fixture_dir/merger" rev-parse HEAD)
if sh "$p/tools/release.sh" tag "$later" > "$fixture_dir/out" 2>&1; then
  fail "a tag was moved to a different commit"
fi
grep -q 'never moved' "$fixture_dir/out" || fail "the moved-tag refusal did not say why"
[ "$(git -C "$p" rev-parse 'v0.2.0^{commit}')" = "$merged" ] || fail "the local tag moved"
[ "$(git -C "$fixture_dir/remote.git" rev-parse 'v0.2.0^{commit}')" = "$merged" ] ||
  fail "the remote tag moved"

# --- status ------------------------------------------------------------------

sh "$p/tools/release.sh" status 0.2.0 > "$fixture_dir/out" 2>&1 || fail "status failed"
grep -q '^newest_tag=v0.2.0$' "$fixture_dir/out" || fail "status did not report the newest tag"
grep -q "^tag=v0.2.0 commit=$(git -C "$p" rev-parse --short=7 "$merged")$" "$fixture_dir/out" ||
  fail "status did not report where the tag is: $(cat "$fixture_dir/out")"
grep -q '^release=https://example.invalid/releases/v0.2.0$' "$fixture_dir/out" ||
  fail "status did not report the release"

echo "test-release: ok"
