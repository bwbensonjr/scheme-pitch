---
name: pitch-release
description: Finish a completed, implemented OpenSpec change in pitch into one versioned pull request (release check, version bump, changelog, spec sync, archive, commit, PR), and after the maintainer merges it, tag the release and publish it on GitHub. Use when the user wants to finish, wrap up, release, or open the PR for a completed pitch change, or to tag or check on a release after merging.
allowed-tools: Bash(tools/release.sh:*), Bash(make:*), Bash(openspec:*), Bash(git:*), Bash(gh pr view:*), Bash(gh pr create:*), Bash(gh pr edit:*), Read, Edit, Write
license: MIT
metadata:
  author: pitch
  version: "1.0"
---

Finish one completed OpenSpec change into a single pull request that carries
the implementation, the synced main specs, the archived change, `VERSION`, and
its `CHANGELOG.md` section. Then, once the maintainer merges it, tag the merge
commit and publish the release.

The split is deliberate (change: establish-versioned-releases, design D3/D4):

- **You** make the judgments: whether the work is actually done, which bump it
  warrants, how each delta merges into its main spec, which issues the evidence
  closes, and what the changelog and pull request say.
- **`tools/release.sh`** does every check and every tag or release operation.
  Never re-implement one of its checks by hand, and never override its result
  with your own opinion. If its output contradicts what you believe, it wins;
  report the discrepancy.

The policy is in `README.md`, "Versions and releases". Read it once per session.

Stop at the first step that fails and report it. Merging the pull request is
the maintainer's release approval: never merge unless the user explicitly asks
you to, in this conversation, for this pull request.

## Lifecycle words

Report progress in exactly these stages, and never claim a later one early:

1. **implementation complete**: tasks done, validation owed or passed;
2. **ready for review**: archived, committed, pull request open;
3. **merged**;
4. **tagged**: `vX.Y.Z` exists on the remote at the merge commit;
5. **released**: the GitHub release for that tag exists.

## Part 1: finish the change

1. **Select the change explicitly.** Use the name the user gave. Otherwise run
   `openspec list --json`, show the active changes, and ask. Never guess
   between several, and modify nothing until one is chosen.

2. **Be on the change's branch,** not `main`, containing current `main`
   (`git fetch origin main && git merge-base --is-ancestor origin/main HEAD`).
   If it does not, say so; rebase or merge only if the user asks.

3. **Judge completion against evidence.** Read `tasks.md` alongside the code.
   For each checked task, confirm the change exists and that its stated
   verification was run. A checked box is a claim, not proof. If a task is not
   actually done, stop and say which.

4. **Choose the bump.** Build the previous release (its tag, in a scratch
   worktree: `git worktree add --detach DIR vX.Y.Z`, then `make pitch-build`
   there) and run `tools/release.sh layout DIR/build/pitch`.
   - `identical`: a patch, unless the change alters the CLI or configuration
     surface, which is a minor.
   - any pair differs: a minor, whatever the change was meant to do. A
     difference nobody intended is a finding: report it before going on.
   - Docs, tests and planning only: no bump; skip `VERSION` and the changelog.

   Before 1.0, a minor resets the patch to zero. One pull request takes one
   bump, at the highest level anything in it warrants. If the user chose the
   level, use theirs and say what the comparison found.

5. **Write `VERSION` and the changelog section.** `## X.Y.Z` at the top of
   `CHANGELOG.md`, folding in any `## Unreleased` entries. It must say in its
   first lines whether output layout changed, and name every issue it fixes.
   Then run `tools/release.sh check`. Every `stage=` line must read `ok`.

6. **Validate.** `make test` always. `make oracle-layout` when the layout
   engine, documents or cost changed. `make bench` when the change claims or
   might affect cost; report its ratios, but remember it is not a correctness
   gate. Report any failure with its output and stop.

7. **Sync the specs.** Follow the `openspec-sync-specs` skill to merge each
   delta into `openspec/specs/<capability>/spec.md`. A MODIFIED requirement is a
   full rewrite of the *live* main requirement, so diff it against the main
   spec, not against an archived change. Then:
   - `openspec validate --all` must pass;
   - `grep -rn '^## \(ADDED\|MODIFIED\|REMOVED\|RENAMED\) Requirements' openspec/specs/`
     must print nothing, since a delta header in a main spec truncates it;
   - count each touched requirement's scenarios before and after; none may
     disappear unless the delta REMOVED it.

8. **Archive and commit.**
   - `openspec archive <change> --skip-specs --yes`. Use `--skip-specs` because
     step 7 already synced, and without it archive applies the deltas twice.
   - Review `git status` and `git diff`: the implementation, the main specs, the
     archive move, `VERSION`, `CHANGELOG.md`. Nothing else, and never anything
     under `vendor/`.
   - Commit in the repository's style: text-only conventional commits, brief,
     no emoji, with the attribution lines the session requires. Keep the
     archive as its own commit, `docs: archive <change>`.

9. **Open the pull request.** Fill `pr-body.md` (next to this file) into a
   scratch file, replacing every `{{...}}`. Reference issues deliberately:
   `Fixes #N` closes it on merge, and `Refs #N` does not. Write `Fixes` only
   where the evidence in step 6 closes the issue. Never write a negated closing
   keyword such as "does not fix #N", because GitHub closes the issue anyway;
   write "remains open on #N". Push the branch and run
   `gh pr create --base main --title "<type>: <summary>" --body-file <file>`.
   If a pull request is already open for the branch, `gh pr edit` it in place
   instead of opening a second.

10. **Report.** The pull request URL, the version it releases, and the
    validation results. The change is now **ready for review**. Stop here.

## Part 2: release a merged change

11. When the user reports the merge, or asks how the release stands, get the
    merge commit: `gh pr view <pr> --json state,mergeCommit`. If the state is
    not `MERGED`, say so and stop.

12. Run `tools/release.sh tag <merge sha>`. It refuses a commit not on `main`,
    creates and pushes the annotated tag, and publishes the GitHub release from
    the changelog section. It is safe to rerun: a tag already at that commit is
    reported, and only a missing release is created.

13. Run `tools/release.sh status X.Y.Z` and relay `tag=`, `release=` and
    `next=` as printed. Only now is the version **released**.

14. Clean up the merged branch: switch to `main`, pull, then delete the branch
    locally (`git branch -d`) and on the remote (`git push origin --delete`).
    Treat this as part of finishing the merge, not as a follow-up.

## Guardrails

- One change per invocation, named explicitly.
- Never merge a pull request, force-push, move or delete a tag, or edit or
  replace a published release. A defect in a release is fixed forward with a
  later version.
- Never edit anything under `vendor/`, and never hand-edit the generated
  `src/pitch/reader.sld` or `build/version.sld`.
- Never relax a check, change the bench bound, or edit the bench corpus to get a
  release through. Each of those needs its own OpenSpec proposal.
