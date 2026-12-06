# Proposal

## Why

Pitch has no release. `pitch-version` in `src/pitch/cli.sld` is the literal
`"0.1.0"`, set once in the original port and never moved. Since then the layout
has changed twice and the cost has dropped about sixfold (issue #19). Three
builds that format the same input three different ways all print `pitch 0.1.0`.
For a formatter, the output *is* the compatibility surface. Emit is adopting
pitch with a version pin compared against `pitch --version`. That pin is a check
that can never fail, and a mismatch between two developers' pitches would show
up as thousands of lines of unexplained relayout.

At the same time, HEAD does not build against the current Emit (issue #20).
Emit 0.18.0 moved its extensions out of `(scheme base)` and `(scheme char)`, so
no one can produce a pitch build at all until that is fixed. Two other issues are
done in code but still open: #13 (fill quoted data lists) and #15 (superlinear
cost). Nothing closes them, because nothing ships them.

Defining a release process is the fix for #19. Putting that release out is what
fixes #20 and closes the others. That makes one change, released as pitch
**0.2.0**.

## What Changes

- **Version source of truth.** A committed `VERSION` file holds the release
  version in Semantic Versioning. Nothing else spells the version.
  `pitch-version` stops being a literal.
- **Mechanical build identity.** The build stamps `VERSION` and the source
  commit into a generated library. `pitch --version` prints
  `pitch 0.2.0 (9f57119)`, with a `-dirty` suffix for an uncommitted tree. It
  prints `pitch 0.2.0` alone when no Git metadata is available, as in a source
  archive. This is #19 part 2. It moves whether or not anyone recognized a
  change as layout-affecting.
- **Versioning policy where layout is the contract.** Any change that alters
  pitch's output bytes for any input is a minor bump before 1.0. So is any
  change to the CLI or configuration surface. A fix that leaves every output
  byte unchanged is a patch. That covers cost, diagnostics, refusals that were
  crashes, and build compatibility. This is #19 part 1. "Is it
  layout-affecting?" gets an evidential answer: the output-identity comparison
  the `formatting-performance` spec already requires of performance work.
- **Changelog.** `CHANGELOG.md` gets one section per version. Each section
  states whether layout changed and names the issues it fixes.
- **Release tooling.** `tools/release.sh` provides three operations. `check`
  confirms the version advances over every `v*` tag, the changelog section
  exists, and the tree is clean. `tag` creates and pushes an annotated `vX.Y.Z`
  tag at a merged `main` commit and creates the GitHub release from the
  changelog section. `status` reports where a version stands. The script never
  moves a tag and never replaces a published release.
- **Agent skill.** `.claude/skills/pitch-release/` finishes a completed
  OpenSpec change into one pull request: specs synced, change archived, version
  bumped, changelog written. After the maintainer merges, the skill drives tag
  and release. It never merges the PR on its own. It is a much smaller relative
  of Emit's `emit-finish-change`: pitch has no CI, bootstrap, or distribution
  channels.
- **Fix #20 (build against Emit 0.18.0).** Import `(emit base)` and
  `(emit char)` where the moved names are used. Update the reader generator's
  closed import mapping. Resolve the `newline` conflict in `layout.sld` and
  `print.sld`. Raise the Emit prerequisite to 0.18.0. **BREAKING** for anyone
  building with an older Emit: building on Emit older than 0.18.0 is no longer
  supported. Installed binaries are unaffected.
- **Finish #15.** The shape defect is fixed and stays fixed. The size ratio still
  straddles its 1.5 bound, and the remaining cost is collector marking over a
  live heap. Make the document and resolver memo tables unreachable before
  verification runs, then re-measure. The issue closes only if three idle runs
  of `make bench` hold the bound. The bound itself is not changed here.
- **Close #13.** It shipped in `ebc01cd`. It becomes part of 0.2.0's
  changelog, and the release PR closes it.

## Capabilities

### New Capabilities
- `release-versioning`: the version source of truth, what each kind of change
  bumps, the changelog, build identity, and the tag-and-release procedure,
  including the agent entry point.

### Modified Capabilities
- `cli-invocation`: adds a requirement that `--version` reports the
  release version and the build commit in a fixed, parseable format. The
  existing "Help and version succeed" requirement is unchanged.
- `emit-application`: adds a requirement naming Emit 0.18.0 as the minimum and the
  `(emit base)` and `(emit char)` libraries. The build must fail with a
  diagnostic before compiling on an older Emit.

## Impact

- **Code.** `src/pitch/cli.sld` (version from a generated `(pitch version)`),
  `src/pitch/table.sld`, `datum.sld`, `layout.sld`, `print.sld`, `doc.sld`
  (comment), `src/pitch/format.sld` (liveness before verification), the
  generated `src/pitch/reader.sld` and its generator `tools/generate-reader.sps`.
  The authoritative `reader.sls` does not change.
- **Build.** `Makefile` generates `build/version.sld` before every Emit target.
  `emit-libs.scm` maps `(pitch version)` to it.
  `tools/check-emit-prerequisites.sh` probes `(emit char)` and names 0.18.0.
- **New files.** `VERSION`, `CHANGELOG.md`, `tools/release.sh`,
  `.claude/skills/pitch-release/SKILL.md` and its PR body template, plus a
  release-process section in `README.md`.
- **Docs.** `README.md` (Emit requirement, `--version`),
  `docs/emit-port-baseline.md` (`char-general-category`).
- **Downstream.** Emit's `pitch-source-formatting` can pin `0.2.0` and compare
  against the commit in `--version`. The first tag is `v0.2.0`. No `v0.1.0` tag
  is created, because "0.1.0" named at least three different formatters and no
  single commit is it.
- **Untouched.** The layout engine, the cost objective, the style tables, and
  every safety check. The 0.2.0 layout is exactly the layout at `9f57119`.
