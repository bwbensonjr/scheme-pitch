#!/bin/sh
# Prove the shipped Emit application builds and formats stdin without Chez.
set -eu

cd "$(dirname "$0")/.."
repo=$(pwd -P)
fixture_dir=$(mktemp -d)
trap 'rm -rf "$fixture_dir"' EXIT HUP INT TERM

# Remove Chez from PATH while retaining the ordinary compiler/linker tools and
# the installed Emit command. A package manager may install Chez and Emit into
# the same directory, so a directory that supplies `chez` is not dropped
# wholesale: it is replaced by a shim directory linking every entry in it
# except Chez's own executables.
shim_root=$fixture_dir/path-shims
mkdir "$shim_root"
shim_count=0
without_chez=
old_ifs=$IFS
IFS=:
for directory in $PATH; do
  [ -n "$directory" ] || directory=.
  if [ -x "$directory/chez" ]; then
    shim_count=$((shim_count + 1))
    shim=$shim_root/$shim_count
    mkdir "$shim"
    for entry in "$directory"/*; do
      case ${entry##*/} in
        chez | chez-scheme | scheme | petite | scheme-script) ;;
        *) ln -s "$entry" "$shim/${entry##*/}" ;;
      esac
    done
    directory=$shim
  fi
  if [ -z "$without_chez" ]; then
    without_chez=$directory
  else
    without_chez=$without_chez:$directory
  fi
done
IFS=$old_ifs
PATH=$without_chez
export PATH

if command -v chez >/dev/null 2>&1; then
  echo "test-no-chez: chez remains on PATH" >&2
  exit 1
fi
command -v emit >/dev/null 2>&1 || {
  echo "test-no-chez: emit was removed with chez" >&2
  exit 1
}

cd "$fixture_dir"
EMIT_VERBOSITY=quiet emit build pitch \
  --manifest "$repo/emit-libs.scm" \
  -o "$fixture_dir/pitch"
cp "$repo/src/pitch/default-config.scm" "$fixture_dir/default-config.scm"

printf '(f a b)\n' >"$fixture_dir/expected"
"$fixture_dir/pitch" --stdout <"$fixture_dir/expected" \
  >"$fixture_dir/actual" 2>"$fixture_dir/error"
cmp "$fixture_dir/expected" "$fixture_dir/actual"
[ ! -s "$fixture_dir/error" ] || {
  echo "test-no-chez: stdin smoke test wrote a diagnostic" >&2
  exit 1
}

echo "test-no-chez: ok"
