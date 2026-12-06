# Design

## Context

The motivation is in proposal.md. The current state that shapes the approach:

- **No CI, no tags, no releases.** Every check in this repository runs locally
  through `make`. Whatever the release process checks has to be runnable on a
  maintainer's machine. There is no pipeline to run it on merge.
- **Emit compiles from a manifest.** `emit-libs.scm` maps each library name to a
  source path. Emit has no build-time define or preprocessor. A value known only
  at build time, such as the commit, has to arrive as a library that the build
  writes.
- **Two executable doors.** `make pitch-run` runs pitch through `emit run`, and
  `build/pitch` is the AOT build. `tests/test-door-parity.sh` asserts that they
  behave the same, `--version` included. Both have to see the same stamp.
- **HEAD does not build** on the installed Emit 0.18.0. Issue #20 diagnoses the
  cause exactly and gives a patch that was checked in a scratch checkout. Nothing
  else in this change can be verified until that lands, so it goes first.
- **#15's residual.** `reduce-formatting-cost` measured the remaining size-ratio
  excess as collector marking over a live heap (measurements §5.2). The same
  measurements found that the checks appeared to cost 22.69 s only because the
  document and memo tables were still live while they ran (§2.2). In
  `format-source`, `tree`, the document and the layout result are all in scope
  when `check-output` runs.
- **Emit's release machinery is the model, but most of it does not carry over.**
  `emit-finish-change` and `tools/release-handoff.sh` exist to handle CI
  evidence, bootstrap regeneration, and three distribution channels. Pitch has
  none of those. What carries over is the split of responsibility: the agent
  makes the judgments and a script does every mechanical step. Never merging is
  another.

## Goals / Non-Goals

**Goals:**
- `pitch --version` identifies a formatter exactly, whether or not anyone
  remembered to bump anything.
- The bump decision has a mechanical test: did any output byte change.
- One command checks release readiness and one command tags. Both are
  idempotent and refuse rather than repair.
- 0.2.0 builds on Emit 0.18.0 and has layout byte-identical to `9f57119`.

**Non-Goals:**
- Distribution channels such as Homebrew or Nix, and binary release assets. The
  GitHub release carries the source archives GitHub generates and nothing else.
- CI. The process is designed so a later CI job can call the same script, but
  this change adds no job.
- Supporting Emit older than 0.18.0.
- Changing the `formatting-performance` bound or the bench corpus.

## Decisions

### D1. Stamp identity through a generated library in `build/`

`make` writes `build/version.sld`, which defines `(pitch version)` and exports
`pitch-version` (a string read from `VERSION`) and `pitch-commit` (a string, or
`#f`). `emit-libs.scm` maps `(pitch version)` to that path, and `(pitch cli)`
imports it. `tools/stamp-version.sh` generates the file. It rewrites the file
only when the content would change, so unrelated rebuilds do not recompile
everything. Every Emit-facing target depends on the stamp: `emit-preflight`'s
dependents, `pitch-run`, and `build/pitch`.

The commit comes from `git rev-parse --short=7 HEAD`. The file gets `-dirty`
when `git status --porcelain --untracked-files=no` prints anything. Untracked
files do not count, because the `build/` directory, scratch files, and editor
backups are always present. Outside a Git work tree, `pitch-commit` is `#f`.

*Alternatives.* Reading `VERSION` at run time beside the executable, the way
`default-config.scm` is found, would make the identity depend on the install
location. A copied binary would also report whatever file sits next to it.
Checking in a `src/pitch/version.sld` that a script keeps in sync makes two
sources of truth plus a drift check, and it still cannot carry the commit
without an edit after every commit. A generated file under `build/` is already
outside `PITCH_FORMAT_SOURCES`, `audit-r7rs`, and Git, so it disturbs nothing.
That matches the memory rule that derived code stays out of format scope.

### D2. Minor before 1.0 means "output moved"

Emit's rule for itself is minor for language or CLI changes and patch for fixes.
Pitch adapts it: an output change of any size is a minor bump, as are CLI and
configuration changes. Anything else that ships is a patch. The reason is #19.
The thing a downstream pin protects is its formatted tree, and a one-byte layout
change invalidates that tree just as thoroughly as a large one.

"Did output move" is decided by comparing outputs, not by judgment.
`tools/release.sh layout BASELINE` formats the bench corpus, `tests/fixtures/`,
and pitch's own sources at the widths the format suite exercises. It formats
them once with `build/pitch` and once with a baseline binary, then reports
`identical` or the first differing file. `formatting-performance` already
demands this comparison of performance work. This change gives it one
implementation. For 0.2.0 there is no tagged baseline. The changelog states
layout as changed since the 0.1.0 label because of #13 and #14. The comparison
is also run against a `9f57119` build to show that this change itself moved
nothing.

### D3. `tools/release.sh` has four verbs, and the skill calls them

| verb | writes | does |
|---|---|---|
| `check` | nothing | `VERSION` is well formed and above every `v*` tag (numeric by component); `CHANGELOG.md` has a nonempty `## X.Y.Z`; no file under `src/pitch/` spells the version as a string literal; prints `stage= status=` lines; exit 0/1 |
| `layout BASELINE` | scratch only | D2's comparison |
| `tag SHA` | tag, release | refuses unless SHA is reachable from `origin/main` and `VERSION` at SHA is the version; creates annotated `vX.Y.Z`, pushes it, runs `gh release create --verify-tag` with the extracted changelog section; a tag already at SHA is reported, not recreated; a tag at another commit is a failure |
| `status [X.Y.Z]` | nothing | tag present and where, release URL, whether `main`'s `VERSION` is ahead of the newest tag |

The script is POSIX `sh`, like the other tools. It parses no JSON beyond what
`gh --jq` hands back.

*Alternative.* Make targets only. Targets work for `check`, but `tag SHA` takes
an argument and has a refusal path that reads better as a script. `make
release-check` is added as a thin alias so the habit `make` users already have
still works.

### D4. The skill is `pitch-release`, in two parts

`.claude/skills/pitch-release/SKILL.md` and a `pr-body.md` template.
`.agents/skills/pitch-release` is a symlink to it, so the other agent
directories see one copy.

- **Part 1, finish.** Name one change explicitly. Run `tools/release.sh
  check`. Judge each checked task against the code. Run `make test`, plus
  `make oracle-layout` and `make bench` where the change touches layout or
  cost. Choose the bump with D2's `layout` verb. Write `VERSION` and the
  changelog section. Sync specs with `openspec-sync-specs` and archive with
  `--skip-specs`. Commit, push the branch, and open the PR with `Fixes #N` only
  for issues the evidence actually closes. Stop at "ready for review".
- **Part 2, release.** On the maintainer's word that the PR merged, take the
  merge commit and run `tools/release.sh tag <sha>`. Then delete the merged
  branch locally and remotely. Report the tag and the release URL.

It never merges, force-pushes, moves a tag, or edits a published release. The
release process description in `README.md` points to the skill and to the
script, so a human can do the same steps without an agent.

### D5. #20: require 0.18.0, no `cond-expand`

The patch is the one in the issue: `(emit base)` in `table.sld`,
`(only (emit base) list->bytevector)` in `datum.sld`, and
`(except (scheme base) newline)` in `layout.sld` and `print.sld`. The reader
is generated, so the change goes in `tools/generate-reader.sps`. Its emitted
import set gains `(only (emit base) list->bytevector)` and
`(only (emit char) char-general-category)`. `only` is required because
`(emit base)`'s `fold-left` collides with `(pitch sequence)`'s. The reader
generator's expectation of its own output is updated too. Then `make
reader-generate` rewrites `reader.sld` and `make reader-check` proves it
regenerates byte for byte. `reader.sls` does not change, so its header change
list does not change and `make vendor-diff` is untouched.

The prerequisite probe adds `(emit char)` to its import line and names 0.18.0 in
its diagnostic, alongside the revision hash it states today.
`tests/test-emit-preflight.sh` exercises that diagnostic.

*Found during implementation.* Emit 0.18.0 broke three things #20 does not
mention, and `make test` needed all three fixed:

- **Test programs.** Six of them import both `(scheme base)` and `(pitch doc)`,
  so they hit the same `newline` conflict. They get the same `except`.
- **`emit run` argument order.** Emit now passes every token after FILE to the
  program, so options must come before it. `make pitch-run` and the door-parity
  test sent `--manifest` to pitch as an argument. Two prerequisite probes passed
  `--manifest` after FILE too, so they were silently not testing the manifest
  they meant to test. All four now put `--manifest` first.
- **`test-no-chez`.** Homebrew installs `chez` and `emit` into the same
  directory, so dropping every PATH entry that holds `chez` also dropped Emit.
  The test now replaces such a directory with a shim that links everything in
  it except Chez's executables.

*Alternative.* `cond-expand` on `(library (emit base))` would keep older Emits
working, at the price of two import paths in four libraries and in the
generator. Emit is pitch's only host and its own project, and the preflight
already pins a floor. Moving the floor is the honest change.

### D6. #15: stop holding the document across verification, then measure

Split `format-source` so that stages 3 and 3.5 run in a helper that returns only
`aligned` (a string) and `tainted?` (a boolean). Stage 4 then runs after the
helper returns, with no binding left to `tree`, the document, or the layout
result. This is a scope change only: the same two texts reach `check-output`,
so the invariant that checks run on re-read output text is untouched.

Then measure in the order `reduce-formatting-cost` established. Record the peak
resident memory and `make bench` best-of-three, three idle runs, before and
after. Confirm byte-identical output with D2's `layout` against the pre-change
build, and run `make oracle-layout`.

- If all three runs hold the size ratio at or below 1.5, the PR says `Fixes #15`.
- If they do not, 0.2.0 still ships the change, which is answer-preserving and
  uses less memory. The PR says `Refs #15`, and a comment on #15 records the new
  numbers. The bound is not relaxed and the corpus is not changed to make the
  number pass. As measurements §5.2 says, that would be a specification change
  needing its own proposal.

Emit's collector is Boehm and conservative. A stale stack slot can keep an
object alive even after its binding is gone, so the measurement decides the
outcome, not this argument. That is why closing the issue is conditional.

### D7. Order of work

#20 comes first, because nothing builds without it. Next come D1 and the CLI
version, because tests depend on them. D6 is next, measured against a #20-only
build so that its effect is isolated. The release tooling and the skill follow,
and they are exercised for real by releasing 0.2.0 with them. The process
defined here produces the first release itself. There is no hand-made exception.

## Risks / Trade-offs

- [The stamp makes every commit a different binary identity, so `--version`
  output changes on every commit] → That is the point (#19 part 2). Tests
  assert the format of the line, not a fixed string.
- [A `-dirty` build gets installed and pinned downstream] → The marker is
  visible in `--version`, and `tools/release.sh tag` only tags committed
  commits. A release build is always clean.
- [Regenerating `build/version.sld` forces an Emit rebuild of `(pitch cli)` and
  its dependents on every commit] → Only `cli` imports it. The stamp is written
  only when its content changes, so rebuilds within one commit cost nothing.
- [D6 does not move the ratio] → It is stated as conditional. The issue stays
  open with numbers rather than being closed on hope.
- [`gh release create` fails after the tag is pushed] → `tag` is idempotent. A
  rerun sees the tag at the same commit and only creates the missing release.
- [The minor-for-any-output-change rule makes minor versions climb fast] → Before
  1.0 that is cheap, and it is accurate. A downstream maintainer reads "minor"
  as "expect relayout".

## Migration Plan

1. Land #20 and confirm `make test` is green on Emit 0.18.0.
2. Land D1 to D6. Write `VERSION` `0.2.0` and the `0.2.0` changelog section,
   which records layout as changed relative to the 0.1.0 label (#13 fill, #14
   alignment) and lists #13, #19 and #20, plus #15 if D6 holds.
3. Open the PR through the `pitch-release` skill. After the maintainer merges,
   tag `v0.2.0` through the skill.
4. Comment on Emit's `pitch-source-formatting` that the pin can now be `0.2.0`
   and that the commit in `--version` is available. That is a comment, not a
   change to Emit.

Rollback: before tagging, revert the PR. After tagging, fix forward with 0.2.1
or 0.3.0. A tag is never moved.

## Open Questions

- Whether a future CI job should run `tools/release.sh check` on every PR that
  touches `VERSION`. That can be added without changing anything here.
