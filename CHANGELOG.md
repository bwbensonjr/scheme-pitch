# Changelog

Each release says first whether formatted output changed. Before 1.0, any
output change is a minor release and a patch release changes no output byte;
see "Versions and releases" in `README.md`.

## 0.2.0

**Layout: changed** relative to what was reported as `0.1.0`. The two changes
below landed after the version was first set and were never released under
their own number. This release adds no layout change of its own: its output is
byte-identical to `9f57119` over the bench corpus, the fixtures, and pitch's
own sources and tests at widths 20, 40 and 88.

`0.1.0` was never tagged. It named at least three different formatters, so no
single commit is it, and `v0.2.0` is the first release tag.

### Layout

- An overflowing quoted data list is filled to the width instead of taking the
  generic one-element-per-line shape. A quoted compound whose head has a style
  entry keeps that style. (#13)
- Trailing comments that the source aligned in a column are re-aligned at a
  column derived from the reflowed code. A lone trailing comment still gets a
  single space. (#14)

### Identity

- `pitch --version` prints `pitch X.Y.Z (COMMIT)`, with the build's source
  commit stamped at build time and `-dirty` for uncommitted changes, or
  `pitch X.Y.Z` with no Git metadata. The version comes from the new `VERSION`
  file and is spelled nowhere else. (#19)
- A versioning policy, `CHANGELOG.md`, `tools/release.sh` (`check`, `layout`,
  `tag`, `status`) and the `pitch-release` agent skill. (#19)

### Build

- Builds against Emit 0.18.0, which is now the minimum. Emit's extensions are
  imported from `(emit base)` and `(emit char)`, and the `newline` conflict
  between `(scheme base)` and `(pitch doc)` is resolved with `except`. (#20)
- Development-door invocations put Emit options before the program file, as
  Emit's `emit run` now requires. Previously `pitch-run` passed `--manifest` to
  pitch as an argument, and two prerequisite probes did not apply the manifest
  they meant to test.

### Cost

- Formatting cost is about six to nine times lower than the reported `0.1.0`
  on hand-written code, and 30 times lower on large data forms (#15, change
  `reduce-formatting-cost`). Verification now runs after the parse tree,
  document and layout memo tables are out of scope. Output is unchanged.
  On Emit 0.18.0 both `make bench` ratios hold inside their 1.5 bound in every
  run: size 1.17, shape 1.34 to 1.36. The size ratio was previously recorded at
  1.45 to 1.56.
