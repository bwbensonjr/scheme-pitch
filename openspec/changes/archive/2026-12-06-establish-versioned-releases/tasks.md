# Tasks

## 1. Build against Emit 0.18.0 (#20)

- [x] 1.1 Before any edit, build a baseline binary from `9f57119` in a scratch worktree with the issue's patch applied, and keep it outside the repo. Verify it runs and that `--version` prints `pitch 0.1.0`. This is the layout baseline for 2.4 and 3.3.
- [x] 1.2 Import `(emit base)` in `src/pitch/table.sld` and `(only (emit base) list->bytevector)` in `src/pitch/datum.sld`. Use `(except (scheme base) newline)` in `src/pitch/layout.sld` and `src/pitch/print.sld`. Correct the `newline` comment in `src/pitch/doc.sld`. Verify each library compiles with `emit build`.
- [x] 1.3 Update `tools/generate-reader.sps` so the emitted import set and its closed-mapping expectation include `(only (emit base) list->bytevector)` and `(only (emit char) char-general-category)`. Run `make reader-generate`, then verify that `make reader-check` reports ok, that `src/pitch/reader.sls` is unchanged, and that `tests/test-reader-generator.sh` passes.
- [x] 1.4 In `tools/check-emit-prerequisites.sh`, add `(emit char)` to both probe import lines and name Emit 0.18.0 in the diagnostic. Extend `tests/test-emit-preflight.sh` so that a probe failure names 0.18.0, and verify that the script passes.
- [x] 1.5 Update the Emit requirement in `README.md` and the `char-general-category` mention in `docs/emit-port-baseline.md`. Verify that `make test` is green on Emit 0.18.0, including `self-check` and `vendor-verify`.

## 2. Build identity and `--version` (#19)

- [x] 2.1 Add `VERSION` containing `0.2.0`. Add `tools/stamp-version.sh`, which writes `build/version.sld` defining `(pitch version)` with `pitch-version` and `pitch-commit`, and rewrites the file only when its content changes. Verify that two consecutive runs leave the file's mtime unchanged, that a tracked edit adds `-dirty`, and that running outside a Git tree yields `#f`.
- [x] 2.2 Map `(pitch version)` in `emit-libs.scm`, and make every Emit-facing target in the `Makefile` depend on the stamp. Verify that `make pitch-build` and `make pitch-run PITCH_ARGS=--version` both work from a clean checkout.
- [x] 2.3 Replace the literal in `src/pitch/cli.sld` with the imported values and print `pitch X.Y.Z (COMMIT)`, or `pitch X.Y.Z` when the commit is `#f`. Extend `tests/test-cli-r7rs.scm` to assert the exact line shape, and `tests/test-door-parity.sh` to assert that both doors print identical `--version` output. Verify both pass.
- [x] 2.4 Verify that layout did not move: format the bench corpus, `tests/fixtures/` and pitch's own sources at every width `tests/test-format-r7rs.scm` exercises, with `build/pitch` and with the 1.1 baseline, and confirm the outputs are byte identical.
- [x] 2.5 Document `--version`'s format in `README.md`'s option table, and confirm that the README example matches real output.

## 3. Verification liveness (#15)

- [x] 3.1 Record the "before" numbers on the group 2 build: `make bench` three idle runs (best of three each), and peak resident memory for `code-large` and `data-large`. Write them in `openspec/changes/establish-versioned-releases/measurements.md`.
- [x] 3.2 Split `format-source` in `src/pitch/format.sld` so that stages 3 to 3.5 return only the aligned text and the taint flag, and `check-output` runs with no binding to the tree, the document or the layout result. Update the file's header comment to say why. Verify that `test-format-r7rs` and `test-check-r7rs` pass.
- [x] 3.3 Verify the change is answer-preserving: byte-identical output against the 1.1 baseline across the 2.4 set, and `make oracle-layout` reporting every entry in agreement.
- [x] 3.4 Record the "after" numbers with the 3.1 method in `measurements.md`, and record the decision. If all three runs hold the size ratio at or below 1.5, #15 is marked fixed. Otherwise it is marked referenced, and the numbers are drafted as a #15 comment. Verify that `measurements.md` states which case applied.

## 4. Release tooling

- [x] 4.1 Write `tools/release.sh` with the `check`, `layout BASELINE`, `tag SHA` and `status` verbs from design D3, and add a `make release-check` alias. Verify `check` against fixtures in a scratch Git repo: a stale version, a missing changelog section, a version literal in `src/pitch/`, and `0.10.0` after `v0.9.0`.
- [x] 4.2 Verify `tag`'s refusals in a scratch repo with a local bare remote: an unmerged SHA is refused, rerunning at the same SHA creates nothing, and an existing tag at another commit fails and is left in place. Exercise `gh release create` only in 6.3, for real.
- [x] 4.3 Add `tests/test-release.sh` covering 4.1 and 4.2 against scratch repos, with no network and no `gh`, and add it to `make test`. Verify it passes and leaves nothing outside its temp directory.
- [x] 4.4 Add `CHANGELOG.md` with a `## 0.2.0` section. The section states that layout changed relative to the 0.1.0 label (fill of quoted data lists, #13; trailing-comment alignment, #14; and that this release adds no layout change of its own), and lists #13, #19 and #20, plus #15 per 3.4. Verify that `tools/release.sh check` passes.
- [x] 4.5 Add a "Versions and releases" section to `README.md` stating the bump policy (D2), the identity format, and the release steps by hand. Verify each command it names exists.

## 5. Agent skill

- [x] 5.1 Write `.claude/skills/pitch-release/SKILL.md` (Part 1, finish; Part 2, release; guardrails per D4) and `pr-body.md`. Add the `.agents/skills/pitch-release` symlink. Verify that the skill's frontmatter parses and that every command it names exists in `tools/release.sh` or the `Makefile`.

## 6. Release 0.2.0 through the process

- [x] 6.1 Run the full validation: `make test`, `make oracle-layout`, `make bench`, `openspec validate --all`, and `tools/release.sh check`. All must pass, except the `make bench` size ratio when 3.4 recorded the referenced case.
- [x] 6.2 Use the `pitch-release` skill Part 1 on this change: sync specs, archive, commit, and open the PR with `Fixes #13`, `Fixes #19`, `Fixes #20`, and `Fixes #15` or `Refs #15` per 3.4. Verify that `gh pr view` shows the body and the closing references.

## Workflow follow-up

- After the maintainer merges, use `pitch-release` Part 2: `tools/release.sh tag <merge sha>`, confirm that `tools/release.sh status 0.2.0` reports the tag and the release URL, and delete the merged branch.
- If 3.4 recorded the referenced case, post the drafted comment on #15.
- Comment on Emit's `pitch-source-formatting` that `0.2.0` and the commit in `--version` are available to pin.
